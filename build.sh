#!/bin/bash
# Compile et assemble MacroPadStudio.app
set -e
cd "$(dirname "$0")"
swift build -c release
APP=MacroPadStudio.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
cp .build/release/MacroPadStudio "$APP/Contents/MacOS/"
mkdir -p "$APP/Contents/Resources"
cp Icon/AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>MacroPad Studio</string>
<key>CFBundleDisplayName</key><string>MacroPad Studio</string>
<key>CFBundleIdentifier</key><string>local.macropadstudio</string>
<key>CFBundleExecutable</key><string>MacroPadStudio</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PL
SIGN_ID="${SIGN_ID:--}"
codesign --force --sign "$SIGN_ID" "$APP" >/dev/null 2>&1 || codesign --force --sign - "$APP"
echo "OK → $PWD/$APP"
