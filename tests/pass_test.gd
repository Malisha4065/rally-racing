extends Node3D
## Checks the gallery, lake and village of the mountain pass: that they are
## there, leave the road free and hold a car.
## Run: godot --headless --fixed-fps 120 --path . res://tests/pass_test.tscn

var _failures := 0
var _stage: Stage


func _ready() -> void:
	_stage = Stage.new(StageDef.find("varnholt_pass"))
	add_child(_stage)
	var path := _stage.path
	var plan := path.plan
	var edge := path.def.half_width

	_check("the gallery stands high on the pass (%.0f to %.0f m)" % [plan.gallery.x, plan.gallery.y],
			plan.has_gallery() and path.sample(plan.gallery.x).y - path.points[0].y > 250.0)
	_check("its road is wet, with ice at the way out",
			path.road_surface(lerpf(plan.gallery.x, plan.gallery.y, 0.5)) == Surface.Type.WET_TARMAC
			and path.road_surface(plan.gallery.y + 8.0) == Surface.Type.ICE)
	var heaped := 0.0
	for distance in range(int(plan.gallery.x) + 12, int(plan.gallery.y) - 12, 4):
		for side: int in [-1, 1]:
			heaped = maxf(heaped, path.snowbank(distance, side))
	_check("no snow is heaped inside (%.2f m)" % heaped, heaped < 0.03)

	var ice := 0
	var highest := 0.0
	for i in 200:
		var spot := Vector2(plan.lake.x, plan.lake.z) + Vector2.from_angle(i * 2.4) * PassPlan.LAKE_RADIUS * 0.7 * sqrt(i / 200.0)
		highest = maxf(highest, absf(path.ground(spot.x, spot.y).x - plan.lake.y))
		ice += int(path.surface_at(Vector3(spot.x, 0.0, spot.y)) == Surface.Type.ICE)
	_check("the lake is level and frozen (%.2f m off)" % highest, ice == 200 and highest < 0.02)

	var houses := plan.houses.filter(func(h: PassPlan.House) -> bool: return h.model != "hut")
	var nearest := INF
	var chapels := 0
	for house: PassPlan.House in houses:
		chapels += int(house.model == "chapel")
		for x: float in [-0.5, 0.0, 0.5]:
			for z: float in [-0.5, 0.0, 0.5]:
				var corner := house.at * Vector3(house.size.x * x, 0.0, house.size.z * z)
				nearest = minf(nearest, path.locate(corner.x, corner.z).x)
	_check("a village of %d houses and a chapel" % (houses.size() - chapels), houses.size() > 50 and houses.size() < 160 and chapels == 1)
	_check("the houses leave the road free (%.1f m from its middle)" % nearest, nearest > edge + 2.0)
	var closest := INF
	for barrier: Transform3D in plan.bales + plan.fences:
		closest = minf(closest, path.locate(barrier.origin.x, barrier.origin.z).x)
	_check("so do bales and fences (%.1f m)" % closest, closest > edge + 1.2)
	_check("stone walls guard the drops (%d)" % plan.walls.size(), plan.walls.size() >= 6)

	var middle := lerpf(plan.gallery.x, plan.gallery.y, 0.45)
	await _stage.load_around(middle)
	for side: int in [-1, 1]:
		var off := await _run_into(middle, side)
		_check("the gallery holds a car on its %s (%.1f m out)" % ["left" if side < 0 else "right", off],
				off < edge + PassPlan.GALLERY_SIDE)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


## Slides into a wall at 65 km/h. Returns how far from the middle it gets.
func _run_into(from: float, side: int) -> float:
	var car := Car.new()
	_stage.prepare(car)
	add_child(car)
	var pose := _stage.pose_at(from)
	pose.basis = pose.basis.rotated(Vector3.UP, -side * deg_to_rad(28.0))
	car.place(pose)
	car.linear_velocity = -pose.basis.z * 18.0
	var furthest := 0.0
	for i in 240:
		await get_tree().physics_frame
		furthest = maxf(furthest, _stage.path.locate(car.global_position.x, car.global_position.z).x)
	car.queue_free()
	await get_tree().physics_frame
	return furthest


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
