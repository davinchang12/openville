extends Node3D
## What lives on the sea floor and over it, all along the coast, round whoever is in the
## water: what grows there comes and goes in squares, a few plants a frame, by how deep it is
## and by the land's own numbers, so a reef is where it was. Over it go shoals that part before
## a diver, and now and then something big that keeps its distance.
##
## Ashore none of it exists: this asks once a frame whether you are in the water.

const Plants := preload("res://core/sea_plants.gd")
const Shapes := preload("res://core/shapes.gd")
const Fish := preload("res://core/sea_floor.gd")

const CELL := 24.0
const SEEN := 58.0
const DROPPED := 84.0
## What is thin is lost in the haze before the rest (m).
const FINE_TO := 44.0
## Places tried for a plant in a frame.
const WORK := 10
## After so long out of the water it is all let go again (s).
const FORGETS := 20.0
## Steeper than this nothing takes hold (m of rise in a metre).
const STEEP := 1.1

const SHAPES := ["branching", "boulder", "fan", "plate", "tubes", "grass", "kelp", "fish", "turtle", "ray", "whale_shark"]

enum { SAND, REEF, KELP, MEADOW, ABYSS }
## How many places are tried in a square of each kind.
const TRIED := {SAND: 10, REEF: 200, KELP: 44, MEADOW: 210, ABYSS: 12}
## A reef stands on rocks: so many in a square, so wide (m); the most of what grows there
## grows on one or at its foot.
const ROCKS := 6
const ROCK := Vector2(3.0, 6.5)
const ON_ROCKS := 0.8
const STONE := Color("6c6a58")
## What grows there: [mesh, share of the tries, smallest, largest].
const GROWS := {
	SAND: [["grass", 0.5, 0.6, 1.0], ["tubes", 0.2, 0.7, 1.2], ["boulder", 0.3, 0.5, 1.0]],
	REEF: [["branching", 0.32, 0.7, 1.9], ["boulder", 0.16, 0.5, 1.5], ["fan", 0.18, 0.9, 2.1], ["plate", 0.12, 0.7, 1.9], ["tubes", 0.22, 0.8, 1.8]],
	KELP: [["kelp", 0.72, 1.0, 1.7], ["grass", 0.16, 0.7, 1.2], ["boulder", 0.12, 0.6, 1.4]],
	MEADOW: [["grass", 0.97, 0.9, 1.9], ["tubes", 0.03, 0.6, 1.0]],
	ABYSS: [["tubes", 0.6, 0.9, 2.2], ["boulder", 0.4, 0.8, 2.4]],
}
const CORAL := [Color("e2725b"), Color("e8a13a"), Color("c94f7c"), Color("8d6bb8"), Color("d8c36a"), Color("5fae8e"), Color("e58fa6"), Color("4f8fc0")]
const GREENS := [Color("5d8a3a"), Color("6f9a45"), Color("4d7a42")]
const KELPS := [Color("8a7a2c"), Color("76702f"), Color("9a8532")]

## [back, side, stripe, how many, room], and between what depths of water.
const SHOALS := [
	{"back": Color("18407e"), "side": Color("f0c22e"), "stripe": Color("2a6cc4"), "count": 34, "room": Vector3(4.0, 1.6, 5.0), "size": 1.1, "from": 2.5, "to": 18.0},
	{"back": Color("2b4a54"), "side": Color("cfd8d4"), "stripe": Color("7fa3a8"), "count": 70, "room": Vector3(7.0, 2.6, 9.0), "size": 0.9, "from": 3.0, "to": 60.0},
	{"back": Color("c4502c"), "side": Color("ef8f4a"), "stripe": Color("fbf3e4"), "count": 22, "room": Vector3(3.0, 1.2, 3.4), "size": 0.8, "from": 2.0, "to": 14.0},
	{"back": Color("3a2f56"), "side": Color("8b74c4"), "stripe": Color("e6d774"), "count": 40, "room": Vector3(5.0, 1.8, 6.0), "size": 1.4, "from": 5.0, "to": 30.0},
]
const FEWEST := 3  # shoals about, on a phone
const MOST := 5
const APPEARS := 40.0  # m: in the haze
const GONE := 58.0
const FRIGHT := 6.5

