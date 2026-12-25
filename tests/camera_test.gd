extends Node
## Turns the camera with a pretend mouse in the real game.
## Run: godot --headless --fixed-fps 120 --path . res://tests/camera_test.tscn

var _failures := 0
var _game: Node
var _camera: CarCamera


func _ready() -> void:
	Settings.file_path = "user://test_settings_camera.cfg"
	DirAccess.remove_absolute(Settings.file_path)
	_game = load("res://scenes/main.tscn").instantiate()
	add_child(_game)
	await _game.loaded
	_camera = _game.camera
	_mouse(Vector2(300, 0))
	await _frames(5)
	_check("the mouse does nothing in the menu", _camera._turns[_camera.view] == Vector2.ZERO)
	_game.start_stage()
	await _frames(5)

	var car: Car = _game.car
	car.freeze = true  # Or it rolls away after the countdown.
	for view: CarCamera.View in CarCamera.View.values():
		var name_: String = CarCamera.View.keys()[view].to_lower()
		_camera.set_view(view)
		await _frames(60)
		var before := -_camera.global_basis.z
		_mouse(Vector2(200, 0))
		await _frames(60)
		var after := -_camera.global_basis.z
		var side := rad_to_deg(before.signed_angle_to(after, Vector3.UP))
		_check("%s: mouse right looks right (%.0f degrees)" % [name_, -side], side < -15.0 and side > -35.0)
		_mouse(Vector2(0, -60))
		await _frames(60)
		_check("%s: mouse up looks up" % name_, -_camera.global_basis.z.y > after.y + 0.05)
		await _frames(300)
		_check("%s: stays where it is put" % name_, (-_camera.global_basis.z).angle_to(after) > 0.05
				and (-_camera.global_basis.z).angle_to(before) > 0.25)
		for i in 60:
			_mouse(Vector2(400, 400))
		await _frames(90)
		_check("%s: never turns upside down or under the road" % name_, _camera.global_basis.y.y > 0.1
				and _camera.global_position.y > car.global_position.y - 0.5)
		_press_center()
		await _frames(120)
		_check("%s: X centres it (%.1f degrees off)" % [name_, rad_to_deg((-_camera.global_basis.z).angle_to(before))],
				(-_camera.global_basis.z).angle_to(before) < 0.03)

	_camera.set_view(CarCamera.View.CHASE)
	await _frames(30)
	var gap := _camera.global_position.distance_to(car.global_position)
	for i in 8:
		_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await _frames(90)
	_check("wheel moves the chase camera away", _camera.global_position.distance_to(car.global_position) > gap * 1.4)
	_mouse(Vector2(-250, 0))
	_camera.set_view(CarCamera.View.COCKPIT)
	await _frames(30)
	var open := _camera.fov
	for i in 4:
		_wheel(MOUSE_BUTTON_WHEEL_UP)
	await _frames(90)
	_check("wheel zooms in from the driver's seat", _camera.fov < open * 0.8)
	_camera.set_view(CarCamera.View.CHASE)
	_check("each view keeps its own angle", _camera._turn.x > 0.4)
	# The camera must stay above the ground, wherever it is swung to.
	var lowest := INF
	for i in 24:
		_mouse(Vector2(120, -40))
		await _frames(30)
		var at := _camera.global_position
		lowest = minf(lowest, at.y - _game.stage.path.ground(at.x, at.z).x)
	_check("chase camera stays above the ground (%.2f m)" % lowest, lowest > 0.35)

	_camera.look_mode = CarCamera.Look.RETURNS
	_mouse(Vector2(200, 0))
	await _frames(600)
	_check("swings back when set to", _camera._turn.length() < 0.02)
	_camera.look_mode = CarCamera.Look.OFF
	_camera.save_settings()
	_mouse(Vector2(200, 0))
	await _frames(10)
	_check("can be turned off", _camera._turns[_camera.view] == Vector2.ZERO)
	_camera.look_mode = CarCamera.Look.STAYS
	_camera.load_settings()
	_check("the choice is saved", _camera.look_mode == CarCamera.Look.OFF)

	DirAccess.remove_absolute(Settings.file_path)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _mouse(by: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = by
	event.screen_relative = by
	event.position = Vector2(1200, 400)
	_send(event)


func _wheel(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.position = Vector2(1200, 400)
	_send(event)


func _press_center() -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_X
		event.pressed = down
		_send(event)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
