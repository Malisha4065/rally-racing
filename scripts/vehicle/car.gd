class_name Car
extends RigidBody3D
## Rally car simulated with four suspension rays and a slip-based tyre model.

## The car was put somewhere new, rather than driven there.
signal placed
## Hit something: the place and the shove in car space, and m/s lost.
signal hit(point: Vector3, push: Vector3, speed: float)

const SUBSTEPS := 4
const RAY_TOP := 0.8
const MIN_SLIP_SPEED := 3.0
const AIR_DENSITY := 1.2

## How high the stones and holes are that the wheels roll over, in metres.
const STONES := {
	Surface.Type.GRAVEL: 0.022, Surface.Type.GRASS: 0.034, Surface.Type.SAND: 0.016,
	Surface.Type.PACKED_SAND: 0.014, Surface.Type.MUD: 0.022, Surface.Type.SNOW: 0.016,
	Surface.Type.PACKED_SNOW: 0.010,
}
## How deep the tyres press into the ground, in metres.
const SINKS := {
	Surface.Type.GRAVEL: 0.016, Surface.Type.GRASS: 0.020, Surface.Type.SAND: 0.038,
	Surface.Type.PACKED_SAND: 0.018, Surface.Type.MUD: 0.034, Surface.Type.SNOW: 0.040,
	Surface.Type.PACKED_SNOW: 0.016,
}

class Wheel:
	var position := Vector3.ZERO  ## Contact patch in car space at rest.
	var is_front := false
	var spin := 0.0  ## rad/s
	var angle := 0.0
	var compression := 0.0
	var load := 0.0
	var grounded := false
	var contact := Vector3.ZERO
	var normal := Vector3.UP
	var surface := Surface.Type.GRAVEL
	var slip := 0.0  ## 1 = at the grip limit, more = sliding.
	var skid := Vector3.ZERO  ## m/s of the rubber over the ground.
	var sunk := 0.0  ## Metres into loose ground, only for the eye.
	var hub: Node3D  ## Moves with suspension and steering.
	var visual: Node3D  ## Child of hub that also spins.

var spec: CarSpec
var drivetrain: Drivetrain
var gearbox: Gearbox
var model: CarModel
var damage := Damage.new()
var wheels: Array[Wheel] = []
var steer_angle := 0.0
var stoniness := 1.0  ## Times the usual height of stones and holes.
var self_steer := 0.45  ## How far the front wheels follow a slide by themselves.
var in_snow := 0.0  ## How deep a corner is in a snowbank, 0 to 1,
var snow_side := Vector3.ZERO  ## and which corner, in car space.

## Driver inputs. Steering is -1 (left) to 1 (right), the rest are 0 to 1.
var throttle := 0.0
var brake := 0.0
var steer := 0.0
var handbrake := 0.0
var clutch := 0.0
## Held on the brakes, at the start line and after the finish.
var held := false:
	set(value):
		held = value
		drivetrain.held = value

## Returns the Surface.Type at a world position.
var surface_lookup := func(_position: Vector3) -> int: return Surface.Type.GRAVEL

var _sag := 0.0
## What these tyres make of each Surface.Type.
var _grip := PackedFloat32Array()
var _drag := PackedFloat32Array()
var _stones := FastNoiseLite.new()
var _velocity_before := Vector3.ZERO
var _cough := 0.0  ## Seconds left of a misfire.
## Pedals after the gearbox has interpreted them (swapped in auto reverse).
var _drive_pedal := 0.0
var _brake_pedal := 0.0
var _ray := PhysicsRayQueryParameters3D.new()


