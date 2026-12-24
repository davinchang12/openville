extends Node3D
## Things that happen in the street by themselves, one at a time: a bag is snatched, a car
## will not start, two come to blows. Each is a small story told by data
## (content/**/events/*.json) that you may step into or walk past; it goes on, or comes to
## nothing, without you.
##
##   "hours", "weight", "dry", "districts"   as a scenario's (core/scenarios.gd)
##   "place"    where: corner, front, wall (the spots of core/scenarios.gd)
##   "mark"     "help" or "trouble": the dot on the map
##   "cars"     [{"id" (leave out: any the region's traffic has), "ahead" (m along the road)}],
##              standing at the kerb there
##   "cast"     who is in it: {"as", "name" (a line's key: who says it), "at" ([along the
##              pavement, towards the houses] in m), "pose", "prop", "faces" (another of the
##              cast, or "car"), "look", "wants" (what they do, below), "foul" (they are up
##              to no good: hitting them is no crime), "drives" (gets into the car in the end),
##              "armed"}
##   "show"     people stop to watch
##   "wants"    "run": off with it when you come near; "fight": another of the cast;
##              "rob": another of the cast, and you if you step in
##   "goal"     {"do", "who", "seconds", "reward"}, "do" one of
##                catch   get hold of `who` (someone, or the "dog"), or knock them down
##                stop    everyone foul in it is down or has run, or gave in with you there
##                stay    be beside `who` for "for" seconds
##                bring   have `who` come along with you to a place you are told
##                race    be the first where the cars are going, in a car of your own
## What is said is event_<name>_start, _won and _lost.

const Strangers := preload("res://core/strangers.gd")
const TrafficCar := preload("res://core/traffic_car.gd")
const HandProps := preload("res://core/hand_props.gd")
const Dog := preload("res://core/dog.gd")

const EVERY := 0.25
const GOALS := ["catch", "stop", "stay", "bring", "race"]
const WANTS := ["", "run", "fight", "rob"]
## Seconds before the first, from one to the next, and before the same one again.
const FIRST_AFTER := 45.0
const BETWEEN := Vector2(70.0, 140.0)
const SAME_AGAIN := 600.0
## Set up this far from you (m), out of sight; forgotten once you are this far away.
const SET_UP := Vector2(42.0, 100.0)
const FORGOTTEN := 135.0
## It begins when you are this near (m).
const BEGINS := 24.0
const CAUGHT := 1.25
const BESIDE := 2.6
const RUNS_FROM := 26.0
const GOT_AWAY := 70.0
const KERB := 2.0

var world: Node
var rng := RandomNumberGenerator.new()
## What is going on (its definition), or {}.
var now_on: Dictionary = {}
## "set" (nobody has come yet), "going".
var stage := ""
var people: Dictionary = {}  # what they are in it -> the person
var cars: Array[Node3D] = []
## Cars that were in one: gone from the road once nobody can see them.
var _leaving: Array[Node3D] = []
var dog: Node3D
var where := Vector3.ZERO
var left := 0.0
## How it ended last: "won", "lost", "passed" (for whoever counts: tests, core/gangs.gd).
var ended := ""
var _mark: Node3D
var _goal_mark: Marker3D
var _next_in := FIRST_AFTER
var _last := {}  # an event's id -> when it was on
var _tick := 0.0
var _now := 0.0
var _beside := 0.0
var _said_start := false


func setup(p_world: Node) -> void:
	world = p_world
	rng.seed = hash("events")


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = EVERY
	_now += EVERY
	_see_them_off()
	if now_on.is_empty():
		_next_in -= EVERY
		if _next_in <= 0.0:
			_next_in = 6.0
			_pick()
		return
	_go_on()


## Not while the police are after you, nor in the middle of something else.
func _pick() -> void:
	if world.wanted.stars > 0 or world.player.thrown or world.player.swimming or not get_tree().get_nodes_in_group("objective").is_empty():
		return
	var scenarios: Node = world.systems.get("scenarios")
	if scenarios == null:
		return
	var could: Array[Dictionary] = []
	var weights := PackedFloat32Array()
	for id: String in Content.kinds("events"):
		var what: Dictionary = Content.kinds("events")[id]
		if scenarios.fits_now(what) and _now - _last.get(id, -INF) > SAME_AGAIN:
			could.append(what)
			weights.append(float(what.get("weight", 1.0)))
	if could.is_empty():
		return
	begin(could[rng.rand_weighted(weights)])


