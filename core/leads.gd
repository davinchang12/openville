extends Node
## The people one can play (content/regions/<region>/leads/), of whom you are one at a time.
## This is the one place that knows there is more than one: every other system goes on holding
## the state of "you", and is handed somebody else's when you change (docs/plans/
## mechanics-parity.md, "A person and the world").
##
## Whoever you are not is a dictionary in the shape a save has (`others`):
##
##   {"player": {"pos", "rot", "in"}, "stats", "job", "wanted", "waypoint",
##    "systems": {the ones in OWN, and what PARTLY names of a few more}, "left": hour}
##
## and what is not in it is as they began (`beginning`). They go on with their day: where they
## are is a line of their timetable ("day" in their file) and the hour (`whereabouts`), and
## that is all there is of them, until you are near enough to see them. Then they have a body
## (core/cast_member.gd), or drive by (core/mission_car.gd).
##
## Changing over: `switch`. How it looks: core/lead_flight.gd. The two of you together is
## core/company.gd, and being driven by the other core/lead_ride.gd.

const CastMember := preload("res://core/cast_member.gd")
const MissionCar := preload("res://core/mission_car.gd")
const Clothes := preload("res://core/clothes.gd")
const Wanted := preload("res://core/wanted.gd")
const Description := preload("res://core/description.gd")
const Crimes := preload("res://core/crimes.gd")
const SaveFile := preload("res://core/save_file.gd")
const Places := preload("res://core/places.gd")
const Around := preload("res://core/around.gd")
const Humanoid := preload("res://core/humanoid.gd")
const Flight := preload("res://core/lead_flight.gd")
const LeadCard := preload("res://core/lead_card.gd")

## You are somebody else now.
signal changed

## Systems whose whole save is a person's, in the order they are handed over.
const OWN := ["skills", "parachute", "salvage", "gunplay", "clothes", "indoors", "robbery", "gangs", "transit"]
## And those of which some of it is: the rest is the world's.
const PARTLY := {"hunting": ["licence", "wrongs", "bag"]}
## What a save may bring in for one of them.
const SHAPE := {
	"player": SaveFile.SHAPE["player"], "stats": SaveFile.SHAPE["stats"], "job": SaveFile.SHAPE["job"], "wanted": SaveFile.SHAPE["wanted"],
	"waypoint": [0.0], "systems": {"*": {}}, "left": 0.0, "low": 0.0,
}
const EVERY := 0.4
## They stay where you left them this long (h), and then go on with their day.
const STAYS := 0.5
## They have a body while you are this near to where they are (m), and lose it beyond.
const NEAR := 112.0
const GONE := 140.0
## This near (m) you change over on the spot, without going up over the city.
const BESIDE := 60.0
## An entry of their day that is this near to the last one is walked to (m).
const WALKS := 70.0
## Wanted, they lie low at home for so many times as long as the police look for somebody.
const LOW_FOR := 3.0
## Whoever is after you this near (m) is a fight.
const FIGHT_NEAR := 45.0
## Spoken to again within this long (s), they come along.
const AGAIN := 12.0
const DRIVES_AT := 9.0
const RENT_FOR_GOOD := 1000000
## A button of a pad held this long (s) is the change and not the slow seconds.
const HELD := 0.45

var world: Node
var flight: Node
var card: Control
## id -> the state of whoever you are not.
var others := {}

var _ids := []
var _tick := 0.0
var _bodies := {}  # id -> {"node": CastMember or MissionCar, "entry": the line of their day, "kind"}
var _leaving: Array[Node3D] = []
var _at := {}  # id -> their whereabouts, as they were at the last look
var _routes := {}  # "id/entry" -> the way they drive
var _cars := {}  # id -> their own car
var _put_at := {}  # id -> where it was put, as long as nobody has moved it
var _hidden := {}  # a car that is on the road as something else -> its layer
var _seated := {}  # id -> the car they were left sitting in
var _spoke := {}  # id -> when they were last spoken to (s of play)
var _clock := 0.0
var _button_held := -1.0


func setup(p_world: Node) -> void:
	world = p_world
	card = LeadCard.new()
	card.room = world.hud._root
	var under := CanvasLayer.new()  # (under everything else, and there while the rest is put away for a flight)
	under.layer = 0
	add_child(under)
	under.add_child(card)
	flight = Flight.new()
	flight.setup(world)
	add_child(flight)
	begin({})
	_put_cars()
	var button := {"action": "switch", "icon": "people", "at": Vector2(-90, 30), "size": 46.0, "above": true, "rank": -1, "when": func() -> bool: return other() != "" and not flight.on}
	world.touch.buttons.append(button.merged({"wheel": button.duplicate()}))


# --- Who there is ------------------------------------------------------------------------

func defs() -> Dictionary:
	return Content.kinds("leads")


## Their ids, the first first. (Asked every picture by the button on the glass.)
func all() -> Array:
	if _ids.size() != defs().size():
		_ids = defs().keys()
		_ids.sort_custom(func(a: String, b: String) -> bool: return int(defs()[a]["order"]) < int(defs()[b]["order"]))
	return _ids


func first() -> String:
	return "" if all().is_empty() else all()[0]


func is_one(id: String) -> bool:
	return defs().has(id)


## Whoever comes after you, "" when there is nobody else.
func other() -> String:
	var ids := all()
	return ids[(ids.find(GameState.who) + 1) % ids.size()] if ids.size() > 1 else ""


static func name_of(id: String) -> String:
	return Content.display_name(Content.people.get(id, {}))


func now() -> float:
	return world.day_night.day * 24.0 + world.day_night.time_of_day


func home_at() -> Vector3:
	var places: Array = defs().get(GameState.who, {}).get("home", [])
	if places.is_empty() or places[0].has("home"):
		return world.home.global_position if world.home else Vector3.INF
	return _first_of(places).origin


