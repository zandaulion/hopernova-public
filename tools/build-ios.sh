#!/usr/bin/env bash
# Exports the iPhone app's Xcode project ("iOS" preset). Runs on Linux or macOS; only
# tools/ios-testflight.sh, which compiles and uploads it, needs a Mac.
#   GODOT_BIN           Path to Godot 4.8 (default: godot4), with its iOS export template
#   HOPERNOVA_SERVER, APP_NAME, APP_ID ...   Your own server, name and id: tools/app-config.sh.
#                       No server set: ws://127.0.0.1:8130
# Output: build/ios/Hopernova.xcodeproj and what it needs.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot4}"
OUT_DIR="$REPO_DIR/build/ios"
PLIST="$OUT_DIR/Hopernova/Hopernova-Info.plist"

rm -rf "${OUT_DIR:?}"
mkdir -p "$OUT_DIR"

source "$REPO_DIR/tools/app-config.sh"

echo "== Importing Godot resources headlessly =="
"$GODOT_BIN" --headless --path "$REPO_DIR" --import --quit

echo "== Exporting the Xcode project =="
godot_export "iOS" "$OUT_DIR/Hopernova.ipa"
[[ -f "$OUT_DIR/Hopernova.xcodeproj/project.pbxproj" && -s "$OUT_DIR/Hopernova.pck" ]] \
  || { echo "Export failed: no Xcode project in $OUT_DIR" >&2; exit 1; }

# The template asks for the camera, photos and microphone with empty reasons. The game uses
# none of them, and Apple does not accept an empty reason.
python3 - "$PLIST" <<'PY'
import plistlib, sys
path = sys.argv[1]
with open(path, "rb") as f:
    info = plistlib.load(f)
for key in [k for k, v in info.items() if k.endswith("UsageDescription") and not v]:
    del info[key]
with open(path, "wb") as f:
    plistlib.dump(info, f)
PY
rm -rf "$OUT_DIR"/*.visionos.*.xcframework # not part of the iPhone project

echo "Xcode project: $OUT_DIR/Hopernova.xcodeproj"
