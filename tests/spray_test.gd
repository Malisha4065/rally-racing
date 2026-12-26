extends Node3D
## Checks what the wheels throw up on each kind of ground.
## Run: godot --headless --fixed-fps 60 --path . res://tests/spray_test.tscn

var _failures := 0
var _surface := Surface.Type.GRAVEL
var _car: Car
var _spray: WheelSpray


func _ready() -> void:
	for type in Surface.DATA.size():
		if not WheelSpray.LOOKS.has(type):
			_check("%s has a look" % Surface.DATA[type].name, false)
	add_child(TestArea.new())
	_car = Car.new()
	_car.surface_lookup = func(_p: Vector3) -> int: return _surface
	add_child(_car)
	_spray = WheelSpray.new(_car, StageDef.Biome.FOREST, GroundMaterial.new(StageDef.new()), DirectionalLight3D.new())
	add_child(_spray)
	_spray.set_detail(1.0)

	_car.place(_start())
	await _wait(1.0)
	_check("a parked car throws nothing", _spray.clouds_started == 0 and _spray.bits_started == 0)

	var rolling := {}
	for type: int in [Surface.Type.GRAVEL, Surface.Type.TARMAC, Surface.Type.SAND, Surface.Type.PACKED_SNOW, Surface.Type.SNOW]:
		rolling[type] = await _drive(type, 0.35)
		print("  %s: %d clouds and %d bits in 2 s at 90 km/h" % [Surface.DATA[type].name, rolling[type].x, rolling[type].y])
	_check("gravel is dusty", rolling[Surface.Type.GRAVEL].x > 40)
	_check("dry tarmac is not", rolling[Surface.Type.TARMAC].x < 5 and rolling[Surface.Type.TARMAC].y == 0)
	_check("sand is dustier than gravel", rolling[Surface.Type.SAND].x > rolling[Surface.Type.GRAVEL].x)
	_check("deep snow throws more than packed snow", rolling[Surface.Type.SNOW].y > rolling[Surface.Type.PACKED_SNOW].y)
	_check("one second of clouds fits in the air many times", rolling[Surface.Type.SAND].x < WheelSpray.MOST_CLOUDS)

	var calm: Vector2i = await _drive(Surface.Type.GRAVEL, 0.35)
	var slide: Vector2i = await _drive(Surface.Type.GRAVEL, 0.35, 1.0)
	_check("a slide throws more stones (%d, was %d)" % [slide.y, calm.y], slide.y > calm.y * 2)

	var before := _spray.clouds_started
	_car.linear_velocity = Vector3.FORWARD * 15.0
	_car.in_snow = 1.0
	_car.snow_side = Vector3(0.9, 0.25, -1.9)
	_surface = Surface.Type.TARMAC
	await _wait(0.5)
	_check("a snowbank bursts", _spray.clouds_started > before + 15)
	_car.in_snow = 0.0

	_check("the air is full of it", _spray._next_cloud > 0)
	_car.place(_start())
	_check("and clear after a reset", _spray._next_cloud == 0 and _spray._next_bit == 0)

	_spray.set_detail(0.4)
	var some: Vector2i = await _drive(Surface.Type.GRAVEL, 0.35)
	_check("a lower setting throws less (%d, was %d)" % [some.x, calm.x], some.x < calm.x * 0.6 and some.x > 0)
	_spray.set_detail(0.0)
	var none: Vector2i = await _drive(Surface.Type.GRAVEL, 0.35)
	_check("and Off throws nothing", none == Vector2i.ZERO and not _spray.visible)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


func _start() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0))


## Clouds and bits started in two seconds.
func _drive(type: Surface.Type, throttle: float, handbrake := 0.0) -> Vector2i:
	_surface = type
	_car.place(_start())
	_car.throttle = 0.0
	await _wait(0.3)
	_car.linear_velocity = Vector3.FORWARD * 25.0
	for wheel in _car.wheels:
		wheel.spin = 25.0 / _car.spec.wheel_radius
	var before := Vector2i(_spray.clouds_started, _spray.bits_started)
	_car.throttle = throttle
	_car.handbrake = handbrake
	_car.steer = handbrake
	await _wait(2.0)
	_car.throttle = 0.0
	_car.handbrake = 0.0
	_car.steer = 0.0
	return Vector2i(_spray.clouds_started, _spray.bits_started) - before


func _wait(seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		await get_tree().process_frame


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
