extends Node3D
## A staged scene: the camera on its marks, everyone on theirs, and what they say. A scene
## is data ("scenes" in a mission's file, see docs/missions.md): shots one after another,
## all measured in the frame of one place ("at"), [right, up, out] in metres.
##
##   from, look       where the camera stands and what it looks at; "to", "look_to" where
##                    it has moved to by the end of the shot
##   seconds, fov     at least so long, and longer while somebody is still talking
##   lines            what is said ({who: {en, id}})
##   marks            {who: {"at": [right, up, out], "turn": degrees, "pose": ..., "walk": [...]}}
##                    ("you" is you)
##
## The interact or jump key, a click or a tap ends it: everyone is then where its last marks
## have them. You cannot move while it lasts and nothing can happen to you.

const Places := preload("res://core/places.gd")
const Trunks := preload("res://core/trunks.gd")

## How high each black bar is, as a share of the screen.
const BARS := 0.125
## Nobody means to skip a scene in its first moment.
const SKIP_AFTER := 0.6
const WALK := 1.7
## Half of the longest car, and some (m).
const CARS_WITHIN := 7.0
const ROOM := 0.3

var over := false
var run: Node
var def: Dictionary = {}

var _frame := Transform3D()
var _camera: Camera3D
var _shot := -1
var _time := 0.0
var _whole := 0.0
var _hidden: Array[Control] = []
var _bars: CanvasLayer
var _walks := {}  # who -> [Node3D, to]
var _your_pose := "stand"
var _your_walk := Vector3.INF
var _unseen: Array[Node3D] = []  # cars that were in the way, not drawn until it is over


func setup(p_run: Node, p_def: Dictionary) -> void:
	run = p_run
	def = p_def
	name = "Scene"


func _ready() -> void:
	_frame = Places.find(run.world, def["at"], run)
	if not Places.known(_frame):
		over = true
		return
	var world: Node = run.world
	if world.terrain:
		world.terrain.build_near_now(_frame.origin)
	if world.phone.visible:
		world.phone.toggle()
	world.phone.camera.close()  # (a picture may be what the scene follows on)
	if world.player.vehicle:
		world.player.exit_vehicle()
	world.player.movers.push_front(self)
	_camera = Camera3D.new()
	_camera.far = world.camera_rig.far_distance
	add_child(_camera)
	_camera.make_current()
	_hidden = clear_screen(world.hud, [world.hud._subtitle, run.missions.card])
	_bars = _black_bars()
	add_child(_bars)
	_next_shot()


## Takes everything off the screen but `leave`: not seen, but as they were, so the HUD goes
## on showing and hiding them by itself. Gives back what to give to `bring_back`.
static func clear_screen(hud: Node, leave: Array) -> Array[Control]:
	var gone: Array[Control] = []
	for child: Control in hud._root.get_children():
		if not leave.has(child):
			child.visibility_layer = 0
			gone.append(child)
	return gone


static func bring_back(gone: Array[Control]) -> void:
	for child in gone:
		if is_instance_valid(child):
			child.visibility_layer = 1
	gone.clear()


func _black_bars() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 0  # (under the subtitles)
	for foot in 2:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		bar.anchor_top = foot * (1.0 - BARS)
		bar.anchor_bottom = BARS if foot == 0 else 1.0
		layer.add_child(bar)
	return layer


## A point of the scene's own [right, up, out] in the world.
func _at(point: Array) -> Vector3:
	return _frame * Vector3(float(point[0]), float(point[1]), -float(point[2]))


func _next_shot() -> void:
	_shot += 1
	if _shot >= def["shots"].size():
		over = true
		return
	var shot: Dictionary = def["shots"][_shot]
	_time = 0.0
	_whole = float(shot.get("seconds", 3.0))
	_camera.fov = float(shot.get("fov", 45.0))
	_take_marks(shot.get("marks", {}))
	run.speak(shot.get("lines", []))
	_aim()


func _take_marks(marks: Dictionary, at_once := false) -> void:
	for who: String in marks:
		var mark: Dictionary = marks[who]
		var ends_at: Array = mark.get("walk", mark.get("at", []))
		var yaw := _frame.basis.get_euler().y + deg_to_rad(float(mark.get("turn", 0.0)))
		var pose: String = mark.get("pose", "stand")
		if who == "you":
			_your_mark(mark, ends_at, yaw, pose, at_once)
			continue
		var one: Node3D = run.person(who)
		if one == null or one.down():
			continue
		one.stand()
		if mark.has("at") or at_once:
			one.global_position = _at(ends_at if at_once else mark["at"])
			one.rotation.y = yaw
		one.idle_pose = pose
		one._rest()
		if mark.has("walk") and not at_once:
			one.walk_to(_at(mark["walk"]))


