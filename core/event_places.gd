extends RefCounted
## Where something that happens by itself (core/random_events.gd) can be set up near you, out
## of your sight, by what its "place" says:
##   corner, front, wall   a spot on the pavement as core/scenarios.gd finds them; "front" may
##                         ask for "shops" (parts of their names)
##   till                  at the counter of a walk-in shop that is open, before whoever serves
##   wild                  out in the country, off the road but not far from one
##   water                 on the sea, off the shore, where you are by it
##   knock, ramp           nowhere: it comes of a car you ran into, or a jump you flew
## "turf": only in a street that is some gang's.
## A spot is {"at", "yaw" (looking at the road)}, and for a till "shop", "clerk" and "out" (the
## way out of the door).

const PLACES := ["corner", "front", "wall", "till", "wild", "water", "knock", "ramp"]
## Set up this far from you (m); nearer than SEEN and in the open you would see it appear.
const SET_UP := Vector2(42.0, 100.0)
const SEEN := 75.0
const TRIES := 8
## Off the road by so much, and no further from one (m); level enough to stand about on (m in 3 m).
const OFF_THE_ROAD := Vector2(30.0, 190.0)
const LEVEL := 0.9
## And no tree this near (m).
const CLEAR := 3.5
const DEEP := 3.5

var world: Node
var rng: RandomNumberGenerator


func _init(p_world: Node, dice: RandomNumberGenerator) -> void:
	world = p_world
	rng = dice


func find(what: Dictionary) -> Dictionary:
	match String(what["place"]):
		"till":
			return _a_till()
		"wild":
			return _in_the_country()
		"water":
			return _on_the_water()
		"knock", "ramp":
			return {}
	return _on_the_pavement(what)


## Are you anywhere it could be?
func could(what: Dictionary) -> bool:
	var here: Vector3 = world.wanted.player_position()
	var gen: RefCounted = world.world_gen
	match String(what["place"]):
		"wild":
			return gen != null and not gen.in_city(here.x, here.z)
		"water":
			return world.water != null and gen != null and world.systems["sea_traffic"].by_the_sea(here)
	return gen == null or gen.in_city(here.x, here.z)


## Appearing there, would it be out of nothing before your eyes?
func in_the_open(at: Vector3) -> bool:
	var here: Vector3 = world.wanted.player_position()
	var camera := world.get_viewport().get_camera_3d()
	return camera != null and camera.is_position_in_frustum(at) and _flat(at, here) < SEEN and world.wanted._clear_line(here, at, false)


func _on_the_pavement(what: Dictionary) -> Dictionary:
	var scenarios: Node = world.systems["scenarios"]
	var here: Vector3 = world.wanted.player_position()
	var beside := Nearby.around(&"npc", here, SET_UP.y + 20.0)
	var shops: Array = what.get("shops", [])
	var gangs: Node = world.systems["gangs"]
	for attempt in (0 if beside.is_empty() else 12):
		var person: Node3D = beside[rng.randi() % beside.size()]
		if person.role != &"pedestrian" or person._abroad:
			continue
		var fits := func(spot: Dictionary) -> bool:
			var gap := _flat(spot["at"], here)
			return spot["place"] == what["place"] and gap > SET_UP.x and gap < SET_UP.y \
					and (shops.is_empty() or shops.any(func(part: String) -> bool: return String(spot.get("name", "")).contains(part)))
		var fit: Array = scenarios.spots(person).filter(fits)
		if fit.is_empty():
			continue
		var spot: Dictionary = fit[rng.randi() % fit.size()]
		if what.has("districts") and world.has_method("district_at") and not world.district_at(spot["at"]) in what["districts"]:
			continue
		if in_the_open(spot["at"]):
			continue
		var gang: String = gangs.turf_at(spot["at"], spot["block"])
		if what.get("turf", false) and gang == "":
			continue
		var ring: Array[Vector3] = person._ring_points(spot["block"])
		var over: Vector3 = -scenarios._inward(ring, spot["side"])
		return {"at": spot["at"], "yaw": atan2(-over.x, -over.z), "shop": spot.get("name", ""), "gang": gang}
	return {}


## Somewhere round you, so far off.
func _off(here: Vector3) -> Vector3:
	var way := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(SET_UP.x, SET_UP.y)
	return here + Vector3(way.x, 0.0, way.y)


func _in_the_country() -> Dictionary:
	var here: Vector3 = world.wanted.player_position()
	var gen: RefCounted = world.world_gen
	for attempt in TRIES:
		var at := _off(here)
		at.y = gen.height(at.x, at.z)
		if gen.in_city(at.x, at.z) or at.y < gen.sea_level + 1.5 or in_the_open(at):
			continue
		if absf(gen.height(at.x + 3.0, at.z) - at.y) > LEVEL or absf(gen.height(at.x, at.z + 3.0) - at.y) > LEVEL:
			continue
		var gap := _flat(to_the_road(at), at)
		if gap > OFF_THE_ROAD.x and gap < OFF_THE_ROAD.y and not world.terrain.has_tree(at, CLEAR):
			return {"at": at, "yaw": rng.randf() * TAU}
	return {}


## The nearest bit of road.
func to_the_road(at: Vector3) -> Vector3:
	var lane: int = world.lanes.nearest_lane(at)
	return world.lanes.point_at(lane, world.lanes.along(lane, at))


func _on_the_water() -> Dictionary:
	var here: Vector3 = world.wanted.player_position()
	for attempt in TRIES:
		var at := _off(here)
		at.y = world.world_gen.sea_level
		if world.water.over_ground(at.x, at.z) > DEEP and not in_the_open(at):
			return {"at": at, "yaw": rng.randf() * TAU}
	return {}


## The counter of a shop with somebody behind it and something in the till.
func _a_till() -> Dictionary:
	var here: Vector3 = world.wanted.player_position()
	var could: Array[Dictionary] = []
	for counter: Dictionary in world.shop_counters:
		var gap := _flat((counter["door"] as Transform3D).origin, here)
		if gap > SET_UP.x and gap < SET_UP.y and may_be_robbed(counter) and not in_the_open((counter["door"] as Transform3D).origin):
			could.append(counter)
	return at_the_till(could[rng.randi() % could.size()]) if not could.is_empty() else {}


func may_be_robbed(counter: Dictionary) -> bool:
	var shop: String = counter["shop"]
	var clerk: Variant = world._clerks.get(shop)
	return is_instance_valid(clerk) and clerk.state == "stand" and world.systems["robbery"].in_till(shop) > 0 \
			and not world.systems["businesses"].owns_shop(shop)


func at_the_till(counter: Dictionary) -> Dictionary:
	var way: Array = counter["way"]
	var out: Array[Vector3] = []
	out.assign(way.slice(-2))
	return {"at": way[-2], "yaw": counter["yaw"], "shop": counter["shop"], "clerk": world._clerks[counter["shop"]], "out": out}


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
