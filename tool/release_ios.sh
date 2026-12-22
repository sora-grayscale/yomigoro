#!/usr/bin/env bash
# Build the unsigned iPhone IPA of a release tag on this Mac and add it, with
# sidestore.json, to the GitHub release. The same thing Build iOS does in
# GitHub Actions; for when that is down or too slow.
#
#   tool/release_ios.sh v2.13.0-ja.47
#
# Needs: Xcode with an iOS platform, gh logged in with write access, and the
# working tree checked out at the tag (the version comes from the tag name
# and pubspec.yaml, the code from the working tree). TMDB_KEY in the
# environment turns on posters, as the TMDB_KEY secret does in Actions.
set -euo pipefail

TAG="${1:-}"
if [[ -z "$TAG" ]]; then
  echo "usage: $0 <tag>  (e.g. v2.13.0-ja.47)" >&2
  exit 2
fi
cd "$(dirname "$0")/.."
REPO="$(gh repo view --json nameWithOwner --jq .nameWithOwner)"
FLUTTER=./submodules/flutter/bin/flutter

if [[ "$(git describe --tags --exact-match 2>/dev/null || true)" != "$TAG" ]]; then
  echo "the working tree is not at $TAG: run 'git switch --detach $TAG' first" >&2
  exit 1
fi
if ! gh release view "$TAG" --json tagName >/dev/null 2>&1; then
  echo "release $TAG does not exist yet; it is created by release_apk.yml when the tag is pushed" >&2
  exit 1
fi

# the same numbers as .github/workflows/build_ios.yml
UPSTREAM_BUILD="$(grep '^version:' pubspec.yaml | cut -d '+' -f2)"
BUILD_NAME="${TAG#v}"
BUILD_NUMBER="$((UPSTREAM_BUILD * 100 + ${TAG##*-ja.}))"
IPA="openreads-$TAG-unsigned.ipa"

echo "building $BUILD_NAME ($BUILD_NUMBER)"
"$FLUTTER" build ios --release --no-codesign \
  --build-name "$BUILD_NAME" --build-number "$BUILD_NUMBER" \
  --dart-define="TMDB_KEY=${TMDB_KEY:-}"

OUT=build/ipa
rm -rf "$OUT"
mkdir -p "$OUT/Payload"
cp -R build/ios/iphoneos/Runner.app "$OUT/Payload/"
(cd "$OUT" && /usr/bin/zip -qry "$IPA" Payload)
python3 tool/sidestore_source.py "$OUT/$IPA" "$TAG" --repo "$REPO" -o "$OUT/sidestore.json"

gh release upload "$TAG" "$OUT/$IPA" "$OUT/sidestore.json" --clobber
echo "added $IPA and sidestore.json to https://github.com/$REPO/releases/tag/$TAG"
