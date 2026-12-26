extends RefCounted
## The pictures of people as a player meets them (tests/look.gd): the same crowd in a row from
## the front, the side and behind, walking, on a pavement, on the sand, at a wheel and aiming.
## (Faces close by and hands are look_faces.gd's.)

const Humanoid := preload("res://core/humanoid.gd")
const InHand := preload("res://core/weapon_in_hand.gd")
const HandProps := preload("res://core/hand_props.gd")

## [shirt, pants, skin, in a headscarf, what else is said of them].
const CROWD := [
	["red", "denim", "skin_light", false, {}], ["wall_mint", "wall_sand", "skin_tan", false, {}], ["mustard", "denim", "skin_medium", true, {}], ["white", "navy", "skin_tan", false, {}],
	["wall_sky", "denim", "skin_dark", false, {}], ["dark", "dark", "skin_light", false, {}], ["green", "denim", "skin_tan", false, {}],
	["blue", "wall_sand", "skin_medium", false, {}], ["yellow", "dark", "skin_dark", false, {}], ["brick", "denim", "skin_light", false, {}], ["wall_pink", "white", "skin", false, {}],
	["teal_dark", "dark", "skin_dark", true, {}], ["orange", "navy", "skin", false, {}], ["navy", "denim", "skin_medium", false, {}],
]

var _look: Node
var _main: Node
var _middle: Vector3


func run(look: Node) -> void:
	_look = look
	_main = look._main
	if look._only != "" and not look._only.begins_with("folk"):
		return
	_middle = look.STUDIO + Vector3(60, 60, -260)
	var floor_mesh := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(60, 0.2, 60)
	floor_mesh.mesh = slab
	floor_mesh.material_override = Content.material("sidewalk", "concrete")
	_main.add_child(floor_mesh)
	floor_mesh.global_position = _middle - Vector3(0, 0.1, 0)
	_main.day_night.set_time(10.0)
	# (Who has the fine body is said here.)
	var up_close: Node = _main.systems.get("up_close")
	if up_close:
		up_close.set_process(false)
	await _rows()
	await _named()
	await _walking()
	await _armed()
	await _driving()
	floor_mesh.queue_free()
	await _on_the_pavement()
	await _on_the_sand()
	if up_close:
		up_close.set_process(true)
	_main.day_night.set_time(16.0)


func _person(which: int, at: Vector3, turned := PI, more := {}) -> Node3D:
	var body := Humanoid.new()
	var how: Array = CROWD[which % CROWD.size()]
	body.configure(how[0], how[1], how[2], how[3])
	for key: String in (how[4] as Dictionary).merged(more, true):
		if key in body:
			body.set(key, (how[4] as Dictionary).merged(more, true)[key])
	_main.add_child(body)
	body.global_position = at
	body.rotation.y = turned
	return body


## (As whoever is this near the camera is seen in play.)
func _close(made: Array[Node3D]) -> void:
	for body in made:
		if body.has_method("be_close"):
			body.be_close(true)


## With the fine body for those who have it in play, seen from there (core/up_close.gd).
func _as_in_play(shot_name: String, from: Vector3, at: Vector3, fov: float) -> void:
	_look._camera.fov = fov
	_look._camera.global_position = from
	_look._camera.look_at(at)
	_look._camera.make_current()
	if _main.systems.has("up_close"):
		_main.systems["up_close"].settle()
	await _look._shot(shot_name, from, at, fov)


func _clear(made: Array[Node3D]) -> void:
	for body in made:
		body.free()
	made.clear()


