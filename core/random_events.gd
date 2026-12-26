extends Node3D
## Things that happen in the street by themselves, one at a time: a bag is snatched, a car
## will not start, a till is emptied by somebody who is not you. Each is a small story told by
## data (content/**/events/*.json): the stages it goes through, what takes it from one to the
## next (core/event_rules.gd), and the ways it can end, with what is left of each afterwards
## (core/aftermath.gd). It goes on, or comes to nothing, without you.
##
##   "hours", "weight", "dry", "districts"   as a scenario's (core/scenarios.gd)
##   "place", "shops"   where (core/event_places.gd)
##   "begins"   how near you are when it does (m; else BEGINS)
##   "mark"     "help" or "trouble": the dot on the map, once you could have noticed (or none)
##   "speaker"  who says its lines (a line's key), where the "cast" does not say
##   "about"    whom it is about: the dot goes with them
##   "alone"    how it ends when you go another way (else it is as if it never was)
##   "shouts"   they call out to you: you notice, and hear them, from this far (m)
##   "turf"     only in a gang's street (core/gangs.gd)
##   "show"     people stop to watch; "draws": one more of those who pass every so many seconds
##   "cars"     [{"id" (leave out: any the region's traffic has), "ahead" (m along the road),
##              "dented"}], standing at the kerb there
##   "things"   [{"item", "at", "of" (whose it is)}] that lie there for the taking
##   "cast"     who is in it: {"as", "name" (a line's key: who says it), "of" ("driver": whoever
##              sat in the car; "clerk": whoever serves there; "gang": one of whoever's street it is;
##              "skipper": at the helm of the boat), "at" ([along the pavement, towards
##              the houses] in m), "look", "foul" (they are up to no good: hitting them is no
##              crime), "armed", "drives" (which of the cars is theirs), and what they do:
##              "pose", "prop", "faces" (another of the cast, "car" or "you"), "to" (walk there,
##              as "at"), "wants" (one of WANTS)}
##   "stages"   name -> {"say", "by" (one of the cast), "cast" ({who: what they do now}), "goal"
##              ("somewhere", "far_corner", "road"), "asks" (a line, with the name of that place), "race"
##              (the cars are off to it), "gives" (an item into your hands, or at your feet if they
##              are full; it leaves them when the story ends), "calls" ({"police": whom they come
##              for}), "about", "within" (how far from it you may go; else FORGOTTEN), "note", "next"
##              ([{"if"..., "to": a stage or an end}], the first that is so)}. The first of them
##              is how it begins.
##   "ends"     name -> {"say", "by", "cast", "note" (a line of nobody's: what you find), "good"
##              (you did right by somebody), "money" (to you, or from you), "fuel" (out of your
##              tank, l), "rest", "crime" (of yours), "after" (core/aftermath.gd)}
## What is said is event_<name>_<what>, or any of that with _2, _3... behind it.

const Strangers := preload("res://core/strangers.gd")
const TrafficCar := preload("res://core/traffic_car.gd")
const HandProps := preload("res://core/hand_props.gd")
const Dog := preload("res://core/dog.gd")
const Screen := preload("res://core/screen.gd")
const Places := preload("res://core/event_places.gd")
const Rules := preload("res://core/event_rules.gd")
const Ground := preload("res://core/places.gd")
const Scenarios := preload("res://core/scenarios.gd")

const EVERY := 0.25
## What someone in it does besides standing there: "run" (off once you come near), "run_out"
## (of the shop, and on), "flee" (at once), "fight" (whom they face), "rob" (whom they face, and
## you if you step in), "attack" (you), "give_up", "follow" (you), "drive" (off in their car), "go"
## (about their business).
const WANTS := ["", "run", "run_out", "flee", "fight", "rob", "attack", "give_up", "follow", "drive", "go"]
## Seconds before the first, and from one to the next: after one you noticed, and after one you
## did not. No kind comes again within SAME_AGAIN (a day of the game), nor twice running.
const FIRST_AFTER := 45.0
const BETWEEN := Vector2(200.0, 400.0)
const UNNOTICED := Vector2(60.0, 120.0)
const SAME_AGAIN := 1440.0
## What comes of a knock you dealt does not wait for its turn, only this long (s).
const CATCH_BREATH := 25.0
## Forgotten once you are this far away (m).
const FORGOTTEN := 135.0
## Whoever stops to look on stands no further from it than this (m).
const WATCHING := 9.0
## Nobody could come: rung again after so long (s).
const RINGS_AGAIN := 2.0
## Nor does it wait for you longer than this (s).
const WAITS := 90.0
## It begins when you are this near (m); you can notice it from NOTICE in the open, and from
## HEARD anyway.
const BEGINS := 24.0
const NOTICE := 40.0
const HEARD := 14.0
const SPEAKS := 15.0
const RUNS_FROM := 26.0
const KERB := 2.0
const STANDS := 9999.0

