class_name Codriver
extends Node
## Reads the pacenotes aloud, early enough for the speed of the car.

## A note's own words have just been spoken (not the distance after it).
signal called(note: PaceNote)

enum Mode { VOICE_AND_ICONS, VOICE, ICONS, OFF }
enum Timing { LATE, NORMAL, EARLY }

const MODE_NAMES := ["voice and icons", "voice only", "icons only", "off"]
const TIMING_NAMES := ["late", "normal", "early"]
const VOICE := "res://assets/voice/%s.ogg"

## Seconds between the end of a call and the moment the driver must act on it.
const SPARE: Array[float] = [1.1, 1.9, 2.9]
const BRAKING := 6.5  ## m/s2 a driver manages on gravel.
const CORNER_GRIP := 7.5  ## m/s2, for judging the speed a corner needs.
const QUICK_GRIP := 11.5  ## m/s2 a quick driver uses, for judging when they arrive.
const TOP_SPEED := 45.0  ## m/s
const PICK_UP := 4.8  ## m/s2 the car gains on a clear road.
const ONE_BREATH := 3.5  ## Seconds of driving that one call may cover.
const LOOK_AHEAD := 5  ## Notes checked for being late if we keep quiet now.
const BREATH := 0.05  ## Pause between clips in seconds.

var notes: Array[PaceNote] = []
var mode := Mode.VOICE_AND_ICONS
var timing := Timing.NORMAL
var distance := 0.0  ## Metres along the road.
var next := 0  ## The next note to read.
var missed := 0  ## Notes dropped because the car was already there.

var _clips := {}  ## Name -> AudioStream
var _queue: Array = []  ## [clip name, note finished by it or null]
var _clip_left := 0.0
var _finishing: PaceNote = null
var _speaker := AudioStreamPlayer.new()


func _init(path: StagePath) -> void:
	notes = Pacenotes.write(path)
	for note in notes:
		for word in note.words():
			_load_clip(word)
		_load_clip(note.link)
	SoundBuses.set_up()
	_speaker.bus = SoundBuses.CODRIVER
	for i in 6:
		_load_clip("count_%d" % i)
	add_child(_speaker)
	restart(path.start_distance())


func _load_clip(word: String) -> void:
	if word != "" and not _clips.has(word):
		_clips[word] = load(VOICE % word)


## Picks up the notes from a new place on the road.
func restart(from: float) -> void:
	distance = from
	next = 0
	while next < notes.size() and notes[next].at < from:
		next += 1
	_queue.clear()
	_finishing = null
	_clip_left = 0.0
	_speaker.stop()


## Says something that is not a pacenote, before anything else in line.
func say(word: String) -> void:
	_queue.push_front([word, null])


func is_busy() -> bool:
	return _clip_left > 0.0 or not _queue.is_empty()


## Index of the first note the car has not finished yet.
func upcoming() -> int:
	var i := maxi(next - 1, 0)
	while i > 0 and notes[i - 1].end > distance:
		i -= 1
	while i < notes.size() and notes[i].end < distance:
		i += 1
	return i


func shows_icons() -> bool:
	return mode == Mode.VOICE_AND_ICONS or mode == Mode.ICONS


func speaks() -> bool:
	return mode == Mode.VOICE_AND_ICONS or mode == Mode.VOICE


## Call every frame with the position along the road and the speed in m/s.
func advance(position: float, speed: float, dt: float) -> void:
	distance = position
	_clip_left -= dt
	if _clip_left > 0.0:
		return
	if _finishing:
		called.emit(_finishing)
		_finishing = null
	if _queue.is_empty():
		while next < notes.size() and notes[next].at < distance:
			missed += 1
			next += 1
		if _is_due(speed):
			_read_next(speed)
	if not _queue.is_empty():
		var item: Array = _queue.pop_front()
		var clip: AudioStream = _clips[item[0]]
		_finishing = item[1]
		_clip_left = clip.get_length() + BREATH
		if speaks():
			_speaker.stream = clip
			_speaker.play()


