extends Node3D
## Checks how a car drives on snow, ice and wet tarmac, and leans on snowbanks.
## Run: godot --headless --fixed-fps 120 --path . res://tests/winter_test.tscn -- [car]

var _failures := 0
var _spec: CarSpec
var _stage: Stage
var _sprints := {}  ## Surface -> seconds to 60 km/h.


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_spec = CarSpec.find(args[0] if args else "")
	print(_spec.display_name)
	var stops := {}
	for surface: int in [Surface.Type.WET_TARMAC, Surface.Type.PACKED_SNOW, Surface.Type.SNOW, Surface.Type.ICE]:
		stops[surface] = await _measure(surface, true)
	var bare := await _measure(Surface.Type.ICE, false)
	_check("snow takes longer to stop on than tarmac", stops[Surface.Type.PACKED_SNOW] > stops[Surface.Type.WET_TARMAC] * 1.25)
	_check("and ice much longer than snow", stops[Surface.Type.ICE] > stops[Surface.Type.PACKED_SNOW] * 1.4)
	_check("studs help on ice", bare > stops[Surface.Type.ICE] * 1.3)
	_check("the ploughed road is quicker than the deep snow beside it",
			_sprints[Surface.Type.PACKED_SNOW] < _sprints[Surface.Type.SNOW])
	await _check_slides()
	_check_road()
	await _check_banks()
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


## Sprint to 60 km/h and stop again. Returns the metres it takes to stop.
func _measure(surface: int, studs: bool) -> float:
	var area := TestArea.new()
	add_child(area)
	var car := Car.new(_spec)
	car.surface_lookup = func(_p: Vector3) -> int: return surface
	add_child(car)
	if studs:
		car.fit_studs()
	car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)))
	await _wait(1.0)
	car.throttle = 1.0
	var time := 0.0
	while car.forward_speed() < 60.0 / 3.6 and time < 25.0:
		await get_tree().physics_frame
		time += 1.0 / 120.0
	car.throttle = 0.0
	car.brake = 0.7
	var start := car.global_position
	while car.forward_speed() > 0.5:
		await get_tree().physics_frame
	var metres := start.distance_to(car.global_position)
	print("  %s%s: 0-60 km/h in %.1f s, stops in %.0f m" % [Surface.DATA[surface].name, "" if studs else " without studs", time, metres])
	_check("gets to 60 km/h", time < 20.0)
	if studs:
		_sprints[surface] = time
	car.queue_free()
	area.queue_free()
	await get_tree().physics_frame
	return metres


## Slides under power, as a player with a keyboard does, and then lets go.
func _check_slides() -> void:
	var area := TestArea.new()
	add_child(area)
	for surface: int in [Surface.Type.WET_TARMAC, Surface.Type.PACKED_SNOW, Surface.Type.ICE]:
		var car := Car.new(_spec)
		car.surface_lookup = func(_p: Vector3) -> int: return surface
		car.fit_studs()
		add_child(car)
		car.add_child(PlayerDriver.new(car))
		car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)))
		await _wait(0.5)
		car.linear_velocity = Vector3(0, 0, -75.0 / 3.6)
		for wheel in car.wheels:
			wheel.spin = 75.0 / 3.6 / _spec.wheel_radius
		Input.action_press("steer_right")
		Input.action_press("throttle")
		var time := 0.0
		while absf(car.drift_angle()) < deg_to_rad(20.0) and time < 4.0:
			await get_tree().physics_frame
			time += 1.0 / 120.0
		_check("power brings the tail round on %s" % Surface.DATA[surface].name.to_lower(), time < 4.0)
		Input.action_release("steer_right")
		Input.action_release("throttle")
		var worst := 0.0
		time = 0.0
		while (absf(car.drift_angle()) > deg_to_rad(7.0) or absf(car.angular_velocity.y) > 0.15) and time < 5.0:
			await get_tree().physics_frame
			time += 1.0 / 120.0
			worst = maxf(worst, absf(car.drift_angle()))
		_check("letting go ends the slide (%.0f degrees, %.1f s)" % [rad_to_deg(worst), time],
				worst < deg_to_rad(45.0) and time < 3.0)
		car.queue_free()
		await get_tree().physics_frame
	area.queue_free()
	await get_tree().physics_frame