var world: Node
var rng := RandomNumberGenerator.new()
var places: Places
var rules: Rules
## What is going on (its definition), or {}.
var now_on: Dictionary = {}
## "": nothing; "set": nobody has come yet; or which of its stages it is at.
var stage := ""
var in_stage := 0.0
var noticed := false
var people: Dictionary = {}  # what they are in it -> the person
var cars: Array = []
var dog: Node3D
var where := Vector3.ZERO
var goal := Vector3.INF
## Off a ramp since this stage began: "flew", "fell" or "".
var flew := ""
## How it ended last ("passed": without a word), for whoever counts.
var ended := ""
## Cars that were in one: gone from the road once nobody can see them.
var _leaving: Array[Node3D] = []
var _roles: Dictionary = {}  # what they are in it -> what they do just now
var _spot: Dictionary = {}
var _here := Transform3D.IDENTITY
var _to_make: Array[Callable] = []
var _things: Array = []  # {"node", "of"}
var _left_lying: Array = []
## Dogs that have not found their owner again yet.
var _strays: Array[Dictionary] = []
var _held: Dictionary = {}  # which of a stage's lines -> for how long it has been so (s)
var _to_say := ""
var _to_call := {}  # who is still to be rung: a kind of core/emergency.gd -> whom they come for
var _crowd_in := 0.0
var _yours: Node3D  # what you drive that is none of theirs
var _mark: Node3D
var _goal_mark: Marker3D
var _next_in := FIRST_AFTER
var _last := {}  # an event's id -> when it was on
var _last_one := ""
var _over_at := -INF
var _tick := 0.0
var _since := 0.0  # since it was last looked at (s), and how long that was the last time
var _passed := 0.0
var _piece := -1  # which part of the look comes next (-1: none, it is done)
var _call_in := 0.0
var _now := 0.0


func setup(p_world: Node) -> void:
	world = p_world
	rng.seed = hash("events")
	places = Places.new(world, rng)
	rules = Rules.new(self)
	world.traffic.dented.connect(_on_dented)
	_listen.call_deferred()


## (Once the others are there: core/systems.gd starts them one after the other.)
func _listen() -> void:
	world.systems["stunt_jumps"].flown.connect(_on_flown)


func _process(delta: float) -> void:
	_since += delta
	if not _to_make.is_empty():
		if Screen.my_turn():
			_next_one()
		return
	_tick -= delta
	if _piece >= 0:
		_look_on(delta)
		return
	if _tick > 0.0:
		return
	_tick = EVERY
	_passed = _since
	_since = 0.0
	_now += _passed
	_see_them_off()
	if now_on.is_empty():
		_next_in -= _passed
		if _next_in <= 0.0:
			_next_in = 6.0
			_pick()
		return
	_piece = 0
	_look_on(delta)


# --- When, and which -------------------------------------------------------------------------

## Not while the police are after you, nor in the middle of something else.
func _may_begin() -> bool:
	return now_on.is_empty() and world.wanted.stars == 0 and not world.player.thrown and not world.player.swimming \
			and get_tree().get_nodes_in_group("objective").is_empty() and world.systems.get("scenarios") != null


func _shut_for_a_storm() -> bool:
	return world.weather != null and world.weather.shuts()


## Someone who knows you from last time (core/aftermath.gd), or something new. Not in a storm
## that shuts the city: nobody stands about in that, and there is no till to rob.
func _pick() -> void:
	if not _may_begin() or _shut_for_a_storm():
		return
	var again: Dictionary = world.systems["aftermath"].somebody_you_know()
	if not again.is_empty() and begin(again, {}, false):
		return
	var could := that_fit()
	if could.is_empty():
		return
	var weights := PackedFloat32Array(could.map(func(what: Dictionary) -> float: return float(what.get("weight", 1.0))))
	begin(could[rng.rand_weighted(weights)], {}, false)


## What could happen at this hour, in this weather, and has not lately.
func that_fit() -> Array:
	var scenarios: Node = world.systems["scenarios"]
	return Content.kinds("events").values().filter(func(what: Dictionary) -> bool:
		return not what["place"] in ["knock", "ramp"] and what["id"] != _last_one and places.could(what) and scenarios.fits_now(what) and _now - _last.get(what["id"], -INF) > SAME_AGAIN)


## You ran into somebody's car: they get out, if there is a story of that kind.
func _on_dented(car: Node3D) -> void:
	if not can_process() or not _may_begin() or _now - _over_at < CATCH_BREATH or car.on_call or car.police or car.hunt or not car.rounds.is_empty() or car.def.get("rider_visible", false):
		return
	for what: Dictionary in Content.kinds("events").values():
		if what["place"] == "knock" and _now - _last.get(what["id"], -INF) > SAME_AGAIN * 0.25:
			var door: Transform3D = car.door()
			var to: Vector3 = world.player.global_position - door.origin
			begin(what, {"at": door.origin, "yaw": atan2(-to.x, -to.z), "car": car})
			return


## Off a ramp: somebody saw that.
func _on_flown(id: String, _metres: float, good: bool) -> void:
	flew = "flew" if good else "fell"
	if not good or not can_process() or not _may_begin() or _shut_for_a_storm() or _now - _over_at < CATCH_BREATH:
		return
	for what: Dictionary in Content.kinds("events").values():
		if what["place"] == "ramp" and _now - _last.get(what["id"], -INF) > SAME_AGAIN * 0.25:
			begin(what, _beside_the_ramp(id), false)
			return


## Clear of the run-up, looking at where you come off it.
func _beside_the_ramp(id: String) -> Dictionary:
	var ramp: Transform3D = world.systems["stunt_jumps"].ramp(id).global_transform
	for side: float in [9.0, -9.0, 12.0, -12.0]:
		var at := ramp * Vector3(side, 0.0, -2.0)
		at.y = Ground.ground(world, at)
		if absf(at.y - ramp.origin.y) < 2.0:
			return {"at": at, "yaw": atan2(at.x - ramp.origin.x, at.z - ramp.origin.z)}
	return {}


