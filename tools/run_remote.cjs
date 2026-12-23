// Runs milestones' pages in a browser on another machine, and completes their measurement lines (docs/MEASUREMENTS.md).
//
//   node tools/run_remote.cjs DIRECTORY[?QUERY]... --machine laptop [--tunnel HOST] [--times 3] [--port 8771] [--query measure=1]
//       [--gpu NAME] [--out results.jsonl] [--timeout 1800]
//
// A directory's own QUERY is added to --query's, and its lines are given it as `variant`. A browser started over ssh has no GPU, so a person on that machine opens the page this prints and presses its button. The page goes full
// screen, runs each DIRECTORY's page --times times in turn, and sends each line back, to which this adds the sizes, as tools/run_web.cjs does.
// --tunnel HOST opens an ssh tunnel so that the page is http://localhost:PORT/ there: a page is cross-origin isolated, and its timer precise,
// only on localhost or https. --gpu NAME keeps the button off unless the browser's GPU has NAME in its name, as Windows picks the GPU for each
// application, and Brave doesn't tell its name. The exit code is 0 when every line arrived at the screen's full size, 1 otherwise.
'use strict';
const path = require('path'), http = require('http'), fs = require('fs'), {spawn} = require('child_process');
const {sizes, TYPES} = require('./run_web.cjs');

const options = {machine: 'laptop', tunnel: null, times: '3', port: '8771', query: 'measure=1', gpu: '', out: null, timeout: '1800'};
const directories = [], own = [];
for (let i = 2; i < process.argv.length; i++) {
	const arg = process.argv[i];
	if (arg.startsWith('--') && arg.slice(2) in options && i + 1 < process.argv.length) options[arg.slice(2)] = process.argv[++i];
	else if (!arg.startsWith('--') && fs.existsSync(path.join(arg.split('?')[0], 'index.html'))) {
		directories.push(path.resolve(arg.split('?')[0]));
		own.push(arg.split('?')[1] || '');
	}
	else throw new Error(`unknown argument, or a directory without index.html: ${arg}`);
}
if (!directories.length) throw new Error('a page\'s directory is required: node tools/run_remote.cjs DIRECTORY... --machine laptop');

const runs = [];
for (let time = 0; time < Number(options.times); time++) directories.forEach((_, index) => runs.push(index));
const sent = new Set();
let lines = 0, narrow = 0, now = 0;

// Hands the page's line to the page around it.
const HOOK = '<script>{const log=console.log;console.log=(...a)=>{log(...a);if(typeof a[0]==="string"&&a[0].startsWith(\'{"suite"\'))'
	+ 'parent.postMessage(a[0],"*")}}</script>';
const PAGE = `<!doctype html><meta charset="utf-8"><title>ARPG suite: timed runs</title>
<style>body{margin:0;background:#0b0d12;color:#dfe4ee;font:18px system-ui;display:grid;place-items:center;height:100vh}
main{max-width:640px;padding:24px}button{font:inherit;padding:12px 28px;border:0;border-radius:6px;background:#d8a03c;color:#111;cursor:pointer}
iframe{position:fixed;inset:0;width:100vw;height:100vh;border:0}pre{font-size:15px;white-space:pre-wrap}</style>
<main><h1>Timed runs</h1><p id="gpu"></p><p>${runs.length} runs, in full screen, about 15 seconds each for a milestone. Plug the machine in, close what else
is running, then press Start and leave the mouse and keyboard alone.</p><button id="go">Start</button><pre id="log"></pre></main>
<script>
const runs = ${JSON.stringify(runs)}, own = ${JSON.stringify(own)}, query = ${JSON.stringify(`${options.query}&machine=${encodeURIComponent(options.machine)}`)};
const g = document.createElement('canvas').getContext('webgl2', {powerPreference: 'high-performance'}), e = g && g.getExtension('WEBGL_debug_renderer_info');
const gpuName = g ? g.getParameter(e ? e.UNMASKED_RENDERER_WEBGL : g.RENDERER) : 'none', wanted = ${JSON.stringify(options.gpu)};
gpu.textContent = 'GPU: ' + gpuName + (crossOriginIsolated ? '' : ' (the timer is coarse: not isolated)');
if (g) g.getExtension('WEBGL_lose_context').loseContext();
if (!gpuName.includes(wanted)) {
	go.hidden = true;
	log.textContent = 'This browser is not on the ' + wanted + ' GPU, so its times would not count. Open this page in the browser that is.';
}
go.onclick = async () => {
	go.hidden = true;
	try { await document.documentElement.requestFullscreen(); } catch (x) { log.textContent += 'not full screen: ' + x.message + '\\n'; }
	await new Promise(r => setTimeout(r, 1500));
	for (let i = 0; i < runs.length; i++) {
		await fetch('/begin', {method: 'POST', body: String(runs[i])});
		const frame = document.createElement('iframe');
		frame.src = '/' + runs[i] + '/index.html?' + query + (own[runs[i]] ? '&' + own[runs[i]] : '');
		const line = new Promise((done, fail) => {
			onmessage = m => done(m.data);
			setTimeout(() => fail(new Error('no line in 120 seconds')), 120000);
		});
		document.body.append(frame);
		frame.focus();
		try {
			const text = await line, r = JSON.parse(text);
			await fetch('/line', {method: 'POST', body: text});
			log.textContent += r.milestone + ': ' + r.frame_ms.mean + ' ms a frame, ' + r.frame_ms.p95 + ' at p95, ' + r.interval_ms.mean + ' between frames\\n';
		} catch (x) { log.textContent += 'run ' + (i + 1) + ': ' + x.message + '\\n'; }
		frame.remove();
		await new Promise(r => setTimeout(r, 1000));
	}
	if (document.fullscreenElement) await document.exitFullscreen();
	log.textContent += '\\nDone. This page can be closed.';
	await fetch('/end', {method: 'POST'});
};
</script>`;

