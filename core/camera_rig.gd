extends Node3D
## The game's camera: it follows a target (the player or the vehicle being driven) in one of
## a few styles, and is never inside a wall: whatever lies between it and what it looks at
## brings it closer. So does a vehicle that stays in its way (core/camera_room.gd).
##
## "follow" is how the player likes to look: one key (`view`) goes from near to far and to
## their own eyes, and at the wheel on to a film of the drive. Whoever needs another style for
## a while (aiming) sets it and sets "follow" again when done.

const Cockpit := preload("res://core/cockpit.gd")
const Settings := preload("res://core/settings.gd")
const CameraRoom := preload("res://core/camera_room.gd")
const Onward := preload("res://core/onward.gd")
const CameraWood := preload("res://core/camera_wood.gd")
const MOUSE_SENSITIVITY := 0.0035
## Where each style looks from: how far back, how far up and to the right of the target's
## feet the point is that it turns about (m), how wide it sees (degrees), and how closely it
## keeps to the target (a second's share). "driving" is the same behind a vehicle.
const STYLES := {
	&"follow": {"back": 5.0, "up": 1.5, "right": 0.0, "fov": 70.0, "hold": 14.0, "driving": {"back": 7.5, "up": 1.8}},
	&"aim": {"back": 1.6, "up": 1.55, "right": 0.5, "fov": 55.0, "hold": 30.0, "driving": {"back": 4.5, "up": 1.8}},
	&"first": {"back": 0.0, "up": 1.64, "right": 0.0, "fov": 78.0, "hold": 60.0, "driving": {}},
	&"mirror": {"back": 1.95, "up": 1.12, "right": 0.0, "fov": 58.0, "hold": 14.0, "driving": {}},
	&"close": {"back": 1.05, "up": 1.56, "right": 0.0, "fov": 40.0, "hold": 14.0, "driving": {}},
	&"cinematic": {"back": 6.0, "up": 1.2, "right": 0.0, "fov": 45.0, "hold": 14.0, "driving": {}},
}
## What the `view` key goes through on foot and at the wheel: a style, and for "follow" how
## many times as far off.
const VIEWS := {
	false: [[&"follow", 1.0], [&"follow", 1.55], [&"first", 1.0], [&"follow", 0.64]],
	true: [[&"follow", 1.0], [&"follow", 1.5], [&"first", 1.0], [&"cinematic", 1.0]],
}
## In "first", the eyes are this far before the middle of the head (m): the face behind them.
const EYES := 0.17
## In "cinematic", one after the other: from which side of the target (degrees round from
## behind it, to the left), from how high (degrees down), how far, how wide, and how fast it
## goes round (degrees a second).
const SHOTS := [
	{"turn": 158.0, "down": 5.0, "back": 6.5, "fov": 42.0, "drift": -3.0},
	{"turn": -78.0, "down": 2.0, "back": 7.5, "fov": 50.0, "drift": 4.0},
	{"turn": 28.0, "down": 16.0, "back": 11.0, "fov": 38.0, "drift": -2.5},
	{"turn": 112.0, "down": 3.0, "back": 5.0, "fov": 55.0, "drift": 3.0},
]
const SHOT_SECONDS := 7.0
## Closer than the first (m), a vehicle at your back, it looks past your shoulder: your own
## head would be all there is to see. So far aside (m).
const TIGHT := 1.3
const PAST_SHOULDER := 0.5
## Closer than that puts you out of the picture, which on a screen held upright is soon: then,
## and at NO_ROOM (m) at the latest, it goes up over you instead, until there is so much more
## room again. So steep, so high above where it turns (radians, m), looking so far down to the
## ground before your feet, and a little more or less as you look down or up; in so many
## seconds.
const NO_ROOM := 0.9
const ROOM_AGAIN := 1.28
const OVERHEAD := -1.5
const OVER_YOU := 2.4
const DOWN_AT := -1.15
const GOES_UP := 0.35

var target: Node3D
var far_distance := 350.0:
	set(value):
		far_distance = value
		if _camera:
			_camera.far = value
## How it looks at the target: one of STYLES. "follow" leaves it to the view chosen.
var style := &"follow"
## Which of VIEWS is chosen on foot and at the wheel.
var views := {false: 0, true: 0}
## In whoever's head the camera is, "first": their head is not drawn (see `_look_out_of`).
var _head_of: Node3D
## How wide "aim" sees (degrees): a scope narrows it.
var aim_fov := 55.0
var yaw := 0.0
var pitch := -0.35
## The camera stays above this height (the world sets it just over the sea's surface, so
## looking up at a swimmer doesn't put the camera under water).
var min_height := -INF

## A light head (core/indoors.gd): aside, up (m) and over (radians).
var sway := Vector3.ZERO

