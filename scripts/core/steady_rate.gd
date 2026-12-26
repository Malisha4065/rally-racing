class_name SteadyRate
extends Node
## Keeps the game smooth when the graphics chip slows down, as a hot laptop's
## does: after a few seconds of falling behind, the 3D picture gets fewer pixels.
## Every change costs one long frame, so it only goes down while driving and
## comes back up at the start of a run.

signal changed

const SHARES := [1.0, 0.88, 0.77, 0.68]  ## Of the chosen height.
const FEWEST_LINES := 450.0
const WATCH := 4.0  ## Seconds to look at before deciding,
const SETTLE := 3.0  ## and to leave alone after a change.
const BEHIND := 1.07  ## Frames this much too long are too slow,
const BUSY := 0.75  ## if the graphics chip works for this much of the time.

var step := 0
var on := true
var watching := false  ## Only while driving.
var _screen_rate := 60.0
var _time := 0.0
var _frames := 0
var _gpu := 0.0
var _wait := SETTLE


static func saved() -> bool:
	return Settings.read("graphics", "steady", true)


func _init() -> void:
	on = saved()


func set_on(value: bool) -> void:
	on = value
	Settings.write("graphics", "steady", value)
	start_over()
	changed.emit()


func _ready() -> void:
	# Asking the screen can take 10 ms, so only once.
	var rate := DisplayServer.screen_get_refresh_rate()
	_screen_rate = minf(rate, 60.0) if rate > 0.0 else 60.0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _process(dt: float) -> void:
	if not watching or not on:
		_forget()
		return
	if _wait > 0.0:
		_wait -= dt
		return
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	if look(dt, gpu / 1000.0, wanted_frame()):
		changed.emit()


## Takes in one frame, in seconds. Returns true when it is time for fewer pixels.
func look(dt: float, gpu: float, wanted: float) -> bool:
	_time += dt
	_gpu += gpu
	_frames += 1
	if _time < WATCH:
		return false
	var is_slow := _time / _frames > wanted * BEHIND and _gpu / _frames > wanted * BUSY
	_forget()
	if not is_slow or step >= SHARES.size() - 1:
		return false
	step += 1
	return true


## A new run starts one step sharper, as the laptop may have cooled down.
func new_run() -> void:
	_forget()
	if step > 0:
		step -= 1
		changed.emit()


func start_over() -> void:
	_forget()
	step = 0


## Part of the usual height to draw at. lines: that height.
func share(lines: float) -> float:
	if not on or lines <= FEWEST_LINES:
		return 1.0
	return maxf(SHARES[step], FEWEST_LINES / lines)


## Seconds a frame may take: as the player limits it, or as the screen shows it.
func wanted_frame() -> float:
	return 1.0 / (minf(_screen_rate, Engine.max_fps) if Engine.max_fps > 0 else _screen_rate)


func _forget() -> void:
	_time = 0.0
	_gpu = 0.0
	_frames = 0
	_wait = SETTLE
