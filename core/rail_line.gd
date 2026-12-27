extends RefCounted
## Where the railway runs: a double track along the region's "world.railway", laid once when
## the world is made and by the rules the roads are laid by (core/road_network.gd), but
## gentler. Deterministic, so no save keeps it.
##
## - "way" is where it goes, seen from above; it is smoothed into wide curves.
## - The line follows the ground, smoothed, no steeper than "grade". It meets a road at the
##   road's own height, a level crossing, or where "over" says so (and wherever the road is
##   a bridge itself) passes above it.
## - Where the ground is water, or far below, the track is on a viaduct; everywhere else the
##   ground is cut and filled to it (`shape`), as it is for a road.
## - At a station it is level, and has a platform either side (`floor_at`).
##
## "s" is always metres along the line from its first station's end. A frame on it looks
## along growing s (-Z), with the right-hand track at +X.

const RoadNetwork := preload("res://core/road_network.gd")

const STEP := RoadNetwork.STEP
const BUCKET := 64.0
## From the line's middle to the middle of either track, and between a track's rails (m).
const TRACK := 2.0
const GAUGE := 1.5
## Level with the track this far out; then it eases back to nature over BLEND_LEAST, or
## over BLEND_RISE for each metre there is between them.
const HALF_WIDTH := 5.5
const AT_STATION := 11.0
const BLEND_LEAST := 8.0
const BLEND_RISE := 1.8
const REACH := 40.0
## How far above a road the track passes over it, and on a viaduct from this far above the
## ground (m).
const OVER_ROAD := 6.6
const VIADUCT_FROM := 5.0
const UNDER_DECK := 1.4
## From the middle of a bridge to the outside of the walls along its edges (m).
const HALF_DECK := 4.85
## A platform: its edge from the middle of its track, how wide and how high it is, half of
## its length, and how long the ramps at its ends are (m).
const EDGE := 1.52
const PLATFORM_WIDE := 4.2
const PLATFORM_HIGH := 0.9
const PLATFORM_HALF := 32.0
const RAMP := 7.0

## The top of what the track lies on, a point every STEP metres, and 1 where it is a bridge.
var points := PackedVector3Array()
var deck := PackedByteArray()
var length := 0.0
## {name, s, at: Vector3, town: the settlement's name or ""}
var stations: Array[Dictionary] = []
## Level crossings: {s, at: Vector3, road: Vector3 (the way the road goes there)}.
var crossings: Array[Dictionary] = []

var _gen: RefCounted
var _s := PackedFloat32Array()  # metres along, at each point
var _wide := PackedByteArray()  # 1 where there are platforms
var _flat_start := PackedInt32Array()
var _flat_ids := PackedInt32Array()
## The squares of the map (BUCKET m each way) the line has anything to say about: ask this
## first, for nearly everywhere is somewhere else.
var squares := {}
var _corner := Vector2i.ZERO
var _across := Vector2i.ZERO


## gen: the ground with its roads, and without this line yet.
func of(gen: RefCounted) -> void:
	_gen = gen


func build(settings: Dictionary) -> void:
	var way: Array[Vector2] = []
	for p: Array in settings["way"]:
		way.append(Vector2(p[0], p[1]))
	var line := RoadNetwork._smooth(way, 0)
	line = RoadNetwork._resample(RoadNetwork._relax(RoadNetwork._resample(line), 1, 1, int(settings.get("smooth", 60))))
	var over: Array[Vector2] = []
	for p: Array in settings.get("over", []):
		over.append(Vector2(p[0], p[1]))
	var stops: Array[int] = []
	for station: Dictionary in settings["stations"]:
		stops.append(_nearest(line, Vector2(station["at"][0], station["at"][1])))
	_lay(line, stops, over, float(settings.get("grade", 0.045)), float(settings.get("fill", 0.6)))
	_s.resize(points.size())
	for k in range(1, points.size()):
		_s[k] = _s[k - 1] + points[k - 1].distance_to(points[k])
	length = _s[-1]
	for i in stops.size():
		var station: Dictionary = settings["stations"][i]
		stations.append({"name": String(station["name"]), "s": _s[stops[i]], "at": points[stops[i]], "town": String(station.get("town", ""))})
	for one in crossings:
		one["s"] = s_near(one["at"])
	_file()


static func _nearest(line: Array[Vector2], at: Vector2) -> int:
	var best := 0
	for k in line.size():
		if line[k].distance_squared_to(at) < line[best].distance_squared_to(at):
			best = k
	return best


# --- Laying it ----------------------------------------------------------------------------

