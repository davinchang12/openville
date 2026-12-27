extends RefCounted
## Where a city's streets and blocks lie: pure geometry, no nodes, the same for everyone who
## asks (who walks round a block, which way a car turns, where the land is levelled, what the
## map shows). `CityPlan.of(cfg)` gives the plan of a region's "city" settings.
##
## A city is a sheet of lines: line i runs from north to south, line j from west to east,
## and where two cross is a node. Block (x, z) lies between lines x and x + 1 and lines z and
## z + 1. In the simple case ("blocks_x", "blocks_z") the lines are straight and a "cell"
## apart. A city with a "plan" says how wide each block and street is, bends the lines (so a
## seafront follows its coast and no two blocks are quite alike), and merges cells into
## bigger blocks. A bent line is still straight from node to node, so every block has four
## straight sides, and its corners come in one order everywhere:
##   0 (min x, min z)   1 (max x, min z)   2 (max x, max z)   3 (min x, max z)
## and side k runs from corner k to the next: 0 north, 1 east, 2 south, 3 west.

const CURB_HEIGHT := 0.15
## What a cell is. CITY: streets round it. SHORE: a promenade or a quay, with a street on its
## land side only. EDGE: the houses round a simple city, which nobody walks round.
const CITY := 0
const SHORE := 1
const EDGE := 2

## Metres between two entries of the outline's tables, and the side of a bucket of blocks.
const STEP := 4.0
const BUCKET := 32.0
## How far past a street's corner its crossing begins (m).
const PAST_CORNER := 2.0
## How wide a street is unless the city says otherwise (m).
const USUAL_WIDTH := 12.0
const KEPT_PLANS := 6
## Further in than this (m) nobody asks how far it is to the edge to the metre.
const DEEP := 40.0
## No place further than this from a node (m) is on the crossing there.
const CROSSING := 20.0

static var _made: Array = []  # [cfg, plan], newest first

## The first cell, and how many there are each way.
var first := Vector2i.ZERO
var across := 0
var down := 0
var walk := 3.0
## The blocks people can walk round, in order: CITY and SHORE.
var blocks: Array[Vector2i] = []
## Where the roads out begin: [{pos: Vector2, dir: Vector2}].
var gates: Array = []
## True for a city laid out by a "plan": built block by block as you come near.
var streamed := false
## A number for the settings it is laid out by (core/worked_out.gd).
var about := 0
var _wide_x := PackedFloat32Array()  # each line's street, 0 where there is none
var _wide_z := PackedFloat32Array()
var _nodes := PackedVector2Array()
var _kinds := PackedByteArray()  # by cell
var _districts := PackedStringArray()  # by cell
var _shores := PackedStringArray()  # by cell: "beach", "quay"..., "" inland
var _owners: Array[Vector2i] = []  # by cell: the block it is part of
var _sizes := {}  # Vector2i block -> Vector2i cells, where it is more than one
var _quads := {}  # Vector2i block -> PackedVector2Array of its four corners at the kerb
var _buckets := {}  # Vector2i -> Array of blocks
var _crossings := {}  # Vector2i (buckets) -> Array of the nodes within CROSSING of any of it
var _arms := {}  # node -> [[the way a street leaves it, how far its mouth is]...], once asked for
# The city's outline: its west and east edge by z, its north and south edge by x.
var _west := PackedFloat32Array()
var _east := PackedFloat32Array()
var _north := PackedFloat32Array()
var _south := PackedFloat32Array()
var _box := Rect2()
var _deep := Rect2()  # every place in it is more than DEEP from the outline
# What the water's edge is like along each of those (x: how much of a beach, y: of a deep
# quay), an entry to every STEP metres as they are.
var _edges := {}  # &"east"... -> PackedVector2Array


static func of(cfg: Dictionary) -> RefCounted:
	for one: Array in _made:
		if is_same(one[0], cfg):
			return one[1]
	var plan: RefCounted = load("res://core/city_plan.gd").new()
	plan._lay(cfg)
	_keep(cfg, plan)
	return plan


