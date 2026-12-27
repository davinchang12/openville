extends RefCounted
## Towns, villages and the roads that link them to the city, generated once from the
## region's "world.settlements" settings. Deterministic: the same seed gives the same
## network, so saves never store it.
##
## - Settlements sit on flat, dry ground away from the city and from each other.
## - Roads link the city and every settlement: a minimum spanning tree plus one loop.
##   Each road is an A* path over a coarse grid that avoids steep ground and water, then it
##   is smoothed, resampled every STEP meters and graded so no stretch is steeper than
##   MAX_GRADE. Where a road has to cross water it runs on a raised causeway. Where a road
##   joins one built earlier it takes that road's surface, which can make the last few meters
##   of the joining road steeper (up to MERGE_GRADE).
## - WorldGen.height() asks surface() so the ground eases into every road.

const GRID := 24.0
const STEP := 8.0
const BUCKET := 64.0
const HALF_WIDTH := 4.5
## The ground is level with the road this far beyond its edge, then eases back to nature.
const SHOULDER := 2.0
const BLEND := 14.0
const MAX_GRADE := 0.10
## Extra cost of a 45° turn on the A* grid, in grid steps; it grows with the square of the
## angle, so sharp turns are rare and U-turns almost never happen.
const TURN_COST := 0.35
const MERGE_GRADE := 0.15
## Bridge decks stay at least this far above the sea.
const DECK_CLEARANCE := 2.5
## Road points in a row under water that make a bridge, and how far it reaches onto land.
const MIN_SPAN := 3
const ABUTMENT := 2
## The city's streets are at y = 0; roads leave a gate at that level.
const GATE_HEIGHT := 0.0
const KINDS := {
	"town": {"radius": 110.0, "flatness": 12.0, "city_gap": 700.0},
	"village": {"radius": 65.0, "flatness": 9.0, "city_gap": 500.0},
}

## {name, kind, center: Vector2, radius, height}
var settlements: Array[Dictionary] = []
## City gates first, then settlement centers.
var nodes: Array[Vector2] = []
## {a, b: node indices, points: PackedVector3Array (y is the road surface),
##  deck: PackedByteArray (1 where the point is on a bridge)}
var edges: Array[Dictionary] = []

## Level roadside pads for gas stations: {center: Vector3 (y = road surface), forward,
## side: Vector3}, one just outside each town and one on the way out of the city.
var pads: Array[Dictionary] = []
const PAD_SIZE := Vector2(18.0, 14.0)  # along the road, across it
const PAD_BLEND := 10.0
var _pad_data := PackedFloat32Array()  # center x, z, forward x, z, half along, half across, height, blend

## Larger level yards the region asks for ("world.yards": {id: {"size": [along the road,
## away from it] (m), "from": [nearest, furthest] (m from the city's edge)}}): id ->
## {center: Vector3 (y = its ground), forward (along the road), side (away from it), size:
## Vector2}. A base, a customs yard, a landing pad (core/zones.gd, core/helipads.gd).
var yards: Dictionary = {}
const YARD_BLEND := 26.0
## How far a yard's front stands off the road's edge (m), and how much its ground may be
## cut or filled (m).
const YARD_SETBACK := 7.0
const YARD_CUT := 7.0
## No nearer to the water than this (m): the beach stays a beach.
const YARD_INLAND := 35.0
## The road may climb this far from the yard's level along its front (m): the flattest
## stretch there is, if need be a steeper one.
const YARD_FRONT := [1.0, 2.0, 4.0]
## Right along its edge the ground is the yard's within this much (m), road or no road.
const YARD_EDGE := 3.0
const YARD_NEAR := 24.0
## Where the yards begin in _pad_data.
var _yards_from := 0

var _gen: RefCounted
## Settlement x, z, radius, height, packed for the hot path in shape().
var _towns := PackedFloat32Array()
var _seg_a := PackedVector3Array()
var _seg_b := PackedVector3Array()
var _seg_deck := PackedByteArray()  # 1: the segment is a bridge deck (the ground keeps out)
var _index: Dictionary = {}  # Vector2i bucket -> PackedInt32Array of segment ids
## The same index flattened for the hot path: bucket b's segments are
## _flat_ids[_flat_start[b] .. _flat_start[b + 1]).
var _flat_start := PackedInt32Array()
var _flat_ids := PackedInt32Array()
var _flat_origin := Vector2i.ZERO
var _flat_side := 0


## Whose land it lies on.
func of(gen: RefCounted) -> void:
	_gen = gen


