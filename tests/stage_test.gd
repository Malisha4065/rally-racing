extends Node3D
## Checks that generated roads are drivable and never cross themselves.
## Run: godot --headless --path . res://tests/stage_test.tscn -- [seeds]

var _failures := 0


func _ready() -> void:
	var seeds := OS.get_cmdline_user_args()
	if seeds.is_empty():
		seeds = PackedStringArray(["4065", "1", "2", "3", "99", "sunfall_basin"])
	for wanted in seeds:
		var def := StageDef.find(wanted)
		if wanted.is_valid_int():
			def.seed_value = int(wanted)
		_check_stage(def)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


func _check_stage(def: StageDef) -> void:
	var started := Time.get_ticks_msec()
	var path := StagePath.new(def)
	var built := Time.get_ticks_msec() - started
	var grades := [0, 0, 0, 0, 0, 0, 0]
	for corner in path.corners:
		grades[corner.grade] += 1
	var low := INF
	var high := -INF
	var steepest := 0.0
	var closest := INF
	var bounds := AABB(path.points[0], Vector3.ZERO)
	for i in path.points.size():
		var point := path.points[i]
		bounds = bounds.expand(point)
		low = minf(low, point.y)
		high = maxf(high, point.y)
		if i > 0:
			steepest = maxf(steepest, absf(point.y - path.points[i - 1].y) / StagePath.SPACING)
		if i % 5 == 0:
			for j in range(i + 111, path.points.size(), 5):
				closest = minf(closest, Vector2(point.x - path.points[j].x, point.z - path.points[j].z).length())
	print("%s seed %d: %.1f km, built in %d ms (%d tries), corners hairpin..6 %s, %d crests, climbs %d m, area %d x %d m" % [
		def.display_name, def.seed_value, path.road_length() / 1000.0, built, path.attempts, grades, path.crests.size(), high - low,
		bounds.size.x, bounds.size.z])
	_check("length", absf(path.finish_distance() - path.start_distance() - def.length) < 5.0)
	_check("steepest %.0f%%" % (steepest * 100), steepest < 0.32)
	_check("separate legs stay apart (%.0f m)" % closest, closest > 47.0)
	var middle := path.sample(5000.0)
	_check("ground meets the road", absf(path.ground(middle.x, middle.z).x - middle.y) < 0.05)
	if not def.zones.is_empty():
		_check_zones(path)

	def.reversed = true
	var back := StagePath.new(def)
	_check("reversed stage swaps ends", back.points[0].is_equal_approx(path.points[-1]))
	_check("reversed heading follows the road",
			(-back.pose(3000.0).basis.z).dot(Vector3(sin(back.headings[1500]), 0, -cos(back.headings[1500]))) > 0.9)


## Nothing of the desert may stand on the road, and its canyons must have walls.
func _check_zones(path: StagePath) -> void:
	var worst := 0.0
	var walled := 0
	var narrow := 0
	for i in range(0, path.points.size(), 3):
		var right := Vector3(cos(path.headings[i]), 0.0, sin(path.headings[i]))
		for side: int in [-1, 1]:
			var beside := path.points[i] + right * side * (path.def.half_width + 1.0)
			worst = maxf(worst, absf(path.ground(beside.x, beside.z).x - path.points[i].y))
		if path.canyon[i] > 0.95:
			narrow += 1
			var tall := 0
			for side: int in [-1, 1]:
				for reach: float in [20.0, 30.0, 40.0, 50.0]:
					var wall := path.points[i] + right * side * reach
					if path.ground(wall.x, wall.z).x - path.points[i].y > 12.0:
						tall += 1
						break
			walled += int(tall == 2)
	print("  %d riverbeds at %s" % [path.washes.size(), path.washes])
	_check("road edges are level (%.2f m at worst)" % worst, worst < 1.2)
	_check("canyons have walls on both sides (%d%%)" % (walled * 100 / maxi(narrow, 1)), walled > narrow * 0.7)
	_check("riverbeds cross the road", path.washes.size() >= 5)


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
