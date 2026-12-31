"""Makes bin/web/, served by any static server: the page, libwgf's web build, and the suite's assets that assets.txt lists.

    python3 libwgf/lich/build.py

WGF_HOME names the libwgf it is made with: an unpacked release, or a checkout's dist/."""
import os, shutil, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parent.parent / 'assets'
WEB = HERE / 'bin' / 'web'

if not os.environ.get('WGF_HOME'):
    sys.exit("WGF_HOME: name the libwgf to build with, an unpacked release or a checkout's dist/")
wgf = Path(os.environ['WGF_HOME'])
release = wgf / 'lib' / 'wasm32' / 'release'

files = {name: HERE / name for name in ('index.html', 'main.js')}
files |= {name: release / name for name in ('wgf-host.js', 'wgf-host.wasm')}
files |= {name: wgf / 'js' / name for name in ('wgf.js', 'wgf-typed.js')}
files |= {f'assets/{name}': ASSETS / name for name in (HERE / 'assets.txt').read_text(encoding='utf-8').split('\n') if name}

missing = [str(source) for source in files.values() if not source.is_file()]
if missing:
    sys.exit('missing: ' + ', '.join(missing))
if WEB.exists():
    shutil.rmtree(WEB)
for name, source in files.items():
    to = WEB / name
    to.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, to)
print(f"{WEB}: {len(files)} files, libwgf {(wgf / 'COMMIT').read_text().strip()[:8]}")