## gates: [{pos: Vector2, dir: Vector2}] where city roads reach the edge of the city.
func build(settings: Dictionary, gates: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(settings.get("seed", 1)) + 17
	_pick_settlements(settings, rng)
	var usable_gates: Array = []
	for gate in gates:
		var out: Vector2 = gate["pos"] + gate["dir"] * 160.0
		if _gen.land(out.x, out.y) > 0.6:
			usable_gates.append(gate)
	for gate in usable_gates:
		nodes.append(gate["pos"])
	for s in settlements:
		nodes.append(s["center"])
	if usable_gates.is_empty():
		return
	for link in _links(usable_gates.size()):
		var a: int = link[0]
		var b: int = link[1]
		var road := _route(a, b, usable_gates)
		if not road.is_empty():
			edges.append({"a": a, "b": b, "points": road["points"], "deck": road["deck"]})
			_index_edge(road["points"], road["deck"])
	_flatten_index()
	_pick_pads(usable_gates.size())
	_pick_yards(settings.get("yards", {}))


# --- Settlements ----------------------------------------------------------------------

func _pick_settlements(settings: Dictionary, rng: RandomNumberGenerator) -> void:
	var config: Dictionary = settings.get("settlements", {})
	var center: Vector2 = _gen.center
	var reach: float = _gen.radius * 0.85
	var candidates: Array[Dictionary] = []
	var spacing := 96.0
	var steps := int(reach * 2.0 / spacing)
	for j in steps:
		for i in steps:
			var p := center + Vector2(-reach + (i + rng.randf()) * spacing, -reach + (j + rng.randf()) * spacing)
			if p.distance_to(center) < reach and _gen.land(p.x, p.y) > 0.92:
				candidates.append({"pos": p})
	for kind in ["town", "village"]:
		var spec: Dictionary = KINDS[kind]
		var names: Array = config.get(kind + "_names", [])
		var wanted := int(config.get(kind + "s", 0))
		var scored: Array[Dictionary] = []
		for c in candidates:
			var site := _site(c["pos"], spec)
			if not site.is_empty():
				site["score"] += rng.randf() * 3.0
				scored.append(site)
		scored.sort_custom(func(x, y): return x["score"] < y["score"])
		# (Where a big city leaves too little room for all of them, closer to it and to each other.)
		for site in scored:
			if _count(kind) < wanted and not _too_close(site["pos"], spec):
				_settle(kind, spec, names, site)
		for site in scored:
			if _count(kind) < wanted and not _too_close(site["pos"], spec, 0.6):
				_settle(kind, spec, names, site)


func _settle(kind: String, spec: Dictionary, names: Array, site: Dictionary) -> void:
	var index := _count(kind)
	_towns.append_array([site["pos"].x, site["pos"].y, float(spec["radius"]), site["height"]])
	settlements.append({
		"name": String(names[index % names.size()]) if not names.is_empty() else "%s %d" % [kind.capitalize(), index + 1],
		"kind": kind,
		"center": site["pos"],
		"radius": float(spec["radius"]),
		"height": site["height"],
	})


func _count(kind: String) -> int:
	return settlements.filter(func(s): return s["kind"] == kind).size()


## A flat, dry spot for a settlement, or {} if the ground there won't do.
func _site(p: Vector2, spec: Dictionary) -> Dictionary:
	var r: float = spec["radius"]
	var lowest := INF
	var highest := -INF
	var total := 0.0
	var samples := 0
	for ring: float in [0.0, 0.55, 1.0]:
		var count := 1 if ring == 0.0 else 8
		for k in count:
			var a := k * TAU / count
			var q := p + Vector2(cos(a), sin(a)) * r * ring
			var h: float = _gen.height(q.x, q.y)
			lowest = minf(lowest, h)
			highest = maxf(highest, h)
			total += h
			samples += 1
	if lowest < _gen.sea_level + 2.0 or highest > 90.0 or highest - lowest > float(spec["flatness"]):
		return {}
	return {"pos": p, "height": total / samples, "score": highest - lowest}


func _too_close(p: Vector2, spec: Dictionary, share := 1.0) -> bool:
	if _gen.city_gap(p.x, p.y) < float(spec["city_gap"]) * share:
		return true
	for s in settlements:
		if p.distance_to(s["center"]) < 600.0 * share:
			return true
	return false


const TOWN_BLEND := 60.0


## The same network for whoever asks about the ground of one piece of the land (see
## WorldGen.around): only the towns and the level places that reach into it.
func around(piece: Rect2) -> RefCounted:
	var out: RefCounted = _gen.copy_of(self)
	out._towns = PackedFloat32Array()
	for i in range(0, _towns.size(), 4):
		if reaches(piece, Vector2(_towns[i], _towns[i + 1]), _towns[i + 2] + TOWN_BLEND):
			out._towns.append_array(_towns.slice(i, i + 4))
	out._pad_data = PackedFloat32Array()
	out._yards_from = 0
	for i in range(0, _pad_data.size(), 8):
		if i == _yards_from:
			out._yards_from = out._pad_data.size()
		var reach := _pad_data[i + 4] + _pad_data[i + 5] + maxf(_pad_data[i + 7], YARD_EDGE) * 2.0
		if reaches(piece, Vector2(_pad_data[i], _pad_data[i + 1]), reach * sqrt(2.0)):
			out._pad_data.append_array(_pad_data.slice(i, i + 8))
	if _yards_from >= _pad_data.size():
		out._yards_from = out._pad_data.size()
	out.yards = {}
	for id: String in yards:
		var middle: Vector3 = yards[id]["center"]
		if reaches(piece, Vector2(middle.x, middle.z), yards[id]["size"].length() * 0.5 + YARD_NEAR):
			out.yards[id] = yards[id]
	return out


## Is any of a piece of the land within so far of a place?
static func reaches(piece: Rect2, place: Vector2, far: float) -> bool:
	return place.distance_squared_to(place.clamp(piece.position, piece.end)) <= far * far


## Height and blend of the settlement flattening at a point, or {} outside all of them.
func settlement_at(p: Vector2) -> Dictionary:
	for i in range(0, _towns.size(), 4):
		var d := p.distance_to(Vector2(_towns[i], _towns[i + 1])) - _towns[i + 2]
		if d < TOWN_BLEND:
			return {"height": _towns[i + 3], "blend": smoothstep(0.0, TOWN_BLEND, d)}
	return {}


## The ground at a point after settlements are leveled and roads graded into it, given
## the natural height there. Called for every terrain sample, so it allocates nothing.
func shape(x: float, z: float, h: float) -> float:
	h = _graded(x, z, h)
	# (A yard is level up to its edge, whatever slope the road beside it has.)
	for i in range(_yards_from, _pad_data.size(), 8):
		var reach := _pad_data[i + 4] + _pad_data[i + 5] + YARD_EDGE * 2.0
		if absf(x - _pad_data[i]) > reach or absf(z - _pad_data[i + 1]) > reach:
			continue  # (most of them: quicker to see here than in there)
		var out := _off_pad(i, x, z)
		if out < YARD_EDGE:
			return lerpf(_pad_data[i + 6], h, smoothstep(0.0, YARD_EDGE, out))
	return h


## How far outside a pad's edge a point is (m; inside it: less than 0).
func _off_pad(i: int, x: float, z: float) -> float:
	var dx := x - _pad_data[i]
	var dz := z - _pad_data[i + 1]
	return maxf(absf(dx * _pad_data[i + 2] + dz * _pad_data[i + 3]) - _pad_data[i + 4], absf(dx * -_pad_data[i + 3] + dz * _pad_data[i + 2]) - _pad_data[i + 5])


func _graded(x: float, z: float, h: float) -> float:
	for i in range(0, _towns.size(), 4):
		var dx := x - _towns[i]
		var dz := z - _towns[i + 1]
		var reach := _towns[i + 2] + TOWN_BLEND
		if dx * dx + dz * dz >= reach * reach:
			continue
		var d := sqrt(dx * dx + dz * dz) - _towns[i + 2]
		if d < TOWN_BLEND:
			h = lerpf(_towns[i + 3], h, smoothstep(0.0, TOWN_BLEND, d))
			break
	for i in range(0, _pad_data.size(), 8):
		var reach := _pad_data[i + 4] + _pad_data[i + 5] + _pad_data[i + 7] * 2.0
		if absf(x - _pad_data[i]) > reach or absf(z - _pad_data[i + 1]) > reach:
			continue
		var out := _off_pad(i, x, z)
		if out < _pad_data[i + 7]:
			h = lerpf(_pad_data[i + 6], h, smoothstep(0.0, _pad_data[i + 7], out))
	var span := _bucket(x, z)
	if span.x == span.y:
		return h
	var best := INF
	var best_y := 0.0
	for k in range(span.x, span.y):
		var id := _flat_ids[k]
		if _seg_deck[id]:
			continue  # water flows under bridges
		var a := _seg_a[id]
		var b := _seg_b[id]
		var abx := b.x - a.x
		var abz := b.z - a.z
		var t := clampf(((x - a.x) * abx + (z - a.z) * abz) / maxf(abx * abx + abz * abz, 0.0001), 0.0, 1.0)
		var ex := a.x + abx * t - x
		var ez := a.z + abz * t - z
		var d2 := ex * ex + ez * ez
		if d2 < best:
			best = d2
			best_y = a.y + (b.y - a.y) * t
	var flat := HALF_WIDTH + SHOULDER
	var dist := sqrt(best)
	if dist >= flat + BLEND:
		return h
	return lerpf(best_y, h, smoothstep(flat, flat + BLEND, dist))


## Distance from a point to the nearest road's center line (INF when none is close).
func distance(x: float, z: float) -> float:
	var span := _bucket(x, z)
	if span.x == span.y:
		return INF
	var best := INF
	for k in range(span.x, span.y):
		var id := _flat_ids[k]
		var a := _seg_a[id]
		var b := _seg_b[id]
		var abx := b.x - a.x
		var abz := b.z - a.z
		var t := clampf(((x - a.x) * abx + (z - a.z) * abz) / maxf(abx * abx + abz * abz, 0.0001), 0.0, 1.0)
		var ex := a.x + abx * t - x
		var ez := a.z + abz * t - z
		best = minf(best, ex * ex + ez * ez)
	return sqrt(best)


# --- Topology -------------------------------------------------------------------------

## Which node pairs get a road: a spanning tree over the city and the settlements (each
## city link uses the nearest gate), plus the shortest remaining settlement link as a loop.
func _links(gate_count: int) -> Array:
	var count := settlements.size()
	if count == 0:
		return []
	# Prim's algorithm. Index -1 stands for the city.
	var in_tree: Array[int] = [-1]
	var links: Array = []
	var used := {}
	while in_tree.size() < count + 1:
		var best := INF
		var best_link := []
		for u in in_tree:
			for v in count:
				if v in in_tree:
					continue
				var link := _link(u, v, gate_count)
				var length: float = nodes[link[0]].distance_to(nodes[link[1]])
				if length < best:
					best = length
					best_link = [link[0], link[1], v]
		in_tree.append(best_link[2])
		links.append([best_link[0], best_link[1]])
		used[_key(best_link[0], best_link[1])] = true
	var loop := []
	var loop_length := INF
	for u in count:
		for v in range(u + 1, count):
			var a := gate_count + u
			var b := gate_count + v
			var length := nodes[a].distance_to(nodes[b])
			if not used.has(_key(a, b)) and length < loop_length:
				loop_length = length
				loop = [a, b]
	if not loop.is_empty():
		links.append(loop)
	return links


func _link(u: int, v: int, gate_count: int) -> Array:
	var b := gate_count + v
	if u >= 0:
		return [gate_count + u, b]
	var best_gate := 0
	for g in gate_count:
		if nodes[g].distance_to(nodes[b]) < nodes[best_gate].distance_to(nodes[b]):
			best_gate = g
	return [best_gate, b]


static func _key(a: int, b: int) -> int:
	return mini(a, b) * 1000 + maxi(a, b)


# --- Routing --------------------------------------------------------------------------

## {points, deck} for the road from node a to node b, or {} if there is no way.
func _route(a: int, b: int, gates: Array) -> Dictionary:
	var start: Vector2 = nodes[a]
	var lead: Array[Vector2] = [start]
	if a < gates.size():
		# Start just outside the city and leave straight along its road before finding a
		# way across country.
		lead = [start + gates[a]["dir"] * 0.5, start + gates[a]["dir"] * 80.0]
	var heading := Vector2i.ZERO
	if lead.size() > 1:
		heading = Vector2i(roundi(gates[a]["dir"].x), roundi(gates[a]["dir"].y))
	var path := _simplify(_astar(lead[-1], nodes[b], heading), 5.0)
	if path.is_empty():
		return {}
	var line: Array[Vector2] = lead.duplicate()
	for k in range(1, path.size() - 1):
		line.append(path[k])
	line.append(nodes[b])
	line = _smooth(line, maxi(0, lead.size() - 2))
	var fixed_start := 4 if a < gates.size() else 1
	line = _resample(_relax(_resample(line), fixed_start, 2))
	return _grade(line, a < gates.size())


## Cheapest path over a GRID-meter lattice. Steep steps and water cost extra.
## heading: the grid direction the road arrives at `from` with (zero if none), so the first
## step doesn't turn back on it.
func _astar(from: Vector2, to: Vector2, heading := Vector2i.ZERO) -> Array[Vector2]:
	var origin: Vector2 = _gen.origin - Vector2.ONE * _gen.size * 0.5
	var n := int(_gen.size / GRID)
	var cell_of := func(p: Vector2) -> Vector2i:
		return Vector2i(clampi(int((p.x - origin.x) / GRID), 0, n - 1), clampi(int((p.y - origin.y) / GRID), 0, n - 1))
	var start: Vector2i = cell_of.call(from)
	var goal: Vector2i = cell_of.call(to)
	var heights := {}
	var height_of := func(c: Vector2i) -> float:
		if not heights.has(c):
			heights[c] = _gen.height(origin.x + (c.x + 0.5) * GRID, origin.y + (c.y + 0.5) * GRID)
		return heights[c]
	var g_score := {start: 0.0}
	var came := {}
	var heap := _Heap.new()
	heap.push(start, 0.0)
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	var closed := {}
	while not heap.is_empty():
		var current: Vector2i = heap.pop()
		if current == goal:
			break
		if closed.has(current):
			continue
		closed[current] = true
		var h0: float = height_of.call(current)
		for d in dirs:
			var next: Vector2i = current + d
			if next.x < 0 or next.y < 0 or next.x >= n or next.y >= n or closed.has(next):
				continue
			var h1: float = height_of.call(next)
			var length := GRID * (1.41421 if d.x != 0 and d.y != 0 else 1.0)
			var grade := absf(h1 - h0) / length
			var cost := length * (1.0 + 60.0 * grade * grade)
			if h1 < _gen.sea_level + 0.5:
				cost *= 6.0  # causeway
			if h1 > 120.0:
				cost *= 3.0
			if _gen.keeps_roads_out(origin.x + (next.x + 0.5) * GRID, origin.y + (next.y + 0.5) * GRID):
				cost *= 20.0  # (round the city, not through its houses)
			# Turning costs extra, so roads sweep instead of zigzagging or doubling back.
			var before := heading if current == start else Vector2i.ZERO
			if came.has(current):
				before = current - came[current]
			if before != Vector2i.ZERO:
				var turn := Vector2(before).angle_to(Vector2(d))
				cost += GRID * TURN_COST * pow(absf(turn) / (PI * 0.25), 2.0)
			var tentative: float = g_score[current] + cost
			if tentative < g_score.get(next, INF):
				g_score[next] = tentative
				came[next] = current
				heap.push(next, tentative + Vector2(next - goal).length() * GRID)
	if not came.has(goal):
		return []
	var cells: Array[Vector2i] = [goal]
	while cells[-1] != start:
		cells.append(came[cells[-1]])
	cells.reverse()
	var out: Array[Vector2] = []
	for c in cells:
		out.append(origin + (Vector2(c) + Vector2(0.5, 0.5)) * GRID)
	return out


## Douglas-Peucker: drop points within `tolerance` meters of the line through their
## neighbors, so smoothing works on long straights instead of grid steps.
static func _simplify(line: Array[Vector2], tolerance: float) -> Array[Vector2]:
	if line.size() < 3:
		return line
	var a := line[0]
	var b := line[-1]
	var worst := 0.0
	var worst_index := 0
	for k in range(1, line.size() - 1):
		var d := _point_line_distance(line[k], a, b)
		if d > worst:
			worst = d
			worst_index = k
	if worst <= tolerance:
		return [a, b]
	var left := _simplify(line.slice(0, worst_index + 1), tolerance)
	var right := _simplify(line.slice(worst_index), tolerance)
	left.pop_back()
	left.append_array(right)
	return left


static func _point_line_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	if ab.length_squared() < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Chaikin corner cutting; the first `keep` segments (the straight exit) stay as they are.
static func _smooth(line: Array[Vector2], keep: int) -> Array[Vector2]:
	var out := line
	for iteration in 4:
		var next: Array[Vector2] = []
		for k in keep + 1:
			next.append(out[k])
		for k in range(keep, out.size() - 1):
			var p := out[k]
			var q := out[k + 1]
			if k > keep:
				next.append(p.lerp(q, 0.25))
			if k < out.size() - 2:
				next.append(p.lerp(q, 0.75))
		next.append(out[-1])
		out = next
	return out


## Pulls each point toward its neighbors' midpoint, many times over: tight curves open up,
## straights stay straight. The first and last few points stay where they are.
static func _relax(line: Array[Vector2], fixed_start: int, fixed_end: int, times := 40) -> Array[Vector2]:
	var out := line.duplicate()
	for iteration in times:
		var next := out.duplicate()
		for k in range(fixed_start, out.size() - fixed_end):
			next[k] = out[k].lerp((out[k - 1] + out[k + 1]) * 0.5, 0.5)
		out = next
	return out


static func _resample(line: Array[Vector2]) -> Array[Vector2]:
	var out: Array[Vector2] = [line[0]]
	var carry := 0.0
	for k in line.size() - 1:
		var p := line[k]
		var q := line[k + 1]
		var length := p.distance_to(q)
		var t := STEP - carry
		while t < length:
			out.append(p.lerp(q, t / length))
			t += STEP
		carry = length - (t - STEP)
	if out[-1].distance_to(line[-1]) > STEP * 0.3:
		out.append(line[-1])
	else:
		out[-1] = line[-1]
	return out


## Road surface heights: follow the ground, smoothed, never steeper than MAX_GRADE, level
## with the city at a gate and with the settlement inside one. Where the ground is under
## water the road is a bridge deck (plus one point on each bank), DECK_CLEARANCE above the
## sea. Returns {points, deck}.
func _grade(line: Array[Vector2], from_gate: bool) -> Dictionary:
	var count := line.size()
	var y := PackedFloat32Array()
	y.resize(count)
	var wet := PackedByteArray()
	wet.resize(count)
	for k in count:
		var ground: float = _gen.height(line[k].x, line[k].y)
		wet[k] = 1 if ground < _gen.sea_level + 0.3 else 0
		y[k] = maxf(ground, _gen.sea_level + 1.0)
	# A bridge where at least MIN_SPAN points in a row are under water, reaching
	# ABUTMENT points onto land at both ends; shorter wet stretches are filled in.
	var deck := PackedByteArray()
	deck.resize(count)
	var k0 := 0
	while k0 < count:
		if not wet[k0]:
			k0 += 1
			continue
		var k1 := k0
		while k1 + 1 < count and wet[k1 + 1]:
			k1 += 1
		if k1 - k0 + 1 >= MIN_SPAN:
			for k in range(maxi(0, k0 - ABUTMENT), mini(count, k1 + ABUTMENT + 1)):
				deck[k] = 1
		k0 = k1 + 1
	for pass_index in 4:
		var smoothed := y.duplicate()
		for k in range(1, count - 1):
			var total := 0.0
			var weight := 0
			for o in range(-4, 5):
				var i := clampi(k + o, 0, count - 1)
				total += y[i]
				weight += 1
			smoothed[k] = total / weight
		y = smoothed
	var pinned := PackedByteArray()
	pinned.resize(count)
	for k in count:
		var s := settlement_at(line[k])
		if not s.is_empty() and s["blend"] == 0.0:
			y[k] = s["height"]
			pinned[k] = 1
		elif from_gate and k <= 6:
			y[k] = GATE_HEIGHT
			pinned[k] = 1
		elif deck[k]:
			pass  # graded like the rest, but never below the deck clearance (below)
		else:
			# Where this road runs alongside one built earlier, they share one surface.
			var other := surface(line[k].x, line[k].y)
			if not other.is_empty() and other["distance"] < HALF_WIDTH * 2.0 + SHOULDER:
				y[k] = other["height"]
				pinned[k] = 1
	# Limit the grade, letting pinned points win and keeping decks clear of the water.
	var deck_floor: float = _gen.sea_level + DECK_CLEARANCE
	for k in count:
		if deck[k] and not pinned[k]:
			y[k] = maxf(y[k], deck_floor)
	for pass_index in 6:
		for k in range(1, count):
			if not pinned[k]:
				var rise := MAX_GRADE * line[k].distance_to(line[k - 1])
				y[k] = clampf(y[k], y[k - 1] - rise, y[k - 1] + rise)
				if deck[k]:
					y[k] = maxf(y[k], deck_floor)
		for k in range(count - 2, -1, -1):
			if not pinned[k]:
				var rise := MAX_GRADE * line[k].distance_to(line[k + 1])
				y[k] = clampf(y[k], y[k + 1] - rise, y[k + 1] + rise)
				if deck[k]:
					y[k] = maxf(y[k], deck_floor)
	var out := PackedVector3Array()
	out.resize(count)
	for k in count:
		out[k] = Vector3(line[k].x, maxf(y[k], _gen.sea_level + 0.8) if not pinned[k] else y[k], line[k].y)
	return {"points": out, "deck": deck}


# --- Gas station pads ---

func _pick_pads(gate_count: int) -> void:
	for edge in edges:
		if edge["a"] < gate_count:
			_pad_along(edge, true, 160.0, 500.0)
			break
	for i in settlements.size():
		if settlements[i]["kind"] != "town":
			continue
		var node := gate_count + i
		for edge in edges:
			if edge["a"] == node or edge["b"] == node:
				if _pad_along(edge, edge["a"] == node, settlements[i]["radius"] + 40.0, settlements[i]["radius"] + 420.0):
					break
	for pad in pads:
		var f: Vector3 = pad["forward"]
		_pad_data.append_array([pad["center"].x, pad["center"].z, f.x, f.z, PAD_SIZE.x * 0.5, PAD_SIZE.y * 0.5, pad["center"].y, PAD_BLEND])


## Walks a road outward from one end and keeps the first spot where a pad fits beside it,
## clear of other roads, bridges and settlements.
func _pad_along(edge: Dictionary, from_a: bool, from: float, to: float) -> bool:
	var points: PackedVector3Array = edge["points"]
	var deck: PackedByteArray = edge["deck"]
	var walked := 0.0
	for j in range(1, points.size() - 1):
		var k := j if from_a else points.size() - 1 - j
		var prev := k - 1 if from_a else k + 1
		walked += Vector2(points[k].x - points[prev].x, points[k].z - points[prev].z).length()
		if walked < from or deck[k]:
			continue
		if walked > to:
			return false
		var next := k + 1 if from_a else k - 1
		if absf(points[mini(k + 2, points.size() - 1)].y - points[maxi(k - 2, 0)].y) > 0.6:
			continue  # the road must be nearly level along the pad
		var forward := Vector3(points[next].x - points[k].x, 0, points[next].z - points[k].z).normalized()
		for flip in [1.0, -1.0]:
			var side: Vector3 = Vector3(-forward.z, 0, forward.x) * flip
			var center: Vector3 = points[k] + side * (HALF_WIDTH + 1.5 + PAD_SIZE.y * 0.5)
			var ok := settlement_at(Vector2(center.x, center.z)).is_empty()
			for u in [-0.5, 0.5]:
				for v in [0.0, 0.5]:
					var q: Vector3 = center + forward * PAD_SIZE.x * u + side * PAD_SIZE.y * v
					ok = ok and distance(q.x, q.z) > HALF_WIDTH + 2.0 + (PAD_SIZE.y * v)
					ok = ok and _gen.height(q.x, q.z) > _gen.sea_level + 0.5
			if ok:
				pads.append({"center": Vector3(center.x, points[k].y, center.z), "forward": forward * flip, "side": side})
				return true
	return false


# --- Yards ----------------------------------------------------------------------------

func _pick_yards(wanted: Dictionary) -> void:
	_yards_from = _pad_data.size()
	for id: String in wanted:
		var size := Vector2(wanted[id]["size"][0], wanted[id]["size"][1])
		if wanted[id].has("at"):
			_lay_yard(id, wanted[id], size)
			continue
		var reach := Vector2(wanted[id]["from"][0], wanted[id]["from"][1])
		var yard := {}
		for climb: float in YARD_FRONT:
			if yard.is_empty():
				yard = _yard_beside_a_road(size, reach, climb)
		if yard.is_empty():
			push_warning("No room for the yard '%s'" % id)
			continue
		yards[id] = yard
		var f: Vector3 = yard["forward"]
		_pad_data.append_array([yard["center"].x, yard["center"].z, f.x, f.z, size.x * 0.5, size.y * 0.5, yard["center"].y, YARD_BLEND])


## A yard the region says the place of (a runway is longer than any level land there is): the
## land is cut and filled for it, out into the sea too. "at": its middle, "height", and
## "faces": which way its front looks.
func _lay_yard(id: String, how: Dictionary, size: Vector2) -> void:
	var out := Vector3(how["faces"][0], 0.0, how["faces"][1]).normalized()
	var center := Vector3(how["at"][0], how["height"], how["at"][1])
	var forward := Vector3.UP.cross(out)
	yards[id] = {"center": center, "forward": forward, "side": -out, "size": size}
	_pad_data.append_array([center.x, center.z, forward.x, forward.z, size.x * 0.5, size.y * 0.5, center.y, YARD_BLEND])


## The first place beside a road, that far from the city, where the land is dry and nearly
## level as it is.
func _yard_beside_a_road(size: Vector2, reach: Vector2, climb: float) -> Dictionary:
	for edge in edges:
		var points: PackedVector3Array = edge["points"]
		var deck: PackedByteArray = edge["deck"]
		for k in range(4, points.size() - 4, 3):
			var at := points[k]
			var out: float = _gen.city_gap(at.x, at.z)
			if out < reach.x or out > reach.y or deck[k]:
				continue
			var forward := Vector3(points[k + 1].x - points[k - 1].x, 0, points[k + 1].z - points[k - 1].z).normalized()
			for flip in [1.0, -1.0]:
				var side: Vector3 = Vector3(-forward.z, 0, forward.x) * flip
				var center := at + side * (HALF_WIDTH + YARD_SETBACK + size.y * 0.5)
				center.y = at.y
				if _fits(center, forward, side, size, climb):
					return {"center": center, "forward": forward * flip, "side": side, "size": size}
	return {}


func _fits(center: Vector3, forward: Vector3, side: Vector3, size: Vector2, climb: float) -> bool:
	for id: String in yards:
		if yards[id]["center"].distance_to(center) < (yards[id]["size"].length() + size.length()) * 0.5 + YARD_BLEND:
			return false
	for pad in pads:
		if pad["center"].distance_to(center) < (PAD_SIZE.length() + size.length()) * 0.5 + YARD_BLEND:
			return false
	# (The front's corners first: where it does not fit, they mostly say so.)
	for v: float in [-0.5, 0.5, 0.0, -0.25, 0.25]:
		for u: float in [-0.5, 0.5, 0.0, -0.25, 0.25, -0.375, 0.375, -0.125, 0.125]:
			var q := center + forward * size.x * u + side * size.y * v
			if distance(q.x, q.z) < HALF_WIDTH + YARD_SETBACK * 0.6 or not settlement_at(Vector2(q.x, q.z)).is_empty():
				return false
			var h: float = _gen.height(q.x, q.z)
			if h < _gen.sea_level + 0.8 or absf(h - center.y) > (climb if v == -0.5 else YARD_CUT):
				return false
	for k in 12:
		var way := Vector2.RIGHT.rotated(TAU * k / 12.0)
		var q := center + forward * way.x * (size.x * 0.5 + YARD_INLAND) + side * way.y * (size.y * 0.5 + YARD_INLAND)
		if _gen.height(q.x, q.z) < _gen.sea_level + 0.5:
			return false
	return true


## Is this on a yard, or within so many metres of one (no more than YARD_NEAR)? (No tree
## grows there.)
func on_yard(x: float, z: float, margin := 0.0) -> bool:
	for id: String in yards:
		var yard: Dictionary = yards[id]
		var from := Vector3(x, 0, z) - Vector3(yard["center"].x, 0, yard["center"].z)
		if absf(from.dot(yard["forward"])) < yard["size"].x * 0.5 + margin and absf(from.dot(yard["side"])) < yard["size"].y * 0.5 + margin:
			return true
	return false


# --- Queries --------------------------------------------------------------------------

func _index_edge(points: PackedVector3Array, deck: PackedByteArray) -> void:
	var reach := HALF_WIDTH + SHOULDER + BLEND
	for k in points.size() - 1:
		var id := _seg_a.size()
		_seg_a.append(points[k])
		_seg_b.append(points[k + 1])
		_seg_deck.append(1 if deck[k] and deck[k + 1] else 0)
		var lo := Vector2(minf(points[k].x, points[k + 1].x), minf(points[k].z, points[k + 1].z)) - Vector2.ONE * reach
		var hi := Vector2(maxf(points[k].x, points[k + 1].x), maxf(points[k].z, points[k + 1].z)) + Vector2.ONE * reach
		for bx in range(floori(lo.x / BUCKET), floori(hi.x / BUCKET) + 1):
			for bz in range(floori(lo.y / BUCKET), floori(hi.y / BUCKET) + 1):
				var key := Vector2i(bx, bz)
				if not _index.has(key):
					_index[key] = PackedInt32Array()
				var ids: PackedInt32Array = _index[key]
				ids.append(id)
				_index[key] = ids


func _flatten_index() -> void:
	var world_min: Vector2 = _gen.origin - Vector2.ONE * _gen.size * 0.5
	_flat_origin = Vector2i(floori(world_min.x / BUCKET), floori(world_min.y / BUCKET))
	_flat_side = int(ceil(_gen.size / BUCKET)) + 2
	_flat_start.resize(_flat_side * _flat_side + 1)
	_flat_ids.clear()
	for bz in _flat_side:
		for bx in _flat_side:
			_flat_start[bz * _flat_side + bx] = _flat_ids.size()
			var ids = _index.get(_flat_origin + Vector2i(bx, bz))
			if ids != null:
				_flat_ids.append_array(ids)
	_flat_start[_flat_side * _flat_side] = _flat_ids.size()


## Range of segment ids near a point, as [start, end) into _flat_ids.
func _bucket(x: float, z: float) -> Vector2i:
	var bx := floori(x / BUCKET) - _flat_origin.x
	var bz := floori(z / BUCKET) - _flat_origin.y
	if bx < 0 or bz < 0 or bx >= _flat_side or bz >= _flat_side or _flat_start.is_empty():
		return Vector2i.ZERO
	var b := bz * _flat_side + bx
	return Vector2i(_flat_start[b], _flat_start[b + 1])


## The nearest road near a point: {distance, height} of its surface, or {} if none is close
## enough to shape the ground.
func surface(x: float, z: float) -> Dictionary:
	var ids: PackedInt32Array = _index.get(Vector2i(floori(x / BUCKET), floori(z / BUCKET)), PackedInt32Array())
	if ids.is_empty():
		return {}
	var best := INF
	var best_y := 0.0
	var p := Vector2(x, z)
	for id in ids:
		var a := _seg_a[id]
		var b := _seg_b[id]
		var a2 := Vector2(a.x, a.z)
		var ab := Vector2(b.x, b.z) - a2
		var t := clampf((p - a2).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := p.distance_to(a2 + ab * t)
		if d < best:
			best = d
			best_y = lerpf(a.y, b.y, t)
	if best > HALF_WIDTH + SHOULDER + BLEND:
		return {}
	return {"distance": best, "height": best_y}


## Height of the road surface at a point on or beside a road (bridges included), or INF.
func road_height(x: float, z: float) -> float:
	var r := surface(x, z)
	if r.is_empty() or r["distance"] > HALF_WIDTH + 1.0:
		return INF
	return r["height"]


## Where a line from p to q crosses a road: {at: Vector2, height, way (the road's, level),
## deck (is the road a bridge there?)}, or {}.
func crossing(p: Vector2, q: Vector2) -> Dictionary:
	var span := _bucket(p.x, p.y)
	for k in range(span.x, span.y):
		var id := _flat_ids[k]
		var a := _seg_a[id]
		var b := _seg_b[id]
		var at: Variant = Geometry2D.segment_intersects_segment(p, q, Vector2(a.x, a.z), Vector2(b.x, b.z))
		if at != null:
			var share := Vector2(a.x, a.z).distance_to(at) / maxf(Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)), 0.001)
			return {"at": at, "height": lerpf(a.y, b.y, share), "way": Vector3(b.x - a.x, 0.0, b.z - a.z).normalized(), "deck": _seg_deck[id] == 1}
	return {}