## The big ones: how fast at their ease and in flight, how near they let you.
const BIG := {
	"turtle": {"from": 2.5, "to": 15.0, "ease": 0.55, "flees": 2.8, "shy": 6.0, "beats": 2.2, "long": 1.0},
	"ray": {"from": 5.0, "to": 26.0, "ease": 1.0, "flees": 4.6, "shy": 9.0, "beats": 2.6, "long": 1.4},
	"whale_shark": {"from": 24.0, "to": 80.0, "ease": 1.1, "flees": 2.6, "shy": 7.0, "beats": 1.5, "long": 7.5},
}


## A square of the floor being planted, or planted.
class Garden:
	var root: Node3D
	var kind := SAND
	var dice := RandomNumberGenerator.new()
	var left := 0
	var plants := {}  # mesh name -> Array of [Transform3D, Color]
	var rocks: Array[Vector4] = []  # where from the middle (x, z), how wide and how high


## A shoal, or one of the big ones: something that swims about by itself.
class Swimmer:
	var node: Node3D
	var look: ShaderMaterial
	var what: Dictionary
	var goal := Vector3.INF
	var way := Vector3.FORWARD
	var pace := 0.0
	var fright := 0.0
	var beat := 0.0
	var big := false


var shoals: Array[Swimmer] = []
var big: Array[Swimmer] = []
var _world: Node
var _gen: RefCounted
var _gardens := {}  # Vector2i -> Garden
var _planting := Vector2i.MAX
var _meshes := {}
var _patches := FastNoiseLite.new()
var _dice := RandomNumberGenerator.new()
var _dry_for := 0.0
var _turn := 0


func setup(world: Node) -> void:
	_world = world
	_gen = world.world_gen
	_patches.seed = 41
	_patches.frequency = 0.016
	_patches.fractal_octaves = 2
	_dice.seed = 1973
	visible = false
	set_process(world.water != null)


## In the water, or shut in a submarine.
func _in_it() -> bool:
	var player: CharacterBody3D = _world.player
	return player.swimming or player.diving or _world.systems["diving"].aboard() != null


func _process(delta: float) -> void:
	if not _in_it():
		if _gardens.is_empty() and shoals.is_empty():
			return
		visible = false
		_dry_for += delta
		if _dry_for > FORGETS:
			_let_go()
		return
	_dry_for = 0.0
	visible = true
	if make_next():
		return
	var at: Vector3 = _world.player.global_position
	_plant_round(at)
	_swim_about(at, delta)


func _let_go() -> void:
	for garden: Garden in _gardens.values():
		garden.root.queue_free()
	_gardens.clear()
	_planting = Vector2i.MAX
	for one in shoals:
		one.node.queue_free()
	for one in big:
		one.node.queue_free()
	shoals.clear()
	big.clear()


# --- What grows ------------------------------------------------------------------------------

## What the floor is like there.
func kind_at(x: float, z: float) -> int:
	var deep: float = _gen.sea_level - _gen.height(x, z)
	var patch := _patches.get_noise_2d(x, z)
	if deep > 22.0:
		return ABYSS
	if deep < 1.6 or deep > 18.0:
		return SAND
	if patch > 0.06 and deep > 2.2:
		return REEF
	if patch < -0.1 and deep > 5.0:
		return KELP
	return MEADOW if patch < 0.0 and deep < 11.0 else SAND


func _plant_round(at: Vector3) -> void:
	var here := Vector2(at.x, at.z)
	if _planting == Vector2i.MAX:
		_planting = _nearest_missing(here)
		if _planting == Vector2i.MAX:
			return
		var garden := Garden.new()
		garden.root = Node3D.new()
		var middle := (Vector2(_planting) + Vector2.ONE * 0.5) * CELL
		garden.root.position = Vector3(middle.x, _gen.height(middle.x, middle.y), middle.y)
		garden.kind = kind_at(middle.x, middle.y)
		garden.dice.seed = hash(_planting)
		garden.left = TRIED[garden.kind]
		add_child(garden.root)
		_gardens[_planting] = garden
		return
	var now: Garden = _gardens[_planting]
	for i in mini(WORK, now.left):
		_plant(now)
	now.left -= WORK
	if now.left <= 0:
		_draw(now)
		_planting = Vector2i.MAX
		_drop_beyond(here)


func _nearest_missing(here: Vector2) -> Vector2i:
	var best := Vector2i.MAX
	var least := SEEN + CELL * 0.5
	var around := ceili(SEEN / CELL) + 1
	var own := Vector2i((here / CELL).floor())
	for x in range(-around, around + 1):
		for z in range(-around, around + 1):
			var cell := own + Vector2i(x, z)
			var far := ((Vector2(cell) + Vector2.ONE * 0.5) * CELL).distance_to(here)
			if far < least and not _gardens.has(cell):
				least = far
				best = cell
	return best


