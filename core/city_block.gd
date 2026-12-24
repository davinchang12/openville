extends RefCounted
## Builds one block of a streamed city from what core/city_lots.gd says stands there, in
## steps small enough to spread over frames (step() until it says it is done): what it looks
## like, into one mesh for what is seen from down the street, one for the small things and
## one for the shadows. Each of the three can be asked for by itself: the small things of
## most blocks are never near enough to be seen. (What is solid: core/city_solids.gd.)

const CityPlan := preload("res://core/city_plan.gd")
const CityLots := preload("res://core/city_lots.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const StreetKit := preload("res://core/street_kit.gd")
const Buildings := preload("res://core/city_buildings.gd")
const Pieces := preload("res://core/city_pieces.gd")

const GROUND := CityPlan.CURB_HEIGHT
const CURB_RADIUS := 2.0
const PAINT := 0.013
const LAMPS := [Color("ff3b2f"), Color("ffc21a"), Color("2ee86a")]
## A strip of green down the middle of a street this wide.
const AVENUE := 16.0
const MEDIAN := 1.7

var block: Dictionary
## What has been made so far: in the world once it is done.
var root := Node3D.new()

var _plan: CityPlan
var _kit: StreetKit
var _batch := _sorting()
var _steps: Array[Callable] = []
var _next := 0
var _turns := []  # (what one of the steps has left to be done bit by bit: StreetKit.turns)


## layers: which of MeshBatcher's to make (a bit for each); most: MeshBatcher.most.
func _init(lots: CityLots, p_block: Dictionary, ground_at: Callable, layers: int, most := 0) -> void:
	block = p_block
	_plan = lots.plan
	_batch.layers = layers
	_batch.most = most
	root.name = "Block_%d_%d" % [block["at"].x, block["at"].y]
	_kit = kit_for(lots, block, _batch, null, root, ground_at)
	_kit.with_solids = false
	_kit.turns = _turns
	# (Whatever has no dice of its own is the same again when another layer is made later.)
	_kit.rng.seed = hash(block["at"])
	_steps.append(_floor)
	for lot: Dictionary in block["lots"]:
		_steps.append(_building.bind(lot))
	_steps.append(_kit.dress_sides)
	_steps.append(_kerbside)
	for piece: Dictionary in block["pieces"]:
		_steps.append(Pieces.build.bind(_kit, piece))
	for street: Array in own_streets(_plan, block["at"]):
		_steps.append(_street.bind(street))
	_steps.append(_down_the_middle)
	if _batch.takes(MeshBatcher.MAIN):
		_steps.append(_hide)
		_steps.append(_mesh.bind("Detail", MeshBatcher.MAIN))
	if _batch.takes(MeshBatcher.FINE):
		_steps.append(_mesh.bind("Fine", MeshBatcher.FINE))
	if _batch.takes(MeshBatcher.SHADE):
		_steps.append(_mesh.bind("Shade", MeshBatcher.SHADE))


## Never to be finished.
func drop() -> void:
	_turns.clear()
	root.free()


static func kit_for(lots: CityLots, b: Dictionary, batch: MeshBatcher, body: StaticBody3D, labels: Node3D, ground_at: Callable) -> StreetKit:
	var kit := StreetKit.new(batch, body, labels, RandomNumberGenerator.new(), lots.style_of(b["district"]))
	kit.lamps_known = true
	kit.ground_at = ground_at
	return kit


## The next bit of it. True once there is no more.
func step() -> bool:
	if not _turns.is_empty():
		var turn: Array = _turns.pop_front()
		_kit.push(turn[0])
		(turn[1] as Callable).call()
		_kit.pop()
	elif _next < _steps.size():
		_steps[_next].call()
		_next += 1
	return _next >= _steps.size() and _turns.is_empty()


# --- What stands on it ---------------------------------------------------------------------

func _building(lot: Dictionary) -> void:
	put_lot(_kit, lot)


static func put_lot(kit: StreetKit, lot: Dictionary) -> void:
	var kind := String(lot["kind"])
	kit.push(lot["at"])
	match kind:
		"shop", "hall":
			kit.rng.seed = int(lot["own"])
			var corner: int = lot["corner"]
			match String(lot.get("lived_in", "")):
				"home":
					kit.home(lot["w"], lot["floors"], lot["name"], lot["number"])
				"house":
					kit.other_home(lot["w"], lot["floors"], lot["name"], lot["number"])
				_:
					kit.ruko(lot["w"], lot["floors"], lot["name"], corner < 0, corner > 0, lot.get("walk_in", false), "", "room" if lot.has("room") else "hall" if kind == "hall" else "shutter")
		"tower":
			kit.rng.seed = int(lot["own"])
			kit.push(Transform3D(Basis(), Vector3(0, 0, float(lot["d"]) * 0.5)))
			kit.tower(Vector3(lot["w"], lot["tall"], lot["d"]))
			kit.pop()
		_:
			if kit.with_looks:
				Buildings.build(kit, lot)
			if lot.has("room"):
				Buildings.ground_floor(kit, lot)
			for m: Dictionary in Buildings.masses(lot) if not lot.has("room") else []:
				if m["solid"]:
					var size: Vector3 = m["size"]
					size.y = float(m.get("tall", size.y))
					var at: Vector3 = m["at"] + Vector3(0, size.y * 0.5, 0)
					kit.solid(size, at)
					if minf(size.x, size.z) > 4.0:
						kit.occluder(size, at, 0.6)
						kit.put(StreetKit.unit("box"), StreetKit.sized(size * Vector3(0.98, 1.0, 0.98), at), Color.WHITE, "paint", StreetKit.SHADE)
	kit.pop()


# --- The ground -----------------------------------------------------------------------------

## A piece of ground as a plan (CityShapes) round its middle, with its corners rounded where
## there is a kerb on both sides of them.
static func outline(plan: CityPlan, at: Vector2i) -> Array:
	var middle := plan.middle(at)
	var corners := PackedVector2Array()
	for p: Vector2 in plan.quad(at):
		corners.append(p - middle)
	var radii := []
	for k in 4:
		var round_here := true
		for side: int in [k, (k + 3) % 4]:
			round_here = round_here and (plan.shore(at) == "" or plan.shore(plan.beside(at, side)) == "")
		radii.append(CURB_RADIUS if round_here else 0.0)
	return CityShapes.rounded(corners, radii)


## A four-sided piece of flat ground.
static func patch(q: PackedVector2Array, y: float) -> Array:
	var v := PackedVector3Array()
	for k: int in [0, 1, 2, 0, 2, 3]:
		v.append(Vector3(q[k].x, y, q[k].y))
	var n := PackedVector3Array()
	n.resize(6)
	n.fill(Vector3.UP)
	return [v, n]


static func paving() -> Color:
	return Content.color("sidewalk").lerp(Color("d8cbb4"), 0.45)


func _floor() -> void:
	var middle := _plan.middle(block["at"])
	var at := Transform3D(Basis(), Vector3(middle.x, 0, middle.y))
	var plan := outline(_plan, block["at"])
	_kit.put(CityShapes.extrude(plan, 0.0, GROUND), at, paving())
	_kit.put(CityShapes.rim(plan, 0.2, 0.0, GROUND + 0.02, [Content.color("concrete").lightened(0.25)]), at, Color.WHITE)
	# (Low: the shade in the sun lies on it, and under the floors of the shops.)
	var lift := 0.012
	for ground: Array in block["grounds"]:
		_kit.put(patch(ground[0], GROUND + lift), Transform3D.IDENTITY, ground[1], ground[2])
		lift += 0.008
	if block["shore"] == "" and _kit.takes(StreetKit.FINE):
		_kit.put(_joints(), Transform3D.IDENTITY, paving().darkened(0.22), "paint", StreetKit.FINE)


## The joints between the slabs of the pavement.
func _joints() -> Array:
	var v := PackedVector3Array()
	var q: PackedVector2Array = block["quad"]
	for k in 4:
		var along := (q[(k + 1) % 4] - q[k]).normalized()
		var into := Vector2(-along.y, along.x)
		var long := q[k].distance_to(q[(k + 1) % 4])
		for n in range(1, int(long / 1.5)):
			v.append_array(_line(q[k] + along * n * 1.5 + into * 0.2, into, _plan.walk - 0.25, 0.0125))
		v.append_array(_line(q[k] + into * _plan.walk * 0.55 + along * _plan.walk * 0.5, along, long - _plan.walk, 0.0125))
	var normals := PackedVector3Array()
	normals.resize(v.size())
	normals.fill(Vector3.UP)
	return [v, normals]


static func _line(from: Vector2, dir: Vector2, long: float, half: float) -> PackedVector3Array:
	var side := Vector2(-dir.y, dir.x) * half
	var to := from + dir * long
	const Y := GROUND + 0.006
	var a := Vector3(from.x - side.x, Y, from.y - side.y)
	var b := Vector3(to.x - side.x, Y, to.y - side.y)
	var c := Vector3(to.x + side.x, Y, to.y + side.y)
	var d := Vector3(from.x + side.x, Y, from.y + side.y)
	return PackedVector3Array([a, b, c, a, c, d])


func _kerbside() -> void:
	for one: Array in block["trees"]:
		_kit.in_turn(_tree.bind(one[0], one[1]))
	for one: Array in block["lamps"]:
		_kit.in_turn(_lamp.bind(one[0], one[1]))
	if _kit.takes(StreetKit.FINE):
		for one: Array in block["scooters"]:
			_kit.in_turn(_scooter.bind(one[0], one[1]))
	if _kit.takes(StreetKit.MAIN):
		_kit.in_turn(_signals)


func _tree(foot: Vector3, lean: Vector3) -> void:
	_kit.push(StreetKit.at(foot))
	_kit.grow(lean)
	_kit.pop()


func _lamp(foot: Vector3, toward: Vector3) -> void:
	_kit.power_pole(foot)
	_kit.street_lamp(foot, toward)


func _scooter(foot: Vector3, yaw: float) -> void:
	_kit.rng.seed = hash(foot.snappedf(0.1))
	_kit.parked_scooter(foot, yaw)


func _signals() -> void:
	var lights := signals(_plan, block["at"])
	for k: int in lights:
		_kit.push(lights[k])
		_kit.put(StreetKit.unit("rod"), StreetKit.sized(Vector3(0.14, 3.2, 0.14), Vector3(0, 1.6, 0)), Color("3a3d42"), "metal")
		_kit.put(StreetKit.unit("box"), StreetKit.sized(Vector3(0.36, 1.0, 0.3), Vector3(0, 3.5, 0)), Color("1c1d20"), "plastic")
		for lamp in 3:
			_batch.put_signal(StreetKit.unit("ball"), _kit.here() * StreetKit.sized(Vector3(0.22, 0.22, 0.1), Vector3(0, 3.82 - lamp * 0.31, -0.16)), LAMPS[lamp], lamp + (3 if k % 2 == 1 else 0))
		_kit.pop()


## Where a block's traffic lights stand, one at each corner that cars drive up to on their
## right, by that corner, facing them (-z): {corner: Transform3D}. Those at even corners
## are for the streets that run north to south.
static func signals(plan: CityPlan, at: Vector2i) -> Dictionary:
	var size := plan.size_of(at)
	var comes := [[at, true], [at + Vector2i(size.x - 1, 0), false], [at + Vector2i(size.x, size.y - 1), true], [at + Vector2i(0, size.y), false]]
	var heading := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]
	var stand := CityPlan.inset(plan.quad(at), 0.8, 0.8, 0.8, 0.8)
	var out := {}
	for k in 4:
		if plan.has_street(comes[k][0], comes[k][1]):
			out[k] = Transform3D(Basis(Vector3.UP, atan2(heading[k].x, heading[k].y)), Vector3(stand[k].x, GROUND, stand[k].y))
	return out


