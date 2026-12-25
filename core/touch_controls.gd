extends Control
## On-screen controls for phones and tablets. They send the same input actions as the
## keyboard, so gameplay code doesn't know the difference.
##
## - Left half: put a finger down and a joystick appears under it (move, or steer and
##   accelerate in a vehicle). Pulled well past its rim, you run.
## - Right half: drag to look around.
## - Round buttons where the right thumb falls (BUTTONS). What a button is depends on what
##   you are doing: on foot, in the water, at the wheel ("wheel"), and what is within reach.
##   One that would do nothing is not there, and there are never more than MOST.
## - The parts of the game that hang on the world add their own to `buttons`. Each goes where
##   it asks to, or as near to that as there is room (`arrange`): nobody has to know what
##   else is there. Two with the same action are one button, the last that is there now: a
##   gun in the hand makes the fist's button the trigger, in the fist's place.
##
## Everything is measured in dp (core/screen.gd), so it is as big as a thumb on any screen,
## and only smaller where the screen has no room for that. Hidden until the device has a
## touch screen or the first touch arrives, and it never takes touches meant for the phone.

const Screen := preload("res://core/screen.gd")
const Icons := preload("res://core/touch_icons.gd")
const MapIcons := preload("res://core/map_icons.gd")
const Settings := preload("res://core/settings.gd")

const LOOK_SENSITIVITY := 0.006  # radians a dp
const STICK_RADIUS := 62.0
const STICK_KNOB := 26.0
## Pulled out to this many radii: running. (A thumb that slips a little past the rim still
## walks: running costs energy.)
const STICK_RUN := 1.7
const STICK_DEAD := 0.15
## At the wheel the stick has to be pushed further for the pedals than for steering.
const STICK_DEAD_PEDALS := 0.4

## at: the middle, from the bottom right corner (dp); above: from the top right one. size:
## across (dp). hold: the action lasts as long as the finger does (else it is a tap). when:
## only there while this is so (see _is_so). rank: with more than MOST to show, the highest
## goes first (4 if it does not say). "wheel": what the button is at the wheel instead, if
## anything ("ground": not in a helicopter, which has two of its own: core/helipads.gd).
const BUTTONS := [
	{"action": "interact", "icon": "use", "at": Vector2(-140, -126), "size": 66.0, "when": "reach", "rank": 0,
		"wheel": {"action": "interact", "icon": "leave", "at": Vector2(-148, -138), "size": 56.0, "rank": 1}},
	{"action": "jump", "icon": "jump", "at": Vector2(-60, -58), "size": 74.0, "when": "dry", "rank": 2,
		"wheel": {"action": "handbrake", "icon": "handbrake", "at": Vector2(-60, -164), "size": 60.0, "hold": true, "ground": true, "rank": 1}},
	{"action": "run", "icon": "run", "at": Vector2(-146, -48), "size": 60.0, "hold": true, "rank": 6,
		"wheel": {"action": "move_forward", "icon": "faster", "at": Vector2(-64, -68), "size": 88.0, "hold": true, "ground": true, "rank": 0}},
	{"action": "attack", "icon": "punch", "at": Vector2(-60, -144), "size": 60.0, "when": "dry", "rank": 1,
		"wheel": {"action": "move_back", "icon": "slower", "at": Vector2(-158, -54), "size": 68.0, "hold": true, "ground": true, "rank": 0}},
	{"action": "drop", "icon": "drop", "at": Vector2(-214, -100), "size": 52.0, "when": "carrying", "rank": 3},
	{"action": "cycle", "icon": "next", "at": Vector2(-206, -164), "size": 50.0, "when": "choice",
		"wheel": {"action": "cycle", "icon": "horn", "at": Vector2(-226, -100), "size": 52.0}},
	{"action": "phone", "icon": "phone", "at": Vector2(-52, -240), "size": 50.0, "rank": 5,
		"wheel": {"action": "phone", "icon": "phone", "at": Vector2(-52, -240), "size": 50.0, "rank": 5}},
	{"action": "menu", "icon": "pause", "at": Vector2(-30, 30), "size": 50.0, "above": true, "rank": -1,
		"wheel": {"action": "menu", "icon": "pause", "at": Vector2(-30, 30), "size": 50.0, "above": true, "rank": -1}},
]
## As many buttons as a thumb can keep apart, the one that pauses besides.
const MOST := 8
## So many faces are kept: all there are (make_next), for a screen held either way.
const MOST_KEPT := 300
## What the button that uses the thing within reach can say (_use_icon).
const USES: Array[String] = ["use", "car", "door", "buy", "talk"]
## Where a button goes that does not ask for a place, and how far from the corner one may
## end up (dp).
const ANYWHERE := Vector2(-150, -130)
const REACH := Vector2(270, 330)
## Room for all of that (dp): on a smaller window everything shrinks to fit.
const ROOM := Vector2(360, 300)
## Beside the phone in your hand a button needs this much (dp).
const BESIDE_PHONE := 60.0
## A finger this much outside a button still means it.
const FORGIVING := 1.12

