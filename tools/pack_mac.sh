#!/bin/bash
# Builds the Mac app for Apple silicon and Intel and packs it with a short guide into dist/SetNhi-Mac.zip.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
ROOT="$TMP/SetNhi-Mac"; APP="$ROOT/SetNhi.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" dist
for arch in arm64 x86_64; do
  xcrun --sdk macosx swiftc -parse-as-library -swift-version 5 -O -target "$arch-apple-macos13.0" \
    -framework AppKit -framework SwiftUI -framework ServiceManagement -framework IOKit \
    SetNhi/*.swift -o "$TMP/SetNhi-$arch" &
done
for job in $(jobs -p); do wait "$job"; done
lipo -create "$TMP/SetNhi-arm64" "$TMP/SetNhi-x86_64" -output "$APP/Contents/MacOS/SetNhi"
cp SetNhi/Sprites/*.png SetNhi/AppIcon.icns "$APP/Contents/Resources/"
# The same Info.plist as run.sh writes.
sed -n "/<<'PLIST'/,/^PLIST\$/p" run.sh | sed '1d;$d' > "$APP/Contents/Info.plist"
plutil -lint -s "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
cp tools/install_mac.txt "$ROOT/HUONG-DAN-CAI.txt"
ditto -c -k --norsrc --keepParent "$ROOT" "$TMP/out.zip"
mv -f "$TMP/out.zip" dist/SetNhi-Mac.zip
ls -la dist/SetNhi-Mac.zip