var _spring: SpringArm3D
var _camera: Camera3D
var _mouse_idle := 10.0
var _right := 0.0
var _filming := 0.0  # seconds in "cinematic"
var _faced := 0.0  # which way what is driven was turned the last time
var _up := 0.0
var _behind := false
var _length := 5.0  # how far back it wants to be: vehicles and walls make it less
var _room := CameraRoom.new()
var _wood := CameraWood.new()
var _no_room := false
var _over := 0.0  # 0: behind you, 1: up over you
var _cut := true  # it is somewhere else from one picture to the next
var _onward := Onward.new()


func _ready() -> void:
	add_to_group("camera_rig")
	_onward.setup(self)
	_spring = SpringArm3D.new()
	_spring.collision_mask = 1  # (Buildings and ground. People never move it, vehicles by `_room`.)
	_spring.margin = 0.2
	_spring.spring_length = _length
	add_child(_spring)
	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.far = far_distance
	_camera.set_cull_mask_value(CameraRoom.INSIDE_OF, false)
	_spring.add_child(_camera)
	_camera.make_current()


func snap_to_target() -> void:
	if target:
		global_position = target.global_position + Vector3.UP * 1.5
		_cut = true


## Turns the camera (radians, at the player's own speed): the mouse, a finger or a pad's
## stick. (Narrowed by a sight, by as much less.)
func look(delta: Vector2) -> void:
	if style == &"aim":
		delta *= _camera.fov / STYLES[&"follow"]["fov"]
	turn(Settings.look(delta))


## Turns it by exactly this, whatever the player chose for their own hand: a weapon's kick, a
## thumb's aim helped along.
func turn(delta: Vector2) -> void:
	yaw -= delta.x
	pitch = _tilted(delta.y)
	_mouse_idle = 0.0


## (Down a sight and out of one's own eyes there is more of the sky to look at.)
func _tilted(by: float) -> float:
	return clampf(pitch - by, -1.35, 1.2 if in_first() or style == &"aim" or min_height == -INF else 0.35)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.screen_relative * MOUSE_SENSITIVITY)
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("view"):
		next_view()


## The style it has now: the one it was given, or the view chosen.
func shows() -> StringName:
	return VIEWS[_driving()][views[_driving()]][0] if style == &"follow" else style


## Seen through their own eyes?
func in_first() -> bool:
	# (At the wheel whoever aims leans out: that is seen from outside.)
	return shows() == &"first" or (style == &"aim" and not _driving() and VIEWS[_driving()][views[_driving()]][0] == &"first")


func next_view() -> void:
	views[_driving()] = (views[_driving()] + 1) % VIEWS[_driving()].size()


func _driving() -> bool:
	return target != null and target.is_in_group("vehicle")


## A jolt (a crash): 0..1, fades out in about half a second.
func shake(strength: float) -> void:
	_shake = maxf(_shake, strength)


var _shake := 0.0


