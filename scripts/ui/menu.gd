class_name Menu
extends CanvasLayer
## Main menu, pause menu, options, controls and results.

signal start_pressed
signal resume_pressed
signal restart_pressed
signal main_menu_pressed
signal quit_pressed

enum Page { CLOSED, LOADING, MAIN, PAUSE, OPTIONS, GRAPHICS, CONTROLS, RESULTS, STAGES, CARS }

const ACCENT := Color("f0742b")
const GOOD := Color("4cd787")
const BAD := Color("ff5a4d")
const SOFT := Color(1, 1, 1, 0.62)
const WIDTH := 460.0
const FRAME_LIMITS := [0, 60, 45, 30]
const FRAME_LIMIT_NAMES := ["Off", "60 fps", "45 fps", "30 fps"]

const CONTROL_LIST := [
	["Throttle and brake", "W / S or Up / Down", "RT / LT"],
	["Steer", "A / D or Left / Right", "Left stick"],
	["Handbrake", "Space", "A"],
	["Shift up and down", "E / Q", "RB / LB"],
	["Clutch", "Shift", "X"],
	["Start a stalled engine", "F", ""],
	["Back on the road (+10 s)", "R", "Back"],
	["Change camera", "C", "Y"],
	["Look around / zoom", "Mouse / wheel", ""],
	["Centre the camera", "X or middle click", ""],
	["Wipers", "T", ""],
	["Gearbox mode", "G", ""],
	["Codriver mode / timing", "N / B", ""],
	["Graphics quality", "V", ""],
	["Pause", "Esc or P", "Start"],
]

var game: Node3D  ## The main scene.
var page := Page.CLOSED

var _back_to := Page.MAIN
var _shade := ColorRect.new()
var _panel := PanelContainer.new()
var _box := VBoxContainer.new()


## A button that steps through a list of values.
class ChoiceRow extends Button:
	var names: Array
	var index := 0
	var on_change: Callable
	var _value := Label.new()

	func _init(title: String, all_names: Array, now: int, change: Callable) -> void:
		text = title
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		names = all_names
		index = now
		on_change = change
		_value.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_value.offset_right = -16
		_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_value.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_value)
		_show()
		pressed.connect(step.bind(1))

	func _show() -> void:
		var shown := str(names[index])
		# Names such as FXAA keep their own capitals.
		_value.text = "<  %s  >" % (shown.capitalize() if shown == shown.to_lower() else shown)

	func step(by: int) -> void:
		index = posmod(index + by, names.size())
		_show()
		on_change.call(index)

	func _gui_input(event: InputEvent) -> void:
		for side: Array in [["ui_left", -1], ["ui_right", 1]]:
			if event.is_action_pressed(side[0]):
				step(side[1])
				accept_event()


func _init(main: Node3D) -> void:
	game = main
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_panel.theme = _make_theme()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_panel.offset_right = WIDTH + 100.0
	add_child(_panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 50)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	_panel.add_child(margin)
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.add_theme_constant_override("separation", 6)
	margin.add_child(_box)