# --- A person's state ----------------------------------------------------------------------

## As they are at the start of a game.
func beginning(id: String) -> Dictionary:
	var def: Dictionary = defs()[id]
	var wears: Dictionary = def.get("wears", {})
	var shirt := Clothes.color_of(wears["top"]) if wears.has("top") else ""
	var skills := {"focus": 0.5}
	skills.merge(def.get("skills", {}))
	var stats := {"money": int(def.get("money", GameState.region().get("start_money", 300))), "energy": GameState.MAX_ENERGY, "health": GameState.MAX_HEALTH,
		"carrying": "", "outfit": shirt, "wardrobe": [shirt if shirt != "" else "blue"]}
	var systems := {"skills": skills}
	if def.has("weapons"):
		systems["gunplay"] = {"carried": (def["weapons"] as Array).map(func(weapon: String) -> Array: return [weapon, int(Content.weapons[weapon].get("magazine", 0)), []]), "held": -1, "rounds": def.get("rounds", {}).duplicate(), "armour": 0.0}
	if def.has("flat"):
		var flat := _room_called(String(def["flat"]))
		if flat != "":
			systems["indoors"] = {"rented": {flat: RENT_FOR_GOOD}}
	return {"stats": stats, "systems": systems}


func _room_called(called: String) -> String:
	for room: Dictionary in world.city.get_meta("rooms", []):
		if room["name"] == called:
			return room["id"]
	return ""


## All that is yours, as it is now.
func _packed() -> Dictionary:
	var player: Node3D = world.player
	var out := {"player": {"pos": _vec(player.global_position), "rot": rad_to_deg(player.facing())}, "stats": GameState.stats_to_dict(), "left": snappedf(now(), 0.001), "systems": {}}
	if player.vehicle:
		out["player"]["in"] = player.vehicle.key
	var job: Dictionary = world.jobs.to_dict()
	if not job.is_empty():
		out["job"] = job
	var known: Dictionary = world.wanted.save()
	if known.is_empty() and world.wanted.heat > 0.0:
		known = {"heat": snappedf(world.wanted.heat, 0.01)}
	if not known.is_empty():
		out["wanted"] = known
	if world.route.waypoint != Vector3.INF:
		out["waypoint"] = _vec(world.route.waypoint)
	for name_: String in OWN:
		var data: Dictionary = _system(name_).save()
		if not data.is_empty():
			out["systems"][name_] = data
	for name_: String in PARTLY:
		var data: Dictionary = _system(name_).save()
		var theirs := {}
		for key: String in PARTLY[name_]:
			if data.has(key):
				theirs[key] = data[key]
		out["systems"][name_] = theirs
	var held: Dictionary = _system("market").held
	if not held.is_empty():
		out["systems"]["market"] = {"held": held.duplicate(true)}
	return out


## You are them from here on, with what is theirs. Where they stand is up to whoever asks.
func _take_up(id: String, state: Dictionary) -> void:
	for step: Callable in _taking_up(id, state):
		step.call()


## The same in steps, each short enough for a picture of its own on a slow phone.
func _taking_up(id: String, state: Dictionary) -> Array[Callable]:
	var systems: Dictionary = state.get("systems", {})
	var out: Array[Callable] = []
	out.append(func() -> void:
		GameState.who = id
		_take_errand_off()
		GameState.over = ""
		GameState.hat = ""
		_be(id, false)
		_system("clothes").waits = true
		GameState.stats_from_dict(state.get("stats", {})))
	for name_: String in OWN:
		out.append(func() -> void: _system(name_).restore(systems.get(name_, {})))
	out.append(func() -> void:
		for name_: String in PARTLY:
			var data: Dictionary = _system(name_).save()
			for key: String in PARTLY[name_]:
				data.erase(key)
			_system(name_).restore(data.merged(systems.get(name_, {}), true))
		var market := _system("market")
		market.held = (systems.get("market", {}).get("held", {}) as Dictionary).duplicate(true)
		market.changed.emit()
		world.jobs.restore(state.get("job", {})))
	out.append(func() -> void:
		var marked: Array = state.get("waypoint", [])
		world.route.mark(Content.vec3(marked) if marked.size() == 3 else Vector3.INF)
		world.wanted.hand_over(state.get("wanted", {}))
		others.erase(id)
		changed.emit())
	return out


## Their body, and what they can do that the other cannot.
func _be(id: String, dressed := true) -> void:
	var look: Dictionary = Content.people.get(id, {}).get("look", {"shirt": "blue", "pants": "denim", "skin": "skin_tan"})
	world.player.body().become(look["shirt"], look["pants"], look["skin"], defs().get(id, {}).get("build", {}), dressed)
	_system("skills").take_up(StringName(defs().get(id, {}).get("ability", "slow")))


## The parcel and the door of an errand are the errand's: they go with whoever took it.
func _take_errand_off() -> void:
	for node: Variant in [world.jobs.parcel_node(), world.jobs.dropoff_node()]:
		if is_instance_valid(node) and node.get_parent():
			node.get_parent().remove_child(node)
			node.queue_free()


## The state of whoever you are not.
func state_of(id: String) -> Dictionary:
	return others.get(id, {})


## The most anyone has practised something beyond what they began with (core/completion.gd).
func most_practice(skill: String, yours: float) -> float:
	var most := yours - _head_start(GameState.who, skill)
	for id: String in others:
		most = maxf(most, float(others[id].get("systems", {}).get("skills", {}).get(skill, 0.0)) - _head_start(id, skill))
	return maxf(0.0, most)


func _head_start(id: String, skill: String) -> float:
	return float(defs().get(id, {}).get("skills", {}).get(skill, 0.0))


# --- What the police hear of them ------------------------------------------------------------

