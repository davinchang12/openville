extends RefCounted
## The line a race is run along, made out of the places its course goes through
## (content/regions/<region>/races/): by the lanes from corner to corner, over open country
## or open water round whatever cannot be crossed, straight from one place to the next, or
## through the air in one long bend from ring to ring.
## Everything about it is asked in metres from the start: where the line is, which way it
## goes, where its gates stand, and how fast a bend can be taken.
##
## A leg is a stretch done one way ("by"): most courses have one, a triathlon three.

const Places := preload("res://core/places.gd")
const Lanes := preload("res://core/lanes.gd")
const CityPlan := preload("res://core/city_plan.gd")
const CityBlock := preload("res://core/city_block.gd")
const WorldGen := preload("res://core/world_gen.gd")

## Points of the line are this far apart (m, or a little less, so that they come out even).
const STEP := 5.0
## From one gate to the next (m), by what the leg is done by.
const GATES := {"car": 150.0, "motorbike": 150.0, "bicycle": 160.0, "boat": 120.0, "foot": 90.0, "swim": 28.0}
## How often the line is drawn smooth: a street's corner is cut as a driver cuts it, a way
## over open country has none.
const SMOOTH := {"streets": 1, "country": 12, "water": 14, "straight": 3}
## The squares open country is looked at in (m), what of it can be crossed, and what going
## up or down costs on the way (in flat metres, for each metre in a hundred).
const SQUARE := 24.0
const ROOM := 150.0
const STEEPEST := 0.42
const SLOPE_COSTS := 9.0
const WOOD_COSTS := 2.5  # (between trees: they go round a wood where they can)
const DRY := 1.2
## Nobody goes flat out where there is no road.
const OVER_LAND := 0.65
const DEEP := 2.2
## A stunt ramp is as solid as a house. No square of open country is crossed whose middle is
## this near to one (m): then it stands clear of all the room beside the line, however that cuts
## the corners.
const OFF_RAMPS := 22.0
## So far (m) the line bends out round the end of a railway bridge's wall, unless that is so high
## over the ground that one goes under it. (Not whole squares: the line has to be crossed
## somewhere, and is a bridge for much of the way.) Bent out and drawn smooth in turn, so often.
const OFF_WALLS := 8.6
const HIGH_WALL := 3.5
const BENT_OUT := 24
## How far to the left and to the right of the line there is room for someone passing (m).
## In a street the line keeps to its own side, and the other side is there too, unless
## something is planted down the middle (`_street`); a road is as good as a street.
const ROADSIDE := Vector2(-6.2, 1.6)
## In a bend, and so far out of it, as good as none: its kerb is close on one side, and on the
## other are those who come the other way (m).
const IN_BENDS := Vector2(-1.0, 0.3)
const OUT_OF_BENDS := 12.0
## From the middle of a car to its side, and a hand's breadth (m).
const HALF_CAR := 1.2
## Where cars are parked along the kerb the middle of one that drives keeps this far off it (m).
const PARKED := 3.3
const WIDTHS := {"country": Vector2(-7.0, 7.0), "water": Vector2(-13.0, 13.0), "straight": Vector2(-2.4, 2.4), "air": Vector2(-9.0, 9.0)}
## Through the air the line stays so far off the ground and the water (m), and its points are laid
## so far apart.
const OVER := 9.0
const LAID := 3.0
## A ring that somebody is so far past (m), or has got so far on without (m along), they missed.
## What each one costs is served after the last (s).
const PAST := 20.0
const WITHOUT := 60.0
const MISSED := 5.0

var line := PackedVector3Array()
## The metres between two points of the line, and along all of it (once round).
var step := STEP
var length := 0.0
var laps := 1
## Its end is its start.
var closed := false
## [{by, way, from, to, room}], metres along; room: see WIDTHS. In the streets it goes by the
## street: [[up to so many metres, room]].
var legs: Array[Dictionary] = []
## Metres along of each gate of one lap; the last is the end of it. In the air there is one at
## each place the course goes through but the first.
var gates := PackedFloat32Array()
## The lanes it goes by (core/lanes.gd), where it goes by streets: lane -> true.
var lanes_used := {}
var _rooms: Array = []
var _rings := PackedFloat32Array()  # (shares of the way)
var _on_the_left := false  # they drive there