func _drop_beyond(here: Vector2) -> void:
	for cell: Vector2i in _gardens.keys():
		if ((Vector2(cell) + Vector2.ONE * 0.5) * CELL).distance_to(here) > DROPPED:
			_gardens[cell].root.queue_free()
			_gardens.erase(cell)


func _plant(garden: Garden) -> void:
	var dice := garden.dice
	var off := Vector2(dice.randf() - 0.5, dice.randf() - 0.5) * CELL
	var share := dice.randf()
	var size := dice.randf()
	var turn := dice.randf() * TAU
	var tint := dice.randi()
	var on_rock := 0.0
	if garden.kind == REEF:
		if garden.rocks.size() < ROCKS:
			_lay_rock(garden, off * 0.9, size, turn)
			return
		if tint % 1000 < ON_ROCKS * 1000.0:
			# (Out from the rock's middle, thicker toward its foot.)
			var rock := garden.rocks[tint / 1000 % ROCKS]
			var far := sqrt(size * share) * 0.62
			off = Vector2(rock.x, rock.y) + Vector2.from_angle(turn) * far * rock.z
			on_rock = _up_a_rock(far) * rock.w
			share = dice.randf()
			size = dice.randf()
	var x := garden.root.position.x + off.x
	var z := garden.root.position.z + off.y
	var ground: float = _gen.height(x, z)
	var deep: float = _gen.sea_level - ground
	if deep < 1.4 or absf(_gen.height(x + 1.0, z) - ground) > STEEP or absf(_gen.height(x, z + 1.0) - ground) > STEEP:
		return
	var grown: Array = []
	for what: Array in GROWS[garden.kind]:
		grown = what
		share -= float(what[1])
		if share <= 0.0:
			break
	var name_of: String = grown[0]
	var wide := lerpf(grown[2], grown[3], size * size)
	var tall := wide
	var color: Color = CORAL[tint % CORAL.size()]
	if name_of == "grass":
		color = GREENS[tint % GREENS.size()]
		tall *= 1.25
	elif name_of == "kelp":
		color = KELPS[tint % KELPS.size()]
		tall = minf(deep - 1.2, 3.0 + 7.0 * size)  # (up toward the light, not out of the water)
		if tall < 1.5:
			return
	elif garden.kind == ABYSS:
		color = color.lerp(Color("5a6470"), 0.7)
	color = color.darkened(0.22 * dice.randf())
	if not garden.plants.has(name_of):
		garden.plants[name_of] = []
	garden.plants[name_of].append([Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(Vector3(wide, tall, wide)), Vector3(off.x, ground - garden.root.position.y - 0.08 + on_rock, off.y)), color])


func _lay_rock(garden: Garden, off: Vector2, size: float, turn: float) -> void:
	var wide := lerpf(ROCK.x, ROCK.y, size * size)
	var ground: float = _gen.height(garden.root.position.x + off.x, garden.root.position.z + off.y)
	var tall := minf(wide * 0.85, (_gen.sea_level - ground) * 0.8)  # (never out of the water)
	garden.rocks.append(Vector4(off.x, off.y, wide, tall))
	if not garden.plants.has("boulder"):
		garden.plants["boulder"] = []
	garden.plants["boulder"].append([Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(Vector3(wide, tall, wide)), Vector3(off.x, ground - garden.root.position.y - 0.1, off.y)), STONE.darkened(0.3 * garden.dice.randf())])


## How high the biggest lump of a rock (core/sea_plants.gd `boulder`) stands this far from its
## middle, both as shares of the rock's own size.
static func _up_a_rock(far: float) -> float:
	return 0.12 + 0.24 * sqrt(1.0 - pow(far / 0.35, 2.0)) if far < 0.35 else 0.0


func _draw(garden: Garden) -> void:
	for name_of: String in garden.plants:
		var list: Array = garden.plants[name_of]
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.mesh = _mesh(name_of)
		many.instance_count = list.size()
		for i in list.size():
			many.set_instance_transform(i, list[i][0])
			many.set_instance_color(i, list[i][1])
		var bed := MultiMeshInstance3D.new()
		bed.multimesh = many
		bed.material_override = Plants.look()
		bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if name_of in ["grass", "tubes"]:
			bed.visibility_range_end = FINE_TO
		garden.root.add_child(bed)
	garden.plants.clear()


## Makes the next shape there is none of yet, one at a time so that no picture waits for them
## all (core/made_ready.gd). False: they are all there.
func make_next() -> bool:
	for name_of: String in SHAPES:
		if not _meshes.has(name_of):
			_mesh(name_of)
			return true
	return false


