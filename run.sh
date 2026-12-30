#!/bin/bash
# Builds SetNhi.app with swiftc (Command Line Tools are enough) and launches it.
# Full compiler output is kept in build/build.log.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
exec > >(tee build/build.log) 2>&1
trap 'echo "BUILD FAILED (line $LINENO)"' ERR

APP=build/SetNhi.app
# Unchanged sources are not rebuilt: a new build would lose the Accessibility permission.
if [ -x "$APP/Contents/MacOS/SetNhi" ] && [ -z "$(find SetNhi run.sh -type f ! -name .DS_Store -newer "$APP/Contents/MacOS/SetNhi" | head -1)" ]; then
  pkill -x SetNhi || true
  open "$APP"
  echo "ALREADY BUILT: $PWD/$APP"
  exit 0
fi

sw_vers
xcrun swiftc --version

SRC=SetNhi
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

xcrun --sdk macosx swiftc -parse-as-library -swift-version 5 -O \
  -target "$(uname -m)-apple-macos13.0" \
  -framework AppKit -framework SwiftUI -framework ServiceManagement -framework IOKit \
  "$SRC"/*.swift -o "$APP/Contents/MacOS/SetNhi"

cp "$SRC"/Sprites/*.png "$APP/Contents/Resources/"

cp "$SRC/AppIcon.icns" "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>SetNhi</string>
<key>CFBundleIdentifier</key><string>com.tranlinh.setnhi</string>
<key>CFBundleName</key><string>Sét Nhí</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>3.1</string>
<key>CFBundleVersion</key><string>9</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

codesign --force --sign - "$APP"
pkill -x SetNhi || true
open "$APP"
echo "BUILD OK: $PWD/$APP"
