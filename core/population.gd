extends Node
## Who is out: how many people and cars there are around you, and which, by where you are and
## what time it is. Offices empty at night and the strip fills; a residential street has a
## few people on it at noon. They are only ever around you: they come out ahead, where you
## cannot see it happen, and are gone again behind you, so a city of four hundred blocks
## costs what a street of it does.
##
## The region says how many:
##   city.districts.<id>.people, .cars   twelve numbers, one for each two hours from midnight:
##                                       how many there are around you at that hour
##   city.districts.<id>.dress           {shirts, pants, hijab}: what they wear (the region's
##                                       "npc_colors" where it says nothing)
##   city.districts.<id>.vehicles        what drives there ("traffic.vehicles" likewise)
##   world.settlements.people            {town, village}: twelve numbers each
## and core/quality.gd how many of them this device has room for. A city that is not laid out
## by a plan has its people from the start and for good (main.gd `_spawn_npcs`).

const CityPlan := preload("res://core/city_plan.gd")
const PersonScript := preload("res://core/person.gd")
const Wardrobe := preload("res://core/wardrobe.gd")
const Quality := preload("res://core/quality.gd")
const Screen := preload("res://core/screen.gd")
const BodiesReady := preload("res://core/bodies_ready.gd")

## Seconds between two looks: at most one person and one car come out in each.
const LOOK := 0.1
## Metres from you: come out no nearer and no further than this, are gone beyond "gone", and
## are too small to be seen appearing beyond "seen" (people hide at 90 m of themselves).
## "afoot" is how much of "far" and "gone" there is for someone who is not driving: there are
## so many people, and they are where you are. (Down the street you look along they come out
## as far off as "far" all the same.)
const PEOPLE := {"near": 26.0, "far": 112.0, "gone": 140.0, "seen": 91.0, "afoot": 0.84}
const CARS := {"near": 45.0, "far": 215.0, "gone": 260.0, "seen": 175.0, "afoot": 0.7}
## From this fast on (m/s) you are driving.
const DRIVING := 16.0
## The first few seconds of a street, and wherever you are put down: this near is all right.
const AT_FIRST := 9.0
## You have been put somewhere else if you went this far between two looks (m).
const JUMP := 60.0
## The phone's renderer has half the time for a person that the other has.
const SMALL_DEVICE := 0.55
## Of the places nobody can see from where you stand, round the corner and behind the houses,
## this many are good enough: the people there are, are for the streets you look down.
const HIDDEN := 0.3
## How many too many there may be before those nobody can see go in.
const SPARE := 3
## How much of what is near is looked up again after so many metres.
const MOVED := 12.0
const TRIES := 6
## And while a street is being filled, when each has to find its place at once. So many
## people, and so many cars, may find none before that is taken to mean there is no room.
const TRIES_AT_FIRST := 40
const NO_ROOM := 5
## While a menu has the screen or it is dark nobody sees them come: one a picture, and more
## for as long as this share of its time is not over.
const WHILE_UNSEEN := 0.2

var world: Node
## The people and officers that are out because of this.
var people: Array[Node3D] = []
var officers: Array[Node3D] = []

## The street is not full yet, and nobody is looking.
var filling := false
var _a_car_next := false
var _found_none := [0, 0]  # people, cars
var _no_place := false  # for the last one there should have been

## Who comes out next: how they look, and what they are drawn with, made before they come.
var _next_look := {}
var _next_dress := {}  # of the district it is for
var _next_body: PersonScript.Humanoid.Body.Coming

var _plan: CityPlan
var _cfg: Dictionary = {}
var _dice := RandomNumberGenerator.new()
var _look_in := 0.0
var _cars_due := false
var _at := Vector3.INF
var _going := Vector3.ZERO  # which way and how fast you have been moving (m/s)
var _looked_at := Vector3.INF
var _blocks: Array[Vector2i] = []
var _lanes := PackedInt32Array()
var _inner := {}  # block -> the ends of the two diagonals of what is inside its pavement
var _rounds: Array = []  # of the towns: [{town, kind, points}]
var _towns: Array = []

