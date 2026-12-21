#!/usr/bin/env bash
# The same fast, fail-closed checks run locally and in Actions.
set -euo pipefail
cd "$(dirname "$0")/.."
logs="$(mktemp -d)"
trap 'rm -rf "$logs"' EXIT
export XDG_DATA_HOME="$logs/data"
run_godot() {
  local name="$1"
  shift
  timeout 120s godot --headless --path . "$@" 2>&1 | tee "$logs/$name"
  if grep -Eq 'SCRIPT ERROR|ERROR:|FAIL:|Parse Error|Failed to load script' "$logs/$name"; then
    exit 1
  fi
}
run_godot import --editor --import --quit
run_godot smoke --script res://tests/smoke.gd
grep -Fxq 'Smoke tests: 0 failures' "$logs/smoke"
run_godot reliability --script res://tests/reliability.gd
grep -Fxq 'Reliability tests: 0 failures' "$logs/reliability"
