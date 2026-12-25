extends RefCounted
## The pictures of animals (tests/look.gd, part 7): every kind close by in a studio, and some
## of them where they live: a herd at sunset, gulls taking off, a dog on a lead, an
## alligator by the water, prints in the sand, the ranger's hut.

const AnimalBody := preload("res://core/animal_body.gd")
const Dog := preload("res://core/dog.gd")
const Strangers := preload("res://core/strangers.gd")

## Four to a picture: [kind, what it does, how fast], each as large as fits the row.
const ROWS := {
	"wild_fields": [[["base.horse", &"walk", 1.4], ["base.cow", &"graze", 0.0], ["base.deer", &"stand", 0.0], ["base.boar", &"trot", 2.6]], 2.3],
	"wild_hunters": [[["bayport.cougar", &"walk", 1.2], ["base.fox", &"trot", 2.2], ["bayport.alligator", &"stand", 0.0], ["base.deer", &"gallop", 9.0]], 2.0],
	"wild_town": [[["base.dog", &"trot", 2.6], ["base.cat", &"sit", 0.0], ["bayport.raccoon", &"stand", 0.0], ["base.dog", &"sit", 0.0]], 0.95],
	"wild_small": [[["base.rabbit", &"sit", 0.0], ["bayport.iguana", &"stand", 0.0], ["base.pigeon", &"stand", 0.0], ["base.snake", &"slither", 0.5]], 0.6],
	"wild_shore": [[["bayport.pelican", &"stand", 0.0], ["bayport.heron", &"stand", 0.0], ["bayport.ibis", &"graze", 0.0], ["bayport.gull", &"stand", 0.0], ["base.duck", &"stand", 0.0]], 0.75],
	"wild_wings": [[["bayport.gull", &"glide", 0.0], ["bayport.pelican", &"fly", 0.0], ["base.pigeon", &"fly", 0.0], ["base.bat", &"fly", 0.0]], 1.1],
}

var _look: Node
var _main: Node
var _wild: Node


func run(look: Node) -> void:
	_look = look
	_main = look._main
	_wild = _main.systems["wildlife"]
	AnimalBody.at_once = true
	_main.day_night.set_time(16.0)
	look._sky_now("clear", 0.0)
	await _studio()
	if _main.world_gen:
		await _country()
	AnimalBody.at_once = false


func _studio() -> void:
	var floor_mesh := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(60, 0.2, 60)
	floor_mesh.mesh = slab
	floor_mesh.material_override = Content.material("grass", "concrete")
	_main.add_child(floor_mesh)
	var middle: Vector3 = _look.STUDIO + Vector3(0, 60, 200)
	floor_mesh.global_position = middle - Vector3(0, 0.1, 0)
	for picture: String in ROWS:
		var row: Array = ROWS[picture][0]
		var apart: float = ROWS[picture][1]
		var made: Array[Node3D] = []
		for i in row.size():
			var def: Dictionary = Content.kinds("animals")[row[i][0]]
			var body := AnimalBody.new()
			body.setup(def, true, i, 200.0)
			_main.add_child(body)
			var up := 0.7 * apart if row[i][1] in [&"fly", &"glide"] else 0.0
			body.global_position = middle + Vector3((i - (row.size() - 1) * 0.5) * apart, up, 0)
			body.rotation.y = deg_to_rad(62)
			for k in 24 + i * 3:
				body.act(row[i][1], row[i][2], 0.03, false)
			made.append(body)
		var off := apart * row.size() * 0.72
		await _look._shot(picture, middle + Vector3(0, off * 0.3, -off * 1.05), middle + Vector3(0, apart * 0.24, 0), 48)
		for body in made:
			body.queue_free()
	floor_mesh.queue_free()


## The first place of a kind, well away from towns, that is as good for `room` metres about.
func _somewhere(what: StringName, room: float) -> Vector3:
	for ring in range(4, 120):
		for k in 32:
			var at := Vector3(cos(k * TAU / 32.0), 0.0, sin(k * TAU / 32.0)) * ring * 30.0
			var fits := func(way: Vector3) -> bool: return _wild.habitat(at.x + way.x * room, at.z + way.z * room) == what
			if fits.call(Vector3.ZERO) and [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK].all(fits):
				at.y = _wild.ground(at.x, at.z)
				return at
	print("LOOK found no %s" % what)
	return Vector3(200, 0, 200)


## Over the ground there (m).
func _over(at: Vector3, high: float) -> Vector3:
	return Vector3(at.x, _wild.ground(at.x, at.z) + high, at.z)