## Of the cars there would be, this share is let out: fewer while a race is on
## (core/races.gd), none on a course that is closed for one.
var cars_let_out := 1.0


func setup(p_world: Node) -> void:
	world = p_world
	_plan = CityPlan.of(world.city_cfg)
	_cfg = world.region.get("city", {})
	_dice.seed = randi()
	if world.settlements:
		_rounds = world.settlements.get_meta("rounds", [])
		_towns = world.world_gen.roads.settlements
	if not _plan.streamed and _town_people().is_empty():
		set_process(false)
	# (The first ones come out in the first frame, when every other system stands too.)


## A number out of twelve, one for each two hours, between the two nearest.
static func at_hour(table: Array, hour: float) -> float:
	if table.is_empty():
		return 0.0
	var slot := fposmod(hour, 24.0) / 24.0 * table.size() - 0.5
	var low := floori(slot)
	return lerpf(float(table[posmod(low, table.size())]), float(table[posmod(low + 1, table.size())]), slot - low)


## How many there should be of "people" or "cars" around a place now.
func wanted(what: String, at: Vector3) -> int:
	if not _plan.streamed:
		return 0
	if _plan.gap(at.x, at.z) > 60.0:
		return 0
	var district := _plan.district(_plan.nearest_block(Vector2(at.x, at.z)))
	var count := at_hour(_district(district).get(what, []), world.day_night.time_of_day)
	return roundi(count * _room(what))


func _room(what: String) -> float:
	return float(Quality.STEPS[world.quality.step][what]) * (1.0 if Materials.high_quality else SMALL_DEVICE) \
			* (1.0 if world.weather == null else world.weather.who_goes_out() if what == "people" else world.weather.who_drives())


func _district(id: String) -> Dictionary:
	return _cfg.get("districts", {}).get(id, {})


func _town_people() -> Dictionary:
	return world.region.get("world", {}).get("settlements", {}).get("people", {}) if not _rounds.is_empty() else {}


func _process(delta: float) -> void:
	if filling:
		_fill_on()
	_look_in -= delta
	# (Half a look after the people: to make somebody and a car in one picture is felt.)
	if _cars_due and _look_in <= LOOK * 0.5:
		_cars_due = false
		var now_at: Vector3 = world.player.global_position
		if now_at.distance_to(_at) <= JUMP:  # (put down somewhere else since, that street is filled next)
			_cars(now_at, false)
	if _look_in > 0.0:
		return
	var passed := LOOK - _look_in
	var at: Vector3 = world.player.global_position
	if at.distance_to(_at) > JUMP:
		_look_in = LOOK
		_fill(at)
		return
	if not filling and _near(at):
		return  # (enough for one picture: who comes out there is the next one's)
	_look_in = LOOK
	if filling:
		return
	_going = _going.lerp((at - _at) / passed, 0.2)
	_at = at
	_people(at, false)
	_cars_due = true


## All of them at once, wherever there is room: nobody has seen this street before. (Or, while
## nobody sees it, bit by bit.)
func _fill(at: Vector3) -> void:
	_at = at
	_going = Vector3.ZERO
	_looked_at = Vector3.INF
	_near(at)
	filling = _plan.streamed and (world.city.unhurried or world.city.gently)
	_found_none = [0, 0]
	if not filling:
		for n in 60 + NO_ROOM:
			if not _one(0):
				break
		for n in 40 + NO_ROOM:
			if not _one(1):
				break


## The next of them, a person and a car by turns.
func _fill_on() -> void:
	var until := Time.get_ticks_usec() + int(Screen.between * 1e6 * WHILE_UNSEEN)
	while filling:
		if world.city.gently and _a_car_next and not _next_is_ready(_dressed_as_at(_at)):
			_one(1)  # (seen from above no picture may be late: a car goes first)
			return
		_a_car_next = not _a_car_next
		var came := _one(int(_a_car_next)) or _one(int(not _a_car_next))
		filling = came and (world.city.unhurried or world.city.gently)
		if Time.get_ticks_usec() >= until or world.city.gently:
			return


