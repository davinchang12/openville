extends RefCounted
## Would a train or a bus be faster than walking there? Between which stops, when it comes and
## how long it all takes, for core/route.gd to offer.
##
## Both services (core/railway.gd, core/buses.gd) say where they call (`calls`), and their
## timetable (core/timetable.gd) says when. One ride and no changing: from one of the stops
## near you to one of those near the goal, on the same line.

## Of each line the so many stops nearest to you, and to the goal.
const NEAREST := 2
## Until the way there is looked up, streets are so much longer than a straight line.
const ROUND_CORNERS := 1.25
## Nobody asks for a walk shorter than this, nor to be there so little sooner (s).
const LEAST_WALK := 90.0
const SAVES := 10.0
## On at a door and settled, off and out of the station (s).
const ON_AND_OFF := 8.0


## Walked at so many m/s; `walk`: how far it is all the way on foot (m).
## Empty: nothing that is faster. Otherwise {service, from, to (its stops), at, off (where they
## are), seconds, on_foot (s it takes to walk)}.
static func best(world: Node, here: Vector3, goal: Vector3, walk: float, pace: float) -> Dictionary:
	var on_foot := walk / pace
	if on_foot < LEAST_WALK or world.wanted.stars > 0:
		return {}
	var found := {}
	for called: String in ["railway", "buses"]:
		var service: Node = world.systems.get(called)
		if service == null or GameState.money < service.fare:
			continue
		for calls: Array in service.calls():
			for from: Dictionary in _nearest(calls, here):
				for to: Dictionary in _nearest(calls, goal):
					if from["stop"] == to["stop"]:
						continue
					var takes := _takes(service, from, to, _flat(here, from["at"]) * ROUND_CORNERS / pace, _flat(to["at"], goal) * ROUND_CORNERS / pace)
					if takes < float(found.get("seconds", INF)):
						found = {"service": service, "from": from["stop"], "to": to["stop"], "at": from["at"], "off": to["at"], "seconds": takes, "on_foot": on_foot, "calls": [from, to]}
	if found.is_empty():
		return {}
	# (The way to the one that looks best, and on from it, as it is.)
	var ways: RefCounted = world.ways_on_foot
	var there: float = ways.length(here, ways.route(here, found["at"]), found["at"])
	var on: float = ways.length(found["off"], ways.route(found["off"], goal), goal)
	found["seconds"] = _takes(found["service"], found["calls"][0], found["calls"][1], there / pace, on / pace)
	found.erase("calls")
	return found if on_foot - found["seconds"] > SAVES else {}


## Seconds: there on foot, until the next comes, on it, and on from where you get off.
static func _takes(service: Node, from: Dictionary, to: Dictionary, there: float, on: float) -> float:
	var table: RefCounted = from["table"]
	var now: float = service.now() + there
	var next: Dictionary = table.next_at(from["k"], now)
	return there + next["wait"] + ON_AND_OFF + table.until(next["unit"], to["k"], now + next["wait"] + 1.0) + on


static func _nearest(calls: Array, place: Vector3) -> Array:
	var near := calls.duplicate()
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _flat(a["at"], place) < _flat(b["at"], place))
	return near.slice(0, NEAREST)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
