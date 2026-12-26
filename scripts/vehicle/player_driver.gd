class_name PlayerDriver
extends Node
## Turns keyboard, gamepad or wheel input into car controls.

var car: Car


func _init(target: Car) -> void:
	car = target


func set_active(active: bool) -> void:
	set_physics_process(active)
	set_process_unhandled_input(active)
	car.throttle = 0.0
	car.brake = 0.0
	car.handbrake = 0.0
	car.steer = 0.0



func _physics_process(dt: float) -> void:
	var rise := 1.0 - exp(-dt * 14.0)
	car.throttle = lerpf(car.throttle, Input.get_action_strength("throttle"), rise)
	car.brake = lerpf(car.brake, Input.get_action_strength("brake"), rise)
	car.handbrake = Input.get_action_strength("handbrake")
	car.clutch = move_toward(car.clutch, Input.get_action_strength("clutch"), dt * 6.0)

	var wanted := Input.get_axis("steer_left", "steer_right")
	var speed := absf(car.forward_speed())
	# Full lock at speed would only make the car plough straight on.
	wanted *= lerpf(1.0, 0.38, clampf((speed - 6.0) / 38.0, 0.0, 1.0))
	# Point the front wheels part-way into a slide, as a driver's hands would.
	if car.forward_speed() > 4.0:
		var follow := car.drift_angle() / deg_to_rad(car.spec.max_steer_degrees) * car.self_steer
		if car.self_steer > 1.0 and wanted * follow > 0.0:
			# The driver steers against the slide as well. Both together would
			# throw the car to the other side.
			wanted = signf(follow) * maxf(absf(wanted), absf(follow))
		else:
			wanted += follow
	wanted = clampf(wanted, -1.0, 1.0)
	var returning := absf(wanted) < absf(car.steer)
	car.steer = move_toward(car.steer, wanted, dt * (4.5 if returning else 3.0))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("shift_up"):
		car.gearbox.shift(1)
	elif event.is_action_pressed("shift_down"):
		car.gearbox.shift(-1)
	elif event.is_action_pressed("gearbox_mode"):
		car.gearbox.cycle_mode()
		Settings.write("game", "gearbox", car.gearbox.mode)
	elif event.is_action_pressed("wipers"):
		car.model.toggle_wipers()
	elif event.is_action_pressed("starter"):
		car.gearbox.start_engine()
