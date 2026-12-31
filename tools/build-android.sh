#!/usr/bin/env bash
# Generic headless Godot 4 Android APK build & optional signing script.
# Configure via environment variables (no hardcoded machines, keys, or paths):
#   GODOT_BIN          Path to Godot 4 executable (default: godot4)
#   ANDROID_SDK_ROOT   Path to Android SDK (default: $ANDROID_HOME)
#   KEYSTORE_PATH      Optional path to signing keystore for apksigner
#   KEYSTORE_ALIAS     Key alias when signing
#   KEYSTORE_PASS_FILE Path to file containing keystore password (mode 600)
#   ADB_SERIAL         Optional device serial to install & launch via adb
#   HOPERNOVA_SERVER, APP_NAME, APP_ID ...   Your own server, name and id: tools/app-config.sh.
#                       No server set: ws://127.0.0.1:8130

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot4}"
SDK_ROOT="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
OUT_DIR="$REPO_DIR/build/outputs/apk/release"
UNSIGNED="$OUT_DIR/hopernova-unsigned.apk"
ALIGNED="$OUT_DIR/hopernova-aligned.apk"
SIGNED="$OUT_DIR/hopernova-release.apk"

mkdir -p "$OUT_DIR"
rm -f "$OUT_DIR"/*.apk

source "$REPO_DIR/tools/app-config.sh"

echo "== Importing Godot resources headlessly =="
"$GODOT_BIN" --headless --path "$REPO_DIR" --import --quit

echo "== Exporting unsigned Android APK =="
godot_export "Android" "$UNSIGNED"
[[ -f "$UNSIGNED" ]] || { echo "Export failed: $UNSIGNED not found" >&2; exit 1; }

FINAL_APK="$UNSIGNED"
if [[ -n "${KEYSTORE_PATH:-}" && -n "${KEYSTORE_ALIAS:-}" && -n "${KEYSTORE_PASS_FILE:-}" ]]; then
  [[ -n "$SDK_ROOT" ]] || { echo "Set ANDROID_SDK_ROOT or ANDROID_HOME to sign" >&2; exit 2; }
  BT="$(ls -d "$SDK_ROOT/build-tools/"* | sort -V | tail -1)"
  "$BT/zipalign" -f -P 16 4 "$UNSIGNED" "$ALIGNED"
  "$BT/apksigner" sign \
    --ks "$KEYSTORE_PATH" \
    --ks-key-alias "$KEYSTORE_ALIAS" \
    --ks-pass "file:$KEYSTORE_PASS_FILE" \
    --out "$SIGNED" \
    "$ALIGNED"
  rm -f "$UNSIGNED" "$ALIGNED"
  "$BT/apksigner" verify --print-certs "$SIGNED"
  FINAL_APK="$SIGNED"
fi

echo "Output APK: $FINAL_APK"

if [[ -n "${ADB_SERIAL:-}" ]]; then
  ADB_BIN="${SDK_ROOT:+$SDK_ROOT/platform-tools/}adb"
  "$ADB_BIN" -s "$ADB_SERIAL" install -r "$FINAL_APK"
  "$ADB_BIN" -s "$ADB_SERIAL" shell am force-stop "${APP_ID:-com.zandaulion.hopernova}"
  "$ADB_BIN" -s "$ADB_SERIAL" shell monkey -p "${APP_ID:-com.zandaulion.hopernova}" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
fi