## What there will be to draw, and whether many at once (core/shader_warmth.gd).
func looks() -> Dictionary:
	var shoal := ShaderMaterial.new()
	shoal.shader = preload("res://core/shoal.gdshader")
	var swimmer := ShaderMaterial.new()
	swimmer.shader = preload("res://core/swimmer.gdshader")
	return {Plants.look(): true, shoal: true, swimmer: false}


func _mesh(name_of: String) -> ArrayMesh:
	if not _meshes.has(name_of):
		var made: ArrayMesh
		match name_of:
			"branching": made = Plants.branching()
			"boulder": made = Plants.boulder()
			"fan": made = Plants.fan()
			"plate": made = Plants.plate()
			"tubes": made = Plants.tubes()
			"grass": made = Plants.grass()
			"kelp": made = Plants.kelp()
			"fish": made = Fish.fish_mesh()
			"turtle": made = _turtle()
			"ray": made = _ray()
			"whale_shark": made = _whale_shark()
		_meshes[name_of] = made
	return _meshes[name_of]


# --- What swims ------------------------------------------------------------------------------

func _swim_about(at: Vector3, delta: float) -> void:
	# (One of them is looked after each frame: come, gone, where to next.)
	_turn += 1
	var most := MOST if Materials.high_quality else FEWEST
	if shoals.size() < most and _turn % 7 == 0:
		_let_in(at, false)
	if big.size() < 2 and _turn % 31 == 0:
		_let_in(at, true)
	var all: Array[Swimmer] = []
	all.append_array(shoals)
	all.append_array(big)
	for i in all.size():
		var one := all[i]
		if i == _turn % all.size() and one.node.position.distance_to(at) > GONE:
			one.node.queue_free()
			shoals.erase(one)
			big.erase(one)
			continue
		_swim(one, at, delta)


## One more, out in the haze over water it likes, or nothing this time.
func _let_in(at: Vector3, is_big: bool) -> void:
	var angle := _dice.randf() * TAU
	var spot := at + Vector3(cos(angle), 0.0, sin(angle)) * APPEARS * _dice.randf_range(0.75, 1.0)
	var deep: float = _gen.sea_level - _gen.height(spot.x, spot.z)
	var fits: Array[Dictionary] = []
	if is_big:
		for name_of: String in BIG:
			var kind: Dictionary = BIG[name_of].duplicate()
			kind["name"] = name_of
			if deep > kind["from"] and deep < kind["to"] and not big.any(func(other: Swimmer) -> bool: return other.what["name"] == name_of):
				fits.append(kind)
	else:
		for kind: Dictionary in SHOALS:
			if deep > kind["from"] and deep < kind["to"]:
				fits.append(kind)
	if fits.is_empty():
		return
	var one := Swimmer.new()
	one.what = fits[_dice.randi() % fits.size()]
	one.big = is_big
	one.node = _big_one(one) if is_big else _shoal(one)
	one.node.position = Vector3(spot.x, _level_for(spot.x, spot.z, at.y), spot.z)
	one.way = Vector3(-sin(angle), 0.0, cos(angle))
	add_child(one.node)
	(big if is_big else shoals).append(one)


## A height to swim at there: about where the diver is, off the floor and under the waves.
func _level_for(x: float, z: float, near: float) -> float:
	var floor_y: float = _gen.height(x, z)
	return clampf(near + _dice.randf_range(-2.0, 2.0), floor_y + 1.3, maxf(floor_y + 1.4, _gen.sea_level - 1.6))