func _your_mark(mark: Dictionary, ends_at: Array, yaw: float, pose: String, at_once: bool) -> void:
	var player: Node3D = run.world.player
	_your_walk = Vector3.INF
	if mark.has("at") or (at_once and not ends_at.is_empty()):
		player.global_position = _at(ends_at if at_once else mark["at"])
		player.velocity = Vector3.ZERO
		player.set_facing(yaw)
	if mark.has("walk") and not at_once:
		_your_walk = _at(mark["walk"])
	_your_pose = pose
	player._model.set_pose(pose if player._model.has_pose(pose) and not at_once else "stand")


## While it lasts your body is the scene's (player.gd `movers`).
func move_player(player: CharacterBody3D, delta: float) -> bool:
	var pace := 0.0
	if _your_walk != Vector3.INF:
		var step := _your_walk - player.global_position
		step.y = 0.0
		if step.length() > 0.05:
			pace = WALK
			player.global_position += step.normalized() * minf(WALK * delta, step.length())
			player.set_facing(lerp_angle(player.facing(), atan2(-step.x, -step.z), minf(1.0, 8.0 * delta)))
	player._model.animate(pace, delta)
	player.focus = null
	return true


func _process(delta: float) -> void:
	if over or _camera == null:
		return
	_time += delta
	if _time >= _whole and not run.speaking():
		_next_shot()
	if not over:
		_aim()


## The camera where the shot has it by now, short of whatever wall would be in its way.
func _aim() -> void:
	var shot: Dictionary = def["shots"][_shot]
	var share := smoothstep(0.0, 1.0, clampf(_time / maxf(_whole, 0.1), 0.0, 1.0))
	var from := _at(shot["from"]).lerp(_at(shot.get("to", shot["from"])), share)
	var look := _at(shot["look"]).lerp(_at(shot.get("look_to", shot["look"])), share)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(look, from, 1 | Trunks.LAYER))
	if not hit.is_empty() and look.distance_to(hit["position"]) > 1.0:
		from = hit["position"] + (look - from).normalized() * 0.3
	_clear_the_view(from, look)
	_camera.look_at_from_position(from, look)


## The camera often stands on the road, and the traffic does not know: a car round it, or between
## it and what it looks at, is not drawn. (One that is looked at is.)
func _clear_the_view(from: Vector3, look: Vector3) -> void:
	for group: StringName in [&"vehicle", &"on_wheels"]:
		for car: Variant in Nearby.along(group, from, look, CARS_WITHIN):
			if not is_instance_valid(car) or not car.visible:
				continue
			var into: Transform3D = car.global_transform.affine_inverse()
			var box: AABB = car.hull.grow(ROOM)
			if not box.has_point(into * look) and (box.has_point(into * from) or box.intersects_segment(into * from, into * look) != null):
				car.visible = false
				_unseen.append(car)


func _input(event: InputEvent) -> void:
	if over or event.is_action("menu"):
		return
	var press: bool = event.is_action_pressed("interact") or event.is_action_pressed("jump") or event.is_action_pressed("ui_accept") \
			or (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed)
	if press and _shot * 10.0 + _time > SKIP_AFTER:
		skip()
	if not event is InputEventMouseMotion:
		get_viewport().set_input_as_handled()


## On to its end: everyone where they would have been, nothing more said.
func skip() -> void:
	run._lines.clear()
	run.hurry_line()
	for k in range(maxi(_shot, 0), def["shots"].size()):
		_take_marks(def["shots"][k].get("marks", {}), true)
	over = true


## The world as it was: your body, the camera and what is on the screen.
func close() -> void:
	if _camera == null:
		return
	for car: Variant in _unseen:
		if is_instance_valid(car):
			car.visible = true
	_unseen.clear()
	var world: Node = run.world
	world.player.movers.erase(self)
	world.player._model.set_pose("stand")
	world.camera_rig._camera.make_current()
	world.camera_rig.yaw = world.player.facing()
	world.camera_rig.snap_to_target()
	bring_back(_hidden)
	_camera.queue_free()
	_camera = null
	_bars.queue_free()
