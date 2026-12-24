extends RefCounted
## Ways: where one kind of mover can go, as points joined by links.
##
## Built once from what the region already says (the city's streets and gates, the roads
## between towns with their bridges, the pier), so the same region gives the same ways
## and nothing here is saved. `on_foot()` builds the one for feet.
##
## One question: `route(from, to, reach)`, the points to pass through to get from one
## place to the other. The mover walks to the first, along them, and from the last to
## where it was going. It joins the ways at the nearest point it can get to in a straight
## line and leaves them at the nearest one from which the goal can be got to; `reach`
## says what a straight line means for that mover (a wall in the way, water).
##
## What it can get wrong: only the `TRIED` nearest points are asked about at each end.
## A mover with none of them in reach (on the ground under the middle of a long, high
## bridge, say) is sent to the nearest all the same, and stands where the line to it
## stops being walkable.

const STREET := 0
## A road between towns, on the ground.
const ROAD := 1
## A road between towns where it is a bridge.
const DECK := 2
const PIER := 3

## How many of the nearest points are tried for one that can be reached, and how far
## from the place they may be (m): the width of the grid the points are filed on.
const TRIED := 6
const NEAR := 64.0
## A road's points are 8 m apart; a way keeps every other one, and every one on a bridge
## (a mover cuts straight from point to point, and a deck is 10 m wide between its rails).
const ROAD_EVERY := 2
## A point this often along the pier and the walk out to it (m), so a way can end
## beside someone in the water halfway along.
const PIER_EVERY := 16.0

var points := PackedVector3Array()
var kinds := PackedByteArray()
var _star := AStar3D.new()
## Vector2i cell of NEAR metres -> the points in it (filed as they are added).
var _cells: Dictionary = {}


func add(at: Vector3, kind: int) -> int:
	var id := points.size()
	points.append(at)
	kinds.append(kind)
	_star.add_point(id, at)
	var cell := Vector2i(floori(at.x / NEAR), floori(at.z / NEAR))
	if not _cells.has(cell):
		_cells[cell] = PackedInt32Array()
	_cells[cell].append(id)
	return id


func join(a: int, b: int) -> void:
	if a != b:
		_star.connect_points(a, b)


func joined(a: int, b: int) -> bool:
	return _star.are_points_connected(a, b)


## The point nearest a place, or -1 if there are none.
func nearest(at: Vector3) -> int:
	return _star.get_closest_point(at) if not points.is_empty() else -1