## Whether other buttons are called for is asked once in so many pictures.
const LOOK_EVERY := 4

const DISC := Color(0.04, 0.06, 0.1, 0.46)
const FACE_TOP := Color(0.16, 0.21, 0.28, 0.4)
const FACE_HELD := Color(1, 1, 1, 0.78)
const RING := Color(1, 1, 1, 0.3)
const RING_READY := Color(1.0, 0.86, 0.5, 0.85)  # something within reach: the glow's own color
const ICON := Color(1, 1, 1, 0.95)
const INK_HELD := Color(0.07, 0.1, 0.13, 0.95)

## BUTTONS, and after them what the game's systems add (core/systems.gd). Theirs may have a
## Callable for "when".
var buttons: Array = BUTTONS.duplicate()
var camera_rig: Node
var phone: Control

var _stick_finger := -1
var _stick_center := Vector2.ZERO
var _stick_offset := Vector2.ZERO  # in radii, up to 1 long
var _running := false
var _look_finger := -1
var _button_fingers: Dictionary = {}  # finger index -> action
var _drawn: Array = []  # what the last picture was drawn from
var _places: Dictionary = {}  # button -> Rect2, of those that are there
var _placed: Array = []  # what they were arranged for
var _faces: Array = []  # what `_picture` shows: [Rect2, held, ready, icon] of each
var _picture: ArrayMesh
static var _kept := {}  # what a face is -> the Pen it was drawn with
var _to_come: Array[Array] = []  # what `_face_of` is asked for ahead of need, the next one last
var _to_come_for := 0.0  # the dp they are for
var _stick_picture: ArrayMesh
var _you: Node


func _ready() -> void:
	# (With the offsets: without them it has no size, and its buttons go by the window, notch
	# and all.)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
			_pull_stick(event.position)
			get_viewport().set_input_as_handled()
		elif event.index == _look_finger and camera_rig:
			camera_rig.look(event.relative * LOOK_SENSITIVITY / _dp())
			get_viewport().set_input_as_handled()
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION and not _on_phone(event.position):
		# A touch comes again as the mouse, for the phone's own buttons. Elsewhere it would
		# only be taken for a click that captures the mouse.
		get_viewport().set_input_as_handled()


## Fingers that were down when the game went out of sight never come up again.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		let_go()


## As if every finger had been lifted (a menu has the screen now).
func let_go() -> void:
	for finger: int in [_stick_finger, _look_finger] + _button_fingers.keys():
		if finger != -1:
			_touch_up(finger)


func _on_phone(pos: Vector2) -> bool:
	return phone != null and phone.visible and phone.get_global_rect().has_point(pos)


func _touch_down(finger: int, pos: Vector2) -> void:
	if _on_phone(pos):
		return  # the phone's own buttons handle it
	var places := _arranged()
	for i: int in places:
		var r: Rect2 = places[i]
		if pos.distance_to(r.get_center()) < r.size.x * 0.5 * FORGIVING:
			var button := _button(i)
			_button_fingers[finger] = button["action"]
			if _is_pedal(button["action"]):
				_apply_move()
			else:
				_send(button["action"], true)
				if not button.get("hold", false):
					_send(button["action"], false)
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
		_run(false)
		_apply_move()
	elif finger == _look_finger:
		_look_finger = -1
	elif _button_fingers.has(finger):
		var action: String = _button_fingers[finger]
		_button_fingers.erase(finger)
		if _is_pedal(action):
			_apply_move()
		elif Input.is_action_pressed(action):
			_send(action, false)
	queue_redraw()