# --- The streets beside it --------------------------------------------------------------------

## The streets a block paints: those on its north and west sides, and the ones to its south
## and east that no other block has on those sides.
static func own_streets(plan: CityPlan, at: Vector2i) -> Array:
	return plan.streets_round(at).filter(func(one: Array) -> bool:
		var line: Vector2i = one[0]
		if plan.kind(line) == CityPlan.CITY:
			return plan.block_of(line) == at
		return plan.block_of(line + (Vector2i(-1, 0) if one[1] else Vector2i(0, -1))) == at)


## The green strips down the middle of its wide streets: [from, to].
static func medians(plan: CityPlan, at: Vector2i) -> Array:
	var out := []
	for one: Array in own_streets(plan, at):
		var line: Vector2i = one[0]
		if plan.width(line, one[1]) < AVENUE:
			continue
		var to := line + (Vector2i(0, 1) if one[1] else Vector2i(1, 0))
		var a := plan.node(line)
		var b := plan.node(to)
		var dir := (b - a).normalized()
		a += dir * (plan.mouth(line, to) + 5.5)
		b -= dir * (plan.mouth(to, line) + 1.5)
		if (b - a).dot(dir) > 6.0:
			out.append([Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y)])
	return out


## How many palms stand on one, all as far from one another.
static func palms(strip: Array) -> int:
	return maxi(1, roundi(strip[0].distance_to(strip[1]) / 11.0))


