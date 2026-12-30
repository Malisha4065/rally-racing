class_name CarCamera
extends Camera3D
## Chase, cockpit, bonnet and bumper views. The mouse turns each of them and the
## wheel zooms.

enum View { COCKPIT, BONNET, BUMPER, CHASE }

const EYES := Vector3(-0.36, 1.135, 0.35)  ## The driver's, in a cabin that is not raised.

enum Look { OFF, STAYS, RETURNS }

const LOOK_NAMES := ["off", "stays put", "swings back"]
const SPEED_NAMES := ["slow", "normal", "fast"]
const TURN_PER_PIXEL: Array[float] = [0.0011, 0.0022, 0.004]  ## Radians, per mouse speed.
const RETURN_AFTER := 1.2  ## Seconds without mouse movement.
## Furthest turn to each side, down and up, in degrees.
## Any further and the seat or the bonnet fills the view.
const LIMITS := {
	View.COCKPIT: Vector3(90.0, -55.0, 50.0),
	View.BONNET: Vector3(75.0, -20.0, 50.0),
	View.BUMPER: Vector3(80.0, -25.0, 50.0),
	View.CHASE: Vector3(INF, -65.0, 12.0),
}
const ZOOM_STEP := 1.08
const ZOOM_LIMITS := Vector2(0.5, 1.25)  ## Times the usual field of view,
const DISTANCE_LIMITS := Vector2(0.65, 2.6)  ## or the usual distance when chasing.
const ABOVE_GROUND := 0.4
const CALM := 3.2  ## rad/s. The chase view follows hills but not bumps: lower is calmer.
const MOST_BEHIND := 0.45  ## Metres the car may rise or drop before the chase view does.

var look_mode := Look.STAYS
var mouse_speed := 1
var can_look := true  ## False while a menu is open.
var ground_height := Callable()  ## (x, z) -> height, keeps the chase view above it.
var car: Car
var view := View.CHASE
var _mounts := {}  ## View -> place on the car.
var _heading := Vector3.FORWARD
var _height := NAN  ## Of the car, without the bumps,
var _climb := 0.0  ## and how fast it changes.
var _last_velocity := Vector3.ZERO
var _push := Vector3.ZERO  ## Smoothed acceleration the driver feels.
var _turns := {}  ## View -> how far the mouse turned it: right-left, up-down.
var _zooms := {}  ## View -> zoom.
var _turn := Vector2.ZERO  ## The same for this view, smoothed.
var _zoom := 1.0
var _still := 0.0  ## Seconds since the mouse moved.


func _init(target: Car) -> void:
	car = target
	_mounts = {View.COCKPIT: EYES + car.spec.cabin, View.BONNET: car.spec.bonnet_view, View.BUMPER: car.spec.bumper_view}
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	near = 0.05
	far = 6000.0
	for each: View in View.values():
		_turns[each] = Vector2.ZERO
		_zooms[each] = 1.0


func load_settings() -> void:
	look_mode = clampi(Settings.read("camera", "look", Look.STAYS), 0, Look.size() - 1) as Look
	mouse_speed = clampi(Settings.read("camera", "speed", 1), 0, TURN_PER_PIXEL.size() - 1)