func _init(car_spec: CarSpec = null) -> void:
	spec = car_spec if car_spec else CarSpec.new()
	drivetrain = Drivetrain.new(spec)
	gearbox = Gearbox.new(drivetrain)
	mass = spec.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = spec.centre_of_mass
	var size := spec.body_size
	inertia = Vector3(
		size.y * size.y + size.z * size.z,
		size.x * size.x + size.z * size.z,
		size.x * size.x + size.y * size.y) * spec.mass / 12.0
	continuous_cd = true
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 6
	hit.connect(damage.take)
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.35
	physics_material_override.bounce = 0.05
	_sag = spec.mass * 9.8 / 4.0 / spec.spring_rate
	_stones.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_stones.frequency = 1.0 / 1.8
	_stones.fractal_octaves = 1
	for type in Surface.DATA.size():
		_grip.append(Surface.DATA[type].grip * spec.tyre_grip.get(type, 1.0))
		_drag.append(Surface.DATA[type].drag * spec.tyre_drag.get(type, 1.0))

	_add_hull(Vector3(size.x, size.y * 0.42, size.z), Vector3(0, size.y * 0.42, 0))
	_add_hull(Vector3(size.x * 0.78, size.y * 0.4, size.z * 0.5), Vector3(0, size.y * 0.8, 0.2))
	for i in 4:
		var wheel := Wheel.new()
		wheel.is_front = i < 2
		wheel.position = Vector3(
			(-0.5 if i % 2 == 0 else 0.5) * spec.track, 0.0,
			(-0.5 if i < 2 else 0.5) * spec.wheelbase)
		wheels.append(wheel)


## Changes to studded winter tyres.
func fit_studs() -> void:
	# Snow holds the tail so little that the wheels must follow a slide fully.
	# With less, the car spins as soon as the driver lets go.
	self_steer = 1.1
	for type: int in Surface.STUDS:
		_grip[type] = Surface.DATA[type].grip * spec.tyre_grip.get(type, 1.0) * Surface.STUDS[type]


## Peak friction of these tyres on a Surface.Type.
func grip_on(type: int) -> float:
	return _grip[type]


func _ready() -> void:
	_ray.exclude = [get_rid()]
	_ray.collision_mask = 1  # Wheels roll on the ground, not on tree trunks.
	collision_mask = 1 | Forest.TRUNK_LAYER
	model = CarModel.new(self)
	add_child(model)