func _street(one: Array) -> void:
	if not _kit.takes(StreetKit.MAIN):
		return
	var line: Vector2i = one[0]
	var to := line + (Vector2i(0, 1) if one[1] else Vector2i(1, 0))
	var a := _plan.node(line)
	var dir := (_plan.node(to) - a).normalized()
	var wide := _plan.width(line, one[1])
	var turn := Basis(Vector3.UP, atan2(dir.x, dir.y))  # (z along the street)
	var begins := _plan.mouth(line, to)
	var ends := a.distance_to(_plan.node(to)) - _plan.mouth(to, line)
	if wide < AVENUE:
		var t := begins + 5.0
		while t < ends - 1.0:
			_paint(Vector2(0.14, 2.4), a + dir * t, turn, Content.color("road_line"))
			t += 5.0
	# The crossing, of paint that many have walked on.
	var over: Dictionary = _plan.crossing(line, one[1])
	var stripes := int(wide - 1.2)
	for k in stripes:
		_paint(Vector2(0.6, 3.0), over["at"] + Vector2(-dir.y, dir.x) * (k + 0.5 - stripes * 0.5), turn, Color("d4d4cd"))


func _down_the_middle() -> void:
	for strip: Array in medians(_plan, block["at"]):
		var from: Vector3 = strip[0]
		var way: Vector3 = strip[1] - from
		var long := way.length()
		var frame := Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), (strip[0] + strip[1]) * 0.5)
		var r := MEDIAN * 0.5 - 0.01
		_kit.put(CityShapes.extrude(CityShapes.plan(MEDIAN, long, [r, r, r, r]), 0.0, 0.15), frame, Color("b9b4a8"))
		_kit.put(CityShapes.extrude(CityShapes.plan(MEDIAN - 0.4, long - 0.4, [r - 0.2, r - 0.2, r - 0.2, r - 0.2]), 0.0, 0.165), frame, CityLots.GRASS, "foliage")
		for n in palms(strip):
			_kit.in_turn(_tree.bind(from + way * (n + 0.5) / palms(strip) + Vector3(0, 0.1, 0), way.normalized() * 0.3))