## False: one of its places is not there, or there is no way between them.
func lay(world: Node, def: Dictionary) -> bool:
	laps = int(def.get("laps", 1))
	_on_the_left = world._driving_side() < 0.0
	closed = laps > 1 or bool(def.get("loop", false))
	var raw := PackedVector3Array()
	var far := 0.0
	for leg: Dictionary in def["legs"]:
		var stops := PackedVector3Array()
		for where: Dictionary in leg["through"]:
			var at := Places.find(world, where)
			if not Places.known(at):
				return false
			stops.append(at.origin)
		if closed:
			stops.append(stops[0])
		var way := String(leg["way"])
		_rooms = []
		_rings = PackedFloat32Array()
		var part := _way(world, way, stops)
		if part.size() < 2:
			return false
		part = _even(part, STEP)
		if way in ["country", "water"]:
			part = _no_dead_ends(part)
		part = _smooth(part, int(SMOOTH.get(way, 0)))
		if way == "country" and world.world_gen.rails:
			part = _round_walls(world.world_gen, part)
		if not _rooms.is_empty():
			# (The corners are cut since: the shares of the way are what stays.)
			var share := _long(part) / float(_rooms[-1][0])
			for one in _rooms:
				one[0] = one[0] * share
		if leg.has("metres"):
			part = _cut(part, float(leg["metres"]))
		var starts := far
		if not raw.is_empty():
			far += raw[raw.size() - 1].distance_to(part[0])
		for k in range(1, part.size()):
			far += part[k - 1].distance_to(part[k])
		raw.append_array(part)
		legs.append({"by": String(leg["by"]), "way": way, "from": starts, "to": far, "room": WIDTHS.get(way, _rooms), "rings": _rings})
	line = _even(raw, STEP)
	step = far / (line.size() - 1)
	length = far
	for leg in legs:
		var long: float = leg["to"] - leg["from"]
		if leg["way"] == "air":
			for share: float in leg["rings"]:
				gates.append(leg["from"] + long * share)
			continue
		var count := maxi(roundi(long / float(GATES[leg["by"]])), 2)
		for k in count:
			gates.append(leg["from"] + long * (k + 1) / count)
	return true


## The whole way, laps and all (m).
func total() -> float:
	return length * laps


## Metres along of the nth gate of the whole race.
func gate_at(nth: int) -> float:
	return length * (nth / gates.size()) + gates[nth % gates.size()]


func leg_at(metres: float) -> Dictionary:
	var m := fposmod(metres, length) if closed else metres
	for leg in legs:
		if m < leg["to"]:
			return leg
	return legs[legs.size() - 1]


## How far to the left and to the right of the line there is room, there, and towards the
## middle of the street for so many metres on: what is planted there begins at a point, while
## past a queue at the lights there is room along the kerb to the very corner.
func room(metres: float, on := 0.0) -> Vector2:
	var m := fposmod(metres, length) if closed else clampf(metres, 0.0, length)
	var leg := leg_at(m)
	if leg["room"] is Vector2:
		return leg["room"]
	var out := Vector2.INF
	for one: Array in leg["room"]:
		if leg["from"] + one[0] > m:
			if out == Vector2.INF:
				out = one[1]
			elif _on_the_left:
				out.y = minf(out.y, one[1].y)
			else:
				out.x = maxf(out.x, one[1].x)
			if leg["from"] + one[0] > m + on:
				break
	return out if out != Vector2.INF else leg["room"][-1][1]


# --- Asked in metres ----------------------------------------------------------------------

func at(metres: float) -> Vector3:
	var k := (fposmod(metres, length) if closed else clampf(metres, 0.0, length)) / step
	var i := mini(int(k), line.size() - 2)
	return line[i].lerp(line[i + 1], k - i)


## Which way it goes there, along the ground.
func ahead(metres: float) -> Vector3:
	var m := metres if closed else clampf(metres, 0.0, length)
	var way := at(m + STEP * 0.6) - at(m - STEP * 0.6)
	way.y = 0.0
	return way.normalized()


