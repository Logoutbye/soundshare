#!/bin/sh
set -eu
cd "$(dirname "$0")"
swift build -c release "$@"
bin_path="$(swift build -c release "$@" --show-bin-path)"
app="ShareSound.app"
icons=".build/ShareSound.iconset"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$icons"
swiftc Sources/ShareSound/ShareSoundMark.swift Checks/DrawIcon.swift -o .build/draw-icon
.build/draw-icon "$icons"
iconutil -c icns "$icons" -o "$app/Contents/Resources/ShareSoundIcon.icns"
# Replace the executable by rename so a running session retains its mapped file.
cp "$bin_path/ShareSound" "$app/Contents/MacOS/ShareSound.new"
mv -f "$app/Contents/MacOS/ShareSound.new" "$app/Contents/MacOS/ShareSound"
cp Info.plist "$app/Contents/Info.plist"
cp Brand/sharesound-animated.svg "$app/Contents/Resources/sharesound-animated.svg"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
mkdir -p dist
release="ShareSound-macOS-2.5-arm64"
ditto -c -k --sequesterRsrc --keepParent "$app" "dist/$release.zip"

# Build a drag-to-Applications installer disk image.
staging="$(mktemp -d .build/dmg.XXXXXXXX)"
ditto "$app" "$staging/$app"
ln -s /Applications "$staging/Applications"
hdiutil create -quiet -volname "ShareSound" -srcfolder "$staging" \
    -ov -format UDZO "dist/$release.dmg"
