extends RefCounted
## One line of the buses: a loop along the lanes (core/lanes.gd) from stop to stop, worked out
## once from where the stops are, and the timetable they drive it by. A place on it is so
## many metres from the start of its first lane.

const Places := preload("res://core/places.gd")
const Timetable := preload("res://core/timetable.gd")
const Lanes := preload("res://core/lanes.gd")

## Turning back is for the end of the road only: it counts as so many metres.
const TURN_BACK := 5000.0
## Round at the end of a road: how wide (m), and how far past the end.
const ROUND := 5.0
const PAST := 6.5

var name: Dictionary = {}
var color := "teal_dark"
## {name, at: Transform3D (at the kerb, facing as the bus does), leg: which of `lanes_`,
## along (m on that lane)}
var stops: Array[Dictionary] = []
## The lanes one after the other, the points that turn into each, and the metres at which
## each begins.
var legs := PackedInt32Array()
var turns: Array[PackedVector3Array] = []
var starts := PackedFloat32Array()
var metres := 0.0
var table: Timetable

var _lanes: RefCounted


func setup(world: Node, cfg: Dictionary, hour: float) -> void:
	_lanes = world.lanes
	name = cfg["name"]
	color = String(cfg.get("color", color))
	for one: Dictionary in cfg["stops"]:
		var there := Vector3(float(one["at"][0]), 0.0, float(one["at"][1]))
		var kerb := Places.at_the_kerb(world, there)
		var lane: int = _lanes.nearest_lane(there)
		stops.append({"name": one["name"], "at": kerb, "lane": lane, "along": _lanes.along(lane, kerb.origin)})
	legs.append(stops[0]["lane"])
	stops[0]["leg"] = 0
	for k in stops.size():
		var from: Dictionary = stops[k]
		var to: Dictionary = stops[(k + 1) % stops.size()]
		if to["lane"] != from["lane"] or to["along"] <= from["along"]:
			legs.append_array(_way(from["lane"], to["lane"]))
		if k + 1 < stops.size():
			to["leg"] = legs.size() - 1
	if legs.size() > 1:
		legs.remove_at(legs.size() - 1)  # (the first again)
	for i in legs.size():
		var before := legs[i - 1]
		var turn := _turn(before, legs[i])
		turns.append(turn)
		if i > 0:
			metres += _long(turn, before)
		starts.append(metres)
		metres += _lanes.lengths[legs[i]]
	metres += _long(turns[0], legs[-1])
	var marks := PackedFloat32Array()
	for stop in stops:
		marks.append(starts[stop["leg"]] + float(stop["along"]))
	table = Timetable.new(marks, metres, float(cfg.get("speed", 7.0)), float(cfg.get("gain", 1.0)), float(cfg.get("stands", 11.0)), float(cfg.get("every", 2.0)) * hour)


## The lanes from the end of one to another, that one the last.
func _way(from: int, to: int) -> PackedInt32Array:
	var cost := {from: 0.0}
	var came := {}
	var open := [from]
	var done := {}
	while not open.is_empty():
		var best := 0
		for k in open.size():
			if cost[open[k]] < cost[open[best]]:
				best = k
		var lane: int = open.pop_at(best)
		if lane == to and came.has(to):
			break
		if done.has(lane):
			continue
		done[lane] = true
		for next: int in _lanes.leaving(_lanes.to[lane]):
			var total: float = cost[lane] + _lanes.lengths[next] + (TURN_BACK if next == _lanes.back(lane) else 0.0)
			if not came.has(next) and next == from or total < float(cost.get(next, INF)):
				cost[next] = total
				came[next] = lane
				open.append(next)
	var out := PackedInt32Array([to])
	var lane: int = came.get(to, from)
	while lane != from:
		out.append(lane)
		lane = came[lane]
	out.reverse()
	return out


## Into a lane from the one before: as the lanes have it, or round at the end of a road.
func _turn(from: int, to: int) -> PackedVector3Array:
	if to != _lanes.back(from) or _lanes.kinds[from] != Lanes.ROAD:
		return _lanes.turn(from, to)
	var line: PackedVector3Array = _lanes.lines[from]
	var end := line[-1]
	var ahead := (end - line[-2]) * Vector3(1, 0, 1)
	ahead = ahead.normalized()
	var over: Vector3 = (_lanes.lines[to][0] - end) * Vector3(1, 0, 1)
	var middle := end + over * 0.5 + ahead * PAST
	var out := PackedVector3Array()
	for k in 9:
		var angle := lerpf(-0.7, PI + 0.7, k / 8.0)
		out.append(middle - over.normalized() * cos(angle) * ROUND + ahead * sin(angle) * ROUND)
	out.append(_lanes.lines[to][0])
	return out


func _long(turn: PackedVector3Array, from: int) -> float:
	var out := 0.0
	var at: Vector3 = _lanes.lines[from][-1]
	for p in turn:
		out += at.distance_to(p)
		at = p
	return out


## Which of the legs a place is on (the next one, in a turn), and how far along its lane.
func leg_at(at: float) -> Dictionary:
	var leg := starts.bsearch(at, false) - 1
	var along := at - starts[leg]
	if along > _lanes.lengths[legs[leg]]:
		leg = (leg + 1) % legs.size()
		along = 0.0
	return {"leg": leg, "along": along}


func point_at(at: float) -> Vector3:
	var there := leg_at(at)
	return _lanes.point_at(legs[there["leg"]], there["along"])
