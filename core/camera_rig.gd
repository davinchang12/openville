extends Node3D
## The game's camera: it follows a target (the player or the vehicle being driven) in one of
## a few styles, and is never inside a wall: whatever lies between it and what it looks at
## brings it closer.

const Settings := preload("res://core/settings.gd")
const MOUSE_SENSITIVITY := 0.0035
## Where each style looks from: how far back, how far up and to the right of the target's
## feet the point is that it turns about (m), how wide it sees (degrees), and how closely it
## keeps to the target (a second's share). "driving" is the same behind a vehicle.
const STYLES := {
	&"follow": {"back": 5.0, "up": 1.5, "right": 0.0, "fov": 70.0, "hold": 14.0, "driving": {"back": 7.5, "up": 1.8}},
	&"aim": {"back": 1.6, "up": 1.55, "right": 0.5, "fov": 55.0, "hold": 30.0, "driving": {"back": 4.5, "up": 1.8}},
	&"first": {"back": 0.0, "up": 1.64, "right": 0.0, "fov": 78.0, "hold": 60.0, "driving": {"up": 1.2}},
	&"cinematic": {"back": 6.0, "up": 1.2, "right": 0.0, "fov": 45.0, "hold": 14.0, "driving": {}},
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

var target: Node3D
var far_distance := 350.0:
	set(value):
		far_distance = value
		if _camera:
			_camera.far = value
## How it looks at the target: one of STYLES.
var style := &"follow"
## How wide "aim" sees (degrees): a scope narrows it.
var aim_fov := 55.0
var yaw := 0.0
var pitch := -0.35
## The camera stays above this height (the world sets it just over the sea's surface, so
## looking up at a swimmer doesn't put the camera under water).
var min_height := -INF

var _spring: SpringArm3D
var _camera: Camera3D
var _mouse_idle := 10.0
var _right := 0.0
var _filming := 0.0  # seconds in "cinematic"


func _ready() -> void:
	add_to_group("camera_rig")
	_spring = SpringArm3D.new()
	_spring.collision_mask = 1  # Only buildings/ground push the camera in, not people or cars.
	_spring.margin = 0.2
	_spring.spring_length = 5.0
	add_child(_spring)
	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.far = far_distance
	_spring.add_child(_camera)
	_camera.make_current()


func snap_to_target() -> void:
	if target:
		global_position = target.global_position + Vector3.UP * 1.5


## Turns the camera (radians, at the player's own speed): the mouse, a finger or a pad's
## stick. (Narrowed by a sight, by as much less.)
func look(delta: Vector2) -> void:
	if style == &"aim":
		delta *= _camera.fov / STYLES[&"follow"]["fov"]
	turn(Settings.look(delta))


## Turns it by exactly this, whatever the player chose for their own hand: a weapon's kick.
func turn(delta: Vector2) -> void:
	yaw -= delta.x
	pitch = clampf(pitch - delta.y, -1.2, 0.35)
	_mouse_idle = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.screen_relative * MOUSE_SENSITIVITY)
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## A jolt (a crash): 0..1, fades out in about half a second.
func shake(strength: float) -> void:
	_shake = maxf(_shake, strength)


var _shake := 0.0


func _process(delta: float) -> void:
	if target == null:
		return
	if _camera:
		_shake = maxf(0.0, _shake - delta * 2.0)
		_camera.h_offset = randf_range(-1.0, 1.0) * _shake * 0.25
		_camera.v_offset = randf_range(-1.0, 1.0) * _shake * 0.25
	_mouse_idle += delta
	var driving := target.is_in_group("vehicle")
	var how: Dictionary = STYLES[style]
	if driving:
		how = how.merged(how["driving"], true)
	# While driving, swing back behind the vehicle when the mouse is left alone.
	if driving and _mouse_idle > 1.0:
		yaw = lerp_angle(yaw, target.global_rotation.y, 3.0 * delta)
	var turned := yaw
	var tipped := pitch
	var back: float = how["back"]
	if driving and style == &"follow":
		back = float(target.def.get("camera", back))  # (bigger than a car: further off)
	var fov: float = aim_fov if style == &"aim" else how["fov"]
	var soon := minf(1.0, 10.0 * delta)
	if style == &"cinematic":
		var shot: Dictionary = SHOTS[int(_filming / SHOT_SECONDS) % SHOTS.size()]
		turned = target.global_rotation.y + deg_to_rad(shot["turn"] + shot["drift"] * fmod(_filming, SHOT_SECONDS))
		tipped = -deg_to_rad(shot["down"])
		back = shot["back"]
		fov = shot["fov"]
		if _filming == 0.0 or fmod(_filming, SHOT_SECONDS) < delta:
			soon = 1.0  # (a cut, not a swing)
		_filming += delta
	else:
		_filming = 0.0
	rotation = Vector3(0, turned, 0)
	var focus_point := target.global_position + Vector3.UP * float(how["up"])
	if style == &"first":
		focus_point += Vector3.FORWARD.rotated(Vector3.UP, target.global_rotation.y if driving else yaw) * EYES
	_right = lerpf(_right, how["right"], soon)
	if _right > 0.01:
		focus_point = _beside(focus_point, global_basis.x * _right)
	global_position = global_position.lerp(focus_point, minf(1.0, float(how["hold"]) * delta))
	# Looking up swings the camera down behind the target: only as far as min_height.
	var lowest := asin(clampf((global_position.y - min_height) / maxf(_spring.spring_length, 0.1), -1.0, 1.0))
	_spring.rotation.x = minf(tipped, lowest)
	_spring.spring_length = lerpf(_spring.spring_length, back, soon if style != &"follow" else 4.0 * delta)
	_camera.fov = lerpf(_camera.fov, fov, soon)


## As far that way from `from` as nothing is in between.
func _beside(from: Vector3, aside: Vector3) -> Vector3:
	var far := aside + aside.normalized() * _spring.margin
	var query := PhysicsRayQueryParameters3D.create(from, from + far, _spring.collision_mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return from + aside
	return from + aside.normalized() * maxf(0.0, from.distance_to(hit["position"]) - _spring.margin)
