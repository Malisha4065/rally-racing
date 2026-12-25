extends Node3D
## Entry point: loads a stage, places the car and runs the camera and HUD.

signal loaded

const RESET_WAIT := 1.0  ## Seconds between resets.

## Set before adding to the tree to start driving at once, for tests.
var autostart := false

var stage: Stage
var car: Car
var camera: CarCamera
var codriver: Codriver
var sound: CarSound
var run: StageRun
var driver: PlayerDriver
var is_loaded := false
var quality := Quality.saved()
var _sky := DaySky.new()
var _hud: Hud
var _reset_wait := 0.0
var _off_time := 0.0


func _ready() -> void:
	add_child(_sky)
	stage = Stage.new(StageDef.new())
	add_child(stage)
	set_quality(quality)
	car = Car.new()
	car.surface_lookup = stage.path.surface_at
	car.freeze = true
	car.damage.mode = Settings.read("game", "damage", Damage.Mode.FULL)
	add_child(car)
	car.place(stage.start_pose())
	camera = CarCamera.new(car)
	add_child(camera)
	camera.make_current()
	camera.set_view(CarCamera.View.COCKPIT)
	camera.snap()
	sound = CarSound.new(car)
	add_child(sound)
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
		run.begin_rolling(stage.path.start_distance())
	else:
		run.begin()
	loaded.emit()


func _go_to_start() -> void:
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


func restart_stage() -> void:
	is_loaded = false
	run.phase = StageRun.Phase.IDLE
	await _go_to_start()
	is_loaded = true
	run.begin()


func _process(dt: float) -> void:
	if not is_loaded:
		return
	stage.stream(car.global_position)
	if run.phase != StageRun.Phase.IDLE:
		codriver.advance(stage.progress, car.linear_velocity.length(), dt)
	car.model.dash.stage_distance = stage.stage_distance()
	sound.set_inside(camera.view == CarCamera.View.COCKPIT)
	_hud.set_compact(camera.view == CarCamera.View.COCKPIT)
	_reset_wait -= dt
	_offer_reset(dt)
	if car.global_position.y < stage.path.natural_height(car.global_position.x, car.global_position.z) - 40.0:
		_put_on_road()


func set_quality(level: Quality.Level) -> void:
	quality = level
	Quality.apply(level, get_viewport(), _sky, stage.terrain, stage.forest)


func _on_finished() -> void:
	driver.set_active(false)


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
	if event.is_action_pressed("pause"):
		get_tree().quit()
	elif event.is_action_pressed("quality"):
		set_quality((quality + 1) % Quality.Level.size() as Quality.Level)
		Quality.save(quality)
		_hud.show_message("Graphics: " + Quality.NAMES[quality])
	elif event.is_action_pressed("codriver_mode"):
		_hud.show_message(codriver.cycle_mode())
	elif event.is_action_pressed("codriver_timing"):
		_hud.show_message(codriver.cycle_timing())
	elif event.is_action_pressed("reset_car") and is_loaded:
		reset_car()
