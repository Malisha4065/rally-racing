class_name Pacenotes
extends RefCounted
## Reads a road the way a crew does on a recce, and writes the notes.

const DISTANCES := [30, 40, 50, 60, 70, 80, 100, 120, 150, 200, 250, 300, 400]
const SAME_CORNER := 6.0  ## Bends this close, turning the same way, are one.
const MAX_CHANGES := 2  ## More than this in one call is too much to take in.
const MAX_MERGE := 130.0  ## Metres after which a corner gets a fresh note.
const BLIND := 60.0  ## A corner this soon after a crest is hidden from view.
## A corner after one of these is in plain view.
const OPEN := [PaceNote.Kind.CORNER, PaceNote.Kind.ICE, PaceNote.Kind.GALLERY]
const JUMP_SPEED := 25.0  ## m/s. Crests that lift the car below this are jumps.

## Degrees turned below which a corner is "short" and above which it is "long".
const SHORT := [0.0, 58.0, 58.0, 38.0, 38.0, 21.0, 21.0]
const LONG := [999.0, 92.0, 92.0, 70.0, 70.0, 38.0, 38.0]


static func write(path: StagePath) -> Array[PaceNote]:
	var notes: Array[PaceNote] = []
	var angle := 0.0
	for bend in path.corners:
		if bend.end < path.start_distance() + 10.0 or bend.start > path.finish_distance() - 10.0:
			continue
		var last: PaceNote = notes[-1] if not notes.is_empty() else null
		if last and last.direction == bend.direction and bend.start - last.end < SAME_CORNER \
				and bend.start - last.at < MAX_MERGE and last.changes.size() < MAX_CHANGES:
			var grade_now: int = last.changes[-1] if not last.changes.is_empty() else last.grade
			if bend.grade != grade_now:
				last.changes.append(bend.grade)
			angle += bend.angle
			if last.changes.is_empty():
				last.length = _length_of(last.grade, angle)
			last.end = bend.end
			continue
		var note := PaceNote.new()
		note.at = maxf(bend.start, path.start_distance())
		note.end = bend.end
		note.direction = bend.direction
		note.grade = bend.grade
		angle = bend.angle
		note.length = _length_of(bend.grade, angle)
		notes.append(note)

	for crest in path.crests:
		if crest < path.start_distance() or crest > path.finish_distance():
			continue
		var inside := false
		for note in notes:
			if note.kind == PaceNote.Kind.CORNER and crest > note.at - 8.0 and crest < note.end:
				note.over_crest = true
				inside = true
		if inside:
			continue
		var note := PaceNote.new()
		note.kind = PaceNote.Kind.JUMP if lift_speed(path, crest) < JUMP_SPEED else PaceNote.Kind.CREST
		note.at = crest
		note.end = crest
		notes.append(note)

	for wash in path.washes:
		_add_warning(notes, PaceNote.Kind.DIP, wash - 26.0, wash + 26.0, path)
	for i in range(1, path.dunes.size()):
		if path.dunes[i] > 0.5 != (path.dunes[i - 1] > 0.5):
			var at := i * StagePath.SPACING
			# Grip returns on gravel, which needs no warning.
			if path.dunes[i] > 0.5:
				_add_warning(notes, PaceNote.Kind.SAND, at, at, path)

	for patch in path.ice_patches:
		_add_warning(notes, PaceNote.Kind.ICE, patch.x, patch.y, path)
	if path.plan and path.plan.has_gallery():
		_add_warning(notes, PaceNote.Kind.GALLERY, path.plan.gallery.x, path.plan.gallery.x, path)

	var finish := PaceNote.new()
	finish.kind = PaceNote.Kind.FINISH
	finish.at = path.finish_distance()
	finish.end = finish.at
	notes.append(finish)
	notes.sort_custom(func(a: PaceNote, b: PaceNote) -> bool: return a.at < b.at)

	for i in notes.size():
		var note := notes[i]
		if i > 0 and note.kind == PaceNote.Kind.CORNER:
			var before := notes[i - 1]
			var gap := note.at - before.end
			var hidden := not before.kind in OPEN and gap < BLIND
			# Slow corners that come as a surprise deserve a warning.
			note.caution = (note.tightest() <= 1 and gap > 110.0) or (note.tightest() <= 2 and hidden)
		if i + 1 < notes.size():
			note.link = _link(notes[i + 1].at - note.end)
	return notes


## Adds a warning, moved ahead of a corner that is already under way there.
static func _add_warning(notes: Array[PaceNote], kind: PaceNote.Kind, at: float, end: float, path: StagePath) -> void:
	if at < path.start_distance() or at > path.finish_distance():
		return
	for note in notes:
		if note.kind == PaceNote.Kind.CORNER and at > note.at - 4.0 and at < note.end:
			at = note.at - 4.0
			end = at
	var warning := PaceNote.new()
	warning.kind = kind
	warning.at = at
	warning.end = end
	notes.append(warning)


static func _length_of(grade: int, angle: float) -> int:
	return -1 if angle < SHORT[grade] else 1 if angle > LONG[grade] else 0


static func _link(gap: float) -> String:
	if gap < 13.0:
		return "into"
	if gap < 26.0:
		return "and"
	var best: int = DISTANCES[0]
	for distance: int in DISTANCES:
		if absf(distance - gap) < absf(best - gap):
			best = distance
	return str(best)


## Speed in m/s at which a car goes light over a crest.
static func lift_speed(path: StagePath, crest: float) -> float:
	const REACH := 6.0
	var top := path.value_at_height(crest)
	var bend := (2.0 * top - path.value_at_height(crest - REACH) - path.value_at_height(crest + REACH)) / (REACH * REACH)
	return sqrt(9.8 / maxf(bend, 0.0001))