## So far to the right of the line.
func beside(metres: float, aside: float) -> Vector3:
	var way := ahead(metres)
	return at(metres) + Vector3(-way.z, 0.0, way.x) * aside


## Standing on the line, facing along it.
func place(metres: float, aside := 0.0) -> Transform3D:
	var way := ahead(metres)
	return Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.z)), beside(metres, aside))


## How far along someone is who was at `last` a moment ago: the nearest point of the line no
## further than `reach` from there.
func along(spot: Vector3, last: float, reach: float) -> float:
	var best := last
	var least := INF
	var m := last - reach if closed else maxf(last - reach, 0.0)
	while m <= last + reach:
		var there := at(m)
		var gap := Vector2(there.x - spot.x, there.z - spot.z).length_squared()
		if gap < least:
			least = gap
			best = m
		m += step
	var here := at(best)
	return best + clampf(ahead(best).dot(Vector3(spot.x - here.x, 0.0, spot.z - here.z)), -step, step)


## How far to the side of the line a spot is that is so far along it (+: right).
func off(spot: Vector3, metres: float) -> float:
	var way := ahead(metres)
	var here := at(metres)
	return (spot.x - here.x) * -way.z + (spot.z - here.z) * way.x


## Through a gate in the air on the way from `was` to `now`? How far from the middle of it (m);
## INF where that is not on this side of it any more, or not yet on the other.
func crossed(metres: float, was: Vector3, now: Vector3) -> float:
	var middle := at(metres)
	var way := ahead(metres)
	var before := way.dot(was - middle)
	var after := way.dot(now - middle)
	if before >= 0.0 or after < 0.0:
		return INF
	return was.lerp(now, before / (before - after)).distance_to(middle)


## Is somebody at a spot, so far along, past a gate in the air for good?
func missed(metres: float, spot: Vector3, so_far: float) -> bool:
	return so_far > metres + WITHOUT or so_far > metres - 2.0 and ahead(metres).dot(spot - at(metres)) > PAST


## How fast each point of the line can be passed by something that holds on by so much
## sideways (m/s²), turns no faster than so much (rad/s), brakes so hard and goes no faster
## than `top`: slow enough in each bend, and braking for it in time.
func paces(holds: float, turns: float, brakes: float, top: float) -> PackedFloat32Array:
	var count := line.size()
	var out := PackedFloat32Array()
	out.resize(count)
	for k in count:
		var before := _point(k) - _point(k - 2)
		var after := _point(k + 2) - _point(k)
		var bend := absf(Vector2(before.x, before.z).angle_to(Vector2(after.x, after.z))) / (step * 2.0)
		var most := top
		var grips := holds
		if leg_at(k * step)["way"] == "country":
			most = top * OVER_LAND
			grips = holds * 0.7
		out[k] = most if bend < 0.0005 else minf(most, minf(sqrt(grips / bend), turns / bend))
	for again in (2 if closed else 1):
		for k in range(count - 2, -1, -1):
			out[k] = minf(out[k], sqrt(out[k + 1] * out[k + 1] + 2.0 * brakes * step))
		if closed:
			out[count - 1] = out[0]
	return out


func pace_at(pace: PackedFloat32Array, metres: float) -> float:
	var k := (fposmod(metres, length) if closed else clampf(metres, 0.0, length)) / step
	var i := mini(int(k), line.size() - 2)
	return lerpf(pace[i], pace[i + 1], k - i)


func _point(k: int) -> Vector3:
	return line[posmod(k, line.size() - 1) if closed else clampi(k, 0, line.size() - 1)]


## Where it goes off the roads, as strips no tree stands on: all the room there is beside the line.
func strips() -> Array:
	var out := []
	for k in range(0, line.size() - 1, 2):
		var leg := leg_at((k + 0.5) * step)
		if leg["way"] == "country" or leg["way"] == "straight":
			var from := line[k]
			var to := line[mini(k + 2, line.size() - 1)]
			var way := Vector2(to.x - from.x, to.z - from.z)
			var room: Vector2 = leg["room"]
			out.append(WorldGen.Keep.new(Vector2(from.x + to.x, from.z + to.z) * 0.5, way.normalized(), Vector2(way.length() * 0.5 + 1.0, maxf(room.y, -room.x)), -INF))
	return out