## Someone has told the police of something whoever you are not did (core/wanted.gd `learn`).
func told_of(incident: Dictionary, saw: bool) -> void:
	var state: Dictionary = others.get(incident["who"], {})
	if state.is_empty() or incident["known"]:
		return
	incident["known"] = true
	var was: Dictionary = state.get("wanted", {})
	var heat := float(was.get("heat", 0.0)) + float(Crimes.TABLE[incident["kind"]]["heat"])
	var looks: Description = Wanted.read_looks(was.get("looks", {}))
	if saw:
		looks.update(incident["saw"])
	var stars: int = Wanted._stars_for(heat)
	state["wanted"] = {"stars": stars, "heat": heat, "seen_at": _vec(incident["where"]), "looks": Wanted.looks_of(looks)}
	if stars > int(was.get("stars", 0)):
		state["low"] = Wanted.LOSE_SECONDS[stars] * LOW_FOR
		GameState.notify(Content.t("lead_wanted", [name_of(incident["who"])]))


func stars_of(id: String) -> int:
	return int(others.get(id, {}).get("wanted", {}).get("stars", 0))


func _lie_low(id: String, delta: float) -> void:
	var state: Dictionary = others[id]
	if not state.has("low"):
		return
	state["low"] -= delta
	if state["low"] <= 0.0:
		state.erase("low")
		state.erase("wanted")


# --- Where they are ---------------------------------------------------------------------------

## Where somebody is whom you are not: {"at": Transform3D, "kind", "entry" (the line of their
## day, null while they are where you left them), "in" (the key of a car they sit in)}.
##   "stayed"  where you left them, a while ago
##   "day"     where their day has them, "inside" if that is behind a door
##   "drives"  on the way, at this place of it
func whereabouts(id: String) -> Dictionary:
	var state: Dictionary = others[id]
	var you: Dictionary = state.get("player", {})
	var since := now() - float(state.get("left", -1000.0))
	var def: Dictionary = defs()[id]
	if stars_of(id) > 0 or state.has("low"):
		return {"at": _first_of(def["home"]), "kind": "inside", "entry": null}
	if you.has("pos") and since >= 0.0 and since < STAYS:
		return {"at": Transform3D(Basis(Vector3.UP, deg_to_rad(float(you.get("rot", 0.0)))), Content.vec3(you["pos"])), "kind": "stayed", "entry": null, "in": you.get("in", "")}
	var hour: float = world.day_night.time_of_day
	var day: Array = def["day"]
	var at := 0
	for k in day.size():
		if float(day[k]["from"]) <= hour:
			at = k
	var entry: Dictionary = day[at]
	if entry.has("to") and car_of(id) and not _borrowed(id):
		var until := float(day[at + 1]["from"]) if at + 1 < day.size() else 24.0
		var on_road := _on_the_way(id, at, entry, (hour - float(entry["from"])) / (until - float(entry["from"])))
		if Places.known(on_road):
			return {"at": on_road, "kind": "drives", "entry": entry}
	var place := _first_of(entry["to"] if entry.has("to") else entry["at"])
	if not Places.known(place):
		place = _first_of(def["home"])
	if not Places.known(place):
		var start: Dictionary = world.region.get("spawns", {}).get("player", {})
		place = Transform3D(Basis.IDENTITY, world.on_ground(Content.vec3(start.get("pos"))))
	return {"at": place, "kind": "inside" if entry.get("inside", false) else "day", "entry": entry}


## The first of several places that there is.
func _first_of(places: Array) -> Transform3D:
	for where: Dictionary in places:
		var at := Places.find(world, where)
		if Places.known(at):
			return at
	return Places.NOWHERE


func _on_the_way(id: String, number: int, entry: Dictionary, share: float) -> Transform3D:
	var key := "%s/%d" % [id, number]
	if not _routes.has(key):
		var line := PackedVector3Array()
		var from := _first_of(entry["at"])
		var to := _first_of(entry["to"])
		if Places.known(from) and Places.known(to):
			line = world.lanes.route(world.lanes.nearest_lane(from.origin), from.origin, to.origin)
		_routes[key] = line
	var way: PackedVector3Array = _routes[key]
	if way.size() < 2:
		return Places.NOWHERE
	var metres := 0.0
	for k in range(1, way.size()):
		metres += way[k - 1].distance_to(way[k])
	var left := clampf(share, 0.02, 0.98) * metres
	for k in range(1, way.size()):
		var step := way[k - 1].distance_to(way[k])
		if left <= step and step > 0.01:
			var at := way[k - 1].lerp(way[k], left / step)
			var dir := way[k] - way[k - 1]
			return Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), at)
		left -= step
	return Places.NOWHERE


## What they are at, in words, for the phone and the card.
func words_for(id: String) -> String:
	if id == GameState.who:
		return ""
	if _system("company").who == id:
		return Content.t("lead_with_you")
	if stars_of(id) > 0:
		return Content.t("lead_lies_low")
	var here: Dictionary = _at.get(id, {}) if _at.has(id) else whereabouts(id)
	return Content.words(here["entry"]["does"]) if here["entry"] else Content.t("lead_stayed")


# --- Their car ----------------------------------------------------------------------------------

## Their own, or null while there is none.
func car_of(id: String) -> Node3D:
	var car: Variant = _cars.get(id)
	return car if is_instance_valid(car) and car.is_inside_tree() else null


## The world is made anew (core/systems.gd).
func populate() -> void:
	_put_cars()


func _put_cars() -> void:
	_cars.clear()
	_put_at.clear()
	_hidden.clear()
	for id: String in all():
		var what: Dictionary = defs()[id].get("car", {})
		if what.is_empty():
			continue
		# (Only where the place they really live is: a town made for a check has its streets to
		# itself.)
		var home := Places.find(world, defs()[id]["home"][0])
		var kerb := Places.at_the_kerb(world, home.origin) if Places.known(home) else Places.NOWHERE
		if not Places.known(kerb):
			continue
		var car: Node3D = world.spawn_vehicle(what["vehicle"], kerb.origin + Vector3.UP * 0.2, kerb.basis.get_euler().y, "own:" + id, what["paint"])
		car.yours = true
		_cars[id] = car


