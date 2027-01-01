#!/usr/bin/env bash
# Changes the numbers of matches on this machine's server (docs/MATCH_TUNING.md), without a
# restart: new matches have them, matches in play keep theirs.
#   tools/tune.sh                            shows every setting, changed ones with a *
#   tools/tune.sh nova_cost=4 guard_s=60     changes some
#   tools/tune.sh nova_cost=usual            back to the usual value
# TUNING_FILE and SERVER_APP are for a server that is not in the usual place.
set -euo pipefail
home="${XDG_DATA_HOME:-$HOME/.local/share}/hopernova-server"
file="${TUNING_FILE:-$home/tuning.json}"
app="${SERVER_APP:-$home/app}" # the server's own copy, so its rules are the ones that count
if [[ -z "${GODOT_BIN:-}" && -f "$HOME/.config/hopernova-server.env" ]]; then
	GODOT_BIN="$(sed -n 's/^GODOT_BIN=//p' "$HOME/.config/hopernova-server.env")"
fi
args=()
for a in "$@"; do args+=("--set=$a"); done
[[ $# -gt 0 ]] || args=(--list)
timeout 60 "${GODOT_BIN:?set GODOT_BIN to a Godot 4.8 binary}" --headless --no-header --path "$app" res://scenes/server.tscn \
	-- "--tuning=$file" "${args[@]}"
