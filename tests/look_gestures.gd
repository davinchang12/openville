extends RefCounted
## How people stand, walk, talk and act, as strips (tests/look.gd): moments of the same people, one
## after another, on one sheet. Read a sheet from the top down where each row is a moment of a row of
## people (`gest_stand`, `gest_street`), and from left to right where each row is a person
## (`gest_walk`) or a group (`gest_talk`, `gest_scene`). (Drawn on an older core/ too, to lay the two
## one over the other.)

const Humanoid := preload("res://core/humanoid.gd")
const PersonScript := preload("res://core/person.gd")
const Strangers := preload("res://core/strangers.gd")
const HandProps := preload("res://core/hand_props.gd")
const Screen := preload("res://core/screen.gd")
const Likeness := preload("res://tests/look_likeness.gd")

const STEP := 1.0 / 60.0
## (Any pavement will do: they are asked not to go anywhere.)
const PAVEMENT := Vector3(59.65, 0.15, 82.0)

var _look: Node
var _main: Node
var _middle: Vector3
var _floor: MeshInstance3D


func run(look: Node) -> void:
	_look = look
	_main = look._main
	if look._only != "" and not look._only.begins_with("gest"):
		return
	_middle = look.STUDIO + Vector3(-60, 60, -520)
	_floor = MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(90, 0.2, 90)
	_floor.mesh = slab
	_floor.material_override = Content.material("sidewalk", "concrete")
	_main.add_child(_floor)
	_floor.global_position = _middle - Vector3(0, 0.1, 0)
	_main.day_night.set_time(10.0)
	var size: Vector2i = look.get_tree().root.size
	# (On a sparing device a body moves once a picture, however often it is asked.)
	var spares: bool = Screen.sparing
	Screen.sparing = false
	await _stand()
	await _shift()
	await _walk()
	await _feet()
	await _talk()
	await _scene()
	await _moods()
	Screen.sparing = spares
	await _street()
	look.get_tree().root.size = size
	_floor.free()
	_main.day_night.set_time(16.0)


func _person(how: Array, at: Vector3, turned: float, close: bool) -> Node3D:
	var body := Humanoid.new()
	body.configure(how[0], how[1], how[2], how[3])
	body.build = how[4]
	_main.add_child(body)
	body.global_position = at
	body.rotation.y = turned
	for step in 20:
		body.animate(0.0, STEP)
	body.be_close(close)
	return body


## `moments` pictures of the same place, `apart` seconds from one to the next, on one sheet of so many
## to a row. `goes(delta)` is asked of them at every step in between.
func _strip(shot_name: String, cell: Vector2i, moments: int, in_a_row: int, apart: float, from: Vector3, at: Vector3, fov: float, goes: Callable) -> void:
	var view: Viewport = _look.get_viewport()
	_look.get_tree().root.size = cell
	var camera: Camera3D = _look._camera
	camera.fov = fov
	camera.global_position = from
	camera.look_at(at)
	camera.make_current()
	var sheet: Image = null
	for k in moments:
		if k > 0:
			await _go_on(roundi(apart / STEP), goes)
		await _look._draws(2 if k > 0 else 5)
		var picture: Image = view.get_texture().get_image()
		if sheet == null:
			sheet = Image.create_empty(cell.x * in_a_row, cell.y * ceili(float(moments) / in_a_row), false, picture.get_format())
		sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, cell), Vector2i(k % in_a_row * cell.x, k / in_a_row * cell.y))
	_look._print_cost(shot_name)
	sheet.save_png("%s/%s.png" % [_look._out, shot_name])
	_look._pictures += 1


## So many steps, a picture's time each, with nothing drawn. (On the high tier with nothing in it: see
## `_wait` in look.gd.)
func _go_on(steps: int, goes: Callable) -> void:
	_look.get_viewport().disable_3d = Materials.high_quality
	RenderingServer.render_loop_enabled = Materials.high_quality
	for i in steps:
		goes.call(STEP)
		await _look.get_tree().process_frame
	RenderingServer.render_loop_enabled = false
	_look.get_viewport().disable_3d = false


func _clear(made: Array) -> void:
	for one: Node in made:
		one.free()


## Eight who stand about, every 2.5 s of 15.
func _stand() -> void:
	var made: Array[Node3D] = []
	for i in 8:
		made.append(_person(Likeness.PEOPLE[i], _middle + Vector3((i - 3.5) * 0.86, 0, 0), PI + [0.3, -0.2, 0.0, 0.4][i % 4], true))
	await _strip("gest_stand", Vector2i(1120, 300), 7, 1, 2.5, _middle + Vector3(0, 1.25, 7.0), _middle + Vector3(0, 0.90, 0), 15.5,
		func(delta: float) -> void:
			for body in made:
				body.animate(0.0, delta))
	_clear(made)


