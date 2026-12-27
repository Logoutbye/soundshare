#!/bin/bash
set -e

cd "$(dirname "$0")"

APP="build/ShareSound.app"
CONTENTS="$APP/Contents"

echo "Building ShareSound..."
swift build -c release

echo "Creating app bundle..."
rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS"
mkdir -p "$CONTENTS/Resources"

cp .build/release/ShareSound "$CONTENTS/MacOS/ShareSound"
cp ../ShareSound.icns "$CONTENTS/Resources/AppIcon.icns"

cat > "$CONTENTS/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>ShareSound</string>
    <key>CFBundleIdentifier</key>
    <string>com.sharesound.app</string>
    <key>CFBundleName</key>
    <string>ShareSound</string>
    <key>CFBundleDisplayName</key>
    <string>ShareSound</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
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