## Somebody else has it: you, or whoever moved it from where it was put.
func _borrowed(id: String) -> bool:
	var car := car_of(id)
	return car != null and not _hidden.has(car) and (car.driver != null or (_put_at.has(id) and Places.flat(car.global_position, _put_at[id]) > 4.0 and not _may_take_back(id)))


## Left standing somewhere, they fetch it once you are out of the way.
func _may_take_back(id: String) -> bool:
	var car := car_of(id)
	return Places.flat(car.global_position, _you()) > NEAR and not Around.in_view(world, car.global_position + Vector3.UP, 300.0)


## It stands where they are, put there while nobody looks.
func _bring_car(id: String, at: Transform3D) -> void:
	var car := car_of(id)
	if car == null or car.driver != null or _borrowed(id) or car.wrecked:
		return
	var kerb := Places.at_the_kerb(world, at.origin)
	if not Places.known(kerb) or (Places.flat(car.global_position, kerb.origin) < 4.0 and not _hidden.has(car)):
		return
	if not _hidden.has(car) and Around.in_view(world, car.global_position + Vector3.UP, 200.0):
		return
	if Places.flat(kerb.origin, _you()) < NEAR and Around.in_view(world, kerb.origin + Vector3.UP, 200.0):
		return
	put_car(car, kerb)
	_put_at[id] = kerb.origin


## Puts a car somewhere, standing.
func put_car(car: Node3D, at: Transform3D) -> void:
	hide_car(car, false)
	car.global_transform = Transform3D(at.basis, at.origin + Vector3.UP * 0.15)
	car.home = car.global_transform
	car.speed = 0.0
	car.velocity = Vector3.ZERO
	car._lift = 0.0
	if car.handling:
		car.handling.reset()


## Out of everyone's way, while it is on the road as a car of the traffic: it keeps what is broken on
## it and what is in its tank.
func hide_car(car: Node3D, away: bool) -> void:
	if away == _hidden.has(car):
		return
	if away:
		_hidden[car] = car.collision_layer
		car.collision_layer = 0
		car.remove_from_group("interactable")
	else:
		car.collision_layer = _hidden[car]
		_hidden.erase(car)
		car.add_to_group("interactable")
	Nearby.leave_out(car, away)
	car.visible = not away
	car.process_mode = Node.PROCESS_MODE_DISABLED if away else Node.PROCESS_MODE_INHERIT


# --- Their bodies ---------------------------------------------------------------------------------

## What they look like, for a body, a seat (core/model.gd `sit`) or a stand-in.
func look_of(id: String) -> Dictionary:
	var how: Dictionary = (Content.people.get(id, {}).get("look", {}) as Dictionary).duplicate()
	how["build"] = defs().get(id, {}).get("build", how.get("build", {}))
	how["dress"] = _dress_of(id).merged({"motifs": _system("clothes")._sheet})
	return how


## What they have on, in the terms of core/humanoid.gd.
func _dress_of(id: String) -> Dictionary:
	var kept: Dictionary = others.get(id, {}).get("systems", {}).get("clothes", {})
	var start: Dictionary = defs().get(id, {}).get("wears", Clothes.START)
	var ink := {"left_arm": 0, "right_arm": 0, "back": 0, "neck": 0}
	return Clothes.look(kept.get("worn", start), kept.get("hair", defs().get(id, {}).get("hair", Clothes.HAIR)), ink.merged(kept.get("ink", {}), true))


## Somebody you are not, as a person of the street. (Before it is added to the tree they are
## made as they are; nobody has to be changed.)
func body_for(id: String) -> Node3D:
	var one: Node3D = CastMember.new()
	one.cast_as(id, Content.people[id])
	var look := look_of(id)
	one._body.configure(look["shirt"], look["pants"], look["skin"])
	one._body.build = look["build"]
	one._body.dress(look["dress"])
	one.health = clampf(float(others.get(id, {}).get("stats", {}).get("health", 100.0)), 30.0, 100.0)
	one.weapon = gun_of(id)
	return one


## What they would come along with: a gun of theirs that a friend can hold, or the one in
## their file.
func gun_of(id: String) -> String:
	for one: Array in others.get(id, {}).get("systems", {}).get("gunplay", {}).get("carried", []):
		if not Content.weapons.get(one[0], {}).get("class", "") in ["", "melee", "thrown", "launcher"]:
			return one[0]
	return String(Content.people.get(id, {}).get("along", {}).get("weapon", ""))


## Theirs, if they are about here now; null otherwise.
func body_of(id: String) -> Node3D:
	var company := _system("company")
	if company.who == id and is_instance_valid(company.friend):
		return company.friend
	var kept: Dictionary = _bodies.get(id, {})
	return kept["node"] if not kept.is_empty() and kept["kind"] != "drives" and is_instance_valid(kept["node"]) else null


## Somebody else takes it over (core/company.gd): it is not walked about by this one any more.
func give_body(id: String) -> Node3D:
	var one := body_of(id)
	_bodies.erase(id)
	if one:
		one.ready_to_talk = false
	return one


## And back: they stay where they were let go for a while.
func take_body(id: String, one: Node3D) -> void:
	left_at(id, one.global_transform)
	_stand_in(id, one, null)


func left_at(id: String, at: Transform3D) -> void:
	if others.has(id):
		others[id]["player"] = {"pos": _vec(at.origin), "rot": rad_to_deg(at.basis.get_euler().y)}
		others[id]["left"] = snappedf(now(), 0.001)


