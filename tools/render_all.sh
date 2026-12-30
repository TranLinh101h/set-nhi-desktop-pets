#!/bin/bash
# Bakes every sprite sheet from code. Needs only a C compiler, takes a few minutes.
#   robot_render.c  Set Nhi and the bugs (bot_*.png)
#   pets_render.c   corgi and cat, also the stills of the Windows control panel
#   fx_render.c     effect icons (fx.png)
set -euo pipefail
cd "$(dirname "$0")"
OUT=${1:-../SetNhi/Sprites}
mkdir -p "$OUT"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
CC=(cc); command -v xcrun >/dev/null && CC=(xcrun --sdk macosx clang)
for part in robot pets fx; do "${CC[@]}" -O3 -march=native -ffast-math ${part}_render.c -o "$TMP/$part" -lm -lz; done
"$TMP/fx" "$OUT/fx.png"
"$TMP/fx" "$OUT/fx_more.png" more
"$TMP/fx" "$OUT/fx_fun.png" fun
"$TMP/pets" thumbs ../windows/thumbs.png
"$TMP/pets" cat_thumbs ../windows/cat_thumbs.png
cp ../windows/thumbs.png ../windows/cat_thumbs.png "$OUT/"
"$TMP/robot" thumbs "$OUT/bot_thumbs.png"
CORES=$(getconf _NPROCESSORS_ONLN)
"$TMP/pets" | xargs -P "$CORES" -I{} "$TMP/pets" {} "$OUT/{}.png"
"$TMP/robot" | xargs -P "$CORES" -I{} "$TMP/robot" {} "$OUT/bot_{}.png"
