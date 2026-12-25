class_name SoundBuses
## Sets up the sound channels:
##   Engine (muffled inside the car) -> Car (dips while the codriver talks)
##   Codriver, and a limiter on everything so nothing distorts.

const CAR := &"Car"
const ENGINE := &"Engine"
const CODRIVER := &"Codriver"

const CAR_LEVEL := -5.0  ## dB
const VOICE_LEVEL := 2.5

static var _volumes := {}
static var _muffle: AudioEffectLowPassFilter


static func set_up() -> void:
	if AudioServer.get_bus_index(CAR) >= 0:
		return
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	_add(CODRIVER, &"Master")
	_add(CAR, &"Master")
	_add(ENGINE, CAR)
	for bus: StringName in [&"Master", CAR, CODRIVER]:
		set_volume(bus, Settings.read("sound", String(bus), 100.0))
	var dip := AudioEffectCompressor.new()
	dip.sidechain = CODRIVER
	dip.threshold = -20.0
	dip.ratio = 2.0
	dip.attack_us = 15000.0
	dip.release_ms = 320.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(CAR), dip)
	_muffle = AudioEffectLowPassFilter.new()
	_muffle.resonance = 0.4
	AudioServer.add_bus_effect(AudioServer.get_bus_index(ENGINE), _muffle)
	set_inside(false)


static func _add(bus: StringName, into: StringName) -> void:
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus)
	AudioServer.set_bus_send(index, into)


## Volume chosen by the player, from 0 to 100.
static func volume(bus: StringName) -> float:
	return _volumes.get(bus, 100.0)


static func set_volume(bus: StringName, percent: float) -> void:
	_volumes[bus] = clampf(percent, 0.0, 100.0)
	var level := CAR_LEVEL if bus == CAR else VOICE_LEVEL if bus == CODRIVER else 0.0
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(index, percent <= 0.0)
	# Squared, so the slider feels even to the ear.
	AudioServer.set_bus_volume_db(index, level + linear_to_db(maxf(pow(percent / 100.0, 2.0), 0.0001)))


static func set_inside(inside: bool) -> void:
	_muffle.cutoff_hz = 2600.0 if inside else 15000.0
