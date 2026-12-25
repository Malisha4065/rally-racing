class_name CarCamera
extends Camera3D
## Chase, cockpit, bonnet and bumper views.

enum View { COCKPIT, BONNET, BUMPER, CHASE }

const MOUNTS := {
	View.COCKPIT: Vector3(-0.36, 1.135, 0.35),
	View.BONNET: Vector3(0.0, 1.12, -0.75),
	View.BUMPER: Vector3(0.0, 0.55, -2.15),
}

var car: Car
var view := View.CHASE
var _heading := Vector3.FORWARD
var _last_velocity := Vector3.ZERO
var _push := Vector3.ZERO  ## Smoothed acceleration the driver feels.


func _init(target: Car) -> void:
	car = target
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	near = 0.05
	far = 6000.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera"):
		set_view((view + 1) % View.size() as View)


func set_view(new_view: View) -> void:
	view = new_view
	car.model.set_inside(view == View.COCKPIT)


func _physics_process(dt: float) -> void:
	var felt := car.global_basis.inverse() * (car.linear_velocity - _last_velocity) / dt
	_last_velocity = car.linear_velocity
	_push = _push.lerp(felt.limit_length(40.0), 1.0 - exp(-dt * 7.0))


func _process(dt: float) -> void:
	var body := car.get_global_transform_interpolated()
	var speed := car.linear_velocity.length()
	if view != View.CHASE:
		var mount: Vector3 = MOUNTS[view]
		var look := Basis.IDENTITY
		fov = 68.0
		if view == View.COCKPIT:
			# The belts let the driver's head move a little, and the eyes lead
			# into corners.
			fov = 70.0
			mount -= Vector3(_push.x * 0.0022, _push.y * 0.0014, _push.z * 0.0028)
			look = Basis.from_euler(Vector3(deg_to_rad(-3.5) + _push.z * 0.0012, -car.steer * 0.07, -_push.x * 0.0018))
		global_transform = body * Transform3D(look, mount)
		return
	var wanted := -body.basis.z
	if speed > 4.0:
		wanted = wanted.lerp(car.linear_velocity / speed, 0.5)
	wanted.y = 0.0
	_heading = _heading.lerp(wanted.normalized(), 1.0 - exp(-dt * 5.0))
	if _heading.length() < 0.05:
		_heading = wanted
	_heading = _heading.normalized()
	fov = 62.0 + clampf(speed * 0.25, 0.0, 14.0)
	var focus := body.origin + Vector3.UP * 1.15
	global_position = focus - _heading * 5.4 + Vector3.UP * 1.0
	look_at(focus + _heading * 3.0)


func snap() -> void:
	_heading = -car.global_basis.z
