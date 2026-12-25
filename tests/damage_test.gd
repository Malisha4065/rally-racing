extends Node3D
## Crashes a car in several ways and checks what breaks.
## Run: godot --headless --fixed-fps 120 --path . res://tests/damage_test.tscn

var _failures := 0
var _car: Car
var _wall := StaticBody3D.new()


func _ready() -> void:
	add_child(TestArea.new())
	_car = Car.new(CarSpec.find(OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else ""))
	add_child(_car)
	_car.gearbox.set_mode(Gearbox.Mode.SEQUENTIAL)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(0.5, 8, 0.5)
	_wall.collision_layer = Forest.TRUNK_LAYER
	_wall.add_child(shape)
	add_child(_wall)
	var damage := _car.damage

	var healthy := await _sprint()
	_check("driving and launching do no damage", damage.total() == 0.0)
	_car.place(Transform3D(Basis.IDENTITY, Vector3(30, 0.02, -60)))
	_car.linear_velocity = Vector3(0, 0, -24)
	await _wait(3.0)
	_check("a normal jump does little damage (%.2f)" % damage.total(), damage.total() < 0.2)
	_car.damage.repair()

	await _crash(Vector3(0.3, 0, -1), 3.0)
	var small := damage.total()
	_check("a gentle tap does little (%.2f)" % small, small > 0.0 and small < 0.5)
	_car.damage.repair()

	await _crash(Vector3(0.5, 0, -1), 20.0)
	_check("a fast hit in front hurts the engine (%.2f)" % damage.engine, damage.engine > 0.3)
	_check("much worse than a tap (%.2f)" % damage.total(), damage.total() > small * 3.0)
	_check("bodywork is dented at the nose", damage.dents.size() > 0 and damage.dents[0].spot.z < -1.0)
	_check("dent goes inwards", damage.dents.size() > 0 and damage.dents[0].push.z > 0.05)
	_check("steering pulls to the hit side (%.2f)" % damage.pull, damage.pull > 0.0)
	_check("rear suspension is fine", damage.suspension[2] == 0.0 and damage.suspension[3] == 0.0)
	var hurt := await _sprint()
	_check("damaged car is slower (%.1f against %.1f m/s)" % [hurt, healthy], hurt < healthy * 0.95 and hurt > healthy * 0.4)
	damage.mode = Damage.Mode.LOOKS
	var pretty := await _sprint()
	_check("looks-only damage drives normally (%.1f m/s)" % pretty, absf(pretty - healthy) < 0.8)
	damage.mode = Damage.Mode.FULL
	damage.repair()
	_check("repair fixes everything", damage.total() == 0.0 and damage.dents.is_empty())
	var fixed := await _sprint()
	_check("repaired car is as quick as new (%.1f m/s)" % fixed, absf(fixed - healthy) < 0.5)

	await _crash(Vector3(1, 0, 0), 12.0)
	_check("a hit on the right hurts the right side", damage.suspension[1] + damage.suspension[3] > 0.1
			and damage.suspension[0] + damage.suspension[2] == 0.0)
	_check("and leaves the engine alone (%.2f)" % damage.engine, damage.engine < 0.15)
	damage.repair()

	for i in 14:
		damage.take(Vector3(randf_range(-0.9, 0.9), 0.6, randf_range(-2, 2)), Vector3(1, 0, 0), 9.0)
	_check("dents stay within what the shader can show", damage.dents.size() <= Damage.MAX_DENTS)
	for i in 30:
		damage.take(Vector3(0.6, 0.6, -2), Vector3(0, 0, 1), 25.0)
	_check("a wrecked car can still limp (%.0f%% power)" % (damage.power() * 100), damage.power() >= 0.45 and damage.engine == 1.0)
	var wrecked := await _sprint()
	_check("and still moves (%.1f m/s)" % wrecked, wrecked > 5.0)
	damage.repair()
	damage.mode = Damage.Mode.OFF
	await _crash(Vector3(0, 0, -1), 20.0)
	_check("damage can be turned off", damage.total() == 0.0)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


## Speed after a few seconds of full throttle.
func _sprint() -> float:
	_wall.position = Vector3(0, -50, 0)
	_car.place(Transform3D(Basis.IDENTITY, Vector3(-80, 0.02, 0)))
	_car.gearbox.set_mode(Gearbox.Mode.AUTOMATIC)
	await _wait(0.6)
	_car.throttle = 1.0
	await _wait(4.0)
	_car.throttle = 0.0
	return _car.linear_velocity.length()


## Throws the car at a post that stands on one side of it.
func _crash(side: Vector3, speed: float) -> void:
	_car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)))
	await _wait(0.6)
	var at := Vector3(side.x, 0, side.z * 4.0)
	if side.z == 0.0:
		at = Vector3(side.x * 3.0, 0, -0.4)
	_wall.position = _car.position + at
	_wall.force_update_transform()
	await _wait(0.05)
	_car.linear_velocity = Vector3(0, 0, -speed) if side.z != 0.0 else Vector3(side.x * speed, 0, 0)
	await _wait(1.2)
	_wall.position = Vector3(0, -50, 0)
	await _wait(0.1)


func _wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