# --- Laying it ------------------------------------------------------------------------------

func _way(world: Node, how: String, stops: PackedVector3Array) -> PackedVector3Array:
	match how:
		"streets":
			return _by_lanes(world.lanes, stops)
		"country", "water":
			return _across(world.world_gen, stops, how == "water")
		"air":
			return _aloft(world.world_gen, stops)
	return stops


## Through every place in one bend after the other, each as wide as it can be, and never lower
## than so far over what is under it.
func _aloft(gen: RefCounted, stops: PackedVector3Array) -> PackedVector3Array:
	var last := stops.size() - 1
	var ways := PackedVector3Array()
	for k in stops.size():
		var from := stops[last - 1] if closed and k == 0 else stops[maxi(k - 1, 0)]
		var to := stops[1] if closed and k == last else stops[mini(k + 1, last)]
		ways.append(((stops[k] - from).normalized() + (to - stops[k]).normalized()).normalized())
	var out := PackedVector3Array([stops[0]])
	var passes: Array[int] = []
	for k in last:
		var far := stops[k].distance_to(stops[k + 1])
		var count := maxi(ceili(far / LAID), 4)
		for i in range(1, count + 1):
			var t := float(i) / count
			var p := stops[k] * (2.0 * t * t * t - 3.0 * t * t + 1.0) + ways[k] * far * (t * t * t - 2.0 * t * t + t) \
					+ stops[k + 1] * (3.0 * t * t - 2.0 * t * t * t) + ways[k + 1] * far * (t * t * t - t * t)
			if gen:
				p.y = maxf(p.y, maxf(gen.height(p.x, p.z), gen.sea_level) + OVER)
			out.append(p)
		passes.append(out.size() - 1)
	var long := _long(out)
	for k in passes:
		_rings.append(_long(out.slice(0, k + 1)) / long)
	return out


## By the lanes, from corner to corner, never straight back the way it came.
func _by_lanes(lanes: RefCounted, stops: PackedVector3Array) -> PackedVector3Array:
	var map := AStar3D.new()
	map.reserve_space(lanes.junctions.size())
	for k in lanes.junctions.size():
		map.add_point(k, lanes.junctions[k])
	for lane in lanes.from.size():
		map.connect_points(lanes.from[lane], lanes.to[lane], false)
	var way := PackedInt64Array([map.get_closest_point(stops[0])])
	for k in range(1, stops.size()):
		var goal := map.get_closest_point(stops[k])
		var back := way[way.size() - 2] if way.size() > 1 else -1
		if back >= 0 and back != goal:
			map.set_point_disabled(back)
		var part := map.get_id_path(way[way.size() - 1], goal)
		if back >= 0:
			map.set_point_disabled(back, false)
		if part.size() < 2:
			return PackedVector3Array()
		way.append_array(part.slice(1))
	var out := PackedVector3Array()
	var in_bends := IN_BENDS if lanes._side > 0.0 else Vector2(-IN_BENDS.y, -IN_BENDS.x)
	var before := -1
	for k in range(1, way.size()):
		var lane: int = lanes.between(way[k - 1], way[k])
		lanes_used[lane] = true
		if before >= 0:
			out.append_array(lanes.turn(before, lane))
			if _bends(lanes.lines[before], lanes.lines[lane]):
				_rooms.append([_long(out) + OUT_OF_BENDS, in_bends])
		out.append_array(lanes.lines[lane])
		_rooms.append([_long(out), _street(lanes, lane)])
		before = lane
	if closed:
		out.append_array(lanes.turn(before, lanes.between(way[0], way[1])))
		_rooms.append([_long(out), in_bends])
	return out


static func _bends(from: PackedVector3Array, to: PackedVector3Array) -> bool:
	return (from[-1] - from[-2]).angle_to(to[1] - to[0]) > 0.3


