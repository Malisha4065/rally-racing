extends Node
## Registers every input action in code, so keyboard and gamepad bindings live
## in one readable table.

const KEYS := {
	"throttle": [KEY_W, KEY_UP],
	"brake": [KEY_S, KEY_DOWN],
	"steer_left": [KEY_A, KEY_LEFT],
	"steer_right": [KEY_D, KEY_RIGHT],
	"handbrake": [KEY_SPACE],
	"clutch": [KEY_SHIFT],
	"shift_up": [KEY_E],
	"shift_down": [KEY_Q],
	"starter": [KEY_F],
	"gearbox_mode": [KEY_G],
	"camera": [KEY_C],
	"center_camera": [KEY_X],
	"reset_car": [KEY_R],
	"quality": [KEY_V],
	"wipers": [KEY_T],
	"codriver_mode": [KEY_N],
	"codriver_timing": [KEY_B],
	"pause": [KEY_ESCAPE, KEY_P],
}

const BUTTONS := {
	"handbrake": JOY_BUTTON_A,
	"shift_up": JOY_BUTTON_RIGHT_SHOULDER,
	"shift_down": JOY_BUTTON_LEFT_SHOULDER,
	"clutch": JOY_BUTTON_X,
	"camera": JOY_BUTTON_Y,
	"reset_car": JOY_BUTTON_BACK,
	"pause": JOY_BUTTON_START,
}

## action: [axis, direction]
const AXES := {
	"throttle": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
	"brake": [JOY_AXIS_TRIGGER_LEFT, 1.0],
	"steer_left": [JOY_AXIS_LEFT_X, -1.0],
	"steer_right": [JOY_AXIS_LEFT_X, 1.0],
}


func _enter_tree() -> void:
	for action: String in KEYS:
		InputMap.add_action(action, 0.08)
		for key: Key in KEYS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)
	for action: String in BUTTONS:
		var event := InputEventJoypadButton.new()
		event.button_index = BUTTONS[action]
		event.device = -1
		InputMap.action_add_event(action, event)
	var middle := InputEventMouseButton.new()
	middle.button_index = MOUSE_BUTTON_MIDDLE
	InputMap.action_add_event("center_camera", middle)
	for action: String in AXES:
		var event := InputEventJoypadMotion.new()
		event.axis = AXES[action][0]
		event.axis_value = AXES[action][1]
		event.device = -1
		InputMap.action_add_event(action, event)
