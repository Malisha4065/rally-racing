extends Node3D
## Entry point: loads a stage, places the car and runs the camera and HUD.

signal loaded

const RESULTS_WAIT := 2.2  ## Seconds between the finish and the results.
const RESET_WAIT := 1.0  ## Seconds between resets.

## Set before adding to the tree to start driving at once, for tests.
var autostart := false

var stage_def: StageDef  ## Tests may set one first. Otherwise the last one chosen.
var car_spec: CarSpec  ## The same for the car.
var stage: Stage
var weather: SnowWeather  ## Only on the mountain pass.
var spray: WheelSpray
var _blurs_road := false
var marks: TyreMarks
var car: Car
var camera: CarCamera
var codriver: Codriver
var sound: CarSound
var run: StageRun
var driver: PlayerDriver
var menu: Menu
var is_loaded := false
var quality := Quality.saved()
var _sky: DaySky
var steady := SteadyRate.new()
var _sharpen := Sharpen.new()
var _hud: Hud
var _menu_camera := Camera3D.new()
var _menu_time := 0.0
var _reset_wait := 0.0
var _off_time := 0.0


func _ready() -> void:
	if stage_def == null:
		stage_def = StageDef.new() if autostart else StageDef.find(Settings.read("game", "stage", ""))
	if car_spec == null:
		car_spec = CarSpec.new() if autostart else CarSpec.find(Settings.read("game", "car", ""))
	apply_window()
	apply_frame_limit()
	menu = Menu.new(self)
	menu.visible = not autostart
	add_child(menu)
	if not autostart:
		menu.open(Menu.Page.LOADING)
		# Let the loading page appear before the work starts.
		await get_tree().process_frame
		await get_tree().process_frame
	menu.start_pressed.connect(start_stage)
	menu.resume_pressed.connect(resume)
	menu.restart_pressed.connect(restart_stage)
	menu.main_menu_pressed.connect(show_main_menu)
	menu.quit_pressed.connect(get_tree().quit)
	add_child(_sharpen)
	add_child(steady)
	steady.changed.connect(_fit_window)
	get_window().size_changed.connect(_fit_window)
	_menu_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_menu_camera.fov = 42.0
	_menu_camera.h_offset = -1.25  # Leaves room for the menu on the left.
	_menu_camera.far = 6000.0
	add_child(_menu_camera)
	await _build()


## Drives somewhere else from now on.
func change_stage(def: StageDef) -> void:
	if is_loaded:
		Settings.write("game", "stage", def.id)
		await _change(def, car_spec)


## Drives another car from now on.
func change_car(spec: CarSpec) -> void:
	if is_loaded:
		Settings.write("game", "car", spec.model)
		await _change(stage_def, spec)


## Everything but the menu is made anew.
func _change(def: StageDef, spec: CarSpec) -> void:
	if def.id == stage_def.id and spec.model == car_spec.model:
		menu.open(Menu.Page.MAIN)
		return
	is_loaded = false
	stage_def = def
	car_spec = spec
	menu.open(Menu.Page.LOADING)
	# Let the loading page appear before the work starts.
	await get_tree().process_frame
	await get_tree().process_frame
	_menu_camera.make_current()
	for part: Node in [_hud, driver, run, codriver, sound, camera, car, stage, _sky]:
		remove_child(part)
		part.free()
	await _build()


## Makes the stage, the car and everything that belongs to them.
func _build() -> void:
	weather = null  # These went with the last stage.
	spray = null
	marks = null
	_sky = DaySky.new(stage_def.biome)
	add_child(_sky)
	stage = Stage.new(stage_def)
	add_child(stage)
	set_quality(quality)
	car = Car.new(car_spec)
	stage.prepare(car)
	car.freeze = true
	car.damage.mode = Settings.read("game", "damage", Damage.Mode.FULL)
	add_child(car)
	car.gearbox.set_mode(clampi(Settings.read("game", "gearbox", 0), 0, 2) as Gearbox.Mode)
	car.place(stage.start_pose())
	camera = CarCamera.new(car)
	camera.load_settings()
	camera.can_look = false
	camera.ground_height = func(x: float, z: float) -> float: return stage.path.ground(x, z).x
	add_child(camera)
	camera.make_current()
	camera.set_view(CarCamera.View.COCKPIT)
	camera.snap()
	sound = CarSound.new(car)
	_set_country()
	add_child(sound)
	if stage.path.plan:
		weather = SnowWeather.new(stage.path, car, stage.ground, _sky.environment)
		stage.add_child(weather)
		_set_weather_detail()
	spray = WheelSpray.new(car, stage.def.biome, stage.ground, _sky.sun)
	stage.add_child(spray)
	marks = TyreMarks.new(car, stage.ground.get_shader_parameter("noise_tex"), _sky.sun)
	stage.add_child(marks)
	_set_spray_detail()
	codriver = Codriver.new(stage.path)
	codriver.load_settings()
	add_child(codriver)
	run = StageRun.new(car, stage.path, codriver)
	run.finished.connect(_on_finished)
	add_child(run)
	_hud = Hud.new(car, stage)
	_hud.add_child(NoteStrip.new(codriver))
	_hud.add_child(RunHud.new(run))
	_hud.add_child(DamageIcon.new(car.damage))
	add_child(_hud)
	driver = PlayerDriver.new(car)
	add_child(driver)
	await _go_to_start()
	is_loaded = true
	if autostart:
		car.held = false
		run.begin_rolling(stage.path.start_distance())
	else:
		_open_main_menu()
	loaded.emit()