func _lay(line: Array[Vector2], stops: Array[int], over: Array[Vector2], grade: float, fill: float) -> void:
	var count := line.size()
	var roads: RefCounted = _gen.roads
	var rise := grade * STEP
	var half := ceili((PLATFORM_HALF + RAMP) / STEP)
	var ground := PackedFloat32Array()
	var lowest: float = _gen.sea_level + 2.6
	var y := PackedFloat32Array()
	for p in line:
		var h: float = _gen.height(p.x, p.y)
		ground.append(h)
		y.append(maxf(h, lowest))
	for i in 3:
		y = _averaged(y, 5)
	# As little earth moved as the grade allows: between the lowest line that is over
	# everything and the highest that is under it.
	var above := _reached(y, rise, 1.0)
	var under := _reached(y, rise, -1.0)
	for k in count:
		y[k] = lerpf(under[k], above[k], fill)
	# At a road, its height or well above it.
	var held := {}  # point -> its height
	var bridged: Array[Vector2] = []
	for k in count - 1:
		var road: Dictionary = roads.crossing(line[k], line[k + 1])
		if road.is_empty():
			continue
		var where: Vector2 = road["at"]
		var is_over: bool = road["deck"] or over.any(func(o: Vector2) -> bool: return o.distance_to(where) < 40.0)
		if is_over:
			bridged.append(where)
		else:
			crossings.append({"s": 0.0, "at": Vector3(where.x, road["height"], where.y), "road": road["way"]})
		for j in range(maxi(0, k - 1), mini(count, k + 3)):
			held[j] = road["height"] + (OVER_ROAD if is_over else 0.0)
	var limits := _limits(held, count, rise)
	for k in count:
		y[k] = clampf(y[k], limits[0][k], limits[1][k])
	# Beside a road, the road's height, so that neither is on the other's slope.
	var last := -1
	for k in count:
		if held.has(k) or bridged.any(func(o: Vector2) -> bool: return o.distance_to(line[k]) < 60.0):
			continue
		var road: Dictionary = roads.surface(line[k].x, line[k].y)
		if road.is_empty():
			continue
		var there := clampf(road["height"], limits[0][k], limits[1][k])
		if last >= 0:
			there = clampf(there, held[last] - rise * (k - last), held[last] + rise * (k - last))
		held[k] = there
		last = k
	for stop in stops:
		var from := maxi(0, stop - half)
		var to := mini(count - 1, stop + half)
		var level := 0.0
		var least := -INF
		var most := INF
		for k in range(from, to + 1):
			level += y[k] / (to - from + 1)
			least = maxf(least, limits[0][k])
			most = minf(most, limits[1][k])
		level = clampf(maxf(level, _gen.sea_level + 1.7), least, most)
		for k in range(from, to + 1):
			held[k] = level
	limits = _limits(held, count, rise)
	for k in count:
		y[k] = clampf(y[k], limits[0][k], limits[1][k])
	for i in 6:
		var softer := _averaged(y, 2)
		for k: int in held:
			softer[k] = y[k]
		y = softer
	# On a viaduct over water, a valley or a road.
	var low := PackedByteArray()
	low.resize(count)
	for k in count:
		var wet: bool = ground[k] < _gen.sea_level + 0.3
		var by_a_road := bridged.any(func(o: Vector2) -> bool: return o.distance_to(line[k]) < 26.0)
		low[k] = 1 if wet or by_a_road or y[k] - ground[k] > VIADUCT_FROM else 0
	deck.resize(count)
	_wide.resize(count)
	var k0 := 0
	while k0 < count:
		var k1 := k0
		while k1 < count and low[k1]:
			k1 += 1
		if k1 - k0 >= RoadNetwork.MIN_SPAN:
			for k in range(maxi(0, k0 - 2), mini(count, k1 + 2)):
				deck[k] = 1
		k0 = k1 + 1
	for stop in stops:
		for k in range(maxi(0, stop - half - 1), mini(count, stop + half + 2)):
			deck[k] = 0
			_wide[k] = 1
	for k in count:
		points.append(Vector3(line[k].x, y[k], line[k].y))


static func _averaged(of: PackedFloat32Array, reach: int) -> PackedFloat32Array:
	var out := of.duplicate()
	for k in of.size():
		var total := 0.0
		for o in range(-reach, reach + 1):
			total += of[clampi(k + o, 0, of.size() - 1)]
		out[k] = total / (reach * 2 + 1)
	return out


