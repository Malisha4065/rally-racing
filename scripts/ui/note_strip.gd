class_name NoteStrip
extends Control
## Draws the next few pacenotes as cards at the top of the screen.

const COUNT := 4
const CARD := Vector2(104, 112)
const GAP := 10.0
const RANGE := 450.0  ## Metres ahead that are worth showing.
const TURNS := [180.0, 118.0, 92.0, 68.0, 48.0, 32.0, 18.0]
const COLORS := [Color("ff3b30"), Color("ff3b30"), Color("ff6a2b"), Color("ff9f1c"),
		Color("ffd23f"), Color("a8e05f"), Color("4cd787")]
const PLAIN := Color("dfe8ec")

var codriver: Codriver
var _turn := 0
var _font: Font = ThemeDB.fallback_font


func _init(source: Codriver) -> void:
	codriver = source
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	var width := COUNT * CARD.x + (COUNT - 1) * GAP
	offset_left = -width * 0.5
	offset_right = width * 0.5
	offset_top = 18
	offset_bottom = 18 + CARD.y + 30


func _process(_dt: float) -> void:
	visible = codriver.shows_icons()
	_turn = (_turn + 1) % 3
	if visible and _turn == 0:
		queue_redraw()


func _draw() -> void:
	var first := codriver.upcoming()
	for i in COUNT:
		if first + i >= codriver.notes.size():
			return
		var note := codriver.notes[first + i]
		var away := note.at - codriver.distance
		if away > RANGE:
			return
		draw_set_transform(Vector2(i * (CARD.x + GAP), 0))
		_draw_card(note, away, i == 0)
	draw_set_transform(Vector2.ZERO)


func _draw_card(note: PaceNote, away: float, is_next: bool) -> void:
	var fade := 1.0 if is_next else 0.72
	var color: Color = COLORS[note.tightest()] if note.kind == PaceNote.Kind.CORNER else PLAIN
	color.a = fade
	draw_rect(Rect2(Vector2.ZERO, CARD), Color(0.02, 0.03, 0.035, 0.74 * fade))
	draw_rect(Rect2(0, 0, CARD.x, 5), color)
	var caption := ""
	match note.kind:
		PaceNote.Kind.CORNER:
			_draw_turn(note, Rect2(16, 16, 54, 60), color)
			_text("H" if note.grade == 0 else str(note.grade), Vector2(86, 48), 32, Color(1, 1, 1, fade))
			if not note.changes.is_empty():
				var to := note.changes[0]
				caption = "%s %s" % ["TIGHTENS" if to < note.grade else "OPENS", "H" if to == 0 else str(to)]
			elif note.over_crest:
				caption = "OVER CREST"
			elif note.length != 0:
				caption = "LONG" if note.length > 0 else "SHORT"
		PaceNote.Kind.CREST, PaceNote.Kind.JUMP:
			_draw_crest(note.kind == PaceNote.Kind.JUMP, color)
			caption = "JUMP" if note.kind == PaceNote.Kind.JUMP else "CREST"
		PaceNote.Kind.DIP:
			_draw_crest(false, color, -1.0)
			caption = "DIP"
		PaceNote.Kind.SAND:
			for i in 3:
				var wave := PackedVector2Array()
				for x in 25:
					wave.append(Vector2(20 + x * 2.7, 30 + i * 17 + 5.0 * sin(x * 0.52 + i)))
				draw_polyline(wave, Color(0.93, 0.74, 0.45, fade), 6.0, true)
			caption = "SAND"
		PaceNote.Kind.ICE:
			_draw_crystal(Vector2(45, 47), Color(0.55, 0.85, 1.0, fade))
			caption = "ICE"
		PaceNote.Kind.GALLERY:
			_draw_gallery(color)
			caption = "GALLERY"
		PaceNote.Kind.FINISH:
			for x in 5:
				for y in 4:
					draw_rect(Rect2(22 + x * 12, 22 + y * 12, 12, 12), Color.WHITE if (x + y) % 2 else Color.BLACK)
			caption = "FINISH"
	if note.caution or note.kind in [PaceNote.Kind.DIP, PaceNote.Kind.SAND, PaceNote.Kind.ICE]:
		draw_colored_polygon(PackedVector2Array([Vector2(86, 58), Vector2(98, 79), Vector2(74, 79)]), Color("ff3b30"))
		_text("!", Vector2(86, 77), 17, Color.WHITE)
	_text(caption, Vector2(CARD.x * 0.5, CARD.y - 11), 15, Color(1, 1, 1, fade))
	if is_next and away > 0.0:
		_text("%d m" % (roundi(away / 10.0) * 10), Vector2(CARD.x * 0.5, CARD.y + 24), 21, Color.WHITE)


