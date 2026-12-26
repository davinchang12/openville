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
## For a car that is trying to get somewhere, the lanes say which way is shortest:
## `toward(lane, target)` at the end of a lane, and how far it is from anywhere along
## one: `metres_to(lane, at, target)`. Where that is shorter the other way,
## `turn_round(lane, from)` is the way round in the road. The whole way at once, as a line
## to draw, is `route(lane, at, target)`, from the lane `lane_for(at, heading)` a car is on.
##
## The streets and the roads meet at the gates of the city: where a road reaches one, the
## street runs out from the nearest corner to meet it, a lane each way. Nothing is crossed
## at a gate: the road runs on as the street.

const CityPlan := preload("res://core/city_plan.gd")

const STREET := 0
## A road between towns.
const ROAD := 1

## How far to the side of a street's middle its lanes run (a little further out on a wide
## one), and of a road's (m).
const STREET_OFFSET := 2.8
const WIDER := 0.1
const ROAD_OFFSET := 2.25
## Where cars are parked in the narrow streets too, everyone drives this much nearer to the
## middle: a bus gets by them, and another comes the other way. What is parked takes so much
## of the street from its kerb, and what drives keeps a hand's breadth off it (m).
const PAST_PARKED := 0.55
const PARKED_TAKES := 2.1
## What turning back costs on the way somewhere, in metres of driving: a car goes round
## the block before it turns in the road to save less than this.
const TURN_BACK := 40.0
## How much further away a lane that goes across a car's heading counts as (`lane_for`).
const ACROSS := 8.0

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
## How long each lane is (m), along its line.
var lengths := PackedFloat32Array()
## For each junction, the lanes leaving it, in the order they were added. (The order is
## what a car's choice among them is drawn from, so it is part of what a region gives.)
var _leaving: Array[PackedInt32Array] = []
var _back := PackedInt32Array()
## +1 where the region drives on the right, -1 on the left.
var _side := 1.0
## A street's width (m): how deep into a dead end a car swings to come back out.
var _street_width := 12.0
## How much nearer to the middle of a street its lanes are (PAST_PARKED, or 0).
var in_by := 0.0
## The junction at each node of the city's plan that has a street.
var _corners := {}
## For each road between towns, its lane from a to b and its lane back.
var _road_lanes := PackedInt32Array()
## The lanes that arrive at each junction.
var _arriving: Array[PackedInt32Array] = []
## For a lane someone has asked the way to: how far it is to its start from the end of the
## other lanes (a Search), worked out only as far as someone has asked from. The last few.
var _ways_to := {}
const WAYS_KEPT := 48
## The last point someone asked the way to, and where that way ends (see `_goal`).
var _asked := Vector3.INF
var _asked_goal: Array = []
## For each lane, the box its line fits in across the ground.
var _boxes: Array[Rect2] = []
## Vector2i cell of NEAR metres -> the lanes whose boxes reach into it.
var _cells := {}
const NEAR := 64.0


## How far every lane's end is from the start of one lane, worked out from that lane
## outwards: a car two streets off costs two streets of searching, not a city of them.
class Search:
	var far := PackedFloat64Array()
	var _lanes: RefCounted
	var _costs := PackedFloat64Array()  # a heap, with the lane of each entry beside it
	var _ids := PackedInt32Array()
	var _settled := PackedByteArray()

	func _init(lanes: RefCounted, goal: int) -> void:
		_lanes = lanes
		far.resize(lanes.from.size())
		far.fill(INF)
		_settled.resize(far.size())
		_spread(goal, 0.0)

	func from_end_of(lane: int) -> float:
		seek(lane, far.size() * 8)
		return far[lane]

	## Goes on until it is known how far it is from the end of `lane`, for so many lanes at
	## most. Returns how many of those are left, or -1 when it is not known yet.
	func seek(lane: int, looks: int) -> int:
		while not _settled[lane] and not _ids.is_empty():
			if looks == 0:
				return -1
			looks -= 1
			var cost := _costs[0]
			var next := _pop()
			if _settled[next]:
				continue
			_settled[next] = 1
			_spread(next, cost + _lanes.lengths[next])
		return looks

	## Whoever arrives where `lane` begins can take it, and is `cost` from the goal then.
	func _spread(lane: int, cost: float) -> void:
		for before: int in _lanes._arriving[_lanes.from[lane]]:
			var total: float = cost + (TURN_BACK if lane == _lanes._back[before] else 0.0)
			if total < far[before]:
				far[before] = total
				_push(before, total)

	func _push(lane: int, cost: float) -> void:
		_ids.append(lane)
		_costs.append(cost)
		var k := _ids.size() - 1
		while k > 0:
			var up := (k - 1) >> 1
			if _costs[up] <= cost:
				break
			_costs[k] = _costs[up]
			_ids[k] = _ids[up]
			k = up
		_costs[k] = cost
		_ids[k] = lane

	func _pop() -> int:
		var top := _ids[0]
		var last := _ids.size() - 1
		var lane := _ids[last]
		var cost := _costs[last]
		_ids.resize(last)
		_costs.resize(last)
		if last > 0:
			var k := 0
			while true:
				var below := k * 2 + 1
				if below >= last:
					break
				if below + 1 < last and _costs[below + 1] < _costs[below]:
					below += 1
				if _costs[below] >= cost:
					break
				_costs[k] = _costs[below]
				_ids[k] = _ids[below]
				k = below
			_costs[k] = cost
			_ids[k] = lane
		return top


