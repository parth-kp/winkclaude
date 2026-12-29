#!/bin/bash
# Builds dist/WinkClaude.app and dist/WinkClaude.dmg for Apple silicon and Intel.
set -euo pipefail
cd "$(dirname "$0")/.."
version=${WINK_VERSION:-1.0.0}
app=dist/WinkClaude.app
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
pids=()
for a in arm64 x86_64; do swift build -c release --triple $a-apple-macosx14.0 --scratch-path .build/$a >"$work/$a.log" 2>&1 & pids+=($!); done
for p in "${pids[@]}"; do wait "$p" || { grep -h error: "$work"/*.log; exit 1; }; done
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
join() { lipo -create $(for a in arm64 x86_64; do echo "$(swift build -c release --triple $a-apple-macosx14.0 --scratch-path .build/$a --show-bin-path)/$1"; done) -output "$2"; strip -x "$2"; }
join WinkClaude "$app/Contents/MacOS/WinkClaude"
join WinkHook "$app/Contents/MacOS/wink-hook"
cp Resources/*.m4a THIRD-PARTY.md "$app/Contents/Resources/"
swift scripts/icon.swift "$work/WinkClaude.iconset"
iconutil -c icns "$work/WinkClaude.iconset" -o "$app/Contents/Resources/WinkClaude.icns"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>app.winkclaude.mac</string>
<key>CFBundleName</key><string>WinkClaude</string>
<key>CFBundleExecutable</key><string>WinkClaude</string>
<key>CFBundleIconFile</key><string>WinkClaude</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSAppleEventsUsageDescription</key><string>WinkClaude uses this to take you to the right terminal tab when you click a session.</string>
</dict></plist>
PLIST
codesign --force --sign - --identifier app.winkclaude.mac.hook "$app/Contents/MacOS/wink-hook"
codesign --force --sign - --identifier app.winkclaude.mac "$app"
codesign --verify --strict --deep "$app"
mkdir "$work/dmg"; cp -R "$app" "$work/dmg/"; ln -s /Applications "$work/dmg/Applications"
cp "dmg/If macOS blocks WinkClaude.txt" "$work/dmg/"
cp dmg/DS_Store "$work/dmg/.DS_Store"
cp dmg/background.tiff "$work/dmg/.background.tiff"
hdiutil create -quiet -volname WinkClaude -srcfolder "$work/dmg" -format ULFO -ov dist/WinkClaude.dmg
du -sh "$app" dist/WinkClaude.dmg