## The room to either side of a lane: to the kerb on its own side, and on the other to the
## kerb over there, or to what is planted down the middle of a wide street.
static func _street(lanes: RefCounted, lane: int) -> Vector2:
	var out := ROADSIDE
	if lanes.kinds[lane] == Lanes.STREET:
		var wide: float = lanes.street_width(lane)
		var middle: float = Lanes.STREET_OFFSET - lanes.in_by + (wide - CityPlan.USUAL_WIDTH) * Lanes.WIDER
		out.y = ROADSIDE.y + lanes.further_to_kerb(lane)
		var parked: bool = lanes.in_by > 0.0 or wide >= CityBlock.AVENUE - 0.1
		if parked:
			out.y = minf(out.y, wide * 0.5 - middle - PARKED)  # (cars stand in the bays there)
		out.x = HALF_CAR + CityBlock.MEDIAN * 0.5 - middle if wide >= CityBlock.AVENUE - 0.1 else ROADSIDE.x - lanes.further_to_kerb(lane)
		if parked:
			out.x = maxf(out.x, PARKED - wide * 0.5 - middle)
	return out if lanes._side > 0.0 else Vector2(-out.y, -out.x)


## Over open country, or over open water: round what is too steep or too wet for the one and
## too shallow for the other, round the city, the villages and the yards.
func _across(gen: RefCounted, stops: PackedVector3Array, afloat: bool) -> PackedVector3Array:
	var box := Rect2(stops[0].x, stops[0].z, 0, 0)
	for stop in stops:
		box = box.expand(Vector2(stop.x, stop.z))
	box = box.grow(ROOM)
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i((box.position / SQUARE).floor()), Vector2i((box.size / SQUARE).ceil()) + Vector2i.ONE)
	grid.cell_size = Vector2.ONE * SQUARE
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var wide := grid.region.size.x
	var heights := PackedFloat32Array()
	for j in grid.region.size.y:
		for i in wide:
			var p := Vector2(grid.region.position + Vector2i(i, j)) * SQUARE
			heights.append(gen.height(p.x, p.y))
	for j in grid.region.size.y:
		for i in wide:
			var cell := grid.region.position + Vector2i(i, j)
			var h := heights[j * wide + i]
			if afloat:
				grid.set_point_solid(cell, h > gen.sea_level - DEEP)
				continue
			var slope := maxf(absf(h - heights[j * wide + mini(i + 1, wide - 1)]), absf(h - heights[mini(j + 1, grid.region.size.y - 1) * wide + i])) / SQUARE
			grid.set_point_weight_scale(cell, 1.0 + slope * SLOPE_COSTS + (WOOD_COSTS if gen.is_forest(cell.x * SQUARE, cell.y * SQUARE) else 0.0))
			grid.set_point_solid(cell, h < gen.sea_level + DRY or slope > STEEPEST or _built_on(gen, Vector2(cell) * SQUARE))
	var out := PackedVector3Array()
	for k in range(1, stops.size()):
		var a := _free(grid, stops[k - 1])
		var b := _free(grid, stops[k])
		if a == Vector2i.MAX or b == Vector2i.MAX:
			return PackedVector3Array()
		for p in grid.get_point_path(a, b):
			if out.is_empty() or Vector2(out[out.size() - 1].x, out[out.size() - 1].z) != p:
				out.append(Vector3(p.x, gen.sea_level if afloat else gen.height(p.x, p.y), p.y))
	return out


func _built_on(gen: RefCounted, p: Vector2) -> bool:
	if gen.in_city(p.x, p.y):
		return true
	for ramp: Dictionary in gen.bare:
		var foot: Vector2 = ramp["at"]
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, foot, foot + (ramp["ahead"] as Vector2) * float(ramp["long"]))) < OFF_RAMPS:
			return true
	if gen.roads == null:
		return false
	for one: Dictionary in gen.roads.settlements:
		if p.distance_to(one["center"]) < float(one["radius"]) + 10.0:
			return true
	return gen.roads.on_yard(p.x, p.y, 12.0)