## Fewer frames keep a laptop cooler, so it does not slow down on long stages.
func apply_frame_limit() -> void:
	Engine.max_fps = maxi(Settings.read("graphics", "max_fps", 0), 0)


func apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var full: bool = Settings.read("game", "fullscreen", false)
	var now := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if full != now:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)


func _go_to_start() -> void:
	steady.new_run()
	marks.clear()
	car.freeze = true
	await stage.load_around(stage.path.start_distance())
	car.place(stage.start_pose())
	car.freeze = false
	car.held = true
	car.model.wash()
	car.damage.repair()
	driver.set_active(true)
	codriver.restart(stage.path.start_distance())
	camera.snap()


# --- Moving between menus and driving ---------------------------------------

func _open_main_menu() -> void:
	run.phase = StageRun.Phase.IDLE
	_hud.visible = false
	_menu_camera.make_current()
	menu.open(Menu.Page.MAIN)


func show_main_menu() -> void:
	await _back_to_start()
	_open_main_menu()


func restart_stage() -> void:
	await _back_to_start()
	start_stage()


func _back_to_start() -> void:
	get_tree().paused = false
	is_loaded = false
	run.phase = StageRun.Phase.IDLE
	menu.open(Menu.Page.LOADING)
	await _go_to_start()
	is_loaded = true


func start_stage() -> void:
	menu.close()
	_hud.visible = true
	camera.make_current()
	camera.snap()
	run.begin()


func pause() -> void:
	if not is_loaded or menu.visible or run.phase == StageRun.Phase.FINISHED:
		return
	get_tree().paused = true
	_hud.visible = false
	menu.open(Menu.Page.PAUSE)


func resume() -> void:
	menu.close()
	_hud.visible = true
	get_tree().paused = false


func _notification(what: int) -> void:
	# Switching to another window should not wreck a run.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_loaded and not autostart \
			and run.phase != StageRun.Phase.IDLE:
		pause()


func _on_finished() -> void:
	driver.set_active(false)
	await get_tree().create_timer(RESULTS_WAIT, false).timeout
	if run.phase == StageRun.Phase.FINISHED and not autostart:
		_hud.visible = false
		menu.open(Menu.Page.RESULTS)


## Drifts slowly past the front of the parked car.
func _move_menu_camera(dt: float) -> void:
	_menu_time += dt
	var turn := deg_to_rad(28.0 + 16.0 * sin(_menu_time * 0.13))
	var at := car.get_global_transform_interpolated()
	var size := car.spec.view_scale
	var focus := at * (Vector3(-0.9, 0.75, -0.6) * size)
	_menu_camera.global_position = at * (Vector3(sin(turn) * -6.0, 1.45 + 0.25 * sin(_menu_time * 0.09), -cos(turn) * 6.0) * size)
	_menu_camera.look_at(focus)


func _process(dt: float) -> void:
	if not is_loaded:
		return
	stage.stream(car.global_position)
	if run.phase != StageRun.Phase.IDLE:
		codriver.advance(stage.progress, car.linear_velocity.length(), dt)
	car.model.dash.stage_distance = stage.stage_distance()
	if _menu_camera.current:
		_move_menu_camera(dt)
	_smear_road()
	camera.can_look = not menu.visible and not autostart
	steady.watching = run.phase == StageRun.Phase.RUNNING and not menu.visible
	if weather:
		sound.open_wind_strength = 0.25 + 1.5 * weather.wind * (1.0 - 0.6 * weather.in_gallery)
		SoundBuses.set_echo(weather.in_gallery)
		spray.wind = weather.blow * (1.0 - weather.in_gallery)
		spray.roof = weather.in_gallery
	sound.set_inside(camera.current and camera.view == CarCamera.View.COCKPIT)
	_hud.set_compact(camera.view == CarCamera.View.COCKPIT)
	_reset_wait -= dt
	_offer_reset(dt)
	if car.global_position.y < stage.path.natural_height(car.global_position.x, car.global_position.z) - 40.0:
		_put_on_road()