## Total road length in meters.
func length() -> float:
	var total := 0.0
	for k in _seg_a.size():
		total += _seg_a[k].distance_to(_seg_b[k])
	return total


## A binary min-heap of grid cells keyed by priority, for A*.
class _Heap:
	var _items: Array[Vector2i] = []
	var _keys := PackedFloat32Array()

	func is_empty() -> bool:
		return _items.is_empty()

	func push(item: Vector2i, key: float) -> void:
		_items.append(item)
		_keys.append(key)
		var i := _items.size() - 1
		while i > 0:
			var parent := int((i - 1) / 2.0)
			if _keys[parent] <= _keys[i]:
				break
			_swap(i, parent)
			i = parent

	func pop() -> Vector2i:
		var top := _items[0]
		var last := _items.size() - 1
		_swap(0, last)
		_items.remove_at(last)
		_keys.remove_at(last)
		var i := 0
		var count := _items.size()
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var smallest := i
			if l < count and _keys[l] < _keys[smallest]:
				smallest = l
			if r < count and _keys[r] < _keys[smallest]:
				smallest = r
			if smallest == i:
				break
			_swap(i, smallest)
			i = smallest
		return top

	func _swap(i: int, j: int) -> void:
		var item := _items[i]
		_items[i] = _items[j]
		_items[j] = item
		var key := _keys[i]
		_keys[i] = _keys[j]
		_keys[j] = key