## `copy` is the same city as `cfg` (a duplicate with a setting that is not its plan's).
static func share(cfg: Dictionary, copy: Dictionary) -> void:
	_keep(copy, of(cfg))


static func _keep(cfg: Dictionary, plan: RefCounted) -> void:
	_made.push_front([cfg, plan])
	if _made.size() > KEPT_PLANS:
		_made.pop_back()


# --- Laying it out --------------------------------------------------------------------------

func _lay(cfg: Dictionary) -> void:
	walk = float(cfg.get("sidewalk_width", 3.0))
	about = hash([walk, cfg.get("plan", cfg)])
	if cfg.has("plan"):
		_lay_plan(cfg["plan"])
	else:
		_lay_grid(cfg)
	for x in range(first.x, first.x + across):
		for z in range(first.y, first.y + down):
			var at := Vector2i(x, z)
			if _owners[_cell(at)] != at:
				continue
			_quads[at] = _quad(at)
			if _kinds[_cell(at)] != EDGE:
				blocks.append(at)
			var box := Rect2(_quads[at][0], Vector2.ZERO)
			for corner: Vector2 in _quads[at]:
				box = box.expand(corner)
			for bx in range(floori(box.position.x / BUCKET), floori(box.end.x / BUCKET) + 1):
				for bz in range(floori(box.position.y / BUCKET), floori(box.end.y / BUCKET) + 1):
					if not _buckets.has(Vector2i(bx, bz)):
						_buckets[Vector2i(bx, bz)] = []
					_buckets[Vector2i(bx, bz)].append(at)
	for x in range(first.x, first.x + across + 1):
		for z in range(first.y, first.y + down + 1):
			var at := node(Vector2i(x, z)) / BUCKET
			var far := CROSSING / BUCKET
			for bx in range(floori(at.x - far), floori(at.x + far) + 1):
				for bz in range(floori(at.y - far), floori(at.y + far) + 1):
					_crossings.get_or_add(Vector2i(bx, bz), []).append(Vector2i(x, z))
	var from := Vector2(_furthest(_west, 1.0), _furthest(_north, 1.0)) + Vector2.ONE * DEEP
	var to := Vector2(-_furthest(_east, -1.0), -_furthest(_south, -1.0)) - Vector2.ONE * DEEP
	if from.x < to.x and from.y < to.y:
		_deep = Rect2(from, to - from)


## The furthest in that one side of the outline comes.
static func _furthest(side: PackedFloat32Array, way: float) -> float:
	var out := -INF
	for at in side:
		out = maxf(out, at * way)
	return out


## "blocks_x" by "blocks_z" blocks between straight streets, and a ring of EDGE ones.
func _lay_grid(cfg: Dictionary) -> void:
	var road := float(cfg.get("road_width", 12.0))
	var cell := float(cfg.get("block_size", 40.0)) + road
	var inside := Vector2i(int(cfg.get("blocks_x", 3)), int(cfg.get("blocks_z", 3)))
	first = Vector2i(-1, -1)
	across = inside.x + 2
	down = inside.y + 2
	_wide_x.resize(across + 1)
	_wide_x.fill(road)
	_wide_z.resize(down + 1)
	_wide_z.fill(road)
	for x in range(-1, inside.x + 2):
		for z in range(-1, inside.y + 2):
			_nodes.append(Vector2(x, z) * cell)
	for x in range(-1, inside.x + 1):
		for z in range(-1, inside.y + 1):
			_kinds.append(CITY if x >= 0 and z >= 0 and x < inside.x and z < inside.y else EDGE)
			_districts.append("")
			_shores.append("")
			_owners.append(Vector2i(x, z))
	var corner := Vector2.ONE * (road * 0.5 - cell)
	_outline(Rect2(corner, Vector2(across, down) * cell - Vector2.ONE * road))
	var middle := Vector2(roundi(inside.x / 2.0), roundi(inside.y / 2.0)) * cell
	gates = [
		{"pos": Vector2(middle.x, _box.position.y), "dir": Vector2(0, -1)},
		{"pos": Vector2(middle.x, _box.end.y), "dir": Vector2(0, 1)},
		{"pos": Vector2(_box.position.x, middle.y), "dir": Vector2(-1, 0)},
		{"pos": Vector2(_box.end.x, middle.y), "dir": Vector2(1, 0)},
	]


