extends Node3D
## Checks that the car model's moving parts follow the controls.
## Run: godot --headless --fixed-fps 120 --path . res://tests/model_test.tscn

var _failures := 0


func _ready() -> void:
	add_child(TestArea.new())
	var car := Car.new(CarSpec.find(OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else ""))
	add_child(car)
	car.gearbox.set_mode(Gearbox.Mode.SEQUENTIAL)
	car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)))
	var model := car.model
	model.set_inside(true)
	await _wait(1.0)

	for part: String in ["Body", "Details", "Glass", "Cockpit", "SteeringWheel", "Display",
			"Shifter", "Handbrake", "WiperLeft", "WiperRight", "PaddleLeft", "PaddleRight",
			"Driver", "DriverHead", "Codriver", "HandLeft", "HandRight", "ArmLeft", "ArmRight"]:
		if not model._parts.has(part):
			_check("model has a " + part, false)
	var size: AABB = model._parts.Body.get_aabb()
	var wanted: Vector2 = {"skarn": Vector2(4.05, 1.89), "bastion": Vector2(3.82, 1.75)}[car.spec.model]
	_check("body is %.2f m long, %.2f m wide" % [size.size.z, size.size.x],
			absf(size.size.z - wanted.x) < 0.15 and absf(size.size.x - wanted.y) < 0.06)
	_check("nose points forward", model._parts.SteeringWheel.position.z < 0.0)
	_check("driver sits on the left", model._parts.SteeringWheel.position.x < 0.0)

	for i in 4:
		var hub := car.wheels[i].hub.position
		var sunk := car.wheels[i].sunk
		_check("wheel %d sits on the ground (hub at %.3f m, %.3f m deep)" % [i, hub.y, sunk], absf(hub.y + sunk - car.spec.wheel_radius) < 0.02)

	if model._parts.has("AxleFront"):
		var axle: Node3D = model._parts.AxleFront
		var middle := (car.wheels[0].hub.position + car.wheels[1].hub.position) * 0.5
		_check("front axle lies between its wheels", axle.position.distance_to(middle) < 0.01)
		_check("four springs stand on the axles", model._coils.size() == 4
				and model._coils.all(func(coil: Node3D) -> bool: return absf(coil.scale.y - 1.0) < 0.06))

	# The mark at the top of the steering wheel should move left for a left turn.
	car.steer = -0.3
	await _wait(0.2)
	var rim: Vector3 = model._parts.SteeringWheel.transform * Vector3(0, 0, -0.165)
	_check("steering wheel turns left for left", rim.x < model._parts.SteeringWheel.position.x - 0.05)
	var nose := -car.wheels[0].hub.basis.z
	_check("both hands hold the turned wheel", _off_rim(model, 0) < 0.02 and _off_rim(model, 1) < 0.02)
	_check("front wheels turn left too", nose.x < -0.1)
	_check("rear wheels stay straight", car.wheels[2].hub.basis.is_equal_approx(Basis.IDENTITY))
	car.steer = 0.0

	await _check_hands(car)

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
	await _wait(0.4)  # The right hand has to get there first.
	var pulled: Vector3 = model._parts.Handbrake.basis * Vector3.UP - rest * Vector3.UP
	_check("handbrake pulls towards the driver", pulled.z > 0.1)
	var held: Vector3 = model._parts.Handbrake.transform * Vector3(0, 0.292, 0)
	_check("right hand pulls the handbrake", model._parts.HandRight.position.distance_to(held) < 0.03)
	_check("left hand stays on the wheel", _off_rim(model, 0) < 0.02)
	car.handbrake = 0.0
	await _wait(0.4)
	_check("right hand goes back to the wheel", _off_rim(model, 1) < 0.02)

	car.throttle = 1.0
	await _wait(3.0)
	_check("dash shows the speed (%d km/h)" % roundi(model.dash._shown_speed),
			absf(model.dash._shown_speed - car.forward_speed() * 3.6) < 25.0 and model.dash._shown_speed > 20.0)
	_check("dust builds up while driving", model.dirt > CarModel.FRESH_DIRT)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


## Winds the wheel from lock to lock, as fast as a driver would.
func _check_hands(car: Car) -> void:
	var model := car.model
	var worst_gap := 0.0
	var loose := 0
	var both_loose := 0
	var stretched := 0.0
	for i in 480:
		car.steer = sin(i / 480.0 * TAU * 2.0)
		await get_tree().physics_frame
		await get_tree().process_frame
		var off := [_off_rim(model, 0) > 0.02, _off_rim(model, 1) > 0.02]
		loose += int(off[0] or off[1])
		both_loose += int(off[0] and off[1])
		for arm in model.crew.arms:
			worst_gap = maxf(worst_gap, absf(arm.shoulder.distance_to(arm.elbow) - CrewPose.UPPER))
			worst_gap = maxf(worst_gap, absf(arm.elbow.distance_to(arm.wrist) - CrewPose.FORE))
			var home := Vector3(-0.36 + CrewPose.SHOULDER.x * arm.side, CrewPose.SHOULDER.y, CrewPose.SHOULDER.z) + car.spec.cabin
			stretched = maxf(stretched, arm.shoulder.distance_to(home))
	_check("hands take a fresh hold when winding lock to lock (%d%% of the time)" % (loose / 4.8), loose > 5 and loose < 240)
	_check("one hand always holds the wheel", both_loose == 0)
	_check("arms keep their length (%.0f mm off)" % (worst_gap * 1000.0), worst_gap < 0.005)
	_check("shoulders stay in the seat (%.0f mm)" % (stretched * 1000.0), stretched < 0.14)
	car.steer = 0.0
	await _wait(0.5)


## Distance from a hand to the nearest point of the steering wheel's rim.
func _off_rim(model: CarModel, hand: int) -> float:
	var wheel: Node3D = model._parts.SteeringWheel
	var place: Vector3 = wheel.transform.affine_inverse() * model.crew.arms[hand].hand.position
	var flat := Vector2(place.x, -place.z)
	return Vector2(maxf(flat.length() - 0.165, 0.0) if flat.y > -0.12 else 0.0, place.y).length()


func _wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