func _swim(one: Swimmer, at: Vector3, delta: float) -> void:
	var node := one.node
	var diver := at + Vector3.UP * 0.9
	var off := node.position - diver
	var near := off.length()
	var shy: float = one.what.get("shy", FRIGHT)
	one.fright = move_toward(one.fright, 1.0 if near < shy else 0.0, delta * (2.5 if near < shy else 0.35))
	if one.goal == Vector3.INF or node.position.distance_to(one.goal) < 3.0:
		var angle := _dice.randf() * TAU
		var x := at.x + cos(angle) * _dice.randf_range(6.0, 30.0)
		var z := at.z + sin(angle) * _dice.randf_range(6.0, 30.0)
		one.goal = Vector3(x, _level_for(x, z, at.y), z)
	var want := (one.goal - node.position).normalized()
	if one.fright > 0.0 and one.big:
		want = want.lerp((off * Vector3(1.0, 0.25, 1.0)).normalized(), one.fright)
	# (Over the floor a little way ahead, whatever is there.)
	var ahead := node.position + one.way * 4.0
	var clear: float = _gen.height(ahead.x, ahead.z) + 1.2 - node.position.y
	want.y = maxf(want.y, clear * 0.6) if clear > -1.0 else want.y
	want.y = minf(want.y, (_gen.sea_level - 1.4 - node.position.y) * 0.6)
	one.way = one.way.slerp(want.normalized(), minf(1.0, delta * (0.5 + 1.6 * one.fright))).normalized() if one.way.dot(want) > -0.98 else (one.way + Vector3(want.z, 0.0, -want.x) * delta).normalized()
	var calm: float = one.what.get("ease", 0.8)
	var flees: float = one.what.get("flees", 2.4)
	one.pace = lerpf(one.pace, lerpf(calm, flees, one.fright), minf(1.0, 1.5 * delta))
	node.position += one.way * one.pace * delta
	one.beat += delta * (float(one.what.get("beats", 7.0)) * (0.7 + one.pace / flees * 0.9))
	one.look.set_shader_parameter(&"beat", one.beat)
	if one.big:
		var rolled := Basis.looking_at(one.way, Vector3.UP)
		node.basis = node.basis.slerp(rolled, minf(1.0, 3.0 * delta)).orthonormalized()
	else:
		one.look.set_shader_parameter(&"ahead", one.way)
		one.look.set_shader_parameter(&"diver", diver)
		one.look.set_shader_parameter(&"haste", one.fright)


func _shoal(one: Swimmer) -> MultiMeshInstance3D:
	var room: Vector3 = one.what["room"]
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = _mesh("fish")
	many.instance_count = int(one.what["count"])
	for i in many.instance_count:
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE), Vector3.ZERO))
		# (Thick in the middle and thin at the edges.)
		many.set_instance_custom_data(i, Color((_dice.randf() + _dice.randf()) * 0.5, (_dice.randf() + _dice.randf()) * 0.5, (_dice.randf() + _dice.randf()) * 0.5, _dice.randf()))
	one.look = ShaderMaterial.new()
	one.look.shader = preload("res://core/shoal.gdshader")
	one.look.set_shader_parameter(&"room", room)
	one.look.set_shader_parameter(&"size", one.what["size"])
	for part: String in ["back", "side", "stripe"]:
		one.look.set_shader_parameter(part, one.what[part])
	var out := MultiMeshInstance3D.new()
	out.multimesh = many
	out.material_override = one.look
	out.custom_aabb = AABB(-Vector3.ONE * (room.z * 0.5 + 4.0), Vector3.ONE * (room.z + 8.0))
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


func _big_one(one: Swimmer) -> MeshInstance3D:
	var name_of: String = one.what["name"]
	one.look = ShaderMaterial.new()
	one.look.shader = preload("res://core/swimmer.gdshader")
	var looks: Dictionary = {
		"turtle": {"wings": 0.55, "back": Color("5e5a34"), "belly": Color("d8cf9e"), "marks": Color("8d8248"), "marks_every": 0.2, "marks_size": 0.86},
		"ray": {"wings": 0.17, "back": Color("27343f"), "belly": Color("e6e9e4"), "marks": Color("b9c7c9"), "marks_every": 0.17, "marks_size": 0.42},
		"whale_shark": {"tail": 0.7, "back": Color("33505f"), "belly": Color("d9e0dc"), "marks": Color("b4c9cd"), "marks_every": 0.46, "marks_size": 0.4},
	}[name_of]
	for key: String in looks:
		one.look.set_shader_parameter(key, looks[key])
	one.look.set_shader_parameter(&"longest", float(one.what["long"]) * 0.5)
	var out := MeshInstance3D.new()
	out.mesh = _mesh(name_of)
	out.material_override = one.look
	out.extra_cull_margin = 1.5
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## Rings along the body as [how far along, half as wide, lowest, highest].
static func _body(rings: Array, points: int) -> Array:
	var out: Array[PackedVector3Array] = []
	for ring: Array in rings:
		out.append(Shapes.ring(ring[0], ring[1], ring[1], ring[2], ring[3], 1.0, points))
	return Shapes.loft(out)


static func _joined(pieces: Array) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for piece: Array in pieces:
		var shape: Array = piece[0]
		var place: Transform3D = piece[1]
		var turned := place.basis.inverse().transposed()
		for p: Vector3 in shape[0]:
			points.append(place * p)
		for n: Vector3 in shape[1]:
			normals.append((turned * n).normalized())
	return Shapes.mesh([points, normals])