## The lowest line that is nowhere under `of` and no steeper than `rise` a point (side 1),
## or the highest that is nowhere over it (-1).
static func _reached(of: PackedFloat32Array, rise: float, side: float) -> PackedFloat32Array:
	var out := of.duplicate()
	for k in range(1, out.size()):
		out[k] = side * maxf(side * out[k], side * out[k - 1] - rise)
	for k in range(out.size() - 2, -1, -1):
		out[k] = side * maxf(side * out[k], side * out[k + 1] - rise)
	return out


## Between which heights each point can be and still reach the held ones: [least, most].
static func _limits(held: Dictionary, count: int, rise: float) -> Array[PackedFloat32Array]:
	var least := PackedFloat32Array()
	var most := PackedFloat32Array()
	least.resize(count)
	most.resize(count)
	least.fill(-1e4)
	most.fill(1e4)
	for k: int in held:
		least[k] = held[k]
		most[k] = held[k]
	return [_reached(least, rise, 1.0), _reached(most, rise, -1.0)]


# --- The ground ---------------------------------------------------------------------------

func _file() -> void:
	var box := Rect2(points[0].x, points[0].z, 0, 0)
	for p in points:
		box = box.expand(Vector2(p.x, p.z))
	box = box.grow(REACH)
	_corner = Vector2i((box.position / BUCKET).floor())
	_across = Vector2i((box.end / BUCKET).floor()) - _corner + Vector2i.ONE
	var filed: Array[PackedInt32Array] = []
	filed.resize(_across.x * _across.y)
	for k in points.size() - 1:
		var near := Rect2(points[k].x, points[k].z, 0, 0).expand(Vector2(points[k + 1].x, points[k + 1].z)).grow(REACH)
		var from := Vector2i((near.position / BUCKET).floor()) - _corner
		var to := Vector2i((near.end / BUCKET).floor()) - _corner
		for bz in range(from.y, to.y + 1):
			for bx in range(from.x, to.x + 1):
				filed[bz * _across.x + bx].append(k)
				squares[_corner + Vector2i(bx, bz)] = true
	for ids in filed:
		_flat_start.append(_flat_ids.size())
		_flat_ids.append_array(ids)
	_flat_start.append(_flat_ids.size())


## The segments near a place, as [start, end) into _flat_ids.
func _bucket(x: float, z: float) -> Vector2i:
	var bx := floori(x / BUCKET) - _corner.x
	var bz := floori(z / BUCKET) - _corner.y
	if bx < 0 or bz < 0 or bx >= _across.x or bz >= _across.y:
		return Vector2i.ZERO
	var b := bz * _across.x + bx
	return Vector2i(_flat_start[b], _flat_start[b + 1])


## The nearest of the line, `on_ground` leaving out its bridges: x, the segment (-1: none
## near), y, how far along it (0 to 1), z, how far off (m).
func _nearest_to(x: float, z: float, on_ground: bool) -> Vector3:
	var span := _bucket(x, z)
	var found := Vector3(-1.0, 0.0, INF)
	for i in range(span.x, span.y):
		var k := _flat_ids[i]
		if on_ground and deck[k] and deck[k + 1]:
			continue
		var a := points[k]
		var b := points[k + 1]
		var abx := b.x - a.x
		var abz := b.z - a.z
		var t := clampf(((x - a.x) * abx + (z - a.z) * abz) / maxf(abx * abx + abz * abz, 0.0001), 0.0, 1.0)
		var ex := a.x + abx * t - x
		var ez := a.z + abz * t - z
		var d2 := ex * ex + ez * ez
		if d2 < found.z:
			found = Vector3(k, t, d2)
	found.z = sqrt(found.z)
	return found


## The ground at a place once it is cut and filled for the track, given what it is without.
## Called for every terrain sample there is, so it allocates nothing.
func shape(x: float, z: float, h: float) -> float:
	var near := _nearest_to(x, z, false)
	if near.x < 0.0 or near.z >= REACH:
		return h
	var k := int(near.x)
	if deck[k] and deck[k + 1]:
		# (Under a bridge the ground is left alone, but where a hill would come up through it.)
		h = minf(h, lerpf(points[k].y, points[k + 1].y, near.y) - UNDER_DECK + maxf(0.0, near.z - HALF_WIDTH) / BLEND_RISE)
		near = _nearest_to(x, z, true)
		if near.x < 0.0 or near.z >= REACH:
			return h
		k = int(near.x)
	var flat := AT_STATION if _wide[k] and _wide[k + 1] else HALF_WIDTH
	var y := lerpf(points[k].y, points[k + 1].y, near.y)
	if near.z <= flat:
		return y
	var over := minf(maxf(BLEND_LEAST, absf(y - h) * BLEND_RISE), REACH - flat)
	var share := 1.0 - smoothstep(flat, flat + over, near.z)
	if share <= 0.0:
		return h
	# (A road beside it keeps its own ground.)
	var to_road: float = _gen.roads.distance(x, z)
	var road_edge := RoadNetwork.HALF_WIDTH + RoadNetwork.SHOULDER
	if to_road < road_edge * 2.0:
		share *= smoothstep(road_edge, road_edge * 2.0, to_road)
	return lerpf(h, y, share)