## The points linked to the one nearest a place.
func next_to(at: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var id := nearest(at)
	if id >= 0:
		for other: int in _star.get_point_connections(id):
			out.append(points[other])
	return out


## The points to pass through from one place to another; empty when there is no way.
## reach: func(from: Vector3, to: Vector3) -> bool, whether the mover can go straight
## from one to the other. Left out, the nearest point at each end is taken.
## on_way: the mover is on its way to the point nearest `from` already (the caller's
## word for it), so nothing is asked about that end.
func route(from: Vector3, to: Vector3, reach := Callable(), on_way := false) -> PackedVector3Array:
	var start := nearest(from) if on_way else _join(from, reach, true)
	var finish := _join(to, reach, false)
	if start < 0 or finish < 0:
		return PackedVector3Array()
	return _star.get_point_path(start, finish)


## How long a route is, from where the mover is to where it is going (m).
static func length(from: Vector3, through: PackedVector3Array, to: Vector3) -> float:
	var total := 0.0
	var at := from
	for point in through:
		total += at.distance_to(point)
		at = point
	return total + at.distance_to(to)


## The nearest point that `place` can be reached from (or that can be reached from it).
func _join(place: Vector3, reach: Callable, leaving: bool) -> int:
	var first := nearest(place)
	if first < 0 or not reach.is_valid() or _reaches(reach, place, points[first], leaving):
		return first
	# The nearest is across something: the next few nearest around, nearest first.
	var order: Array[int] = []
	var gaps: Array[float] = []
	var cx := floori(place.x / NEAR)
	var cz := floori(place.z / NEAR)
	for x in range(cx - 1, cx + 2):
		for z in range(cz - 1, cz + 2):
			for id: int in _cells.get(Vector2i(x, z), PackedInt32Array()):
				var gap := place.distance_squared_to(points[id])
				if gap > NEAR * NEAR:
					continue
				var slot := gaps.bsearch(gap)
				if slot < TRIED:
					gaps.insert(slot, gap)
					order.insert(slot, id)
					if gaps.size() > TRIED:
						gaps.pop_back()
						order.pop_back()
	for id in order:
		if id != first and _reaches(reach, place, points[id], leaving):
			return id
	return first


static func _reaches(reach: Callable, place: Vector3, point: Vector3, leaving: bool) -> bool:
	return reach.call(place, point) if leaving else reach.call(point, place)


## The ways on foot. cfg: the region's "city" settings. gen: the WorldGen, or null for a
## city with no country around it. pier_start, pier_end: the two ends of the pier's planks,
## or Vector3.INF.
static func on_foot(cfg: Dictionary, gen: RefCounted, pier_start := Vector3.INF, pier_end := Vector3.INF) -> RefCounted:
	var ways: RefCounted = load("res://core/ways.gd").new()
	var cell := float(cfg.get("block_size", 40.0)) + float(cfg.get("road_width", 12.0))
	var across := int(cfg.get("blocks_x", 3))
	var down := int(cfg.get("blocks_z", 3))
	# The streets: every intersection, joined along the streets.
	var corner: Dictionary = {}
	for i in across + 1:
		for j in down + 1:
			var id: int = ways.add(Vector3(i * cell, 0, j * cell), STREET)
			corner[Vector2i(i, j)] = id
			if i > 0:
				ways.join(id, corner[Vector2i(i - 1, j)])
			if j > 0:
				ways.join(id, corner[Vector2i(i, j - 1)])
	# The gates: where the middle street of each side leaves the city.
	var CityBuilder: GDScript = load("res://core/city_builder.gd")
	var gate_ids: Array[int] = []
	for gate in CityBuilder.gates(cfg):
		var at := Vector3(gate["pos"].x, 0, gate["pos"].y)
		var inside: int = ways.nearest(at)
		var id: int = ways.add(at, STREET)
		ways.join(id, inside)
		gate_ids.append(id)
		# The pier runs straight out from its gate: over the ground to where the planks
		# begin, then along them.
		var out: Vector2 = gate["dir"]
		if pier_end != Vector3.INF and out.dot(Vector2(pier_end.x - at.x, pier_end.z - at.z).normalized()) > 0.99:
			var last := id
			var from := at
			for stop: Vector3 in [pier_start, pier_end]:
				var steps := ceili(from.distance_to(stop) / PIER_EVERY)
				for k in range(1, steps + 1):
					var spot := from.lerp(stop, float(k) / steps)
					if k < steps and stop == pier_start and gen != null:
						spot.y = 0.0 if gen.city_rect.has_point(Vector2(spot.x, spot.z)) else gen.height(spot.x, spot.z)
					if _flat(spot, ways.points[last]) < 1.0:
						continue  # (the planks begin at the gate itself)
					var next: int = ways.add(spot, PIER)
					ways.join(last, next)
					last = next
				from = stop
	if gen == null or gen.roads == null:
		return ways
	# The roads between towns. A road's ends are a gate or the middle of a town; a town
	# gets its point from the first road that reaches it (one no road reaches is not
	# on the ways at all).
	var roads: RefCounted = gen.roads
	var node_ids: Array[int] = []
	for node in roads.nodes:
		var found := -1
		for id in gate_ids:
			if Vector2(ways.points[id].x, ways.points[id].z).distance_to(node) < 1.0:
				found = id
		node_ids.append(found)
	for edge in roads.edges:
		var line: PackedVector3Array = edge["points"]
		var deck: PackedByteArray = edge["deck"]
		for end: int in [edge["a"], edge["b"]]:
			if node_ids[end] < 0:
				var node: Vector2 = roads.nodes[end]
				var on_road: float = roads.road_height(node.x, node.y)
				node_ids[end] = ways.add(Vector3(node.x, on_road if on_road != INF else gen.height(node.x, node.y), node.y), ROAD)
		var last: int = node_ids[edge["a"]]
		var finish: int = node_ids[edge["b"]]
		for k in line.size():
			if deck[k] == 0 and k % ROAD_EVERY != 0:
				continue
			# (A road starts and stops on its ends' own points.)
			if _flat(line[k], ways.points[last]) < 1.0 or _flat(line[k], ways.points[finish]) < 1.0:
				continue
			var id: int = ways.add(line[k], DECK if deck[k] == 1 else ROAD)
			ways.join(last, id)
			last = id
		ways.join(last, finish)
	return ways


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