## Sets one up, somewhere near you that you cannot see (or at `at`). False: no place for it.
func begin(what: Dictionary, at: Dictionary = {}) -> bool:
	var spot := at if not at.is_empty() else _find_a_spot(what)
	if spot.is_empty():
		return false
	now_on = what
	_last[what["id"]] = _now
	stage = "set"
	ended = ""
	_said_start = false
	_beside = 0.0
	left = float(what["goal"].get("seconds", 90.0))
	where = spot["at"]
	var here := Transform3D(Basis(Vector3.UP, float(spot["yaw"])), where)
	if not _park_the_cars(what, here):
		_clear()
		return false
	for one: Dictionary in what["cast"]:
		var place: Array = one.get("at", [0.0, 0.0])
		var spot_of := here * Vector3(float(place[0]), 0.0, float(place[1]))
		if one["as"] == "dog":
			dog = Dog.new()
			dog.setup(rng.randi() % 4)
			add_child(dog)
			dog.global_position = spot_of
			continue
		var look: Dictionary = one.get("look", {}).duplicate()
		var who := Strangers.make(world, self, rng, spot_of, &"pedestrian", look)
		who.needed = true
		who.fighter = one.get("wants", "") in ["fight", "rob"]
		if one.get("foul", false):
			who.add_to_group("fair_game")
		if one.get("armed", false):
			who.arm("base.pistol")
		people[one["as"]] = who
	for one: Dictionary in what["cast"]:
		if people.has(one["as"]):
			_stand(one, here)
	_mark = Node3D.new()
	_mark.add_to_group("event_mark")
	_mark.set_meta(&"mark", what["mark"])
	add_child(_mark)
	_mark.global_position = where
	return true


func _find_a_spot(what: Dictionary) -> Dictionary:
	var scenarios: Node = world.systems["scenarios"]
	var here: Vector3 = world.wanted.player_position()
	var camera := get_viewport().get_camera_3d()
	var beside := Nearby.around(&"npc", here, SET_UP.y + 20.0)
	for attempt in (0 if beside.is_empty() else 12):
		var person: Node3D = beside[rng.randi() % beside.size()]
		if person.role != &"pedestrian" or person._abroad:
			continue
		var fits := func(spot: Dictionary) -> bool:
			var gap := _flat(spot["at"], here)
			return spot["place"] == what["place"] and gap > SET_UP.x and gap < SET_UP.y
		var fit: Array = scenarios.spots(person).filter(fits)
		if fit.is_empty():
			continue
		var spot: Dictionary = fit[rng.randi() % fit.size()]
		if what.has("districts") and world.has_method("district_at") and not world.district_at(spot["at"]) in what["districts"]:
			continue
		if camera and camera.is_position_in_frustum(spot["at"]) and _flat(spot["at"], here) < 75.0 and world.wanted._clear_line(here, spot["at"]):
			continue
		return _facing_the_road(spot, person)
	return {}


## The same spot, looking out at its road.
func _facing_the_road(spot: Dictionary, person: Node3D) -> Dictionary:
	var ring: Array[Vector3] = person._ring_points(spot["block"])
	var over: Vector3 = -world.systems["scenarios"]._inward(ring, spot["side"])
	return {"at": spot["at"], "yaw": atan2(-over.x, -over.z)}


## Cars standing at the kerb there, facing the way that side drives.
func _park_the_cars(what: Dictionary, here: Transform3D) -> bool:
	var lanes: RefCounted = world.lanes
	var spots: Array[Dictionary] = []  # (all of them looked at before the first one stands there)
	for one: Dictionary in what.get("cars", []):
		var lane: int = lanes.nearest_lane(here.origin)
		var along: float = lanes.along(lane, here.origin) + float(one.get("ahead", 0.0))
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
		spots.append({"lane": lane, "at": at, "id": id})
	for one in spots:
		var lane: int = one["lane"]
		var at: Vector3 = one["at"]
		var id: String = one["id"]
		var car: Node3D = TrafficCar.new()
		car.on_call = true
		car.setup(world.traffic, id, Content.vehicles[id], lane, lanes.next_point(lane, at), at, 10.0)
		world.traffic.add_child(car)
		var to_kerb := (here.origin - at) * Vector3(1, 0, 1)
		car.global_position += to_kerb.normalized() * minf(KERB + lanes.further_to_kerb(lane), to_kerb.length())
		car.speed = 0.0
		car.sent_to = car.global_position
		car._there = true
		cars.append(car)
	return true


