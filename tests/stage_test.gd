extends Node3D
## Checks that generated roads are drivable and never cross themselves.
## Run: godot --headless --path . res://tests/stage_test.tscn -- [seeds]

var _failures := 0


func _ready() -> void:
	var seeds := OS.get_cmdline_user_args()
	if seeds.is_empty():
		seeds = PackedStringArray(["4065", "1", "2", "3", "99"])
	for seed_value in seeds:
		_check_stage(int(seed_value))
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


func _check_stage(seed_value: int) -> void:
	var def := StageDef.new()
	def.seed_value = seed_value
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
	print("seed %d: %.1f km, built in %d ms (%d tries), corners hairpin..6 %s, %d crests, climbs %d m, area %d x %d m" % [
		seed_value, path.road_length() / 1000.0, built, path.attempts, grades, path.crests.size(), high - low,
		bounds.size.x, bounds.size.z])
	_check("length", absf(path.finish_distance() - path.start_distance() - def.length) < 5.0)
	_check("steepest %.0f%%" % (steepest * 100), steepest < 0.32)
	_check("separate legs stay apart (%.0f m)" % closest, closest > 47.0)
	var middle := path.sample(5000.0)
	_check("ground meets the road", absf(path.ground(middle.x, middle.z).x - middle.y) < 0.05)

	def.reversed = true
	var back := StagePath.new(def)
	_check("reversed stage swaps ends", back.points[0].is_equal_approx(path.points[-1]))
	_check("reversed heading follows the road",
			(-back.pose(3000.0).basis.z).dot(Vector3(sin(back.headings[1500]), 0, -cos(back.headings[1500]))) > 0.9)


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
