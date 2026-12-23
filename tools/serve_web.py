"""Serves a milestone's built page for looking at while it is worked on.

    python3 tools/serve_web.py DIRECTORY [--port 8000] [--address 127.0.0.1]

Browsers are told never to keep a copy, and an open page reloads itself about a second after a build has changed its code (.html, .js,
.mjs, .wasm). The reload script is added to the HTML as it is sent, so the files on disk stay as they were built. --address 0.0.0.0
serves the local network too. A timed run is served by run_web.cjs, without the reload script."""
import argparse, functools, http.server, os, threading, time

CODE = ('.html', '.js', '.mjs', '.wasm')
SCRIPT = b"""<script>{
let built = null;
new EventSource('/__built').onmessage = e => { if (built !== null && built !== e.data) location.reload(); built = e.data; };
}</script>"""
built = ''


def stamp(directory):
    """Returns the page's code files' newest time and their total size."""
    newest = total = 0
    for folder, _, names in os.walk(directory):
        for name in names:
            if name.endswith(CODE):
                try:
                    s = os.stat(os.path.join(folder, name))
                except FileNotFoundError:
                    continue
                newest, total = max(newest, s.st_mtime_ns), total + s.st_size
    return f'{newest}-{total}'


def watch(directory):
    """Publishes a build once its files have stayed the same for a second."""
    global built
    last = built
    since = time.monotonic()
    while True:
        time.sleep(.25)
        now = stamp(directory)
        if now != last:
            last, since = now, time.monotonic()
        elif now != built and time.monotonic() - since >= 1:
            built = now


class Handler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        path = self.path.split('?')[0]
        if path == '/__built':
            return self.stream()
        file = self.translate_path(path)
        if os.path.isdir(file):
            file = os.path.join(file, 'index.html')
        if not file.endswith('.html') or not os.path.isfile(file):
            return super().do_GET()
        with open(file, 'rb') as f:
            body = f.read()
        at = body.lower().rfind(b'</body>')
        body = body + SCRIPT if at < 0 else body[:at] + SCRIPT + body[at:]
        self.send_response(200)
        self.send_header('Content-Type', 'text/html; charset=utf-8')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def stream(self):
        self.send_response(200)
        self.send_header('Content-Type', 'text/event-stream')
        self.end_headers()
        sent, at = None, 0
        try:
            while True:
                if built != sent:
                    sent, at = built, time.monotonic()
                    self.wfile.write(f'data: {sent}\n\n'.encode())
                elif time.monotonic() - at > 15:
                    # A comment, so a closed page's connection is noticed.
                    at = time.monotonic()
                    self.wfile.write(b':\n\n')
                time.sleep(.25)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def send_head(self):
        # Answered in full, so a copy kept before is replaced.
        for name in ('If-Modified-Since', 'If-None-Match'):
            del self.headers[name]
        return super().send_head()

    def end_headers(self):
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Cross-Origin-Opener-Policy', 'same-origin')
        self.send_header('Cross-Origin-Embedder-Policy', 'require-corp')
        super().end_headers()


def main():
    global built
    parser = argparse.ArgumentParser(description='Serves a built page, reloading it after each build.')
    parser.add_argument('directory')
    parser.add_argument('--port', type=int, default=8000)
    parser.add_argument('--address', default='127.0.0.1')
    a = parser.parse_args()
    if not os.path.isfile(os.path.join(a.directory, 'index.html')):
        parser.error(f"{a.directory} doesn't contain index.html")
    built = stamp(a.directory)
    threading.Thread(target=watch, args=(a.directory,), daemon=True).start()
    print(f'serving {a.directory} at http://{a.address}:{a.port}/', flush=True)
    http.server.ThreadingHTTPServer((a.address, a.port), functools.partial(Handler, directory=a.directory)).serve_forever()


if __name__ == '__main__':
    main()