func _stand(one: Dictionary, here: Transform3D) -> void:
	var who: Node3D = people[one["as"]]
	var face: Variant = here.basis.get_euler().y
	var at: String = one.get("faces", "")
	if at == "car" and not cars.is_empty():
		face = cars[0]
	elif people.has(at):
		face = people[at]
	who.do({"pose": one.get("pose", "stand"), "prop": one.get("prop", ""), "face": face, "seconds": 9999.0})
	if who.gun:
		who.gun.take_out()


# --- Going on ------------------------------------------------------------------------------

func _go_on() -> void:
	var gap := _flat(_subject(), world.wanted.player_position())
	_mark.global_position = _subject()
	if gap > FORGOTTEN:
		_end("passed")
		return
	if world.wanted.stars > 0 and stage == "set":
		return
	if stage == "set":
		if gap < BEGINS:
			stage = "going"
			_begin_going()
		return
	left -= EVERY
	if not _said_start and gap < 15.0:
		_said_start = true
		_say("start")
	_act()
	match now_on["goal"]["do"]:
		"catch":
			_catch()
		"stop":
			_stop()
		"stay":
			_stay()
		"bring":
			_bring()
		"race":
			_race()
	if not now_on.is_empty() and left <= 0.0:
		_end("lost")


## Where it is happening: at whoever it is about.
func _subject() -> Vector3:
	var name_of: String = now_on["goal"].get("who", "")
	if name_of == "dog" and dog:
		return dog.global_position
	var who: Variant = people.get(name_of)
	return who.global_position if is_instance_valid(who) else where


func _begin_going() -> void:
	var reactions: Node = world.systems.get("reactions")
	if now_on.get("show", false) and reactions:
		reactions.happened("show", where, people[now_on["goal"]["who"]])
	for one: Dictionary in now_on["cast"]:
		var who: Variant = people.get(one["as"])
		if not is_instance_valid(who):
			continue
		if one.get("wants", "") == "fight":
			var other: Variant = people.get(one.get("faces", ""))
			if is_instance_valid(other) and who.go("fight"):
				who._foe = other
				who._state_time = 60.0
			if reactions:
				reactions.happened("fight", where, who)


## What the cast do of themselves while it lasts.
func _act() -> void:
	var you: Vector3 = world.wanted.player_position()
	for one: Dictionary in now_on["cast"]:
		var who: Variant = people.get(one["as"])
		if not is_instance_valid(who):
			continue
		match one.get("wants", ""):
			"run":
				if who.state == "busy" or who.state == "walk" or (who.state == "flee" and who._state_time < who.FLEE_SECONDS - 1.5 and _flat(who.global_position, you) < RUNS_FROM):
					who.flee(you if _flat(who.global_position, you) < RUNS_FROM else where)
					HandProps.give(who._body, one.get("prop", ""))
			"rob":
				# (You come too near, or lay hands on one of them: it is you they deal with.)
				# (Or hold a weapon on them: whoever has none thinks better of it.)
				if who.state == "busy" and _held_up(who, 20.0) and who.gun == null:
					who.flee(you)
				elif who.state == "busy" and (_held_up(who, 20.0) or (_flat(who.global_position, you) < 5.0 and world.player.vehicle == null)):
					who.confront(world.player)
	if dog and now_on["goal"].get("who") == "dog":
		_dog_runs(you)


func _held_up(who: Node3D, within: float) -> bool:
	var reactions: Node = world.systems.get("reactions")
	return reactions != null and reactions.at_gunpoint(who, within)


## It lets you come quite near, and is off again.
func _dog_runs(you: Vector3) -> void:
	if _flat(dog.global_position, you) > 7.0 and dog.goal != Vector3.INF and _flat(dog.global_position, dog.goal) > 1.0:
		return
	if _flat(dog.global_position, you) > 7.0:
		dog.goal = Vector3.INF
		return
	# Along the pavement it is on, away from you: to a corner of the block it is by.
	var owner_there: Node3D = people["owner"]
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


