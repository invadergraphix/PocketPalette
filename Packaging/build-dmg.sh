#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export APP_VERSION=1.0.0 APP_BUILD=20 BUILD_CONFIG=release
mkdir -p .build dist
export APP_DIR="$(mktemp -d "$PWD/.build/dmg-stage-XXXXXX")"
tool=.build/dmg-env/bin/dmgbuild
if [ ! -x "$tool" ]; then
  python3 -m venv .build/dmg-env
  .build/dmg-env/bin/pip install dmgbuild==1.6.5
fi
./build-app.sh
swift Packaging/Background.swift "$APP_DIR/background" "$APP_VERSION"
out="dist/PocketPalette-$APP_VERSION-Preview-$APP_BUILD.dmg"
"$tool" -s Packaging/settings.py -D "base=$APP_DIR" "Pocket Palette" "$APP_DIR/test.dmg"
hdiutil verify "$APP_DIR/test.dmg"
mv "$APP_DIR/test.dmg" "$out"
shasum -a 256 "$out" > "$out.sha256"
