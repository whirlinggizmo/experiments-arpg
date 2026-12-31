// Runs a milestone's page once and completes its measurement line (docs/MEASUREMENTS.md) with the page's sizes.
//
//   node tools/run_web.cjs DIRECTORY [--query measure=1] [--machine desk] [--out results.jsonl] [--timeout 180]
//       [--width 1920] [--height 1080] [--angle A] [--headed]
//
// It serves DIRECTORY on 127.0.0.1, on a port the system selects, cross-origin isolated (COOP same-origin, COEP require-corp), so
// every file the page fetches is the directory's. It opens index.html?QUERY in Chromium and waits for the page's line:
// the last console line that is a JSON object with a "suite" field. It then gzips at level 9 each file the page fetched from the
// directory and adds two fields: code_gzip, the page, its scripts and its WebAssembly (.html, .js, .mjs, .wasm), and assets_gzip,
// every other file. It prints the line, and appends it to --out when given. --machine is added to the query as machine=NAME.
//
// Chromium is Playwright's: the package ARPG_PLAYWRIGHT names, or the playwright package Node resolves. The page runs headless,
// off screen, unless --headed is given, which opens a window on the display. --angle is ANGLE's
// back end: vulkan headless unless it is given, and Chromium's own choice in a window, where vulkan may have the page composited
// in software, and its canvas read back each frame. The exit code is 0 when the line arrived, 1 otherwise.
'use strict';
const path = require('path'), http = require('http'), fs = require('fs'), zlib = require('zlib');

const CODE = new Set(['.html', '.js', '.mjs', '.wasm']);
const TYPES = {'.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.wasm': 'application/wasm', '.png': 'image/png',
	'.jpg': 'image/jpeg', '.json': 'application/json', '.glb': 'model/gltf-binary', '.gltf': 'model/gltf+json', '.bin': 'application/octet-stream',
	'.svg': 'image/svg+xml', '.ogg': 'audio/ogg', '.wav': 'audio/wav', '.ktx2': 'image/ktx2'};

// Reads the command line: one directory, options with a value, and --headed.
function readArguments(argv) {
	const options = {query: 'measure=1', machine: null, out: null, timeout: '180', width: '1920', height: '1080', angle: null, headed: false};
	let directory = null;
	for (let i = 0; i < argv.length; i++) {
		const arg = argv[i];
		if (arg === '--headed') options.headed = true;
		else if (arg.startsWith('--') && arg.slice(2) in options && i + 1 < argv.length) options[arg.slice(2)] = argv[++i];
		else if (!arg.startsWith('--') && directory === null) directory = arg;
		else throw new Error(`unknown argument ${arg}; usage: node tools/run_web.cjs DIRECTORY [--query Q] [--machine M] [--out FILE] `
			+ '[--timeout S] [--width W] [--height H] [--angle A] [--headed]');
	}
	if (directory === null) throw new Error('the page\'s directory is required: node tools/run_web.cjs DIRECTORY');
	if (!fs.existsSync(path.join(directory, 'index.html'))) throw new Error(`${directory} doesn't contain index.html`);
	return {directory: path.resolve(directory), options};
}

// Serves the directory, noting each file sent.
function serve(root, sent) {
	const server = http.createServer((request, response) => {
		let name = decodeURIComponent(new URL(request.url, 'http://localhost').pathname);
		if (name.endsWith('/')) name += 'index.html';
		const file = path.normalize(path.join(root, name));
		if (!file.startsWith(root + path.sep) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) {
			response.writeHead(404);
			response.end();
			return;
		}
		sent.add(file);
		// Cross-origin isolated, so the page's performance.now() is precise to microseconds rather than a tenth of a millisecond.
		response.writeHead(200, {'Content-Type': TYPES[path.extname(file).toLowerCase()] || 'application/octet-stream', 'Cache-Control': 'no-store',
			'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'require-corp'});
		fs.createReadStream(file).pipe(response);
	});
	return new Promise(resolve => server.listen(0, '127.0.0.1', () => resolve(server)));
}

// Sums the files' sizes gzipped at level 9, as code and as assets.
function sizes(files) {
	let code = 0, assets = 0;
	for (const file of files) {
		const bytes = zlib.gzipSync(fs.readFileSync(file), {level: 9}).length;
		if (CODE.has(path.extname(file).toLowerCase())) code += bytes;
		else assets += bytes;
	}
	return {code_gzip: code, assets_gzip: assets};
}

async function main() {
	const {directory, options} = readArguments(process.argv.slice(2));
	const {chromium} = require(process.env.ARPG_PLAYWRIGHT || 'playwright');
	const sent = new Set();
	const server = await serve(directory, sent);
	const query = [options.query, options.machine ? `machine=${encodeURIComponent(options.machine)}` : ''].filter(q => q).join('&');
	const url = `http://127.0.0.1:${server.address().port}/index.html${query ? '?' + query : ''}`;
	// A session bus lets Chromium reach the desktop's portals, so the page's process is kept off it.
	const env = Object.assign({}, process.env);
	delete env.DBUS_SESSION_BUS_ADDRESS;
	const angle = options.angle || (options.headed ? null : 'vulkan');
	const browser = await chromium.launch({headless: !options.headed, env,
		args: ['--no-sandbox', '--mute-audio', '--autoplay-policy=no-user-gesture-required', ...(angle ? [`--use-angle=${angle}`] : [])]});
	let line = null;
	try {
		const page = await browser.newPage({viewport: {width: Number(options.width), height: Number(options.height)}});
		let found;
		const arrived = new Promise(resolve => found = resolve);
		page.on('pageerror', e => console.error('page error: ' + e.message));
		page.on('console', message => {
			const text = message.text();
			if (text.startsWith('{')) {
				try {
					const parsed = JSON.parse(text);
					if (parsed && typeof parsed === 'object' && 'suite' in parsed) found(parsed);
					return;
				} catch (e) { /* a line that isn't JSON is printed below */ }
			}
			if (message.type() === 'error') console.error('console: ' + text);
		});
		await page.goto(url);
		line = await Promise.race([arrived, new Promise(resolve => setTimeout(() => resolve(null), Number(options.timeout) * 1000))]);
	} finally {
		await browser.close();
		server.close();
	}
	if (line === null) {
		console.error(`the page didn't print its line in ${options.timeout} seconds: ${url}`);
		return 1;
	}
	Object.assign(line, sizes([...sent].sort()));
	const text = JSON.stringify(line);
	console.log(text);
	if (options.out) fs.appendFileSync(options.out, text + '\n');
	return 0;
}

module.exports = {sizes, TYPES};
if (require.main === module)
	main().then(code => process.exit(code)).catch(e => { console.error(e.stack || String(e)); process.exit(1); });
