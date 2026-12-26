extends RefCounted
## The pictures of people close by (tests/look.gd, part 1): faces from in front, aslant and
## from the side, hair from behind, what a face does, hands with something in them, and
## people and cars at night where no street lamp reaches, on a yard's floor and on a road
## between towns.

const Humanoid := preload("res://core/humanoid.gd")
const HandProps := preload("res://core/hand_props.gd")
const InHand := preload("res://core/weapon_in_hand.gd")
const CityBuilder := preload("res://core/city_builder.gd")
const Clothes := preload("res://core/clothes.gd")

## [shirt, pants, skin, in a headscarf, a cap's colour].
const PEOPLE := [["red", "denim", "skin_light", false, ""], ["teal_dark", "dark", "skin_dark", false, ""], ["mustard", "denim", "skin_medium", true, ""], ["white", "navy", "skin_tan", false, ""],
	["wall_sky", "denim", "skin_dark", false, ""], ["navy", "dark", "skin_light", false, "navy"], ["green", "denim", "skin_tan", false, ""], ["wall_mint", "navy", "skin_medium", false, ""],
	["yellow", "dark", "skin_dark", false, ""], ["brick", "denim", "skin_light", false, ""]]

var _look: Node
var _main: Node
var _middle: Vector3


func run(look: Node) -> void:
	_look = look
	_main = look._main
	if look._only != "" and not look._only.split("_")[0] in ["faces", "hands", "night"]:
		return
	_middle = look.STUDIO + Vector3(0, 60, -260)
	var floor_mesh := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(60, 0.2, 60)
	floor_mesh.mesh = slab
	floor_mesh.material_override = Content.material("sidewalk", "concrete")
	_main.add_child(floor_mesh)
	floor_mesh.global_position = _middle - Vector3(0, 0.1, 0)
	_main.day_night.set_time(10.0)
	await _faces()
	await _what_they_show()
	await _hands()
	floor_mesh.queue_free()
	await _at_night()
	_main.day_night.set_time(16.0)


func _person(which: int, at: Vector3, turned := PI) -> Node3D:
	var body := Humanoid.new()
	var how: Array = PEOPLE[which % PEOPLE.size()]
	body.configure(how[0], how[1], how[2], how[3])
	body.cap = how[4]
	_main.add_child(body)
	body.global_position = at
	body.rotation.y = turned
	body.be_close(true)
	return body


## (Faced from the sunny side: +Z.)
func _faces() -> void:
	var row: Array[Node3D] = []
	for i in PEOPLE.size():
		row.append(_person(i, _middle + Vector3((i - 4.5) * 0.56, 0, 0)))
	for half in 2:
		var at := _middle + Vector3((half - 0.5) * 2.8, 1.52, 0)
		await _look._shot("faces_row_%d" % (half + 1), at + Vector3(0, 0.02, 2.5), at, 34)
	for body in row:
		body.rotation.y = PI * 0.5
		body.position.z = (body.position.x - _middle.x) * 0.9 + _middle.z
	await _look._shot("faces_aside", _middle + Vector3(-0.6, 1.6, 4.2), _middle + Vector3(-0.2, 1.45, 0), 40)
	for i in row.size():
		row[i].rotation.y = 0.35
		row[i].position = _middle + Vector3((i - 4.5) * 0.56, 0, 0)
	await _look._shot("faces_behind", _middle + Vector3(0, 1.75, 4.4), _middle + Vector3(0, 1.45, 0), 45)
	for body in row:
		body.free()
	for pair: Array in [[0, 1], [2, 3], [4, 9]]:
		var two: Array[Node3D] = [_person(pair[0], _middle + Vector3(-0.25, 0, 0), PI - 0.45), _person(pair[1], _middle + Vector3(0.25, 0, 0), PI + 0.2)]
		var name_ := "faces_close_%d" % (pair[0] + 1)
		await _look._shot(name_, _middle + Vector3(0, 1.6, 1.15), _middle + Vector3(0, 1.55, 0), 40)
		for body in two:
			body.free()


