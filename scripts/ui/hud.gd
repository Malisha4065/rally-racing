class_name Hud
extends CanvasLayer
## Speed, gear and rev counter.

var car: Car
var stage: Stage
var _speed := Label.new()
var _gear := Label.new()
var _revs := ProgressBar.new()
var _info := Label.new()
var _message := ""
var _message_time := 0.0


func _init(target: Car, on_stage: Stage) -> void:
	car = target
	stage = on_stage
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var panel := VBoxContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.alignment = BoxContainer.ALIGNMENT_END
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = -330
	panel.offset_top = -180
	panel.offset_right = -30
	panel.offset_bottom = -30
	root.add_child(panel)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 26)
	panel.add_child(row)
	for label: Label in [_gear, _speed]:
		label.add_theme_font_size_override("font_size", 60)
		_outline(label)
		row.add_child(label)
	_revs.show_percentage = false
	_revs.custom_minimum_size.y = 12
	_revs.max_value = car.spec.redline_rpm
	panel.add_child(_revs)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_outline(_info)
	panel.add_child(_info)


func _outline(label: Label) -> void:
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("outline_size", 6)


## Hides what the car's own display already shows.
func set_compact(compact: bool) -> void:
	_speed.visible = not compact
	_gear.visible = not compact
	_revs.visible = not compact


func show_message(text: String) -> void:
	_message = text
	_message_time = 2.5


func _process(dt: float) -> void:
	_message_time -= dt
	var gear := car.drivetrain.gear
	_gear.text = "R" if gear < 0 else "N" if gear == 0 else str(gear)
	_speed.text = "%d km/h" % roundi(car.linear_velocity.length() * 3.6)
	_revs.value = car.drivetrain.rpm()
	_revs.modulate = Color(1, 0.3, 0.2) if _revs.value > car.spec.redline_rpm * 0.93 else Color.WHITE
	_info.text = info_text()


func info_text() -> String:
	if _message_time > 0.0:
		return _message
	if not car.drivetrain.running:
		return "Engine stalled: hold clutch and press F"
	if car.gearbox.grinding:
		return "Press the clutch to shift"
	return "%s  |  %.1f of %.1f km" % [Gearbox.NAMES[car.gearbox.mode],
			maxf(stage.stage_distance(), 0.0) / 1000.0, stage.def.length / 1000.0]