## They were knocked down: a while at home.
func hurt(id: String) -> void:
	if others.has(id):
		others[id].erase("player")
		others[id]["low"] = maxf(float(others[id].get("low", 0.0)), 180.0)


func _stand_in(id: String, one: Node3D, entry: Variant) -> void:
	_bodies[id] = {"node": one, "entry": entry, "kind": "stands"}
	one.stand()
	one.ready_to_talk = true
	if not one.spoken_to.is_connected(_on_spoken_to):
		one.spoken_to.connect(_on_spoken_to.bind(id))
	if not one.fell.is_connected(_on_fell):
		one.fell.connect(_on_fell.bind(id))


## Takes theirs out of the world, wherever it is.
func put_away_body(id: String) -> void:
	var kept: Dictionary = _bodies.get(id, {})
	_bodies.erase(id)
	if not kept.is_empty() and is_instance_valid(kept["node"]):
		if kept["kind"] == "drives":
			_off_the_road(id, kept["node"])
		else:
			kept["node"].queue_free()
	_get_up(id)
	var company := _system("company")
	if company.who == id:
		company.let_go_of()


func _off_the_road(id: String, on_road: Node3D) -> void:
	var car := car_of(id)
	if car and _hidden.has(car):
		var kerb := Places.at_the_kerb(world, on_road.global_position if on_road.is_inside_tree() else car.global_position)
		if Places.known(kerb):
			put_car(car, kerb)
			_put_at[id] = kerb.origin
		else:
			hide_car(car, false)
	if is_instance_valid(on_road) and on_road.is_inside_tree():
		on_road.get_parent().remove_child(on_road)
	on_road.queue_free()


## Left at the wheel, they sit there.
func _sit(id: String, car: Node3D) -> void:
	car._model.sit(0, look_of(id), world._driving_side())
	_seated[id] = car


func _get_up(id: String) -> void:
	var car: Variant = _seated.get(id)
	_seated.erase(id)
	if is_instance_valid(car):
		car._model.sit(0, null, 1.0)


## Somebody has got in at the wheel they were left at: they are out beside it.
func _make_room(id: String) -> void:
	var car: Variant = _seated[id]
	if not is_instance_valid(car) or car.driver == null:
		return
	_get_up(id)
	var side: float = -float(world._driving_side())
	left_at(id, Transform3D(car.global_basis.orthonormalized(), car.global_position + car.global_basis.x * side * (car.hull.size.x * 0.5 + 1.0)))


## Is somebody else seeing to them: a mission, the two of you together, a flight?
func _spoken_for(id: String) -> bool:
	var missions := _system("missions")
	if flight.on or _system("company").who == id or missions._givers.has(id):
		return true
	return missions.run != null and missions.run.has_part(id)


func _process(delta: float) -> void:
	_clock += delta
	_hold_the_button(delta)
	for id: String in others:
		_lie_low(id, delta)
		if _seated.has(id):
			_make_room(id)
	_tick -= delta
	if _tick > 0.0 or other() == "":
		return
	_tick = EVERY
	for k in range(_leaving.size() - 1, -1, -1):
		var one: Variant = _leaving[k]
		if not is_instance_valid(one) or Places.flat(one.global_position, _you()) > 24.0 and not Around.in_view(world, one.global_position + Vector3.UP, 90.0):
			_leaving.remove_at(k)
			if is_instance_valid(one):
				one.queue_free()
	for id: String in others:
		if not _spoken_for(id):
			_at[id] = whereabouts(id)
			_see_to(id, _at[id])
		elif _bodies.has(id) and not flight.on:
			var kept: Dictionary = _bodies[id]
			_bodies.erase(id)
			if is_instance_valid(kept["node"]):
				kept["node"].queue_free()


## A body where they are, while you are near; none otherwise.
func _see_to(id: String, here: Dictionary) -> void:
	var at: Vector3 = here["at"].origin
	var kept: Dictionary = _bodies.get(id, {})
	if not kept.is_empty() and not is_instance_valid(kept["node"]):
		_bodies.erase(id)
		kept = {}
	if here["kind"] != "stayed" or not _seated.has(id):
		_get_up(id)
	if not kept.is_empty() and kept["kind"] == "drives":
		_see_to_driving(id, here, kept)
		return
	if here["kind"] == "drives":
		if not kept.is_empty():
			_walk_off(id, kept)
		elif Places.flat(at, _you()) < NEAR and not Around.in_view(world, at + Vector3.UP, 200.0):
			_drive_by(id, here)
		return
	if here["kind"] != "stayed":
		_bring_car(id, here["at"])
	if not kept.is_empty():
		var node: Node3D = kept["node"]
		if node.down():
			return
		if not is_same(kept["entry"], here["entry"]):
			if here["kind"] == "day" and here["entry"] and Places.flat(node.global_position, at) < WALKS:
				kept["entry"] = here["entry"]
				node.idle_pose = here["entry"].get("pose", "stand")
				node.walk_to(at)
			else:
				_walk_off(id, kept)
		elif Places.flat(node.global_position, _you()) > GONE:
			_bodies.erase(id)
			node.queue_free()
		return
	if here["kind"] == "inside" or Places.flat(at, _you()) > NEAR:
		return
	if String(here.get("in", "")) != "":
		var car: Node3D = world._find_by_key(here["in"])
		if car and car.driver == null and not _seated.has(id):
			_sit(id, car)
		return
	if Around.in_view(world, at + Vector3.UP, 60.0) and here["kind"] != "stayed":
		return  # (not before your eyes)
	var one := body_for(id)
	one.idle_pose = here["entry"].get("pose", "stand") if here["entry"] else "stand"
	world.npc_root.add_child(one)
	one.place(here["at"])
	_stand_in(id, one, here["entry"])


