#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_ARG="${1:-$ROOT/build/AirChalk.app}"
NO_LAUNCH="${2:-}"
APP_DIR="$(cd "$(dirname "$APP_ARG")" && pwd)/$(basename "$APP_ARG")"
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
set +e
grep -rniE "presentify|rampatra|softal" --exclude=smoke-test.sh --exclude=Makefile \
  "$ROOT/Sources" "$ROOT/Tests" "$ROOT/scripts" "$ROOT/docs" \
  "$ROOT/Info.plist" "$ROOT/Package.swift" "$ROOT/LICENSE" "$ROOT/.github" \
  "$ROOT/AGENTS.md" "$ROOT/CLAUDE.md" "$ROOT/README.md" "$ROOT/README_zh.md" \
  "$ROOT/CONTRIBUTING.md" "$ROOT/CHANGELOG.md" "$ROOT/SECURITY.md"
GREP_RC=$?
set -e
if [[ $GREP_RC -eq 0 ]]; then
  echo "ERROR: Unintended third-party reference found in project files." >&2
  exit 1
elif [[ $GREP_RC -ne 1 ]]; then
  echo "ERROR: Hygiene grep failed with exit code $GREP_RC." >&2
  exit 1
fi
if strings "$BIN_PATH" | grep -iE "presentify|rampatra|softal" >/dev/null 2>&1; then
  echo "ERROR: Unintended third-party string found in compiled binary." >&2
  exit 1
fi
echo "Hygiene audit: CLEAN"

if [[ "$NO_LAUNCH" == "--no-launch" ]]; then
  echo "[5/5] Skipping GUI launch check (--no-launch)."
  echo "Smoke test PASSED."
  exit 0
fi

echo "[5/5] Performing live launch health check..."
EXACT_PATTERN="^${BIN_PATH}$"
pkill -f "$EXACT_PATTERN" 2>/dev/null || true
sleep 0.3
open -n "$APP_DIR"
sleep 2.0
PID="$(pgrep -f "$EXACT_PATTERN" | head -n 1 || true)"
if [[ -z "$PID" ]]; then
  echo "ERROR: AirChalk failed to stay running after launch." >&2
  exit 1
fi
echo "AirChalk live PID: $PID (healthy)"
kill "$PID" 2>/dev/null || true
sleep 0.5
echo "Smoke test PASSED."