static func _flat(color: Color, bar := Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = bar
	style.border_width_left = 5
	style.content_margin_left = 18
	style.content_margin_right = 16
	style.content_margin_top = 9
	style.content_margin_bottom = 9
	return style


static func _make_theme() -> Theme:
	var theme := Theme.new()
	theme.set_stylebox("panel", "PanelContainer", _flat(Color(0.015, 0.022, 0.032, 0.86)))
	theme.set_stylebox("normal", "Button", _flat(Color(1, 1, 1, 0.045)))
	theme.set_stylebox("hover", "Button", _flat(Color(1, 1, 1, 0.10), Color(ACCENT, 0.6)))
	theme.set_stylebox("pressed", "Button", _flat(Color(ACCENT, 0.35), ACCENT))
	theme.set_stylebox("focus", "Button", _flat(Color(ACCENT, 0.20), ACCENT))
	theme.set_font_size("font_size", "Button", 21)
	theme.set_font_size("font_size", "Label", 19)
	theme.set_stylebox("focus", "HSlider", _flat(Color(ACCENT, 0.20)))
	return theme


# --- Pages ------------------------------------------------------------------

func open(new_page: Page) -> void:
	if new_page in [Page.OPTIONS, Page.CONTROLS] and page in [Page.MAIN, Page.PAUSE]:
		_back_to = page
	page = new_page
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	visible = page != Page.CLOSED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if visible \
			else Input.MOUSE_MODE_HIDDEN if game.camera.look_mode == CarCamera.Look.OFF else Input.MOUSE_MODE_CAPTURED
	_shade.color = Color(0.015, 0.022, 0.032, 1.0 if page == Page.LOADING else 0.0)
	match page:
		Page.LOADING: _title("Loading", game.stage_def.display_name)
		Page.MAIN: _main_page()
		Page.PAUSE: _pause_page()
		Page.OPTIONS: _options_page()
		Page.GRAPHICS: _graphics_page()
		Page.CONTROLS: _controls_page()
		Page.RESULTS: _results_page()
		Page.STAGES: _stages_page()
		Page.CARS: _cars_page()
	for child in _box.get_children():
		if child is Button:
			_focus.call_deferred(child)
			break


## The page may have changed again by the time this runs.
func _focus(button: Button) -> void:
	if is_instance_valid(button) and button.is_inside_tree():
		button.grab_focus()


func close() -> void:
	open(Page.CLOSED)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or page == Page.LOADING:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		match page:
			Page.OPTIONS, Page.CONTROLS: open(_back_to)
			Page.GRAPHICS: open(Page.OPTIONS)
			Page.STAGES, Page.CARS: open(Page.MAIN)
			Page.PAUSE: resume_pressed.emit()


func _main_page() -> void:
	_title("Rally Racing", "")
	var def: StageDef = game.stage.def
	_line(def.display_name, 27)
	_about(def)
	_line(game.car.spec.display_name, 18, SOFT)
	_gap(18)
	_button("Start stage", start_pressed.emit)
	_button("Change stage", open.bind(Page.STAGES))
	_button("Change car", open.bind(Page.CARS))
	_button("Options", open.bind(Page.OPTIONS))
	_button("Controls", open.bind(Page.CONTROLS))
	_button("Quit", quit_pressed.emit)


func _about(def: StageDef) -> void:
	_line("%s, %.1f km of %s" % [def.location, def.length / 1000.0, def.surface_words()], 18, SOFT)
	var best := Records.best(Records.key(def, game.car.spec))
	_line("Your best: " + Records.clock(best.total) if best else "Not finished yet", 18, GOOD if best else SOFT)


func _stages_page() -> void:
	_title("Stages", "")
	for def in StageDef.all():
		_button(def.display_name, game.change_stage.bind(def))
		_about(def)
		_gap(14)
	_button("Back", open.bind(Page.MAIN))


func _cars_page() -> void:
	_title("Cars", "")
	for spec in CarSpec.all():
		_button(spec.display_name, game.change_car.bind(spec))
		_line(spec.about, 18, SOFT)
		_line("%d hp, %d kg" % [roundi(spec.horsepower() / 5.0) * 5, spec.mass], 18, SOFT)
		_gap(14)
	_button("Back", open.bind(Page.MAIN))


func _pause_page() -> void:
	_title("Paused", "")
	_line("%s   %s" % [game.stage.def.display_name, Records.clock(game.run.total())], 19, SOFT)
	_gap(18)
	_button("Resume", resume_pressed.emit)
	_button("Restart stage", restart_pressed.emit)
	_button("Options", open.bind(Page.OPTIONS))
	_button("Controls", open.bind(Page.CONTROLS))
	_button("Main menu", main_menu_pressed.emit)


func _options_page() -> void:
	_title("Options", "")
	_gap(8)
	_button("Graphics", open.bind(Page.GRAPHICS))
	_choice("Gearbox", Gearbox.NAMES, game.car.gearbox.mode, func(i: int) -> void:
		game.car.gearbox.set_mode(i as Gearbox.Mode)
		Settings.write("game", "gearbox", i))
	_choice("Damage", Damage.MODE_NAMES, game.car.damage.mode, func(i: int) -> void:
		game.car.damage.mode = i as Damage.Mode
		Settings.write("game", "damage", i))
	_choice("Codriver", Codriver.MODE_NAMES, game.codriver.mode, func(i: int) -> void:
		game.codriver.mode = i as Codriver.Mode
		game.codriver.save_settings())
	_choice("Codriver calls", Codriver.TIMING_NAMES, game.codriver.timing, func(i: int) -> void:
		game.codriver.timing = i as Codriver.Timing
		game.codriver.save_settings())
	_choice("Mouse look", CarCamera.LOOK_NAMES, game.camera.look_mode, func(i: int) -> void:
		game.camera.look_mode = i as CarCamera.Look
		game.camera.save_settings())
	_choice("Mouse speed", CarCamera.SPEED_NAMES, game.camera.mouse_speed, func(i: int) -> void:
		game.camera.mouse_speed = i
		game.camera.save_settings())
	_gap(8)
	_volume("All sound", &"Master")
	_volume("Car", SoundBuses.CAR)
	_volume("Codriver", SoundBuses.CODRIVER)
	_gap(12)
	_button("Back", open.bind(_back_to))


func _graphics_page() -> void:
	_title("Graphics", "")
	_gap(8)
	# Choosing a preset sets the six parts below it as well.
	_choice("Preset", Quality.NAMES, game.quality, func(i: int) -> void:
		Quality.save(i as Quality.Level)
		game.set_quality(i)
		open(Page.GRAPHICS))
	_line(Quality.title(game.quality), 18, SOFT)
	var state: Label = _box.get_child(-1)
	_part("Resolution", "lines", Quality.LINES_NAMES, state)
	_part("Shadows", "shadows", Quality.SHADOW_NAMES, state)
	_part("Edge smoothing", "smoothing", Quality.SMOOTHING_NAMES, state)
	_part("Contact shading", "contact", ["Off", "On"], state)
	_part("Dust and spray", "spray", Quality.SPRAY_NAMES, state)
	_part("Road blur", "blur", ["Off", "On"], state)
	_gap(8)
	_choice("Frame rate limit", FRAME_LIMIT_NAMES, maxi(FRAME_LIMITS.find(Engine.max_fps), 0), func(i: int) -> void:
		Settings.write("graphics", "max_fps", FRAME_LIMITS[i])
		game.apply_frame_limit())
	_choice("Steady frame rate", ["Off", "On"], int(game.steady.on), func(i: int) -> void:
		game.steady.set_on(i == 1))
	_choice("Fullscreen", ["Off", "On"], int(Settings.read("game", "fullscreen", false)), func(i: int) -> void:
		Settings.write("game", "fullscreen", i == 1)
		game.apply_window())
	_gap(12)
	_button("Back", open.bind(Page.OPTIONS))


func _part(words: String, part: String, names: Array, state: Label) -> void:
	_choice(words, names, Quality.part_of(game.quality, part), func(i: int) -> void:
		Quality.save_part(part, i)
		game.set_quality(game.quality)
		state.text = Quality.title(game.quality))


func _controls_page() -> void:
	_title("Controls", "")
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 7)
	for row: Array in [["", "Keyboard", "Gamepad"]] + CONTROL_LIST:
		for i in 3:
			var label := _label(row[i], 16, SOFT if i == 0 or row[0] == "" else Color.WHITE)
			grid.add_child(label)
	_box.add_child(grid)
	_gap(14)
	_button("Back", open.bind(_back_to))