## What the car hears and mirrors of the country it drives in.
func _set_country() -> void:
	var desert := stage.def.biome == StageDef.Biome.DESERT
	SoundBuses.set_snowy(false)
	SoundBuses.set_echo(0.0)
	if desert:
		sound.open_wind = "desert_wind"
		car.model.set_desert()
		car.model.mirror.set_shader_parameter("open_country", 1.0)
		car.model.mirror.set_shader_parameter("trees_color", Color(0.72, 0.49, 0.33))
		car.model.mirror.set_shader_parameter("road_color", Color(0.76, 0.57, 0.40))
	elif stage.def.biome == StageDef.Biome.WINTER:
		sound.open_wind = "mountain_wind"
		SoundBuses.set_snowy(true)
		car.model.mirror.set_shader_parameter("trees_color", Color(0.42, 0.50, 0.58))
		car.model.mirror.set_shader_parameter("road_color", Color(0.78, 0.83, 0.90))


func set_quality(level: Quality.Level) -> void:
	quality = level
	steady.start_over()
	Quality.apply(level, get_viewport(), _sky, stage.terrain, stage.forest)
	stage.ground.set_shadow_reach(_sky.sun.directional_shadow_max_distance if _sky.sun.shadow_enabled else 1.0)
	_set_weather_detail()
	_set_spray_detail()
	_blurs_road = Quality.part_of(level, "blur") == 1
	if is_loaded:  # Shows at once, even while the game is paused.
		_smear_road()
	_fit_window()


func _smear_road() -> void:
	stage.ground.set_smear(car.linear_velocity if _blurs_road and camera.current and camera.view == CarCamera.View.CHASE else Vector3.ZERO)


func _set_weather_detail() -> void:
	if weather:
		weather.set_detail(Quality.PRESETS[quality].flakes, Quality.PRESETS[quality].veils)


func _set_spray_detail() -> void:
	if spray:
		spray.set_detail(Quality.SPRAY[Quality.part_of(quality, "spray")])


func _fit_window() -> void:
	var view := get_viewport()
	Quality.fit_window(quality, view)
	view.scaling_3d_scale *= steady.share(view.scaling_3d_scale * get_window().size.y)
	_sharpen.strength = Quality.PRESETS[quality].get("sharpen", 0.0)
	_sharpen.fit(get_viewport().scaling_3d_scale)


## The driver asks to be put back on the road, which costs time.
func reset_car() -> void:
	if run.phase != StageRun.Phase.RUNNING or _reset_wait > 0.0:
		return
	_reset_wait = RESET_WAIT
	run.penalise(StageRun.RESET_PENALTY, "Reset")
	_put_on_road()


func _put_on_road() -> void:
	car.place(stage.pose_at(stage.progress))
	camera.snap()
	codriver.restart(stage.progress)


func _offer_reset(dt: float) -> void:
	var place := stage.path.locate(car.global_position.x, car.global_position.z)
	var stuck := car.linear_velocity.length() < 2.0 and place.x > stage.def.half_width + 1.0
	_off_time = _off_time + dt if stuck or car.global_basis.y.y < 0.3 else 0.0
	if _off_time > 1.5 and run.phase == StageRun.Phase.RUNNING:
		_hud.show_message("Stuck? Press R to get back on the road (+%d s)" % StageRun.RESET_PENALTY)


func _unhandled_input(event: InputEvent) -> void:
	if menu.visible:
		return
	if event.is_action_pressed("pause"):
		pause()
	elif event.is_action_pressed("quality"):
		Quality.save((quality + 1) % Quality.Level.size() as Quality.Level)
		set_quality(Quality.saved())
		_hud.show_message("Graphics: " + Quality.NAMES[quality])
	elif event.is_action_pressed("codriver_mode"):
		_hud.show_message(codriver.cycle_mode())
	elif event.is_action_pressed("codriver_timing"):
		_hud.show_message(codriver.cycle_timing())
	elif event.is_action_pressed("reset_car") and is_loaded:
		reset_car()