## Sets one up, somewhere near you that you cannot see (or at `at`): all of it at once, or
## one of them in a picture. False: no place for it.
func begin(what: Dictionary, at := {}, at_once := true) -> bool:
	var spot: Dictionary = at if not at.is_empty() else places.find(what)
	if spot.is_empty() or (what["place"] in ["knock", "ramp"] and at.is_empty()):
		return false
	where = spot["at"]
	_here = Transform3D(Basis(Vector3.UP, float(spot["yaw"])), where)
	var stands: Array[Dictionary] = []
	if spot.has("car"):
		cars = [spot["car"]]
		_hold(spot["car"])
	elif not _where_cars_stand(what, stands):
		return false
	now_on = what
	_spot = spot
	_last[what["id"]] = _now
	_last_one = what["id"]
	stage = "set"
	in_stage = 0.0
	ended = ""
	noticed = false
	goal = Vector3.INF
	for one in stands:
		_to_make.append(_make_a_car.bind(one))
	for one: Dictionary in what["cast"]:
		_roles[one["as"]] = one.duplicate()
		_to_make.append(_make_one.bind(one))
	for one: Dictionary in what.get("things", []):
		_to_make.append(_put_a_thing.bind(one))
	while at_once and not _to_make.is_empty():
		_next_one()
	return true


func _next_one() -> void:
	(_to_make.pop_front() as Callable).call()
	if not _to_make.is_empty():
		return
	for name_of: String in _roles:
		if _roles[name_of].has("drives") and is_instance_valid(_car_of(name_of)):
			_car_of(name_of).let_out()
		_stands(name_of)


func _make_one(one: Dictionary) -> void:
	var place: Array = one.get("at", [0.0, 0.0])
	var at := _here * Vector3(float(place[0]), 0.0, float(place[1]))
	if one["as"] == "dog":
		dog = Dog.new()
		dog.setup(rng.randi() % 4)
		add_child(dog)
		dog.global_position = at
		return
	if one.get("of", "") == "clerk":
		people[one["as"]] = _spot["clerk"]
		return
	if one.get("of", "") == "skipper":
		return  # (came with the boat)
	if one.get("of", "") == "gang":
		people[one["as"]] = _one_of_the_gang(at)
		return
	var look: Dictionary = one.get("look", {}).duplicate()
	if one.get("of", "") == "driver":
		look.merge(cars[0].driver["look"])
	var who := Strangers.make(world, self, rng, at, &"pedestrian", look)
	who.needed = true
	who.fighter = cars[0].driver["fighter"] if one.get("of", "") == "driver" else one.get("wants", "") in ["fight", "rob"]
	if one.get("foul", false):
		who.add_to_group("fair_game")
	if one.get("armed", false):
		who.arm("base.pistol")
	people[one["as"]] = who


func _one_of_the_gang(at: Vector3) -> Node3D:
	var kinds := Content.kinds("gangs")
	var gang := gang_there()
	var theirs: Dictionary = kinds.get(gang, {})
	var shirts: Array = theirs.get("shirts", ["dark"])
	var who := Strangers.make(world, self, rng, at, &"gang", {"shirt": String(shirts[rng.randi() % shirts.size()]), "pants": theirs.get("pants", "dark"), "hijab": false})
	who.set_meta(&"gang", gang)
	who.fighter = true
	who.needed = true
	who.add_to_group("fair_game")
	return who


## Whose street it is ("": nobody's).
func gang_there() -> String:
	return _spot.get("gang", world.systems["gangs"].turf_at(where))


## Where cars would stand at the kerb there. False: no room for all of them.
func _where_cars_stand(what: Dictionary, stands: Array[Dictionary]) -> bool:
	var lanes: RefCounted = world.lanes
	for one: Dictionary in what.get("cars", []):
		if what["place"] == "water":
			stands.append({"boat": one["id"]})
			continue
		var lane: int = lanes.nearest_lane(where)
		var along: float = lanes.along(lane, where) + float(one.get("ahead", 0.0))
		if along < 6.0 or along > lanes.lengths[lane] - 10.0:
			return false
		var at: Vector3 = lanes.point_at(lane, along)
		if world.traffic._occupied(at):
			return false
		var ids: Array = world.region.get("traffic", {}).get("vehicles", [])
		var id: String = one.get("id", "")
		if id == "" and not ids.is_empty():
			id = Content.variant(world.region["traffic"], String(ids[rng.randi() % ids.size()]), at)
		if not Content.vehicles.has(id):
			return false
		stands.append({"lane": lane, "at": at, "id": id, "dented": String(one.get("dented", ""))})
	return true


## One of them, facing the way that side drives.
func _make_a_car(one: Dictionary) -> void:
	if one.has("boat"):  # (it lies there, whoever has the helm looking out for somebody)
		var boat: Node3D = world.systems["sea_traffic"].send(one["boat"], where, _here.basis.get_euler().y)
		boat.speed = 0.0
		boat.pilot._still = INF
		world.systems["sea_traffic"].boats.erase(boat)  # (that would send it home once you are away from the shore)
		cars.append(boat)
		return
	var lanes: RefCounted = world.lanes
	var lane: int = one["lane"]
	var at: Vector3 = one["at"]
	var car: Node3D = TrafficCar.new()
	car.on_call = true
	car.setup(world.traffic, one["id"], Content.vehicles[one["id"]], lane, lanes.next_point(lane, at), at, 10.0)
	world.traffic.add_child(car)
	var to_kerb := (_here.origin - at) * Vector3(1, 0, 1)
	car.global_position += to_kerb.normalized() * minf(KERB + lanes.further_to_kerb(lane), to_kerb.length())
	_hold(car)
	if one["dented"] != "":
		var end: float = car.hull.end.z if one["dented"] == "behind" else car.hull.position.z
		car._broken().blow(car.global_transform * Vector3(0.2, 0.55, end), car.global_basis.z * -signf(end), 3.4)
	cars.append(car)


