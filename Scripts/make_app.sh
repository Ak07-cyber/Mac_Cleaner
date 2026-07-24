#!/bin/bash
# Assembles Mac Cleaner.app from the SwiftPM release binary.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Mac Cleaner.app"
BIN=".build/release/MacCleaner"

swift build -c release

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN" "$APP/Contents/MacOS/MacCleaner"

# icon
if [ ! -f build/AppIcon.icns ]; then
  swift Scripts/gen_icon.swift build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Mac Cleaner</string>
    <key>CFBundleDisplayName</key><string>Mac Cleaner</string>
    <key>CFBundleIdentifier</key><string>in.dreampi.maccleaner</string>
    <key>CFBundleVersion</key><string>0.3.0</string>
    <key>CFBundleShortVersionString</key><string>0.3.0</string>
    <key>CFBundleExecutable</key><string>MacCleaner</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>Local-only. Nothing leaves your Mac.</string>
    <key>NSDownloadsFolderUsageDescription</key>
    <string>Mac Cleaner lists old installer files (.dmg/.pkg) in Downloads so you can move them to Trash.</string>
    <key>NSDesktopFolderUsageDescription</key>
    <string>Mac Cleaner never scans your Desktop; macOS may ask anyway when sizing app data.</string>
    <key>NSDocumentsFolderUsageDescription</key>
    <string>Mac Cleaner never scans your Documents; macOS may ask anyway when sizing app data.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>Used once per admin clean to run the system authentication dialog.</string>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP"
echo "OK: $APP"