func _pull_stick(to: Vector2) -> void:
	var pulled := (to - _stick_center) / (STICK_RADIUS * _dp())
	_stick_offset = pulled.limit_length(1.0)
	_run(pulled.length() > STICK_RUN and not _at_wheel())
	_apply_move()


func _run(on: bool) -> void:
	if on != _running:
		_running = on
		_send("run", on)


static func _is_pedal(action: String) -> bool:
	return action == "move_forward" or action == "move_back"


## Joystick and pedals to the four move actions, with strength, like an analog stick. The
## brake wins over everything, a pedal over the stick.
func _apply_move() -> void:
	var held := _button_fingers.values()
	var along := _stick_offset.y
	if absf(along) < (STICK_DEAD_PEDALS if _at_wheel() else STICK_DEAD):
		along = 0.0
	if held.has("move_back"):
		along = 1.0
	elif held.has("move_forward"):
		along = -1.0
	_set_axis("move_right", "move_left", _stick_offset.x)
	_set_axis("move_back", "move_forward", along)
	queue_redraw()


static func _set_axis(positive: String, negative: String, value: float) -> void:
	if value > STICK_DEAD:
		Input.action_press(positive, value)
		Input.action_release(negative)
	elif value < -STICK_DEAD:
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


# --- Which buttons, and where -------------------------------------------------------------

## (Asked dozens of times in a look at which buttons there are.)
func _player() -> Node:
	if not is_instance_valid(_you) or not _you.is_inside_tree():
		_you = get_tree().get_first_node_in_group("player")
	return _you


## Driving: the buttons mean their "wheel".
func _at_wheel() -> bool:
	var player := _player()
	return player != null and player.get("vehicle") != null


## What button i is just now. {}: nothing, at the wheel.
func _button(i: int) -> Dictionary:
	if not _at_wheel():
		return buttons[i]
	var button: Dictionary = buttons[i].get("wheel", {})
	return {} if button.get("ground", false) and _player().vehicle.def.get("air", false) else button


func _shown(i: int) -> bool:
	return _arranged().has(i)


## With the phone in your hand there is only the button that puts it away, and at the
## wheel those that drive.
func _wanted(i: int) -> bool:
	var button := _button(i)
	if button.is_empty() or (button.has("when") and not (button["when"].call() if button["when"] is Callable else _is_so(button["when"]))):
		return false
	return not (phone and phone.visible) or button["action"] == "phone" or _at_wheel()


func _is_so(what: String) -> bool:
	var player := _player()
	if player == null:
		return false
	var focus: Node = player.get("focus") if is_instance_valid(player.get("focus")) else null
	match what:
		"reach":
			return focus != null
		"choice":
			return focus != null and focus.has_method("cycle") and focus.has_method("has_tag") and (focus.has_tag("vendor") or focus.has_tag("wardrobe"))
		"carrying":
			return GameState.carrying != ""
		"dry":
			return not player.swimming
	return true


## What using the thing within reach comes to.
func _use_icon() -> String:
	var focus: Node = _player().focus
	if focus.has_method("touch_icon"):
		return focus.touch_icon()
	if focus.has_method("doorway"):
		return "door"
	if focus.has_method("has_tag"):
		return "buy" if focus.has_tag("vendor") else "use"
	return "car"


## See `_dp`.
func dp() -> float:
	return _dp()


## Where the buttons are that are there now.
func places() -> Array:
	return _arranged().values()


## A dp here, or less where the window has no room for the buttons at their size.
func _dp() -> float:
	return fit(get_viewport_rect().size, Screen.dp(get_tree().root) * float(Settings.value("touch_size")))


static func fit(window: Vector2, dp: float) -> float:
	return minf(dp, minf(window.x / ROOM.x, window.y / ROOM.y))


func _button_rect(i: int) -> Rect2:
	return _arranged().get(i, Rect2())