func _paint(size: Vector2, at: Vector2, turn: Basis, color: Color) -> void:
	_kit.put(StreetKit.unit("slab"), Transform3D(turn, Vector3(at.x, PAINT, at.y)) * Transform3D(Basis.from_scale(Vector3(size.x, 1, size.y)), Vector3.ZERO), color)


# --- Into the world -----------------------------------------------------------------------------

static func _sorting() -> MeshBatcher:
	var batch := MeshBatcher.new()
	batch.sorts = true
	return batch


func _hide() -> void:
	var hides := _kit.build_occluder()
	if hides:
		root.add_child(hides)


## A layer's mesh, a surface at a time: each is copied for the graphics card.
func _mesh(called: String, layer: int) -> void:
	var mesh := ArrayMesh.new()
	for piece: Array in _batch.pieces(layer):
		_kit.in_turn(MeshBatcher.add_piece.bind(mesh, piece))
	_kit.in_turn(_hang.bind(called, layer, mesh))


func _hang(called: String, layer: int, mesh: ArrayMesh) -> void:
	if mesh.get_surface_count() == 0:
		return
	var part := MeshInstance3D.new()
	part.name = called
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if layer == MeshBatcher.SHADE else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if layer == MeshBatcher.FINE:
		part.visibility_range_end = MeshBatcher.FINE_RANGE
	root.add_child(part)
