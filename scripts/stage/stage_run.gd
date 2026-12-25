class_name StageRun
extends Node
## One attempt at a stage: countdown, clock, splits, penalties and finish.

signal counted(number: int)  ## 5 to 1, then 0 for go.
signal split_passed(index: int, total: float)
signal penalised(seconds: float, reason: String)
signal finished

enum Phase { IDLE, READY, COUNTDOWN, RUNNING, FINISHED }

const SPLITS := [0.25, 0.5, 0.75]  ## Shares of the stage.
const RESET_PENALTY := 10.0
const CUT_PENALTY := 10.0
const CUT := 25.0  ## Metres of road that can be skipped without a penalty.
const READY_TIME := 1.5

var car: Car
var path: StagePath
var codriver: Codriver
var phase := Phase.IDLE
var clock := 0.0  ## Seconds since the start, without penalties.
var penalty := 0.0
var penalties: Array[Dictionary] = []  ## {reason, seconds}
var splits := PackedFloat64Array()  ## Clock plus penalties at each split.
var best := {}  ## The record from before this run.
var is_record := false
var distance := 0.0  ## Metres along the road.

var _id := ""
var _furthest := 0.0
var _wait := 0.0
var _count := 0
var _chauffeur: Autopilot
var _counts := false  ## Only runs from the start line can set a record.


func _init(target: Car, stage_path: StagePath, helper: Codriver = null) -> void:
	car = target
	path = stage_path
	codriver = helper
	_id = Records.key(path.def, car.spec)


## Call with the car on the start line.
func begin() -> void:
	_clear()
	_counts = true
	car.held = true
	phase = Phase.READY


## Skips the countdown and starts from anywhere, for tests and pictures.
func begin_rolling(from: float) -> void:
	_clear()
	_counts = false
	distance = from
	_furthest = from
	car.held = false
	phase = Phase.RUNNING


func _clear() -> void:
	if _chauffeur:
		_chauffeur.queue_free()
		_chauffeur = null
	clock = 0.0
	penalty = 0.0
	penalties.clear()
	splits.clear()
	best = Records.best(_id)
	is_record = false
	distance = path.start_distance()
	_furthest = distance
	_wait = 0.0
	_count = 6


func total() -> float:
	return clock + penalty


## Difference to the record at a split, or NAN without a record.
func split_gap(index: int) -> float:
	var old: PackedFloat64Array = best.get("splits", PackedFloat64Array())
	return splits[index] - old[index] if index < old.size() else NAN


func split_distance(index: int) -> float:
	return lerpf(path.start_distance(), path.finish_distance(), SPLITS[index])


func penalise(seconds: float, reason: String) -> void:
	penalty += seconds
	penalties.append({"reason": reason, "seconds": seconds})
	penalised.emit(seconds, reason)


func _physics_process(dt: float) -> void:
	match phase:
		Phase.READY:
			# The codriver reads the first notes before the clock counts down.
			_wait += dt
			if _wait > READY_TIME and not (codriver and codriver.is_busy()):
				phase = Phase.COUNTDOWN
				_wait = 0.0
				_next_count()
		Phase.COUNTDOWN:
			_wait += dt
			if _wait >= 1.0:
				_wait -= 1.0
				_next_count()
		Phase.RUNNING:
			_time(dt)
		Phase.FINISHED:
			_slow_down(dt)


func _next_count() -> void:
	_count -= 1
	if codriver:
		codriver.say("count_%d" % _count)
	counted.emit(_count)
	if _count == 0:
		car.held = false
		phase = Phase.RUNNING


func _time(dt: float) -> void:
	clock += dt
	var before := distance
	var place := path.locate(car.global_position.x, car.global_position.z)
	if place.x >= 32.0:
		return
	distance = place.y * StagePath.SPACING
	if distance > _furthest + CUT:
		penalise(CUT_PENALTY, "Shortcut")
	_furthest = maxf(_furthest, distance)

	while splits.size() < SPLITS.size() and distance >= split_distance(splits.size()):
		splits.append(_time_at(split_distance(splits.size()), before, dt) + penalty)
		split_passed.emit(splits.size() - 1, splits[-1])
	if distance >= path.finish_distance():
		clock = _time_at(path.finish_distance(), before, dt)
		_finish()


## Clock at the moment a line was crossed within the last physics step.
func _time_at(line: float, before: float, dt: float) -> float:
	var moved := distance - before
	var share := clampf((line - before) / moved, 0.0, 1.0) if moved > 0.0 else 1.0
	return clock - dt * (1.0 - share)


func _finish() -> void:
	phase = Phase.FINISHED
	is_record = _counts and (best.is_empty() or total() < best.total)
	if is_record:
		Records.save(_id, total(), splits)
	_chauffeur = Autopilot.new(car, path)
	_chauffeur.top_speed = maxf(car.forward_speed(), 0.0)
	add_child(_chauffeur)
	finished.emit()


## Brings the car to rest after the line, while the results show.
func _slow_down(dt: float) -> void:
	if car.held or _chauffeur == null:
		return
	car.handbrake = 0.0
	_chauffeur.top_speed = maxf(_chauffeur.top_speed - 6.5 * dt, 0.0)
	if _chauffeur.top_speed <= 0.0 and car.linear_velocity.length() < 3.5:
		car.held = true
		car.throttle = 0.0
		car.steer = 0.0
		_chauffeur.queue_free()
		_chauffeur = null
