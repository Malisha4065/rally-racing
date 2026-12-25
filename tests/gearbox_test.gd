extends Node3D
## Checks all three transmission options.
## Run: godot --headless --fixed-fps 120 --path . res://tests/gearbox_test.tscn

var _failures := 0
var _car: Car


func _ready() -> void:
	add_child(TestArea.new())
	_car = Car.new(CarSpec.find(OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else ""))
	add_child(_car)
	await _automatic()
	await _sequential()
	await _manual_clutch()
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


func _start(mode: Gearbox.Mode) -> void:
	_car.throttle = 0.0
	_car.brake = 0.0
	_car.clutch = 0.0
	_car.gearbox.set_mode(mode)
	_car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)))
	await _wait(0.5)


func _automatic() -> void:
	await _start(Gearbox.Mode.AUTOMATIC)
	_car.throttle = 1.0
	var time := 0.0
	var shifts := 0
	var last := 1
	while _car.forward_speed() < 100.0 / 3.6 and time < 20.0:
		await get_tree().physics_frame
		time += 1.0 / 120.0
		if _car.drivetrain.gear != last:
			shifts += 1
			last = _car.drivetrain.gear
	_check("auto: 0-100 under 6 s (%.2f)" % time, time < 6.0)
	_check("auto: no gear hunting (%d shifts)" % shifts, shifts >= 1 and shifts <= 4)
	await _wait(14.0)
	_check("auto: reaches top gear (%d)" % _car.drivetrain.gear, _car.drivetrain.gear == 5)
	_car.throttle = 0.0
	_car.brake = 1.0
	await _wait(12.0)
	_check("auto: brake at standstill reverses (gear %d, %.1f m/s)"
			% [_car.drivetrain.gear, _car.forward_speed()],
			_car.drivetrain.gear == -1 and _car.forward_speed() < -2.0)
	_car.brake = 0.0
	_car.throttle = 1.0
	await _wait(6.0)
	_check("auto: throttle drives forward again", _car.forward_speed() > 5.0)


func _sequential() -> void:
	await _start(Gearbox.Mode.SEQUENTIAL)
	_car.throttle = 1.0
	await _wait(8.0)
	_check("sequential: stays in first (%d rpm)" % _car.drivetrain.rpm(), _car.drivetrain.gear == 1)
	_check("sequential: limiter holds the revs", _car.drivetrain.rpm() < 7700.0)
	_car.gearbox.shift(1)
	await _wait(0.3)
	_check("sequential: shifts up", _car.drivetrain.gear == 2)
	await _wait(4.0)
	_car.gearbox.shift(-1)
	await _wait(0.3)
	_check("sequential: refuses an over-rev downshift", _car.drivetrain.gear == 2)


func _manual_clutch() -> void:
	await _start(Gearbox.Mode.MANUAL_CLUTCH)
	_check("clutch: dropping it at idle stalls", not _car.drivetrain.running)
	_car.clutch = 1.0
	await _wait(0.1)
	_car.gearbox.start_engine()
	await _wait(0.5)
	_check("clutch: restarts and idles (%d rpm)" % _car.drivetrain.rpm(),
			_car.drivetrain.running and _car.drivetrain.rpm() > 700.0)
	_car.throttle = 0.7
	await _wait(0.4)
	for i in 180:
		_car.clutch = 1.0 - i / 180.0
		await get_tree().physics_frame
	await _wait(2.0)
	_check("clutch: smooth release pulls away (%.1f m/s)" % _car.forward_speed(),
			_car.drivetrain.running and _car.forward_speed() > 6.0)
	_car.clutch = 0.0
	_car.gearbox.shift(1)
	await _wait(0.3)
	_check("clutch: no shift without the pedal", _car.drivetrain.gear == 1)
	_car.clutch = 1.0
	await _wait(0.05)
	_car.gearbox.shift(1)
	await _wait(0.3)
	_car.clutch = 0.0
	_check("clutch: shifts with the pedal", _car.drivetrain.gear == 2)


func _wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("ok   " if ok else "FAIL ", what)