## One more to fill the street with, a person (0) or a car (1). False: there are enough, or
## there is no more room.
func _one(what: int) -> bool:
	return (_people(_at, true) if what == 0 else _cars(_at, true)) or _once_more(what)


## One that found no place (each looks at random) is not the end of it: a street downtown was
## left with six cars instead of thirty-six by that.
func _once_more(what: int) -> bool:
	if _no_place:
		_found_none[what] += 1
	return _no_place and _found_none[what] <= NO_ROOM


func _found(one: bool) -> bool:
	_no_place = _no_place or not one
	return one


func _near(at: Vector3) -> bool:
	if at.distance_to(_looked_at) < MOVED:
		return false
	_looked_at = at
	if _plan.streamed:
		_blocks = _plan.blocks_near(Vector2(at.x, at.z), PEOPLE["far"])
		_lanes = world.lanes.streets_near(at, CARS["far"])
	return _plan.streamed


# --- People ----------------------------------------------------------------------------------

## One more person where there are too few, and nobody where there are too many. True: one
## came out.
func _people(at: Vector3, first: bool) -> bool:
	_no_place = false
	_drop(people, at)
	_drop(officers, at)
	var town := _town_at(at)
	if not town.is_empty():
		var count := roundi(at_hour(_town_people().get(town["kind"], []), world.day_night.time_of_day) * _room("people"))
		_too_many(people, count)
		return people.size() < count and (first or (_next_is_ready(_dressed_as_at(at)) and Screen.my_turn())) and _found(_out_in_town(town, at, first))
	# (Who waits for a bus is one of them: core/passengers.gd.)
	var most := wanted("people", at)
	var own := maxi(0, most - get_tree().get_node_count_in_group(&"passengers"))
	_too_many(people, own)
	if people.size() < own and (first or (_next_is_ready(_dressed_as_at(at)) and Screen.my_turn())) and _found(_out_on_a_block(&"pedestrian", at, first)):
		return true
	var beat := int(world.region.get("police", {}).get("foot_patrol", 0)) if most > 0 else 0
	return officers.size() < beat and (first or Screen.my_turn()) and _found(_out_on_a_block(&"officer", at, first))


## The district whose people are about there (in a town they are of none).
func _dressed_as_at(at: Vector3) -> Dictionary:
	return _district(_plan.district_at(at)) if _town_at(at).is_empty() else {}


## Is what the next one is drawn with there? Asked for the first time, it is begun: as people are
## dressed in that district, and for the weather there is.
func _next_is_ready(district: Dictionary) -> bool:
	if _next_look.is_empty() or _next_dress != district.get("dress", {}) or _next_look["warmly"] != _warmly():
		_next_look = _look_of(&"pedestrian", district, 0.0)
		_next_dress = district.get("dress", {})
		_next_body = BodiesReady.ask(PersonScript.to_come(&"pedestrian", _next_look))
	return _next_body.mesh != null


## The look of whoever comes out in a street where people dress like this: the one that is ready, if
## it is of here.
func _next_one(district: Dictionary, lane: float) -> Dictionary:
	if _next_look.is_empty() or _next_dress != district.get("dress", {}) or _next_look["warmly"] != _warmly():
		return _look_of(&"pedestrian", district, lane)
	var look := _next_look
	look["lane"] = lane
	_next_look = {}
	return look


## Forgets those that are gone, and sends in those too far behind you.
func _drop(list: Array[Node3D], at: Vector3) -> void:
	for k in range(list.size() - 1, -1, -1):
		var one: Variant = list[k]
		if not is_instance_valid(one) or one.is_queued_for_deletion():
			list.remove_at(k)
		elif one.is_inside_tree() and _flat(one.global_position, at) > _to(PEOPLE, "gone") and not _needed(one):
			list.remove_at(k)
			one.queue_free()


