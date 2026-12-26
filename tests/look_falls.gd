extends RefCounted
## How somebody falls and gets up, as strips (tests/look.gd): one fall in twelve pictures, taken
## from the side as it goes on. Read each from left to right, the upper row first; the seconds since
## the blow are in MOMENTS. (Drawn on an older core/ too, to lay the two side by side.)

const PersonScript := preload("res://core/person.gd")
const Injury := preload("res://core/injury.gd")

const SIZE := Vector2i(300, 270)
## The pictures of a strip, in steps of 1/60 s since it began.
const MOMENTS := {
	"fall": [0, 5, 10, 15, 21, 28, 36, 46, 58, 74, 100, 140],
	"far": [0, 5, 10, 16, 22, 29, 36, 45, 57, 74, 105, 145],
	"drop": [0, 5, 10, 15, 20, 25, 31, 38, 47, 60, 80, 110],
	"reel": [0, 2, 4, 7, 10, 13, 16, 20, 24, 29, 35, 45],
	"rise": [0, 6, 12, 18, 24, 30, 36, 42, 48, 54, 62, 72],
}
const EDGE := 0.15


## Somebody for whom the ground is what is built here.
class Someone extends "res://core/person.gd":
	var ground: Callable

	func _footing(p: Vector3) -> float:
		return ground.call(p)

	func _ground_y(p: Vector3) -> float:
		return ground.call(p)


var _look: Node
var _at: Vector3
var _built: Array[Node3D] = []


func run(look: Node) -> void:
	_look = look
	_at = look.STUDIO + Vector3(-160, 60, -260)
	look._main.day_night.set_time(10.0)
	var size: Vector2i = look.get_tree().root.size
	look.get_tree().root.size = SIZE
	# From the side they are hit on, across the picture, and the way they face it.
	_floor([[-6.0, 24.0, 0.0]])
	await _hit("car_30", 30.0 / 3.6, PI, "fall")
	await _hit("car_30_behind", 30.0 / 3.6, -PI * 0.5, "fall")
	await _hit("car_60", 60.0 / 3.6, PI * 0.5, "far")
	await _shot_dead()
	await _punched("punch", 25.0)
	await _punched("knocked_out", 200.0)
	await _up("rise_back", PI * 0.5, true)
	await _up("rise_front", -PI * 0.5, false)
	await _off_a_bike()
	_clear()
	_floor([[-6.0, 0.75, EDGE], [0.75, 12.0, 0.0]])
	await _hit("kerb", 17.0 / 3.6, PI * 0.5, "fall")
	_clear()
	var steps: Array = [[-6.0, 0.6, 0.0]]
	for k in 9:
		steps.append([0.6 + k * 0.32, 0.92 + k * 0.32, -0.17 * (k + 1)])
	steps.append([3.48, 14.0, -1.7])
	_floor(steps)
	await _hit("steps", 21.0 / 3.6, PI * 0.5, "far")
	_clear()
	_slope(18.0)
	await _hit("slope", 22.0 / 3.6, PI, "fall")
	_clear()
	_floor([[-6.0, 1.3, 0.0], [1.3, 1.7, 2.6], [1.7, 9.0, 0.0]])
	await _hit("wall", 30.0 / 3.6, PI * 0.5, "fall")
	_clear()
	look.get_tree().root.size = size
	look._main.day_night.set_time(16.0)


# --- What they fall on --------------------------------------------------------------------------

## Slabs from x to x at a height, each a metre of one colour and a metre of another.
func _floor(slabs: Array) -> void:
	for one: Array in slabs:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var solid := BoxShape3D.new()
		solid.size = Vector3(one[1] - one[0], 3.0, 8.0)
		shape.shape = solid
		body.add_child(shape)
		var x: float = one[0]
		while x < one[1] - 0.001:
			var to := minf(floorf(x + 1.001), one[1])
			_tile(body, Vector3((x + to) * 0.5 - (one[0] + one[1]) * 0.5, 0, 0), Vector3(to - x, 3.0, 8.0), posmod(floori(x + 0.001), 2) == 0)
			x = to
		_look._main.add_child(body)
		body.global_position = _at + Vector3((one[0] + one[1]) * 0.5, float(one[2]) - 1.5, 0.0)
		_built.append(body)


func _slope(degrees: float) -> void:
	_floor([[-8.0, 14.0, 0.0]])
	_built[0].rotation.z = -deg_to_rad(degrees)
	_built[0].global_position = _at + Basis(Vector3.BACK, -deg_to_rad(degrees)) * Vector3(3.0, -1.5, 0.0)


func _tile(on: Node3D, at: Vector3, size: Vector3, light: bool) -> void:
	var tile := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	tile.mesh = box
	tile.material_override = Content.material("sidewalk" if light else "wall_sand", "concrete")
	tile.position = at
	on.add_child(tile)


