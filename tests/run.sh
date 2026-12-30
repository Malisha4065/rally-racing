#!/usr/bin/env bash
# Runs the tests in parallel. Each one stops at once if a script fails to load.
# Usage: tests/run.sh [name filter]
cd "$(dirname "$0")/.." || exit 1
jobs_list=(
	"physics:--fixed-fps 120 res://tests/physics_test.tscn"
	"gearbox:--fixed-fps 120 res://tests/gearbox_test.tscn"
	"stage-4065:res://tests/stage_test.tscn -- 4065"
	"stage-1:res://tests/stage_test.tscn -- 1"
	"stage-2:res://tests/stage_test.tscn -- 2"
	"stage-3:res://tests/stage_test.tscn -- 3"
	"stage-99:res://tests/stage_test.tscn -- 99"
	"stage-desert:res://tests/stage_test.tscn -- sunfall_basin"
	"stage-winter:res://tests/stage_test.tscn -- varnholt_pass"
	"model:--fixed-fps 120 res://tests/model_test.tscn"
	"model-bastion:--fixed-fps 120 res://tests/model_test.tscn -- bastion"
	"physics-bastion:--fixed-fps 120 res://tests/physics_test.tscn -- bastion"
	"gearbox-bastion:--fixed-fps 120 res://tests/gearbox_test.tscn -- bastion"
	"sound-bastion:--fixed-fps 120 res://tests/sound_test.tscn -- bastion"
	"damage-bastion:--fixed-fps 120 res://tests/damage_test.tscn -- bastion"
	"codriver-a:res://tests/codriver_test.tscn -- 4065 1"
	"codriver-b:res://tests/codriver_test.tscn -- 2 3 99"
	"codriver-desert:res://tests/codriver_test.tscn -- sunfall_basin"
	"codriver-winter:res://tests/codriver_test.tscn -- varnholt_pass"
	"sound:--fixed-fps 120 res://tests/sound_test.tscn"
	"run:--fixed-fps 120 res://tests/run_test.tscn"
	"damage:--fixed-fps 120 res://tests/damage_test.tscn"
	"steady:res://tests/steady_test.tscn"
	"sway:--fixed-fps 120 res://tests/sway_test.tscn"
	"sway-bastion:--fixed-fps 120 res://tests/sway_test.tscn -- bastion"
	"marks:--fixed-fps 120 res://tests/marks_test.tscn"
	"spray:--fixed-fps 60 res://tests/spray_test.tscn"
	"menu:--fixed-fps 120 res://tests/menu_test.tscn"
	"camera:--fixed-fps 120 res://tests/camera_test.tscn"
	"forest:--fixed-fps 120 res://tests/forest_test.tscn"
	"desert-scenery:res://tests/desert_test.tscn"
	"drive-a:--fixed-fps 120 res://tests/drive_test.tscn -- 0 1450"
	"drive-b:--fixed-fps 120 res://tests/drive_test.tscn -- 1410 2900"
	"drive-c:--fixed-fps 120 res://tests/drive_test.tscn -- 2860 4350"
	"drive-d:--fixed-fps 120 res://tests/drive_test.tscn -- 4310 5800"
	"drive-e:--fixed-fps 120 res://tests/drive_test.tscn -- 5760 7250"
	"drive-f:--fixed-fps 120 res://tests/drive_test.tscn -- 7210 8650"
	"drive-g:--fixed-fps 120 res://tests/drive_test.tscn -- 8610 9990"
	"bastion-a:--fixed-fps 120 res://tests/drive_test.tscn -- 5760 7000 hollow_pines bastion"
	"bastion-b:--fixed-fps 120 res://tests/drive_test.tscn -- 700 1900 sunfall_basin bastion"
	"bastion-c:--fixed-fps 120 res://tests/drive_test.tscn -- 5600 6700 sunfall_basin bastion"
	"bastion-d:--fixed-fps 120 res://tests/drive_test.tscn -- 8400 9500 sunfall_basin bastion"
	"weather:--fixed-fps 120 res://tests/weather_test.tscn"
	"pass:--fixed-fps 120 res://tests/pass_test.tscn"
	"winter-e:--fixed-fps 120 res://tests/drive_test.tscn -- 6700 7500 varnholt_pass"
	"winter-f:--fixed-fps 120 res://tests/drive_test.tscn -- 10900 11950 varnholt_pass bastion"
	"winter:--fixed-fps 120 res://tests/winter_test.tscn"
	"winter-bastion:--fixed-fps 120 res://tests/winter_test.tscn -- bastion"
	"winter-a:--fixed-fps 120 res://tests/drive_test.tscn -- 950 2000 varnholt_pass"
	"winter-b:--fixed-fps 120 res://tests/drive_test.tscn -- 4100 5100 varnholt_pass"
	"winter-c:--fixed-fps 120 res://tests/drive_test.tscn -- 5000 6100 varnholt_pass bastion"
	"winter-d:--fixed-fps 120 res://tests/drive_test.tscn -- 9000 10500 varnholt_pass"
	"desert-a:--fixed-fps 120 res://tests/drive_test.tscn -- 0 2000 sunfall_basin"
	"desert-b:--fixed-fps 120 res://tests/drive_test.tscn -- 2000 4000 sunfall_basin"
	"desert-c:--fixed-fps 120 res://tests/drive_test.tscn -- 4000 6000 sunfall_basin"
	"desert-d:--fixed-fps 120 res://tests/drive_test.tscn -- 6000 8000 sunfall_basin"
	"desert-e:--fixed-fps 120 res://tests/drive_test.tscn -- 8000 10000 sunfall_basin"
	"desert-f:--fixed-fps 120 res://tests/drive_test.tscn -- 10000 11950 sunfall_basin"
)
run_one() {
	local name="${1%%:*}" args="${1#*:}" log pid status
	log="$(mktemp)"
	# shellcheck disable=SC2086
	timeout "${TEST_TIMEOUT:-60}" godot --headless --path . $args >"$log" 2>&1 &
	pid=$!
	while kill -0 "$pid" 2>/dev/null; do
		grep -qE "Parse Error|Failed to load script" "$log" && kill "$pid" 2>/dev/null
		sleep 0.2
	done
	wait "$pid"; status=$?
	grep -q "RESULT: PASS" "$log" && ! grep -qE "SCRIPT ERROR|SHADER ERROR" "$log" && status=0 || status=1
	{ echo "== $name: $([ $status = 0 ] && echo PASS || echo FAILED)"
	  grep -vE "^$|Godot Engine" "$log"; } | flock /tmp cat
	rm -f "$log"
	return $status
}
# Registers new scripts and assets first; quick when nothing changed.
timeout 110 godot --headless --path . --import >/dev/null 2>&1
export -f run_one
printf '%s\n' "${jobs_list[@]}" | grep -E "${1:-.}" | xargs -d '\n' -P "${TEST_JOBS:-4}" -I{} bash -c 'run_one "$1"' _ {}