const server = http.createServer((request, response) => {
	const headers = {'Cache-Control': 'no-store', 'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'require-corp',
		'Cross-Origin-Resource-Policy': 'same-origin'};
	const reply = (code, type, body) => { response.writeHead(code, Object.assign({'Content-Type': type}, headers)); response.end(body); };
	const name = decodeURIComponent(new URL(request.url, 'http://localhost').pathname);
	if (request.method === 'POST') {
		let body = '';
		request.on('data', part => body += part);
		request.on('end', () => {
			reply(204, 'text/plain');
			if (name === '/begin') { sent.clear(); now = Number(body); }
			else if (name === '/line') take(JSON.parse(body));
			else if (name === '/end') finish();
		});
		return;
	}
	if (name === '/') return reply(200, 'text/html', PAGE);
	const [, index, ...rest] = name.split('/');
	const root = directories[Number(index)], file = root && path.normalize(path.join(root, rest.join('/')));
	if (!root || !file.startsWith(root + path.sep) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) return reply(404, 'text/plain');
	sent.add(file);
	const bytes = fs.readFileSync(file);
	reply(200, TYPES[path.extname(file).toLowerCase()] || 'application/octet-stream', rest.join('/') === 'index.html'
		? bytes.toString().replace(/<script/, HOOK + '<script') : bytes);
});

function take(line) {
	Object.assign(line, sizes([...sent].sort()));
	if (own[now]) line.variant = own[now];
	const text = JSON.stringify(line);
	console.log(text);
	if (options.out) fs.appendFileSync(options.out, text + '\n');
	lines++;
	if (line.resolution[0] !== 1920 || line.resolution[1] !== 1080) {
		narrow++;
		console.error(`run ${lines} was drawn at ${line.resolution.slice(0, 2).join(' by ')}, not 1920 by 1080`);
	}
}

let tunnel = null;
function finish() {
	if (tunnel) tunnel.kill();
	console.error(`${lines} of ${runs.length} lines`);
	process.exit(lines === runs.length && !narrow ? 0 : 1);
}

// Through a tunnel, the server's own port is another, so that the page opens on the other machine alone.
server.listen(options.tunnel ? 0 : Number(options.port), '127.0.0.1', () => {
	if (options.tunnel) {
		tunnel = spawn('ssh', ['-N', '-o', 'BatchMode=yes', '-o', 'ExitOnForwardFailure=yes', '-o', 'ServerAliveInterval=15', '-R',
			`${options.port}:127.0.0.1:${server.address().port}`, options.tunnel], {stdio: ['ignore', 'inherit', 'inherit']});
		tunnel.on('exit', code => { console.error(`the tunnel to ${options.tunnel} closed (${code})`); process.exit(1); });
	}
	console.error(`open http://localhost:${options.port}/ ${options.tunnel ? 'on ' + options.tunnel : 'here'}, and press Start`);
	setTimeout(() => { console.error('no one finished the runs in time'); finish(); }, Number(options.timeout) * 1000);
});
