extends RefCounted
## Builds one block of a streamed city from what core/city_lots.gd says stands there, in
## steps small enough to spread over frames (step() until it says it is done): what it looks
## like, into one mesh for what is seen from down the street, one for the small things and
## one for the shadows. Each of the three can be asked for by itself: the small things of
## most blocks are never near enough to be seen. They are found out about with the walls all the
## same, and kept for when they are (make_small()): that is most of the work there is with them.
## (What is solid: core/city_solids.gd.)

const CityPlan := preload("res://core/city_plan.gd")
const CityLots := preload("res://core/city_lots.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const StreetKit := preload("res://core/street_kit.gd")
const Buildings := preload("res://core/city_buildings.gd")
const Rooftops := preload("res://core/rooftops.gd")
const Pieces := preload("res://core/city_pieces.gd")

const GROUND := CityPlan.CURB_HEIGHT
const CURB_RADIUS := 2.0
## The middle of the front of a traffic light, and how far apart its lamps are.
const SIGNAL_AT := Vector3(0, 3.5, -0.31)
const SIGNAL_EVERY := 0.31
const LAMPS := [Color("ff3b2f"), Color("ffc21a"), Color("2ee86a")]
## A strip of green down the middle of a street this wide.
const AVENUE := 16.0
const MEDIAN := 1.7
## So many parts of a building are put together in one step.
const PARTS := 40

var block: Dictionary
## What has been made so far: in the world once it is done.
var root := Node3D.new()

var _plan: CityPlan
var _kit: StreetKit
var _batch := _sorting()
var _steps: Array[Callable] = []
var _next := 0
var _asked := 0  # the layers that are to be made of it now
var _verges := false
var _turns := []  # (what one of the steps has left to be done bit by bit: StreetKit.turns)


## layers: which of MeshBatcher's to make (a bit for each); most: MeshBatcher.most.
func _init(lots: CityLots, p_block: Dictionary, ground_at: Callable, layers: int, most := 0) -> void:
	block = p_block
	_plan = lots.plan
	_verges = (lots.cfg.get("streets", {}).get("verges", []) as Array).has(block["district"])
	_asked = layers
	_batch.layers = layers | (1 << MeshBatcher.FINE if layers & 1 << MeshBatcher.MAIN else 0)
	_batch.most = most
	_batch.notes = true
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
	_steps.append(_down_the_middle)
	if layers & 1 << MeshBatcher.MAIN:
		_steps.append(_hide)
		_steps.append(_mesh.bind("Detail", MeshBatcher.MAIN))
	if layers & 1 << MeshBatcher.FINE:
		_steps.append(_mesh.bind("Fine", MeshBatcher.FINE))
	if layers & 1 << MeshBatcher.SHADE:
		_steps.append(_mesh.bind("Shade", MeshBatcher.SHADE))


## It is done and in the world, and what was found out about its small things is kept.
func put_away() -> void:
	for layer: int in [MeshBatcher.MAIN, MeshBatcher.SHADE]:
		_batch.forget(layer)


## Those are wanted now: another `root`, with nothing but them.
func make_small() -> void:
	_asked = 1 << MeshBatcher.FINE
	root = Node3D.new()
	_steps = [_mesh.bind("Fine", MeshBatcher.FINE)]
	_next = 0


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
	var noted := _noted_layer()
	if noted >= 0:
		_batch.put_noted(noted, PARTS)
	elif not _turns.is_empty():
		var turn: Array = _turns.pop_front()
		_kit.push(turn[0])
		(turn[1] as Callable).call()
		_kit.pop()
	elif _next < _steps.size():
		_steps[_next].call()
		_next += 1
	return _next >= _steps.size() and _turns.is_empty() and _noted_layer() < 0


## A layer that is wanted and of which parts are waiting to be put together, or -1.
func _noted_layer() -> int:
	for layer in 4:
		if _asked & 1 << layer and _batch.has_noted(layer):
			return layer
	return -1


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
					kit.ruko(lot["w"], lot["floors"], lot["name"], corner < 0, corner > 0, lot.get("walk_in", false), "", "room" if lot.has("room") else "hall" if kind == "hall" else "shutter", lot.get("trade", ""))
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
					_put_mass(kit, m)
			if kit.with_solids:
				Rooftops.firm(kit, [], Buildings.atop(lot))
	kit.pop()


## What of a mass one can bump into, what it hides, and what throws its shadow. (Where its
## corners are round or cut off it is two boxes, one across the other.)
static func _put_mass(kit: StreetKit, m: Dictionary) -> void:
	var size: Vector3 = m["size"]
	size.y = float(m.get("tall", size.y))
	var at: Vector3 = m["at"] + Vector3(0, size.y * 0.5, 0)
	var gone := Buildings.missing(m)
	kit.solid(size - Vector3(gone * 2.0, 0, 0), at)
	if gone > 0.0:
		kit.solid(size - Vector3(0, 0, gone * 2.0), at)
	if m.has("lid"):
		kit.solid_lid(m)
	if m.get("close", false):
		return
	if minf(size.x, size.z) - gone * 2.0 > 4.0:
		kit.occluder(size - Vector3(gone, 0, gone) * 2.0, at, 0.6)
	if minf(size.x, size.z) > 2.0 and not m.get("over", false) and kit.takes(StreetKit.SHADE):
		if gone > 0.0:
			kit.put(CityShapes.extrude(Buildings.outline(m, -0.15, 2), 0.0, size.y), Transform3D(Basis(), m["at"]), Color.WHITE, "paint", StreetKit.SHADE)
		else:
			kit.put(StreetKit.unit("box"), StreetKit.sized(size * Vector3(0.98, 1.0, 0.98), at), Color.WHITE, "paint", StreetKit.SHADE)
		if m.has("lid"):
			var lid := Buildings.lid_of(m, false)
			for part: int in [0, 2]:
				if not lid[part][0].is_empty():
					kit.put([lid[part][0], lid[part][1]], Transform3D(Basis(), m["at"] + Vector3(0, size.y, 0)), Color.WHITE, "paint", StreetKit.SHADE)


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


## Over how many others a piece of ground lies, as the nth of a block's.
static func level(ground: Array, n: int) -> int:
	return ground[3] if ground.size() > 3 else n


static func paving() -> Color:
	return Content.color("sidewalk").lerp(Color("d8cbb4"), 0.45)


func _floor() -> void:
	var middle := _plan.middle(block["at"])
	var at := Transform3D(Basis(), Vector3(middle.x, 0, middle.y))
	var plan := outline(_plan, block["at"])
	_kit.put(CityShapes.extrude(plan, 0.0, GROUND), at, paving())
	_kit.put(CityShapes.rim(plan, 0.2, 0.0, GROUND + 0.02, [Content.color("concrete").lightened(0.25)]), at, Color.WHITE)
	# (Low: the shade in the sun lies on it, and under the floors of the shops.)
	for n in block["grounds"].size():
		var ground: Array = block["grounds"][n]
		_kit.put(patch(ground[0], GROUND + 0.012 + 0.008 * level(ground, n)), Transform3D.IDENTITY, ground[1], ground[2])
	if block["shore"] == "" and _verges:
		_verge()
	if block["shore"] == "" and _kit.takes(StreetKit.FINE):
		_kit.put(_joints(), Transform3D.IDENTITY, paving().darkened(0.22), "paint", StreetKit.FINE)


## Grass along the kerb, in beds with a way through between them, before every door and drive
## as well ("verges" of the region's "city.streets": the districts that have it).
func _verge() -> void:
	const BED := 7.0
	const THROUGH := 1.5
	var open: Array[Vector3] = []  # (where, and to how far on either side as its y)
	for door: Vector3 in block["doors"]:
		open.append(Vector3(door.x, 1.8, door.z))
	for lot: Dictionary in block["lots"]:
		if lot["kind"] == "villa":
			var wing: Dictionary = Buildings.masses(lot)[1]
			var drive: Vector3 = lot["at"] * Vector3((wing["at"] as Vector3).x, 0, 0)
			open.append(Vector3(drive.x, minf((wing["size"] as Vector3).x - 0.9, 4.6) * 0.5 + 0.4, drive.z))
	var q: PackedVector2Array = block["quad"]
	for k in 4:
		var long := q[k].distance_to(q[(k + 1) % 4])
		var way := (q[(k + 1) % 4] - q[k]) / long
		var into := Vector2(-way.y, way.x)
		var gaps: Array[Vector2] = [Vector2(long - 4.0, INF)]
		for one in open:
			var off := Vector2(one.x, one.z) - q[k]
			if absf(off.dot(into)) < _plan.walk + 1.0:
				gaps.append(Vector2(off.dot(way) - one.y, off.dot(way) + one.y))
		gaps.sort_custom(func(one: Vector2, other: Vector2) -> bool: return one.x < other.x)
		var from := 4.0
		for gap in gaps:
			var beds := maxi(1, ceili((gap.x - from) / (BED + THROUGH)))
			var each := (gap.x - from - THROUGH * (beds - 1)) / beds
			for n in beds if each > 1.2 else 0:
				var a := q[k] + way * (from + n * (each + THROUGH)) + into * 0.24
				_kit.put(patch(PackedVector2Array([a, a + way * each, a + way * each + into, a + into]), GROUND + 0.014), Transform3D.IDENTITY, CityLots.GRASS, "foliage")
			from = maxf(from, gap.y)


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
	if _kit.takes(StreetKit.MAIN) or _kit.takes(StreetKit.FINE):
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
		_kit.put(CityShapes.keep(["signal pole"], _signal_pole), Transform3D.IDENTITY, Color("4a4f55"), "metal")
		_kit.put(CityShapes.keep(["signal foot"], _signal_foot), Transform3D.IDENTITY, Color("4a4f55"), "metal", StreetKit.FINE)
		_kit.put(CityShapes.keep(["signal head"], _signal_head), Transform3D.IDENTITY, Color("24272b"), "plastic")
		_kit.put(CityShapes.keep(["signal hoods"], _signal_hoods), Transform3D.IDENTITY, Color("24272b"), "plastic", StreetKit.FINE)
		for lamp in 3:
			_batch.put_signal(CityShapes.keep(["signal lens"], _signal_lens), _kit.here() * Transform3D(Basis(), Vector3(0, SIGNAL_AT.y + (1 - lamp) * SIGNAL_EVERY, SIGNAL_AT.z)), LAMPS[lamp], lamp + (3 if k % 2 == 1 else 0))
		_kit.pop()


## A round pole that gets thinner.
static func _signal_pole() -> Array:
	return CityShapes.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 4.12, 0)]), PackedFloat32Array([0.062, 0.048]), 8)