func _country() -> void:
	var player: Node3D = _main.player
	player.visible = false
	var hunting: Node = _main.systems["hunting"]
	# A herd in a field, the sun behind it.
	var field := _somewhere(&"field", 40.0)
	await _look._go(field + Vector3(60, 0, 0))
	_main.day_night.set_time(18.2)
	var deer: Array = _wild.bring("base.deer", field, 6)
	await _look._wait(150)
	var sun: Vector3 = _main.day_night.sun.global_basis.z * Vector3(1, 0, 1) if _main.day_night.get("sun") else Vector3.LEFT
	await _look._shot("wild_herd_sunset", _over(field - sun.normalized() * 15.0, 1.5), field + Vector3.UP * 1.6, 50)
	_main.day_night.set_time(9.0)
	var one: Node3D = deer[0]
	await _look._shot("wild_deer", one.middle() + one.global_basis * Vector3(1.7, 0.5, -2.2), one.middle() + one.global_basis * Vector3(0, 0.25, -0.4), 45)
	for other: Node3D in deer:
		other.startle(field + Vector3(10, 0, 0))
	await _look._wait(75)
	one = deer[0]
	await _look._shot("wild_herd_runs", _over(one.global_position + Vector3(9, 0, 5), 1.6), one.global_position + Vector3.UP * 0.8, 50)
	_clear()
	# Prints, read from low down.
	var sand := _somewhere(&"beach", 6.0)
	await _look._go(sand + Vector3(30, 0, 0))
	hunting.signs.clear()
	var prints: Array = hunting.signs.prints
	for again in 8:  # (one that came over rock has left none)
		_wild.bring("base.boar", sand, 1)
		await _look._wait(30)  # (its trail is laid a few prints a frame)
		if not prints.is_empty():
			break
		_clear()
	if prints.is_empty():
		_look._not_drawn("wild_prints")
	else:
		var near: Dictionary = prints[prints.size() / 2]
		await _look._shot("wild_prints", _over(near["at"] - near["way"] * 2.0, 1.3), near["at"] + near["way"] * 0.8, 55)
	_clear()
	# Gulls, and what they make of company.
	var gulls: Array = _wild.bring("bayport.gull", sand, 8)
	await _look._wait(60)
	for gull: Node3D in gulls:
		gull.startle(gull.global_position + Vector3(2, 0, 3))
	await _look._wait(45)
	var flock := Vector3.ZERO
	for gull: Node3D in gulls:
		flock += gull.global_position / gulls.size()
	await _look._shot("wild_gulls", _over(flock + Vector3(5, 0, 4), 1.3), flock, 60)
	_clear()
	# The marsh.
	var marsh := _somewhere(&"marsh", 14.0)
	await _look._go(marsh + Vector3(25, 0, 0))
	_main.day_night.set_time(7.2)
	var beast: Node3D = _wild.bring("bayport.alligator", marsh, 1)[0]
	_wild.bring("bayport.heron", marsh + Vector3(-7, 0, -4), 2)
	_wild.bring("bayport.ibis", marsh + Vector3(-9, 0, 6), 5)
	await _look._wait(60)
	await _look._shot("wild_marsh", _over(beast.global_position + Vector3(4.5, 0, 3.0), 1.2), beast.global_position + Vector3(-1.5, 0.4, -0.5), 55)
	_clear()
	# Cows by a village.
	_main.day_night.set_time(15.0)
	var pasture := _somewhere(&"pasture", 22.0)
	await _look._go(pasture + Vector3(30, 0, 0))
	_wild.bring("base.cow", pasture, 6)
	_wild.bring("base.horse", pasture + Vector3(-12, 0, 10), 3)
	await _look._wait(200)
	await _look._shot("wild_pasture", _over(pasture + Vector3(14, 0, 6), 1.8), pasture + Vector3.UP, 55)
	_clear()
	# The ranger's hut, with something on its wall.
	var hut: Node3D = hunting.hut
	if hut.yard:
		hunting.restore({"book": {"base.deer": {"shot": 2}, "base.boar": {"shot": 1}, "bayport.alligator": {"shot": 1}, "base.rabbit": {"shot": 1}, "base.duck": {"shot": 1}, "bayport.raccoon": {"shot": 1}}})
		await _look._go(hut.yard.to_global(Vector3(4, 0, 6)))
		await _look._wait(30)
		await _look._shot("wild_hut", hut.yard.to_global(Vector3(9, 2.6, 15)), hut.yard.to_global(Vector3(0, 2.0, -6)), 55)
		await _look._shot("wild_hut_counter", hut.yard.to_global(Vector3(1.0, 1.85, 1.6)), hut.yard.to_global(Vector3(1.4, 1.6, -6)), 60)
		hunting.restore({})
	# A dog and whose it is.
	var pavement := Vector3(59.65, 0.15, 26.0)
	await _look._go(pavement + Vector3(12, 0, 0))
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var whose := Strangers.make(_main, _main.npc_root, dice, pavement)
	whose.needed = true
	whose.do({"way": [pavement + Vector3(0, 0, -30)], "seconds": 60.0})
	var dog: Node3D = Dog.new()
	dog.setup(0, whose)
	_main.add_child(dog)
	dog.global_position = pavement
	await _look._wait(260)
	var by: Vector3 = whose.global_position
	await _look._shot("wild_dog_lead", by + Vector3(-2.6, 1.1, -2.4), by + Vector3(-0.2, 0.7, 0), 50)
	whose.queue_free()
	# And the pigeons of the same pavement, with nobody about whose feet they keep out of.
	for someone: Node3D in Nearby.around(&"npc", pavement, 14.0):
		if someone.get_parent() != _main.clerk_root:  # (a shop would look for its own)
			someone.queue_free()
	_wild.bring("base.pigeon", pavement + Vector3(0, 0, -1.5), 7)
	await _look._wait(40)
	await _look._shot("wild_pigeons", pavement + Vector3(0.2, 0.9, 1.6), pavement + Vector3(0, 0.1, -1.8), 55)
	_clear()
	player.visible = true
	_main.day_night.set_time(16.0)


func _clear() -> void:
	for one in _wild.animals.duplicate():
		_wild.take_in(one)