## The same two with every look there is, and speaking.
func _what_they_show() -> void:
	var made: Array[Node3D] = []
	for i in 10:
		var body := _person(0 if i < 5 else 1, _middle + Vector3((i % 5 - 2) * 0.62, 0 if i < 5 else -0.42, 0.0 if i < 5 else 0.55))
		if body.has_method("show_mood"):
			if i % 5 < 4:
				body.show_mood(["calm", "pleased", "angry", "afraid"][i % 5])
			else:
				body.speak(20.0)
		made.append(body)
	await _look._shot("faces_moods", _middle + Vector3(0, 1.62, 2.9), _middle + Vector3(0, 1.36, 0), 42)
	for body in made:
		body.free()


func _hands() -> void:
	var made: Array[Node3D] = []
	# Nothing in them: at the side, on a belt, running, up.
	for i in 4:
		var body := _person([0, 5, 3, 1][i], _middle + Vector3((i - 1.5) * 0.85, 0, 0), PI + [0.0, 0.3, -1.1, 0.0][i])
		if i == 3:
			body.set_pose("hands_up")
			body.settle()
		for step in 90 if i == 2 else 0:
			body.animate(5.0, 1.0 / 60.0)
		made.append(body)
	await _look._shot("hands_empty", _middle + Vector3(0, 1.25, 2.3), _middle + Vector3(0, 1.15, 0), 50)
	await _look._shot("hands_empty_close", _middle + Vector3(-1.1, 0.95, 0.75), _middle + Vector3(-1.22, 0.84, 0), 45)
	_clear(made)
	# Round things: a pistol, a long gun, a bag, a cup, a phone, a broom.
	var hold: Array = []
	for i in 6:
		var body := _person([0, 1, 3, 9, 6, 7][i], _middle + Vector3((i - 2.5) * 0.95, 0, 0), [PI * 0.5, PI * 0.5, PI, PI + 0.5, PI - 0.7, PI + 0.3][i])
		made.append(body)
		if i < 2:
			var gun: RefCounted = InHand.new(body)
			gun.hold(["base.pistol", "base.rifle"][i])
			gun.aim(Vector3(-1, 0, 0))
			hold.append(gun)
		elif i < 4:
			HandProps.give(body, ["bag", "cup"][i - 2])
		else:
			body.set_pose(["phone", "sweep"][i - 4])
		body.settle()
		for step in 60:
			body.animate(0.0, 1.0 / 60.0)
			if i < 2:
				hold[i].follow(1.0 / 60.0)
	await _look._shot("hands_holding", _middle + Vector3(0, 1.4, 3.2), _middle + Vector3(0, 1.15, 0), 52)
	var pistol: Vector3 = made[0].global_position + Vector3(-0.5, 1.42, 0)
	await _look._shot("hands_pistol", pistol + Vector3(-0.22, 0.16, 0.62), pistol, 42)
	var rifle: Vector3 = made[1].global_position + Vector3(-0.38, 1.38, 0)
	await _look._shot("hands_rifle", rifle + Vector3(-0.2, 0.12, 0.85), rifle, 45)
	var bag: Vector3 = made[2].global_position
	await _look._shot("hands_bag", bag + Vector3(-0.75, 1.0, 0.6), bag + Vector3(-0.15, 0.75, 0), 45)
	await _look._shot("hands_cup", made[3].global_position + Vector3(-0.05, 1.45, 0.95), made[3].global_position + Vector3(0, 1.15, 0.2), 45)
	await _look._shot("hands_phone", made[4].global_position + Vector3(0.1, 1.65, 0.95), made[4].global_position + Vector3(0, 1.55, 0), 42)
	_clear(made)
	# On a scooter, seen from ahead. (Behind the wheel of a car they are under the sill.)
	var car := Content.build_model(Content.vehicles["base.scooter"].get("model", {}))
	_main.add_child(car)
	car.global_position = _middle + Vector3(0, 0, -6)
	car.rotation.y = PI
	var rider := _person(0, Vector3.ZERO, 0.0)
	rider.reparent(car, false)
	rider.ride(Content.vehicles["base.scooter"])
	rider.position = Content.vec3(Content.vehicles["base.scooter"].get("seat", [0, 0, 0]))
	rider.settle()
	await _look._shot("hands_wheel", car.global_position + Vector3(-0.9, 1.7, 1.5), car.global_position + Vector3(0, 1.05, 0.15), 50)
	car.free()
	# The others that are ridden, side by side.
	var rides: Array[Node3D] = []
	var ids := ["base.motorbike", "base.bicycle", "base.jet_ski"]
	for i in ids.size():
		var def: Dictionary = Content.vehicles[ids[i]]
		var ride := Content.build_model(def["model"])
		_main.add_child(ride)
		ride.global_position = _middle + Vector3((i - 1) * 1.9, 0, -6)
		ride.rotation.y = PI + 0.7
		var on := _person([1, 3, 6][i], Vector3.ZERO, 0.0)
		on.reparent(ride, false)
		on.ride(def)
		on.position = Content.vec3(def["seat"])
		on.settle()
		rides.append(ride)
	await _look._shot("hands_grips", _middle + Vector3(0, 1.75, -2.2), _middle + Vector3(0, 0.95, -6), 60)
	_clear(rides)