## Off to wherever their day has them next, round the corner and gone.
func _walk_off(id: String, kept: Dictionary) -> void:
	_bodies.erase(id)
	var one: Node3D = kept["node"]
	one.ready_to_talk = false
	var away: Vector3 = (one.global_position - _you()) * Vector3(1, 0, 1)
	one.walk_to(one.global_position + (away.normalized() if away.length() > 0.5 else Vector3.RIGHT) * 60.0)
	_leaving.append(one)


func _drive_by(id: String, here: Dictionary) -> void:
	var car := car_of(id)
	var on_road: Node3D = MissionCar.on_the_road(world, car.vehicle_id, here["at"].origin, DRIVES_AT, car.paint)
	on_road.plate = car.plate
	on_road.driver["look"] = look_of(id)
	on_road.driver["fighter"] = false
	on_road.drive_to(_first_of(here["entry"]["to"]).origin)
	hide_car(car, true)
	_bodies[id] = {"node": on_road, "entry": here["entry"], "kind": "drives"}


func _see_to_driving(id: String, here: Dictionary, kept: Dictionary) -> void:
	var on_road: Node3D = kept["node"]
	if not on_road.is_inside_tree():  # (crashed, and it stands there for good)
		_bodies.erase(id)
		var car := car_of(id)
		if car:
			hide_car(car, false)
			_bring_car(id, _first_of(defs()[id]["home"]))
		return
	var off := Places.flat(on_road.global_position, _you())
	if off > GONE * 1.3 or (here["kind"] != "drives" and not Around.in_view(world, on_road.global_position + Vector3.UP, 200.0)):
		_bodies.erase(id)
		_off_the_road(id, on_road)


func _on_fell(id: String) -> void:
	if _bodies.has(id):
		_leaving.append(_bodies[id]["node"])
		_bodies.erase(id)
	hurt(id)


## Spoken to in the street: a word about what they are at. Again, and they come along.
func _on_spoken_to(id: String) -> void:
	if _clock - float(_spoke.get(id, -AGAIN)) < AGAIN:
		_spoke.erase(id)
		_system("company").ask(id)
		return
	_spoke[id] = _clock
	var here: Dictionary = _at.get(id, {})
	var entry: Variant = here.get("entry")
	GameState.say(name_of(id), Content.words(entry["says"]) if entry and entry.has("says") else Content.words(_system("missions").now_said(Content.people[id]["hello"])), body_of(id))
	GameState.notify(Content.t("lead_ask_again", [name_of(id)]))


## Where they are, for the maps.
func signs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in others:
		if _at.has(id) and not _spoken_for(id):
			var node := body_of(id)
			var letter := StringName("giver_" + String(Content.people[id].get("letter", "")))
			out.append({"sign": letter, "at": node.global_position if node else _at[id]["at"].origin, "pin": &""})
	return out


# --- Changing over ------------------------------------------------------------------------------

## Why you cannot be them just now: the end of a line of the strings ("switch_..."), "" if
## you can.
func why_not(id: String) -> String:
	if id == "" or not others.has(id) or flight.on:
		return "nobody"
	var run: Node = _system("missions").run
	if run and not (run.def.get("both", false) and run.partner(id)):
		return "mission"
	if run and run.asks_for(id):  # (each at their own end of it: a chase is what it may be for)
		return "air" if _off_the_ground() else ""
	if run and not _beside(id):
		return "part"
	if world.wanted.stars > 0 or not _system("hunters").hunts.is_empty():
		return "chase"
	if not _beside(id) and _fighting():
		return "fight"
	if _system("transit").riding:
		return "busy"
	match String(_system("saving").trouble()):
		"air", "water": return "air"
		"busy": return "" if _system("lead_ride").on() else "busy"
	return ""


func _off_the_ground() -> bool:
	var player: Node3D = world.player
	return player.thrown or _system("parachute").state != &"" or (player.vehicle != null and player.vehicle.def.get("air", false) and not player.vehicle.on_ground)


func _fighting() -> bool:
	var them: Array = get_tree().get_nodes_in_group("fair_game")
	them += Nearby.around(&"npc", _you(), FIGHT_NEAR)
	for one: Variant in them:
		if is_instance_valid(one) and one.is_inside_tree() and Places.flat(one.global_position, _you()) < FIGHT_NEAR \
				and ((one.get("order") == "fight" and one.get("_target") == world.player) or (one.get("state") == "fight" and one.get("_foe") == world.player)):
			return true
	return false


## Are they right here, so that no camera has to go anywhere?
func _beside(id: String) -> bool:
	var run: Node = _system("missions").run
	if _system("lead_ride").on():
		return true
	if run and run.partner(id):
		var them: Node3D = run.person(run.partner(id))
		return world.player.vehicle == them.vehicle and Places.flat(them.global_position, _you()) < BESIDE or them.order == "follow" and not run.asks_for(id)
	var node := body_of(id)
	return node != null and not node.down() and Places.flat(node.global_position, _you()) < BESIDE


## You are somebody else: the other one, or `id`. False, and why, if that cannot be now.
func switch(id := "") -> bool:
	if id == "":
		id = other()
	if id == "" or flight.on:
		return false
	var no := why_not(id)
	if no != "":
		GameState.notify(Content.t("switch_" + no, [name_of(id)]))
		return false
	if world.phone.visible:
		world.phone.toggle()
	_system("skills").slow(false)
	world.wanted.before_hand_over()
	if _beside(id):
		_change_places(id)
	elif _system("missions").run:
		_go_over_in(_system("missions").run, id)
	else:
		_go_over_to(id)
	return true