func _hold(car: Node3D) -> void:
	car.on_call = true
	car.speed = 0.0
	car.sent_to = car.global_position
	car._there = true


func _put_a_thing(one: Dictionary) -> void:
	var place: Array = one["at"]
	var node: Node3D = world.spawn_item(one["item"], _here * Vector3(float(place[0]), 0.0, float(place[1])), "event:%d" % _things.size(), _here.basis.get_euler().y)
	_things.append({"node": node, "of": one.get("of", "")})


# --- Who and what is in it, for its rules ----------------------------------------------------

## Whoever that is in it (null: nobody, or gone by now).
func one_of(name_of: String) -> Node3D:
	var who: Variant = people.get(name_of)
	return who if is_instance_valid(who) and not who.is_queued_for_deletion() else null


## All of them, or those "foul", or those "decent".
func of_the(kind := "") -> Array:
	var out := []
	for name_of: String in _roles:
		if kind != "" and _roles[name_of].get("foul", false) != (kind == "foul"):
			continue
		var who := one_of(name_of)
		if who:
			out.append(who)
	return out


func where_is(name_of: String) -> Vector3:
	if name_of == "you":
		return world.wanted.player_position()
	if name_of == "dog" and dog:
		return dog.global_position
	if name_of == "car" and not cars.is_empty() and is_instance_valid(cars[0]):
		return cars[0].global_position
	var who := one_of(name_of)
	return who.global_position if who else where


## Whose car it is ("drives": which of them).
func _car_of(name_of: String) -> Variant:
	var which := int(_roles[name_of]["drives"])
	return cars[which] if which < cars.size() else null


## You are at the wheel of one of theirs (and not of the one you drove into it).
func you_took_a_car() -> bool:
	return world.player.vehicle != null and world.player.vehicle != _yours and cars.any(_is_taken)


## (A boat stays the one it was.)
func _is_taken(car: Variant) -> bool:
	return _is_gone(car) or car == world.player.vehicle


static func _is_gone(what: Variant) -> bool:
	return not is_instance_valid(what) or what.is_queued_for_deletion()


func something_is_gone() -> bool:
	return _things.any(func(thing: Dictionary) -> bool: return _is_gone(thing["node"]))


## Whoever has stopped to look at them.
func watchers(who: Node3D) -> Array:
	return Nearby.around(&"npc", who.global_position, WATCHING).filter(func(one: Node3D) -> bool: return one.state == "busy" and one != who and one.job.get("face") is Node3D and one.job["face"] == who and not one in people.values())


## Is that shop's till being emptied already? (core/robbery.gd)
func holds_till(shop: String) -> bool:
	return now_on.get("place", "") == "till" and _spot["shop"] == shop


# --- What they do ----------------------------------------------------------------------------

## There, in their pose, for as long as it takes.
func _stands(name_of: String) -> void:
	var who := one_of(name_of)
	if who == null or who.state in ["down", "thrown"]:
		return
	var role: Dictionary = _roles[name_of]
	if role.get("of", "") == "clerk":
		if who.state == "stand":  # (theirs is a place of their own: only how they stand there is ours)
			who._body.set_pose(who.pose_of(role.get("pose", "stand")))
			who._body.settle()
		return
	var to: Array = role.get("to", [])
	who.do({"pose": role.get("pose", "stand"), "prop": role.get("prop", ""), "face": _faced(role), "pace": 2.2,
			"way": [_here * Vector3(float(to[0]), 0.0, float(to[1]))] if not to.is_empty() else [], "seconds": float(role.get("seconds", STANDS))})
	if who.gun and String(role.get("pose", "")).begins_with("aim"):
		who.gun.take_out()


func _faced(role: Dictionary) -> Variant:
	var at: String = role.get("faces", "")
	if at == "you":
		return world.player
	if at == "car" and not cars.is_empty() and is_instance_valid(cars[0]):
		return cars[0]
	var whom := one_of(at)
	return whom if whom else _here.basis.get_euler().y


## On with what they want now.
func _does(name_of: String) -> void:
	var who := one_of(name_of)
	if who == null or who.state in ["down", "thrown"]:
		return
	var role: Dictionary = _roles[name_of]
	if role.get("of", "") == "clerk":
		_stands(name_of)
		return
	match String(role.get("wants", "")):
		"fight":
			var foe := one_of(role.get("faces", ""))
			who.fighter = true  # (whoever is not runs from the first blow)
			if foe and who.go("fight"):
				who._foe = foe
				who._state_time = 60.0
				_tell("fight", who)
		"attack":
			who.fighter = true
			who.add_to_group("fair_game")
			who.confront(world.player)
		"flee", "run_out":
			who.flee(where if _flat(where, who.global_position) > 0.5 else world.wanted.player_position())
			if role["wants"] == "run_out" and _spot.has("out"):
				who.round_first(_spot["out"])
			HandProps.give(who._body, role.get("prop", ""))
		"give_up":
			who.do({"pose": "hands_up", "face": world.player, "seconds": float(role.get("seconds", STANDS))})
		"follow":
			who.do({"after": world.player, "near": 2.0, "pace": 6.5, "seconds": STANDS})
		"drive":
			var car: Variant = _car_of(name_of)
			if is_instance_valid(car):
				_gets_in(who, car)
				role.erase("drives")  # (they are off: no more of them in this)
		"go":
			who.needed = false
			who._back_to_walking()
		_:
			_stands(name_of)