func _too_many(list: Array[Node3D], count: int) -> void:
	if list.size() <= count + SPARE:
		return
	for k in range(list.size() - 1, -1, -1):
		var one := list[k]
		if one.is_inside_tree() and (one.state == "walk" or one.state == "busy") and not _needed(one) and _unseen(one.global_position, PEOPLE):
			list.remove_at(k)
			one.queue_free()
			return


## Someone something else counts on: a call to the police or for an ambulance, a taxi, a
## mission, whoever lies there and waits for help.
func _needed(one: Node3D) -> bool:
	return not one.reports.is_empty() or one == world.taxi_fares.caller or one.is_in_group("objective") \
			or one.wanted_here() or one.job.has("then")


## Somebody on the pavement of a block near you, ahead of you rather than behind.
func _out_on_a_block(role: StringName, at: Vector3, first: bool) -> bool:
	if _blocks.is_empty():
		return false
	var hour: float = world.day_night.time_of_day
	var busiest := 1.0
	var in_view := first and _dice.randf() > HIDDEN
	for attempt in TRIES_AT_FIRST if first else TRIES:
		var block: Vector2i = _blocks[_dice.randi() % _blocks.size()]
		if _going.length() < DRIVING * 0.5:
			# (On foot, the nearer of two: the street you are in is the one to be full.)
			var other: Vector2i = _blocks[_dice.randi() % _blocks.size()]
			if _plan.distance(other, Vector2(at.x, at.z)) < _plan.distance(block, Vector2(at.x, at.z)):
				block = other
		var district := _district(_plan.district(block))
		var here := at_hour(district.get("people", []), hour)
		busiest = maxf(busiest, here)
		if _dice.randf() * busiest > here:
			continue
		var lane := 1.8 if role == &"officer" else _dice.randf_range(0.9, _plan.walk - 0.6)
		var ring := _plan.ring(block, lane)
		var corner := _dice.randi() % 4
		var way := 1 if _dice.randf() < 0.5 else -1
		var pos := ring[corner].lerp(ring[posmod(corner + way, 4)], _dice.randf())
		if attempt % 2 == 0 and (in_view or not first):
			# (Down the street you look along, too far off yet to be made out; at first
			# anywhere up and down the one you are in.)
			var there := _up_or_down(at) if first else _down_the_street(at)
			block = _plan.nearest_block(Vector2(there.x, there.z))
			ring = _plan.ring(block, lane)
			corner = _nearest_side(ring, there)
			way = 1
			if _dice.randf() < 0.5:
				corner = posmod(corner + 1, 4)
				way = -1
			pos = Geometry3D.get_closest_point_to_segment(there, ring[corner], ring[posmod(corner + way, 4)])
			var off := _flat(pos, at)
			if off > PEOPLE["far"] or off < (AT_FIRST if first else PEOPLE["near"]) or not (first or _unseen(pos, PEOPLE)) or not _in_sight(pos, at):
				continue
			district = _district(_plan.district(block))
		elif not _may_come_out(pos, at, PEOPLE, first) or in_view and not _in_sight(pos, at):
			continue
		var look := _next_one(district, lane) if role == &"pedestrian" else _look_of(role, district, lane)
		var one: Node3D = PersonScript.new()
		one.setup(role, _cfg, block, corner, way, look)
		one.position = pos
		one.passing = true
		world.npc_root.add_child(one)
		(officers if role == &"officer" else people).append(one)
		var scenarios: Node = world.systems.get("scenarios")
		if role == &"pedestrian" and scenarios and _dice.randf() < scenarios.share():
			scenarios.settle(one, first, in_view)  # (something to be doing: sitting, sweeping, talking)
		return true
	return false


