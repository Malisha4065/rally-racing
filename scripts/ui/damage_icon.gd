class_name DamageIcon
extends Control
## A small plan of the car that shows which parts are hurt.

var damage: Damage
var _font: Font = ThemeDB.fallback_font


func _init(source: Damage) -> void:
	damage = source
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = 28
	offset_top = -190
	offset_right = 138
	offset_bottom = -30
	damage.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	visible = damage.total() > 0.02
	queue_redraw()


func _color(amount: float) -> Color:
	if amount < 0.02:
		return Color(1, 1, 1, 0.28)
	return Color("ffd23f").lerp(Color("ff2d20"), clampf(amount * 1.3, 0.0, 1.0))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.035, 0.7))
	draw_rect(Rect2(33, 14, 44, 104), _color(damage.body), false, 3.0)
	draw_rect(Rect2(39, 20, 32, 24), _color(damage.engine))
	draw_rect(Rect2(47, 52, 16, 30), _color(damage.gearbox))
	draw_line(Vector2(24, 48), Vector2(86, 48), _color(damage.steering), 4.0)
	for i in 4:
		draw_rect(Rect2(14 if i % 2 == 0 else 82, 26 if i < 2 else 86, 14, 26), _color(damage.suspension[i]))
	var parts := {"ENGINE": damage.engine, "GEARBOX": damage.gearbox, "STEERING": damage.steering,
			"SUSPENSION": Array(damage.suspension).max(), "BODY": damage.body}
	var worst := "BODY"
	for part: String in parts:
		if parts[part] > parts[worst]:
			worst = part
	var width := _font.get_string_size(worst, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string(_font, Vector2((size.x - width) * 0.5, 144), worst, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, _color(parts[worst]))
