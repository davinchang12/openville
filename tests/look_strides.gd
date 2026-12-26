extends RefCounted
## How people move, as strips (tests/look.gd): the same person twelve times, a twelfth of a stride
## apart walking, jogging and running, and a tenth of a second or so apart turning round where
## they stand, setting off and stopping; from the side and from the front. Read each from left to
## right, the upper row first. (Drawn on an older core/ too, to lay the two side by side.)

const Humanoid := preload("res://core/humanoid.gd")
const Motion := preload("res://core/body_motion.gd")
const Screen := preload("res://core/screen.gd")
const PersonScript := preload("res://core/person.gd")

const STEP := 1.0 / 60.0
const MOMENTS := 12
const APART := 1.5
const ABOVE := 2.25
const PACES := {"walk": 1.4, "jog": 2.8, "run": 5.5}
const WALKS := 1.35
## Facing right in the picture, and out of it.
const VIEWS := {"side": -PI * 0.5, "front": PI}

var _look: Node
var _middle: Vector3


func run(look: Node) -> void:
	_look = look
	_middle = look.STUDIO + Vector3(-90, 60, -260)
	look._main.day_night.set_time(10.0)
	var up_close: Node = look._main.systems.get("up_close")
	if up_close:
		up_close.set_process(false)
	# (On a sparing device a body moves once a picture, however often it is asked.)
	var spares: bool = Screen.sparing
	Screen.sparing = false
	var floors: Array[Node3D] = []
	for row in 2:
		var slab := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(12, 0.05, 1.6)
		slab.mesh = box
		slab.material_override = Content.material("sidewalk", "concrete")
		look._main.add_child(slab)
		slab.global_position = _middle + Vector3(0, ABOVE * (1 - row) - 0.025, 0)
		floors.append(slab)
	for view: String in VIEWS:
		for pace: String in PACES:
			await _strip("%s_%s" % [pace, view], VIEWS[view], _stride.bind(PACES[pace]))
		await _strip("turn_" + view, VIEWS[view], _turn)
		await _strip("start_" + view, VIEWS[view], _start)
		await _strip("stop_" + view, VIEWS[view], _stop)
	Screen.sparing = spares
	for slab in floors:
		slab.queue_free()
	if up_close:
		up_close.set_process(true)
	look._main.day_night.set_time(16.0)


## `moved` has a body do what it does up to the k-th moment.
func _strip(shot_name: String, yaw: float, moved: Callable) -> void:
	var at := _middle + Vector3(0, ABOVE * 0.5 + 0.92, 0)
	_look._camera.global_position = at + Vector3(0, 0.6, 24.0)  # (far from it they move every other picture)
	_look._camera.make_current()
	var made: Array[Node3D] = []
	for k in MOMENTS:
		var whose := Node3D.new()
		_look._main.add_child(whose)
		whose.global_position = _middle + Vector3((k % 6 - 2.5) * APART, ABOVE * (1 - k / 6), 0)
		whose.rotation.y = yaw
		var body: Node3D = Humanoid.new()
		body.configure("red", "wall_sand", "skin_tan", false)
		if "comes_round" in body:
			body.comes_round = true
		whose.add_child(body)
		body._manner = Motion.ANYHOW
		body.be_close(true)
		moved.call(whose, body, k)
		made.append(whose)
	await _look._shot("strides_" + shot_name, at + Vector3(0, 0.6, 24.0), at, 11.5)
	for one in made:
		one.free()


func _stride(_whose: Node3D, body: Node3D, k: int, pace: float) -> void:
	body._phase = 0.0
	for i in 90:
		body.animate(pace, STEP)
	body._phase = float(k) / MOMENTS
	body.animate(pace, 0.0001)


## Round to the other side, seven hundredths of a second apart, the first of them before it.
func _turn(whose: Node3D, body: Node3D, k: int) -> void:
	for i in 30:
		body.animate(0.0, STEP)
	if k > 0:
		whose.rotation.y += PI * 0.9
	for i in k * 4:
		body.animate(0.0, STEP)


## A tenth of a second apart.
func _start(_whose: Node3D, body: Node3D, k: int) -> void:
	var person: Node3D = PersonScript.new()
	for i in 30:
		body.animate(0.0, STEP)
	for i in k * 6:
		body.animate(_eased(person, INF), STEP)
	person.free()


## The last metre to where they stay, an eighth of a second apart.
func _stop(_whose: Node3D, body: Node3D, k: int) -> void:
	var person: Node3D = PersonScript.new()
	for i in 90:
		body.animate(_eased(person, INF), STEP)
	body._phase = 0.1
	var room := 1.0
	for i in k * 8:
		var pace := _eased(person, room) if room > 0.03 else 0.0
		body.animate(pace, STEP)
		room = maxf(0.0, room - pace * STEP)
	person.free()


func _eased(person: Node3D, room: float) -> float:
	return person._eased(WALKS, room, STEP) if person.has_method("_eased") else WALKS