func _clear(made: Array[Node3D]) -> void:
	for body in made:
		body.free()
	made.clear()


## Four people and two cars, one of each dark: first on the floor of the base, where masts
## light the ground, then by a road with nothing for a mile.
func _at_night() -> void:
	if _main.world_gen == null:
		return
	_main.day_night.set_time(21.5)
	await _under_a_lamp()
	var yard: Dictionary = _main.world_gen.roads.yards.get("base", {})
	if not yard.is_empty():
		var out: Vector3 = -yard["side"]
		var frame := Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), yard["center"])
		await _look._go(frame * Vector3(-20, 0.3, 30))
		await _look._wait(40)
		await _group("night_yard", Transform3D(frame.basis, frame * Vector3(-14, 0.06, 8)), 0.0)
		await _group("night_yard_edge", Transform3D(frame.basis, frame * Vector3(-26, 0.06, 33)), 0.0)
	var road: PackedVector3Array = _main.world_gen.roads.edges[0]["points"]
	var here := road[road.size() / 2]
	await _look._go(here)
	var along := (road[road.size() / 2 + 3] - here) * Vector3(1, 0, 1)
	await _group("night_road", Transform3D(Basis.looking_at(-along, Vector3.UP), here + Vector3(0, 0.05, 0)), 0.0)


## Somebody dressed piece by piece, as you are, between two who are not, on a pavement.
func _under_a_lamp() -> void:
	var lamp: Vector2 = Materials._lamp_spots[0]
	var at := Vector3(lamp.x, 0, lamp.y + 1.5)
	at.y = CityBuilder.ground_height(_main.city_cfg, at)
	await _look._go(at)
	var made: Array[Node3D] = []
	for i in 3:
		made.append(_person([3, 0, 3][i], at + Vector3((i - 1) * 0.75, 0, 0)))
	made[1].dress(Clothes.look({"top": "base.tee:white", "bottom": Clothes.START["bottom"], "shoes": Clothes.START["shoes"]}, Clothes.HAIR, {"left_arm": 0, "right_arm": 0, "back": 0, "neck": 0}, false).merged({"motifs": _main.systems["clothes"]._sheet}))
	await _look._shot("night_street_dressed", at + Vector3(0, 1.5, 2.6), at + Vector3(0, 1.1, 0), 50)
	_clear(made)


## They face +Z of `at`, which is where they are looked at from.
func _group(shot_name: String, at: Transform3D, _turned: float) -> void:
	var made: Array[Node3D] = []
	for i in 4:
		var body := _person([5, 1, 3, 2][i], at * Vector3(-1.8 + i * 1.1, 0, 0), at.basis.get_euler().y + PI + (i - 1.5) * 0.3)
		made.append(body)
	for i in 2:
		var def: Dictionary = Content.vehicles[["base.pickup", "base.hatchback"][i]]
		var car := Content.build_model(def.get("model", {}), ["dark", "red"][i])
		_main.add_child(car)
		car.global_transform = Transform3D(at.basis * Basis(Vector3.UP, PI - 0.5 + i * 0.9), at * Vector3(-4.8 + i * 9.4, 0, -2.5))
		made.append(car)
	await _look._shot(shot_name, at * Vector3(0.4, 1.7, 7.5), at * Vector3(0, 1.0, 0), 60)
	await _look._shot(shot_name + "_close", at * Vector3(-0.6, 1.6, 2.3), at * Vector3(-0.6, 1.35, 0), 50)
	await _look._shot(shot_name + "_far", at * Vector3(1.5, 2.2, 24.0), at * Vector3(0, 0.9, 0), 40)
	_clear(made)
