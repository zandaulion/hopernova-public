# Sourced by the build scripts: makes the build yours. Settings come from the environment or
# from app.env in the repository's root (copy app.env.example; git ignores app.env). Without
# any, the build is the official app's. The changed project files are put back at the end.
#   HOPERNOVA_SERVER    the match server to play on, e.g. wss://play.example.org/ws
#   HOPERNOVA_PLAY_URL  optional: where the game runs in a browser; gives the lobby its COPY LINK
#   APP_NAME, APP_ID    the app's name and id (org.example.mygame)
#   APP_VERSION, APP_VERSION_CODE   optional
#   APP_STRICT=1        refuse to build without a server, a name and an id of your own
: "${REPO_DIR:?}"
if [[ -f "$REPO_DIR/app.env" ]]; then
  while IFS='=' read -r key value || [[ -n "$key" ]]; do
    [[ "$key" =~ ^(HOPERNOVA_SERVER|HOPERNOVA_PLAY_URL|APP_NAME|APP_ID|APP_VERSION|APP_VERSION_CODE)$ ]] || continue
    value="${value%$'\r'}"; value="${value#\"}"; value="${value%\"}"
    [[ -n "${!key:-}" ]] || export "$key=$value"
  done < "$REPO_DIR/app.env"
fi
APP_CONFIG_BACKUP="$(mktemp -d)"
cp "$REPO_DIR/project.godot" "$REPO_DIR/export_presets.cfg" "$APP_CONFIG_BACKUP/"
app_config_restore() {
  cp "$APP_CONFIG_BACKUP/project.godot" "$APP_CONFIG_BACKUP/export_presets.cfg" "$REPO_DIR/"
  rm -rf "${APP_CONFIG_BACKUP:?}"
}
trap app_config_restore EXIT
python3 "$REPO_DIR/tools/app-config.py" "$REPO_DIR"

# Godot exports a game whose scripts have mistakes without failing; this stops there instead.
godot_export() { # <preset> <output file> [more godot options]
  local log; log="$(mktemp)"
  "$GODOT_BIN" --headless --path "$REPO_DIR" "${@:3}" --export-release "$1" "$2" 2>&1 | tee "$log"
  if grep -qE 'SCRIPT ERROR|Failed to load script' "$log"; then
    rm -f "$log"
    echo "Export stopped: a script has a mistake (see above)." >&2
    return 1
  fi
  rm -f "$log"
}
