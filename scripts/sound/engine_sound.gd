class_name EngineSound
extends AudioStreamPlayer
## Blends engine loops made at different revs, on and off the throttle.
## All loops hold the same number of engine cycles, so they stay in step.

const BANDS := [1000.0, 1700.0, 2600.0, 3600.0, 4700.0, 5800.0, 6800.0, 7800.0]
const V8_BANDS := [800.0, 1400.0, 2200.0, 3100.0, 4100.0, 5200.0, 6300.0]
const MECH_BANDS := [1500.0, 4000.0, 7000.0]
const SAMPLES_PER_CYCLE := 1024.0
const RATE := 32000.0
const SILENT := -60.0

var bands := BANDS

var _mix := AudioStreamSynchronized.new()


## sound: the start of the file names in assets/sound.
func _init(sound := "engine") -> void:
	bus = SoundBuses.ENGINE
	bands = V8_BANDS if sound == "v8" else BANDS
	_mix.stream_count = bands.size() * 2 + MECH_BANDS.size()
	for i in bands.size():
		_mix.set_sync_stream(i, load("res://assets/sound/%s_on_%d.wav" % [sound, i]))
		_mix.set_sync_stream(bands.size() + i, load("res://assets/sound/%s_off_%d.wav" % [sound, i]))
	for i in MECH_BANDS.size():
		_mix.set_sync_stream(bands.size() * 2 + i, load("res://assets/sound/engine_mech_%d.wav" % i))
	stream = _mix
	set_engine(1000.0, 0.0, 0.0, 0.0)


## effort: 0 = off the throttle, 1 = flat out. mechanical: how much of the
## engine itself is heard, rather than its exhaust.
func set_engine(rpm: float, effort: float, exhaust: float, mechanical: float) -> void:
	# Two engine turns make one cycle.
	pitch_scale = maxf(rpm, 60.0) / 120.0 * SAMPLES_PER_CYCLE / RATE
	var on := sin(effort * PI * 0.5) * exhaust
	var off := cos(effort * PI * 0.5) * exhaust
	for i in bands.size():
		var share := _share(bands, i, rpm)
		_set_level(i, share * on)
		_set_level(bands.size() + i, share * off)
	for i in MECH_BANDS.size():
		_set_level(bands.size() * 2 + i, _share(MECH_BANDS, i, rpm) * mechanical)


func _set_level(index: int, amount: float) -> void:
	_mix.set_sync_stream_volume(index, linear_to_db(amount) if amount > 0.001 else SILENT)


## How much of one band to use, fading into its neighbours.
static func _share(marks: Array, i: int, rpm: float) -> float:
	var x := clampf(rpm, marks[0], marks[-1])
	if x < marks[i]:
		return 0.0 if i == 0 or x <= marks[i - 1] else sin(inverse_lerp(marks[i - 1], marks[i], x) * PI * 0.5)
	if i == marks.size() - 1:
		return 1.0
	return 0.0 if x >= marks[i + 1] else cos(inverse_lerp(marks[i], marks[i + 1], x) * PI * 0.5)
