#!/bin/sh
set -eu
cd "$(dirname "$0")"
swift build -c release "$@"
bin_path="$(swift build -c release "$@" --show-bin-path)"
app="SoundShare.app"
icons=".build/SoundShare.iconset"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$icons"
swiftc Sources/SoundShare/SoundShareMark.swift Checks/DrawIcon.swift -o .build/draw-icon
.build/draw-icon "$icons"
iconutil -c icns "$icons" -o "$app/Contents/Resources/SoundShareIcon.icns"
# Replace the executable by rename so a running session retains its mapped file.
cp "$bin_path/SoundShare" "$app/Contents/MacOS/SoundShare.new"
mv -f "$app/Contents/MacOS/SoundShare.new" "$app/Contents/MacOS/SoundShare"
cp Info.plist "$app/Contents/Info.plist"
cp Brand/soundshare-animated.svg "$app/Contents/Resources/soundshare-animated.svg"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
mkdir -p dist
release="SoundShare-macOS-2.5-arm64"
ditto -c -k --sequesterRsrc --keepParent "$app" "dist/$release.zip"

# Build a drag-to-Applications installer disk image.
staging="$(mktemp -d .build/dmg.XXXXXXXX)"
ditto "$app" "$staging/$app"
ln -s /Applications "$staging/Applications"
hdiutil create -quiet -volname "SoundShare" -srcfolder "$staging" \
    -ov -format UDZO "dist/$release.dmg"