func _look_of(role: StringName, district: Dictionary, lane: float) -> Dictionary:
	var skins: Array = world.region.get("npc_skins", ["skin"])
	var look := {"skin": String(skins[_dice.randi() % skins.size()])}
	if role == &"officer":
		return look
	var dress: Dictionary = district.get("dress", {})
	var shirts: Array = dress.get("shirts", world.region.get("npc_colors", ["blue"]))
	look.merge({"lane": lane, "speed": _dice.randf_range(1.1, 1.8), "shirt": String(shirts[_dice.randi() % shirts.size()]),
		"hijab": _dice.randf() < float(dress.get("hijab", 0.1))})
	if dress.has("pants"):
		look["pants"] = String(dress["pants"][_dice.randi() % dress["pants"].size()])
	look.merge({"who": hash(look["speed"]) % 99991 + 1, "wardrobe": String(dress.get("style", "street")), "warmly": _warmly()})
	return look


func _warmly() -> bool:
	return Wardrobe.cool(world.day_night.time_of_day, world.weather != null and world.weather.raining())


## The town you are in, or {}.
func _town_at(at: Vector3) -> Dictionary:
	if _town_people().is_empty():
		return {}
	for town: Dictionary in _towns:
		if town["center"].distance_to(Vector2(at.x, at.z)) < float(town["radius"]) + 70.0:
			return town
	return {}


## Somebody walking up and down in front of a town's houses.
func _out_in_town(town: Dictionary, at: Vector3, first: bool) -> bool:
	var theirs := _rounds.filter(func(r: Dictionary) -> bool: return r["town"] == town["name"])
	for attempt in (TRIES_AT_FIRST if first else TRIES) if not theirs.is_empty() else 0:
		var points: Array[Vector3] = theirs[_dice.randi() % theirs.size()]["points"]
		var pos := points[0].lerp(points[1], _dice.randf())
		if not _may_come_out(pos, at, PEOPLE, first):
			continue
		var one: Node3D = PersonScript.new()
		one.setup(&"pedestrian", _cfg, _plan.blocks[0], 0, 1, _next_one({}, 1.5))
		one.walks(points)
		one.position = pos
		one.passing = true
		world.npc_root.add_child(one)
		people.append(one)
		return true
	return false


# --- Cars ------------------------------------------------------------------------------------

func _cars(at: Vector3, first: bool) -> bool:
	_no_place = false
	if not _plan.streamed:
		return false
	var traffic: Node = world.traffic
	# (A bus on its line is one of them: core/buses.gd.)
	var in_service: int = traffic.cars().filter(func(car: Node3D) -> bool: return not car.rounds.is_empty()).size()
	var most := maxi(0, roundi(wanted("cars", at) * cars_let_out) - in_service)
	traffic.settings["count"] = most
	var own: Array[Node3D] = []
	var patrols := 0
	for car: Node3D in traffic.cars():
		if car.on_call or car.sent:
			continue  # (whoever sent it takes it off the road again)
		var off := _flat(car.global_position, at)
		if off > _to(CARS, "gone") and not (car.police and car._chasing()) and _unseen(car.global_position, CARS):
			traffic.retire(car)
		elif car.police:
			patrols += 1
		else:
			own.append(car)
	if own.size() > most + SPARE:
		for car in own:
			if car.sent_to == Vector3.INF and not car.mind.holds and car.mind.called_by == null and _unseen(car.global_position, CARS):
				traffic.retire(car)
				break
	var police: Dictionary = world.region.get("police", {})
	if most > 0 and patrols < int(police.get("patrol_cars", 0)):
		if _found(_on_the_road(String(police.get("car", "base.police_car")), at, first)):
			return true
	if own.size() >= most:
		return false
	var kinds: Array = _district(_plan.district_at(at)).get("vehicles", traffic.settings.get("vehicles", []))
	return not kinds.is_empty() and _found(_on_the_road(String(kinds[_dice.randi() % kinds.size()]), at, first))


