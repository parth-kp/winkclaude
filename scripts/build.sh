#!/bin/bash
# Builds dist/WinkClaude.app and dist/WinkClaude.dmg for Apple silicon and Intel.
# With WINK_KEYS set, signs with the certificate in that folder instead of ad hoc. macOS then
# recognises an update as the same app and keeps its permissions.
set -euo pipefail
cd "$(dirname "$0")/.."
version=${WINK_VERSION:-1.3.0}
build=${WINK_BUILD:-5}
out=${WINK_OUT:-dist}
app=$out/WinkClaude.app
work=$(mktemp -d)
trap 'security delete-keychain "$work/k.keychain-db" 2>/dev/null || true; rm -rf "$work"' EXIT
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
<key>CFBundleVersion</key><string>$build</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSAppleEventsUsageDescription</key><string>WinkClaude uses this to take you to the right terminal tab when you click a session.</string>
</dict></plist>
PLIST
if [ -n "${WINK_KEYS:-}" ]; then
  k="$work/k.keychain-db"
  security create-keychain -p x "$k"
  security unlock-keychain -p x "$k"
  security import "$WINK_KEYS/mac-signing.p12" -k "$k" -P "$(cat "$WINK_KEYS/mac-signing-password.txt")" -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple: -s -k x "$k" >/dev/null
  id=$(security find-identity "$k" | awk '/WinkClaude Updates/{print $2; exit}')
  # codesign only looks in listed keychains. A home of its own keeps your list as it is.
  mkdir -p "$work/home/Library/Preferences"
  HOME="$work/home" security list-keychains -d user -s "$k"
  sign() { HOME="$work/home" codesign --force --sign "$id" --keychain "$k" --timestamp=none --identifier "$1" "$2"; }
else
  sign() { codesign --force --sign - --identifier "$1" "$2"; }
fi
sign app.winkclaude.mac.hook "$app/Contents/MacOS/wink-hook"
sign app.winkclaude.mac "$app"
codesign --verify --strict --deep "$app"
mkdir "$work/dmg"; cp -R "$app" "$work/dmg/"; ln -s /Applications "$work/dmg/Applications"
cp "dmg/If macOS blocks WinkClaude.txt" "$work/dmg/"
cp dmg/DS_Store "$work/dmg/.DS_Store"
cp dmg/background.tiff "$work/dmg/.background.tiff"
hdiutil create -quiet -volname WinkClaude -srcfolder "$work/dmg" -format ULFO -ov "$out/WinkClaude.dmg"
du -sh "$app" "$out/WinkClaude.dmg"