func _rows() -> void:
	for half in 2:
		var made: Array[Node3D] = []
		for i in 7:
			var body := _person(half * 7 + i, _middle + Vector3((i - 3) * 0.86, 0, 0))
			for step in 40 + i * 9:
				body.animate(0.0, 1.0 / 60.0)
			made.append(body)
		_close(made)
		var which := "ab"[half]
		await _look._shot("folk_front_" + which, _middle + Vector3(0, 1.25, 4.6), _middle + Vector3(0, 0.92, 0), 42)
		await _look._shot("folk_heads_" + which, _middle + Vector3(-1.3, 1.6, 1.9), _middle + Vector3(-1.3, 1.45, 0), 45)
		for body in made:
			body.rotation.y = PI * 0.5
			body.position.z = (body.position.x - _middle.x) * 0.55 + _middle.z
		await _look._shot("folk_side_" + which, _middle + Vector3(-0.4, 1.25, 5.4), _middle + Vector3(0, 0.92, 0), 42)
		for i in made.size():
			made[i].rotation.y = 0.5
			made[i].position.z = _middle.z
		await _look._shot("folk_back_" + which, _middle + Vector3(0, 1.4, 4.6), _middle + Vector3(0, 0.92, 0), 42)
		_clear(made)


## The two one plays, and some of those with a name.
func _named() -> void:
	var made: Array[Node3D] = []
	var leads: Node = _main.systems.get("leads")
	if leads:
		var was: String = GameState.who
		for id: String in ["bayport.jun", "bayport.dita"]:
			for other: String in ["bayport.jun", "bayport.dita"]:
				if other != id:
					leads.be(other)
			var lead: Node3D = leads.body_for(id)
			lead.process_mode = Node.PROCESS_MODE_DISABLED
			_main.add_child(lead)
			lead.global_position = _middle + Vector3(-0.42 + made.size() * 0.84, 0, 0)
			lead.rotation.y = PI - 0.25 + made.size() * 0.5
			lead._body.settle()
			if lead._body.has_method("be_close"):
				lead._body.be_close(true)
			made.append(lead)
		leads.be(was)
		await _look._shot("folk_leads", _middle + Vector3(0, 1.3, 3.6), _middle + Vector3(0, 0.93, 0), 36)
		await _look._wait(20)  # (she blinks just then)
		await _look._shot("folk_leads_close", _middle + Vector3(0, 1.6, 1.7), _middle + Vector3(0, 1.45, 0), 36)
		_clear(made)
	for id: String in ["mara", "teo", "gideon", "ivy", "cosmo", "tansy", "agnes"]:
		var def: Dictionary = Content.people.get("bayport." + id, {})
		var look: Dictionary = def.get("look", {"shirt": "blue"})
		var body := Humanoid.new()
		body.configure(look["shirt"], look.get("pants", "dark"), look.get("skin", "skin"), look.get("hijab", false))
		for key: String in ["build", "wears", "who"]:
			if look.has(key) and key in body:
				body.set(key, look[key])
		_main.add_child(body)
		body.global_position = _middle + Vector3((made.size() - 3) * 0.86, 0, 0)
		body.rotation.y = PI
		made.append(body)
	_close(made)
	await _look._shot("folk_cast", _middle + Vector3(0, 1.25, 4.6), _middle + Vector3(0, 0.92, 0), 42)
	_clear(made)


## Seven of them on their way, seen from the side and coming.
func _walking() -> void:
	var made: Array[Node3D] = []
	for i in 7:
		var body := _person(i + 3, _middle + Vector3((i - 3) * 0.95, 0, 0), PI * 0.5)
		for step in 60 + i * 11:
			body.animate([1.4, 1.2, 1.5, 1.4, 1.7, 5.0, 1.3][i], 1.0 / 60.0)
		made.append(body)
	_close(made)
	await _look._shot("folk_walk_side", _middle + Vector3(0, 1.2, 4.9), _middle + Vector3(0, 0.92, 0), 42)
	for body in made:
		body.rotation.y = PI - 0.4
	await _look._shot("folk_walk_front", _middle + Vector3(0, 1.4, 4.7), _middle + Vector3(0, 0.92, 0), 42)
	_clear(made)