## What they do of themselves while it lasts.
func _act() -> void:
	var you: Vector3 = world.wanted.player_position()
	for name_of: String in _roles:
		var who := one_of(name_of)
		if who == null:
			continue
		match String(_roles[name_of].get("wants", "")):
			"run", "run_out":
				if who.state == "busy" or who.state == "walk" or (who.state == "flee" and who._state_time < who.FLEE_SECONDS - 1.5 and _flat(who.global_position, you) < RUNS_FROM):
					who.flee(you if _flat(who.global_position, you) < RUNS_FROM else where)
					HandProps.give(who._body, _roles[name_of].get("prop", ""))
			"rob":
				# (You come too near, or lay hands on one of them: it is you they deal with.)
				# (Or hold a weapon on them: whoever has none thinks better of it.)
				if who.state != "busy":
					continue
				var held: bool = world.player.aiming and rules.held_up(who, 20.0)
				if held and who.gun == null:
					who.flee(you)
				elif held or (world.player.vehicle == null and _flat(who.global_position, you) < 5.0):
					who.confront(world.player)
	if dog == null:
		return
	if _roles["dog"].get("wants", "") == "follow":
		dog.goal = you if _flat(dog.global_position, you) > 2.2 else dog.global_position
		dog.pace = 5.2
	else:
		_dog_runs(you)


## It lets you come quite near, and is off again.
func _dog_runs(you: Vector3) -> void:
	if _flat(dog.global_position, you) > 7.0 and dog.goal != Vector3.INF and _flat(dog.global_position, dog.goal) > 1.0:
		return
	if _flat(dog.global_position, you) > 7.0:
		dog.goal = Vector3.INF
		return
	# Along the pavement it is on, away from you: to a corner of the block it is by.
	var owner_there := one_of("owner")
	if owner_there == null:
		return
	var ring: Array[Vector3] = owner_there._ring_points(owner_there.block)
	var best: Vector3 = ring[0]
	var most := -INF
	for corner in ring:
		var good := _flat(corner, you) - 0.6 * _flat(corner, dog.global_position)
		if good > most and _flat(corner, dog.global_position) > 2.0:
			most = good
			best = corner
	dog.goal = best
	dog.pace = 5.2


func _tell(what: String, by: Node3D) -> void:
	var reactions: Node = world.systems.get("reactions")
	if reactions:
		reactions.happened(what, by.global_position, by)


## A crowd draws a crowd: one more of those who walk past stops to look.
func _draw_one_more() -> void:
	_crowd_in -= _passed
	var who := one_of(now_on.get("about", ""))
	var reactions: Node = world.systems.get("reactions")
	if _crowd_in > 0.0 or who == null or reactions == null:
		return
	_crowd_in = float(now_on["draws"])
	for one: Node3D in Nearby.around(&"npc", who.global_position, WATCHING):
		if _flat(one.global_position, who.global_position) < WATCHING - 1.0 and Scenarios.idle(one) and one.visible and not one in people.values():
			reactions._does(one, {"do": "watch", "pose": "cheer" if rng.randf() < 0.3 else "stand", "seconds": [35.0, 60.0]}, "show", who.global_position, who)
			return


# --- Going on --------------------------------------------------------------------------------

## How it stands is looked at four times a second, and not all of it in one picture: where it
## is, then what they do, then one of its rules after the other. (More of them in each picture
## where the pictures come so slowly that it would not be done by the next time.)
func _look_on(delta: float) -> void:
	var rules_now: Array = now_on["stages"].get(stage, {}).get("next", [])
	for n in maxi(1, int((2 + rules_now.size()) * delta / EVERY + 0.01)):
		var more := true
		match _piece:
			0:
				more = _where_it_stands()
			1:
				_what_they_do()
			_:
				more = _ask(rules_now, _piece - 2)
		if not more or now_on.is_empty():
			_piece = -1
			return
		_piece += 1


## False: that was all for now.
func _where_it_stands() -> bool:
	var about: String = now_on["stages"].get(stage, {}).get("about", now_on.get("about", ""))
	var at := where_is(about)
	var gap := _flat(at, world.wanted.player_position())
	var shouts := float(now_on.get("shouts", 0.0))
	if not noticed and (gap < maxf(HEARD, shouts) or (gap < NOTICE and _in_sight(at))):
		noticed = true
		_put_mark()
	if _mark:
		_mark.global_position = at
	if gap > float(now_on["stages"].get(stage, {}).get("within", FORGOTTEN)):
		_end(now_on.get("alone", "passed") if stage != "set" else "passed")
		return false
	in_stage += _passed
	if stage == "set":
		if gap < maxf(float(now_on.get("begins", BEGINS)), shouts) and world.wanted.stars == 0:
			if now_on.get("show", false) and one_of(about):
				_tell("show", one_of(about))
			for name_of: String in _roles:
				if _roles[name_of].get("wants", "") != "":
					_does(name_of)
			_on_to(now_on["stages"].keys()[0])
		elif in_stage > WAITS:
			_end("passed")  # (you are about there, but do not come by: something else, then)
		return false
	if not cars.any(_is_taken):
		_yours = world.player.vehicle
	if _to_say != "" and gap < maxf(SPEAKS, shouts):
		_say(_to_say, now_on["stages"][stage].get("by", ""))
		_to_say = ""
	return true


func _what_they_do() -> void:
	_act()
	if not _to_call.is_empty():
		_call_in -= _passed
		if _call_in <= 0.0:
			_call_in = RINGS_AGAIN
			_call()
	if now_on.has("draws"):
		_draw_one_more()


