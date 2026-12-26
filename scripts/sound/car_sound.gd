class_name CarSound
extends Node
## Everything you hear from the car: engine, turbo, gears, tyres and knocks.

const SOUND := "res://assets/sound/%s.wav"
const LOOPS := ["turbo", "whine", "gravel_roll", "gravel_slide", "grass_roll", "sand_roll", "wind", "desert_wind",
		"snow_roll", "ice_roll", "wet_roll", "snow_slide", "mountain_wind"]
## One-shot sounds and how many versions of each there are.
const SHOTS := {"pop": 6, "blowoff": 3, "shift": 3, "stone": 8, "thump": 3, "crash": 3,
		"grind": 0, "starter": 0, "wiper": 0}
const GEAR_TEETH := 21.0
const FINAL_TEETH := 13.0
const WHINE_PITCH := 1000.0  ## Hz of the recorded whine.

var car: Car
var inside := false
## In open country the wind is heard even when standing: which one,
var open_wind := ""
var open_wind_strength := 1.0  ## and how strongly it blows here.
var played := {}  ## Name -> times played, for tests.

var _engine: EngineSound
var _loops := {}  ## Name -> AudioStreamPlayer
var _final_whine := AudioStreamPlayer.new()
var _shots := AudioStreamPlayer.new()
var _library := {}  ## Name -> Array of AudioStream

var _effort := 0.0
var _rpm := 1000.0
var _last_effort := 0.0
var _last_boost := 0.0
var _pop_time := 0.0  ## Seconds of popping left after lifting off.
var _pop_wait := 0.0
var _blow_wait := 0.0
var _was_shifting := false
var _was_grinding := false
var _was_running := true
var _was_limited := false
var _was_wiping := false
var _crash_wait := 0.0
var _quiet := 1.0  ## Seconds to ignore knocks after the car is placed.
var _air_time := 0.0
var _thump_wait := 0.0


func _init(target: Car) -> void:
	SoundBuses.set_up()
	car = target
	_engine = EngineSound.new(car.spec.engine_sound)
	add_child(_engine)
	for loop: String in LOOPS:
		var player := _player(load(SOUND % loop), SoundBuses.ENGINE if loop in ["turbo", "whine"] else SoundBuses.CAR)
		_loops[loop] = player
	_final_whine = _player(load(SOUND % "whine"), SoundBuses.CAR)
	for shot: String in SHOTS:
		_library[shot] = []
		if SHOTS[shot] == 0:
			_library[shot].append(load(SOUND % shot))
		for i: int in SHOTS[shot]:
			_library[shot].append(load(SOUND % ("%s_%d" % [shot, i])))
	var many := AudioStreamPolyphonic.new()
	many.polyphony = 24
	_shots.stream = many
	_shots.bus = SoundBuses.CAR
	add_child(_shots)
	car.placed.connect(_on_placed)
	car.hit.connect(_on_hit)


