#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${1:-debug}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
APP_DIR="$ROOT/build/AirChalk.app"
ICON_PATH="$ROOT/Resources/AppIcon.icns"

cd "$ROOT"

if [[ ! -f "$ICON_PATH" ]]; then
  swift "$ROOT/scripts/generate-icon.swift" "$ICON_PATH"
fi

swift build -c "$CONFIG"
BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)/AirChalk"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/AirChalk"
cp "$ROOT/Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$ICON_PATH" "$APP_DIR/Contents/Resources/AppIcon.icns"
printf "APPL????" > "$APP_DIR/Contents/PkgInfo"

plutil -lint "$APP_DIR/Contents/Info.plist" >/dev/null
codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"
echo "Built & verified: $APP_DIR ($CONFIG)"
