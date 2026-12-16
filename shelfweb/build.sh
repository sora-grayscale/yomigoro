#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p build/site
cp site/* build/site/
cp ../assets/icons/gplay-icon.png build/site/icon.png
root=$(go env GOROOT)
cp "$root/lib/wasm/wasm_exec.js" build/site/
license="$root/LICENSE"
[ -f "$license" ] || license="$root/../LICENSE"
cp "$license" build/site/go-license.txt
GOOS=js GOARCH=wasm go build -trimpath -ldflags="-s -w" -o build/site/reader.wasm ./cmd/reader
if [ -f site/sw.js ]; then
  version=$(cksum build/site/* | cksum | cut -d' ' -f1)
  sed "s/__VERSION__/$version/" site/sw.js > build/site/sw.js
fi