func add_junction(at: Vector3, place: int) -> int:
	junctions.append(at)
	places.append(place)
	_leaving.append(PackedInt32Array())
	_arriving.append(PackedInt32Array())
	return junctions.size() - 1


func add_lane(a: int, b: int, kind: int, line: PackedVector3Array) -> int:
	var id := from.size()
	if kind == STREET and places[b] == GATE:
		ways_out += 1
	from.append(a)
	to.append(b)
	kinds.append(kind)
	lines.append(line)
	var length := 0.0
	var box := Rect2(line[0].x, line[0].z, 0, 0)
	for k in range(1, line.size()):
		length += line[k - 1].distance_to(line[k])
		box = box.expand(Vector2(line[k].x, line[k].z))
	lengths.append(length)
	_boxes.append(box)
	_back.append(-1)
	_leaving[a].append(id)
	_arriving[b].append(id)
	for x in range(floori(box.position.x / NEAR), floori(box.end.x / NEAR) + 1):
		for z in range(floori(box.position.y / NEAR), floori(box.end.y / NEAR) + 1):
			if not _cells.has(Vector2i(x, z)):
				_cells[Vector2i(x, z)] = PackedInt32Array()
			_cells[Vector2i(x, z)].append(id)
	_ways_to.clear()
	_asked = Vector3.INF
	return id


## Two lanes that are the two directions of one road.
func pair(lane: int, other: int) -> void:
	_back[lane] = other
	_back[other] = lane
	_ways_to.clear()
	_asked = Vector3.INF


func leaving(junction: int) -> PackedInt32Array:
	return _leaving[junction]


## The lane the other way along the same road, or -1.
func back(lane: int) -> int:
	return _back[lane]


## How wide the street a lane is of is (m), by how far apart its two lanes are.
func street_width(lane: int) -> float:
	var other := _back[lane]
	if other < 0:
		return CityPlan.USUAL_WIDTH
	var here := point_at(lane, lengths[lane] * 0.5)
	var over := point_at(other, along(other, here))
	var off := Vector2(here.x - over.x, here.z - over.z).length() * 0.5 + in_by
	return CityPlan.USUAL_WIDTH + maxf(0.0, (off - STREET_OFFSET) / WIDER)


## How much further it is from the middle of a lane to its kerb than in a street of the usual
## width (m).
func further_to_kerb(lane: int) -> float:
	return (street_width(lane) - CityPlan.USUAL_WIDTH) * (0.5 - WIDER) + in_by if kinds[lane] == STREET else 0.0


## How far over to its kerb somebody can go who is so wide (half of it, m), with cars parked there.
func room_beside(lane: int, half: float) -> float:
	if in_by == 0.0 or kinds[lane] != STREET:
		return INF
	return maxf(0.0, CityPlan.USUAL_WIDTH * 0.5 - STREET_OFFSET + further_to_kerb(lane) - PARKED_TAKES - half)


## The lane from one junction to another, or -1.
func between(a: int, b: int) -> int:
	for lane in _leaving[a]:
		if to[lane] == b:
			return lane
	return -1


## The junction where two of the lines of the city's plan cross (see core/city_plan.gd), or -1
## where no street does.
func corner(across: int, down: int) -> int:
	return _corners.get(Vector2i(across, down), -1)


## The lanes that may be within NEAR metres of a place, in order.
func _around(p: Vector2) -> Array:
	var found := {}
	var cell := Vector2i(floori(p.x / NEAR), floori(p.y / NEAR))
	for x in range(-1, 2):
		for z in range(-1, 2):
			for lane: int in _cells.get(cell + Vector2i(x, z), PackedInt32Array()):
				found[lane] = true
	var out := found.keys()
	out.sort()
	return out