## One of the rules that lead on from here. False: it does, or it was the last.
func _ask(all: Array, i: int) -> bool:
	if i >= all.size():
		return false
	var rule: Dictionary = all[i]
	var so := rules.so(rule)
	if rule.has("for"):
		_held[i] = _held.get(i, 0.0) + _passed if so else maxf(0.0, _held.get(i, 0.0) - _passed)
		so = _held[i] >= float(rule["for"])
	if so:
		_on_to(rule["to"])
		return false
	if rules.by_another and not rules.is_told(rule, all):
		_end("passed")
		return false
	return i + 1 < all.size()


## Can you see it from where you are? (Over the roof of a car, where one is in it: that you see.)
func _in_sight(at: Vector3) -> bool:
	return world.wanted._clear_line(world.wanted.player_position(), at + Vector3.UP * (1.2 if not cars.is_empty() else 0.0), false)


## The next stage, or how it ends.
func _on_to(next: String) -> void:
	if not now_on["stages"].has(next):
		_end(next)
		return
	stage = next
	in_stage = 0.0
	flew = ""
	_held.clear()
	var what: Dictionary = now_on["stages"][next]
	_to_say = what.get("say", "")
	for name_of: String in what.get("cast", {}):
		_roles[name_of].merge(what["cast"][name_of], true)
		_does(name_of)
	if what.has("gives") and not GameState.carry(what["gives"]):
		_drop_before_you(what["gives"])
	_to_call = what.get("calls", {}).duplicate()
	_call_in = 0.0
	if what.has("note"):
		_note(what["note"])
	if _goal_mark:
		_goal_mark.queue_free()
		_goal_mark = null
		goal = Vector3.INF
	if what.has("goal"):
		_set_goal(what)


## Your hands are full: it lies there.
func _drop_before_you(item: String) -> void:
	_things.append({"node": world.spawn_item(item, world.player.global_position - world.player.global_basis.z * 0.8, "event:given", 0.0), "of": ""})


## (Again, for as long as there is no street for them to set out from, or they are out elsewhere.)
func _call() -> void:
	var emergency: Node = world.systems.get("emergency")
	for kind: String in _to_call.keys():
		var whom := one_of(_to_call[kind])
		if emergency == null or whom == null:
			_to_call.erase(kind)
		elif not emergency.trips.any(func(trip: RefCounted) -> bool: return trip.kind == kind) \
				and emergency.send(kind, whom, Transform3D(_here.basis, _spot["out"][-1]) if _spot.has("out") else null):
			_to_call.erase(kind)


## Where it goes from here: a place everybody knows, or the far end of a race.
func _set_goal(what: Dictionary) -> void:
	var from := where_is(what.get("about", now_on.get("about", "")))
	if what["goal"] == "far_corner":
		goal = _far_corner(from)
	elif what["goal"] == "road":
		goal = places.to_the_road(from)
		GameState.say(Content.t(name_of(what.get("by", ""))), Content.t(what["asks"]), one_of(what.get("by", "")))
	else:
		var place := _somewhere_to_go(from)
		if place.is_empty():
			_end("passed")
			return
		goal = place["pos"]
		GameState.say(Content.t(name_of(what.get("by", ""))), Content.t(what["asks"], [place["name"]]), one_of(what.get("by", "")))
	_goal_mark = Marker3D.new()
	_goal_mark.add_to_group("objective")
	add_child(_goal_mark)
	_goal_mark.global_position = goal
	if what.get("race", false):
		for car: Variant in cars:
			if is_instance_valid(car):
				car.sent_to = goal
				car.hurry = true
				car.runs_reds = true
				car.honk()


func _somewhere_to_go(from: Vector3) -> Dictionary:
	var known: Array = world.landmarks.map(func(l: Dictionary) -> Dictionary: return {"name": String(l["name"]).capitalize(), "pos": l["pos"]})
	for shop: Dictionary in world.shop_counters:
		known.append({"name": String(shop["shop"]).capitalize(), "pos": (shop["door"] as Transform3D).origin})
	var fits := func(p: Dictionary) -> bool: return _flat(p["pos"], from) > 55.0 and _flat(p["pos"], from) < 260.0
	known = known.filter(fits)
	if known.is_empty():  # (nothing everyone knows round here: some shop, then)
		for shop: Dictionary in world.jobs.shops:
			if shop["name"] != "" and fits.call(shop):
				known.append({"name": String(shop["name"]).capitalize(), "pos": shop["pos"]})
	return known[rng.randi() % known.size()] if not known.is_empty() else {}


## The junction furthest from here within a few streets.
func _far_corner(from: Vector3) -> Vector3:
	var best := from
	var most := 0.0
	var lanes: RefCounted = world.lanes
	for lane: int in lanes.streets_near(from, 280.0):
		var at: Vector3 = lanes.point_at(lane, lanes.lengths[lane] * 0.5)
		var gap := _flat(at, from)
		if gap > most and gap < 280.0:
			most = gap
			best = at
	return best


func _put_mark() -> void:
	if not now_on.has("mark"):
		return
	_mark = Node3D.new()
	_mark.add_to_group("event_mark")
	_mark.set_meta(&"mark", now_on["mark"])
	add_child(_mark)


# --- What is said ----------------------------------------------------------------------------

## A line's key: what they are called.
func name_of(by: String) -> String:
	return by if by.begins_with("event_") else _roles.get(by, {}).get("name", now_on.get("speaker", "bystander"))


