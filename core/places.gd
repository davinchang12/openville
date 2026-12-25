extends RefCounted
## Where something is, by what it is called and never by its coordinates: a shop, a
## landmark, a town, the pier, home, a room, someone. So a mission (docs/missions.md)
## still knows its way when the city has grown.
##
##   {"shop": "LAUNDROMAT"}      the pavement in front of it ("nth": 1 for the next of that name)
##   {"counter": "CORNER DELI"}     inside a walk-in shop, where you stand to buy
##   {"landmark": "hospital"}    in front of it
##   {"town": "Ashby"}           at a door there ("nth" for another one)
##   {"pier": "start"|"end"}     on its planks; before the start of them, on the land there
##   {"home": "front"|"garage"|"room"}
##   {"hall": "bank", "spot": "vault"}   a place in a room (core/interior.gd)
##   {"who": "teo"}, {"car": "van"}      wherever they are now (in a mission)
##   {"station": "Ashby"}        on the platform of the trains that call there, by the edge
##   {"stop": "Heron Beach"}     by the sign of a bus stop ("nth" where a line calls twice)
##   {"site": "base.coaster"}    what lies on the sea floor (core/sea_sites.gd), beside it
##   {"moored": "base.skiff"}    on the quay by where one is moored ("nth" for the next)
##   {"at": [x, z]}              as it says, for tests
##
## or a part of the land by its own name (core/town_places.gd): a corner of the streets, a
## stretch of the shore, a side of a village.
##
## and with any of them "offset": [right, up, out] in metres, as you see it standing with
## your back to it ("out": towards the street), "turn": degrees, "road": true for the
## nearest side of a road, facing the way its cars go, and "afloat": true for the top of the
## water there.
##
## What comes back stands on the ground there and faces out (-Z), or away from the thing.

const TownPlaces := preload("res://core/town_places.gd")

const NOWHERE := Transform3D(Basis.IDENTITY, Vector3.INF)
## How far to the side of its lane a car stands at the kerb (m).
const KERB := 2.1


static func known(where: Transform3D) -> bool:
	return where.origin != Vector3.INF


## run: the mission whose cast and cars "who" and "car" are of (core/mission_run.gd).
static func find(world: Node, where: Dictionary, run: Node = null) -> Transform3D:
	var spot := _named(world, where, run)
	if not known(spot):
		return NOWHERE
	var level := where.has("counter") or where.has("hall") or _on_the_planks(where) or where.has("home") or where.has("who") or where.has("car") or where.has("station")
	if where.has("offset"):
		var aside: Array = where["offset"]
		spot.origin += spot.basis * Vector3(float(aside[0]), float(aside[1]), -float(aside[2]))
	if where.has("turn"):
		spot.basis = spot.basis * Basis(Vector3.UP, deg_to_rad(float(where["turn"])))
	if where.get("road", false):
		return at_the_kerb(world, spot.origin)
	if where.get("afloat", false):
		spot.origin.y = world.world_gen.sea_level
		return spot
	if where.has("site"):
		spot.origin.y = world.world_gen.height(spot.origin.x, spot.origin.z) + (float(where["offset"][1]) if where.has("offset") else 0.0)
		return spot
	if not level:
		spot.origin.y = ground(world, spot.origin) + (float(where["offset"][1]) if where.has("offset") else 0.0)
	return spot


## At the pier, and not on the land before it?
static func _on_the_planks(where: Dictionary) -> bool:
	return where.has("pier") and not (where["pier"] == "start" and where.has("offset") and float(where["offset"][2]) < 0.0)


