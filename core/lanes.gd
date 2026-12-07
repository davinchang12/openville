extends RefCounted
## Lanes: where wheels go, as junctions joined by one-way lanes.
##
## Built once from what the region already says (the city's grid of streets, the roads
## between towns), so the same region gives the same lanes and nothing here is saved.
## A lane is a line of points from one junction to another, on the side of the road the
## region drives on. A car plans its way one lane at a time, and three things are asked:
##   after(lane)        the other lanes a car can take when this one ends
##   back(lane)         the lane the other way along the same road
##   turn(lane, next)   the points that take it through the junction onto the next
## Which of the lanes a car takes is its traffic's business (`next_lane` in
## core/traffic.gd and core/highway_traffic.gd); the car drives what it is given.
##
## The streets and the roads meet at the gates of the city: where a road reaches one, the
## street runs out from the nearest corner to meet it, a lane each way. Nothing is crossed
## at a gate: the road runs on as the street.

const STREET := 0
## A road between towns.
const ROAD := 1

## How far to the side of a street's middle its lanes run, and of a road's (m).
const STREET_OFFSET := 2.8
const ROAD_OFFSET := 2.25

## What a junction is: a corner of the city's streets, a gate where a road between towns
## reaches the city, or the middle of a town.
const CORNER := 0
const GATE := 1
const TOWN := 2

## Where lanes meet, and what each of those places is.
var junctions := PackedVector3Array()
var places := PackedByteArray()
## For each lane: the junction it leaves, the one it arrives at, its kind, and its points.
## A street's lane stops short of the corners it runs between (and runs right up to a
## gate, where nothing is crossed); a road's runs the whole way, and ends beside the
## junction, not on it.
var from := PackedInt32Array()
var to := PackedInt32Array()
var kinds := PackedByteArray()
var ways_out := 0
var lines: Array[PackedVector3Array] = []
## For each junction, the lanes leaving it, in the order they were added. (The order is
## what a car's choice among them is drawn from, so it is part of what a region gives.)
var _leaving: Array[PackedInt32Array] = []
var _back := PackedInt32Array()
## +1 where the region drives on the right, -1 on the left.
var _side := 1.0
## A street's width (m): how deep into a dead end a car swings to come back out.
var _street_width := 12.0
## How many corners the city has down each street that runs north to south.
var _corners_down := 0
## For each road between towns, its lane from a to b and its lane back.
var _road_lanes := PackedInt32Array()


func add_junction(at: Vector3, place: int) -> int:
	junctions.append(at)
	places.append(place)
	_leaving.append(PackedInt32Array())
	return junctions.size() - 1


func add_lane(a: int, b: int, kind: int, line: PackedVector3Array) -> int:
	var id := from.size()
	if kind == STREET and places[b] == GATE:
		ways_out += 1
	from.append(a)
	to.append(b)
	kinds.append(kind)
	lines.append(line)
	_back.append(-1)
	_leaving[a].append(id)
	return id


## Two lanes that are the two directions of one road.
func pair(lane: int, other: int) -> void:
	_back[lane] = other
	_back[other] = lane


func leaving(junction: int) -> PackedInt32Array:
	return _leaving[junction]


## The lane the other way along the same road, or -1.
func back(lane: int) -> int:
	return _back[lane]


## The lane from one junction to another, or -1.
func between(a: int, b: int) -> int:
	for lane in _leaving[a]:
		if to[lane] == b:
			return lane
	return -1


## The corner of the city's streets that is `across` blocks east and `down` blocks south
## of the first.
func corner(across: int, down: int) -> int:
	return across * _corners_down + down


## The lane along a road between towns (an edge of the RoadNetwork), from its a to its b
## or back.
func along_road(edge: int, forward: bool) -> int:
	return _road_lanes[edge * 2 + (0 if forward else 1)]


## True for a street's lane that ends at a gate of the city: a way out of town.
## (`ways_out` is how many there are.)
func leads_out(lane: int) -> bool:
	return kinds[lane] == STREET and places[to[lane]] == GATE


