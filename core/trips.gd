extends Node
## Why the cars of a street are on it. Cars that only pass through have no reason to; here some of
## them are handed one: to park and get out, to be fetched by whoever parked them, to deliver, to
## pick somebody up (content/**/trips, each with its hours, districts and how often). Whoever is
## given one does the rest by themselves (core/trip.gd, core/errand.gd), so nothing here is asked by
## every car: one look now and then for somebody who could, near you only. Further off the street is
## numbers (core/population.gd, core/parked.gd).
##
## A parked car and one that drives are one stock: what turns into a bay stands there from then on
## with the same body, and what drives out of one is the car that stood in it. How full the bays are
## goes by the district and the hour, so where there are too few cars more come than go.

const Trip := preload("res://core/trip.gd")
const IntoBay := preload("res://core/into_bay.gd")
const Errand := preload("res://core/errand.gd")
const PersonScript := preload("res://core/person.gd")
const HandProps := preload("res://core/hand_props.gd")
const Screen := preload("res://core/screen.gd")
const Lanes := preload("res://core/lanes.gd")

const LOOK := 0.25
## So many trips begin a minute for each car there should be about (region "city.trips"), and at
## most so many go on at a time.
const EACH_MINUTE := 0.11
const MOST := 5
## Around you (m): whose they may be, and how near one is to another.
const SEES := 105.0
const APART := 14.0
## Nobody found for it: the next try (s), and the next van asked for when none was about.
const AGAIN := 1.5
const ASKS_EVERY := 45.0
## A car needs this much road to stop for a bay (m), looks no further for one, and is back in its
## lane so far before the next corner.
const TO_STOP := 21.0
const LOOKS_FOR := 85.0
const CLEAR_OF_CORNER := 9.0
## Longer than this (m) nothing goes into a bay; and to stop at the kerb it takes so many free ones.
const FITS := 5.25
const LONG := 6.0
## Where they say no: this near what a mission is about, a race, a roadblock or a chase (m).
const OFF_GOALS := 60.0
const OFF_CHASES := 70.0
## Whoever walks to their car comes from no further (m), and is that far from the kerb at most.
const WALKS := 30.0
const PAVEMENT := 7.0
## What was put down stays there until you are gone, or have not looked for a while.
const LIES_FOR := 100.0
const GONE_FROM := 45.0

var world: Node
var parked: Node
var rng := RandomNumberGenerator.new()
var on: Array[Trip] = []
## What has happened so far, for whoever counts (tests/traffic_life.gd).
var counts := {}
## Trips begun and how each ended.
var ends := {}

var _look_in := 0.0
var _next_in := 6.0
var _asks_in := 0.0
var _keys := 0
var _lying: Array[Dictionary] = []


func setup(p_world: Node) -> void:
	world = p_world
	parked = world.systems["parked"] if "systems" in world and world.systems.has("parked") else null
	rng.seed = randi()


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0:
		return
	var passed := LOOK - _look_in
	_look_in = LOOK
	if parked == null:
		parked = world.systems.get("parked")
		return
	for trip in on.duplicate():
		trip.look(passed)
	_sweep(passed)
	_asks_in -= passed
	_next_in -= passed
	if _next_in <= 0.0 and on.size() < MOST:
		_next_in = _until_the_next() if hand_out() else AGAIN


func _until_the_next() -> float:
	var cars := maxf(4.0, float(world.traffic.settings.get("count", 0)))
	return 60.0 / (cars * float(world.city_cfg.get("trips", EACH_MINUTE))) * rng.randf_range(0.5, 1.5)


func count(what: String) -> void:
	counts[what] = int(counts.get(what, 0)) + 1


func ended(trip: Trip) -> void:
	on.erase(trip)
	var key := "%s: %s" % [trip.what["does"], trip.how]
	ends[key] = int(ends.get(key, 0)) + 1


func my_turn() -> bool:
	return Screen.my_turn()


func next_key() -> String:
	_keys += 1
	return "trip:%d" % _keys


# --- The one place that says no ---------------------------------------------------------------