func _add_hull(size: Vector3, offset: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = offset
	add_child(shape)


func brake_pedal() -> float:
	return _brake_pedal


## How hard the engine is pulling, from 0 to 1.
func engine_effort() -> float:
	if not drivetrain.running or drivetrain.limiter_active or drivetrain.is_shifting():
		return 0.0
	return _drive_pedal


func forward_speed() -> float:
	return -global_basis.z.dot(linear_velocity)


## Angle between where the car points and where it travels, positive when
## travelling to the right of the nose.
func drift_angle() -> float:
	var local := global_basis.inverse() * linear_velocity
	if Vector2(local.x, local.z).length() < 3.0:
		return 0.0
	return atan2(local.x, absf(local.z))


func place(at: Transform3D) -> void:
	global_transform = at
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_velocity_before = Vector3.ZERO
	drivetrain.reset()
	for wheel in wheels:
		wheel.spin = 0.0
	reset_physics_interpolation()
	placed.emit()


func _physics_process(dt: float) -> void:
	var pedals := gearbox.update(dt, throttle, 0.0 if held else brake, clutch, forward_speed())
	_drive_pedal = pedals.x
	_brake_pedal = 1.0 if held else pedals.y
	_suffer(dt)
	drivetrain.tick(dt, _drive_pedal)
	steer_angle = -damage.steer(steer) * deg_to_rad(spec.max_steer_degrees)
	_update_suspension()
	_update_tyres(dt)
	_apply_aerodynamics()
	if held and linear_velocity.length() < 0.6:
		# Locked wheels still creep on a slope, so pin the car down.
		linear_velocity = linear_velocity.project(global_basis.y)
	_update_visuals(dt)


## Feels what is broken.
func _suffer(dt: float) -> void:
	drivetrain.power = damage.power()
	drivetrain.shift_slowness = damage.shift_slowness()
	_cough -= dt
	if damage.misfires() and drivetrain.rpm() > 3500.0 and randf() < dt * 2.2 * damage.engine:
		_cough = randf_range(0.05, 0.16)
	if _cough > 0.0:
		_drive_pedal = 0.0


## Runs after each physics step, when the results of collisions are known.
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var change := state.linear_velocity - _velocity_before
	_velocity_before = state.linear_velocity
	var count := state.get_contact_count()
	if count == 0 or change.length() < Damage.HARMLESS:
		return
	var middle := Vector3.ZERO
	for i in count:
		middle += state.get_contact_local_position(i) / count
	var to_car := state.transform.affine_inverse()
	hit.emit(to_car * middle, (to_car.basis * change).normalized(), change.length())


func _update_suspension() -> void:
	var up := global_basis.y
	var space := get_world_3d().direct_space_state
	var rolling := smoothstep(0.5, 4.0, linear_velocity.length())
	for wheel in wheels:
		var top := global_transform * (wheel.position + Vector3.UP * RAY_TOP)
		var reach := RAY_TOP + _sag
		_ray.from = top
		_ray.to = top - up * reach
		var hit := space.intersect_ray(_ray)
		wheel.grounded = not hit.is_empty()
		if not wheel.grounded:
			wheel.compression = 0.0
			wheel.load = 0.0
			continue
		wheel.contact = hit.position
		wheel.normal = hit.normal
		wheel.compression = reach - top.distance_to(wheel.contact)
		wheel.surface = surface_lookup.call(wheel.contact)
		# Stones and holes too small for the shape of the road.
		var stone: float = STONES.get(wheel.surface, 0.001) * stoniness * _stones.get_noise_2d(wheel.contact.x, wheel.contact.z)
		wheel.compression = maxf(wheel.compression + stone * rolling, 0.0)

	for i in 4:
		var wheel := wheels[i]
		if not wheel.grounded:
			continue
		var closing := -_velocity_at(wheel.contact).dot(wheel.normal)
		var damping := (spec.damping_bump if closing > 0.0 else spec.damping_rebound) * damage.damping(i)
		var force := wheel.compression * spec.spring_rate + closing * damping
		# Bump stop: stiffens sharply near the end of the travel.
		var past_stop := wheel.compression - spec.travel * 0.8
		if past_stop > 0.0:
			force += past_stop * spec.spring_rate * 6.0
		var opposite := wheels[i ^ 1]
		var anti_roll := spec.anti_roll_front if wheel.is_front else spec.anti_roll_rear
		force += (wheel.compression - opposite.compression) * anti_roll
		wheel.load = clampf(force, 0.0, spec.mass * 9.8 * 4.0)
		apply_force(wheel.normal * wheel.load, wheel.contact - global_position)


func _velocity_at(point: Vector3) -> Vector3:
	var centre := global_transform * center_of_mass
	return linear_velocity + angular_velocity.cross(point - centre)


func _update_tyres(dt: float) -> void:
	var h := dt / SUBSTEPS
	var radius := spec.wheel_radius
	var forwards: Array[Vector3] = []
	var sides: Array[Vector3] = []
	var roll_speed := PackedFloat32Array([0, 0, 0, 0])
	var side_speed := PackedFloat32Array([0, 0, 0, 0])
	var grip := PackedFloat32Array([0, 0, 0, 0])
	var spins := PackedFloat32Array([0, 0, 0, 0])
	var force_long := PackedFloat32Array([0, 0, 0, 0])
	var force_lat := PackedFloat32Array([0, 0, 0, 0])
	var rest_load := spec.mass * 9.8 / 4.0

	for i in 4:
		var wheel := wheels[i]
		var heading := -global_basis.z
		if wheel.is_front:
			heading = heading.rotated(global_basis.y, steer_angle)
		var forward := heading.slide(wheel.normal).normalized()
		forwards.append(forward)
		sides.append(forward.cross(wheel.normal))
		spins[i] = wheel.spin
		if wheel.grounded:
			var velocity := _velocity_at(wheel.contact)
			roll_speed[i] = velocity.dot(forward)
			side_speed[i] = velocity.dot(sides[i])
			# Tyres grip proportionally less as they are loaded harder.
			var sensitivity := clampf(1.08 - 0.08 * wheel.load / rest_load, 0.7, 1.08)
			grip[i] = _grip[wheel.surface] * sensitivity * wheel.load * damage.grip(i)

	for _n in SUBSTEPS:
		var drive := drivetrain.step(h, _drive_pedal, spins)
		for i in 4:
			var wheel := wheels[i]
			var surface: Dictionary = Surface.DATA[wheel.surface]
			var road_force := 0.0
			var stiffness := 0.0
			if wheel.grounded:
				var reference := maxf(absf(roll_speed[i]), MIN_SLIP_SPEED)
				var slip_long: float = (spins[i] * radius - roll_speed[i]) \
						/ (reference * surface.slip_long)
				var slip_lat: float = side_speed[i] / (reference * surface.slip_lat)
				var slip := maxf(sqrt(slip_long * slip_long + slip_lat * slip_lat), 0.001)
				var curve := 2.0 * slip / (1.0 + slip * slip)
				if slip > 1.0:
					curve = surface.slide + (1.0 - surface.slide) * curve
				var scale := grip[i] * curve / slip
				road_force = scale * slip_long
				stiffness = scale * radius / (reference * surface.slip_long)
				wheel.slip = slip
				force_lat[i] -= scale * slip_lat / SUBSTEPS
			else:
				wheel.slip = 0.0

			var bias := spec.brake_front_bias if wheel.is_front else 1.0 - spec.brake_front_bias
			var braking := _brake_pedal * spec.brake_torque * bias * 0.5
			if not wheel.is_front:
				braking += handbrake * spec.handbrake_torque * 0.5
			braking += _drag[wheel.surface] * wheel.load * radius
			# Implicit step: the tyre force is stiff at low speed, so divide by
			# its slope to stay stable.
			var damping: float = 1.0 + h * stiffness * radius / spec.wheel_inertia
			var gain := h / (spec.wheel_inertia * damping)
			var unbraked := spins[i] + (drive[i] - road_force * radius) * gain
			var new_spin := move_toward(unbraked, 0.0, braking * gain)
			# Use the tyre force that matches the new wheel speed.
			force_long[i] += (road_force + stiffness * (new_spin - spins[i])) / SUBSTEPS
			spins[i] = new_spin

	for i in 4:
		var wheel := wheels[i]
		wheel.spin = spins[i]
		wheel.skid = forwards[i] * (roll_speed[i] - spins[i] * radius) + sides[i] * side_speed[i]
		if wheel.grounded:
			apply_force(forwards[i] * force_long[i] + sides[i] * force_lat[i],
					wheel.contact - global_position)


func _apply_aerodynamics() -> void:
	var speed := linear_velocity.length()
	var pressure := 0.5 * AIR_DENSITY * speed
	apply_central_force(-linear_velocity * pressure * spec.drag_area)
	apply_central_force(-global_basis.y * pressure * speed * spec.downforce_area)


func _update_visuals(dt: float) -> void:
	for i in 4:
		var wheel := wheels[i]
		wheel.angle = wrapf(wheel.angle - wheel.spin * dt, -PI, PI)
		if wheel.visual:
			# Loose ground gives way under the tyre.
			var deep: float = SINKS.get(wheel.surface, 0.004) if wheel.grounded else 0.0
			wheel.sunk = lerpf(wheel.sunk, deep, 1.0 - exp(-dt * 9.0))
			var height := spec.wheel_radius - _sag + minf(wheel.compression, spec.travel) - wheel.sunk
			wheel.hub.position = wheel.position + Vector3.UP * height
			# A bent wheel leans in and points the wrong way.
			var lean := damage.suspension[i] * (-0.16 if i % 2 == 0 else 0.16)
			wheel.hub.basis = Basis(Vector3.UP, (steer_angle if wheel.is_front else 0.0) + lean * 0.5) * Basis(Vector3.BACK, lean)
			wheel.visual.basis = Basis(Vector3.RIGHT, wheel.angle)
