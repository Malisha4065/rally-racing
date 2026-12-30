extends Node3D
## Measures the car on the test area and fails if it leaves realistic ranges.
## Run: godot --headless --fixed-fps 120 --path . res://tests/physics_test.tscn -- [car]

## What each car should manage: lowest and highest.
const RANGES := {
	"skarn": {"hundred": [2.8, 6.0], "top": [175.0, 215.0], "stop": [32.0, 62.0], "corner": [0.55, 1.35], "turn": [45.0, 220.0]},
	"bastion": {"hundred": [4.5, 8.5], "top": [160.0, 195.0], "stop": [36.0, 70.0], "corner": [0.50, 1.15], "turn": [35.0, 220.0]},
}

var _failures := 0
var _spec: CarSpec


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_spec = CarSpec.find(args[0] if args else "")
	print(_spec.display_name)
	for surface: int in [Surface.Type.GRAVEL, Surface.Type.TARMAC]:
		await _measure(surface)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


func _measure(surface: int) -> void:
	print("-- ", Surface.DATA[surface].name)
	var limits: Dictionary = RANGES[_spec.model]
	var area := TestArea.new()
	add_child(area)
	var car := Car.new(_spec)
	car.surface_lookup = func(_p: Vector3) -> int: return surface
	car.stoniness = 0.0  # Shows whether the car itself pulls to one side.
	add_child(car)
	car.gearbox.set_mode(Gearbox.Mode.SEQUENTIAL)
	car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)))
	await _wait(2.0)
	_check("ride height settles (m)", car.global_position.y, -0.03, 0.03)
	_check("stays still (m/s)", car.linear_velocity.length(), 0.0, 0.05)

	var time := 0.0
	var top := 0.0
	var to_hundred := 0.0
	car.throttle = 1.0
	while time < 32.0:
		await get_tree().physics_frame
		time += 1.0 / 120.0
		var speed := car.forward_speed() * 3.6
		top = maxf(top, speed)
		if to_hundred == 0.0 and speed >= 100.0:
			to_hundred = time
		if car.drivetrain.rpm() > car.spec.redline_rpm - 500.0 and car.drivetrain.gear < car.spec.gears.size() \
				and speed / 3.6 / car.spec.wheel_radius * car.drivetrain.ratio(car.drivetrain.gear) * Drivetrain.RPM > car.spec.redline_rpm * 0.7:
			car.drivetrain.request_gear(car.drivetrain.gear + 1)
	_check("0-100 km/h (s)", to_hundred, limits.hundred[0], limits.hundred[1])
	_check("top speed (km/h)", top, limits.top[0], limits.top[1])
	_check("drift from straight line (m)", absf(car.global_position.x), 0.0, 2.0)

	car.stoniness = 1.0
	var from := car.global_position
	var heading := -car.global_basis.z
	await _wait(8.0)
	var moved := car.global_position - from
	_check("wanders on stones, hands off (m in %.0f)" % moved.length(), moved.slide(heading).slide(Vector3.UP).length(), 0.0, 6.0)

	# Brake from 100 km/h.
	car.throttle = 0.0
	while car.forward_speed() * 3.6 > 100.0:
		await get_tree().physics_frame
	var start := car.global_position
	car.brake = 1.0
	time = 0.0
	while car.forward_speed() > 0.3 and time < 12.0:
		await get_tree().physics_frame
		time += 1.0 / 120.0
	_check("braking 100-0 (m)", start.distance_to(car.global_position), limits.stop[0], limits.stop[1])

	# Steady corner at moderate speed.
	car.brake = 0.0
	car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 1500)))
	await _wait(0.5)
	car.drivetrain.request_gear(2)
	var peak_g := 0.0
	var max_drift := 0.0
	time = 0.0
	while time < 12.0:
		await get_tree().physics_frame
		time += 1.0 / 120.0
		car.throttle = clampf((16.0 - car.forward_speed()) * 0.4, 0.0, 1.0)
		car.steer = clampf(time - 4.0, 0.0, 0.45)
		if time > 7.0:
			peak_g = maxf(peak_g, absf(car.angular_velocity.y * car.linear_velocity.length()) / 9.8)
			max_drift = maxf(max_drift, absf(rad_to_deg(car.drift_angle())))
	_check("cornering (g)", peak_g, limits.corner[0], limits.corner[1])
	_check("drift angle in steady corner (deg)", max_drift, 0.0, 40.0)
	_check("still upright", car.global_basis.y.y, 0.95, 1.0)

	# Handbrake should swing the tail round.
	car.steer = 0.0
	car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 1500)))
	car.linear_velocity = Vector3(0, 0, -16)
	for wheel in car.wheels:
		wheel.spin = 16.0 / car.spec.wheel_radius
	car.throttle = 0.0
	car.steer = 0.7
	car.handbrake = 1.0
	await _wait(1.6)
	_check("handbrake turn (deg)", absf(rad_to_deg(car.global_rotation.y)), limits.turn[0], limits.turn[1])
	car.queue_free()
	area.queue_free()
	await _wait(0.1)


func _wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func _check(what: String, value: float, low: float, high: float) -> void:
	var ok := value >= low and value <= high
	if not ok:
		_failures += 1
	print("%s %-38s %8.2f   (%.2f to %.2f)" % ["ok  " if ok else "FAIL", what, value, low, high])
