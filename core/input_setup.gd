extends RefCounted
## Registers input actions in code, so controls live in one readable place.
## Every gameplay script reads actions (never raw keys), which is what will let touch and
## gamepad controls be added later without touching gameplay code.

const BINDINGS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"run": [KEY_SHIFT],
	"jump": [KEY_SPACE],
	"interact": [KEY_E],
	"cycle": [KEY_Q],
	"use": [KEY_U],
	"drop": [KEY_G],
	"slot_1": [KEY_1],
	"slot_2": [KEY_2],
	"slot_3": [KEY_3],
	"slot_4": [KEY_4],
	"slot_5": [KEY_5],
	"slot_6": [KEY_6],
	"save_game": [KEY_F5],
	"load_game": [KEY_F9],
	"toggle_help": [KEY_H],
	"release_mouse": [KEY_ESCAPE],
}

const JOYPAD := {
	"interact": JOY_BUTTON_X,
	"jump": JOY_BUTTON_A,
	"run": JOY_BUTTON_LEFT_SHOULDER,
	"use": JOY_BUTTON_Y,
	"drop": JOY_BUTTON_B,
}


static func ensure_actions() -> void:
	if InputMap.has_action("save_game"):
		return  # Already registered.
	for action in BINDINGS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for keycode in BINDINGS[action]:
			var key_event := InputEventKey.new()
			key_event.physical_keycode = keycode
			InputMap.action_add_event(action, key_event)
		if JOYPAD.has(action):
			var button := InputEventJoypadButton.new()
			button.button_index = JOYPAD[action]
			InputMap.action_add_event(action, button)
	_add_stick("move_left", JOY_AXIS_LEFT_X, -1.0)
	_add_stick("move_right", JOY_AXIS_LEFT_X, 1.0)
	_add_stick("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_add_stick("move_back", JOY_AXIS_LEFT_Y, 1.0)


static func _add_stick(action: String, axis: JoyAxis, value: float) -> void:
	var motion := InputEventJoypadMotion.new()
	motion.axis = axis
	motion.axis_value = value
	InputMap.action_add_event(action, motion)
