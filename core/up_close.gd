extends Node
## Who is drawn as somebody close by (core/body_mesh.gd): you, and the few nearest to the
## camera. The finer body of whoever comes up is made a piece at a time, in turn with all else
## that is made while the game goes on, before they are near enough for it to be missed.
## On a phone one vehicle, the nearest, is drawn with all there is to it.
## People here also have eyes for each other: now and then one looks at whoever is near.

const Model := preload("res://core/model.gd")
const Screen := preload("res://core/screen.gd")

## Up to so far from the camera (m, for a camera as wide as WIDE degrees; through a longer lens
## further), and until so much further once they are.
const UP_TO := 5.5
const UP_TO_HIGH := 8.5
const UNTIL := 1.18
const WIDE := 70.0
## A vehicle whose middle is nearer than this (m) may be in the picture though that is behind it.
const NEXT_TO := 4.0
## So many of them at once, and on a graphics card for games.
const MANY := 2
const MANY_HIGH := 14
## Looked round so often (s), and so often somebody has a look at somebody (s).
const EVERY := 0.2
const GLANCES := 0.7
const GLANCE := 6.0  # (m from one to the other)

var _world: Node
var _wait := 0.0
var _glance := 0.0
var _coming: Array[Node3D] = []
var _here: Array[Node3D] = []  # (drawn so now)
var _dice := RandomNumberGenerator.new()
var _plain := RenderingServer.get_current_rendering_method() == "gl_compatibility"
var _many := MANY if _plain else MANY_HIGH
var _up_to := UP_TO if _plain else UP_TO_HIGH


func setup(world: Node) -> void:
	_world = world
	_dice.seed = 5


func _process(delta: float) -> void:
	_wait -= delta
	_glance -= delta
	if _wait <= 0.0:
		_wait = EVERY
		_look_round()
		if _plain:
			pick_vehicle()
	while not _coming.is_empty() and not _may_come(_coming[0]):
		_coming.pop_front()
	if not _coming.is_empty() and Screen.my_turn():
		if _coming[0].come_closer():
			_coming.pop_front()
	for i in _here.size():
		if _may_come(_here[i]):
			_here[i].breathe(delta)


## All of that now, for a picture.
func settle() -> void:
	_look_round()
	for one in _coming:
		one.be_close(true)


## The nearest vehicle in the picture has what is only seen close by, no other does. (On a card
## for games all have it that are near enough: the engine sees to that.)
func pick_vehicle() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var ahead := -camera.global_basis.z
	var nearest: Model = null
	var least := INF
	var all := get_tree().get_nodes_in_group(Model.FINER)
	for one: Model in all:
		var to := one.global_position + Vector3.UP * 0.7 - eye
		var far := to.length()
		if not one.is_visible_in_tree() or (far > NEXT_TO and to.dot(ahead) < 0.0):
			continue
		# (Whichever has it already keeps it before one that is as near.)
		far = maxf(far - (one.get_meta("aabb") as AABB).size.z * 0.5, 0.0) * (0.8 if one.is_close() else 1.0)
		if far < least:
			least = far
			nearest = one
	for one: Model in all:
		one.be_close(one == nearest)


## (Freed since we looked round, perhaps.)
func _may_come(one: Variant) -> bool:
	return is_instance_valid(one) and (one as Node3D).is_inside_tree()


func _look_round() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var ahead := -camera.global_basis.z
	var lens := tan(deg_to_rad(camera.fov) * 0.5) / tan(deg_to_rad(WIDE) * 0.5)
	var you: Node3D = _world.player.body()
	var near: Array = []
	for one: Node3D in get_tree().get_nodes_in_group(&"bodies"):
		if one == you:
			one.be_close(true)
			continue
		var to := one.global_position + Vector3.UP - eye
		var far := to.length()
		var most := _up_to * (UNTIL if one.is_close() else 1.0)
		if far * lens > most or not one.is_visible_in_tree() or (far > 3.0 and to.dot(ahead) < far * 0.35):
			one.be_close(false)
		else:
			# (Whoever is close already goes before one who is as near.)
			near.append([far * (0.85 if one.is_close() else 1.0), one])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_coming.clear()
	_here.clear()
	for i in near.size():
		var one: Node3D = near[i][1]
		if i >= _many:
			one.be_close(false)
		elif one.is_close():
			_here.append(one)
		else:
			_coming.append(one)
	if _glance <= 0.0 and not near.is_empty():
		_glance = GLANCES * _dice.randf_range(0.6, 1.6)
		_have_a_look(near[_dice.randi() % mini(near.size(), _many)][1], near, you)


## Somebody with nothing on their mind looks at whoever is about, you among them.
func _have_a_look(one: Node3D, near: Array, you: Node3D) -> void:
	if one.feeling != "" or not one.idles():
		return
	var other: Node3D = you if _dice.randf() < 0.5 else near[_dice.randi() % near.size()][1]
	if other != one and other.global_position.distance_to(one.global_position) < GLANCE:
		one.watch(other, _dice.randf_range(1.0, 2.6))