## Where in `room`, the whole of the screen, words at its foot are clear of the thumb's
## buttons: beside wherever one may be, or over those there are on a screen held upright,
## which is too narrow for that.
func beside(room: Rect2) -> Rect2:
	if room.size.x >= room.size.y:
		room.end.x -= (REACH.x + 30.0) * _dp()
		return room
	var half_way := room.get_center().y
	for place: Rect2 in _arranged().values():
		if place.get_center().y > half_way:
			room.end.y = minf(room.end.y, place.position.y)
	return room


## The buttons there are now and where, arranged anew only when that is something else.
func _arranged() -> Dictionary:
	# (The hud keeps this clear of the notch: its own rectangle, not the window's.)
	var area := get_global_rect() if size.x > 0.0 else get_viewport_rect()
	if phone and phone.visible:
		var out := phone.get_global_rect()
		if out.position.x - area.position.x > BESIDE_PHONE * _dp():
			area.end.x = out.position.x
		else:  # (upright there is only room under it)
			area.position.y = out.end.y
	var there := {}  # action -> button
	var first := {}  # action -> the first button with it, whose place it is
	for i in buttons.size():
		if _wanted(i):
			var action: String = _button(i)["action"]
			there[action] = i
			if not first.has(action):
				first[action] = i
	var now := [area, _dp(), _at_wheel(), there]
	if now != _placed:
		_placed = now
		var asked: Array[Dictionary] = []
		for action: String in there:
			asked.append(_button(first[action]).merged(_button(there[action]), true))
			if there[action] != first[action]:
				asked[-1]["at"] = _button(first[action]).get("at", ANYWHERE)
		var rects := arrange(asked, area, _dp())
		_places = {}
		for k in rects.size():
			if rects[k].size.x > 0.0:
				_places[there.values()[k]] = rects[k]
	return _places


## Where each of these buttons goes, in the order they are given: where it asks to be, or
## the nearest place to that where it is clear of those before it. The least needed of more
## than MOST, and one there is no room left for, get none.
static func arrange(asked: Array[Dictionary], area: Rect2, dp: float) -> Array[Rect2]:
	var by_need := range(asked.size())
	by_need.sort_custom(func(a: int, b: int) -> bool:
		var one: int = asked[a].get("rank", 4)
		var other: int = asked[b].get("rank", 4)
		return one < other or (one == other and a < b))
	var kept := by_need.filter(func(i: int) -> bool: return not asked[i].get("above", false)).slice(0, MOST)
	var out: Array[Rect2] = []
	out.resize(asked.size())
	for i in asked.size():
		if kept.has(i) or asked[i].get("above", false):
			var wanted := rect_of(asked[i], area, dp)
			out[i] = wanted if _is_free(wanted, out, area) else _nearest_free(wanted, out, area, dp)
	return out


static func _nearest_free(wanted: Rect2, taken: Array[Rect2], area: Rect2, dp: float) -> Rect2:
	var best := Rect2()
	var least := INF
	var x := 30.0
	while x <= REACH.x:
		var y := 30.0
		while y <= REACH.y:
			var here := Rect2(area.end - Vector2(x, y) * dp - wanted.size * 0.5, wanted.size)
			var far := here.position.distance_squared_to(wanted.position)
			if far < least and _is_free(here, taken, area):
				best = here
				least = far
			y += 15.0
		x += 15.0
	return best


static func _is_free(here: Rect2, taken: Array[Rect2], area: Rect2) -> bool:
	return area.encloses(here) and not taken.any(func(other: Rect2) -> bool:
		return other.size.x > 0.0 and here.get_center().distance_to(other.get_center()) < (here.size.x + other.size.x) * 0.51)


static func rect_of(button: Dictionary, area: Rect2, dp: float) -> Rect2:
	var across: float = button.get("size", 56.0) * dp
	var corner := Vector2(area.end.x, area.position.y) if button.get("above", false) else area.end
	return Rect2(corner + (button.get("at", ANYWHERE) as Vector2) * dp - Vector2.ONE * across * 0.5, Vector2.ONE * across)


func _process(_delta: float) -> void:
	if not visible or Engine.get_process_frames() % LOOK_EVERY != 0:
		return
	if _at_wheel() != has_meta("at_wheel"):
		if has_meta("at_wheel"):
			remove_meta("at_wheel")
		else:
			set_meta("at_wheel", true)
	var there := _arranged()
	var now := [there]
	for i: int in there:
		now.append(_icon(i))
	if now != _drawn:
		_drawn = now
		queue_redraw()


