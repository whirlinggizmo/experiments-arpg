#!/bin/sh
# Makes bin/web/, served by any static server: the page, libwgf's web build from $WGF_HOME, and the suite's assets that assets.txt lists.
set -e
cd "$(dirname "$0")"
: "${WGF_HOME:?name the libwgf to build against, an unpacked release or the dist/ of a checkout}"
rm -rf bin/web
mkdir -p bin/web/assets
cp index.html main.js "$WGF_HOME"/lib/wasm32/release/wgf-host.js "$WGF_HOME"/lib/wasm32/release/wgf-host.wasm "$WGF_HOME"/js/wgf.js "$WGF_HOME"/js/wgf-typed.js bin/web/
while read -r file; do
    mkdir -p "bin/web/assets/$(dirname "$file")"
    cp "../../assets/$file" "bin/web/assets/$file"
done < assets.txt
echo "bin/web: libwgf $(cut -c1-8 "$WGF_HOME/COMMIT")"
