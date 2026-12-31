#!/usr/bin/env bash
# Headless Godot 4 Android App Bundle (.aab) build for Google Play, with optional signing.
# Uses the "Android Play" export preset (Gradle build). Configure via environment variables:
#   GODOT_BIN           Path to Godot 4 executable (default: godot4)
#   ANDROID_SDK_ROOT    Path to Android SDK (default: $ANDROID_HOME)
#   KEYSTORE_PATH       Optional path to the upload keystore for jarsigner
#   KEYSTORE_ALIAS      Key alias when signing
#   KEYSTORE_PASS_FILE  File holding the keystore password (mode 600)
#   KEY_PASS_FILE       Optional file holding the key password, if it differs (mode 600)
#   HOPERNOVA_SERVER, APP_NAME, APP_ID ...   Your own server, name and id: tools/app-config.sh.
#                       No server set: ws://127.0.0.1:8130
# The Gradle project in android/ comes from the engine's export templates; git ignores it
# and this script installs it fresh each time, so it always matches GODOT_BIN.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot4}"
OUT_DIR="$REPO_DIR/build/outputs/bundle/release"
UNSIGNED="$OUT_DIR/hopernova-unsigned.aab"
SIGNED="$OUT_DIR/hopernova-release.aab"

mkdir -p "$OUT_DIR"
rm -f "$OUT_DIR"/*.aab

source "$REPO_DIR/tools/app-config.sh"

echo "== Importing Godot resources headlessly =="
"$GODOT_BIN" --headless --path "$REPO_DIR" --import --quit

echo "== Installing the Android build template and exporting the App Bundle (Gradle) =="
rm -rf "$REPO_DIR/android"
godot_export "Android Play" "$UNSIGNED" --install-android-build-template
[[ -f "$UNSIGNED" ]] || { echo "Export failed: $UNSIGNED not found" >&2; exit 1; }

FINAL="$UNSIGNED"
if [[ -n "${KEYSTORE_PATH:-}" && -n "${KEYSTORE_ALIAS:-}" && -n "${KEYSTORE_PASS_FILE:-}" ]]; then
  cp "$UNSIGNED" "$SIGNED"
  jarsigner -sigalg SHA256withRSA -digestalg SHA-256 \
    -keystore "$KEYSTORE_PATH" \
    -storepass:file "$KEYSTORE_PASS_FILE" \
    -keypass:file "${KEY_PASS_FILE:-$KEYSTORE_PASS_FILE}" \
    "$SIGNED" "$KEYSTORE_ALIAS" >/dev/null
  jarsigner -verify "$SIGNED" >/dev/null
  rm -f "$UNSIGNED"
  FINAL="$SIGNED"
fi

echo "Output bundle: $FINAL"
