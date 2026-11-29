#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Info.plist")}"
DIST_DIR="$ROOT/dist"
APP_DIR="$ROOT/build/AirChalk.app"
ZIP_PATH="$DIST_DIR/AirChalk-${VERSION}-macos.zip"
DMG_PATH="$DIST_DIR/AirChalk-${VERSION}-macos.dmg"

cd "$ROOT"
BUNDLE_VERSION="$VERSION" "$ROOT/scripts/build-app.sh" release

rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR"

echo "Creating ZIP archive..."
ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_PATH"

echo "Creating DMG installer..."
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
cp -R "$APP_DIR" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "AirChalk ${VERSION}" -srcfolder "$STAGING" -ov -format UDZO "$DMG_PATH" >/dev/null

echo "Generating SHA-256 checksums..."
(cd "$DIST_DIR" && shasum -a 256 "$(basename "$ZIP_PATH")" "$(basename "$DMG_PATH")" > SHA256SUMS.txt)
cat "$DIST_DIR/SHA256SUMS.txt"