## The square a place is in, or the nearest that can be crossed.
func _free(grid: AStarGrid2D, spot: Vector3) -> Vector2i:
	var here := Vector2i(roundi(spot.x / SQUARE), roundi(spot.z / SQUARE))
	for reach in 9:
		for x in range(-reach, reach + 1):
			for z in range(-reach, reach + 1):
				var cell := here + Vector2i(x, z)
				if maxi(absi(x), absi(z)) == reach and grid.is_in_boundsv(cell) and not grid.is_point_solid(cell):
					return cell
	return Vector2i.MAX


static func _long(points: PackedVector3Array) -> float:
	var out := 0.0
	for k in range(1, points.size()):
		out += points[k - 1].distance_to(points[k])
	return out


## Not into a pocket and back out of it: where the way comes by again within a few metres,
## it goes on from there. (A place it leads through can lie in one.)
static func _no_dead_ends(points: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var k := 0
	while k < points.size():
		out.append(points[k])
		var next := k + 1
		for on in range(mini(k + 36, points.size() - 1), k + 4, -1):
			var gap := points[k].distance_to(points[on])
			if gap < 18.0 and (on - k) * STEP > gap * 2.5:
				next = on
				break
		k = next
	return _even(out, STEP)


## The same line with its points as good as `apart` from each other, first and last kept.
static func _even(points: PackedVector3Array, apart: float) -> PackedVector3Array:
	var long := _long(points)
	var count := maxi(ceili(long / apart), 1)
	var each := long / count
	var out := PackedVector3Array([points[0]])
	var passed := 0.0
	for k in range(1, points.size()):
		var piece := points[k - 1].distance_to(points[k])
		while out.size() < count and passed + piece >= each * out.size():
			out.append(points[k - 1].lerp(points[k], (each * out.size() - passed) / piece))
		passed += piece
	out.append(points[points.size() - 1])
	return out


func _smooth(points: PackedVector3Array, times: int) -> PackedVector3Array:
	var last := points.size() - 1
	for pass_ in times:
		var was := points.duplicate()
		for k in range(0 if closed else 1, last):
			points[k] = was[k] * 0.5 + (was[posmod(k - 1, last)] + was[k + 1]) * 0.25
		if closed:
			points[last] = points[0]
	return points


func _round_walls(gen: RefCounted, points: PackedVector3Array) -> PackedVector3Array:
	var box := Rect2(points[0].x, points[0].z, 0.0, 0.0)
	for p in points:
		box = box.expand(Vector2(p.x, p.z))
	# Which of the points come near one at all, and near which: the others are not asked again.
	var by := {}
	for wall: PackedVector2Array in gen.rails.walls_in(box.grow(OFF_WALLS + STEP), HIGH_WALL):
		for k in range(1, points.size() - 1):
			var here := Vector2(points[k].x, points[k].z)
			if here.distance_to(wall[0]) < OFF_WALLS * 3.0 or here.distance_to(wall[1]) < OFF_WALLS * 3.0:
				by.get_or_add(k, []).append(wall)
	for time in BENT_OUT:
		var moved := false
		for k: int in by:
			var here := Vector2(points[k].x, points[k].z)
			var nearest := Vector2.INF
			for wall: PackedVector2Array in by[k]:
				var on := Geometry2D.get_closest_point_to_segment(here, wall[0], wall[1])
				if on.distance_squared_to(here) < nearest.distance_squared_to(here):
					nearest = on
			if nearest.distance_to(here) < OFF_WALLS:
				here = nearest + (here - nearest).normalized() * OFF_WALLS
				points[k] = Vector3(here.x, points[k].y, here.y)
				moved = true
		if not moved:
			break
		if time < BENT_OUT - 1:
			points = _smooth(points, 1)
	for k: int in by:
		points[k].y = gen.height(points[k].x, points[k].z)
	return points


static func _cut(points: PackedVector3Array, metres: float) -> PackedVector3Array:
	var far := 0.0
	for k in range(1, points.size()):
		far += points[k - 1].distance_to(points[k])
		if far >= metres:
			return points.slice(0, k + 1)
	return points
