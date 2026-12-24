extends RefCounted
## Registers input actions in code, so controls live in one readable place.
## Every gameplay script reads actions (never raw keys), so a key, a pad and a touch button
## are the same to it, and the player can put any action on another key or button.
##
## What an action is on is written as a list of short codes, "key:69", "mouse:1", "pad:2"
## (a pad's button) or "axis:5" (a trigger or a stick, "axis:0-" the other way): the
## defaults below, or what the player chose instead (core/settings.gd, `bind`).

const Settings := preload("res://core/settings.gd")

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
	"controls": [KEY_H],
	"show_status": [KEY_TAB],
	"phone": [KEY_P],
	# Armed, crouched, climbing, at the wheel: a few keys that mean what the moment offers.
	# Two actions may share a key when they are never both possible (reload and the radio).
	"aim": [],
	"reload": [KEY_R],
	"next_weapon": [KEY_X],
	"crouch": [KEY_C, KEY_CTRL],
	"cover": [KEY_Z],
	"ability": [KEY_T],
	"switch": [KEY_N],  # (on a pad: "ability" held)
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

## [action, axis, which way]. The triggers are axes too.
const STICKS := [
	["move_left", JOY_AXIS_LEFT_X, -1], ["move_right", JOY_AXIS_LEFT_X, 1],
	["move_forward", JOY_AXIS_LEFT_Y, -1], ["move_back", JOY_AXIS_LEFT_Y, 1],
	["look_left", JOY_AXIS_RIGHT_X, -1], ["look_right", JOY_AXIS_RIGHT_X, 1],
	["look_up", JOY_AXIS_RIGHT_Y, -1], ["look_down", JOY_AXIS_RIGHT_Y, 1],
	["aim", JOY_AXIS_TRIGGER_LEFT, 1], ["attack", JOY_AXIS_TRIGGER_RIGHT, 1],
	["rise", JOY_AXIS_TRIGGER_RIGHT, 1], ["sink", JOY_AXIS_TRIGGER_LEFT, 1],
	["map_left", JOY_AXIS_RIGHT_X, -1], ["map_right", JOY_AXIS_RIGHT_X, 1],
	["map_up", JOY_AXIS_RIGHT_Y, -1], ["map_down", JOY_AXIS_RIGHT_Y, 1],
	["map_zoom_in", JOY_AXIS_TRIGGER_RIGHT, 1], ["map_zoom_out", JOY_AXIS_TRIGGER_LEFT, 1],
]

## Actions the player can move to another key or button, in the order the menu lists them,
## and when each is possible: two on one key are in each other's way only where both are.
## (What it is called there is "control_<action>" in content/ui/strings.json.)
const HANDS := "with empty hands"
const LADEN := "carrying"
const ARMED := "armed"
const WHEEL := "at the wheel"
const SHOOTS := "shooting at the wheel"
const AIR := "in the air"
const FOOT := [HANDS, LADEN, ARMED]
const ANYWHERE := [HANDS, LADEN, ARMED, WHEEL, SHOOTS]
const WHEN := {
	"move_forward": ANYWHERE, "move_back": ANYWHERE, "move_left": ANYWHERE, "move_right": ANYWHERE,
	"run": FOOT, "jump": FOOT, "crouch": FOOT, "cover": FOOT,
	"interact": ANYWHERE, "cycle": ANYWHERE, "drop": [LADEN],
	"attack": ANYWHERE, "aim": ANYWHERE, "reload": [ARMED, SHOOTS], "next_weapon": [HANDS, LADEN, ARMED, SHOOTS],
	"rise": [AIR], "sink": [AIR],
	"handbrake": [WHEEL, SHOOTS], "radio": [WHEEL], "look_behind": ANYWHERE, "view": ANYWHERE,
	"ability": ANYWHERE, "switch": ANYWHERE, "phone": ANYWHERE, "show_status": ANYWHERE, "save_game": ANYWHERE, "load_game": ANYWHERE,
}


static func ensure_actions() -> void:
	if InputMap.has_action("save_game"):
		return  # Already registered.
	var all := BINDINGS.keys()
	for stick: Array in STICKS:
		if not all.has(stick[0]):
			all.append(stick[0])
	for action: String in all:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		_put_on(action)
	# (The engine's own menu actions know a pad's cross but not its buttons.)
	for menu: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var button := InputEventJoypadButton.new()
		button.button_index = menu[1]
		if not InputMap.action_has_event(menu[0], button):
			InputMap.action_add_event(menu[0], button)


# --- What an action is on -----------------------------------------------------------------

## The codes of an action, `side` "desk" (keyboard and mouse) or "pad".
static func codes(action: String, side: String) -> Array:
	var chosen: Variant = Settings.read("controls", action + "/" + side, null)
	return chosen if chosen is Array and chosen.all(func(code: Variant) -> bool: return code is String and event_of(code) != null) else defaults(action, side)