## plan: {first: [x, z], columns: {blocks: [width...], streets: [width...]}, rows: the same,
## bend: {x: [how far each line j moves the nodes on it east], z: [each line i, south],
## lean: how much of the first there is at the western end}, map: [a letter for each cell,
## a string for each row], legend: {letter: {district, shore}}, merge: [[x, z, across, down]],
## gates: [{line: [i, j], dir: [x, z]}]}. Block (0, 0)'s low corner is node (0, 0), at the
## origin.
func _lay_plan(plan: Dictionary) -> void:
	streamed = true
	first = Vector2i(int(plan["first"][0]), int(plan["first"][1]))
	_wide_x = PackedFloat32Array(plan["columns"]["streets"])
	_wide_z = PackedFloat32Array(plan["rows"]["streets"])
	across = _wide_x.size() - 1
	down = _wide_z.size() - 1
	var xs := _lines(plan["columns"]["blocks"], _wide_x, -first.x)
	var zs := _lines(plan["rows"]["blocks"], _wide_z, -first.y)
	var bend: Dictionary = plan.get("bend", {})
	var east: Array = bend.get("x", [])
	var south: Array = bend.get("z", [])
	var lean := float(bend.get("lean", 1.0))
	for i in across + 1:
		for j in down + 1:
			var moved := Vector2(xs[i], zs[j])
			if not east.is_empty():
				moved.x += float(east[j]) * lerpf(lean, 1.0, float(i) / across)
			if not south.is_empty():
				moved.y += float(south[i])
			_nodes.append(moved)
	var map: Array = plan["map"]
	var legend: Dictionary = plan["legend"]
	for i in across:
		for j in down:
			var what: Dictionary = legend[String(map[j])[i]]
			_kinds.append(SHORE if what.has("shore") else CITY)
			_districts.append(String(what["district"]))
			_shores.append(String(what.get("shore", "")))
			_owners.append(first + Vector2i(i, j))
	for one: Array in plan.get("merge", []):
		_merge(Vector2i(int(one[0]), int(one[1])), Vector2i(int(one[2]), int(one[3])))
	_outline_of_nodes()
	_edges_of_shores()
	for one: Dictionary in plan.get("gates", []):
		var line := Vector2i(int(one["line"][0]), int(one["line"][1]))
		var way := Vector2(float(one["dir"][0]), float(one["dir"][1]))
		var at := node(line)
		# (Out to the edge of the city, along the street that leads there.)
		if way.x != 0.0:
			at.x = _along(_west if way.x < 0.0 else _east, at.y - _box.position.y)
		else:
			at.y = _along(_north if way.y < 0.0 else _south, at.x - _box.position.x)
		gates.append({"pos": at, "dir": way})


## Where the lines lie before they are bent: blocks and streets side by side, line `zero`
## at 0.
static func _lines(widths: Array, streets: PackedFloat32Array, zero: int) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0])
	for k in widths.size():
		out.append(out[k] + streets[k] * 0.5 + float(widths[k]) + streets[k + 1] * 0.5)
	var base := out[zero]
	for k in out.size():
		out[k] -= base
	return out


## One block out of several cells. The nodes along its sides move onto the straight line
## between its corners, and the streets across it are gone.
func _merge(at: Vector2i, size: Vector2i) -> void:
	_sizes[at] = size
	for x in size.x:
		for z in size.y:
			_owners[_cell(at + Vector2i(x, z))] = at
	for x in range(1, size.x):
		for z: int in [0, size.y]:
			_nodes[_node(at + Vector2i(x, z))] = node(at + Vector2i(0, z)).lerp(node(at + Vector2i(size.x, z)), float(x) / size.x)
	for z in range(1, size.y):
		for x: int in [0, size.x]:
			_nodes[_node(at + Vector2i(x, z))] = node(at + Vector2i(x, 0)).lerp(node(at + Vector2i(x, size.y)), float(z) / size.y)


