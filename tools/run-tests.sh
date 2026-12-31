#!/usr/bin/env bash
# Runs the game's tests without a screen, several at once, plus the translation check.
#   GODOT_BIN   Path to Godot 4.8 (default: godot4)
#   JOBS        How many at once (default: the number of processors)
#   tools/run-tests.sh [name ...]      all of tests/test_*.gd, or only e.g. "traps ships"
# Each test gets its own empty user folder, so it never touches a real save. A test passes
# only if it printed RESULT PASS, exited with 0, and had no FAIL line or script error.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export REPO_DIR GODOT_BIN="${GODOT_BIN:-godot4}"
JOBS="${JOBS:-$(nproc)}"
OUT="$(mktemp -d)"
export OUT
trap 'rm -rf "${OUT:?}"' EXIT

run_one() {
  local name="$1" log="$OUT/$1.log" code=0 start=$SECONDS verdict=ok
  mkdir -p "$OUT/$name"
  XDG_DATA_HOME="$OUT/$name" timeout 180 "$GODOT_BIN" --headless --path "$REPO_DIR" \
    --fixed-fps 60 --script "res://tests/test_$name.gd" >"$log" 2>&1 || code=$?
  if [[ $code -ne 0 ]] || ! grep -q '^RESULT PASS' "$log" \
      || grep -qE '^FAIL|SCRIPT ERROR|Parse Error' "$log"; then
    verdict=FAILED
    touch "$OUT/$name.failed"
  fi
  printf '%-7s %-20s %3ds  %s\n' "$verdict" "$name" $((SECONDS - start)) \
    "$(grep '^RESULT' "$log" || echo "no result (exit $code)")"
  if [[ $verdict == FAILED ]]; then
    grep -E -A3 '^FAIL|SCRIPT ERROR|Parse Error' "$log" | head -40 || true
  fi
}
export -f run_one

if [[ $# -gt 0 ]]; then
  names=("$@")
else
  names=()
  for f in "$REPO_DIR"/tests/test_*.gd; do
    n="$(basename "$f" .gd)"
    [[ $n == test_case ]] || names+=("${n#test_}")
  done
fi

echo "== Importing the project =="
"$GODOT_BIN" --headless --path "$REPO_DIR" --import >"$OUT/import.log" 2>&1 \
  || { tail -30 "$OUT/import.log"; exit 1; }

echo "== ${#names[@]} tests, $JOBS at once =="
printf '%s\n' "${names[@]}" | xargs -P "$JOBS" -I{} bash -c 'run_one "$1"' _ {}

echo "== Translations =="
python3 "$REPO_DIR/tools/i18n.py" check || touch "$OUT/i18n.failed"

failed=("$OUT"/*.failed)
if [[ -e "${failed[0]}" ]]; then
  echo "FAILED: $(basename -a -s .failed "${failed[@]}" | tr '\n' ' ')"
  exit 1
fi
echo "All tests passed."
