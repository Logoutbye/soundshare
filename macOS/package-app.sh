#!/bin/bash
set -e

cd "$(dirname "$0")"

APP="build/SoundShare.app"
CONTENTS="$APP/Contents"
ICONS=".build/SoundShare.iconset"

echo "Building SoundShare..."
swift build -c release

echo "Creating app bundle..."
rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS"
mkdir -p "$CONTENTS/Resources" "$ICONS"

cp .build/release/SoundShare "$CONTENTS/MacOS/SoundShare"
swiftc Sources/SoundShare/SoundShareMark.swift Checks/DrawIcon.swift -o .build/draw-icon
.build/draw-icon "$ICONS"
iconutil -c icns "$ICONS" -o "$CONTENTS/Resources/SoundShareIcon.icns"

cat > "$CONTENTS/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>SoundShare</string>
    <key>CFBundleIdentifier</key>
    <string>com.soundshare.app</string>
    <key>CFBundleName</key>
    <string>SoundShare</string>
    <key>CFBundleDisplayName</key>
    <string>SoundShare</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleIconFile</key>
    <string>SoundShareIcon</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

echo "Signing app..."
codesign --force --deep --sign - "$APP"

echo "Done: $APP"