## A fin: a flat leaf from its root out along `way`, lying in the plane that has `up` as its
## upright.
static func _fin(long: float, wide: float, thick: float, root: Vector3, way: Vector3, up: Vector3) -> Array:
	var z := way.normalized()
	var x := up.cross(z).normalized()
	return [_body([[0.0, wide * 0.5, -thick, thick], [long * 0.45, wide * 0.46, -thick * 0.8, thick * 0.8], [long * 0.8, wide * 0.26, -thick * 0.5, thick * 0.5], [long, wide * 0.05, -thick * 0.2, thick * 0.2]], 8),
		Transform3D(Basis(x, z.cross(x), z), root)]


static func _turtle() -> ArrayMesh:
	var pieces: Array = [[_body([[-0.46, 0.05, -0.04, 0.05], [-0.38, 0.22, -0.09, 0.13], [-0.18, 0.37, -0.12, 0.2], [0.08, 0.37, -0.12, 0.2], [0.32, 0.22, -0.08, 0.12], [0.47, 0.04, -0.03, 0.03]], 18), Transform3D()],
		[_body([[-0.74, 0.04, -0.03, 0.05], [-0.68, 0.075, -0.06, 0.08], [-0.56, 0.08, -0.06, 0.08], [-0.42, 0.06, -0.05, 0.06]], 10), Transform3D()]]
	for side: float in [-1.0, 1.0]:
		pieces.append(_fin(0.62, 0.24, 0.028, Vector3(side * 0.26, 0.0, -0.26), Vector3(side, -0.1, 0.42), Vector3.UP))
		pieces.append(_fin(0.3, 0.17, 0.022, Vector3(side * 0.2, -0.02, 0.32), Vector3(side * 0.6, -0.1, 0.8), Vector3.UP))
	return _joined(pieces)


static func _ray() -> ArrayMesh:
	var pieces: Array = [[_body([[-0.78, 0.1, -0.05, 0.05], [-0.66, 0.24, -0.1, 0.12], [-0.42, 0.48, -0.13, 0.17], [-0.14, 1.0, -0.12, 0.17], [0.06, 1.42, -0.08, 0.13], [0.16, 1.1, -0.06, 0.11], [0.3, 0.5, -0.06, 0.1], [0.5, 0.14, -0.04, 0.07], [0.7, 0.04, -0.02, 0.03], [2.2, 0.012, -0.01, 0.01]], 22), Transform3D()]]
	for side: float in [-1.0, 1.0]:
		pieces.append(_fin(0.24, 0.12, 0.02, Vector3(side * 0.12, 0.0, 0.46), Vector3(side * 0.5, 0.0, 0.8), Vector3.UP))
	return _joined(pieces)


static func _whale_shark() -> ArrayMesh:
	var pieces: Array = [[_body([[-3.5, 0.62, -0.18, 0.2], [-3.4, 0.74, -0.32, 0.3], [-2.8, 0.84, -0.56, 0.5], [-1.6, 0.86, -0.72, 0.68], [0.0, 0.72, -0.62, 0.66], [1.6, 0.44, -0.36, 0.46], [2.8, 0.2, -0.14, 0.26], [3.4, 0.09, -0.04, 0.16]], 20), Transform3D()],
		_fin(1.1, 0.95, 0.07, Vector3(0.0, 0.5, 0.5), Vector3(0.0, 1.0, 0.7), Vector3.RIGHT),
		_fin(0.5, 0.4, 0.05, Vector3(0.0, 0.3, 2.1), Vector3(0.0, 0.8, 0.7), Vector3.RIGHT),
		_fin(1.7, 0.7, 0.07, Vector3(0.0, 0.05, 3.2), Vector3(0.0, 1.0, 0.75), Vector3.RIGHT),
		_fin(0.9, 0.5, 0.06, Vector3(0.0, 0.05, 3.2), Vector3(0.0, -0.8, 0.75), Vector3.RIGHT)]
	for side: float in [-1.0, 1.0]:
		pieces.append(_fin(1.5, 0.7, 0.07, Vector3(side * 0.7, -0.3, -1.7), Vector3(side, -0.25, 0.6), Vector3.UP))
		pieces.append(_fin(0.5, 0.34, 0.05, Vector3(side * 0.36, -0.26, 1.4), Vector3(side * 0.8, -0.3, 0.7), Vector3.UP))
	return _joined(pieces)