## Its foot, a cap on it, and two arms to what hangs in front.
static func _signal_foot() -> Array:
	var parts := [[CityShapes.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 0.34, 0), Vector3(0, 0.44, 0)]), PackedFloat32Array([0.11, 0.105, 0.062]), 8), Transform3D.IDENTITY, Color.WHITE],
		[CityShapes.tube(PackedVector3Array([Vector3(0, 4.12, 0), Vector3(0, 4.18, 0)]), PackedFloat32Array([0.048, 0.012]), 8), Transform3D.IDENTITY, Color.WHITE]]
	for y: float in [SIGNAL_AT.y - 0.34, SIGNAL_AT.y + 0.34]:
		parts.append([StreetKit.unit("rod"), StreetKit.sized(Vector3(0.05, 0.12, 0.05), Vector3(0, y, -0.08), Vector3(90, 0, 0)), Color.WHITE])
	return StreetKit.joined(parts).slice(0, 2)


## Round at the corners.
static func _signal_head() -> Array:
	var case := CityShapes.extrude(CityShapes.plan(0.36, 1.04, [0.15, 0.15, 0.15, 0.15], 3), -SIGNAL_AT.z - 0.19, -SIGNAL_AT.z - 0.01, true, true)
	return StreetKit.joined([[case, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, SIGNAL_AT.y, 0)), Color.WHITE]]).slice(0, 2)