func _player(stream: AudioStream, bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	player.volume_linear = 0.0
	add_child(player)
	return player


func _ready() -> void:
	_engine.play()
	_final_whine.play()
	_shots.play()
	for loop: String in _loops:
		_loops[loop].play(randf() * 1.5)


func set_inside(now_inside: bool) -> void:
	if now_inside != inside:
		inside = now_inside
		SoundBuses.set_inside(inside)


func _on_placed() -> void:
	_quiet = 0.8
	_air_time = 0.0
	_pop_time = 0.0


func _on_hit(_point: Vector3, push: Vector3, speed: float) -> void:
	if _quiet > 0.0 or _crash_wait > 0.0:
		return
	_crash_wait = 0.3
	if push.y > 0.7:
		_shoot("thump", clampf(speed / 7.0, 0.3, 1.0))
	else:
		_shoot("crash", clampf(remap(speed, 1.5, 14.0, 0.22, 1.0), 0.22, 1.0))


func _shoot(shot: String, volume: float, pitch := 1.0, choice := -1) -> void:
	played[shot] = played.get(shot, 0) + 1
	var versions: Array = _library[shot]
	var stream: AudioStream = versions[choice if choice >= 0 else randi() % versions.size()]
	var playback: AudioStreamPlaybackPolyphonic = _shots.get_stream_playback()
	if playback and volume > 0.003:
		playback.play_stream(stream, 0.0, linear_to_db(volume), pitch * randf_range(0.94, 1.06))


# --- Knocks and shifts, checked every physics step --------------------------

func _physics_process(dt: float) -> void:
	_quiet = maxf(_quiet - dt, 0.0)
	_follow_engine(dt)
	_follow_gearbox()
	_follow_knocks(dt)


func _follow_engine(dt: float) -> void:
	var drive := car.drivetrain
	var wanted := car.engine_effort()
	_effort = lerpf(_effort, wanted, 1.0 - exp(-dt * 38.0))
	_rpm = lerpf(_rpm, drive.rpm(), 1.0 - exp(-dt * 45.0))

	# Lifting off lets the turbo dump its air and the exhaust pop.
	_blow_wait -= dt
	if wanted < 0.25 and _last_boost > 0.42 and _blow_wait <= 0.0:
		_shoot("blowoff", (0.55 if inside else 0.42) * _last_boost)
		_blow_wait = 0.7
	if wanted < 0.12 and _last_effort >= 0.12 and drive.running and _rpm > 3600.0:
		_pop_time = remap(_rpm, 3600.0, 7400.0, 0.3, 1.1)
		_pop_wait = randf_range(0.03, 0.09)
	if wanted > 0.3 and not drive.is_shifting():
		_pop_time = 0.0
	if _pop_time > 0.0:
		_pop_time -= dt
		_pop_wait -= dt
		if _pop_wait <= 0.0:
			var strength := randf_range(0.35, 1.0) * remap(clampf(_rpm, 3000.0, 7400.0), 3000.0, 7400.0, 0.35, 1.0)
			_shoot("pop", strength * (0.34 if inside else 0.72), 1.0, clampi(int(strength * 6.0), 0, 5))
			_pop_wait = randf_range(0.05, 0.24)
	if drive.limiter_active and not _was_limited:
		_shoot("pop", 0.25 if inside else 0.5, 1.15, randi() % 3)
	_was_limited = drive.limiter_active
	_last_effort = wanted
	_last_boost = drive.boost

	if drive.running and not _was_running:
		_shoot("starter", 0.6 if inside else 0.4)
	_was_running = drive.running


func _follow_gearbox() -> void:
	var shifting := car.drivetrain.is_shifting()
	if shifting and not _was_shifting:
		_shoot("shift", 0.62 if inside else 0.28)
	_was_shifting = shifting
	if car.gearbox.grinding and not _was_grinding:
		_shoot("grind", 0.55 if inside else 0.3)
	_was_grinding = car.gearbox.grinding
	var wiping := car.model.wiper_moving()
	if wiping and not _was_wiping and inside:
		_shoot("wiper", 0.35)
	_was_wiping = wiping


func _follow_knocks(dt: float) -> void:
	var speed := car.linear_velocity.length()
	_crash_wait -= dt
	_thump_wait -= dt

	var in_air := car.wheels.all(func(w: Car.Wheel) -> bool: return not w.grounded)
	var deepest := 0.0
	for wheel in car.wheels:
		deepest = maxf(deepest, wheel.compression / car.spec.travel)
	if _thump_wait <= 0.0 and _quiet <= 0.0 and (deepest > 0.92 or (_air_time > 0.18 and not in_air)):
		_shoot("thump", clampf(maxf(deepest - 0.55, _air_time * 0.9), 0.2, 1.0) * (0.95 if inside else 0.7))
		_thump_wait = 0.3
	_air_time = _air_time + dt if in_air else 0.0

	# Loose stones thrown up against the floor, more when the tyres spin.
	var rate := 0.0
	for wheel in car.wheels:
		if wheel.grounded and wheel.surface == Surface.Type.GRAVEL:
			rate += clampf(speed / 30.0, 0.0, 1.4) * 1.1 + clampf(wheel.slip - 0.9, 0.0, 2.5) * minf(absf(wheel.spin) / 40.0, 1.0) * 2.6
	if randf() < rate * dt:
		var weight := randf()
		_shoot("stone", (0.06 + 0.42 * weight * weight * weight) * (1.0 if inside else 0.45), randf_range(0.75, 1.4))


# --- Loops, blended every frame ---------------------------------------------

func _process(dt: float) -> void:
	var drive := car.drivetrain
	var speed := car.linear_velocity.length()
	var turning := clampf(_rpm / 500.0, 0.0, 1.0)
	_engine.set_engine(_rpm, _effort, turning * (0.78 if inside else 1.0), turning * (0.62 if inside else 0.22))

	var smooth := 1.0 - exp(-dt * 14.0)
	var spool := drive.boost * clampf(_rpm / 5500.0, 0.0, 1.15)
	_blend("turbo", spool * spool * (0.42 if inside else 0.20), 0.45 + spool * 0.85, smooth)

	# Straight-cut gears whine in step with the engine and the wheels.
	var wheel_speed := absf(car.wheels[0].spin + car.wheels[1].spin + car.wheels[2].spin + car.wheels[3].spin) * 0.25
	var in_gear := drive.gear != 0 and not drive.is_shifting()
	var strain := 0.35 + 0.65 * _effort
	_blend("whine", (0.20 if inside else 0.05) * strain * clampf(wheel_speed / 25.0, 0.0, 1.0) * float(in_gear),
			_rpm / 60.0 * GEAR_TEETH / WHINE_PITCH, smooth)
	var final_pitch := wheel_speed / TAU * car.spec.final_drive * FINAL_TEETH / WHINE_PITCH
	_final_whine.pitch_scale = maxf(final_pitch, 0.05)
	_final_whine.volume_linear = lerpf(_final_whine.volume_linear,
			(0.17 if inside else 0.04) * strain * clampf(wheel_speed / 30.0, 0.0, 1.0), smooth)

	var gravel := 0.0
	var grass := 0.0
	var sand := 0.0
	var snow := 0.0
	var ice := 0.0
	var wet := 0.0
	var slide := 0.0
	var snow_slide := car.in_snow * clampf(speed / 16.0, 0.0, 1.0) * 1.1
	for wheel in car.wheels:
		if not wheel.grounded:
			continue
		var rolling := maxf(speed, absf(wheel.spin) * car.spec.wheel_radius * 0.7)
		var amount := clampf(rolling / 32.0, 0.0, 1.2) * 0.25
		var is_snowy := wheel.surface in [Surface.Type.SNOW, Surface.Type.PACKED_SNOW]
		if wheel.surface == Surface.Type.GRASS:
			grass += amount
		elif is_snowy:
			snow += amount
		elif wheel.surface == Surface.Type.ICE:
			ice += amount
		elif wheel.surface == Surface.Type.WET_TARMAC:
			wet += amount
		elif wheel.surface == Surface.Type.SAND or wheel.surface == Surface.Type.PACKED_SAND:
			sand += amount
		else:
			gravel += amount
		var sliding := clampf((wheel.slip - 0.75) / 1.6, 0.0, 1.0) * clampf(rolling / 14.0, 0.0, 1.0) * 0.25
		if is_snowy:
			snow_slide += sliding
		elif wheel.surface == Surface.Type.ICE:
			ice += sliding * 0.6
		else:
			slide += sliding
	var near := 0.85 if inside else 0.75
	var quick := clampf(speed / 40.0, 0.0, 1.0)
	_blend("gravel_roll", pow(gravel, 0.8) * near, 0.72 + 0.45 * quick, smooth)
	_blend("grass_roll", pow(grass, 0.8) * near * 1.1, 0.75 + 0.4 * quick, smooth)
	_blend("sand_roll", pow(sand, 0.8) * near * 1.15, 0.72 + 0.4 * quick, smooth)
	_blend("snow_roll", pow(snow, 0.8) * near * 1.15, 0.72 + 0.42 * quick, smooth)
	_blend("ice_roll", pow(ice, 0.8) * near, 0.8 + 0.35 * quick, smooth)
	_blend("wet_roll", pow(wet, 0.8) * near * 1.1, 0.75 + 0.45 * quick, smooth)
	_blend("snow_slide", minf(snow_slide, 1.2) * near, 0.8 + 0.3 * quick, smooth)
	if open_wind:
		_blend(open_wind, (0.16 if inside else 0.38) * open_wind_strength, 0.92 + 0.08 * open_wind_strength, smooth)
	_blend("gravel_slide", slide * near * 0.95, 0.78 + 0.35 * quick, smooth)
	_blend("wind", quick * quick * (0.42 if inside else 0.65), 0.8 + 0.5 * quick, smooth)


func _blend(loop: String, volume: float, pitch: float, smooth: float) -> void:
	var player: AudioStreamPlayer = _loops[loop]
	var before := player.volume_linear
	var now := lerpf(before, volume, smooth)
	if volume < 0.001 and now < 0.002:
		now = 0.0
	# Most loops are silent at any one time. Those are left alone, as every
	# change is handed over to the sound thread.
	if absf(now - before) > 0.0002 or (now == 0.0 and before > 0.0):
		player.volume_linear = now
	if now > 0.0:
		player.pitch_scale = maxf(pitch, 0.05)