func _read_next(speed: float) -> void:
	# Notes that run into each other are read in one breath.
	for i in 3:
		var note := notes[next]
		var words := note.words()
		for word in words:
			_queue.append([word, null])
		_queue[-1][1] = note
		next += 1
		if note.link == "":
			return
		if not note.runs_on():
			break
		var pace := minf(speed, _corner_speed(note.grade)) if note.kind == PaceNote.Kind.CORNER else speed
		if i == 2 or notes[next].at - note.at > maxf(pace, 14.0) * ONE_BREATH:
			break
		_queue.append([note.link, null])
	# Leave the distance out when there is no time for it.
	var note := notes[next - 1]
	if not note.runs_on() and not _is_due(speed, _queue_time() + _clip_time(note.link)):
		_queue.append([note.link, null])


## True when waiting any longer would make one of the next notes late.
func _is_due(speed: float, busy := 0.0) -> bool:
	if speed < 3.0:
		# Waiting at the start: read the first notes, then wait for the car.
		return next < notes.size() and busy == 0.0 and (next == 0 or notes[next - 1].end < distance)
	# Judge when the car will reach each note from the bends on the way.
	var talking := busy
	var time := 0.0
	var pace := maxf(speed, 6.0)
	var at := distance
	for i in range(upcoming(), mini(next + LOOK_AHEAD, notes.size())):
		var note := notes[i]
		var gap := maxf(note.at - at, 0.0)
		var arrival := minf(sqrt(pace * pace + 2.0 * PICK_UP * gap), maxf(TOP_SPEED, pace))
		time += gap * 2.0 / (pace + arrival)
		if i >= next:
			talking += _speech_time(note)
			var act := time - _braking_distance(note, arrival) / arrival
			if act < talking + SPARE[timing]:
				return true
			if note.runs_on():
				talking += _clip_time(note.link)
		at = maxf(note.at, at)
		# Through the corner, picking up speed again if it opens out.
		var inside := maxf(note.end - at, 0.0)
		var entry := arrival
		var leaving := arrival
		if note.kind == PaceNote.Kind.CORNER:
			var last: int = note.grade if note.changes.is_empty() else note.changes[-1]
			var first := note.tightest() if last > note.tightest() else note.grade
			entry = minf(arrival, _corner_speed(first))
			leaving = minf(sqrt(entry * entry + 2.0 * PICK_UP * inside), _corner_speed(last))
		time += inside * 2.0 / (entry + leaving)
		pace = leaving
		at = maxf(note.end, at)
	return false


func _corner_speed(grade: int) -> float:
	return sqrt(QUICK_GRIP * StagePath.GRADE_RADIUS[grade])


func _braking_distance(note: PaceNote, speed: float) -> float:
	if note.kind != PaceNote.Kind.CORNER:
		return 0.0
	var corner_speed := sqrt(CORNER_GRIP * StagePath.GRADE_RADIUS[note.grade])
	return maxf(speed * speed - corner_speed * corner_speed, 0.0) / (2.0 * BRAKING)


func _speech_time(note: PaceNote) -> float:
	var total := 0.0
	for word in note.words():
		total += _clip_time(word)
	return total


func _queue_time() -> float:
	var total := 0.0
	for item: Array in _queue:
		total += _clip_time(item[0])
	return total


func _clip_time(word: String) -> float:
	return _clips[word].get_length() + BREATH if word != "" else 0.0


# --- Settings ---------------------------------------------------------------

func load_settings() -> void:
	mode = clampi(Settings.read("codriver", "mode", mode), 0, Mode.size() - 1) as Mode
	timing = clampi(Settings.read("codriver", "timing", timing), 0, Timing.size() - 1) as Timing


func save_settings() -> void:
	Settings.write("codriver", "mode", mode)
	Settings.write("codriver", "timing", timing)


func cycle_mode() -> String:
	mode = (mode + 1) % Mode.size() as Mode
	if not speaks():
		_speaker.stop()
	save_settings()
	return "Codriver: " + MODE_NAMES[mode]


func cycle_timing() -> String:
	timing = (timing + 1) % Timing.size() as Timing
	save_settings()
	return "Codriver calls: " + TIMING_NAMES[timing]