## Is this no place or time for one? While you are wanted, a race is on, or near anything that a
## mission, a chase or an event is about, the cars there do as they always did.
func says_no(at: Vector3) -> bool:
	if world.wanted and world.wanted.stars > 0:
		return true
	var races: Node = world.systems.get("races")
	if races and races.state != races.IDLE:
		return true
	var near: Array = get_tree().get_nodes_in_group("objective")
	var missions: Node = world.systems.get("missions")
	if missions and missions.run != null and is_instance_valid(missions.run):
		near += missions.run._cars.values()
	var events: Node = world.systems.get("events")
	if events and not events.now_on.is_empty():
		near += events.cars
	for one: Variant in near:
		if is_instance_valid(one) and one is Node3D and one.is_inside_tree() and _flat(one.global_position, at) < OFF_GOALS:
			return true
	for block: Node3D in Nearby.around(&"roadblock", at, OFF_CHASES):
		if _flat(block.global_position, at) < OFF_CHASES:
			return true
	for car: Node3D in Nearby.around(&"on_wheels", at, OFF_CHASES):
		if car.siren_on() or car.hunt != null:
			return true
	return on.any(func(trip: Trip) -> bool: return _is_near(trip, at))


func _is_near(trip: Trip, at: Vector3) -> bool:
	for one: Variant in [trip.car, trip.stands]:
		if is_instance_valid(one) and one.is_inside_tree() and _flat(one.global_position, at) < APART:
			return true
	return false


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- Handing out ------------------------------------------------------------------------------

## A trip for somebody near you, of those that go on at this hour. False: nobody could.
func hand_out() -> bool:
	var at: Vector3 = world.player.global_position
	var could: Array[Dictionary] = []
	var weights := PackedFloat32Array()
	var district: String = world.district_at(at) if world.has_method("district_at") else ""
	for one: Dictionary in Content.kinds("trips").values():
		if not world.shop_open(one.get("hours", [0, 24]), world.day_night.time_of_day) or (one.has("districts") and not district in one["districts"]):
			continue
		could.append(one)
		weights.append(float(one.get("weight", 1.0)) * _wanted(one["does"], at))
	while not could.is_empty():
		var pick := rng.rand_weighted(weights)
		if pick < 0:
			return false
		if begin(could[pick]):
			return true
		could.remove_at(pick)
		weights.remove_at(pick)
	return false


## Where fewer cars stand than do at that hour more come than go, and the other way round.
func _wanted(does: String, at: Vector3) -> float:
	if does != "park" and does != "leave":
		return 1.0
	var short: float = (parked.wanted_at(at) - parked.share_at(at)) / 15.0
	return clampf(1.0 + (short if does == "park" else -short), 0.15, 3.0)


func begin(what: Dictionary) -> bool:
	match what["does"]:
		"park":
			return _one_parks(what)
		"leave":
			return _one_leaves(what)
		"pick_up":
			return _one_is_picked_up(what)
	return _one_stops(what)


## The cars about that have nothing else on their mind, in any order.
func _free_cars(kinds: Array) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var at: Vector3 = world.player.global_position
	for car: Node3D in world.traffic.cars():
		if car.errand or car.police or car.on_call or car.sent or car.hunt or car.sent_to != Vector3.INF or not car.rounds.is_empty() or car._on_road:
			continue
		if car.mind.holds or car.mind.called_by or car.mind.rage > 0.0 or car.mind.fright > 0.0 or car.takes_aboard.is_valid() or car._harm > 0.0 or car.driver.get("out", false):
			continue
		if _flat(car.global_position, at) > SEES or not (kinds.is_empty() or kinds.has(car.vehicle_id) or kinds.has("fares") and car.def.get("fares", false)):
			continue
		if not car.lanes.kinds[car._under] == Lanes.STREET or car._turning.is_empty() or car._turning[0]:
			continue
		out.append(car)
	for k in range(out.size() - 1, 0, -1):
		var other := rng.randi() % (k + 1)
		var was := out[k]
		out[k] = out[other]
		out[other] = was
	return out