## One of them close by, who shifts to another way of standing, in every one of 48 pictures.
func _shift() -> void:
	var body := _person(Likeness.PEOPLE[3], _middle, PI - 0.3, true)
	body.set("_stands_for", 0.1)
	await _strip("gest_shift", Vector2i(130, 270), 48, 12, STEP, _middle + Vector3(0, 1.25, 5.0), _middle + Vector3(0, 0.90, 0), 22.0,
		func(delta: float) -> void: body.animate(0.0, delta))
	body.free()


## One who sets off, stops and turns round, from the side, every tenth of a second: the camera stays, so
## that what a foot does on the ground shows.
func _feet() -> void:
	var whose: Node3D = Node3D.new()
	_main.add_child(whose)
	whose.global_position = _middle + Vector3(-0.9, 0, 0)
	whose.rotation.y = -PI * 0.5
	var body := Humanoid.new()
	body.configure("red", "denim", "skin", false)
	body.comes_round = true
	whose.add_child(body)
	body.set("_stands_for", INF)
	for step in 40:
		body.animate(0.0, STEP)
	body.be_close(true)
	var person := PersonScript.new()
	person.speed = 1.35
	var now := {"room": 1.7, "still": 0.0}
	await _strip("gest_feet", Vector2i(300, 240), 36, 6, 0.1, _middle + Vector3(0.1, 0.75, 5.2), _middle + Vector3(0.1, 0.62, 0), 25.0,
		func(delta: float) -> void:
			var pace := 0.0
			if now["room"] > 0.02:
				pace = person._eased(1.35, now["room"], delta)
				now["room"] -= pace * delta
			else:
				now["still"] += delta
				if now["still"] > 0.8 and whose.rotation.y < 0.0:
					whose.rotation.y = PI * 0.25
			whose.position.x += pace * delta
			body.animate(pace, delta))
	person.free()
	whose.free()


## Five who walk, from the side, a tenth of a second apart: one of no kind, an old man, a heavy one, a
## woman, and one with a bag in his hand.
func _walk() -> void:
	var made: Array[Node3D] = []
	var whose := [Likeness.PEOPLE[0], Likeness.PEOPLE[4], Likeness.MORE[0], Likeness.PEOPLE[1], Likeness.MORE[7]]
	var paces := [1.35, 0.95, 1.2, 1.4, 1.35]
	var above := 2.1
	for i in 5:
		var slab := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(2, 0.03, 1.2)
		slab.mesh = box
		slab.material_override = Content.material("sidewalk", "concrete")
		var body := _person(whose[i], _middle + Vector3(0, 40 + above * (4 - i), 0), -PI * 0.5, true)
		body.add_child(slab)
		slab.position.y = -0.015
		if i == 4:
			HandProps.give(body, "bag")
		for step in 90:
			body.animate(paces[i], STEP)
		made.append(body)
	var at := _middle + Vector3(0, 40 + above * 2 + 0.92, 0)
	await _strip("gest_walk", Vector2i(150, 1100), 11, 11, 0.1, at + Vector3(0, 0, 40), at, 15.0,
		func(delta: float) -> void:
			for i in 5:
				made[i].animate(paces[i], delta))
	_clear(made)


## Two and three who talk on a corner (core/scenarios.gd), every 0.8 s, two rows of a group.
func _talk() -> void:
	var dice := RandomNumberGenerator.new()
	for many: int in [2, 3]:
		dice.seed = 7 * many
		var who: Array = []
		for i in many:
			var how: Array = Likeness.PEOPLE[[2, 1, 5][i]]
			who.append(Strangers.make(_main, _main, dice, _middle, &"pedestrian", {"shirt": how[0], "pants": how[1], "skin": how[2], "hijab": how[3], "build": how[4]}))
		for i in many:
			var turn := TAU * i / many + (PI * 0.5 if many == 2 else PI)
			var out := Vector3(sin(turn), 0, cos(turn)) * (0.42 + 0.09 * many)
			who[i].do({"pose": "talk", "company": who, "face": atan2(out.x, out.z), "seconds": 60.0})
			who[i].needed = true
			who[i].position = _middle + out
			who[i].set_process(false)
			who[i]._body.be_close(true)
		var goes := func(delta: float) -> void:
			for one: Node3D in who:
				one._work(delta)
		for i in 60:
			goes.call(STEP)
		await _strip("gest_talk_%d" % many, Vector2i(250, 300), 14, 7, 0.8, _middle + Vector3(0, 1.35, 4.6), _middle + Vector3(0, 0.98, 0), 25.0, goes)
		_clear(who)


