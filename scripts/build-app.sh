#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${1:-debug}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
APP_DIR="$ROOT/build/AirChalk.app"
ICON_PATH="$ROOT/Resources/AppIcon.icns"
SHUTTER_PATH="$ROOT/Resources/shutter.wav"

cd "$ROOT"

if [[ ! -f "$ICON_PATH" ]]; then
  swift "$ROOT/scripts/generate-icon.swift" "$ICON_PATH"
fi

if [[ ! -f "$SHUTTER_PATH" ]]; then
  swift "$ROOT/scripts/generate-shutter.swift" "$SHUTTER_PATH"
fi

swift build -c "$CONFIG"
BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)/AirChalk"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/AirChalk"
cp "$ROOT/Info.plist" "$APP_DIR/Contents/Info.plist"
if [[ -n "${BUNDLE_VERSION:-}" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $BUNDLE_VERSION" "$APP_DIR/Contents/Info.plist"
fi
cp "$ICON_PATH" "$APP_DIR/Contents/Resources/AppIcon.icns"
cp "$SHUTTER_PATH" "$APP_DIR/Contents/Resources/shutter.wav"
printf "APPL????" > "$APP_DIR/Contents/PkgInfo"

plutil -lint "$APP_DIR/Contents/Info.plist" >/dev/null
if [[ "$SIGN_IDENTITY" == "-" ]]; then
  codesign --force --deep --sign "-" "$APP_DIR"
else
  codesign --force --deep --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP_DIR"
fi
codesign --verify --deep --strict "$APP_DIR"
echo "Built & verified: $APP_DIR ($CONFIG)"