func _say(what: String, by := "") -> void:
	var who := one_of(by)
	if _flat(who.global_position if who else where, world.wanted.player_position()) > maxf(NOTICE, float(now_on.get("shouts", 0.0))):
		return
	GameState.say(Content.t(name_of(by)), Content.t(_a_line(what)), who if who and who.visible and not who.state in ["down", "thrown"] else null)


## What nobody says, but you find or have.
func _note(what: String) -> void:
	GameState.notify(Content.t(_a_line(what)))


## One of the ways to say it.
func _a_line(what: String) -> String:
	var key := what if what.begins_with("event_") else "event_%s_%s" % [String(now_on["id"]).split(".")[1], what]
	var ways: Array[String] = [key]
	while Content.strings["en"].has("%s_%d" % [key, ways.size() + 1]):
		ways.append("%s_%d" % [key, ways.size() + 1])
	return ways[rng.randi() % ways.size()]


# --- How it ends -----------------------------------------------------------------------------

func _end(how: String) -> void:
	var end: Dictionary = now_on["ends"].get(how, {})
	ended = how
	if end.has("say"):
		_say(end["say"], end.get("by", ""))
	if end.has("note"):
		_note(end["note"])
	if GameState.carrying in _given():
		GameState.put_down()
	var money := int(end.get("money", 0))
	if money > 0:
		GameState.earn(money)
		Audio.play_ui("sounds/cash.wav", -6.0)
	elif money < 0:
		GameState.try_spend(mini(GameState.money, -money))
	if end.has("fuel") and world.player.vehicle:
		world.player.vehicle.fuel = maxf(1.0, world.player.vehicle.fuel - float(end["fuel"]))
	if end.has("rest"):
		GameState.restore_energy(float(end["rest"]))
	if end.get("good", false) and world.systems.has("gangs"):
		world.systems["gangs"].helped_out(where)
	world.systems["aftermath"].left_by(self, end.get("after", []))
	if end.has("crime"):
		GameState.report_crime(end["crime"], where, world.player)
	_over_at = _now
	var wait := BETWEEN if noticed else UNNOTICED
	_next_in = rng.randf_range(wait.x, wait.y)
	var last: Dictionary = end.get("cast", {})
	for name_of: String in last:
		_roles[name_of].merge(last[name_of], true)
		_does(name_of)
	_clear(last.keys())


## What of it you may have in your hands.
func _given() -> Array:
	return now_on.get("stages", {}).values().filter(func(what: Dictionary) -> bool: return what.has("gives")).map(func(what: Dictionary) -> String: return what["gives"]) \
			+ now_on.get("things", []).map(func(thing: Dictionary) -> String: return thing["item"])


## The shop it was in ("": in none).
func shop() -> String:
	return _spot.get("shop", "")


## How somebody in it looks, to know them by.
static func look_of(who: Node3D) -> Dictionary:
	return {"shirt": who._body.shirt, "pants": who._body.pants, "skin": who._body.skin, "hijab": who._body.hijab, "who": who._body.who, "wardrobe": who._body.wardrobe, "warmly": who._body.warmly, "build": who._body.build, "speed": snappedf(who.speed, 0.01), "lane": snappedf(who._lane, 0.01)}


## Whoever was in it goes about their business, and is gone once nobody sees them. `told`: those
## the end itself has something for.
func _clear(told: Array = []) -> void:
	for name_of: String in _roles:
		var who := one_of(name_of)
		if who == null:
			continue
		if _roles[name_of].get("of", "") == "clerk":
			if who.state == "stand":
				who._body.set_pose(who._post_pose)
			continue
		who.needed = false
		if who.state != "fight" or who._foe != world.player:
			who.remove_from_group("fair_game")  # (still going for you: hitting back is no crime)
		if _roles[name_of].has("drives") and who.state == "busy" and is_instance_valid(_car_of(name_of)):
			_gets_in(who, _car_of(name_of))
			_roles[name_of].erase("drives")
		elif who.state == "fight" and not name_of in told:
			if who.gun:
				who.flee(world.wanted.player_position())  # (a fight with weapons has no clock: they would shoot on)
			else:
				who._state_time = 0.0
		elif who.state == "busy" and who._body.pose != "hands_up" and not name_of in told:
			who._state_time = rng.randf_range(1.0, 5.0)
			if who.job.has("after"):
				who._back_to_walking()
		elif who.state == "busy":
			who._state_time = minf(who._state_time, 6.0)
	_let_go_of_the_cars()
	var owner := one_of("owner")
	_pick_up_again()
	people.clear()
	_roles.clear()
	cars.clear()
	if dog:
		_strays.append({"dog": dog, "owner": owner})
		dog = null
	_put_away()
	_things.clear()
	for mark: Node3D in [_mark, _goal_mark]:
		if mark:
			mark.queue_free()
	_mark = null
	_goal_mark = null
	goal = Vector3.INF
	now_on = {}
	_spot = {}
	stage = ""
	_to_say = ""
	_to_call.clear()
	_piece = -1


## Whose it is takes it along, when they are by it still; else it lies there until nobody looks.
func _pick_up_again() -> void:
	for thing in _things:
		if _is_gone(thing["node"]):
			continue
		var whose := one_of(thing["of"])
		if whose and not whose.state in ["down", "thrown"] and _flat(whose.global_position, thing["node"].global_position) < 2.5:
			world.remove_item(thing["node"])
		else:
			_left_lying.append(thing)


## What of somebody's you put down anywhere is gone too, once you are.
func _put_away() -> void:
	for thing: Node3D in world.dynamic_root.get_children():
		if thing.is_in_group("world_item") and thing.has_tag("somebodys") and not _left_lying.any(func(one: Dictionary) -> bool: return is_same(one["node"], thing)):
			_left_lying.append({"node": thing, "of": ""})


