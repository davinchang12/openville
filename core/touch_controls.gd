extends Control
## On-screen controls for phones and tablets. They send the same input actions as the
## keyboard, so gameplay code doesn't know the difference.
##
## - Left half: put a finger down and a joystick appears under it (move, or steer and
##   accelerate in a vehicle).
## - Right half: drag to look around.
## - A column of buttons on the right: use, jump, run, put down, phone. At the wheel a
##   button may mean something else ("wheel": the action held while it is down, and its
##   "wheel_label"): jump is the handbrake.
##
## Hidden until the device has a touch screen or the first touch arrives, and it never
## takes touches meant for the phone screen.

const STICK_RADIUS := 70.0
const LOOK_SENSITIVITY := 0.006
const BUTTONS := [
	{"action": "interact", "label": "touch_use"},
	{"action": "jump", "label": "touch_jump", "wheel": "handbrake", "wheel_label": "touch_handbrake"},
	{"action": "run", "label": "touch_run", "hold": true},
	{"action": "drop", "label": "touch_drop"},
	{"action": "attack", "label": "touch_punch"},
	{"action": "phone", "label": "touch_phone"},
]
const BUTTON_SIZE := 64.0

var camera_rig: Node
var phone: Control

var _stick_finger := -1
var _stick_center := Vector2.ZERO
var _stick_offset := Vector2.ZERO
var _look_finger := -1
var _button_fingers: Dictionary = {}  # finger index -> action


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = DisplayServer.is_touchscreen_available()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if not visible:
			visible = true
		if event.pressed:
			_touch_down(event.index, event.position)
		else:
			_touch_up(event.index)
	elif event is InputEventScreenDrag:
		if event.index == _stick_finger:
			_stick_offset = (event.position - _stick_center).limit_length(STICK_RADIUS)
			_apply_stick()
			get_viewport().set_input_as_handled()
		elif event.index == _look_finger and camera_rig:
			camera_rig.look(event.relative * LOOK_SENSITIVITY)
			get_viewport().set_input_as_handled()


func _touch_down(finger: int, pos: Vector2) -> void:
	if phone and phone.visible and phone.get_global_rect().has_point(pos):
		return  # the phone's own buttons handle it
	for i in BUTTONS.size():
		if _shown(i) and _button_rect(i).has_point(pos):
			var at_wheel: bool = _at_wheel() and BUTTONS[i].has("wheel")
			var action: String = BUTTONS[i]["wheel" if at_wheel else "action"]
			_button_fingers[finger] = action
			_send(action, true)
			if not at_wheel and not BUTTONS[i].get("hold", false):
				_send(action, false)
			queue_redraw()
			get_viewport().set_input_as_handled()
			return
	var screen := get_viewport_rect().size
	if pos.x < screen.x * 0.5 and _stick_finger == -1:
		_stick_finger = finger
		_stick_center = pos
		_stick_offset = Vector2.ZERO
		get_viewport().set_input_as_handled()
	elif pos.x >= screen.x * 0.5 and _look_finger == -1:
		_look_finger = finger
		get_viewport().set_input_as_handled()
	queue_redraw()


func _touch_up(finger: int) -> void:
	if finger == _stick_finger:
		_stick_finger = -1
		_stick_offset = Vector2.ZERO
		_apply_stick()
	elif finger == _look_finger:
		_look_finger = -1
	elif _button_fingers.has(finger):
		var action: String = _button_fingers[finger]
		_button_fingers.erase(finger)
		if Input.is_action_pressed(action):
			_send(action, false)
	queue_redraw()


## Joystick to the four move actions, with strength, like an analog stick.
func _apply_stick() -> void:
	var v := _stick_offset / STICK_RADIUS
	_set_axis("move_right", "move_left", v.x)
	_set_axis("move_back", "move_forward", v.y)
	queue_redraw()


static func _set_axis(positive: String, negative: String, value: float) -> void:
	if value > 0.15:
		Input.action_press(positive, value)
		Input.action_release(negative)
	elif value < -0.15:
		Input.action_press(negative, -value)
		Input.action_release(positive)
	else:
		Input.action_release(positive)
		Input.action_release(negative)


## A button tap reaches gameplay exactly like the key would.
static func _send(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(event)


## With the phone in your hand there is the button that puts it away, and at the wheel
## those that drive.
func _shown(i: int) -> bool:
	return not (phone and phone.visible) or BUTTONS[i]["action"] == "phone" or (_at_wheel() and BUTTONS[i].has("wheel"))


func _button_rect(i: int) -> Rect2:
	var gap := 14.0
	var screen := get_viewport_rect().size
	var top := screen.y * 0.5 - (BUTTONS.size() * (BUTTON_SIZE + gap)) * 0.5
	var column := 0
	if top < 0.0:  # (too low a screen for one column: two of three, at the foot)
		column = i / 3 if not (phone and phone.visible) else 0
		i %= 3
		top = screen.y - 12.0 - 3 * BUTTON_SIZE - 2 * gap
	var right := screen.x - 24.0
	if phone and phone.visible:
		right = phone.get_global_rect().position.x - 16.0
	return Rect2(Vector2(right - BUTTON_SIZE - column * (BUTTON_SIZE + gap), top + i * (BUTTON_SIZE + gap)), Vector2.ONE * BUTTON_SIZE)


## Driving: the buttons with a "wheel" action mean that.
func _at_wheel() -> bool:
	var player := get_tree().get_first_node_in_group("player")
	return player != null and player.get("vehicle") != null


func _process(_delta: float) -> void:
	if visible and _at_wheel() != has_meta("at_wheel"):
		if has_meta("at_wheel"):
			remove_meta("at_wheel")
		else:
			set_meta("at_wheel", true)
		queue_redraw()
	if visible and phone and phone.visible != has_meta("phone_open"):
		# The button column moves aside when the phone opens.
		if phone.visible:
			set_meta("phone_open", true)
		else:
			remove_meta("phone_open")
		queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for i in BUTTONS.size():
		if not _shown(i):
			continue
		var r := _button_rect(i)
		var at_wheel: bool = has_meta("at_wheel") and BUTTONS[i].has("wheel")
		var held: bool = _button_fingers.values().has(BUTTONS[i]["wheel" if at_wheel else "action"])
		draw_circle(r.get_center(), BUTTON_SIZE * 0.5, Color(0, 0, 0, 0.45 if not held else 0.7))
		draw_arc(r.get_center(), BUTTON_SIZE * 0.5, 0, TAU, 32, Color(1, 1, 1, 0.35), 2.0)
		var text := Content.t(String(BUTTONS[i]["wheel_label" if at_wheel else "label"]))
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(font, r.get_center() + Vector2(-w * 0.5, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.9))
	if _stick_finger != -1:
		draw_circle(_stick_center, STICK_RADIUS, Color(0, 0, 0, 0.3))
		draw_arc(_stick_center, STICK_RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.3), 2.0)
		draw_circle(_stick_center + _stick_offset, 30.0, Color(1, 1, 1, 0.45))