## How far a place is from the middle of the line (m, INF: nowhere near).
func distance(x: float, z: float) -> float:
	return _nearest_to(x, z, false).z


## The walls of its bridges within a box, as [from, to] seen from above, a point of the line at a
## time, where they stand no higher over the ground than `high`: whoever crosses there meets them.
func walls_in(box: Rect2, high: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for k in points.size() - 1:
		if not on_deck(k):
			continue
		var a := Vector2(points[k].x, points[k].z)
		var b := Vector2(points[k + 1].x, points[k + 1].z)
		if not box.has_point(a) and not box.has_point(b):
			continue
		var side := (b - a).normalized().orthogonal() * HALF_DECK
		for edge: Vector2 in [side, -side]:
			if minf(points[k].y - _gen.height(a.x + edge.x, a.y + edge.y), points[k + 1].y - _gen.height(b.x + edge.x, b.y + edge.y)) < high:
				out.append(PackedVector2Array([a + edge, b + edge]))
	return out


## Metres along the line of the place on it nearest to `at`.
func s_near(at: Vector3) -> float:
	var best := 0
	for k in points.size():
		if points[k].distance_squared_to(at) < points[best].distance_squared_to(at):
			best = k
	var out := _s[best]
	var least := INF
	for k in [maxi(best - 1, 0), mini(best, points.size() - 2)]:
		var on := Geometry3D.get_closest_point_to_segment(at, points[k], points[k + 1])
		if on.distance_squared_to(at) < least:
			least = on.distance_squared_to(at)
			out = _s[k] + points[k].distance_to(on)
	return out


# --- Asking it ----------------------------------------------------------------------------

## The line at s: on the ground of the track, upright, looking along growing s. `lean`: with
## its slope, as what stands on the rails does.
func frame(s: float, lean := false) -> Transform3D:
	s = clampf(s, 0.0, length)
	var k := clampi(_s.bsearch(s) - 1, 0, points.size() - 2)
	var t := (s - _s[k]) / maxf(_s[k + 1] - _s[k], 0.0001)
	var at := points[k].cubic_interpolate(points[k + 1], points[maxi(k - 1, 0)], points[mini(k + 2, points.size() - 1)], t)
	var way := _along(k).slerp(_along(k + 1), t)
	if not lean:
		way.y = 0.0
	return Transform3D(Basis.looking_at(way.normalized(), Vector3.UP), at)


## Metres along at the line's own point k.
func s_of(k: int) -> float:
	return _s[k]


## Is the stretch from point k to the next one a bridge?
func on_deck(k: int) -> bool:
	return deck[k] == 1 and deck[k + 1] == 1


func _along(k: int) -> Vector3:
	return (points[mini(k + 1, points.size() - 1)] - points[maxi(k - 1, 0)]).normalized()


## The platform someone walks on at a place, ramps and all, or NAN where there is none. (In
## at the door of a train the floor goes on.)
func floor_at(x: float, z: float) -> float:
	var near := _nearest_to(x, z, false)
	if near.x < 0.0 or near.z < TRACK + 0.2 or near.z > TRACK + EDGE + PLATFORM_WIDE + 0.1 or not _wide[int(near.x)]:
		return NAN
	var s := lerpf(_s[int(near.x)], _s[int(near.x) + 1], near.y)
	for station in stations:
		var off := absf(s - station["s"])
		if off < PLATFORM_HALF + RAMP:
			return station["at"].y + PLATFORM_HIGH * (1.0 - clampf((off - PLATFORM_HALF) / RAMP, 0.0, 1.0))
	return NAN


## A spot on a station's platform: `side` 1 is the one on the right along growing s, `along`
## metres from its middle, `back` from its edge. Facing the track.
func on_platform(station: int, side: float, along: float, back: float) -> Transform3D:
	var here := frame(stations[station]["s"] + along)
	var facing := Basis.looking_at(-here.basis.x * side, Vector3.UP)
	return Transform3D(facing, here * Vector3(side * (TRACK + EDGE + back), PLATFORM_HIGH, 0.0))
