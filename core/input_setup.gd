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
	"handbrake": [KEY_SPACE],  # (at the wheel; on foot Space jumps)
	"rise": [KEY_SPACE],  # (in a helicopter; on a pad the triggers)
	"sink": [KEY_C, KEY_CTRL],
	"interact": [KEY_E],
	"cycle": [KEY_Q],
	"drop": [KEY_G],
	"attack": [KEY_F],
	"save_game": [KEY_F5],
	"load_game": [KEY_F9],
	"toggle_help": [KEY_H],
	"show_status": [KEY_TAB],
	"phone": [KEY_P],
	"release_mouse": [KEY_ESCAPE],
	# Armed, crouched, climbing, at the wheel: a few keys that mean what the moment offers.
	# Two actions may share a key when they are never both possible (reload and the radio).
	"aim": [],
	"reload": [KEY_R],
	"next_weapon": [KEY_X],
	"crouch": [KEY_C, KEY_CTRL],
	"cover": [KEY_Z],
	"ability": [KEY_T],
	"look_behind": [KEY_B],
	"view": [KEY_V],
	"radio": [KEY_R],
	"menu": [KEY_ESCAPE],
	# The phone's map, while it is open.
	"map_left": [KEY_J],
	"map_right": [KEY_L],
	"map_up": [KEY_I],
	"map_down": [KEY_K],
	"map_zoom_in": [KEY_EQUAL, KEY_KP_ADD],
	"map_zoom_out": [KEY_MINUS, KEY_KP_SUBTRACT],
	"map_mark": [KEY_ENTER],
}

const MOUSE := {
	"attack": MOUSE_BUTTON_LEFT,  # (only while the game has the mouse: see player.gd)
	"aim": MOUSE_BUTTON_RIGHT,
	"next_weapon": MOUSE_BUTTON_WHEEL_DOWN,
}

const JOYPAD := {
	"interact": JOY_BUTTON_X,
	"jump": JOY_BUTTON_A,
	"handbrake": JOY_BUTTON_A,
	"run": JOY_BUTTON_LEFT_SHOULDER,
	"drop": JOY_BUTTON_B,
	"cycle": JOY_BUTTON_Y,
	"phone": JOY_BUTTON_DPAD_UP,
	"attack": JOY_BUTTON_RIGHT_SHOULDER,
	"map_mark": JOY_BUTTON_X,
	"reload": JOY_BUTTON_B,
	"next_weapon": JOY_BUTTON_DPAD_LEFT,
	"radio": JOY_BUTTON_DPAD_LEFT,
	"cover": JOY_BUTTON_DPAD_RIGHT,
	"ability": JOY_BUTTON_DPAD_DOWN,
	"crouch": JOY_BUTTON_LEFT_STICK,
	"look_behind": JOY_BUTTON_RIGHT_STICK,
	"view": JOY_BUTTON_BACK,
	"menu": JOY_BUTTON_START,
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
		if MOUSE.has(action):
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE[action]
			InputMap.action_add_event(action, click)
		if JOYPAD.has(action):
			var button := InputEventJoypadButton.new()
			button.button_index = JOYPAD[action]
			InputMap.action_add_event(action, button)
	# (The engine's own menu actions know a pad's cross but not its buttons.)
	for menu: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var button := InputEventJoypadButton.new()
		button.button_index = menu[1]
		if not InputMap.action_has_event(menu[0], button):
			InputMap.action_add_event(menu[0], button)
	_add_stick("move_left", JOY_AXIS_LEFT_X, -1.0)
	_add_stick("move_right", JOY_AXIS_LEFT_X, 1.0)
	_add_stick("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_add_stick("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_add_stick("aim", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_add_stick("attack", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_add_stick("rise", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_add_stick("sink", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_add_stick("map_left", JOY_AXIS_RIGHT_X, -1.0)
	_add_stick("map_right", JOY_AXIS_RIGHT_X, 1.0)
	_add_stick("map_up", JOY_AXIS_RIGHT_Y, -1.0)
	_add_stick("map_down", JOY_AXIS_RIGHT_Y, 1.0)
	_add_stick("map_zoom_in", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_add_stick("map_zoom_out", JOY_AXIS_TRIGGER_LEFT, 1.0)


static func _add_stick(action: String, axis: JoyAxis, value: float) -> void:
	var motion := InputEventJoypadMotion.new()
	motion.axis = axis
	motion.axis_value = value
	InputMap.action_add_event(action, motion)
