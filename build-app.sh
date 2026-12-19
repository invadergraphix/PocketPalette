#!/bin/sh
set -eu
cd "$(dirname "$0")"
config=${BUILD_CONFIG:-debug}
swift build -c "$config"
bin=$(swift build -c "$config" --show-bin-path)
app="${APP_DIR:-.}/Pocket Palette.app"
version=${APP_VERSION:-1.0.0}
build=${APP_BUILD:-20}
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Assets/PocketPalette.icns Assets/B2-B.png "$app/Contents/Resources/"
legal="$app/Contents/Resources/Legal"
mkdir -p "$legal"
cp LICENSE.md LICENSE.ja.md BRAND_GUIDELINES.md BRAND_GUIDELINES.ja.md "$legal/"
cp "$bin/PocketPalette" "$app/Contents/MacOS/PocketPalette"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>PocketPalette</string>
<key>CFBundleIdentifier</key><string>local.pocketpalette.dev</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>ja</string></array>
<key>CFBundleName</key><string>Pocket Palette</string>
<key>CFBundleIconFile</key><string>PocketPalette.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$build</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"