func _results_page() -> void:
	var run: StageRun = game.run
	_title("Finish", "")
	_line(game.stage.def.display_name, 19, SOFT)
	_line(Records.clock(run.total()), 58)
	if run.is_record:
		_line("New best!" if run.best else "First finish!", 23, GOOD)
	if run.best:
		var gap: float = run.total() - run.best.total
		_line("%s s against your best of %s" % [Records.gap(gap), Records.clock(run.best.total)], 18, BAD if gap > 0.0 else GOOD)
	_gap(8)
	for i in run.splits.size():
		var difference := run.split_gap(i)
		_pair("Split %d" % (i + 1), Records.clock(run.splits[i]) + ("" if is_nan(difference) else "   " + Records.gap(difference)))
	if run.penalty > 0.0:
		_pair("Driving time", Records.clock(run.clock))
		var counts := {}
		for fine in run.penalties:
			counts[fine.reason] = counts.get(fine.reason, 0.0) + fine.seconds
		for reason: String in counts:
			_pair(reason, "+%d s" % counts[reason], BAD)
	_gap(14)
	_button("Drive again", restart_pressed.emit)
	_button("Main menu", main_menu_pressed.emit)


# --- Parts ------------------------------------------------------------------

func _label(words: String, font_size: int, color := Color.WHITE) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _title(words: String, detail: String) -> void:
	_box.add_child(_label(words.to_upper(), 44))
	var bar := ColorRect.new()
	bar.color = ACCENT
	bar.custom_minimum_size = Vector2(90, 5)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_box.add_child(bar)
	_gap(10)
	if detail != "":
		_line(detail, 21, SOFT)


func _line(words: String, font_size: int, color := Color.WHITE) -> void:
	_box.add_child(_label(words, font_size, color))


func _pair(left: String, right: String, color := Color.WHITE) -> void:
	var row := HBoxContainer.new()
	var name_label := _label(left, 18, SOFT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	row.add_child(_label(right, 18, color))
	_box.add_child(row)


func _gap(height: float) -> void:
	var space := Control.new()
	space.custom_minimum_size.y = height
	_box.add_child(space)


func _button(words: String, action: Callable) -> void:
	var button := Button.new()
	button.text = words
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(action)
	_box.add_child(button)


func _choice(words: String, names: Array, now: int, change: Callable) -> void:
	_box.add_child(ChoiceRow.new(words, names, now, change))


func _volume(words: String, bus: StringName) -> void:
	var row := HBoxContainer.new()
	var label := _label(words + " volume", 19)
	label.custom_minimum_size.x = 190
	row.add_child(label)
	var slider := HSlider.new()
	slider.max_value = 100
	slider.step = 5
	slider.value = SoundBuses.volume(bus)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.y = 28
	slider.value_changed.connect(func(value: float) -> void:
		SoundBuses.set_volume(bus, value)
		Settings.write("sound", String(bus), value))
	row.add_child(slider)
	_box.add_child(row)