func _quad(at: Vector2i) -> PackedVector2Array:
	var size := size_of(at)
	var corners := PackedVector2Array([node(at), node(at + Vector2i(size.x, 0)), node(at + size), node(at + Vector2i(0, size.y))])
	var streets_by := [_wide_z[at.y - first.y], _wide_x[at.x + size.x - first.x], _wide_z[at.y + size.y - first.y], _wide_x[at.x - first.x]]
	if streamed:
		# (Where no street runs, a promenade goes on from one block to the next.)
		var lines := [[at, false], [at + Vector2i(size.x, 0), true], [at + Vector2i(0, size.y), false], [at, true]]
		for k in 4:
			if not has_street(lines[k][0], lines[k][1]):
				streets_by[k] = 0.0
	return inset(corners, streets_by[0] * 0.5, streets_by[1] * 0.5, streets_by[2] * 0.5, streets_by[3] * 0.5)


## A four-sided piece of ground with each side moved in (north, east, south, west).
static func inset(quad: PackedVector2Array, north: float, east: float, south: float, west: float) -> PackedVector2Array:
	var by: Array[float] = [north, east, south, west]
	var from := PackedVector2Array()
	var dir := PackedVector2Array()
	for k in 4:
		var d := (quad[(k + 1) % 4] - quad[k]).normalized()
		dir.append(d)
		from.append(quad[k] + Vector2(-d.y, d.x) * by[k])
	var out := PackedVector2Array()
	for k in 4:
		var met: Variant = Geometry2D.line_intersects_line(from[k], dir[k], from[(k + 3) % 4], dir[(k + 3) % 4])
		out.append(met if met != null else quad[k])
	return out


# --- The outline ----------------------------------------------------------------------------

func _outline(rect: Rect2) -> void:
	_box = rect
	_west = PackedFloat32Array([rect.position.x])
	_east = PackedFloat32Array([rect.end.x])
	_north = PackedFloat32Array([rect.position.y])
	_south = PackedFloat32Array([rect.end.y])


## The outer lines and half of the streets that run along them.
func _outline_of_nodes() -> void:
	var last := first + Vector2i(across, down)
	_box = Rect2(node(first), Vector2.ZERO)
	for at in _nodes:
		_box = _box.expand(at)
	_box = _box.grow(maxf(maxf(_wide_x[0], _wide_x[across]), maxf(_wide_z[0], _wide_z[down])) * 0.5)
	for t in int(_box.size.y / STEP) + 2:
		var z := _box.position.y + t * STEP
		_west.append(_line_at(first.x, z, true) - _wide_x[0] * 0.5)
		_east.append(_line_at(last.x, z, true) + _wide_x[across] * 0.5)
	for t in int(_box.size.x / STEP) + 2:
		var x := _box.position.x + t * STEP
		_north.append(_line_at(first.y, x, false) - _wide_z[0] * 0.5)
		_south.append(_line_at(last.y, x, false) + _wide_z[down] * 0.5)


## How far to each side of a place one kind of shore turns into the next (entries).
const SHORE_BLUR := 4

func _edges_of_shores() -> void:
	var last := first + Vector2i(across - 1, down - 1)
	for side: StringName in [&"west", &"east", &"north", &"south"]:
		var upright := side == &"west" or side == &"east"
		var sharp := PackedVector2Array()
		var cell := first.y if upright else first.x
		for t in (_east if upright else _south).size():
			var at := (_box.position.y if upright else _box.position.x) + t * STEP
			var line := (last.x if side == &"east" else first.x) if upright else (last.y if side == &"south" else first.y)
			while cell < (last.y if upright else last.x):
				var next := node(Vector2i(line + (1 if side == &"east" else 0), cell + 1) if upright else Vector2i(cell + 1, line + (1 if side == &"south" else 0)))
				if at <= (next.y if upright else next.x):
					break
				cell += 1
			var kind_of := shore(Vector2i(line, cell) if upright else Vector2i(cell, line))
			sharp.append(Vector2(float(kind_of == "beach"), float(kind_of == "quay" or kind_of == "marina")))
		var soft := PackedVector2Array()
		for t in sharp.size():
			var sum := Vector2.ZERO
			for k in range(-SHORE_BLUR, SHORE_BLUR + 1):
				sum += sharp[clampi(t + k, 0, sharp.size() - 1)]
			soft.append(sum / (SHORE_BLUR * 2 + 1))
		_edges[side] = soft