## Across the city: a stand-in for you here, the camera up and over, and down behind them.
func _go_over_to(id: String) -> void:
	var player: Node3D = world.player
	var was := GameState.who
	var company := _system("company")
	if company.who == id and is_instance_valid(company.friend):
		left_at(id, company.friend.global_transform)  # (waiting somewhere, a long way behind)
	var here := whereabouts(id)
	_at[id] = here
	var state: Dictionary = others[id]
	company.let_be()
	var packed := _packed()
	var spot := Transform3D(Basis(Vector3.UP, player.facing()), player.global_position)
	var car: Node3D = player.vehicle
	flight.start(here["at"].origin)
	if car:
		player.exit_vehicle()
	player.visible = false
	others[was] = packed
	if car and not car._model.seats.is_empty():
		_sit(was, car)
	else:
		var stands := body_for(was)
		world.npc_root.add_child(stands)
		stands.place(spot)
		_stand_in(was, stands, null)
	var steps: Array[Callable] = [func() -> void: put_away_body(id)]
	steps.append_array(_taking_up(id, state))
	steps.append(func() -> void: _arrive(id, here))
	flight.at_the_top = steps
	card.get_ready(id, _doing(here))
	flight.landed = func() -> void:
		if player.vehicle:
			player.body().drive(player.vehicle)
		else:
			player.body().set_pose("stand")
		card.show_who(id, _doing(here))
		_tick = 0.0


## Across to the other end of a job for two (core/mission_run.gd): where each of you stands or
## sits is the job's. Whoever the police are after stays who they are after, and shakes them
## off by themselves while you are away.
func _go_over_in(run: Node, id: String) -> void:
	var player: Node3D = world.player
	var was := GameState.who
	var part: String = run.partner(id)
	var node: Node3D = run.person(part)
	var wheel: Node3D = node.driving()
	var theirs := wheel.global_transform if wheel else Transform3D(Basis(Vector3.UP, node.rotation.y), node.global_position)
	var state: Dictionary = others[id]
	state["stats"]["health"] = node.health
	var yours := Transform3D(Basis(Vector3.UP, player.facing()), player.global_position)
	var car: Node3D = player.vehicle
	var swims: bool = player.swimming
	var packed := _packed()
	if world.wanted.stars > 0:
		packed["low"] = Wanted.LOSE_SECONDS[world.wanted.stars] * LOW_FOR
	flight.start(theirs.origin)
	if car:
		player.exit_vehicle()
	player.visible = false
	others[was] = packed
	var stands := body_for(was)
	if swims:
		stands.idle_pose = "swim"
	world.npc_root.add_child(stands)
	stands.place(yours)
	if car:
		stands.ride(car, true)
	run.recast(part, stands)
	run.wait_here()
	var steps: Array[Callable] = [node.queue_free]
	steps.append_array(_taking_up(id, state))
	steps.append(func() -> void: _arrive_in(theirs, wheel))
	flight.at_the_top = steps
	card.get_ready(id, "")
	flight.landed = func() -> void:
		if player.vehicle:
			player.body().drive(player.vehicle)
		card.show_who(id, "")


func _arrive_in(at: Transform3D, wheel: Node3D) -> void:
	_put_down(at)
	world.player.visible = true
	if is_instance_valid(wheel) and wheel.driver == null and not wheel.wrecked:
		world.player.enter_vehicle(wheel)
		world.camera_rig.yaw = wheel.global_rotation.y
	world.camera_rig.pitch = -0.28
	world.camera_rig.snap_to_target()


## What the police want of whoever you are not is forgotten: the job goes back to before it.
func forgive() -> void:
	for id: String in others:
		others[id].erase("wanted")
		others[id].erase("low")


func _doing(here: Dictionary) -> String:
	return Content.words(here["entry"]["does"]) if here["entry"] else ""


## Put down where they are, in the car they were in or with what they were at in hand.
func _arrive(id: String, here: Dictionary) -> void:
	var player: Node3D = world.player
	var at: Transform3D = here["at"]
	player.get_up()
	player.velocity = Vector3.ZERO
	player.global_position = _room_at(at.origin) + Vector3.UP * 0.05
	player.set_facing(at.basis.get_euler().y)
	player.visible = true
	var car: Node3D = null
	if here["kind"] == "drives":
		car = car_of(id)
		var kerb := Places.at_the_kerb(world, at.origin)
		put_car(car, kerb if Places.known(kerb) else at)
		_put_at.erase(id)
	elif String(here.get("in", "")) != "":
		car = world._find_by_key(here["in"])
	if car and car.driver == null and not car.wrecked:
		player.enter_vehicle(car)
	elif here["entry"]:
		player.body().set_pose(here["entry"].get("pose", "stand"))
		player.body().settle()
	world.camera_rig.yaw = car.global_rotation.y if player.vehicle else _clear_view(player.facing())
	world.camera_rig.pitch = -0.28
	world.camera_rig.snap_to_target()


## Side by side: each where the other was, or in the other's seat, and a short glance across.
## (Of two who are not out together, whoever was driving stays in the car.)
func _change_places(id: String) -> void:
	var player: Node3D = world.player
	var was := GameState.who
	var company := _system("company")
	var ride := _system("lead_ride")
	var run: Node = _system("missions").run
	var state: Dictionary = others[id]
	flight.glance()
	if ride.on():
		ride.stop(true)
	var part: String = run.partner(id) if run else ""
	var node: Node3D = run.person(part) if part != "" else body_of(id)
	var order: String = node.order
	var theirs := Transform3D(Basis(Vector3.UP, node.rotation.y), node.global_position)
	var yours := Transform3D(Basis(Vector3.UP, player.facing()), player.global_position)
	var car: Node3D = player.vehicle
	if not Around.open_sky(world, theirs.origin) and not Around.open_way(world, yours.origin, theirs.origin):
		theirs.origin = yours.origin + yours.basis.x * 1.3  # (they had come through a wall to you, as they do)
	var along: bool = company.who == id or part != ""
	state["stats"]["health"] = node.health
	others[was] = _packed()
	if company.who == id:
		company.who = ""
		company.friend = null
	_bodies.erase(id)
	node.ready_to_talk = false
	if node.get_parent():
		node.get_parent().remove_child(node)
	node.queue_free()
	if car and not along:
		player.exit_vehicle()
	_take_up(id, state)
	if car and not along and not car._model.seats.is_empty():
		_put_down(theirs)
		_sit(was, car)
		card.show_who(id, "")
		_tick = 0.0
		return
	var stands := body_for(was)
	world.npc_root.add_child(stands)
	if player.vehicle == null:
		_put_down(theirs)
		stands.place(yours)
	else:
		stands.place(theirs)
	if part != "":
		run.recast(part, stands)
	elif along:
		company.take(was, stands)
	else:
		_stand_in(was, stands, null)
		left_at(was, stands.global_transform)
	if along:
		if order == "stand":
			stands.stand()
		else:
			stands.follow(player)
			if player.vehicle:
				stands.ride(player.vehicle)
	card.show_who(id, "")
	_tick = 0.0