func _icon(i: int) -> String:
	var icon: String = _button(i)["icon"]
	if icon == "run" and _player().swimming:
		return "swim"
	return _use_icon() if icon == "use" else icon


func _draw() -> void:
	var dp := _dp()
	draw_set_transform(-global_position)
	var faces := []
	var places := _arranged()
	for i: int in places:
		faces.append([places[i], _button_fingers.values().has(_button(i)["action"]), _button(i).get("icon", "") == "use", _icon(i)])
	if faces != _faces:
		_faces = faces
		_picture = _faces_of(faces, dp)
	if _picture:
		draw_mesh(_picture, null)
	if _stick_finger != -1:
		var pen := MapIcons.Pen.new()
		pen.disc(_stick_center, STICK_RADIUS * dp, DISC)
		pen.ring(_stick_center, STICK_RADIUS * dp, 1.6 * dp, RING_READY if _running else RING)
		pen.face(_stick_center + _stick_offset * STICK_RADIUS * dp, STICK_KNOB * dp, Color(1, 1, 1, 0.62), Color(1, 1, 1, 0.36))
		_stick_picture = pen.mesh()
		draw_mesh(_stick_picture, null)


## All the buttons in one mesh, and so in one draw. One that is held is lit and a little
## smaller, like something pressed.
static func _faces_of(faces: Array, dp: float) -> ArrayMesh:
	if faces.is_empty():
		return null
	var pen := MapIcons.Pen.new()
	for one: Array in faces:
		pen.add(_face_of(one[0].size.x, one[1], one[2], one[3], dp), one[0].get_center())
	return pen.mesh()


## One of them round its middle. Kept: they change places and turn up again all the time, and
## to cut an icon into triangles takes long.
static func _face_of(wide: float, held: bool, ready: bool, icon: String, dp: float) -> MapIcons.Pen:
	var key := [snappedf(wide, 0.01), held, ready, icon, snappedf(dp, 0.001)]
	if not _kept.has(key):
		if _kept.size() > MOST_KEPT:  # (the window was drawn to another size, and another)
			_kept.clear()
		var pen := MapIcons.Pen.new()
		var radius := wide * (0.47 if held else 0.5)
		pen.disc(Vector2(0, 1.5) * dp, radius + 1.5 * dp, Color(0, 0, 0, 0.12))
		pen.face(Vector2.ZERO, radius, FACE_HELD if held else FACE_TOP, FACE_HELD if held else DISC)
		pen.ring(Vector2.ZERO, radius - 0.8 * dp, 1.6 * dp, RING_READY if ready else RING)
		Icons.lay(pen, icon, Vector2.ZERO, radius * 0.56, INK_HELD if held else ICON)
		_kept[key] = pen.loose()
	return _kept[key]


## Draws the next of the buttons there can be, held and not, before any of them is needed: at
## the wheel most are there for the first time, all at once, and to cut those takes a phone
## longer than a picture. True: none is left. (core/made_ready.gd asks, one in a picture.)
func make_next() -> bool:
	var dp := _dp()
	if dp != _to_come_for:
		_to_come_for = dp
		_to_come = _all_faces(dp)
	var before := _kept.size()
	while not _to_come.is_empty() and _kept.size() == before:
		_face_of.callv(_to_come.pop_back())
	return _to_come.is_empty()


## Nothing is left for `make_next`: also where nobody uses a finger.
func all_made() -> bool:
	return not visible or (_to_come.is_empty() and _to_come_for == _dp())


## Those that are not held come first, and of them those at the wheel.
func _all_faces(dp: float) -> Array[Array]:
	var out: Array[Array] = []
	for held: bool in [true, false]:
		for role in 2:
			for one: Dictionary in buttons:
				var button: Dictionary = one if role == 0 else one.get("wheel", {})
				if button.is_empty():
					continue
				var icon: String = button["icon"]
				for what: String in (USES if icon == "use" else ["run", "swim"] if icon == "run" else [icon]):
					out.append([rect_of(button, Rect2(), dp).size.x, held, icon == "use", what, dp])
	return out
