#!/bin/bash
# Packs the Windows edition (corgi and cat only): installer, sources and sprites into dist/CorgiCursor-Windows.zip.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
ROOT="$TMP/CorgiCursor-Windows"
mkdir -p "$ROOT/sprites" dist
cp -R windows/src windows/*.bat windows/*.ps1 windows/app.manifest windows/corgi.ico windows/thumbs.png windows/cat_thumbs.png "$ROOT/"
CC=(cc); command -v xcrun >/dev/null && CC=(xcrun --sdk macosx clang)
"${CC[@]}" -O3 tools/png_slim.c -o "$TMP/slim" -lz
(cd SetNhi/Sprites && ls *.png | grep -v '^bot_\|thumbs\|hero_\|look\|_down\|boxed\|lion\|fx_more') | xargs -P "$(getconf _NPROCESSORS_ONLN)" -I{} "$TMP/slim" "SetNhi/Sprites/{}" "$ROOT/sprites/{}"
rm -f dist/CorgiCursor-Windows.zip
(cd "$TMP" && zip -qrX - CorgiCursor-Windows -x '*.DS_Store') > dist/CorgiCursor-Windows.zip
ls -la dist/CorgiCursor-Windows.zip
