class_name Gearbox
extends RefCounted
## Decides gear changes and pedal meaning for each transmission option.

enum Mode {
	AUTOMATIC,  ## Shifts by itself; brake becomes reverse at a standstill.
	SEQUENTIAL,  ## Driver shifts, clutch is automatic.
	MANUAL_CLUTCH,  ## Driver shifts with the clutch pressed, and can stall.
}

const NAMES := ["Automatic", "Manual sequential", "Manual with clutch"]
const STALL_RPM := 450.0

var mode := Mode.AUTOMATIC
var grinding := false  ## True briefly after a shift attempt without clutch.

var _drivetrain: Drivetrain
var _hold := 0.0
var _grind_timer := 0.0
var _road_speed := 0.0


func _init(drivetrain: Drivetrain) -> void:
	_drivetrain = drivetrain


func set_mode(new_mode: Mode) -> void:
	mode = new_mode
	_drivetrain.auto_clutch = mode != Mode.MANUAL_CLUTCH
	_drivetrain.clutch_pedal = 0.0
	if mode != Mode.MANUAL_CLUTCH:
		_drivetrain.running = true


func cycle_mode() -> void:
	set_mode((mode + 1) % Mode.size() as Mode)


## Driver asks to move the lever: +1 up, -1 down.
func shift(direction: int) -> void:
	if mode == Mode.AUTOMATIC:
		return
	if mode == Mode.MANUAL_CLUTCH and _drivetrain.clutch_pedal < 0.5:
		grinding = true
		_grind_timer = 0.3
		return
	var wanted := _drivetrain.gear + direction
	if direction < 0 and wanted > 0 and _rpm_in(wanted) > _drivetrain.spec.redline_rpm * 1.08:
		return  # Refuse a shift that would over-rev the engine.
	_drivetrain.request_gear(wanted)


func start_engine() -> void:
	if not _drivetrain.running:
		_drivetrain.running = true
		_drivetrain.engine_speed = _drivetrain.spec.idle_rpm / Drivetrain.RPM


## Updates the gearbox and returns the pedals as (throttle, brake).
func update(dt: float, throttle: float, brake: float, clutch: float, speed: float) -> Vector2:
	_hold = maxf(_hold - dt, 0.0)
	_grind_timer = maxf(_grind_timer - dt, 0.0)
	grinding = _grind_timer > 0.0
	_road_speed = speed
	match mode:
		Mode.AUTOMATIC:
			return _update_automatic(throttle, brake, speed)
		Mode.MANUAL_CLUTCH:
			_drivetrain.clutch_pedal = clutch
			if _drivetrain.running and _drivetrain.rpm() < STALL_RPM:
				_drivetrain.running = false
	return Vector2(throttle, brake)


## Engine speed the given gear would have at the current road speed, ignoring
## wheelspin so loose surfaces don't cause false upshifts.
func _rpm_in(gear: int) -> float:
	return absf(_road_speed / _drivetrain.spec.wheel_radius * _drivetrain.ratio(gear)) * Drivetrain.RPM


func _update_automatic(throttle: float, brake: float, speed: float) -> Vector2:
	var spec := _drivetrain.spec
	var gear := _drivetrain.gear
	if gear < 0:
		if throttle > 0.1 and speed > -1.0:
			_drivetrain.request_gear(1)
			return Vector2(0.0, 0.0)
		return Vector2(brake, throttle)
	if brake > 0.1 and throttle < 0.1 and speed < 0.5:
		_drivetrain.request_gear(-1)
		return Vector2(0.0, brake)
	if _hold > 0.0 or _drivetrain.is_shifting():
		return Vector2(throttle, brake)

	# Hold gears longer when pushing, change early when cruising.
	var up_at := lerpf(spec.redline_rpm * 0.568, spec.redline_rpm - 450.0, throttle)
	var down_at := lerpf(spec.redline_rpm * 0.405, spec.redline_rpm * 0.76, maxf(throttle, brake))
	if gear == 0:
		_drivetrain.request_gear(1)
	elif gear < spec.gears.size() and _drivetrain.rpm() > up_at and _rpm_in(gear + 1) > spec.redline_rpm * 0.351:
		_drivetrain.request_gear(gear + 1)
		_hold = 0.45
	elif gear > 1 and _rpm_in(gear - 1) < down_at:
		_drivetrain.request_gear(gear - 1)
		_hold = 0.2
	return Vector2(throttle, brake)