## What the shore nearest to a place at the city's edge is like: x, how much of a beach;
## y, of a quay with deep water at it; both 0 where the city ends in fields.
func edge(x: float, z: float) -> Vector2:
	if _edges.is_empty():
		return Vector2.ZERO
	var row := z - _box.position.y
	var column := x - _box.position.x
	var out := [x - _along(_east, row), _along(_west, row) - x, _along(_north, column) - z, z - _along(_south, column)]
	var most := 0
	for k in 4:
		if out[k] > out[most]:
			most = k
	var table: PackedVector2Array = _edges[[&"east", &"west", &"north", &"south"][most]]
	return table[clampi(roundi((row if most < 2 else column) / STEP), 0, table.size() - 1)]


## Where line i is at a z (or line j at an x), straight on past its ends.
func _line_at(line: int, at: float, upright: bool) -> float:
	var count := down if upright else across
	for k in count:
		var a := node(Vector2i(line, first.y + k) if upright else Vector2i(first.x + k, line))
		var b := node(Vector2i(line, first.y + k + 1) if upright else Vector2i(first.x + k + 1, line))
		if not upright:
			a = Vector2(a.y, a.x)
			b = Vector2(b.y, b.x)
		if at <= b.y or k == count - 1:
			return lerpf(a.x, b.x, clampf((at - a.y) / (b.y - a.y), 0.0, 1.0))
	return 0.0


static func _along(table: PackedFloat32Array, metres: float) -> float:
	var k := metres / STEP
	if k <= 0.0 or table.size() == 1:
		return table[0]
	var low := int(k)
	return lerpf(table[low], table[low + 1], k - low) if low + 1 < table.size() else table[table.size() - 1]


## A cell's piece of ground, half of the streets round it included.
func cell_ground(cell: Vector2i) -> PackedVector2Array:
	var last := first + Vector2i(across, down)
	var out := PackedVector2Array()
	for line: Vector2i in [cell, cell + Vector2i(1, 0), cell + Vector2i.ONE, cell + Vector2i(0, 1)]:
		var at := node(line)
		# (The outermost streets are half outside the lines.)
		if line.x == first.x or line.x == last.x:
			at.x += width(line, true) * (-0.5 if line.x == first.x else 0.5)
		if line.y == first.y or line.y == last.y:
			at.y += width(line, false) * (-0.5 if line.y == first.y else 0.5)
		out.append(at)
	return out


## The box the city lies in.
func bounds() -> Rect2:
	return _box


## How far outside the city a place is (m); inside, less than 0: how far in from its edge
## (more than DEEP in, at least that far).
func gap(x: float, z: float) -> float:
	if _deep.has_point(Vector2(x, z)):
		return -DEEP - minf(minf(x - _deep.position.x, _deep.end.x - x), minf(z - _deep.position.y, _deep.end.y - z))
	var past_x := maxf(_box.position.x - x, x - _box.end.x)
	var past_z := maxf(_box.position.y - z, z - _box.end.y)
	if past_x < 100.0 and past_z < 100.0:  # (further off the box itself will do)
		var row := z - _box.position.y
		var column := x - _box.position.x
		past_x = maxf(_along(_west, row) - x, x - _along(_east, row))
		past_z = maxf(_along(_north, column) - z, z - _along(_south, column))
	if past_x <= 0.0 and past_z <= 0.0:
		return maxf(past_x, past_z)
	return Vector2(maxf(past_x, 0.0), maxf(past_z, 0.0)).length()


func in_city(x: float, z: float) -> bool:
	return _box.has_point(Vector2(x, z)) and gap(x, z) <= 0.0


# --- Blocks ---------------------------------------------------------------------------------

func _cell(at: Vector2i) -> int:
	return (at.x - first.x) * down + at.y - first.y


func _node(line: Vector2i) -> int:
	return (line.x - first.x) * (down + 1) + line.y - first.y