## An arrow bent as sharply as the corner, scaled to fit its box.
func _draw_turn(note: PaceNote, box: Rect2, color: Color) -> void:
	var turn := deg_to_rad(TURNS[note.grade])
	var radius := 11.0 if note.grade == 0 else 14.0
	var at := Vector2(0, 0)
	var line := PackedVector2Array([at, Vector2(0, -24)])
	at = line[1]
	var heading := 0.0
	for i in 12:
		heading += turn / 12.0
		at += Vector2(sin(heading), -cos(heading)) * radius * turn / 12.0
		line.append(at)
	at += Vector2(sin(heading), -cos(heading)) * (12.0 if note.grade == 0 else 20.0)
	line.append(at)
	for i in line.size():
		line[i].x *= note.direction
	var ahead := Vector2(sin(heading) * note.direction, -cos(heading))
	var side := Vector2(-ahead.y, ahead.x)
	var bounds := Rect2(line[0], Vector2.ZERO)
	for point in line:
		bounds = bounds.expand(point)
	bounds = bounds.expand(at * Vector2(note.direction, 1) + ahead * 9.0)
	var fit := minf(1.15, minf(box.size.x / maxf(bounds.size.x, 1.0), box.size.y / maxf(bounds.size.y, 1.0)))
	var shift := box.get_center() - bounds.get_center() * fit
	for i in line.size():
		line[i] = line[i] * fit + shift
	draw_polyline(line, color, 8.0, true)
	var tip := line[-1]
	draw_colored_polygon(PackedVector2Array([tip + ahead * 13.0, tip + side * 11.0 - ahead * 3.0,
			tip - side * 11.0 - ahead * 3.0]), color)


func _draw_crystal(at: Vector2, color: Color) -> void:
	for i in 6:
		var way := Vector2.UP.rotated(i * TAU / 6.0)
		draw_line(at, at + way * 27.0, color, 4.0, true)
		for side: float in [-1.0, 1.0]:
			draw_line(at + way * 15.0, at + way * 15.0 + way.rotated(side * 0.95) * 10.0, color, 3.5, true)


## A road that runs in under a roof on pillars, with the mountain beside it.
func _draw_gallery(color: Color) -> void:
	var grey := Color(0.60, 0.68, 0.72, color.a)
	draw_colored_polygon(PackedVector2Array([Vector2(12, 78), Vector2(12, 24), Vector2(34, 32), Vector2(34, 78)]), grey)
	draw_line(Vector2(28, 33), Vector2(92, 33), color, 7.0)
	for x: float in [60.0, 86.0]:
		draw_line(Vector2(x, 33), Vector2(x, 78), color, 5.0)
	draw_line(Vector2(34, 78), Vector2(92, 78), color, 3.0)


## up: 1 for a crest, -1 for a dip.
func _draw_crest(is_jump: bool, color: Color, up := 1.0) -> void:
	var line := PackedVector2Array()
	for i in 25:
		var x := i / 24.0
		line.append(Vector2(16 + x * 72, (70 if up > 0.0 else 40) - 26 * up * exp(-pow((x - 0.5) * 4.6, 2.0))))
	draw_polyline(line, color, 7.0, true)
	if is_jump:
		draw_line(Vector2(52, 38), Vector2(52, 26), color, 6.0)
		draw_colored_polygon(PackedVector2Array([Vector2(52, 12), Vector2(62, 27), Vector2(42, 27)]), color)


func _text(words: String, at: Vector2, font_size: int, color: Color) -> void:
	at.x -= _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * 0.5
	draw_string_outline(_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0, 0, 0, 0.55 * color.a))
	draw_string(_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
