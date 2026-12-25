class_name RunHud
extends Control
## Stage clock, split times, penalties, start lights and stage progress.

const GOOD := Color("4cd787")
const BAD := Color("ff5a4d")
const ACCENT := Color("f0742b")

var run: StageRun
var _font: Font = ThemeDB.fallback_font
var _news := ""  ## Latest split or penalty.
var _news_detail := ""
var _news_color := Color.WHITE
var _news_time := 0.0
var _count := -1
var _go_time := 0.0


func _init(source: StageRun) -> void:
	run = source
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	run.counted.connect(func(number: int) -> void:
		_count = number
		_go_time = 1.2)
	run.split_passed.connect(_on_split)
	run.penalised.connect(func(seconds: float, reason: String) -> void:
		_tell(reason, "+%d s" % seconds, BAD))


func _on_split(index: int, total: float) -> void:
	var gap := run.split_gap(index)
	if is_nan(gap):
		_tell("Split %d" % (index + 1), Records.clock(total), Color.WHITE)
	else:
		_tell("Split %d   %s" % [index + 1, Records.clock(total)], Records.gap(gap), BAD if gap > 0.0 else GOOD)


func _tell(title: String, detail: String, color: Color) -> void:
	_news = title
	_news_detail = detail
	_news_color = color
	_news_time = 4.5


func _process(dt: float) -> void:
	_news_time -= dt
	_go_time -= dt
	if run.phase == StageRun.Phase.READY:
		_news_time = 0.0
		_count = -1
	queue_redraw()


func _draw() -> void:
	if run.phase == StageRun.Phase.IDLE:
		return
	_draw_clock()
	_draw_progress()
	if run.phase == StageRun.Phase.COUNTDOWN or (_count == 0 and _go_time > 0.0):
		_draw_lights()


func _draw_clock() -> void:
	draw_rect(Rect2(28, 22, 250, 62), Color(0.02, 0.03, 0.035, 0.74))
	draw_rect(Rect2(28, 22, 5, 62), ACCENT)
	_text(Records.clock(run.clock, 1), Vector2(48, 67), 40, Color.WHITE)
	if run.penalty > 0.0:
		_text("+%d s" % run.penalty, Vector2(192, 66), 24, BAD)
	if _news_time > 0.0:
		var fade := clampf(_news_time * 2.0, 0.0, 1.0)
		draw_rect(Rect2(28, 92, 250, 66), Color(0.02, 0.03, 0.035, 0.74 * fade))
		_text(_news, Vector2(46, 116), 18, Color(1, 1, 1, fade))
		_text(_news_detail, Vector2(46, 147), 28, Color(_news_color, fade))


func _draw_progress() -> void:
	var top := size.y * 0.28
	var tall := size.y * 0.40
	var x := size.x - 34.0
	var start := run.path.start_distance()
	var span := run.path.finish_distance() - start
	draw_rect(Rect2(x - 2, top, 4, tall), Color(0, 0, 0, 0.55))
	var share := clampf((run.distance - start) / span, 0.0, 1.0)
	draw_rect(Rect2(x - 2, top + tall * (1.0 - share), 4, tall * share), ACCENT)
	for split: float in StageRun.SPLITS:
		draw_rect(Rect2(x - 8, top + tall * (1.0 - split) - 1, 16, 3), Color(1, 1, 1, 0.8))
	draw_rect(Rect2(x - 11, top - 2, 22, 4), Color.WHITE)
	draw_circle(Vector2(x, top + tall * (1.0 - share)), 8.0, Color.WHITE)
	draw_circle(Vector2(x, top + tall * (1.0 - share)), 5.0, ACCENT)


func _draw_lights() -> void:
	var middle := Vector2(size.x * 0.5, size.y * 0.27)
	draw_rect(Rect2(middle - Vector2(190, 34), Vector2(380, 68)), Color(0.02, 0.02, 0.025, 0.85))
	for i in 5:
		var color := Color(0.12, 0.03, 0.03)
		if _count == 0:
			color = GOOD
		elif i <= 5 - _count:
			color = Color("ff2d20")
		draw_circle(middle + Vector2((i - 2) * 72, 0), 24, color)
	var words := "GO" if _count == 0 else str(_count)
	var width := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 92).x
	_text(words, middle + Vector2(-width * 0.5, 130), 92, GOOD if _count == 0 else Color.WHITE)


func _text(words: String, at: Vector2, font_size: int, color: Color) -> void:
	draw_string_outline(_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0, 0, 0, 0.5 * color.a))
	draw_string(_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