## The bays at the kerb of a lane between two places along it: [{number, along, out, at}], in order.
func bays_of(lane: int, from: float, to: float) -> Array[Dictionary]:
	var lanes: RefCounted = world.lanes
	var out: Array[Dictionary] = []
	from = maxf(from, 0.0)
	to = minf(to, lanes.lengths[lane])
	if to <= from:
		return out
	var way := Errand.lane_way(lanes, lane)
	var to_kerb: Vector3 = Vector3(-way.z, 0.0, way.x) * world._driving_side()
	for number: int in parked.bays_by(lanes.point_at(lane, from), lanes.point_at(lane, to), IntoBay.OUT.y):
		var bay: Transform3D = parked.bay_at(number)
		var along: float = lanes.along(lane, bay.origin)
		var off: float = (bay.origin - lanes.point_at(lane, along)).dot(to_kerb)
		if off > IntoBay.OUT.x and (-bay.basis.z).dot(way) > 0.9:
			out.append({"number": number, "along": along, "out": off, "at": bay})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["along"] < b["along"])
	return out


# --- Into a bay -------------------------------------------------------------------------------

func _one_parks(what: Dictionary) -> bool:
	for car in _free_cars([]):
		if not car.def.has("security") or car.hull.size.z > FITS or car._model.seats.is_empty() or not car.crew.people.is_empty():
			continue
		var here: float = world.lanes.along(car._under, car.global_position)
		var needs := maxf(TO_STOP, car.speed * car.speed / 4.0 + 6.0)
		for bay in bays_of(car._under, here + needs - 6.0, here + LOOKS_FOR):
			if not parked.is_open(bay["number"]) or says_no((bay["at"] as Transform3D).origin):
				continue
			var way := way_between(bay["number"], car._under, bay["along"], car.hull, true)
			if way == null or bay["along"] + way.meets < here + needs or bay["along"] + way.meets > world.lanes.lengths[car._under] - CLEAR_OF_CORNER:
				continue
			var trip := Trip.new(self, what)
			on.append(trip)
			trip.parks(car, car._under, bay["number"], way, bay["along"])
			return true
	return false


## Between a bay and its lane; `into`: forwards where the one behind is empty as well. Null: no way.
func way_between(number: int, lane: int, along: float, hull: AABB, into: bool) -> IntoBay:
	var beside: Vector3 = world.lanes.point_at(lane, along)
	var way := Errand.lane_way(world.lanes, lane)
	var at: Transform3D = parked.bay_at(number)
	if into:
		var behind: int = parked.next_to(number, -1.0)
		if behind >= 0 and parked.is_open(behind):
			return IntoBay.between(at, beside, way, hull, false, -1.0)
	var ahead: int = parked.next_to(number, 1.0)
	return IntoBay.between(at, beside, way, hull, ahead >= 0 and (parked.has_car(ahead) or not parked.is_open(ahead)))


## {way, lane, along} for the car that stands in this bay, or {}.
func way_out(number: int) -> Dictionary:
	var car: Node3D = parked.car_in(number)
	if car == null:
		return {}
	var at := car.global_transform
	var lane: int = world.lanes.lane_for(at.origin, -at.basis.z)
	if lane < 0 or world.lanes.kinds[lane] != Lanes.STREET:
		return {}
	var along: float = world.lanes.along(lane, at.origin)
	var way := way_between(number, lane, along, car.hull, false)
	if way == null:
		return {}
	if along + way.meets > world.lanes.lengths[lane] - CLEAR_OF_CORNER:
		return {}
	return {"way": way, "lane": lane, "along": along}


# --- Out of one -------------------------------------------------------------------------------

func _one_leaves(what: Dictionary) -> bool:
	var scenarios: Node = world.systems.get("scenarios")
	if scenarios == null:
		return false
	var numbers: Array = Array(parked.standing(world.player.global_position, SEES))
	while not numbers.is_empty():
		var number: int = numbers.pop_at(rng.randi() % numbers.size())
		var car: Node3D = parked.car_in(number)
		if car == null or says_no(car.global_position) or way_out(number).is_empty() or not car.def.has("security") or car.hull.size.z > FITS:
			continue
		var into := car.global_transform.affine_inverse()
		for person: Node3D in Nearby.around(&"npc", car.global_position, WALKS):
			if not scenarios.idle(person) or not person.passing or not person.visible:
				continue
			var off := into * person.global_position
			var from_kerb: float = off.x * world._driving_side()
			if absf(off.z) < WALKS and from_kerb > 1.0 and from_kerb < PAVEMENT:
				var trip := Trip.new(self, what)
				on.append(trip)
				trip.leaves(person, number)
				return true
	return false