## The lanes a car can take when this one ends: every lane out of the junction it arrives
## at but the one straight back the way it came. None at a dead end, where back() is the
## only way on.
func after(lane: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for next in _leaving[to[lane]]:
		if next != _back[lane]:
			out.append(next)
	return out


## The points that take a car from the end of one lane through the junction onto the
## next, ending on the next lane's first point. In the streets a curve; on a road, where
## the lanes run into the junction, just that point. Through a gate of the city, between
## a road and the street, none: the road runs on as the street, and the car drives from
## the one lane onto the other. (From one road onto another at a gate is a turn like any.)
func turn(lane: int, next: int) -> PackedVector3Array:
	if places[to[lane]] == GATE and kinds[next] != kinds[lane]:
		return PackedVector3Array()
	var line := lines[lane]
	var p0 := line[line.size() - 1]
	var p2 := lines[next][0]
	if kinds[lane] == ROAD or kinds[next] == ROAD:
		return PackedVector3Array([p2])
	var at := junctions[to[lane]]
	var d1 := (at - junctions[from[lane]]).normalized()
	var d2 := (junctions[to[next]] - at).normalized()
	var control: Vector3
	if d1.dot(d2) > 0.9:
		control = (p0 + p2) * 0.5
	elif d1.dot(d2) < -0.9:
		control = at + d1 * _street_width * 0.4  # U-turn at a dead end
	else:
		# Where the two lanes' own lines cross.
		control = at + _beside_street(d1) + _beside_street(d2)
	var points := PackedVector3Array()
	for k in range(1, 7):
		var t := k / 6.0
		points.append(p0.lerp(control, t).lerp(control.lerp(p2, t), t))
	return points


## How far to the side of a street's middle the lane going `dir` runs.
func _beside_street(dir: Vector3) -> Vector3:
	return Vector3(-dir.z, 0, dir.x) * STREET_OFFSET * _side


## The lanes of a region. cfg: its "city" settings. network: the RoadNetwork, or null for
## a city with no country around it. side: +1 to drive on the right, -1 on the left.
static func on_wheels(cfg: Dictionary, network: RefCounted, side: float) -> RefCounted:
	var lanes: RefCounted = load("res://core/lanes.gd").new()
	lanes._side = side
	lanes._street_width = float(cfg.get("road_width", 12.0))
	lanes._streets(cfg)
	if network != null:
		lanes._roads(network)
		lanes._gates()
	return lanes


## The city's grid: a junction at every intersection, a lane each way along every street
## between two of them. (A junction's lanes are added east, west, south, north: the order
## a car's choice among them is drawn from.)
func _streets(cfg: Dictionary) -> void:
	var cell := float(cfg.get("block_size", 40.0)) + _street_width
	var across := int(cfg.get("blocks_x", 3))
	var down := int(cfg.get("blocks_z", 3))
	var margin := _street_width * 0.5 + 1.0
	_corners_down = down + 1
	for i in across + 1:
		for j in down + 1:
			add_junction(Vector3(i * cell, 0, j * cell), CORNER)
	for i in across + 1:
		for j in down + 1:
			for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var i2 := i + step.x
				var j2 := j + step.y
				if i2 < 0 or j2 < 0 or i2 > across or j2 > down:
					continue
				var here := corner(i, j)
				var there := corner(i2, j2)
				var pa := junctions[here]
				var pb := junctions[there]
				var dir := (pb - pa).normalized()
				var off := _beside_street(dir)
				var lane := add_lane(here, there, STREET, PackedVector3Array([pa + dir * margin + off, pb - dir * margin + off]))
				var opposite := between(there, here)
				if opposite >= 0:
					pair(lane, opposite)


## The roads between towns: a junction at every end of a road (a gate of the city, the
## middle of a town), and for each road a lane each way, beside its middle line.
func _roads(network: RefCounted) -> void:
	var gates: int = network.nodes.size() - network.settlements.size()
	var first := junctions.size()
	for k in network.nodes.size():
		var node: Vector2 = network.nodes[k]
		add_junction(Vector3(node.x, 0, node.y), GATE if k < gates else TOWN)
	for edge in network.edges:
		# (A junction is as high as the roads that end at it.)
		var ends: Array[int] = [int(edge["a"]), int(edge["b"])]
		for which in 2:
			var at := junctions[first + ends[which]]
			at.y = edge["points"][0 if which == 0 else edge["points"].size() - 1].y
			junctions[first + ends[which]] = at
		var reversed: PackedVector3Array = edge["points"].duplicate()
		reversed.reverse()
		var there := add_lane(first + int(edge["a"]), first + int(edge["b"]), ROAD, _beside_road(edge["points"]))
		var back_again := add_lane(first + int(edge["b"]), first + int(edge["a"]), ROAD, _beside_road(reversed))
		pair(there, back_again)
		_road_lanes.append(there)
		_road_lanes.append(back_again)


## Where a road reaches a gate of the city, the street out to it: a lane each way between
## the gate and the corner of the streets nearest it. (A gate no road reaches gets none:
## there is nowhere to go.) They are added after every other lane, so a corner's way out
## comes last of the lanes that leave it.
func _gates() -> void:
	var margin := _street_width * 0.5 + 1.0
	for gate in junctions.size():
		if places[gate] != GATE or _leaving[gate].is_empty():
			continue
		var near := -1
		for j in junctions.size():
			if places[j] == CORNER and (near < 0 or junctions[j].distance_to(junctions[gate]) < junctions[near].distance_to(junctions[gate])):
				near = j
		var pa := junctions[near]
		var pg := junctions[gate]
		var dir := Vector3(pg.x - pa.x, 0, pg.z - pa.z).normalized()
		var off := _beside_street(dir)
		var out := add_lane(near, gate, STREET, PackedVector3Array([pa + dir * margin + off, pg + off]))
		var into := add_lane(gate, near, STREET, PackedVector3Array([pg - off, pa + dir * margin - off]))
		pair(out, into)


## A road's middle line moved over to the driving side.
func _beside_road(points: PackedVector3Array) -> PackedVector3Array:
	var lane := PackedVector3Array()
	lane.resize(points.size())
	for k in points.size():
		var before := points[maxi(k - 1, 0)]
		var after_it := points[mini(k + 1, points.size() - 1)]
		var dir := Vector3(after_it.x - before.x, 0, after_it.z - before.z).normalized()
		lane[k] = points[k] + Vector3(-dir.z, 0, dir.x) * ROAD_OFFSET * _side
	return lane
