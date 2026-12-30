extends Node
## Walks through every menu of the real game and checks what the buttons do.
## Run: godot --headless --fixed-fps 120 --path . res://tests/menu_test.tscn

var _failures := 0
var _game: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.file_path = "user://test_settings_menu.cfg"
	Records.file_path = "user://test_records_menu.cfg"
	DirAccess.remove_absolute(Settings.file_path)
	DirAccess.remove_absolute(Records.file_path)
	_game = load("res://scenes/main.tscn").instantiate()
	_game.process_mode = Node.PROCESS_MODE_PAUSABLE  # As when it runs on its own.
	add_child(_game)
	await _frames(1)
	var menu: Menu = _game.menu
	_check("shows a loading page first", menu.page == Menu.Page.LOADING)
	await _game.loaded
	var run: StageRun = _game.run
	_check("opens the main menu", menu.page == Menu.Page.MAIN and menu.visible)
	_check("nothing is timed in the menu", run.phase == StageRun.Phase.IDLE and not _game._hud.visible)
	await _frames(3)
	_check("first button has focus", _focused() == "Start stage")

	_press("Options")
	await _frames(2)
	_check("options open", menu.page == Menu.Page.OPTIONS)
	var before: int = _game.car.damage.mode
	_press("Damage")
	_check("damage setting changes and is saved", _game.car.damage.mode != before
			and Settings.read("game", "damage", -1) == _game.car.damage.mode)
	_press("Gearbox")
	_check("gearbox setting changes and is saved", _game.car.gearbox.mode == Gearbox.Mode.SEQUENTIAL
			and Settings.read("game", "gearbox", -1) == Gearbox.Mode.SEQUENTIAL)
	_press("Graphics")
	await _frames(2)
	_check("graphics page opens", menu.page == Menu.Page.GRAPHICS)
	var sun: DirectionalLight3D = _game._sky.sun
	_check("Medium is not sharpened, to stay fast", not _game._sharpen.visible)
	_press("Preset")  # From Medium to High.
	await _frames(2)
	_check("preset changes and is saved", _game.quality == Quality.Level.HIGH
			and Settings.read("graphics", "quality", -1) == Quality.Level.HIGH)
	_check("High is sharpened when it is stretched", _game._sharpen.visible == (get_viewport().scaling_3d_scale < 0.99)
			and _game._sharpen.strength > 0.0)
	_check("the parts start from the preset", _value("Resolution") == "720 Lines" and _value("Shadows") == "High"
			and _value("Edge smoothing") == "FXAA" and _value("Contact shading") == "Off")
	_press("Contact shading")
	_check("contact shading works by itself", _game._sky.environment.ssao_enabled and _game.quality == Quality.Level.HIGH)
	_press("Dust and spray")
	_check("dust works by itself", _game.spray._share == 1.0 and _game.quality == Quality.Level.HIGH)
	_press("Dust and spray")
	_check("and can be off", not _game.spray.visible)
	_game.stage.ground.set_smear(Vector3(30, 0, 0))
	_check("the road is blurred at speed", _game._blurs_road and _game.stage.ground.get_shader_parameter("smear").x > 0.2)
	_press("Road blur")
	await _frames(2)
	_check("and sharp when that is off", not _game._blurs_road and _game.stage.ground.get_shader_parameter("smear") == Vector2.ZERO)
	_press("Edge smoothing")
	_check("edge smoothing works by itself", get_viewport().msaa_3d == Viewport.MSAA_2X
			and get_viewport().screen_space_aa == Viewport.SCREEN_SPACE_AA_DISABLED)
	_press("Resolution")
	_check("resolution is saved by itself", Quality.LINES[Quality.part_of(Quality.Level.HIGH, "lines")] == 900)
	_press("Shadows")
	_check("shadows change reach by themselves", sun.directional_shadow_max_distance == 190.0)
	_press("Shadows")
	_check("shadows can be off", not sun.shadow_enabled and _game.stage.forest.kit.shade_to == 0.0)
	_check("detail distances stay as in the preset", _game.stage.forest.kit.mid_to == 135.0)
	_check("a changed preset says so", _shows("High, changed"))
	_press("Preset")
	await _frames(2)
	_check("another preset puts its own parts back", sun.shadow_enabled and Quality.title(_game.quality) == "Ultra"
			and get_viewport().msaa_3d == Viewport.MSAA_4X and _value("Resolution") == "Full")
	_press("Frame rate limit")
	_press("Frame rate limit")
	_check("frame rate limit works and is saved", Engine.max_fps == 45 and Settings.read("graphics", "max_fps", 0) == 45)
	_press("Frame rate limit")
	_press("Frame rate limit")
	_check("frame rate limit can be turned off again", Engine.max_fps == 0 and Settings.read("graphics", "max_fps", -1) == 0)
	_press("Steady frame rate")
	_check("steady frame rate can be turned off", not _game.steady.on and not SteadyRate.saved())
	_press("Steady frame rate")
	_check("and on again", _game.steady.on and SteadyRate.saved())
	_check("a resolution is the same in a window and in full screen",
			roundi(Quality.render_scale(600, 900) * 900) == 600 and roundi(Quality.render_scale(600, 1080) * 1080) == 600)
	_check("never draws more than the window shows", Quality.render_scale(600, 480) == 1.0
			and Quality.render_scale(0, 1080) == 1.0)
	_press("Preset")
	await _frames(2)
	_escape()
	await _frames(2)
	_check("Esc goes back to the options", menu.page == Menu.Page.OPTIONS)
	_press("Codriver")
	_check("codriver setting changes and is saved", Settings.read("codriver", "mode", -1) == _game.codriver.mode)
	var sliders := menu._box.find_children("*", "HSlider", true, false)
	sliders[1].value = 50
	var bus := AudioServer.get_bus_index(SoundBuses.CAR)
	_check("car volume changes and is saved", AudioServer.get_bus_volume_db(bus) < SoundBuses.CAR_LEVEL - 8.0
			and Settings.read("sound", "Car", -1.0) == 50.0)
	_escape()
	await _frames(2)
	_check("Esc goes back to the main menu", menu.page == Menu.Page.MAIN)
	_press("Controls")
	await _frames(2)
	_press("Back")
	await _frames(2)
	_check("controls page and back", menu.page == Menu.Page.MAIN)

	_press("Start stage")
	await _frames(5)
	_check("start closes the menu and readies the run", not menu.visible and run.phase == StageRun.Phase.READY and _game.car.held)
	var waited := 0
	while run.phase != StageRun.Phase.RUNNING and waited < 2400:
		await _frames(1)
		waited += 1
	_check("codriver reads the first note, then counts down (go after %.1f s)" % (waited / 120.0),
			run.phase == StageRun.Phase.RUNNING and waited > 760 and _game.codriver.next > 0)

	_game.driver.set_active(false)
	_game.car.throttle = 1.0
	await _frames(240)
	_escape()
	await _frames(2)
	_check("Esc pauses", get_tree().paused and menu.page == Menu.Page.PAUSE)
	var clock := run.clock
	await _frames(60)
	_check("clock stands still while paused", run.clock == clock)
	var view: CarCamera.View = _game.camera.view
	var moving: Vector3 = _game.car.linear_velocity
	_game.camera.set_view(CarCamera.View.CHASE)
	_game.car.linear_velocity = Vector3(30, 0, 0)
	var seen := []
	for on: int in [1, 0]:
		Quality.save_part("blur", on)
		_game.set_quality(_game.quality)
		seen.append(_game.stage.ground.get_shader_parameter("smear").length())
	_check("road blur shows and goes while paused", seen[0] > 0.2 and seen[1] == 0.0)
	Quality.save_part("blur", -1)
	_game.car.linear_velocity = moving
	_game.camera.set_view(view)
	_game.set_quality(_game.quality)
	_escape()
	await _frames(12)
	_check("Esc again resumes", not get_tree().paused and not menu.visible and run.clock > clock)

	var at: float = _game.stage.progress
	_game.reset_car()
	_game.reset_car()
	_check("one reset costs 10 seconds, even if pressed twice", run.penalty == 10.0)
	_check("reset keeps your place", absf(_game.stage.path.locate(_game.car.global_position.x,
			_game.car.global_position.z).y * StagePath.SPACING - at) < 3.0)
	_game.car.damage.mode = Damage.Mode.FULL
	_game.car.damage.take(Vector3(0.5, 0.6, -2), Vector3(0, 0, 1), 15.0)
	await _frames(2)

	_game.pause()
	await _frames(2)
	_press("Restart stage")
	await _until(func() -> bool: return run.phase == StageRun.Phase.READY)
	_check("restart clears the clock and penalties", run.total() == 0.0 and run.penalties.is_empty())
	_check("restart repairs the car", _game.car.damage.total() == 0.0)
	_check("restart goes to the start line", absf(_game.stage.progress - _game.stage.path.start_distance()) < 3.0)

	# Jump to just before the finish to see the results.
	var near: float = _game.stage.path.finish_distance() - 40.0
	_game.is_loaded = false
	_game.car.freeze = true
	await _game.stage.load_around(near)
	_game.car.freeze = false
	_game.is_loaded = true
	_game.car.place(_game.stage.pose_at(near))
	_game.car.held = false
	run._furthest = near
	run.distance = near
	run.clock = 480.0
	run.phase = StageRun.Phase.RUNNING
	run.penalise(10.0, "Reset")
	_game.driver.set_active(false)
	var pilot := Autopilot.new(_game.car, _game.stage.path)
	_game.add_child(pilot)
	run.finished.connect(pilot.queue_free)
	_game.car.linear_velocity = -_game.car.global_basis.z * 15.0
	await _until(func() -> bool: return menu.page == Menu.Page.RESULTS)
	_check("results show after the finish (%s)" % Records.clock(run.total()), menu.page == Menu.Page.RESULTS and run.total() > 490.0)
	_check("results show the total", _shows(Records.clock(run.total())) and _shows("First finish!") and _shows("+10 s"))
	_press("Main menu")
	await _until(func() -> bool: return menu.page == Menu.Page.MAIN)
	_check("main menu shows the new best", _shows("Your best: " + Records.clock(run.total())))

	_press("Change stage")
	await _frames(2)
	_check("stages page lists every stage", StageDef.all().all(func(d: StageDef) -> bool: return _has_button(d.display_name)))
	_escape()
	await _frames(2)
	_check("Esc goes back from the stages", menu.page == Menu.Page.MAIN)
	_press("Change stage")
	await _frames(2)
	_press("Sunfall Basin")
	await _frames(1)
	_check("another stage shows the loading page", menu.page == Menu.Page.LOADING and not _game.is_loaded)
	await _game.loaded
	_check("the desert is loaded and remembered", _game.stage.def.id == "sunfall_basin"
			and _game.stage.forest is DesertScenery and Settings.read("game", "stage", "") == "sunfall_basin")
	_check("each stage has its own best time", menu.page == Menu.Page.MAIN and _shows("Not finished yet"))
	_press("Start stage")
	await _frames(5)
	_check("the new stage can be started", _game.run.phase == StageRun.Phase.READY and not menu.visible)

	_game.pause()
	await _frames(2)
	_press("Main menu")
	await _until(func() -> bool: return menu.page == Menu.Page.MAIN)
	_press("Change car")
	await _frames(2)
	_check("cars page lists every car", CarSpec.all().all(func(c: CarSpec) -> bool: return _has_button(c.display_name)))
	_escape()
	await _frames(2)
	_check("Esc goes back from the cars", menu.page == Menu.Page.MAIN)
	_press("Change car")
	await _frames(2)
	_press("Kordell Bastion")
	await _frames(1)
	_check("another car shows the loading page", menu.page == Menu.Page.LOADING and not _game.is_loaded)
	await _game.loaded
	_check("the Bastion is on the same stage and remembered", _game.car.spec.model == "bastion"
			and _game.stage.def.id == "sunfall_basin" and Settings.read("game", "car", "") == "bastion")
	_check("the main menu names the car", _shows("Kordell Bastion"))
	_check("each car has its own best times", Records.key(_game.stage.def, _game.car.spec) != Records.key(_game.stage.def, CarSpec.new()))
	_press("Start stage")
	await _frames(5)
	_check("the new car can be started", _game.run.phase == StageRun.Phase.READY and not menu.visible)

	DirAccess.remove_absolute(Settings.file_path)
	DirAccess.remove_absolute(Records.file_path)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


func _press(words: String) -> void:
	for button: Button in _game.menu._box.find_children("*", "Button", true, false):
		if button.text == words:
			button.pressed.emit()
			return
	_check("there is a %s button" % words, false)


func _has_button(words: String) -> bool:
	return _game.menu._box.find_children("*", "Button", true, false).any(func(b: Button) -> bool: return b.text == words)


## What a choice is set to, as shown.
func _value(words: String) -> String:
	for row: Button in _game.menu._box.find_children("*", "Button", true, false):
		if row.text == words:
			return row._value.text.trim_prefix("<  ").trim_suffix("  >")
	return ""


func _shows(words: String) -> bool:
	return _game.menu._box.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == words)


func _focused() -> String:
	var owner_ := get_viewport().gui_get_focus_owner()
	return owner_.text if owner_ is Button else ""


func _escape() -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_ESCAPE
		event.keycode = KEY_ESCAPE
		event.pressed = down
		Input.parse_input_event(event)
	Input.flush_buffered_events()


func _until(done: Callable) -> void:
	for i in 3000:
		if done.call():
			return
		await _frames(1)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