static func defaults(action: String, side: String) -> Array:
	var out := []
	if side == "desk":
		for keycode: int in BINDINGS.get(action, []):
			out.append("key:%d" % keycode)
		if MOUSE.has(action):
			out.append("mouse:%d" % MOUSE[action])
		return out
	if JOYPAD.has(action):
		out.append("pad:%d" % JOYPAD[action])
	for stick: Array in STICKS:
		if stick[0] == action:
			out.append("axis:%d%s" % [stick[1], "-" if stick[2] < 0 else ""])
	return out


static func event_of(code: String) -> InputEvent:
	var number := code.get_slice(":", 1).to_int()
	match code.get_slice(":", 0):
		"key":
			var key := InputEventKey.new()
			key.physical_keycode = number as Key
			return key
		"mouse":
			var click := InputEventMouseButton.new()
			click.button_index = number as MouseButton
			return click
		"pad":
			var button := InputEventJoypadButton.new()
			button.button_index = number as JoyButton
			return button
		"axis":
			var motion := InputEventJoypadMotion.new()
			motion.axis = absi(number) as JoyAxis
			motion.axis_value = -1.0 if code.ends_with("-") else 1.0
			return motion
	return null


## The code of what was just pressed, "" for what no action can be on (a stick: those walk
## and look).
static func code_of(event: InputEvent) -> String:
	if event is InputEventKey:
		return "key:%d" % event.physical_keycode if event.pressed and not event.echo and event.physical_keycode != KEY_NONE else ""
	if event is InputEventMouseButton:
		return "mouse:%d" % event.button_index if event.pressed else ""
	if event is InputEventJoypadButton:
		return "pad:%d" % event.button_index if event.pressed else ""
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		return "axis:%d" % event.axis if event.axis_value > 0.6 else ""
	return ""


static func side_of(code: String) -> String:
	return "desk" if code.begins_with("key:") or code.begins_with("mouse:") else "pad"


## Can the player put this action on something else there? (Walking is a pad's stick.)
static func can_bind(action: String, side: String) -> bool:
	return WHEN.has(action) and not (side == "pad" and action.begins_with("move_"))


## From now on the action is on this, and on nothing else on that side.
static func bind(action: String, code: String) -> void:
	Settings.keep("controls", action + "/" + side_of(code), [code])
	_put_on(action)


## Everything where it was to begin with.
static func reset() -> void:
	Settings.forget("controls")
	for action: String in WHEN:
		_put_on(action)


## Other actions on one of the same keys or buttons that are possible at the same time.
static func in_the_way(action: String) -> Array[String]:
	var out: Array[String] = []
	var mine := codes(action, "desk") + codes(action, "pad")
	for other: String in WHEN:
		if other != action and WHEN[other].any(func(when: String) -> bool: return WHEN[action].has(when)) \
				and (codes(other, "desk") + codes(other, "pad")).any(func(code: String) -> bool: return mine.has(code)):
			out.append(other)
	return out


static func _put_on(action: String) -> void:
	InputMap.action_erase_events(action)
	for code: String in codes(action, "desk") + codes(action, "pad"):
		InputMap.action_add_event(action, event_of(code))


const PAD_NAMES := ["A", "B", "X", "Y", "Back", "Guide", "Start", "L3", "R3", "LB", "RB"]
const CROSS := {JOY_BUTTON_DPAD_UP: "up", JOY_BUTTON_DPAD_DOWN: "down", JOY_BUTTON_DPAD_LEFT: "left", JOY_BUTTON_DPAD_RIGHT: "right"}

## What is written on it.
static func label_of(code: String) -> String:
	var number := code.get_slice(":", 1)
	match code.get_slice(":", 0):
		"key":
			var key := number.to_int() as Key
			# (By its place on the board: what it says there is another matter on a French one.)
			if not OS.has_feature("web") and DisplayServer.get_name() != "headless":
				key = DisplayServer.keyboard_get_keycode_from_physical(key)
			return OS.get_keycode_string(key)
		"mouse":
			var mouse := {MOUSE_BUTTON_LEFT: "left", MOUSE_BUTTON_RIGHT: "right", MOUSE_BUTTON_MIDDLE: "middle", MOUSE_BUTTON_WHEEL_UP: "up", MOUSE_BUTTON_WHEEL_DOWN: "down"}
			return Content.t("mouse_" + mouse[number.to_int()]) if mouse.has(number.to_int()) else Content.t("mouse_other", [number])
		"pad":
			if CROSS.has(number.to_int()):
				return Content.t("pad_" + CROSS[number.to_int()])
			return PAD_NAMES[number.to_int()] if number.to_int() < PAD_NAMES.size() else "#" + number
		"axis":
			match number.to_int():
				JOY_AXIS_TRIGGER_LEFT:
					return "LT"
				JOY_AXIS_TRIGGER_RIGHT:
					return "RT"
			return Content.t("pad_stick")
	return "?"