## Those nobody in it has to get into first drive off; one whose driver is not coming back
## stands there.
func _let_go_of_the_cars() -> void:
	for i in cars.size():
		var car: Variant = cars[i]
		if not is_instance_valid(car) or car.is_queued_for_deletion():
			continue
		if _is_a_boat(car):
			if car.pilot:
				car.pilot._still = 0.0  # (off home)
			_back_to_sea(car)
			continue
		car.hurry = false
		if car == _spot.get("car"):
			if car.driver.get("out", false) and not car.has_meta(&"awaits"):
				car._leave_standing(world).left_behind = true
			continue
		_leaving.append(car)
		if not car.driver.get("out", false):
			car.sent_to = Vector3.INF


## core/sea_traffic.gd has it from here, whoever is at its helm.
func _back_to_sea(boat: Node3D) -> void:
	var sea: Array[Node3D] = world.systems["sea_traffic"].boats
	if not sea.has(boat):
		sea.append(boat)


static func _is_a_boat(car: Node3D) -> bool:
	return car.get("water") == true


func _gets_in(who: Node3D, car: Node3D) -> void:
	car.set_meta(&"awaits", true)
	var ours: bool = car != _spot.get("car")
	var drive_off := func(driver: Node3D) -> void:
		driver.queue_free()
		if is_instance_valid(car):
			car.remove_meta(&"awaits")
			_back_on_the_road(car, ours)
	who.do({"way": [car.door().origin], "pace": 2.4, "face": car, "seconds": 0.7, "then": drive_off})


## Somebody at its wheel again. `ours`: it is no part of the traffic's numbers.
func _back_on_the_road(car: Node3D, ours: bool) -> void:
	car.let_out(false)
	car.on_call = ours
	car.sent_to = Vector3.INF


func _see_them_off() -> void:
	var camera := get_viewport().get_camera_3d()
	for i in range(_leaving.size() - 1, -1, -1):
		var car: Variant = _leaving[i]
		if not is_instance_valid(car):
			_leaving.remove_at(i)
		elif camera == null or camera.global_position.distance_to(car.global_position) > FORGOTTEN:
			world.traffic.retire(car)
			_leaving.remove_at(i)
	for i in range(_strays.size() - 1, -1, -1):
		if _finds_its_owner(_strays[i]["dog"], _strays[i]["owner"], camera):
			_strays.remove_at(i)
	# (What lay there goes with whose it is.)
	for i in range(_left_lying.size() - 1, -1, -1):
		var thing: Variant = _left_lying[i]["node"]
		if not is_instance_valid(thing):
			_left_lying.remove_at(i)
		elif camera == null or _out_of_sight(thing.global_position, camera):
			world.remove_item(thing)
			_left_lying.remove_at(i)


## Far off, or behind you and not at your feet.
static func _out_of_sight(at: Vector3, camera: Camera3D) -> bool:
	var gap := camera.global_position.distance_to(at)
	return gap > NOTICE or (gap > HEARD and not camera.is_position_in_frustum(at))


## Home by itself, sooner or later. True: it is on its lead again, or nobody sees it any more.
func _finds_its_owner(stray: Variant, owner: Variant, camera: Camera3D) -> bool:
	if not is_instance_valid(stray):
		return true
	if is_instance_valid(owner) and _flat(stray.global_position, owner.global_position) < 10.0:
		stray.owner_of = owner
		return true
	if camera == null or not is_instance_valid(owner) and not camera.is_position_in_frustum(stray.global_position) or camera.global_position.distance_to(stray.global_position) > NOTICE:
		stray.queue_free()
		return true
	if is_instance_valid(owner):
		stray.goal = owner.global_position
	return false


# --- Kept ------------------------------------------------------------------------------------

## What was on lately, so that it is not on again. (A game saved in the middle of one is loaded
## after it: whoever was in it has gone their way.)
func save() -> Dictionary:
	var lately := {}
	for id: String in _last:
		if _now - _last[id] < SAME_AGAIN:
			lately[id] = snappedf(_now - _last[id], 1.0)
	return {"last": _last_one, "lately": lately, "next_in": snappedf(_next_in, 1.0)} if _last_one != "" else {}


func restore(data: Dictionary) -> void:
	_to_make.clear()
	for who: Variant in people.values():
		if is_instance_valid(who) and who.get_parent() == self:
			who.queue_free()
	for car: Variant in cars + _leaving:
		if _is_gone(car):
			continue
		if _is_a_boat(car):
			if car == world.player.vehicle:
				_back_to_sea(car)
			else:
				world.systems["sea_traffic"].boats.erase(car)
				car.queue_free()
		elif car == _spot.get("car"):
			_back_on_the_road(car, false)
		else:
			world.traffic.retire(car)
	if not now_on.is_empty():
		_clear()
	_leaving.clear()
	for thing: Dictionary in _left_lying:
		if not _is_gone(thing["node"]):
			world.remove_item(thing["node"])
	_left_lying.clear()
	for one in _strays:
		if is_instance_valid(one["dog"]):
			one["dog"].queue_free()
	_strays.clear()
	ended = ""
	_over_at = -INF
	if GameState.carrying_tag("somebodys"):
		GameState.put_down()
	_put_away()
	_last.clear()
	for id: String in data.get("lately", {}):
		_last[id] = _now - float(data["lately"][id])
	_last_one = String(data.get("last", ""))
	_next_in = float(data.get("next_in", FIRST_AFTER)) if now_on.is_empty() else FIRST_AFTER


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
