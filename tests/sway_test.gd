extends Node3D
## Checks that the body moves on its springs in the chase view, and that the
## chase view lets the car bounce instead of the world.
## Run: godot --headless --fixed-fps 120 --path . res://tests/sway_test.tscn -- [car]

var _failures := 0
var _car: Car
var _camera: CarCamera


func _ready() -> void:
	var stage := Stage.new(StageDef.find("sunfall_basin"))
	add_child(stage)
	var args := OS.get_cmdline_user_args()
	_car = Car.new(CarSpec.find(args[0] if args else ""))
	stage.prepare(_car)
	_car.freeze = true
	add_child(_car)
	await stage.load_around(1000.0)
	_car.place(stage.pose_at(1000.0))
	_car.freeze = false
	_camera = CarCamera.new(_car)
	add_child(_camera)
	_camera.make_current()
	_camera.set_view(CarCamera.View.CHASE)
	_camera.snap()
	var sway := _car.model.sway

	_car.handbrake = 1.0
	await _watch(180)
	_check("standing wheels are not smeared", _car.model._blurs[2]._shown == 0.0)
	_check("the ground under the car is shaded", _shade()._body.modulate.a > 0.6)
	_check("stands still when the car does (%.3f)" % sway.now.length(), sway.now.length() < 0.004)
	_car.handbrake = 0.0
	_car.throttle = 1.0
	var start := await _watch(90)
	_check("squats when it pulls away (%.1f degrees)" % start.nose_up, start.nose_up > 0.8)

	var pilot := Autopilot.new(_car, stage.path)
	add_child(pilot)
	await _watch(700, stage)
	var drive := await _watch(3000, stage)
	print("  driving: tilts %.1f to %.1f degrees, leans %.1f to %.1f, on screen %.1f to %.1f cm" % [
			drive.nose_down, drive.nose_up, drive.lean_left, drive.lean_right, drive.low, drive.high])
	_check("leans both ways through corners", drive.lean_right > 0.7 and drive.lean_left < -0.7)
	_check("never leans too far", maxf(drive.lean_right, -drive.lean_left) < 3.5 and maxf(drive.nose_up, -drive.nose_down) < 3.5)
	_check("the car bounces in the picture", drive.high - drive.low > 4.0 and drive.high < 45.5 and drive.low > -45.5)
	_check("tyres never come through the body (%.3f m)" % drive.deepest, drive.deepest < 0.0001)

	var rear := _car.wheels[2]
	_check("fast wheels are smeared", drive.smeared > 0.9)
	_check("tyres pick up dust (%.2f)" % _car.model._coats[2].a, _car.model._coats[2].a > 0.45)
	_check("tyres press into the ground (%.0f mm)" % (rear.sunk * 1000.0), rear.sunk > 0.010 and rear.sunk < 0.045)
	_car.model.wash()
	_check("a wash cleans the tyres too", _car.model._coats[2].a < 0.36)
	pilot.queue_free()
	await get_tree().physics_frame
	_car.throttle = 0.0
	_car.brake = 1.0
	var stop := await _watch(60)
	_check("dives when it brakes (%.1f degrees)" % -stop.nose_down, stop.nose_down < -0.8)

	_camera.set_view(CarCamera.View.COCKPIT)
	await _watch(3)
	_check("the driver's view stays as it was", _car.model.shell.transform.is_equal_approx(Transform3D.IDENTITY))
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


func _shade() -> GroundShade:
	return _car.model.get_children().filter(func(n: Node) -> bool: return n is GroundShade)[0]


func _watch(steps: int, stage: Stage = null) -> Dictionary:
	var seen := {"nose_up": -INF, "nose_down": INF, "lean_right": -INF, "lean_left": INF, "low": INF, "high": -INF, "deepest": -INF, "smeared": 0.0}
	for i in steps:
		if stage:
			stage.stream(_car.global_position)
		await get_tree().physics_frame
		var now := _car.model.sway.now
		seen.smeared = maxf(seen.smeared, _car.model._blurs[2]._shown)
		seen.nose_up = maxf(seen.nose_up, rad_to_deg(now.x))
		seen.nose_down = minf(seen.nose_down, rad_to_deg(now.x))
		seen.lean_right = maxf(seen.lean_right, rad_to_deg(now.y))
		seen.lean_left = minf(seen.lean_left, rad_to_deg(now.y))
		var above := (_car.global_position.y - _camera._height) * 100.0
		if not is_nan(above):
			seen.low = minf(seen.low, above)
			seen.high = maxf(seen.high, above)
		for wheel in _car.wheels:
			var drop := wheel.position.y - (_car.model.shell.transform * wheel.position).y
			if drop > 0.0:
				seen.deepest = maxf(seen.deepest, minf(drop, wheel.compression + drop - BodySway.DEEPEST))
	return seen


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