func a_pace() -> float:
	var speeds: Array = world.traffic.settings.get("speed", [7, 11])
	return rng.randf_range(float(speeds[0]), float(speeds[1]))


# --- At the kerb ------------------------------------------------------------------------------

## Vans, lorries and taxis that stop somewhere. With none about, one is asked for.
func _one_stops(what: Dictionary) -> bool:
	var cars := _free_cars(what["vehicles"])
	if cars.is_empty():
		_ask_for_one(what)
	for car in cars:
		if car.vehicle_id != "" and not car.crew.people.is_empty() and what["does"] != "set_down":
			continue
		if _stop_of(Trip.new(self, what), car):
			return true
	return false


func _ask_for_one(what: Dictionary) -> void:
	var population: Node = world.systems.get("population")
	if _asks_in > 0.0 or population == null or population.asked_for != "":
		return
	_asks_in = ASKS_EVERY
	for id: String in what["vehicles"]:
		if Content.vehicles.has(id):
			population.asked_for = id
			return


## The first place ahead of the car where this could be. False: there is none on this street.
func _stop_of(trip: Trip, car: Node3D, beside := Vector3.INF) -> bool:
	var lane: int = car._under
	var here: float = world.lanes.along(lane, car.global_position)
	var needs := maxf(TO_STOP, car.speed * car.speed / 4.0 + 8.0)
	var in_lane: bool = trip.what.get("in_the_lane", false)
	var takes := 1 if in_lane else 3 if car.hull.size.z > LONG else 2
	var bays := bays_of(lane, here + needs - 3.0, minf(here + LOOKS_FOR, world.lanes.lengths[lane] - CLEAR_OF_CORNER))
	for k in bays.size() - takes + 1:
		var some := bays.slice(k, k + takes)
		if some[-1]["along"] - some[0]["along"] > 6.6 * (takes - 1) or not some.all(func(bay: Dictionary) -> bool: return parked.is_open(bay["number"])):
			continue
		var along: float = (some[0]["along"] + some[-1]["along"]) * 0.5
		var out: float = some[0]["out"] - 0.05
		if in_lane:
			# (Its tail by the one that is free: that is the way to the kerb.)
			along += car.hull.end.z + Trip.PAST_TAIL
			out = minf(world.lanes.room_beside(lane, car._half_wide), 1.2)
		if along < here + needs or says_no((some[0]["at"] as Transform3D).origin):
			continue
		if beside != Vector3.INF and absf(world.lanes.along(lane, beside) - along) > 7.0:
			continue
		if trip.what.get("to", "") == "shop" and shop_by((some[0]["at"] as Transform3D).origin, lane, 30.0) == Vector3.INF:
			continue
		if not on.has(trip):
			on.append(trip)
		trip.stops(car, lane, along, out, some.map(func(bay: Dictionary) -> int: return bay["number"]))
		return true
	return false


## On down the street to the next one, for a lorry that has more to fetch.
func next_stop(trip: Trip) -> bool:
	if not is_instance_valid(trip.car) or trip.car._turning.is_empty() or trip.car._turning[0]:
		return false
	on.erase(trip)  # (or it would be too near itself)
	if _stop_of(trip, trip.car):
		return true
	on.append(trip)
	return false


## A taxi with nobody in it, and somebody on the pavement further on who wants one.
func _one_is_picked_up(what: Dictionary) -> bool:
	var scenarios: Node = world.systems.get("scenarios")
	if scenarios == null:
		return false
	for car in _free_cars(what["vehicles"]):
		if not car.crew.people.is_empty():
			continue
		var way := Errand.lane_way(world.lanes, car._under)
		var to_kerb: Vector3 = Vector3(-way.z, 0.0, way.x) * world._driving_side()
		for person: Node3D in Nearby.around(&"npc", car.global_position + way * 50.0, 32.0):
			if not scenarios.idle(person) or not person.passing or not person.visible:
				continue
			var off := person.global_position - car.global_position
			if off.dot(way) < TO_STOP or off.dot(way) > LOOKS_FOR or off.dot(to_kerb) < 2.0 or off.dot(to_kerb) > IntoBay.OUT.y + PAVEMENT:
				continue
			var trip := Trip.new(self, what)
			if _stop_of(trip, car, person.global_position):
				trip.waves(person)
				return true
	return false