func _on_the_road(vehicle: String, at: Vector3, first: bool) -> bool:
	if not first and not Screen.my_turn():
		return false
	return world.traffic.spawn_near(vehicle, _lanes, func(pos: Vector3) -> bool: return _may_come_out(pos, at, CARS, first) and (not first or _dice.randf() < HIDDEN or _in_sight(pos, at)), TRIES_AT_FIRST if first else TRIES) != null


# --- Where nobody sees it -------------------------------------------------------------------

## Somewhere straight ahead as you look, about as far off as people are drawn.
func _down_the_street(at: Vector3) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	var ahead := -camera.global_basis.z if camera else Vector3.FORWARD
	ahead.y = 0.0
	return at + ahead.normalized().rotated(Vector3.UP, _dice.randf_range(-0.12, 0.12)) * _dice.randf_range(PEOPLE["seen"], PEOPLE["far"])


## Somewhere along the street you are in, either way.
func _up_or_down(at: Vector3) -> Vector3:
	var ring := _plan.ring(_plan.nearest_block(Vector2(at.x, at.z)), 0.0)
	var side := _nearest_side(ring, at)
	var way := (ring[(side + 1) % 4] - ring[side]).normalized() * (1.0 if _dice.randf() < 0.5 else -1.0)
	return at + way * _dice.randf_range(AT_FIRST, _to(PEOPLE, "far"))


## Which side of a block (from this corner of its ring to the next) a place is nearest to.
static func _nearest_side(ring: Array[Vector3], at: Vector3) -> int:
	var best := 0
	var least := INF
	for k in 4:
		var gap := at.distance_to(Geometry3D.get_closest_point_to_segment(at, ring[k], ring[(k + 1) % 4]))
		if gap < least:
			least = gap
			best = k
	return best


## Are there no houses between a place and you, whichever way you look? By the plan, where a
## line to it goes through what is inside the pavement of a block: a street that is only now
## put up has nothing solid in it yet for a ray to meet.
func _in_sight(pos: Vector3, at: Vector3) -> bool:
	var from := Vector2(at.x, at.z)
	var to := Vector2(pos.x, pos.z)
	for block in _blocks:
		if not _inner.has(block):
			var ring := _plan.ring(block, _plan.walk + 1.0)
			_inner[block] = [Vector2(ring[0].x, ring[0].z), Vector2(ring[2].x, ring[2].z), Vector2(ring[1].x, ring[1].z), Vector2(ring[3].x, ring[3].z)]
		# (Whatever goes through a square crosses one of its diagonals.)
		var corners: Array = _inner[block]
		if Geometry2D.segment_intersects_segment(from, to, corners[0], corners[1]) != null or Geometry2D.segment_intersects_segment(from, to, corners[2], corners[3]) != null:
			return false
	return true


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## How far "far" or "gone" is, as fast as you are going.
func _to(reach: Dictionary, what: String) -> float:
	return float(reach[what]) * lerpf(reach["afoot"], 1.0, minf(_going.length() / DRIVING, 1.0))


func _may_come_out(pos: Vector3, at: Vector3, reach: Dictionary, first: bool) -> bool:
	var off := _flat(pos, at)
	if off > _to(reach, "far"):
		return false
	if first:
		return off > AT_FIRST
	if off < reach["near"]:
		return false
	# (Driving, what is behind you is of no use.)
	if _going.length() > 8.0 and _going.dot(pos - at) < 0.0:
		return false
	return _unseen(pos, reach)


## Too far off to be made out, out of the picture, or behind a house.
func _unseen(pos: Vector3, reach: Dictionary) -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return true
	var eye := camera.global_position
	var middle := pos + Vector3.UP
	var off := eye.distance_to(middle)
	if off > reach["seen"]:
		return true
	if off < reach["near"] * 0.6:
		return false
	if not camera.is_position_in_frustum(middle) and not camera.is_position_in_frustum(middle + Vector3.UP):
		return true
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, middle, 1))
	return not hit.is_empty() and eye.distance_to(hit["position"]) < off - 3.0
