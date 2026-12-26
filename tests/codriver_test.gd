extends Node3D
## Checks the pacenotes against the road, and that calls come in time for a
## fast driver. Run: godot --headless --path . res://tests/codriver_test.tscn -- [seeds]

const TOP_SPEED := 44.0

var _failures := 0


func _ready() -> void:
	var seeds := OS.get_cmdline_user_args()
	if seeds.is_empty():
		seeds = PackedStringArray(["4065", "1", "2", "3", "99", "sunfall_basin", "varnholt_pass"])
	for wanted in seeds:
		for reversed: bool in [false, true]:
			var def := StageDef.find(wanted)
			if reversed and def.biome == StageDef.Biome.WINTER:
				continue  # The pass is only driven one way, and its notes come thick and fast.
			if wanted.is_valid_int():
				def.seed_value = int(wanted)
			def.reversed = reversed
			_check_stage(def)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


func _check_stage(def: StageDef) -> void:
	var seed_value := def.seed_value
	var reversed := def.reversed
	var path := StagePath.new(def)
	var codriver := Codriver.new(path)
	var notes := codriver.notes
	print("seed %d%s: %d notes" % [seed_value, " reversed" if reversed else "", notes.size()])
	if seed_value == 4065 and not reversed:
		var lines := []
		for note in notes.slice(0, 16):
			lines.append(" ".join(note.words()) + " " + note.link)
		print("  ", " | ".join(lines))

	var silent := 0
	for word: String in codriver._clips:
		silent += 0 if codriver._clips[word] else 1
	_check("every word has a voice clip", silent == 0)
	if silent > 0:
		return

	var dips := notes.filter(func(n: PaceNote) -> bool: return n.kind == PaceNote.Kind.DIP).size()
	var sands := notes.filter(func(n: PaceNote) -> bool: return n.kind == PaceNote.Kind.SAND).size()
	_check("every riverbed and stretch of sand has a warning (%d and %d)" % [dips, sands],
			dips == path.washes.size() and sands == int(def.biome == StageDef.Biome.DESERT))

	var icy := notes.filter(func(n: PaceNote) -> bool: return n.kind == PaceNote.Kind.ICE).size()
	var galleries := notes.filter(func(n: PaceNote) -> bool: return n.kind == PaceNote.Kind.GALLERY).size()
	_check("so has every patch of ice, and the gallery (%d and %d)" % [icy, galleries],
			icy == path.ice_patches.size() and galleries == int(def.biome == StageDef.Biome.WINTER))

	# Every real bend in the road must be covered by a note the right way round.
	var uncovered := 0
	var wrong_way := 0
	for i in range(int(path.start_distance() / 2.0), int(path.finish_distance() / 2.0)):
		var curvature := path.curvatures[i]
		if absf(curvature) < 1.0 / 220.0:
			continue
		var cover := notes.filter(func(n: PaceNote) -> bool:
			return n.kind == PaceNote.Kind.CORNER and i * 2.0 >= n.at - 2.0 and i * 2.0 <= n.end + 2.0)
		if cover.is_empty():
			uncovered += 1
		elif cover.all(func(n: PaceNote) -> bool: return n.direction != signf(curvature)):
			wrong_way += 1
	_check("all bends have a note (%d m without)" % (uncovered * 2), uncovered == 0)
	_check("lefts are left and rights are right (%d m wrong)" % (wrong_way * 2), wrong_way == 0)

	# Drive the whole stage on paper, faster than the autopilot does.
	var limits := PackedFloat32Array()
	for curvature in path.curvatures:
		limits.append(minf(TOP_SPEED, sqrt(8.5 / maxf(absf(curvature), 0.0001))))
	for i in range(limits.size() - 2, -1, -1):
		limits[i] = minf(limits[i], sqrt(limits[i + 1] * limits[i + 1] + 2.0 * 7.0 * 2.0))
	for timing: int in Codriver.Timing.size():
		codriver.timing = timing as Codriver.Timing
		codriver.mode = Codriver.Mode.OFF
		codriver.restart(path.start_distance())
		codriver.missed = 0
		var margins := PackedFloat32Array()
		var state := {"at": path.start_distance(), "speed": 0.0, "time": 0.0}
		var ends := {}
		var arrivals := {}
		var listen := func(note: PaceNote) -> void: ends[note] = state.time
		codriver.called.connect(listen)
		var reached := codriver.next
		const DT := 1.0 / 60.0
		# The crew waits a moment on the start line, as before a real start.
		for i in 240:
			state.time += DT
			codriver.advance(state.at, 0.0, DT)
		var waiting := codriver.next
		while state.at < path.finish_distance():
			state.speed = minf(state.speed + 4.5 * DT, path.value_at(limits, state.at))
			state.at += state.speed * DT
			state.time += DT
			codriver.advance(state.at, state.speed, DT)
			while reached < notes.size() and notes[reached].at <= state.at:
				arrivals[notes[reached]] = state.time
				reached += 1
		codriver.called.disconnect(listen)
		for note: PaceNote in arrivals:
			# The first note is read on the start line, however far away it is.
			if note.kind == PaceNote.Kind.CORNER and notes.find(note) >= waiting:
				margins.append(arrivals[note] - ends.get(note, INF) if ends.has(note) else -9.0)
		if "-v" in OS.get_cmdline_user_args() and timing == 1:
			var order := arrivals.keys().filter(func(n: PaceNote) -> bool: return n.kind == PaceNote.Kind.CORNER)
			order.sort_custom(func(a: PaceNote, b: PaceNote) -> bool:
				return arrivals[a] - ends.get(a, 999.0) < arrivals[b] - ends.get(b, 999.0))
			for note: PaceNote in order.slice(0, 3) + order.slice(-3):
				var i := notes.find(note)
				var context := []
				for near in notes.slice(maxi(i - 4, 0), i + 1):
					context.append("%d:%s(%s)" % [near.at - 120, " ".join(near.words()), near.link])
				print("    %.1f s  %s" % [arrivals[note] - ends.get(note, INF), "  ".join(context)])
		margins.sort()
		var late := Array(margins).filter(func(m: float) -> bool: return m < 0.8).size()
		print("  %s calls at %.0f km/h average: earliest %.1f s, typical %.1f s, latest %.1f s, %d under 0.8 s, %d missed" % [
			Codriver.TIMING_NAMES[timing], def.length / state.time * 3.6, margins[-1], margins[margins.size() / 2],
			margins[0], late, codriver.missed])
		_check("nothing is missed", codriver.missed == 0)
		_check("calls end before the corner", margins[0] > (0.3 if timing == 0 else 0.8))
		_check("calls are not confusingly early", margins[-1] < 14.0)
	codriver.free()


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
		print("  FAIL ", what)