## A hood over each of its lamps.
static func _signal_hoods() -> Array:
	var parts := []
	const STEPS := 7
	for lamp in 3:
		var hood := CityShapes.Sheet.new()
		var middle := Vector3(0, SIGNAL_AT.y + (lamp - 1) * SIGNAL_EVERY, SIGNAL_AT.z + 0.01)
		for k in STEPS:
			var p: Array[Vector3] = []
			var out: Array[Vector3] = []
			for step: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				# (From below one side over the top to the other, longest at the top.)
				var turn := lerpf(-0.45, PI + 0.45, (k + step.x) / STEPS)
				var n := Vector3(cos(turn), sin(turn), 0)
				p.append(middle + n * 0.132 + Vector3.FORWARD * step.y * lerpf(0.07, 0.19, clampf(sin(turn), 0.0, 1.0)))
				out.append(n)
			hood.quad(p, out)
			hood.quad(p, [-out[0], -out[1], -out[2], -out[3]] as Array[Vector3])
		parts.append([hood.shape(), Transform3D.IDENTITY, Color.WHITE])
	return StreetKit.joined(parts).slice(0, 2)


static func _signal_lens() -> Array:
	var sheet := CityShapes.Sheet.new()
	const AROUND := 10
	for k in AROUND:
		var a := Vector3(cos(TAU * k / AROUND), sin(TAU * k / AROUND), 0)
		var b := Vector3(cos(TAU * (k + 1) / AROUND), sin(TAU * (k + 1) / AROUND), 0)
		sheet.triangle(a * 0.115, b * 0.115, Vector3(0, 0, -0.03), Vector3.FORWARD)
	return sheet.shape()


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

## The streets that are a block's to furnish: those on its north and west sides, and the ones to
## its south and east that no other block has on those sides. (Their asphalt and what is painted
## on it: core/street_mesh.gd.)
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


## [Where it stands, which way it leans] of each of them.
static func palms_on(strip: Array) -> Array:
	var from: Vector3 = strip[0]
	var way: Vector3 = strip[1] - from
	var many := palms(strip)
	return range(many).map(func(n: int) -> Array: return [from + way * (n + 0.5) / many + Vector3(0, 0.1, 0), way.normalized() * 0.3])


func _down_the_middle() -> void:
	for strip: Array in medians(_plan, block["at"]):
		var from: Vector3 = strip[0]
		var way: Vector3 = strip[1] - from
		var long := way.length()
		var frame := Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), (strip[0] + strip[1]) * 0.5)
		var r := MEDIAN * 0.5 - 0.01
		_kit.put(CityShapes.rim(CityShapes.plan(MEDIAN, long, [r, r, r, r], 3), 0.2, 0.0, 0.15, [Color("b9b4a8")]), frame, Color("b9b4a8"))
		_kit.put(CityShapes.level(CityShapes.plan(MEDIAN - 0.4, long - 0.4, [r - 0.2, r - 0.2, r - 0.2, r - 0.2], 3), 0.16), frame, CityLots.GRASS, "foliage")
		for tree: Array in palms_on(strip):
			_kit.in_turn(_tree.bind(tree[0], tree[1]))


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
