#!/bin/zsh
# Builds Pier.app into ./build (release, ad-hoc signed).
set -e
cd "$(dirname "$0")/.."
swift build -c release
APP=build/Pier.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Pier "$APP/Contents/MacOS/Pier"
ICONSET=build/Pier.iconset
rm -rf "$ICONSET"
swift scripts/make-icon.swift "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/Pier.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Pier</string>
  <key>CFBundleDisplayName</key><string>Pier</string>
  <key>CFBundleIdentifier</key><string>app.pier.dock</string>
  <key>CFBundleExecutable</key><string>Pier</string>
  <key>CFBundleIconFile</key><string>Pier</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSCalendarsFullAccessUsageDescription</key><string>Pier zeigt deine nächsten Termine im Dock.</string>
  <key>NSRemindersFullAccessUsageDescription</key><string>Pier zeigt offene Erinnerungen und lässt dich sie abhaken.</string>
  <key>NSAppleEventsUsageDescription</key><string>Pier steuert Musik/Spotify, Dunkelmodus und den Papierkorb.</string>
</dict></plist>
PLIST
# Stable signature so macOS keeps granted permissions across rebuilds (ad-hoc changes every build).
SIGN_DIR="$HOME/Library/Application Support/PierSigning"
KC="$SIGN_DIR/pier-signing.keychain-db"
if [[ -f "$KC" ]]; then
  security unlock-keychain -p "$(cat "$SIGN_DIR/keychain-password")" "$KC"
  codesign --force --deep --sign "Pier Local Signing" --keychain "$KC" "$APP"
else
  codesign --force --deep --sign - "$APP"
fi
echo "Fertig: $PWD/$APP"