func _catch() -> void:
	var name_of: String = now_on["goal"]["who"]
	var you: Node3D = world.player
	if name_of == "dog":
		if you.vehicle == null and _flat(dog.global_position, you.global_position) < CAUGHT + 0.3:
			dog.goal = Vector3.INF
			dog.owner_of = people["owner"]
			_end("won")
		return
	var who: Variant = people.get(name_of)
	if not is_instance_valid(who):
		_end("lost")
		return
	var held: bool = you.vehicle == null and (_flat(who.global_position, you.global_position) < CAUGHT or _held_up(who, 9.0)) and stage == "going" and who.state == "flee"
	if held or who.state == "down" or who.state == "thrown" or (who.state == "fight" and who.health < 80.0):
		if held:
			who.do({"pose": "hands_up", "face": you, "seconds": 5.0})
		_end("won")
	elif _flat(who.global_position, you.global_position) > GOT_AWAY:
		_end("lost")


## Every one of them up to no good is down or on the run; or two at each other's throats
## have you between them for a moment.
func _stop() -> void:
	var foul := 0
	var still := 0
	var beside := false
	for one: Dictionary in now_on["cast"]:
		if not one.get("foul", false):
			continue
		foul += 1
		var who: Variant = people.get(one["as"])
		if is_instance_valid(who) and not who.state in ["down", "thrown", "flee"] and who.health > 40.0:
			still += 1
			beside = beside or (one.get("wants", "") == "fight" and _flat(who.global_position, world.player.global_position) < 1.8 and world.player.vehicle == null)
	_beside = _beside + EVERY if beside else 0.0
	# (Fought out without you: one of them lies there, or both have had enough.)
	if _beside == 0.0 and still < foul and now_on["cast"].all(func(one: Dictionary) -> bool: return not one.get("foul", false) or one.get("wants", "") == "fight"):
		_end("lost")
	elif still == 0 or _beside > 1.5:
		_end("won" if _flat(where, world.wanted.player_position()) < 30.0 else "passed")


func _stay() -> void:
	var who: Variant = people.get(now_on["goal"].get("who", ""))
	if not is_instance_valid(who) or who.state in ["down", "thrown", "flee"]:
		_end("lost")
		return
	var here: bool = world.player.vehicle == null and _flat(who.global_position, world.player.global_position) < float(now_on["goal"].get("near", BESIDE))
	_beside = _beside + EVERY if here else maxf(0.0, _beside - EVERY)
	if _beside >= float(now_on["goal"].get("for", 4.0)):
		_end("won")


## They come along once you have been beside them; it is over where they wanted to go.
func _bring() -> void:
	var who: Variant = people.get(now_on["goal"]["who"])
	if not is_instance_valid(who) or who.state in ["down", "thrown", "flee"]:
		_end("lost")
		return
	var you: Node3D = world.player
	if _goal_mark == null:
		if you.vehicle == null and _flat(who.global_position, you.global_position) < BESIDE:
			var place := _somewhere_to_go(who.global_position)
			if place.is_empty():
				_end("passed")
				return
			_put_goal(place["pos"])
			who.do({"after": you, "near": 2.0, "pace": 6.5, "seconds": left})
			GameState.say(Content.t("event_tourist"), Content.t("event_take_me", [place["name"]]))
		return
	if _flat(who.global_position, you.global_position) > 55.0:
		_end("lost")
	elif _flat(who.global_position, _goal_mark.global_position) < 7.0:
		_end("won")


func _somewhere_to_go(from: Vector3) -> Dictionary:
	var places: Array = world.landmarks.map(func(l: Dictionary) -> Dictionary: return {"name": String(l["name"]).capitalize(), "pos": l["pos"]})
	for shop: Dictionary in world.shop_counters:
		places.append({"name": String(shop["shop"]).capitalize(), "pos": (shop["door"] as Transform3D).origin})
	var fits := func(p: Dictionary) -> bool: return _flat(p["pos"], from) > 55.0 and _flat(p["pos"], from) < 260.0
	places = places.filter(fits)
	if places.is_empty():  # (nothing everyone knows round here: some shop, then)
		for shop: Dictionary in world.jobs.shops:
			if shop["name"] != "" and fits.call(shop):
				places.append({"name": String(shop["name"]).capitalize(), "pos": shop["pos"]})
	return places[rng.randi() % places.size()] if not places.is_empty() else {}


func _put_goal(at: Vector3) -> void:
	_goal_mark = Marker3D.new()
	_goal_mark.add_to_group("objective")
	add_child(_goal_mark)
	_goal_mark.global_position = at