## Two of a scene who have lines in turn, as core/mission_run.gd has them say them.
func _scene() -> void:
	var made: Array[Node3D] = [
		_person(Likeness.PEOPLE[0], _middle + Vector3(-0.42, 0, 0), PI * 1.5 + 0.35, true),
		_person(Likeness.PEOPLE[1], _middle + Vector3(0.42, 0, 0), PI * 0.5 - 0.35, true)]
	var turn := {"left": 0.0, "whose": 1}
	var goes := func(delta: float) -> void:
		turn["left"] -= delta
		if turn["left"] <= 0.0:
			turn["left"] = 3.2
			turn["whose"] = 1 - int(turn["whose"])
			var speaks: Node3D = made[turn["whose"]]
			var hears: Node3D = made[1 - int(turn["whose"])]
			hears.watch(speaks, 4.2)
			speaks.speak(3.2, hears)
		for body in made:
			body.animate(0.0, delta)
	await _strip("gest_scene", Vector2i(300, 300), 12, 6, 0.6, _middle + Vector3(0, 1.45, 3.4), _middle + Vector3(0, 1.22, 0), 26.0, goes)
	await _strip("gest_scene_near", Vector2i(230, 230), 14, 7, 0.4, _middle + Vector3(0.15, 1.62, 1.25), _middle + Vector3(-0.42, 1.60, 0), 17.0, goes)
	_clear(made)


## The faces of four, one row for each thing they can feel, as they come to feel it.
func _moods() -> void:
	var made: Array[Node3D] = []
	for i in 4:
		made.append(_person(Likeness.PEOPLE[[0, 1, 4, 7][i]], _middle + Vector3((i - 1.5) * 0.36, 0, 0), PI, true))
	var kinds: Array = Humanoid.MOODS.keys()
	var at := {"k": 0}
	var goes := func(delta: float) -> void:
		for body in made:
			body.animate(0.0, delta)
			if body.feeling != kinds[at["k"]]:
				body.show_mood(kinds[at["k"]])
	for k in kinds.size():
		at["k"] = k
		await _go_on(60, goes)
		await _strip("gest_mood_" + String(kinds[k]), Vector2i(900, 260), 1, 1, 0.1, _middle + Vector3(0, 1.62, 2.6), _middle + Vector3(0, 1.60, 0), 10.0, goes)
	_clear(made)


## A pavement at two in the afternoon with ten who do what people of a street do, every half a second of
## four: three who talk, one who waits for a bus, one at a wall, one on the phone, and four who walk, two of
## them towards each other.
func _street() -> void:
	_main.day_night.set_time(14.0)
	await _look._go(Vector3(66, 0, 66))
	await _look._wait(300)
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var who: Array = []
	for i in 10:
		var how: Array = Likeness.PEOPLE[i % 8] if i < 8 else Likeness.MORE[i - 8]
		var one: Node3D = Strangers.make(_main, _main, dice, PAVEMENT, &"pedestrian", {"shirt": how[0], "pants": how[1], "skin": how[2], "hijab": how[3], "build": how[4]})
		one.needed = true
		who.append(one)
	for i in 3:
		var turn := TAU * i / 3.0 + PI
		var out := Vector3(sin(turn), 0, cos(turn)) * 0.69
		who[i].position = PAVEMENT + Vector3(0.7, 0, 0) + out
		who[i].do({"pose": "talk", "company": who.slice(0, 3), "face": atan2(out.x, out.z), "seconds": 90.0})
	who[3].position = PAVEMENT + Vector3(1.3, 0, 3.0)
	who[3].do({"pose": "stand", "face": -PI * 0.5, "seconds": 90.0, "scenario": {"acts": ["watch", "looks_left"]}})
	who[4].position = PAVEMENT + Vector3(1.4, 0, -3.0)
	who[4].do({"pose": "stand", "face": PI * 0.8, "seconds": 90.0})
	who[5].position = PAVEMENT + Vector3(-0.9, 0, 2.2)
	who[5].do({"pose": "phone", "face": PI * 0.9, "seconds": 90.0})
	for i in 4:
		var there := 7.0 if i % 2 else -7.0
		var beside: float = [-0.2, -0.15, -0.9, -1.0][i]
		who[6 + i].position = PAVEMENT + Vector3(beside, 0, there + (i / 2) * 2.0)
		who[6 + i].do({"way": [PAVEMENT + Vector3(beside, 0, -there * 3.0)], "pace": 1.2 + 0.1 * i, "seconds": 90.0, "carry": "bag" if i == 2 else ""})
	var from := PAVEMENT + Vector3(0.2, 1.65, 8.6)
	_look._settle(from)
	_look._camera.global_position = from
	_look._camera.look_at(PAVEMENT + Vector3(0.1, 0.95, 0))
	await _look._wait(100)
	await _strip("gest_street", Vector2i(640, 400), 8, 2, 0.5, from, PAVEMENT + Vector3(0.1, 0.95, 0), 42.0, func(_delta: float) -> void: pass)
	_clear(who)
