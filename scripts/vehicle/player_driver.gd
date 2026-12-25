class_name PlayerDriver
extends Node
## Turns keyboard, gamepad or wheel input into car controls.

var car: Car


func _init(target: Car) -> void:
	car = target


func _physics_process(dt: float) -> void:
	var rise := 1.0 - exp(-dt * 14.0)
	car.throttle = lerpf(car.throttle, Input.get_action_strength("throttle"), rise)
	car.brake = lerpf(car.brake, Input.get_action_strength("brake"), rise)
	car.handbrake = Input.get_action_strength("handbrake")

	var wanted := Input.get_axis("steer_left", "steer_right")
	var speed := absf(car.forward_speed())
	# Full lock at speed would only make the car plough straight on.
	wanted *= lerpf(1.0, 0.38, clampf((speed - 6.0) / 38.0, 0.0, 1.0))
	# Point the front wheels part-way into a slide, as a driver's hands would.
	if car.forward_speed() > 4.0:
		wanted += car.drift_angle() / deg_to_rad(car.spec.max_steer_degrees) * 0.45
	wanted = clampf(wanted, -1.0, 1.0)
	var returning := absf(wanted) < absf(car.steer)
	car.steer = move_toward(car.steer, wanted, dt * (4.5 if returning else 3.0))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("shift_up"):
		car.drivetrain.request_gear(car.drivetrain.gear + 1)
	elif event.is_action_pressed("shift_down"):
		car.drivetrain.request_gear(car.drivetrain.gear - 1)