func _armed() -> void:
	var made: Array[Node3D] = []
	var hold: Array = []
	for i in 2:
		var body := _person([3, 8][i], _middle + Vector3(i * 1.2 - 0.6, 0, 0), PI * 0.5 + 0.7)
		made.append(body)
		var gun: RefCounted = InHand.new(body)
		gun.hold(["base.pistol", "base.rifle"][i])
		gun.aim(-body.global_basis.z)
		hold.append(gun)
		body.settle()
		for step in 60:
			body.animate(0.0, 1.0 / 60.0)
			gun.follow(1.0 / 60.0)
	_close(made)
	await _look._shot("folk_aiming", _middle + Vector3(0.1, 1.55, 2.6), _middle + Vector3(-0.1, 1.15, 0), 45)
	_clear(made)


## At a wheel, by the side window and through the windscreen.
func _driving() -> void:
	var car := Content.build_model(Content.vehicles["base.hatchback"].get("model", {}))
	_main.add_child(car)
	car.global_position = _middle
	car.rotation.y = PI
	car.sit(0, {"shirt": "red", "pants": "denim", "skin": "skin_tan"}, 1.0)
	await _look._wait(4)
	var sits: Node3D = car.who_sits(0)
	var who: Array[Node3D] = [sits]
	_close(who)
	var head: Vector3 = sits.global_transform * Vector3(0, 1.05, -0.1)
	var out := (head - car.global_position) * Vector3(1, 0, 0)
	await _look._shot("folk_wheel_side", head + out.normalized() * 1.7 + Vector3(0, 0.15, 0.9), head, 45)
	await _look._shot("folk_wheel_front", head + Vector3(0.2, 0.35, 2.6), head, 40)
	car.free()


func _on_the_pavement() -> void:
	_main.day_night.set_time(14.0)
	var at := Vector3(59.65, 0.15, 82.0)
	await _look._go(at + Vector3(12, 0, 10))
	var made: Array[Node3D] = []
	for i in 12:
		var walks := i % 3 != 2
		var body := _person(i, at + Vector3([-0.7, 0.4, 1.0][i % 3], 0, i * 1.5 - 8.0), [0.0, PI, PI * 0.5 + i][i % 3])
		for step in 50 + i * 13:
			body.animate([1.4, 1.2, 0.0][i % 3] if walks else 0.0, 1.0 / 60.0)
		if i == 3:
			HandProps.give(body, "bag")
		made.append(body)
	await _look._wait(30)
	await _as_in_play("folk_pavement", at + Vector3(-2.6, 1.75, -11.5), at + Vector3(0.2, 1.0, 0), 55)
	await _as_in_play("folk_pavement_afar", at + Vector3(-4.5, 2.6, -24.0), at + Vector3(0.2, 1.0, 0), 45)
	_main.day_night.set_time(20.5)
	await _as_in_play("folk_pavement_night", at + Vector3(-2.6, 1.75, -11.5), at + Vector3(0.2, 1.0, 0), 55)
	_clear(made)


func _on_the_sand() -> void:
	_main.day_night.set_time(11.0)
	var at: Vector3 = _look._shore() + Vector3(-6, 0, 0)
	await _look._go(at)
	var made: Array[Node3D] = []
	for i in 6:
		var spot := at + Vector3([-1.6, -0.7, 0.4, 1.5, 2.3, -2.6][i], 0, [0.4, 0.0, 0.6, 0.2, 1.2, 1.4][i])
		spot.y = _main.world_gen.height(spot.x, spot.z)
		var body := _person([1, 4, 6, 8, 10, 12][i], spot, PI + [0.3, -0.4, 0.2, -0.3, 0.6, 0.0][i], {"beach": true})
		if i == 5:
			body.set_pose("sunbathe")
			body.settle()
		for step in 40 + i * 17:
			body.animate(1.3 if i == 4 else 0.0, 1.0 / 60.0)
		made.append(body)
	await _as_in_play("folk_beach", at + Vector3(0, 1.5, 5.2), at + Vector3(0, 0.85, 0), 50)
	_clear(made)
