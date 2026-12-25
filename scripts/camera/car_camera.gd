class_name CarCamera
extends Camera3D
## Chase, cockpit, bonnet and bumper views.

enum View { COCKPIT, BONNET, BUMPER, CHASE }

const MOUNTS := {
	View.COCKPIT: Vector3(-0.36, 1.12, 0.28),
	View.BONNET: Vector3(0.0, 1.12, -0.75),
	View.BUMPER: Vector3(0.0, 0.55, -2.15),
}

var car: Car
var view := View.CHASE
var _heading := Vector3.FORWARD


func _init(target: Car) -> void:
	car = target
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	near = 0.05
	far = 6000.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera"):
		view = (view + 1) % View.size() as View


func _process(dt: float) -> void:
	var body := car.get_global_transform_interpolated()
	var speed := car.linear_velocity.length()
	if view != View.CHASE:
		fov = 68.0
		global_transform = body * Transform3D(Basis.IDENTITY, MOUNTS[view])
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
