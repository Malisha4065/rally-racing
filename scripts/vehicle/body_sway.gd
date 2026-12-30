class_name BodySway
extends RefCounted
## Lets the body of the car squat, dive, lean and shake on its springs more than
## the physics does. It is only for the eye: from behind, the real movements are
## too small to see. The wheels stay where they are.

const PITCH := 0.0036  ## Radians for each m/s² of speeding up or braking.
const ROLL := 0.0042  ## The same for cornering.
const MOST_PUSH := 13.0  ## m/s²
const MOST_TILT := deg_to_rad(3.4)
const MOST_HEAVE := 0.055
const CENTRE := Vector3(0.0, 0.38, 0.0)  ## What the body turns about.
const SPRING := 12.5  ## rad/s of the body on its springs: two swings a second.
const DAMPING := 0.33  ## 1 = never swings back.
const SHAKE := 0.030  ## Metres on the roughest ground.
const DEEPEST := 0.15  ## Metres the wheels may go into the arches.

## How rough the ground is, 0 to 1.
const ROUGH := {
	Surface.Type.GRAVEL: 0.8, Surface.Type.TARMAC: 0.12, Surface.Type.GRASS: 1.0,
	Surface.Type.SAND: 0.75, Surface.Type.MUD: 0.8, Surface.Type.SNOW: 0.6,
	Surface.Type.ICE: 0.15, Surface.Type.PACKED_SAND: 0.7, Surface.Type.PACKED_SNOW: 0.45,
	Surface.Type.WET_TARMAC: 0.12,
}

var is_on := false
var now := Vector3.ZERO  ## Pitch and roll in radians, heave in metres.

var _car: Car
var _swing := Vector3.ZERO  ## The same before it is held within limits.
var _rate := Vector3.ZERO
var _push := Vector3.ZERO
var _last_velocity := Vector3.ZERO
var _covered := 0.0  ## Metres.
var _bumps := FastNoiseLite.new()


func _init(car: Car) -> void:
	_car = car
	_bumps.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_bumps.frequency = 1.0 / 7.0
	_bumps.fractal_octaves = 2
	car.placed.connect(rest)


func rest() -> void:
	now = Vector3.ZERO
	_swing = Vector3.ZERO
	_rate = Vector3.ZERO
	_push = Vector3.ZERO
	_last_velocity = Vector3.ZERO


## Where the body is now, compared with where the physics has it.
func step(dt: float) -> Transform3D:
	if not is_on or _car.freeze:
		rest()
		_last_velocity = _car.linear_velocity
		return Transform3D.IDENTITY
	var velocity := _car.linear_velocity
	var felt := _car.global_basis.inverse() * (velocity - _last_velocity) / dt
	_last_velocity = velocity
	_push = _push.lerp(felt.limit_length(MOST_PUSH), 1.0 - exp(-dt * 11.0))

	var speed := velocity.length()
	_covered = fmod(_covered + speed * dt, 7000.0)
	var jolts := PackedFloat32Array([0, 0, 0, 0])
	for i in 4:
		var wheel := _car.wheels[i]
		if wheel.grounded:
			# The back wheels meet the same bumps a moment later.
			var along := _covered - wheel.position.z
			jolts[i] = _bumps.get_noise_2d(along, wheel.position.x * 9.0) * ROUGH[wheel.surface] * SHAKE * 2.0 * smoothstep(0.5, 16.0, speed)
	var front := (jolts[0] + jolts[1]) * 0.5
	var rear := (jolts[2] + jolts[3]) * 0.5
	var left := (jolts[0] + jolts[2]) * 0.5
	var right := (jolts[1] + jolts[3]) * 0.5
	var soft := _car.spec.sway
	var goal := Vector3(
			-_push.z * PITCH * soft + (front - rear) / _car.spec.wheelbase,
			_push.x * ROLL * soft + (right - left) / _car.spec.track,
			(front + rear) * 0.5)
	_rate += ((goal - _swing) * SPRING * SPRING - _rate * 2.0 * DAMPING * SPRING) * dt
	_swing += _rate * dt
	now = Vector3(_limited(_swing.x, MOST_TILT), _limited(_swing.y, MOST_TILT), _limited(_swing.z, MOST_HEAVE))

	var tilt := Basis(Vector3.RIGHT, now.x) * Basis(Vector3.BACK, now.y)
	var pose := Transform3D(tilt, CENTRE - tilt * CENTRE + Vector3.UP * now.z)
	# Never sinks so far that a tyre comes through the bodywork.
	var lift := 0.0
	for wheel in _car.wheels:
		var drop := wheel.position.y - (pose * wheel.position).y
		lift = maxf(lift, minf(drop, wheel.compression + drop - DEEPEST))
	pose.origin.y += lift
	return pose


## Gets harder to move the closer it is to the limit.
func _limited(value: float, most: float) -> float:
	return most * tanh(value / most)
