#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="${1:-$ROOT/build/AirChalk.app}"
BIN_PATH="$APP_DIR/Contents/MacOS/AirChalk"

echo "[1/5] Validating Info.plist..."
plutil -lint "$APP_DIR/Contents/Info.plist"

echo "[2/5] Validating bundle layout, icon & audio resources..."
test -x "$BIN_PATH"
test -f "$APP_DIR/Contents/Resources/AppIcon.icns"
test -f "$APP_DIR/Contents/Resources/shutter.wav"

echo "[3/5] Verifying code signature..."
codesign --verify --deep --strict "$APP_DIR"

echo "[4/5] Running open-source naming hygiene audit..."
if grep -rniE "presentify|rampatra|softal" "$ROOT/Sources" "$ROOT/Tests" "$ROOT/Info.plist" "$ROOT/Package.swift" "$ROOT/.github" "$ROOT/AGENTS.md" "$ROOT/CLAUDE.md" "$ROOT/README.md" "$ROOT/README_zh.md" "$ROOT/CONTRIBUTING.md" "$ROOT/CHANGELOG.md" "$ROOT/SECURITY.md" "$ROOT/docs" 2>/dev/null; then
  echo "ERROR: Unintended third-party reference found in project files." >&2
  exit 1
fi
if strings "$BIN_PATH" | grep -iE "presentify|rampatra|softal" >/dev/null 2>&1; then
  echo "ERROR: Unintended third-party string found in compiled binary." >&2
  exit 1
fi
echo "Hygiene audit: CLEAN"

echo "[5/5] Performing live launch health check..."
pkill -f "AirChalk.app/Contents/MacOS/AirChalk" 2>/dev/null || true
sleep 0.3
open -n "$APP_DIR"
sleep 2.0
PID="$(pgrep -f "AirChalk.app/Contents/MacOS/AirChalk" | head -n 1 || true)"
if [[ -z "$PID" ]]; then
  echo "ERROR: AirChalk failed to stay running after launch." >&2
  exit 1
fi
echo "AirChalk live PID: $PID (healthy)"
kill "$PID" 2>/dev/null || true
sleep 0.5
echo "Smoke test PASSED."