## Beside them in a car of your own you are in it. Then: the first to the other end.
func _race() -> void:
	var you: Node3D = world.player
	cars = cars.filter(func(c: Variant) -> bool: return is_instance_valid(c))
	if cars.is_empty():
		_end("passed")
		return
	if _goal_mark == null:
		var ready_to_go: bool = you.vehicle != null and not you.vehicle.def.get("water", false) and absf(you.vehicle.speed) < 2.0 and _flat(you.vehicle.global_position, cars[0].global_position) < 12.0
		_beside = _beside + EVERY if ready_to_go else 0.0
		if _beside < 2.0:
			return
		var finish := _far_corner(cars[0].global_position)
		_put_goal(finish)
		left = 75.0
		for car in cars:
			car.sent_to = finish
			car.hurry = true
			car.runs_reds = true
			car.honk()
		GameState.say(Content.t("event_racer"), Content.t("event_go"))
		return
	if _flat(world.wanted.player_position(), _goal_mark.global_position) < 11.0:
		_end("won" if you.vehicle != null else "lost")
	elif cars.any(func(c: Node3D) -> bool: return _flat(c.global_position, _goal_mark.global_position) < 11.0):
		_end("lost")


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


# --- How it ends ---------------------------------------------------------------------------

func _say(which: String) -> void:
	var key := "event_%s_%s" % [String(now_on["id"]).split(".")[1], which]
	if not Content.strings["en"].has(key) or _flat(_subject(), world.wanted.player_position()) > 40.0:
		return
	GameState.say(Content.t(now_on.get("speaker", "bystander")), Content.t(key))


func _end(how: String) -> void:
	if how != "passed":
		_say(how)
	if how == "won":
		var reward := int(now_on["goal"].get("reward", 0))
		if reward > 0:
			GameState.earn(reward)
			Audio.play_ui("sounds/cash.wav", -6.0)
		if now_on["goal"].has("rest"):
			GameState.restore_energy(float(now_on["goal"]["rest"]))
		var gangs: Node = world.systems.get("gangs")
		if gangs:
			gangs.helped_out(where)
	ended = how
	_next_in = rng.randf_range(BETWEEN.x, BETWEEN.y)
	_clear()


## Whoever was in it goes about their business, and is gone once nobody sees them.
func _clear() -> void:
	var drivers: Array = now_on["cast"].filter(func(one: Dictionary) -> bool: return one.get("drives", false)).map(func(one: Dictionary) -> String: return one["as"])
	var waits := false
	for name_of: String in people:
		var who: Variant = people[name_of]
		if not is_instance_valid(who):
			continue
		who.needed = false
		if who.state != "fight" or who._foe != world.player:
			who.remove_from_group("fair_game")  # (still going for you: hitting back is no crime)
		if name_of in drivers and who.state == "busy" and not cars.is_empty() and is_instance_valid(cars[0]):
			_gets_in(who, cars[0])
			waits = true
			continue
		if who.state == "fight":
			who._state_time = 0.0
		elif who.state == "busy" and who._body.pose != "hands_up":
			who._state_time = rng.randf_range(1.0, 5.0)
			if who.job.has("after"):
				who._back_to_walking()
	people.clear()
	for car: Variant in cars:
		if is_instance_valid(car):
			_leaving.append(car)
			car.hurry = false
			# (Without its driver it stands there: whoever it belonged to has seen the last of it.)
			if drivers.is_empty() or (waits and car != cars[0]):
				car.sent_to = Vector3.INF
	cars.clear()
	if dog:
		if dog.owner_of == null:
			dog.queue_free()
		dog = null
	if _mark:
		_mark.queue_free()
		_mark = null
	if _goal_mark:
		_goal_mark.queue_free()
		_goal_mark = null
	now_on = {}
	stage = ""


func _gets_in(who: Node3D, car: Node3D) -> void:
	var drive_off := func(driver: Node3D) -> void:
		driver.queue_free()
		if is_instance_valid(car):
			car.sent_to = Vector3.INF
	who.do({"way": [car.door().origin], "pace": 2.4, "face": car, "seconds": 0.7, "then": drive_off})


func _see_them_off() -> void:
	var camera := get_viewport().get_camera_3d()
	for i in range(_leaving.size() - 1, -1, -1):
		var car: Variant = _leaving[i]
		if not is_instance_valid(car):
			_leaving.remove_at(i)
		elif camera == null or camera.global_position.distance_to(car.global_position) > FORGOTTEN:
			world.traffic.retire(car)
			_leaving.remove_at(i)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
