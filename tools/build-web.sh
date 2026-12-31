#!/usr/bin/env bash
# Headless Godot 4 web build (single-threaded, so it needs no special server headers).
#   GODOT_BIN          Path to Godot 4 executable (default: godot4); needs the 4.8 web templates
#   HOPERNOVA_SERVER   Optional match server address (wss://host/). Without it the game uses /ws on
#                      the site it is opened from, which is what server/ sets up.
# Output: build/web/ (index.html, .wasm, .pck, .js), with .br and .gz copies of the big files
# for a server that serves precompressed files.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot4}"
OUT_DIR="$REPO_DIR/build/web"

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"
source "$REPO_DIR/tools/app-config.sh"

echo "== Importing Godot resources headlessly =="
"$GODOT_BIN" --headless --path "$REPO_DIR" --import --quit

echo "== Exporting the web build =="
godot_export "Web" "$OUT_DIR/index.html"
[[ -f "$OUT_DIR/index.wasm" ]] || { echo "Export failed: no index.wasm" >&2; exit 1; }

echo "== Moving the inline start script into index.start.js, adding fullscreen.js and copy.js =="
cp "$REPO_DIR/tools/web/fullscreen.js" "$REPO_DIR/tools/web/copy.js" "$OUT_DIR/"
# Lets the page run under a Content-Security-Policy without 'unsafe-inline' scripts.
python3 - "$OUT_DIR/index.html" <<'PY'
import re, sys, pathlib
page = pathlib.Path(sys.argv[1])
html = page.read_text()
blocks = re.findall(r"<script>(.*?)</script>", html, flags=re.S)
if len(blocks) != 1:
    sys.exit(f"expected one inline script, found {len(blocks)}")
(page.parent / "index.start.js").write_text(blocks[0])
page.write_text(html.replace(f"<script>{blocks[0]}</script>",
    '<script src="index.start.js"></script>\n\t\t<script src="fullscreen.js"></script>\n\t\t<script src="copy.js"></script>'))
PY

echo "== Precompressing =="
for f in "$OUT_DIR"/*.wasm "$OUT_DIR"/*.pck "$OUT_DIR"/*.js "$OUT_DIR"/*.html; do
  gzip -9 -k -f "$f"
  if command -v brotli >/dev/null; then brotli -q 11 -k -f "$f"; fi
done
ls -la "$OUT_DIR"