static func _named(world: Node, where: Dictionary, run: Node) -> Transform3D:
	if where.has("shop"):
		return _outward(world, _shop(world, String(where["shop"]), int(where.get("nth", 0))))
	if where.has("counter"):
		for c: Dictionary in world.shop_counters:
			if c["shop"] == where["counter"]:
				var facing := Basis(Vector3.UP, float(c["yaw"]))
				var till: Vector3 = c["counter"]
				return Transform3D(facing, Vector3(till.x, ground(world, till), till.z) - facing.z * 1.4)
	if where.has("landmark"):
		var place: Dictionary = world.landmark(String(where["landmark"]))
		if not place.is_empty():
			return Transform3D(Basis(Vector3.UP, float(place["yaw"])), place["pos"])
	if where.has("town"):
		return _outward(world, _town(world, String(where["town"]), int(where.get("nth", 0))))
	if where.has("pier") and world.pier:
		var start: Vector3 = world.pier.get_meta("start")
		var end: Vector3 = world.pier.get_meta("end")
		var along := (end - start).normalized()
		var from := end - along * 4.0 if where["pier"] == "end" else start
		return Transform3D(_facing(along), from)
	if where.has("home") and world.home:
		var facade: Transform3D = world.home.global_transform
		var room: Rect2 = world.home.layout["garage"]
		match String(where["home"]):
			"garage":
				return facade.translated_local(Vector3(0, 0, room.get_center().y))
			"room":
				return facade.translated_local(Vector3(0, 0, room.end.y + 2.6))
		return facade.translated_local(Vector3(0, 0, -1.6))
	if where.has("hall"):
		var room := hall(world, String(where["hall"]))
		return room.spot(String(where.get("spot", "door"))) if room else NOWHERE
	if where.has("who") and run:
		var person: Node3D = run.person(String(where["who"]))
		return person.global_transform if person else NOWHERE
	if where.has("car") and run:
		var car: Node3D = run.car(String(where["car"]))
		return Transform3D(Basis(Vector3.UP, car.global_rotation.y), car.global_position) if car else NOWHERE
	if where.has("station"):
		return _station(world, String(where["station"]))
	if where.has("stop"):
		return _stop(world, String(where["stop"]), int(where.get("nth", 0)))
	if where.has("site"):
		return _site(world, String(where["site"]), int(where.get("nth", 0)))
	if where.has("moored"):
		return _moored(world, String(where["moored"]), int(where.get("nth", 0)))
	if where.has("at"):
		return _outward(world, Vector3(float(where["at"][0]), 0.0, float(where["at"][1])))
	return TownPlaces.named(world, where)


## The pavement in front of a shop: the one you can walk into where there is one.
static func _shop(world: Node, called: String, nth: int) -> Vector3:
	var found: Array[Vector3] = world.jobs.shops_called(called)
	for c: Dictionary in world.shop_counters:
		if c["shop"] == called:
			var door: Vector3 = (c["door"] as Transform3D).origin
			found.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(door) < b.distance_squared_to(door))
	return Vector3.INF if found.is_empty() else found[nth % found.size()]


static func _town(world: Node, called: String, nth: int) -> Vector3:
	var doors: Array = world.jobs.destinations.filter(func(d: Dictionary) -> bool: return d["place"] == called)
	return Vector3.INF if doors.is_empty() else doors[nth % doors.size()]["pos"]


## The middle of the platform the next train calls at, a step and a half from its edge.
static func _station(world: Node, called: String) -> Transform3D:
	const BACK := 1.6
	var railway: Node = world.systems.get("railway")
	if railway == null or railway.line == null:
		return NOWHERE
	for number in railway.line.stations.size():
		if railway.line.stations[number]["name"] != called:
			continue
		for stop in railway.table.marks.size():
			if railway.station_of(stop) == number:
				return railway.line.on_platform(number, railway.side_of(stop), 0.0, BACK)
	return NOWHERE


## On the pavement under the sign, facing the street.
static func _stop(world: Node, called: String, nth: int) -> Transform3D:
	const ASIDE := 1.9
	const AHEAD := 3.2  # (m before the middle of the bus: by its front door)
	var buses: Node = world.systems.get("buses")
	for stop in buses._stops.size() if buses else 0:
		if english_of(buses, stop) != called:
			continue
		if nth > 0:
			nth -= 1
			continue
		var at: Transform3D = buses._stops[stop][0].stops[buses._stops[stop][1]]["at"]
		var out: Vector3 = at.basis.x.normalized() * world._driving_side()
		return Transform3D(_facing(-out), at.origin + out * ASIDE - at.basis.z.normalized() * AHEAD)
	return NOWHERE