## Where lines i and j cross.
func node(line: Vector2i) -> Vector2:
	return _nodes[_node(line)]


func has_cell(at: Vector2i) -> bool:
	return at.x >= first.x and at.y >= first.y and at.x < first.x + across and at.y < first.y + down


## CITY, SHORE or EDGE; -1 outside the city.
func kind(at: Vector2i) -> int:
	return _kinds[_cell(at)] if has_cell(at) else -1


## Can people walk round this block?
func walkable(at: Vector2i) -> bool:
	return _quads.has(at) and _kinds[_cell(at)] != EDGE


## The block a cell is part of.
func block_of(cell: Vector2i) -> Vector2i:
	return _owners[_cell(cell)] if has_cell(cell) else cell


func size_of(block: Vector2i) -> Vector2i:
	return _sizes.get(block, Vector2i.ONE)


func district(block: Vector2i) -> String:
	return _districts[_cell(block)] if has_cell(block) else ""


func shore(block: Vector2i) -> String:
	return _shores[_cell(block)] if has_cell(block) else ""


## A block's four corners, at the kerb.
func quad(block: Vector2i) -> PackedVector2Array:
	return _quads[block]


## The cell across a side of a block.
func beside(block: Vector2i, side: int) -> Vector2i:
	var size := size_of(block)
	match side:
		0: return block + Vector2i(0, -1)
		1: return block + Vector2i(size.x, 0)
		2: return block + Vector2i(0, size.y)
	return block + Vector2i(-1, 0)


func middle(block: Vector2i) -> Vector2:
	var q: PackedVector2Array = _quads[block]
	return (q[0] + q[1] + q[2] + q[3]) * 0.25


## The four corners of the round people walk, `lane` metres in from the kerb.
func ring(block: Vector2i, lane: float) -> Array[Vector3]:
	var q := inset(_quads[block], lane, lane, lane, lane)
	return [Vector3(q[0].x, CURB_HEIGHT, q[0].y), Vector3(q[1].x, CURB_HEIGHT, q[1].y), Vector3(q[2].x, CURB_HEIGHT, q[2].y), Vector3(q[3].x, CURB_HEIGHT, q[3].y)]


static func inside(q: PackedVector2Array, p: Vector2) -> bool:
	for k in 4:
		if (q[(k + 1) % 4] - q[k]).cross(p - q[k]) < 0.0:
			return false
	return true


## The block a place is on (its sidewalk included), or Vector2i.MAX: on a street, or outside.
func block_at(p: Vector2) -> Vector2i:
	for at: Vector2i in _buckets.get(Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET)), []):
		if inside(_quads[at], p):
			return at
	return Vector2i.MAX


## The block people walk round that is nearest a place.
func nearest_block(p: Vector2) -> Vector2i:
	var near := {}
	var bucket := Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET))
	for x in range(-1, 2):
		for z in range(-1, 2):
			for at: Vector2i in _buckets.get(bucket + Vector2i(x, z), []):
				near[at] = true
	var found := _nearest_of(near.keys(), p)
	# (Nothing as near as the next bucket: it could be any of them.)
	return found if found != Vector2i.MAX and distance(found, p) < BUCKET else _nearest_of(blocks, p)


func _nearest_of(list: Array, p: Vector2) -> Vector2i:
	var best := Vector2i.MAX
	var least := INF
	for at: Vector2i in list:
		if _kinds[_cell(at)] != EDGE:
			var off := distance(at, p)
			if off < least:
				least = off
				best = at
	return best


## The blocks people can walk round that come within so many metres of a place.
func blocks_near(p: Vector2, metres: float) -> Array[Vector2i]:
	var found := {}
	var reach := ceili(metres / BUCKET)
	var bucket := Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET))
	for x in range(-reach, reach + 1):
		for z in range(-reach, reach + 1):
			for at: Vector2i in _buckets.get(bucket + Vector2i(x, z), []):
				found[at] = true
	var out: Array[Vector2i] = []
	for at: Vector2i in found:
		if walkable(at) and distance(at, p) < metres:
			out.append(at)
	return out