func _check_road() -> void:
	_stage = Stage.new(StageDef.find("varnholt_pass"))
	var path := _stage.path
	var metres := {}
	for distance in range(int(path.start_distance()), int(path.finish_distance()), 2):
		var surface := path.road_surface(distance)
		metres[surface] = metres.get(surface, 0) + 2
	print("  packed snow %d m, ice %d m in %d patches, wet tarmac %d m" % [metres[Surface.Type.PACKED_SNOW],
			metres[Surface.Type.ICE], path.ice_patches.size(), metres[Surface.Type.WET_TARMAC]])
	_check("mostly snow, with some ice and tarmac", metres[Surface.Type.PACKED_SNOW] > 7500
			and metres[Surface.Type.ICE] > 350 and metres[Surface.Type.WET_TARMAC] > 900)
	var cruel := 0
	for patch in path.ice_patches:
		for bend in path.corners:
			cruel += int(bend.grade == 0 and bend.start < patch.y + 30.0 and bend.end > patch.x)
	_check("no ice in hairpins", cruel == 0)
	var middle := path.ice_patches[0].x + 15.0
	_check("ice is felt where it lies", path.surface_at(path.sample(middle)) == Surface.Type.ICE)


## Runs into the snow beside the road at an angle.
func _check_banks() -> void:
	add_child(_stage)
	var from := _straight()
	await _stage.load_around(from)
	var light := await _run_into(from, 5.0, 70.0)
	_check("a light touch keeps going (%.0f km/h, %.1f m from the middle)" % [light.speed, light.off],
			light.speed > 45.0 and light.furthest < _stage.def.half_width + 1.5)
	var hard := await _run_into(from, 32.0, 80.0)
	_check("a hard one costs a lot of speed (%.0f km/h, %.1f m out)" % [hard.speed, hard.furthest],
			hard.speed < light.speed - 15.0)
	_check("snow does no damage (%.2f)" % hard.damage, light.damage + hard.damage < 0.05)
	_check("and does not roll the car (%.2f)" % hard.upright, minf(light.upright, hard.upright) > 0.75)


## A straight 90 m of packed snow with proper banks.
func _straight() -> float:
	var path := _stage.path
	for distance in range(300, 2000, 10):
		var good := true
		for ahead in range(0, 90, 6):
			good = good and absf(path.value_at(path.curvatures, distance + ahead)) < 0.002 \
					and path.road_surface(distance + ahead) == Surface.Type.PACKED_SNOW
		if good:
			return distance
	return 300.0


func _run_into(from: float, degrees: float, kmh: float) -> Dictionary:
	var car := Car.new(_spec)
	_stage.prepare(car)
	add_child(car)
	var pose := _stage.pose_at(from)
	pose.basis = pose.basis.rotated(Vector3.UP, -deg_to_rad(degrees))
	car.place(pose)
	car.linear_velocity = -pose.basis.z * kmh / 3.6
	for wheel in car.wheels:
		wheel.spin = kmh / 3.6 / _spec.wheel_radius
	car.gearbox.set_mode(Gearbox.Mode.AUTOMATIC)
	car.throttle = 0.3
	var result := {"furthest": 0.0, "upright": 1.0}
	for i in 220:
		await get_tree().physics_frame
		var place := _stage.path.locate(car.global_position.x, car.global_position.z)
		result.furthest = maxf(result.furthest, place.x)
		result.off = place.x
		result.upright = minf(result.upright, car.global_basis.y.y)
	result.speed = car.linear_velocity.length() * 3.6
	result.damage = car.damage.total()
	car.queue_free()
	await get_tree().physics_frame
	return result


func _wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
