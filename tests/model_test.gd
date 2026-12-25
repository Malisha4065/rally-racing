extends Node3D
## Checks that the car model's moving parts follow the controls.
## Run: godot --headless --fixed-fps 120 --path . res://tests/model_test.tscn

var _failures := 0


func _ready() -> void:
	add_child(TestArea.new())
	var car := Car.new()
	add_child(car)
	car.gearbox.set_mode(Gearbox.Mode.SEQUENTIAL)
	car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)))
	var model := car.model
	model.set_inside(true)
	await _wait(1.0)

	for part: String in ["Body", "Details", "Glass", "Cockpit", "SteeringWheel", "Display",
			"Shifter", "Handbrake", "WiperLeft", "WiperRight"]:
		if not model._parts.has(part):
			_check("model has a " + part, false)
	var size: AABB = model._parts.Body.get_aabb()
	_check("body is %.2f m long, %.2f m wide" % [size.size.z, size.size.x],
			absf(size.size.z - 4.05) < 0.15 and absf(size.size.x - 1.76) < 0.12)
	_check("nose points forward", model._parts.SteeringWheel.position.z < 0.0)
	_check("driver sits on the left", model._parts.SteeringWheel.position.x < 0.0)

	for i in 4:
		var hub := car.wheels[i].hub.position
		_check("wheel %d sits on the ground (hub at %.3f m)" % [i, hub.y], absf(hub.y - car.spec.wheel_radius) < 0.02)

	# The mark at the top of the steering wheel should move left for a left turn.
	car.steer = -0.3
	await _wait(0.2)
	var rim: Vector3 = model._parts.SteeringWheel.transform * Vector3(0, 0, -0.165)
	_check("steering wheel turns left for left", rim.x < model._parts.SteeringWheel.position.x - 0.05)
	var nose := -car.wheels[0].hub.basis.z
	_check("front wheels turn left too", nose.x < -0.1)
	_check("rear wheels stay straight", car.wheels[2].hub.basis.is_equal_approx(Basis.IDENTITY))
	car.steer = 0.0

	var rest: Basis = model._parts.WiperLeft.basis
	var blade := func() -> Vector3: return model._parts.WiperLeft.basis * Vector3(-0.4, 0, 0)
	var low: float = blade.call().y
	model.toggle_wipers()
	await _wait(0.55)
	_check("wipers sweep up the screen (%.2f m)" % (blade.call().y - low), blade.call().y > low + 0.05)
	model.toggle_wipers()
	await _wait(1.5)
	_check("wipers park where they started", model._parts.WiperLeft.basis.is_equal_approx(rest))

	var lamps: ShaderMaterial = model._materials.brakelight
	car.brake = 1.0
	await _wait(0.1)
	_check("brake lights come on", lamps.get_shader_parameter("glow_strength") > 1.0)
	car.brake = 0.0
	await _wait(0.1)
	_check("brake lights go off", lamps.get_shader_parameter("glow_strength") == 0.0)

	rest = model._parts.Handbrake.basis
	car.handbrake = 1.0
	await _wait(0.1)
	var pulled: Vector3 = model._parts.Handbrake.basis * Vector3.UP - rest * Vector3.UP
	_check("handbrake pulls towards the driver", pulled.z > 0.1)
	car.handbrake = 0.0

	car.throttle = 1.0
	await _wait(3.0)
	_check("dash shows the speed (%d km/h)" % roundi(model.dash._shown_speed),
			absf(model.dash._shown_speed - car.forward_speed() * 3.6) < 25.0 and model.dash._shown_speed > 20.0)
	_check("dust builds up while driving", model.dirt > 0.0)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


func _wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