## The spot on the pavement nearest a place.
func pavement(p: Vector2, in_from_kerb := 1.5) -> Vector2:
	var q := inset(_quads[nearest_block(p)], in_from_kerb, in_from_kerb, in_from_kerb, in_from_kerb)
	var best := q[0]
	for k in 4:
		var on := Geometry2D.get_closest_point_to_segment(p, q[k], q[(k + 1) % 4])
		if on.distance_squared_to(p) < best.distance_squared_to(p):
			best = on
	return best


## How far a place is from a block (0 on it).
func distance(block: Vector2i, p: Vector2) -> float:
	var q: PackedVector2Array = _quads[block]
	if inside(q, p):
		return 0.0
	var least := INF
	for k in 4:
		least = minf(least, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, q[k], q[(k + 1) % 4])))
	return sqrt(least)


## How high the ground is: sidewalks are raised, streets are not.
func ground_height(pos: Vector3) -> float:
	return CURB_HEIGHT if block_at(Vector2(pos.x, pos.z)) != Vector2i.MAX else 0.0


## The district a place is in ("" outside the city): the nearest block's, so a street
## belongs to one side or the other.
func district_at(pos: Vector3) -> String:
	if not in_city(pos.x, pos.z):
		return ""
	var at := nearest_block(Vector2(pos.x, pos.z))
	return district(at) if at != Vector2i.MAX else ""


# --- Streets --------------------------------------------------------------------------------

## Is there a street from a node to the next one east (`upright` false) or south (true)?
func has_street(from: Vector2i, upright: bool) -> bool:
	if (_wide_x[from.x - first.x] if upright else _wide_z[from.y - first.y]) <= 0.0:
		return false
	var one := from + (Vector2i(-1, 0) if upright else Vector2i(0, -1))
	if kind(one) != CITY and kind(from) != CITY:
		return false
	return not (has_cell(one) and has_cell(from) and block_of(one) == block_of(from))


## How wide the street along a line is.
func width(from: Vector2i, upright: bool) -> float:
	return _wide_x[from.x - first.x] if upright else _wide_z[from.y - first.y]


## The streets round a block, each as [node, upright].
func streets_round(block: Vector2i) -> Array:
	var size := size_of(block)
	var out := []
	for x in size.x:
		for z: int in [0, size.y]:
			if has_street(block + Vector2i(x, z), false):
				out.append([block + Vector2i(x, z), false])
	for z in size.y:
		for x: int in [0, size.x]:
			if has_street(block + Vector2i(x, z), true):
				out.append([block + Vector2i(x, z), true])
	return out


## The spot at the side of the nearest street to a place, on the place's side of it: where
## a car stops for it.
func curbside(p: Vector2, off := 2.8) -> Vector2:
	var best := p
	var least := INF
	var near := streets_round(nearest_block(p))
	if near.is_empty():  # (the tip of a promenade, out past the last street)
		for block in blocks_near(p, 60.0):
			near.append_array(streets_round(block))
	for one: Array in near:
		var to: Vector2i = one[0] + (Vector2i(0, 1) if one[1] else Vector2i(1, 0))
		var a := node(one[0])
		var b := node(to)
		# (Between the corners at its ends: beside the middle of a bend there is a pavement.)
		var on := Geometry2D.get_closest_point_to_segment(p, a.move_toward(b, mouth(one[0], to)), b.move_toward(a, mouth(to, one[0])))
		var gap := on.distance_squared_to(p)
		if gap < least:
			least = gap
			var way := (b - a).normalized()
			var side := Vector2(-way.y, way.x)
			best = on + side * signf(side.dot(p - on)) * (off + (width(one[0], one[1]) - USUAL_WIDTH) * 0.1)
	return best


## Every street from one node to the next: [node, upright].
func streets() -> Array:
	var out := []
	for x in range(first.x, first.x + across + 1):
		for z in range(first.y, first.y + down + 1):
			if x < first.x + across and has_street(Vector2i(x, z), false):
				out.append([Vector2i(x, z), false])
			if z < first.y + down and has_street(Vector2i(x, z), true):
				out.append([Vector2i(x, z), true])
	return out