## You on your feet at a place near by, with the camera behind you.
func _put_down(at: Transform3D) -> void:
	var player: Node3D = world.player
	player.get_up()
	player.velocity = Vector3.ZERO
	player.global_position = _room_at(at.origin) + Vector3.UP * 0.05
	player.set_facing(at.basis.get_euler().y)
	world.camera_rig.yaw = _clear_view(player.facing())
	world.camera_rig.snap_to_target()


## Which way the camera looks at you there: from behind, or as near to that as it stands
## with nothing between the two of you (a wall, a car at the kerb).
func _clear_view(behind: float) -> float:
	var head := (world.player as Node3D).global_position + Vector3.UP * 1.3
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	for k in 9:
		var yaw := behind + ceilf(k * 0.5) * 0.65 * (1.0 if k % 2 == 0 else -1.0)
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(head, head + Vector3(0, 1.0, 5.0).rotated(Vector3.UP, yaw), 1 | 4)).is_empty():
			return yaw
	return behind


## As near to a place as there is room for you. (Whoever is walked about by core/person.gd
## has no body to bump into things with, and may lean in a wall where you would be stuck.)
func _room_at(at: Vector3) -> Vector3:
	var query := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = 0.32
	body.height = 1.4
	query.shape = body
	query.collision_mask = 1 | 4
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	for k in 25:
		var spot := at + Vector3.RIGHT.rotated(Vector3.UP, k * 2.4) * 0.55 * sqrt(k)
		query.transform = Transform3D(Basis.IDENTITY, spot + Vector3.UP * 1.05)
		if space.intersect_shape(query, 1).is_empty():
			return spot
	return at


## You are the one a mission has you be, at once and without a flight (a checkpoint, a test).
func be(id: String) -> void:
	if id == GameState.who or not others.has(id):
		return
	flight.do_the_rest()
	flight.stop()
	if id == GameState.who:
		return
	if world.player.vehicle:
		world.player.exit_vehicle()
	put_away_body(id)
	var was := GameState.who
	var state: Dictionary = others[id]
	others[was] = _packed()
	others[was].erase("player")  # (they go on with their day: they were never here)
	_take_up(id, state)


# --- Keys ---------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("switch"):
		switch()
	elif event is InputEventJoypadButton and event.is_action("ability"):
		_button_held = 0.0 if event.pressed and other() != "" else -1.0


## On a pad every button is taken: the one for the slow seconds, held, is this. What the press
## began is taken back.
func _hold_the_button(delta: float) -> void:
	if _button_held < 0.0:
		return
	_button_held += delta / maxf(Engine.time_scale, 0.05)
	if _button_held > HELD:
		_button_held = -1.0
		_system("skills").slow(false)
		switch()


# --- Kept ---------------------------------------------------------------------------------------

func may_save() -> bool:
	return not flight.on


func save() -> Dictionary:
	var company := _system("company")
	if company.who != "" and is_instance_valid(company.friend):
		left_at(company.who, company.friend.global_transform)
	var kept := {}
	for id: String in others:
		if others[id].has("left") or others[id].has("wanted"):
			kept[id] = others[id].duplicate(true)
	return {} if kept.is_empty() and GameState.who == first() else {"who": GameState.who, "others": kept}


## Who you are in a game that is loaded or begun, before anything of theirs is put back
## (main.gd `apply`: what is yours is where a save has always had it).
func begin(kept: Dictionary) -> void:
	if world.player.away and flight.on:
		flight.stop()
	for id: String in _bodies.keys():
		var node: Variant = _bodies[id]["node"]
		if is_instance_valid(node):
			node.queue_free()
	_bodies.clear()
	for one: Variant in _leaving:
		if is_instance_valid(one):
			one.queue_free()
	_leaving.clear()
	_seated.clear()
	_hidden.clear()
	_at.clear()
	_spoke.clear()
	_routes.clear()
	others.clear()
	var who := str(kept.get("who", ""))
	GameState.who = who if is_one(who) else first()
	if GameState.who == "":
		return
	var theirs: Dictionary = kept.get("others", {}) if kept.get("others") is Dictionary else {}
	for id: String in all():
		if id != GameState.who:
			var state: Variant = SaveFile.fitting(theirs.get(id, {}), SHAPE)
			others[id] = beginning(id).merged(state if state != null else {}, true)
	_be(GameState.who)
	for id: String in others:
		Humanoid.make_ready(defs()[id].get("build", {}), _dress_of(id))
	changed.emit()


## (By its name in the tree only while they are being started: another node may have it.)
func _system(name_: String) -> Node:
	return world.systems[name_] if world.systems.has(name_) else world.get_node(name_.to_pascal_case())


func _you() -> Vector3:
	return world.wanted.player_position()


static func _vec(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]
