extends RefCounted
## Where something that happens by itself (core/random_events.gd) can be set up near you, out
## of your sight, by what its "place" says:
##   corner, front, wall   a spot on the pavement as core/scenarios.gd finds them; "front" may
##                         ask for "shops" (parts of their names)
##   till                  at the counter of a walk-in shop that is open, before whoever serves
##   knock                 nowhere: it comes of a car you ran into (the streets tell of it)
## A spot is {"at", "yaw" (looking at the road)}, and for a till "shop", "clerk" and "out" (the
## way out of the door).

const PLACES := ["corner", "front", "wall", "till", "knock"]
## Set up this far from you (m); nearer than SEEN and in the open you would see it appear.
const SET_UP := Vector2(42.0, 100.0)
const SEEN := 75.0

var world: Node
var rng: RandomNumberGenerator


func _init(p_world: Node, dice: RandomNumberGenerator) -> void:
	world = p_world
	rng = dice


func find(what: Dictionary) -> Dictionary:
	match String(what["place"]):
		"till":
			return _a_till()
		"knock":
			return {}
	return _on_the_pavement(what)


## Appearing there, would it be out of nothing before your eyes?
func in_the_open(at: Vector3) -> bool:
	var here: Vector3 = world.wanted.player_position()
	var camera := world.get_viewport().get_camera_3d()
	return camera != null and camera.is_position_in_frustum(at) and _flat(at, here) < SEEN and world.wanted._clear_line(here, at)


func _on_the_pavement(what: Dictionary) -> Dictionary:
	var scenarios: Node = world.systems["scenarios"]
	var here: Vector3 = world.wanted.player_position()
	var beside := Nearby.around(&"npc", here, SET_UP.y + 20.0)
	var shops: Array = what.get("shops", [])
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
		var ring: Array[Vector3] = person._ring_points(spot["block"])
		var over: Vector3 = -scenarios._inward(ring, spot["side"])
		return {"at": spot["at"], "yaw": atan2(-over.x, -over.z), "shop": spot.get("name", "")}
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
