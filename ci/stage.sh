#!/bin/bash
# stage.sh <main swift> <name>: builds the app with another entry point
set -e
rm -rf w; mkdir -p w shots $2.app/Contents/MacOS $2.app/Contents/Resources
cp SetNhi/*.swift w/; cp $1 w/Stage.swift
sed -i '' 's/^@main$//; s/^enum Main {/enum OldMain {/' w/AppDelegate.swift
for f in AppDelegate Director SheetStore InputWatcher; do [ -f w/$f.swift ] && sed -i '' 's/private(set) //; s/private //' w/$f.swift; done
[ -n "$NOAX" ] && sed -i '' 's/static var isAllowed: Bool {/static var isAllowed: Bool { return false; /' w/DeleteWatcher.swift
xcrun --sdk macosx swiftc -parse-as-library -swift-version 5 -O -target "$(uname -m)-apple-macos13.0" -framework AppKit -framework SwiftUI -framework ServiceManagement -framework IOKit w/*.swift -o $2.app/Contents/MacOS/$2 2>&1 | grep -v "^ *|\|^ *[0-9]* |" | head -40 || true
cp SetNhi/Sprites/*.png $2.app/Contents/Resources/
printf '<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleExecutable</key><string>'$2'</string><key>CFBundleIdentifier</key><string>com.example.'$2'</string><key>LSUIElement</key><true/></dict></plist>' > $2.app/Contents/Info.plist
