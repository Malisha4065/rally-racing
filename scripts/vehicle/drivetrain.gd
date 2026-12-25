class_name Drivetrain
extends RefCounted
## Engine, turbo, clutch, gears and differentials.
## Wheel order everywhere is front-left, front-right, rear-left, rear-right.

const RPM := 60.0 / TAU

var spec: CarSpec
var engine_speed := 0.0  ## rad/s
var boost := 0.0
var gear := 1  ## -1 reverse, 0 neutral
var running := true
var clutch_pedal := 0.0  ## 1 = pressed
var auto_clutch := true
var power := 1.0  ## Less than 1 when the engine is damaged.
var shift_slowness := 1.0
var held := false  ## Waiting at the start: the engine can rev freely.
var limiter_active := false
var shift_timer := 0.0

var _target_gear := 1
var _shares := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])


func _init(car_spec: CarSpec) -> void:
	spec = car_spec
	engine_speed = spec.idle_rpm / RPM
	var front := spec.front_drive * 0.5
	var rear := (1.0 - spec.front_drive) * 0.5
	_shares = PackedFloat32Array([front, front, rear, rear])


func rpm() -> float:
	return engine_speed * RPM


func ratio(for_gear: int) -> float:
	if for_gear == 0:
		return 0.0
	if for_gear < 0:
		return -spec.reverse_gear * spec.final_drive
	return spec.gears[for_gear - 1] * spec.final_drive


func is_shifting() -> bool:
	return shift_timer > 0.0


## The gear being shifted to, or the one engaged.
func gear_wanted() -> int:
	return _target_gear if is_shifting() else gear


func request_gear(new_gear: int) -> void:
	new_gear = clampi(new_gear, -1, spec.gears.size())
	if new_gear == gear or is_shifting():
		return
	_target_gear = new_gear
	shift_timer = spec.shift_time * shift_slowness


func reset() -> void:
	gear = 1
	_target_gear = 1
	shift_timer = 0.0
	boost = 0.0
	running = true
	engine_speed = spec.idle_rpm / RPM


## Shift timing and turbo spool, once per physics tick.
func tick(dt: float, throttle: float) -> void:
	if shift_timer > 0.0:
		shift_timer -= dt
		if shift_timer <= 0.0:
			gear = _target_gear
	var spool := clampf((rpm() - 1600.0) / 2000.0, 0.0, 1.0) * throttle if spec.turbo_share > 0.0 else 0.0
	var lag := spec.turbo_lag if spool > boost else spec.turbo_lag * 1.8
	boost += (spool - boost) * (1.0 - exp(-dt / lag))


func full_torque(at_rpm: float) -> float:
	var curve := spec.torque_curve
	for i in range(1, curve.size()):
		if at_rpm <= curve[i].x:
			var t := inverse_lerp(curve[i - 1].x, curve[i].x, at_rpm)
			return lerpf(curve[i - 1].y, curve[i].y, t)
	return 0.0


func _engine_torque(throttle: float) -> float:
	var now := rpm()
	var friction := spec.engine_braking * (0.35 + 0.65 * now / spec.redline_rpm)
	if not running:
		return -friction * clampf(engine_speed / 5.0, 0.0, 1.0)
	if now > spec.redline_rpm:
		limiter_active = true
	elif now < spec.redline_rpm - 180.0:
		limiter_active = false
	if limiter_active or is_shifting():
		throttle = 0.0
	# The idle controller adds just enough throttle to keep the engine alive.
	throttle = maxf(throttle, clampf((spec.idle_rpm - now) / 250.0 + 0.12, 0.0, 0.6))
	# A sick engine still pulls away, but runs out of breath at high revs.
	var breath := lerpf(1.0, power, clampf((now - 1800.0) / 3000.0, 0.0, 1.0))
	var available := full_torque(now) * breath * (1.0 - spec.turbo_share + spec.turbo_share * boost)
	return throttle * (available + friction) - friction


func _clutch_capacity(gearbox_speed: float) -> float:
	if gear == 0 or held or is_shifting():
		return 0.0
	var engaged := 1.0 - clutch_pedal
	if auto_clutch:
		var rolling := clampf((gearbox_speed * RPM - 1100.0) / 700.0, 0.0, 1.0)
		var launching := clampf((rpm() - 1500.0) / 2600.0, 0.0, 1.0)
		engaged = minf(engaged, maxf(rolling, launching))
	return engaged * spec.clutch_torque


## Advances the engine by dt and returns the drive torque for each wheel.
func step(dt: float, throttle: float, wheel_speeds: PackedFloat32Array) -> PackedFloat32Array:
	var gear_ratio := ratio(gear)
	var gearbox_speed := 0.0
	var share_squares := 0.0
	for i in 4:
		gearbox_speed += wheel_speeds[i] * _shares[i] * gear_ratio
		share_squares += _shares[i] * _shares[i]

	# Find the torque that would lock the clutch this step, then limit it to
	# what the clutch can hold. This stays stable at any stiffness.
	var free_engine_speed := engine_speed + _engine_torque(throttle) * dt / spec.engine_inertia
	var clutch_torque := 0.0
	var capacity := _clutch_capacity(gearbox_speed)
	if capacity > 0.0:
		var compliance := 1.0 / spec.engine_inertia \
				+ gear_ratio * gear_ratio * share_squares / spec.wheel_inertia
		clutch_torque = (free_engine_speed - gearbox_speed) / (dt * compliance)
		clutch_torque = clampf(clutch_torque, -capacity, capacity)
	engine_speed = maxf(free_engine_speed - clutch_torque * dt / spec.engine_inertia, 0.0)

	var output := clutch_torque * gear_ratio
	var torques := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	for i in 4:
		torques[i] = output * _shares[i]
	_lock_axle(torques, wheel_speeds, 0, 1, output, dt)
	_lock_axle(torques, wheel_speeds, 2, 3, output, dt)
	if spec.front_drive > 0.0 and spec.front_drive < 1.0:
		_lock_centre(torques, wheel_speeds, output, dt)
	return torques


func _lock_axle(torques: PackedFloat32Array, speeds: PackedFloat32Array,
		a: int, b: int, output: float, dt: float) -> void:
	if _shares[a] <= 0.0:
		return
	var limit := spec.diff_preload + absf(output) * _shares[a] * spec.diff_lock
	var full_lock := (speeds[a] - speeds[b]) * spec.wheel_inertia / (2.0 * dt)
	var transfer := clampf(full_lock, -limit, limit)
	torques[a] -= transfer
	torques[b] += transfer


func _lock_centre(torques: PackedFloat32Array, speeds: PackedFloat32Array,
		output: float, dt: float) -> void:
	var limit := spec.diff_preload + absf(output) * 0.5 * spec.diff_lock
	var difference := (speeds[0] + speeds[1] - speeds[2] - speeds[3]) * 0.5
	var full_lock := difference * spec.wheel_inertia / (2.0 * dt)
	var transfer := clampf(full_lock, -limit, limit) * 0.5
	torques[0] -= transfer
	torques[1] -= transfer
	torques[2] += transfer
	torques[3] += transfer