## The streets' lanes that come within so many metres of a place, the ways out of town not
## among them.
func streets_near(at: Vector3, metres: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var p := Vector2(at.x, at.z)
	var reach := ceili(metres / NEAR)
	var cell := Vector2i(floori(p.x / NEAR), floori(p.y / NEAR))
	var seen := {}
	for x in range(-reach, reach + 1):
		for z in range(-reach, reach + 1):
			for lane: int in _cells.get(cell + Vector2i(x, z), PackedInt32Array()):
				if not seen.has(lane):
					seen[lane] = true
					if kinds[lane] == STREET and places[from[lane]] == CORNER and not leads_out(lane) and _outside(_boxes[lane], p) < metres:
						out.append(lane)
	return out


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


# --- The shortest way somewhere ---------------------------------------------------------

## The lane to take at the end of `lane` to get to `target` by the shortest way: along
## the lanes to the one that passes nearest the target, and along that to the point
## beside it. Turning back at the junction is a way like any other, at `TURN_BACK`
## metres more. -1 only where no lane leads on at all; where lanes lead on but none of
## them to the target (a road that joins nothing), the first of them.
func toward(lane: int, target: Vector3) -> int:
	var goal := _goal(target)
	var best := -1
	var least := INF
	for next in _leaving[to[lane]]:
		var cost := _from_start(next, goal) + (TURN_BACK if next == _back[lane] else 0.0)
		if cost < least or best < 0:
			least = cost
			best = next
	return best


## How far it is to `target` (m) for a car at `at` on `lane` that drives on: to the point
## of the lanes nearest the target, by the shortest way. INF: no way. (What crossing a
## junction adds is not counted: any two ways across a grid cross about as many.)
func metres_to(lane: int, at: Vector3, target: Vector3) -> float:
	return _from_point(lane, at, _goal(target))


## The lane that passes nearest a point (across the ground: heights are not looked at).
func nearest_lane(point: Vector3) -> int:
	return _goal(point)[0]


## How far along a lane (m from its start) the point of it nearest `point` is.
func along(lane: int, point: Vector3) -> float:
	var line := lines[lane]
	var p := Vector2(point.x, point.z)
	var least := INF
	var at := 0.0
	var passed := 0.0
	var a := Vector2(line[0].x, line[0].z)
	for k in range(1, line.size()):
		var b := Vector2(line[k].x, line[k].z)
		var near := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := p.distance_squared_to(near)
		if d < least:
			least = d
			at = passed + a.distance_to(near)
		passed += line[k - 1].distance_to(line[k])
		a = b
	return at


## The point of a lane so many metres along it (its last point from its length on).
func point_at(lane: int, metres: float) -> Vector3:
	var line := lines[lane]
	for k in range(1, line.size()):
		var step := line[k - 1].distance_to(line[k])
		if metres <= step:
			return line[k - 1].lerp(line[k], maxf(metres, 0.0) / step)
		metres -= step
	return line[line.size() - 1]


## Which of a lane's points comes next for a car beside `at`: the index of the first
## one further along than the point of the lane nearest `at` (the number of points
## where there is none).
func next_point(lane: int, at: Vector3) -> int:
	var line := lines[lane]
	var here := along(lane, at) + 0.5
	var passed := 0.0
	for k in range(1, line.size()):
		passed += line[k - 1].distance_to(line[k])
		if passed > here:
			return k
	return line.size()


## The points that take a car round in the road from `from` on a lane onto the lane
## the other way: out ahead of it and round in a half circle as wide as the two lanes
## are apart, ending on the lane back beside where it began. Empty where there is no
## lane back, or the lane ends at `from` (the junction is where to turn).
func turn_round(lane: int, from: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var other := _back[lane]
	if other < 0:
		return out
	var here := along(lane, from)
	var start := point_at(lane, here)
	var ahead := point_at(lane, here + 1.0) - start
	ahead.y = 0.0
	if ahead.length() < 0.5:
		return out
	ahead = ahead.normalized()
	var across := (point_at(other, along(other, start)) - start) * 0.5
	var reach := Vector2(across.x, across.z).length()
	for k in range(1, 5):
		var angle := PI * k / 4.0
		out.append(start + across * (1.0 - cos(angle)) + ahead * reach * sin(angle))
	return out


## The lane a car at a place, pointing along `heading`, is on: the nearest that goes its
## way (one that goes across it counts as `ACROSS` metres further, one against it as twice
## that: a car on the wrong side of the road is on the lane beside it).
func lane_for(at: Vector3, heading: Vector3) -> int:
	var near := _best_lane(at, heading, _around(Vector2(at.x, at.z)))
	return near[0] if near[1] < NEAR else _best_lane(at, heading, range(lines.size()))[0]


func _best_lane(at: Vector3, heading: Vector3, among: Array) -> Array:
	var best := -1
	var least := INF
	var p := Vector2(at.x, at.z)
	var ahead := Vector2(heading.x, heading.z).normalized()
	for lane: int in among:
		if _outside(_boxes[lane], p) >= least:
			continue
		var line := lines[lane]
		var a := Vector2(line[0].x, line[0].z)
		for k in range(1, line.size()):
			var b := Vector2(line[k].x, line[k].z)
			var cost := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) + ACROSS * (1.0 - (b - a).normalized().dot(ahead))
			if cost < least:
				least = cost
				best = lane
			a = b
	return [best, least]


## The points to drive through from `at` on `lane` to beside `target`, by the shortest
## way, round in the road first where that is shorter. Empty: no way.
func route(lane: int, at: Vector3, target: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var goal := _goal(target)
	if lane < 0 or goal[0] < 0:
		return out
	var other := _back[lane]
	if other >= 0 and _from_point(other, at, goal) + TURN_BACK < _from_point(lane, at, goal):
		lane = other
	if _from_point(lane, at, goal) == INF:
		return out
	var here := along(lane, at)
	for k in lines.size() + 1:  # (each lane at most once, and the first again, from its start)
		var stop := INF
		for g in [0, 2]:
			if lane == goal[g] and goal[g + 1] >= here:
				stop = goal[g + 1]
		_add_stretch(out, lane, here, minf(stop, lengths[lane]))
		if stop < INF:
			break
		var next := toward(lane, target)
		out.append_array(turn(lane, next))
		lane = next
		here = 0.0
	return out


## Adds a lane's points from so many metres along it to so many.
func _add_stretch(out: PackedVector3Array, lane: int, start: float, stop: float) -> void:
	var line := lines[lane]
	var first := point_at(lane, start)
	if out.is_empty() or not out[out.size() - 1].is_equal_approx(first):
		out.append(first)
	var passed := 0.0
	for k in range(1, line.size()):
		passed += line[k - 1].distance_to(line[k])
		if passed >= stop:
			break
		if passed > start:
			out.append(line[k])
	out.append(point_at(lane, stop))


## How far a point is outside a box (0 inside it).
static func _outside(box: Rect2, p: Vector2) -> float:
	return Vector2(maxf(maxf(box.position.x - p.x, p.x - box.end.x), 0.0), maxf(maxf(box.position.y - p.y, p.y - box.end.y), 0.0)).length()


## Where a way to `target` ends: the lane that passes nearest it and how far along that
## lane it is, then the lane the other way along the same road (or -1) and how far along
## that. Kept for the last point asked about: the two questions of one look at the way
## are about the same place, and so is everyone's while you stand still.
func _goal(target: Vector3) -> Array:
	if target.is_equal_approx(_asked):
		return _asked_goal
	var p := Vector2(target.x, target.z)
	var near := _nearest_among(p, _around(p))
	var best: int = near[0] if near[1] < NEAR * NEAR else _nearest_among(p, range(lines.size()))[0]
	var other := _back[best] if best >= 0 else -1
	_asked = target
	_asked_goal = [best, along(best, target) if best >= 0 else 0.0, other, along(other, target) if other >= 0 else 0.0]
	return _asked_goal


func _nearest_among(p: Vector2, among: Array) -> Array:
	var best := -1
	var least := INF
	for lane: int in among:
		# (No nearer than its box: most lanes are ruled out without looking at their points.)
		var box := _boxes[lane]
		var outside := Vector2(maxf(maxf(box.position.x - p.x, p.x - box.end.x), 0.0), maxf(maxf(box.position.y - p.y, p.y - box.end.y), 0.0))
		if outside.length_squared() >= least:
			continue
		var line := lines[lane]
		var a := Vector2(line[0].x, line[0].z)
		for k in range(1, line.size()):
			var b := Vector2(line[k].x, line[k].z)
			var d := p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			if d < least:
				least = d
				best = lane
			a = b
	return [best, least]


## From `at` on `lane`, driving on, to where the goal is (see `_goal`).
func _from_point(lane: int, at: Vector3, goal: Array) -> float:
	var here := along(lane, at)
	var least := INF
	for g in [0, 2]:
		if lane == goal[g] and goal[g + 1] >= here:
			least = goal[g + 1] - here
	var left := lengths[lane] - here
	for next in _leaving[to[lane]]:
		least = minf(least, left + _from_start(next, goal) + (TURN_BACK if next == _back[lane] else 0.0))
	return least


## From the start of `lane` to where the goal is.
func _from_start(lane: int, goal: Array) -> float:
	var least := INF
	for g in [0, 2]:
		var goal_lane: int = goal[g]
		if goal_lane < 0:
			continue
		var beside: float = goal[g + 1]
		least = minf(least, beside if lane == goal_lane else lengths[lane] + _ends_to(goal_lane).from_end_of(lane) + beside)
	return least


## So many lanes are looked at in one picture to find the way for those who can wait for it.
const LOOKS := 48
var _looks := LOOKS
var _looked_in := -1


## Whether it is known how far `target` is for who drives on `lane`: if not, the search goes
## on a bit. Ask again in the next picture. (From the other end of a city it goes over all of
## its lanes; `metres_to` does that at once.)
func seek(lane: int, target: Vector3) -> bool:
	var goal := _goal(target)
	if lane < 0:
		return true
	if _looked_in != Engine.get_process_frames():
		_looked_in = Engine.get_process_frames()
		_looks = LOOKS
	for g in [0, 2]:
		if goal[g] < 0:
			continue
		var search := _ends_to(goal[g])
		for next in _leaving[to[lane]]:
			var left := search.seek(next, _looks)
			_looks = maxi(left, 0)
			if left < 0:
				return false
	return true


## How far it is from the end of the lanes to the start of `goal` (see `_ways_to`).
func _ends_to(goal: int) -> Search:
	if not _ways_to.has(goal):
		if _ways_to.size() >= WAYS_KEPT:
			_ways_to.erase(_ways_to.keys()[0])
		_ways_to[goal] = Search.new(self, goal)
	return _ways_to[goal]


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
		var met: Variant = Geometry2D.line_intersects_line(Vector2(p0.x, p0.z), Vector2(d1.x, d1.z), Vector2(p2.x, p2.z), Vector2(d2.x, d2.z))
		control = Vector3(met.x, at.y, met.y) if met != null else at
	var points := PackedVector3Array()
	for k in range(1, 7):
		var t := k / 6.0
		points.append(p0.lerp(control, t).lerp(control.lerp(p2, t), t))
	return points


## How far to the side of a street's middle the lane going `dir` runs.
func _beside_street(dir: Vector3, width := CityPlan.USUAL_WIDTH) -> Vector3:
	return Vector3(-dir.z, 0, dir.x) * (STREET_OFFSET - in_by + (width - CityPlan.USUAL_WIDTH) * WIDER) * _side


## The lanes of a region. cfg: its "city" settings. network: the RoadNetwork, or null for
## a city with no country around it. side: +1 to drive on the right, -1 on the left.
static func on_wheels(cfg: Dictionary, network: RefCounted, side: float) -> RefCounted:
	var lanes: RefCounted = load("res://core/lanes.gd").new()
	lanes._side = side
	lanes._street_width = float(cfg.get("road_width", 12.0))
	lanes.in_by = PAST_PARKED if cfg.get("streets", {}).has("parked") else 0.0
	lanes._streets(cfg)
	if network != null:
		lanes._roads(network)
		lanes._gates()
	return lanes


## The city's streets: a junction at every intersection, a lane each way along every street
## between two of them. (A junction's lanes are added east, west, south, north: the order
## a car's choice among them is drawn from.)
func _streets(cfg: Dictionary) -> void:
	var plan: CityPlan = CityPlan.of(cfg)
	for i in range(plan.first.x, plan.first.x + plan.across + 1):
		for j in range(plan.first.y, plan.first.y + plan.down + 1):
			if not plan.next_to(Vector2i(i, j)).is_empty():
				var at := plan.node(Vector2i(i, j))
				_corners[Vector2i(i, j)] = add_junction(Vector3(at.x, 0, at.y), CORNER)
	for line: Vector2i in _corners:
		for other in plan.next_to(line):
			var here: int = _corners[line]
			var there: int = _corners[other]
			var pa := junctions[here]
			var pb := junctions[there]
			var dir := (pb - pa).normalized()
			var off := _beside_street(dir, plan.width(line if line < other else other, line.x == other.x))
			var lane := add_lane(here, there, STREET, PackedVector3Array([
				pa + dir * (plan.mouth(line, other) + 1.0) + off, pb - dir * (plan.mouth(other, line) + 1.0) + off]))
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
		var start := minf(margin, pa.distance_to(pg) * 0.3)  # (a gate can be right at the corner)
		var out := add_lane(near, gate, STREET, PackedVector3Array([pa + dir * start + off, pg + off]))
		var into := add_lane(gate, near, STREET, PackedVector3Array([pg - off, pa + dir * start - off]))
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