func _process(delta: float) -> void:
	if target == null:
		return
	if _camera:
		_shake = maxf(0.0, _shake - delta * 2.0)
		var shaken := _shake * (0.08 if in_first() else 0.25)  # (inside a head it is a nod)
		_camera.h_offset = randf_range(-1.0, 1.0) * shaken + sway.x
		_camera.v_offset = randf_range(-1.0, 1.0) * shaken + sway.y
		_camera.rotation.z = sway.z
	_mouse_idle += delta
	var driving := _driving()
	var shown := shows()
	var first := in_first()
	var how: Dictionary = STYLES[shown]
	if driving:
		how = how.merged(how["driving"], true)
	if first and shown == &"aim":
		how = how.merged({"back": 0.0, "right": 0.0, "up": STYLES[&"first"]["up"]}, true)
	_look_out_of(target if first and not driving else target.get("driver") if first else null)
	if driving and first:
		# The view turns with the car it is in.
		yaw += wrapf(target.global_rotation.y - _faced, -PI, PI)
	_faced = target.global_rotation.y
	# While driving, swing back behind the vehicle when the mouse is left alone.
	if driving and _mouse_idle > 1.0 and style != &"aim":
		yaw = lerp_angle(yaw, target.global_rotation.y, 3.0 * delta)
	var turned := yaw
	var tipped := pitch
	var back: float = how["back"]
	if shown == &"follow":
		if driving:
			back = float(target.def.get("camera", back))  # (bigger than a car: further off)
		elif target.get("seen_from"):
			back = target.seen_from
		back *= VIEWS[driving][views[driving]][1] if style == &"follow" else 1.0
	elif shown == &"aim" and driving:
		back = maxf(back, float(target.def.get("camera", back)) * 0.7)
	var fov: float = aim_fov if shown == &"aim" else how["fov"]
	var soon := minf(1.0, 10.0 * delta)
	# Over the shoulder and back again: cuts, both of them.
	var behind := InputMap.has_action("look_behind") and Input.is_action_pressed("look_behind") and shown != &"cinematic"
	if behind:
		turned += PI
	if shown == &"cinematic":
		var shot: Dictionary = SHOTS[int(_filming / SHOT_SECONDS) % SHOTS.size()]
		turned = target.global_rotation.y + deg_to_rad(shot["turn"] + shot["drift"] * fmod(_filming, SHOT_SECONDS))
		tipped = -deg_to_rad(shot["down"])
		back = shot["back"]
		fov = shot["fov"]
		if _filming == 0.0 or fmod(_filming, SHOT_SECONDS) < delta:
			soon = 1.0  # (a cut, not a swing)
			_cut = true
		_filming += delta
	else:
		_filming = 0.0
	rotation = Vector3(0, turned, 0)
	var up: float = how["up"]
	if not driving and target.has_method("stoops"):
		up -= target.stoops()
	_up = lerpf(_up, up, minf(1.0, 14.0 * delta)) if _up > 0.0 else up
	var onward := Onward.of(target)
	var focus_point := target.get_global_position() + onward + Vector3.UP * _up
	if first and driving:
		focus_point = (target.deck() if target.has_method("deck") else target.get_global_transform()) * Cockpit.eyes(target, get_parent()._driving_side()) + onward
	elif first:
		focus_point += Vector3.FORWARD.rotated(Vector3.UP, turned) * EYES
	_right = lerpf(_right, maxf(how["right"], PAST_SHOULDER * (1.0 - minf(_room.room / TIGHT, 1.0)) * (1.0 - _over)), soon)
	if _right > 0.01:
		focus_point = _beside(focus_point, get_global_basis().x * _right)
	if first:
		focus_point.y = maxf(focus_point.y, min_height)
	global_position = focus_point if first or behind != _behind else get_global_position().lerp(focus_point, minf(1.0, float(how["hold"]) * delta))
	_cut = _cut or behind != _behind
	_behind = behind
	# Looking up swings the camera down behind the target: only as far as min_height.
	var lowest := asin(clampf((get_global_position().y - min_height) / maxf(_spring.spring_length, 0.1), -1.0, 1.0))
	var tilt := tipped if first else minf(tipped, lowest)
	_length = lerpf(_length, back, 1.0 if first else soon if shown != &"follow" else minf(1.0, 4.0 * delta))
	_camera.fov = lerpf(_camera.fov, fov, soon)
	# High up nothing is close, and what lies flat on the ground far below (a runway on the
	# grass) is told from it only by a depth that does not begin at the camera's nose.
	var aloft: bool = target.high_up() if target.has_method("high_up") else true if target.get("seen_from") else false
	var terrain: Node = get_tree().get_first_node_in_group("terrain")
	var long := _length
	if first or aloft or terrain == null:
		_wood.forget(terrain)
	else:
		var clear := _wood.under(long, tilt)
		var held := _spring.get_hit_length() if _spring.get_hit_length() < _spring.spring_length - 0.05 else clear.x
		_wood.update(terrain, global_position, global_position + global_basis * Vector3(0.0, -sin(clear.y), cos(clear.y)) * minf(held, clear.x), -sin(tilt) * long, delta, _cut)
		clear = _wood.under(long, tilt)
		_camera.h_offset += _wood.aside.dot(Vector2(global_basis.x.x, global_basis.x.z))
		long = clear.x + _wood.aside.dot(Vector2(global_basis.z.x, global_basis.z.z))
		tilt = clear.y
	if first or aloft:
		_room.forget()
	else:
		_room.update(target, get_global_position(), get_global_position() - get_global_basis().x * _right, get_global_basis() * Vector3(0.0, -sin(tilt), cos(tilt)), long, delta, _cut)
		_room.see_past(_camera)
	var seen := get_viewport().get_visible_rect().size
	var nearest := minf(NO_ROOM, PAST_SHOULDER * seen.y / (seen.x * tan(deg_to_rad(_camera.fov * 0.5))))
	_no_room = shown == &"follow" and not driving and not aloft and _room.room < nearest * (ROOM_AGAIN if _no_room else 1.0)
	_over = move_toward(_over, float(_no_room), INF if _cut or first else delta / GOES_UP)
	_cut = false
	# (Up first and then away: there is something behind you.)
	var up_there := smoothstep(0.0, 0.6, _over)
	_spring.rotation.x = lerpf(tilt, OVERHEAD, up_there)
	_camera.rotation.x = up_there * (clampf(DOWN_AT + (tilt + 0.35) * 0.3, -1.4, -1.05) - OVERHEAD)
	_spring.spring_length = lerpf(minf(long, _room.room), OVER_YOU, smoothstep(0.5, 1.0, _over))
	_camera.near = 0.5 if aloft and not first else 0.05


## In someone's head: the head itself is in the way, and gone while the camera is there.
func _look_out_of(who: Node) -> void:
	var body: Node3D = who.body() if who != null and who.has_method("body") else null
	if body == _head_of:
		return
	if is_instance_valid(_head_of):
		_head_of.headless = false
	_head_of = body
	if body:
		body.headless = true


## As far that way from `from` as nothing is in between.
func _beside(from: Vector3, aside: Vector3) -> Vector3:
	var far := aside + aside.normalized() * _spring.margin
	var query := PhysicsRayQueryParameters3D.create(from, from + far, _spring.collision_mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return from + aside
	return from + aside.normalized() * maxf(0.0, from.distance_to(hit["position"]) - _spring.margin)