func _clear() -> void:
	for one in _built:
		one.free()
	_built.clear()


func _ground(p: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 0.6, p.z), Vector3(p.x, p.y - 4.0, p.z), 1)
	var hit: Dictionary = _look._main.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit["position"].y if hit else p.y


# --- Who falls ------------------------------------------------------------------------------------

func _someone(faces: float, who := 7) -> Node3D:
	await _look._wait(3)
	var one := Someone.new()
	one.setup(&"pedestrian", _look._main.region.get("city", {}), Vector2i.ZERO, 0, 1, {"shirt": "red", "pants": "denim", "skin": "skin_tan", "who": who})
	one.ground = _ground
	one.fighter = false
	one.needed = true
	_look._main.npc_root.add_child(one)
	one.position = _at + Vector3(0, _ground(_at) - _at.y, 0)
	one.do({"way": [], "seconds": 100.0, "pose": "stand"})
	one.rotation.y = faces
	one._body.be_close(true)
	_watch(one)
	await _look._wait(20)
	return one


func _hit(shot_name: String, speed: float, faces: float, when: String) -> void:
	var one: Node3D = await _someone(faces)
	await _strip(shot_name, one, MOMENTS[when], func() -> void: one.struck(Vector3(speed, 0, 0), null))
	one.free()


func _shot_dead() -> void:
	var one: Node3D = await _someone(PI * 0.5)
	one.health = 20.0
	await _strip("shot", one, MOMENTS["drop"], func() -> void: one.struck_by_shot(&"torso", 40.0, _from(-8.0), _at + Vector3(-0.1, 1.3, 0.1)))
	one.free()


func _punched(shot_name: String, harm: float) -> void:
	var one: Node3D = await _someone(PI * 0.5)
	await _strip(shot_name, one, MOMENTS["reel" if harm < 100.0 else "drop"], func() -> void: one.take_hit(harm, _from(-1.0)))
	one.free()


## (Who did it: somebody over there.)
func _from(x: float) -> Node3D:
	var who := Node3D.new()
	_look._main.add_child(who)
	who.global_position = _at + Vector3(x, 0, 0)
	_built.append(who)
	return who


## Off the back or off the front: whoever comes to lie that way.
func _up(shot_name: String, faces: float, on_back: bool) -> void:
	for who in range(1, 16):
		var one: Node3D = await _someone(faces + (PI if who % 2 == 0 else 0.0), who)
		one.struck(Vector3(6.5, 0, 0), null)
		await _look._wait(60)
		for i in 300:
			if one._state_time < 1.12 and not one._airborne:
				break
			await _look._wait(1)
		var backwards: float = one._body._pelvis.global_basis.z.normalized().y
		if (backwards < -0.4 if on_back else backwards > 0.4) or who == 15:
			await _strip(shot_name, one, MOMENTS["rise"], func() -> void: pass)
			one.free()
			return
		one.free()


## You, off a motorbike that stops dead.
func _off_a_bike() -> void:
	var player: Node3D = _look._main.player
	var stood: Vector3 = player.global_position
	var bike: Node3D = _look._main.spawn_vehicle("base.motorbike", _at + Vector3(0, 0.05, 0), -PI * 0.5, "look:bike")
	await _look._wait(20)
	player.enter_vehicle(bike)
	_watch(player)
	await _look._wait(20)
	await _strip("motorbike", player, MOMENTS["far"], func() -> void:
		player.throw(Injury.pitch(Vector3(9.0, 0, 0))))
	bike.free()
	player.global_position = stood
	await _look._wait(10)


# --- The strip ------------------------------------------------------------------------------------

func _watch(who: Node3D) -> void:
	var camera: Camera3D = _look._camera
	var at := Vector3(who.global_position.x, who.global_position.y + 0.62, _at.z)
	camera.fov = 29.0
	camera.global_position = at + Vector3(-0.7, 1.0, 5.2)
	camera.look_at(at)
	camera.make_current()


func _strip(shot_name: String, who: Node3D, moments: Array, blow: Callable) -> void:
	if _look._only != "" and not ("falls_" + shot_name).begins_with(_look._only):
		return
	var strip := Image.create(SIZE.x * 6, SIZE.y * 2, false, Image.FORMAT_RGB8)
	var gone := 0
	blow.call()
	for k in moments.size():
		if moments[k] > gone:
			await _look._wait(moments[k] - gone)
			gone = moments[k]
		_watch(who)
		await _look._draws(1)
		gone += 1
		var picture: Image = _look.get_viewport().get_texture().get_image()
		picture.convert(Image.FORMAT_RGB8)
		strip.blit_rect(picture, Rect2i(Vector2i.ZERO, SIZE), Vector2i(k % 6 * SIZE.x, k / 6 * SIZE.y))
	strip.save_png("%s/falls_%s.png" % [_look._out, shot_name])
	_look._pictures += 1
	print("TOOK falls_%s" % shot_name)