## The nodes a street reaches: east, west, south, north.
func next_to(line: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if line.x < first.x + across and has_street(line, false):
		out.append(line + Vector2i(1, 0))
	if line.x > first.x and has_street(line - Vector2i(1, 0), false):
		out.append(line - Vector2i(1, 0))
	if line.y < first.y + down and has_street(line, true):
		out.append(line + Vector2i(0, 1))
	if line.y > first.y and has_street(line - Vector2i(0, 1), true):
		out.append(line - Vector2i(0, 1))
	return out


## The node whose crossing of streets a place is on, or Vector2i.MAX.
func junction_at(p: Vector2) -> Vector2i:
	for line: Vector2i in _crossings.get(Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET)), []):
		var off := p - node(line)
		if off.length_squared() > CROSSING * CROSSING:
			continue
		var arms := _arms_of(line)
		if arms.size() < 2:
			continue
		if arms.all(func(arm: Array) -> bool: return (arm[0] as Vector2).dot(off) < float(arm[1])):
			return line
	return Vector2i.MAX


func _arms_of(line: Vector2i) -> Array:
	if not _arms.has(line):
		_arms[line] = next_to(line).map(func(way: Vector2i) -> Array: return [(node(way) - node(line)).normalized(), mouth(line, way)])
	return _arms[line]


## How far from the middle of a node the corners at it reach along a street that leaves it
## for `to`: from there on there is a kerb on both sides.
func mouth(at: Vector2i, to: Vector2i) -> float:
	var here := node(at)
	var dir := (node(to) - here).normalized()
	var upright := at.x == to.x
	var half := width(at if at < to else to, upright) * 0.5
	var out := 0.0
	for other in next_to(at):
		if other == to:
			continue
		var d := (node(other) - here).normalized()
		var turn := absf(dir.cross(d))
		if turn > 0.3:
			var across_half := width(at if at < other else other, at.x == other.x) * 0.5
			out = maxf(out, across_half / turn + half * absf(dir.dot(d)) / turn)
	return out if out > 0.0 else half


## The crossing over a street, near the node it leaves to the south or the east: its middle,
## the way the street runs there, and half of its width; {} where there is no street.
func crossing(from: Vector2i, upright: bool) -> Dictionary:
	if not has_cell(from) and not has_cell(from - (Vector2i(1, 0) if upright else Vector2i(0, 1))) or not has_street(from, upright):
		return {}
	var to := from + (Vector2i(0, 1) if upright else Vector2i(1, 0))
	var here := node(from)
	var dir := (node(to) - here).normalized()
	return {"at": here + dir * (mouth(from, to) + PAST_CORNER), "dir": dir, "half": width(from, upright) * 0.5}


## The crossings that can be reached from a corner of a block: [the block over there, the
## point at the kerb, the point on the other side, the axis its street's traffic light is on].
func crossings_at(block: Vector2i, corner: int) -> Array:
	var size := size_of(block)
	var out := []
	match corner:
		0:
			_over(out, block, block + Vector2i(-1, 0), block, true, -1.0)
			_over(out, block, block + Vector2i(0, -1), block, false, 1.0)
		1:
			_over(out, block, block + Vector2i(size.x, 0), block + Vector2i(size.x, 0), true, 1.0)
		3:
			_over(out, block, block + Vector2i(0, size.y), block + Vector2i(0, size.y), false, -1.0)
	return out


## side: which way over the street it goes, along `dir` turned to the left of it.
func _over(out: Array, block: Vector2i, to: Vector2i, from: Vector2i, upright: bool, side: float) -> void:
	if not has_cell(to) or not walkable(block_of(to)) or block_of(to) == block:
		return
	var place := crossing(from, upright)
	if place.is_empty():
		return
	var way := Vector2(place["dir"].y, -place["dir"].x) * side
	var near: Vector2 = place["at"] - way * (float(place["half"]) + 0.4)
	var far: Vector2 = place["at"] + way * (float(place["half"]) + 0.6)
	out.append([block_of(to), Vector3(near.x, CURB_HEIGHT, near.y), Vector3(far.x, CURB_HEIGHT, far.y), "z" if upright else "x"])