# --- What they need ---------------------------------------------------------------------------

## Somebody who has just got out, beside the car: one of the people of the street from then on.
func put_down(look: Dictionary, at: Vector3, yaw: float) -> Node3D:
	var one: Node3D = PersonScript.new()
	one.setup(&"pedestrian", world.region.get("city", {}), world._plan().nearest_block(Vector2(at.x, at.z)), 0, 1 if rng.randf() < 0.5 else -1, look)
	one.passing = true
	one.needed = true
	world.npc_root.add_child(one)
	one.global_position = at
	one.rotation.y = yaw
	var population: Node = world.systems.get("population")
	if population:
		population.people.append(one)
	return one


## How somebody looks who would be about there.
func look_there(at: Vector3) -> Dictionary:
	var population: Node = world.systems.get("population")
	if population == null:
		return {"shirt": "teal", "skin": "skin_tan"}
	var plan: RefCounted = world._plan()
	var district: Dictionary = population._district(plan.district_at(at)) if plan.streamed else {}
	return population._look_of(&"pedestrian", district, rng.randf_range(0.9, plan.walk - 0.6))


## Before the window of a shop that is open, on the same side of the street and within so many
## metres (INF: there is none).
func shop_by(at: Vector3, lane: int, within: float) -> Vector3:
	var scenarios: Node = world.systems.get("scenarios")
	if scenarios == null or not world.shop_open([7, 23], world.day_night.time_of_day):
		return Vector3.INF
	var way := Errand.lane_way(world.lanes, lane)
	var to_kerb: Vector3 = Vector3(-way.z, 0.0, way.x) * world._driving_side()
	var best := Vector3.INF
	var least := within
	for i: int in scenarios._shops_near(at, within):
		var pos: Vector3 = scenarios._shops[i]["pos"]
		var off := pos - at
		var from_kerb := off.dot(to_kerb)
		if absf(off.dot(way)) < least and from_kerb > -2.0 and from_kerb < PAVEMENT:
			least = absf(off.dot(way))
			best = pos
	return best


## The way to look, before a shop on that side of the street.
func facing_shop(_shop: Vector3, lane: int) -> float:
	var way := Errand.lane_way(world.lanes, lane)
	var to_kerb: Vector3 = Vector3(-way.z, 0.0, way.x) * world._driving_side()
	return atan2(-to_kerb.x, -to_kerb.z)


## Something they carried there is put down: it lies there until nobody has looked for a while.
func put_there(prop: String, at: Vector3, many: int, lane: int) -> void:
	var way := Errand.lane_way(world.lanes, lane)
	var to_kerb: Vector3 = Vector3(-way.z, 0.0, way.x) * world._driving_side()
	var mesh := HandProps.mesh_of(prop)
	var lies := MeshInstance3D.new()
	lies.mesh = mesh
	lies.visibility_range_end = HandProps.VISIBLE_UP_TO
	lies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (As it is held its top is at -Z.)
	var turned := Basis(Vector3.UP, atan2(-to_kerb.x, -to_kerb.z) + many * 0.13) * Basis(Vector3.RIGHT, PI * 0.5)
	var box := mesh.get_aabb()
	var spot := at + to_kerb * 0.55 + way * (0.5 * (many % 2)) + Vector3.UP * (box.size.z * (0.5 + many / 2))
	add_child(lies)
	lies.global_transform = Transform3D(turned, spot - turned * box.get_center())
	_lying.append({"node": lies, "for": LIES_FOR})


func _sweep(passed: float) -> void:
	var camera := get_viewport().get_camera_3d()
	for k in range(_lying.size() - 1, -1, -1):
		var thing: Dictionary = _lying[k]
		thing["for"] -= passed
		var node: Node3D = thing["node"]
		if thing["for"] < 0.0 and (camera == null or (camera.global_position.distance_to(node.global_position) > GONE_FROM and not camera.is_position_in_frustum(node.global_position))):
			node.queue_free()
			_lying.remove_at(k)
