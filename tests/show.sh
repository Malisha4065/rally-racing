#!/usr/bin/env bash
# Runs an on-screen check and stops at once if anything fails to load.
# Usage: tests/show.sh benchmark [start m] [preset]
#        tests/show.sh screenshot <folder> <start m> [views] [preset]
cd "$(dirname "$0")/.." || exit 1
scene="$1"; shift
log="$(mktemp)"
timeout 100 godot --headless --path . --import >"$log" 2>&1
grep -E "Parse Error|SHADER ERROR" -A3 "$log" && exit 1
timeout "${TEST_TIMEOUT:-50}" godot --path . "res://tests/$scene.tscn" -- "$@" >"$log" 2>&1 &
pid=$!
while kill -0 "$pid" 2>/dev/null; do
	grep -qE "SCRIPT ERROR|SHADER ERROR|Failed to load" "$log" && { sleep 0.5; kill "$pid" 2>/dev/null; }
	sleep 0.3
done
grep -vE "^$|Vulkan|Godot Engine" "$log" | head -40
rm -f "$log"