## What a bus stop is called in the files, whatever language the game is in.
static func english_of(buses: Node, stop: int) -> String:
	var named: Variant = buses._stops[stop][0].stops[buses._stops[stop][1]]["name"]
	return String(named["en"]) if named is Dictionary else String(named)


static func _site(world: Node, called: String, nth: int) -> Transform3D:
	for place: Dictionary in world.region.get("world", {}).get("sea_sites", []) if world.water else []:
		if place["site"] != called:
			continue
		if nth == 0:
			return Transform3D(Basis(Vector3.UP, deg_to_rad(float(place.get("yaw", 0.0)))), Vector3(place["at"][0], 0.0, place["at"][1]))
		nth -= 1
	return NOWHERE


## Two steps in from the edge it lies at, facing the water.
static func _moored(world: Node, vehicle: String, nth: int) -> Transform3D:
	const IN := 2.0
	var cfg: Dictionary = world.region.get("world", {}).get("harbour", {})
	var harbour: Node = world.systems.get("harbour")
	for berth: Dictionary in (cfg.get("berths", []) + [cfg.get("lab", {})]) if harbour else []:
		if berth.get("vehicle") != vehicle or berth.has("pontoon") or berth.has("pier"):
			continue
		if nth > 0:
			nth -= 1
			continue
		var front: Transform3D = harbour._front(berth)
		if front == Transform3D():
			return NOWHERE
		if berth == cfg.get("lab"):
			front = front.translated_local(Vector3(0.0, 0.0, harbour.BARGE.y + 0.9))
		return front.translated_local(Vector3(0.0, 0.0, IN))
	return NOWHERE


## The room of the city with that part in it ("bank"), or null.
static func hall(world: Node, role: String) -> Node3D:
	for one: Node3D in world.get_tree().get_nodes_in_group("interior"):
		if one.role == role:
			return one
	return null


## Facing the road that passes nearest.
static func _outward(world: Node, at: Vector3) -> Transform3D:
	if at == Vector3.INF:
		return NOWHERE
	var lane: int = world.lanes.nearest_lane(at)
	var road: Vector3 = world.lanes.point_at(lane, world.lanes.along(lane, at)) if lane >= 0 else at + Vector3.FORWARD
	var out := Vector3(road.x - at.x, 0.0, road.z - at.z)
	return Transform3D(_facing(out), at)


## The side of the road nearest a place, facing the way its cars go.
static func at_the_kerb(world: Node, at: Vector3) -> Transform3D:
	var lane: int = world.lanes.nearest_lane(at)
	if lane < 0:
		return NOWHERE
	# (Not on a crossing, nor half round a corner: a car's length from either end.)
	var along := clampf(world.lanes.along(lane, at), minf(9.0, world.lanes.lengths[lane] * 0.5), maxf(world.lanes.lengths[lane] - 9.0, world.lanes.lengths[lane] * 0.5))
	var on: Vector3 = world.lanes.point_at(lane, along)
	var facing := _facing(world.lanes.point_at(lane, along + 1.0) - world.lanes.point_at(lane, along - 1.0))
	return Transform3D(facing, on + facing.x * (KERB + world.lanes.further_to_kerb(lane)) * world._driving_side())


static func _facing(dir: Vector3) -> Basis:
	return Basis(Vector3.UP, atan2(-dir.x, -dir.z)) if Vector2(dir.x, dir.z).length() > 0.01 else Basis.IDENTITY


## The height of what someone stands on there: a street's pavement, a road, the land.
static func ground(world: Node, at: Vector3) -> float:
	var gen: RefCounted = world.world_gen
	if gen and gen.roads and not gen.in_city(at.x, at.z):
		var road: float = gen.roads.road_height(at.x, at.z)
		if road != INF:
			return road
	return world.surface_at(at.x, at.z).y


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