func save_settings() -> void:
	Settings.write("camera", "look", look_mode)
	Settings.write("camera", "speed", mouse_speed)
	if look_mode == Look.OFF:
		center(true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera"):
		set_view((view + 1) % View.size() as View)
	elif event.is_action_pressed("center_camera"):
		center()
	elif not can_look or not current or look_mode == Look.OFF:
		return
	elif event is InputEventMouseMotion:
		turn(event.screen_relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(1.0 / ZOOM_STEP)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(ZOOM_STEP)


## Turns this view by a mouse movement in pixels.
func turn(by: Vector2) -> void:
	_still = 0.0
	var limit: Vector3 = LIMITS[view]
	var now: Vector2 = _turns[view] - by * TURN_PER_PIXEL[mouse_speed]
	if limit.x < INF:
		now.x = clampf(now.x, -deg_to_rad(limit.x), deg_to_rad(limit.x))
	now.y = clampf(now.y, deg_to_rad(limit.y), deg_to_rad(limit.z))
	_turns[view] = now


func zoom(by: float) -> void:
	var limit := DISTANCE_LIMITS if view == View.CHASE else ZOOM_LIMITS
	_zooms[view] = clampf(_zooms[view] * by, limit.x, limit.y)


## Looks straight ahead again, in every view or only this one.
func center(all := false) -> void:
	for each: View in (View.values() if all else [view]):
		# Takes the short way round after circling the car.
		if each == view:
			_turn.x = wrapf(_turn.x, -PI, PI)
		_turns[each] = Vector2.ZERO
		_zooms[each] = 1.0


func set_view(new_view: View) -> void:
	view = new_view
	_turn = _turns[view]
	_zoom = _zooms[view]
	car.model.set_inside(view == View.COCKPIT)
	car.model.sway.is_on = view == View.CHASE
	_height = NAN


func _physics_process(dt: float) -> void:
	var felt := car.global_basis.inverse() * (car.linear_velocity - _last_velocity) / dt
	_last_velocity = car.linear_velocity
	_push = _push.lerp(felt.limit_length(40.0), 1.0 - exp(-dt * 7.0))


func _follow_mouse(dt: float) -> void:
	_still += dt
	if look_mode == Look.RETURNS and _still > RETURN_AFTER:
		var turned: Vector2 = _turns[view]
		if absf(turned.x) > PI:
			var short := wrapf(turned.x, -PI, PI)
			_turn.x += short - turned.x
			turned.x = short
		_turns[view] = turned.lerp(Vector2.ZERO, 1.0 - exp(-dt * 3.0))
	_turn = _turn.lerp(_turns[view], 1.0 - exp(-dt * 20.0))
	_zoom = lerpf(_zoom, _zooms[view], 1.0 - exp(-dt * 12.0))


func _process(dt: float) -> void:
	_follow_mouse(dt)
	var body := car.get_global_transform_interpolated()
	var speed := car.linear_velocity.length()
	if view != View.CHASE:
		var mount: Vector3 = _mounts[view]
		var look := Basis.IDENTITY
		fov = 68.0
		if view == View.COCKPIT:
			# The belts let the driver's head move a little, and the eyes lead
			# into corners.
			fov = 70.0
			mount -= Vector3(_push.x * 0.0022, _push.y * 0.0014, _push.z * 0.0028)
			look = Basis.from_euler(Vector3(deg_to_rad(-3.5) + _push.z * 0.0012, -car.steer * 0.07, -_push.x * 0.0018))
		fov *= _zoom
		look = Basis(Vector3.UP, _turn.x) * Basis(Vector3.RIGHT, _turn.y) * look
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
	var focus := Vector3(body.origin.x, _calm_height(body.origin.y, dt), body.origin.z) + Vector3.UP * 1.15 * car.spec.view_scale
	# The car pulls away a little when it speeds up, and comes closer when it brakes.
	var back := 5.4 + clampf(-_push.z * 0.035, -0.32, 0.32)
	# The mouse swings the camera around the car.
	var around := Basis(Vector3.UP, _turn.x) * Basis.looking_at(_heading) * Basis(Vector3.RIGHT, _turn.y)
	var eye := focus + around * (Vector3(0.0, 1.0, back) * _zoom * car.spec.view_scale)
	if ground_height.is_valid():
		eye.y = maxf(eye.y, ground_height.call(eye.x, eye.z) + ABOVE_GROUND)
	global_position = eye
	look_at(focus + around * Vector3(0.0, 0.0, -3.0))


## The height of the car without the bumps, so the car is seen to bounce and not
## the world. It does not lag behind on a steady slope.
func _calm_height(height: float, dt: float) -> float:
	if is_nan(_height) or absf(height - _height) > 3.0:
		_height = height
		_climb = car.linear_velocity.y
	var left := minf(dt, 0.1)
	while left > 0.0:
		var step := minf(left, 0.01)
		left -= step
		_height += (_climb + 2.0 * CALM * (height - _height)) * step
		_climb += CALM * CALM * (height - _height) * step
	_height = clampf(_height, height - MOST_BEHIND, height + MOST_BEHIND)
	return _height


func snap() -> void:
	_height = NAN
	_heading = -car.global_basis.z
