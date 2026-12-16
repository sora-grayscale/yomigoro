#!/bin/sh
set -eu
cd "$(dirname "$0")"
out=build/site
mkdir -p "$out"
# Never deploy stray files from a previous build or a local test.
sources="_headers app.js catalog.js index.html isbn.js manifest.webmanifest reader.js search.js style.css sw.js"
allowed="$sources icon.png wasm_exec.js license.txt go-license.txt reader.wasm"
if [ -L "$out" ]; then exit 1; fi
for file in "$out"/* "$out"/.[!.]* "$out"/..?*; do
  if [ -L "$file" ]; then echo "Unexpected link: $file" >&2; exit 1; fi
  [ -e "$file" ] || continue
  ok=false
  for name in $allowed; do
    if [ "$file" = "$out/$name" ] && [ -f "$file" ]; then ok=true; fi
  done
  if [ "$ok" != true ]; then echo "Unexpected public file: $file" >&2; exit 1; fi
done
for name in $sources; do cp "site/$name" "$out/"; done
cp ../LICENSE "$out/license.txt"
cp ../assets/icons/gplay-icon.png "$out/icon.png"
root=$(go env GOROOT)
cp "$root/lib/wasm/wasm_exec.js" "$out/"
license="$root/LICENSE"
[ -f "$license" ] || license="$root/../LICENSE"
cp "$license" "$out/go-license.txt"
GOOS=js GOARCH=wasm go build -trimpath -ldflags="-s -w" -o "$out/reader.wasm" ./cmd/reader
version=$(cksum "$out"/* | cksum | cut -d' ' -f1)
sed "s/__VERSION__/$version/" site/sw.js > "$out/sw.js"
