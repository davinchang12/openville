extends Node
## One go at a mission: its steps (core/mission_steps.gd), the people, cars and things it
## brought into the world, what has been said, and what you have done so far that a medal
## counts. It ends when the last step is done or when something went wrong (`trouble`).
##
## At a step marked "checkpoint" it keeps what everything was like (`kept`). Trying again
## and loading a saved game are the same thing: everything it brought is put away and
## brought back as it was at the last checkpoint, and you with it.

const Objective := preload("res://core/objective.gd")
const Steps := preload("res://core/mission_steps.gd")
const Places := preload("res://core/places.gd")
const CastMember := preload("res://core/cast_member.gd")
const Watchman := preload("res://core/watchman.gd")
const Pilot := preload("res://core/mission_pilot.gd")
const Diving := preload("res://core/diving.gd")
const MissionCar := preload("res://core/mission_car.gd")
const MissionThing := preload("res://core/mission_thing.gd")
const MissionMarker := preload("res://core/mission_marker.gd")
const ScenePlayer := preload("res://core/scene_player.gd")

## Over: "" for done, or what went wrong.
signal ended(why: String)
signal said(speaker: String, text: String)
signal checkpoint

## How long a line stays (s): a little for being there, and so much for each letter.
const LINE := Vector2(1.4, 0.052)
## Someone who is to stay with you, left this far behind (m) for this long (s), is lost.
const LEFT_BEHIND := Vector2(90.0, 10.0)
## Whoever minds a place shows on the screen from here on (how sure they are of you).
const WORRYING := 0.08

var world: Node
var missions: Node
var def: Dictionary = {}
var objective := Objective.new()
## What came true on the way: name -> value. They become the player's when it is done.
var facts := {}
var kept := {}
## Seconds left to be somewhere (below 0: no hurry).
var time_left := -1.0
## What a medal counts.
var tally := {"seconds": 0.0, "hurt": 0.0, "bumps": 0.0, "wanted": false}
var haul := 0
## Who or what it went wrong with, for the words on the card.
var with_whom := ""
## What to do now, in the player's language.
var task := ""

var _cast := {}
var _cars := {}
var _things := {}
var _taken := {}
var _opened: Array = []  # the doors of the city's rooms it has opened, "bank.vault"
var _passes: Array = []  # the yards it has got you into (core/zones.gd)
## The weather it has called for ("": none), and what was called for before it came.
var _sky := ""
var _sky_was := ""
var _lines: Array = []
var _line_left := 0.0
var _taken_out := ""
var _behind := 0.0
var _car_was := 100.0
var _car_seen: Node3D
var _scene: Node
var _marker: Node3D
var _marker_check := 0.0


func setup(p_missions: Node, p_def: Dictionary) -> void:
	missions = p_missions
	world = missions.world
	def = p_def
	name = "Mission"


func _ready() -> void:
	_marker = MissionMarker.new()
	_marker.visible = false
	add_child(_marker)
	objective.ended.connect(_over)
	GameState.taken_out.connect(func(how: String) -> void: _taken_out = how)
	GameState.health_changed.connect(func(amount: float) -> void: tally["hurt"] += maxf(0.0, -amount))


# --- Beginning, going back, ending ------------------------------------------------------

func begin() -> void:
	for name_: String in def.get("cars", {}):
		if not def["cars"][name_].get("later", false):
			_bring_car(name_)
	for name_: String in def.get("cast", {}):
		if not def["cast"][name_].get("later", false):
			_bring_person(name_)
	_from_step(0)


## Again from the last checkpoint (or from one that was saved).
func go_back(to := {}) -> void:
	if not to.is_empty():
		kept = to
	if world.player.vehicle:
		world.player.exit_vehicle()
	put_away()
	world.systems["leads"].be(String(kept.get("as", missions.lead_of(def))))
	_taken_out = ""
	_behind = 0.0
	time_left = -1.0
	facts = (kept["facts"] as Dictionary).duplicate()
	haul = int(kept.get("haul", 0))
	for what: String in tally:
		tally[what] = kept["tally"][what]
	for name_: String in kept["cars"]:
		_bring_car(name_, kept["cars"][name_])
	for name_: String in kept["cast"]:
		_bring_person(name_, kept["cast"][name_])
	for name_: String in kept["taken"]:
		_taken[name_] = true
	for door: String in kept["opened"]:
		_open_door(door)
	for yard: String in kept.get("passes", []):
		_let_in(yard)
	_call_for(String(kept.get("sky", "")))
	if GameState.carrying != "":
		GameState.put_down()
	if String(kept["hand"]) != "":
		GameState.carry(String(kept["hand"]))
	world.wanted.clear()
	if def.get("both", false):
		world.systems["leads"].forgive()
	_put_player(kept["you"])
	_from_step(int(kept["step"]))


func _from_step(index: int) -> void:
	objective.start(def["steps"].map(func(step: Dictionary) -> Objective.Step: return Steps.make(self, step)), index)


func _put_player(at: Dictionary) -> void:
	var player: Node3D = world.player
	if player.vehicle:
		player.exit_vehicle()
	player.get_up()
	player.velocity = Vector3.ZERO
	var spot := Content.vec3(at["pos"])
	if world.terrain:
		world.terrain.build_near_now(spot)
	player.global_position = spot + Vector3.UP * 0.1
	player.set_facing(float(at["yaw"]))
	if String(at.get("car", "")) != "" and car(at["car"]):
		player.enter_vehicle(car(at["car"]))
	world.camera_rig.yaw = float(at["yaw"])
	world.camera_rig.snap_to_target()
	if GameState.health < 50.0:
		GameState.heal(50.0)


## What everything is like now.
func _keep() -> void:
	var player: Node3D = world.player
	var in_car := ""
	for name_: String in _cars:
		if player.vehicle != null and player.vehicle == _cars[name_]:
			in_car = name_
	kept = {
		"step": objective.at, "as": GameState.who, "facts": facts.duplicate(), "haul": haul, "tally": tally.duplicate(), "hand": GameState.carrying if not GameState.carrying_job else "",
		"you": {"pos": _vec(you() + (Vector3.ZERO if in_car != "" or player.vehicle == null else player.vehicle.global_basis.x * 1.6)), "yaw": player.vehicle.rotation.y if player.vehicle else player.facing(), "car": in_car},
		"cast": {}, "cars": {}, "taken": _taken.keys(), "opened": _opened.duplicate(), "passes": _passes.duplicate(), "sky": _sky,
	}
	for name_: String in _cast:
		var one: Variant = _cast[name_]
		if is_instance_valid(one):
			kept["cast"][name_] = {"pos": _vec(one.global_position), "yaw": snappedf(one.rotation.y, 0.01), "down": one.down(), "along": one.order == "follow", "health": one.health, "pose": one.idle_pose, "wheel": _name_of_car(one.driving())}
	for name_: String in _cars:
		var one: Variant = _cars[name_]
		if is_instance_valid(one):
			kept["cars"][name_] = {"pos": _vec(one.global_position), "yaw": snappedf(one.rotation.y, 0.01), "health": one.health if one.get("health") != null else 100.0, "vehicle": one.vehicle_id, "paint": one.paint}
	checkpoint.emit()


func _name_of_car(one: Node3D) -> String:
	for name_: String in _cars:
		if one and _cars[name_] == one:
			return name_
	return ""


static func _vec(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


func _over(why: String) -> void:
	_lines.clear()
	time_left = -1.0
	_marker.show_at(Vector3.INF, 1.0)
	ended.emit(why)


## Takes everything it brought out of the world. (A car you sit in is left to you.)
func put_away() -> void:
	objective.stop()
	stop_playing()
	stop_asking()
	hold_phone(false)
	_lines.clear()
	for one: Variant in _cast.values() + _things.values():
		if is_instance_valid(one):
			one.queue_free()
	for one: Variant in _cars.values():
		if not is_instance_valid(one):
			continue
		if one == world.player.vehicle:
			one.key = "taken:mission-%d" % one.get_instance_id()
			continue
		if one.get_parent():
			one.get_parent().remove_child(one)
		one.queue_free()
	_cast.clear()
	_cars.clear()
	_things.clear()
	_taken.clear()
	for door: String in _opened:
		var hall := Places.hall(world, door.get_slice(".", 0))
		if hall:
			hall.shut(door.get_slice(".", 1))
	_opened.clear()
	for yard: String in _passes:
		world.systems["zones"].let_in(yard, false)
	_passes.clear()
	if _sky != "":
		world.weather.forced = _sky_was
		_sky = ""


# --- What it brings into the world ------------------------------------------------------

func person(name_: String) -> Node3D:
	return _cast[name_] if _cast.has(name_) and is_instance_valid(_cast[name_]) else null


## The part of the other one you can be, if they are here and it is `id`: "" if not.
func partner(id: String) -> String:
	for name_: String in _cast:
		if person(name_) and person(name_).person_id == id and world.systems["leads"].is_one(id):
			return "" if person(name_).down() or person(name_).foe else name_
	return ""


func has_part(id: String) -> bool:
	return _cast.keys().any(func(name_: String) -> bool: return person(name_) != null and person(name_).person_id == id)


## It is over: they are still there, beside you, and go on with their day from here.
func let_the_other_be() -> void:
	for name_: String in _cast.keys():
		var one := person(name_)
		if one and world.systems["leads"].is_one(one.person_id) and not one.down():
			_cast.erase(name_)
			world.systems["leads"].take_body(one.person_id, one)


## Does it wait for you to be that one now, wherever they are (step "change")?
func asks_for(id: String) -> bool:
	var step := objective.current()
	return step is Steps.Change and step.whom() == id


## Which key it is, for whoever has not changed over before.
func show_the_key(id: String) -> void:
	if GameState.who != id and not missions.quick:
		GameState.notify(Content.t("mission_change", [Content.display_name(Content.people[id]).get_slice(" ", 0)]))


## You have changed places with them: this is who has the part from now on.
func recast(name_: String, one: Node3D) -> void:
	_cast[name_] = one


## You are off to the other end of the job: whoever came along with you waits where they are.
func wait_here() -> void:
	for name_: String in _cast:
		if person(name_) and not person(name_).riding() and person(name_).order == "follow":
			person(name_).stand()


func car(name_: String) -> Node3D:
	return _cars[name_] if _cars.has(name_) and is_instance_valid(_cars[name_]) else null


func thing(name_: String) -> Node3D:
	return _things[name_] if _things.has(name_) and is_instance_valid(_things[name_]) else null


func place(where: Dictionary) -> Transform3D:
	return Places.find(world, where, self)


## was: as it was at the checkpoint, {} for new.
func _bring_person(name_: String, was := {}) -> void:
	var part: Dictionary = def["cast"][name_]
	var who: String = part["who"]
	if who.begins_with("="):
		who = String(fact(who.trim_prefix("=")))
	if not Content.people.has(who):
		return  # (nobody was chosen for it)
	var one: Node3D
	if world.systems["leads"].is_one(who):
		if who == GameState.who:
			who = missions.lead_of(def)  # (you are the other one now, and they are with you)
		world.systems["leads"].put_away_body(who)
		one = world.systems["leads"].body_for(who)
	else:
		one = Watchman.new() if part.has("watch") else CastMember.new()
		one.cast_as(who, Content.people[who], part.get("look", {}))
	one.foe = part.get("side", "friend") == "foe"
	if one.foe:
		one.add_to_group("fair_game")  # (hurting them is no crime: they started it)
	one.weapon = part.get("gun", one.weapon)
	one.health = float(part.get("health", 100.0))
	one.gives_up_at = float(part.get("gives_up_at", -1.0))
	one.idle_pose = was.get("pose", part.get("pose", "stand"))
	one.goes_along_by = world.systems["transit"]
	world.npc_root.add_child(one)
	_cast[name_] = one
	if one is Watchman:
		one.place(place(part["at"]))
		one.keep_watch(place(part["watch"]) if part["watch"] is Dictionary else Places.NOWHERE)
	if was.is_empty():
		if car(part.get("wheel", "")):
			one.ride(car(part["wheel"]), true)
			return
		one.place(place(part["at"]))
		if part.get("along", false):
			one.follow(world.player)
		return
	one.place(Transform3D(Basis(Vector3.UP, float(was["yaw"])), Content.vec3(was["pos"])))
	one.health = float(was["health"])
	if was["down"]:
		one._go_down()
	elif was["along"]:
		one.follow(world.player)
	elif car(was.get("wheel", "")):
		one.ride(car(was["wheel"]), true)


func _bring_car(name_: String, was := {}) -> void:
	var part: Dictionary = def.get("cars", {}).get(name_, {})
	var id := String(was.get("vehicle", part.get("vehicle", "")))
	var at := place(part["at"]) if was.is_empty() else Transform3D(Basis(Vector3.UP, float(was["yaw"])), Content.vec3(was["pos"]))
	if not Places.known(at):
		return
	if part.get("driven", false):
		_cars[name_] = MissionCar.on_the_road(world, id, at.origin, float(part.get("pace", 9.0)), part.get("paint", ""))
		return
	if world.terrain:
		world.terrain.build_near_now(at.origin)
	# (A game that is loaded has parked it there too, before the mission brings back its own.)
	var there := _standing_there(id, at.origin)
	if there:
		adopt(name_, there)
		if not was.is_empty():
			there.set_condition(maxf(float(was.get("health", 100.0)), 20.0))
		return
	var one: Node3D = world.spawn_vehicle(id, at.origin + Vector3.UP * 0.25, at.basis.get_euler().y, "mission:" + name_, String(was.get("paint", part.get("paint", ""))))
	one.set_condition(maxf(float(was.get("health", part.get("health", 100.0))), 20.0))
	_cars[name_] = one


## An aircraft of that make that stands in that very place already (two would not go into one
## hangar): then it is that one the mission means.
func _standing_there(id: String, at: Vector3) -> Node3D:
	for one: Node in world.dynamic_root.get_children() if Content.vehicles[id].get("air", false) else []:
		if one.get("vehicle_id") == id and one.driver == null and not one.wrecked and one.global_position.distance_to(at) < 4.0:
			return one
	return null


## A car you came by yourself has a part in it from here on.
func adopt(name_: String, one: Node3D) -> void:
	one.key = "mission:" + name_
	_cars[name_] = one


## What a "take" step takes: in the pocket, or an item for the hands ("item").
func put_thing(step: Dictionary) -> void:
	var name_: String = step["thing"]
	if thing(name_) or _taken.has(name_):
		return
	var at := place(step["at"])
	if not Places.known(at):
		return
	var one: Node3D = MissionThing.new()
	var item: Dictionary = Content.items.get(step.get("item", ""), {})
	one.setup(item.get("model", step.get("model", {})), at)
	one.when = func() -> bool: return item.is_empty() or GameState.carrying == ""
	one.used.connect(func() -> void:
		if item.is_empty() or GameState.carry(String(step["item"])):
			_taken[name_] = true
			_things.erase(name_)
			one.queue_free()
			if step.has("crime"):
				GameState.report_crime(step["crime"], one.global_position, world.player)
			Audio.play_ui("sounds/pick_up.wav", -8.0))
	world.add_child(one)
	_things[name_] = one


## A door of one of the city's rooms: "bank.front", "bank.vault". It is shut again when the
## mission is over.
func _open_door(which: String) -> void:
	var hall := Places.hall(world, which.get_slice(".", 0))
	if hall and not _opened.has(which):
		_opened.append(which)
		hall.open(which.get_slice(".", 1))


## Into one of the yards nobody may be in (core/zones.gd), until the mission is over.
func _let_in(yard: String) -> void:
	if not _passes.has(yard):
		_passes.append(yard)
		world.systems["zones"].let_in(yard)


## A weather for as long as it goes on ("": leave it to itself).
func _call_for(sky: String) -> void:
	if sky == "":
		return
	if _sky == "":
		_sky_was = world.weather.forced
	_sky = sky
	world.weather.forced = sky


## What someone lends you for it, and lets you keep: "tank", full.
func _lend(what: String) -> void:
	if what == "tank":
		world.systems["salvage"].has_tank = true
		world.systems["diving"].tank = Diving.TANK


func has_thing(name_: String) -> bool:
	return _taken.has(name_)


## A thing of this kind you had in your hands and put down.
func lying(item_id: String) -> Node3D:
	if GameState.carrying == item_id:
		return null
	for one in world.dynamic_root.get_children():
		if one.is_in_group("world_item") and one.item_id == item_id and String(one.key).begins_with("dyn:"):
			return one
	return null


# --- What the steps ask of it -----------------------------------------------------------

func you() -> Vector3:
	var player: Node3D = world.player
	return player.vehicle.global_position if player.vehicle else player.global_position


func your_car() -> Node3D:
	return world.player.vehicle


func wanted_now() -> bool:
	return world.wanted.stars > 0


## The nearest stop of a train ("on") or of the bus line that calls at the one called `to`.
func stop_nearest(on: String, to: String) -> Vector3:
	var best := Vector3.INF
	var names: Array = []
	if on == "train":
		names = world.systems["railway"].line.stations.map(func(one: Dictionary) -> String: return one["name"])
	else:
		var buses: Node = world.systems["buses"]
		var line: RefCounted = null
		for stop in buses._stops.size():
			if Places.english_of(buses, stop) == to:
				line = buses._stops[stop][0]
		for stop in buses._stops.size():
			if buses._stops[stop][0] == line:
				names.append(Places.english_of(buses, stop))
	for name_: String in names:
		var at := place({"station" if on == "train" else "stop": name_}).origin
		if name_ != to and at != Vector3.INF and (best == Vector3.INF or Places.flat(at, you()) < Places.flat(best, you())):
			best = at
	return best


## Metres to a place by the way there.
func metres_to(at: Vector3) -> float:
	var line: PackedVector3Array = world.lanes.route(world.lanes.nearest_lane(you()), you(), at)
	var metres := 0.0
	for k in range(1, line.size()):
		metres += line[k - 1].distance_to(line[k])
	return maxf(metres, Places.flat(you(), at))


func fact(name_: String) -> Variant:
	return facts.get(name_, missions.facts.get(name_, false))


## Is what an "if" says so: "name", "!name", "name=value", or all of a list of them.
func is_so(what: Variant) -> bool:
	return missions.holds(what, fact)


## How long something takes someone of the crew who is good at it, as a share.
func by_skill(what: String) -> float:
	return missions.by_skill(String(fact(what))) if what != "" else 1.0


func all_beaten(names: Array) -> bool:
	return names.all(func(name_: String) -> bool: return person(name_) == null or person(name_).down() or person(name_).gave_up)


func bagged(amount: int) -> void:
	haul += amount
	Audio.play_ui("sounds/cash.wav", -4.0)
	GameState.notify(Content.t("haul", [GameState.format_money(haul)]))


## What a step brings with it, as its turn comes.
func come_to(step: Dictionary) -> void:
	for name_: String in step.get("enter", []):
		if def.get("cars", {}).has(name_):
			_bring_car(name_)
		elif person(name_) == null:
			_bring_person(name_)
	for name_: String in step.get("leave", []):
		var one: Node3D = person(name_) if person(name_) else car(name_)
		if one:
			_cast.erase(name_)
			_cars.erase(name_)
			if one == world.player.vehicle:
				world.player.exit_vehicle()
			one.queue_free()
	for name_: String in step.get("orders", {}):
		_order(name_, step["orders"][name_])
	for name_: String in step.get("with", []):
		if person(name_):
			person(name_).follow(world.player)
	_call_for(String(step.get("weather", "")))
	for yard: String in step.get("let_in", []):
		_let_in(yard)
	for what: String in step.get("gives", []):
		_lend(what)
	if step.has("time"):
		let_time_pass(float(step["time"]))
	if step.has("limit"):
		time_left = float(step["limit"])
	task = Content.words(step.get("task", {}))
	if step.has("say"):
		speak(step["say"])
	if step.has("open"):
		_open_door(step["open"])
	if step.has("alarm"):
		world.wanted.alarmed(step["alarm"], you())
	if step.get("checkpoint", false) or kept.is_empty():
		_keep()
	missions.changed.emit()


## "stand", "follow", "fight", "run", "home" (they walk off and are gone), or a place to
## walk to.
func _order(name_: String, what: Variant) -> void:
	var one: Node3D = person(name_)
	if one == null:
		if car(name_) and what is Dictionary:
			car(name_).drive_to(place(what).origin)
		return
	if what is Dictionary:
		one.walk_to(place(what).origin)
		return
	match String(what):
		"stand": one.stand()
		"follow": one.follow(world.player)
		"fight": one.fight(world.player)
		"run": one.run_from(you())


## What a choice comes to.
func settle(what: Dictionary) -> void:
	facts.merge(what.get("set", {}), true)
	if what.has("pay"):
		GameState.earn(int(what["pay"]))


# --- What can go wrong ------------------------------------------------------------------

## Why this step (and the mission with it) is off, or "".
func trouble(step: Dictionary, delta: float) -> String:
	if _taken_out != "":
		return _taken_out
	var fails: Dictionary = step.get("fails", {})
	for name_: String in fails.get("down", []) + step.get("with", []) + ([step["who"]] if step.get("who") is String and step["do"] != "photograph" and not step.get("by_phone", false) else []):
		if not _cast.has(name_) and _part_of_nobody(name_):
			continue
		if person(name_) == null or person(name_).down():
			with_whom = person(name_).name_text if person(name_) else _name_of(name_)
			return "down"
	for name_: String in fails.get("wrecked", []):
		if car(name_) == null or car(name_).get("wrecked") or car(name_).get("sunk"):
			return "wrecked"
	if fails.get("police", false) and wanted_now():
		return "police"
	if fails.get("calm", false) and not wanted_now():
		return "calm"
	if fails.get("seen", false) and _most_sure() >= 1.0:
		return "seen"
	if time_left >= 0.0:
		time_left -= delta
		if time_left <= 0.0:
			return "late"
	var too_far := false
	for name_: String in step.get("with", []):
		too_far = too_far or (person(name_) and Places.flat(person(name_).global_position, you()) > LEFT_BEHIND.x)
	_behind = _behind + delta if too_far else 0.0
	return "left_behind" if _behind > LEFT_BEHIND.y else ""


## How sure the surest of those who mind the place is that you are there (0 to 1).
func _most_sure() -> float:
	var most := 0.0
	for name_: String in _cast:
		var one := person(name_)
		if one is Watchman and not one.down():
			most = maxf(most, one.sure)
	return most


## Is what the bar on the screen shows somebody about to see you?
func worried() -> bool:
	return objective.running() and objective.current().def.get("fails", {}).get("seen", false) and _most_sure() > WORRYING


## A part for whoever was chosen, and nobody was.
func _part_of_nobody(name_: String) -> bool:
	var who := String(def["cast"][name_]["who"])
	return who.begins_with("=") and not Content.people.has(String(fact(who.trim_prefix("="))))


func _name_of(name_: String) -> String:
	return Content.display_name(Content.people.get(def["cast"].get(name_, {}).get("who", ""), {}))


# --- What is said -----------------------------------------------------------------------

## lines: [{"teo": {"en": ..., "id": ...}}, ...], one speaker each: someone of the cast,
## "you", or anybody in people/ by their id. A line with an "if" is said only when that is so.
func speak(lines: Array) -> void:
	_lines.append_array(lines.filter(func(line: Dictionary) -> bool: return is_so(line.get("if", []))))
	if _line_left <= 0.0:
		_next_line()


func speaking() -> bool:
	return _line_left > 0.0 or not _lines.is_empty()


## On to the next line (you have read this one).
func hurry_line() -> void:
	_line_left = minf(_line_left, 0.05)


func _next_line() -> void:
	if _lines.is_empty():
		return
	var line: Dictionary = _lines.pop_front()
	var who: String = line.keys().filter(func(key: String) -> bool: return key != "if")[0]
	var text := Content.words(line[who])
	_line_left = 0.02 if missions.quick else LINE.x + text.length() * LINE.y
	var speaker := name_of(who)
	GameState.say(speaker, text)
	_see_them_say(who, text)
	said.emit(speaker, text)


## Whoever of those who are there has the line speaks it, and the others look at them.
func _see_them_say(who: String, text: String) -> void:
	var speaker: Node3D = world.player if who == "you" else person(who)
	if GameState.who != missions.lead_of(def) and (who == "you" or def.get("cast", {}).get(who, {}).get("who", "") == GameState.who):
		# (You have changed over: the one whose story it is stands where the other one was.)
		speaker = world.player if who != "you" else person(partner(missions.lead_of(def)))
	if speaker == null or missions.quick:
		return
	var there: Array[Node3D] = [world.player]
	for name_: String in _cast:
		if person(name_):
			there.append(person(name_))
	for one in there:
		var body: Node3D = one.body() if one == world.player else one._body
		if one != speaker:
			body.watch(speaker, _line_left + 1.0)
			continue
		var near := there.filter(func(other: Node3D) -> bool: return other != speaker and other.global_position.distance_to(speaker.global_position) < 6.0)
		body.speak(_line_left, near[0] if not near.is_empty() else null, text)


func name_of(who: String) -> String:
	var leads: Node = world.systems["leads"]
	if who == "you":  # (whose story it is, whichever of the two you are just now)
		return leads.name_of(missions.lead_of(def)) if leads.is_one(missions.lead_of(def)) else Content.t("you_name")
	if leads.is_one(String(def.get("cast", {}).get(who, {}).get("who", ""))):
		return _name_of(who)
	if person(who):
		return person(who).name_text
	if def.get("cast", {}).has(who):
		return _name_of(who)
	return Content.display_name(Content.people.get(GameState.region_id + "." + who, {"name": {"en": who}}))


func hold_phone(up: bool) -> void:
	if world.player._model.phoning != up:
		world.player._model.phoning = up


# --- Scenes, choices, pictures ----------------------------------------------------------

func play(scene_name: String) -> void:
	stop_playing()
	if missions.quick:
		return
	_scene = ScenePlayer.new()
	_scene.setup(self, def["scenes"][scene_name])
	add_child(_scene)


func playing() -> bool:
	return is_instance_valid(_scene) and not _scene.over


func stop_playing() -> void:
	if is_instance_valid(_scene):
		_scene.close()
		_scene.queue_free()
	_scene = null


## The choices of a step that are there to be made now.
func options_of(step: Dictionary) -> Array:
	return step["options"].filter(func(option: Dictionary) -> bool: return is_so(option.get("if", [])))


func ask(step: Dictionary, picked: Callable) -> void:
	missions.card.ask(Content.words(step["question"]), options_of(step), picked)


func stop_asking() -> void:
	if missions.card:
		missions.card.put_away(self)


## Has a picture been taken since that has it in it?
func pictured(step: RefCounted) -> bool:
	return missions.take_picture_of(step.subject(), float(step.def.get("near", 45.0)))


## A clock that jumps to an hour: the screen goes dark for a moment and it is then.
func let_time_pass(hour: float) -> void:
	var clock: Node = world.day_night
	if fposmod(hour - clock.time_of_day, 24.0) < 0.05:
		return
	if clock.time_of_day > hour:
		clock.day += 1
	clock.set_time(hour)
	world.update_shops()
	if not missions.quick:
		missions.card.blink()


# --- Every frame ------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not objective.running() or world.systems["going_down"].on:
		return  # (you are down: what became of it is said once you are up)
	tally["seconds"] += delta
	tally["wanted"] = tally["wanted"] or wanted_now()
	_count_bumps()
	if _line_left > 0.0:
		_line_left -= delta
		if _line_left <= 0.0:
			_next_line()
	_see_planes_home()
	objective.tick(delta)
	_mark(delta)


## A plane somebody else is aboard of ("pilot") goes on without you.
func _see_planes_home() -> void:
	for name_: String in _cars:
		var one := car(name_)
		if one and def.get("cars", {}).get(name_, {}).get("pilot", false) and one.driver == null and one.pilot == null and not one.landed:
			one.pilot = Pilot.new()


## Damage done to whatever you were driving.
func _count_bumps() -> void:
	var now := your_car()
	if now == null:
		_car_seen = null
		return
	if now == _car_seen and now.health < _car_was:
		tally["bumps"] += _car_was - now.health
	_car_seen = now
	_car_was = now.health


## The ring where you are to go, for places you stand or stop in.
func _mark(delta: float) -> void:
	_marker_check -= delta
	if _marker_check > 0.0:
		return
	_marker_check = 0.2
	var step := objective.current()
	var shown := Vector3.INF
	var radius := 1.4
	if step is Steps.Go or step is Steps.Wait or step is Steps.Bring or step is Steps.Loot:
		shown = step.goal()
		if your_car():
			radius = 3.2
		if shown != Vector3.INF and Places.flat(shown, you()) < radius:
			shown = Vector3.INF
	_marker.show_at(shown, radius)


## Where to, for the way on the map (core/route.gd).
func goal() -> Vector3:
	return objective.goal()


## How far along something that takes a while is (0 to 1), or -1.
func share() -> float:
	var step := objective.current()
	if worried():
		return minf(_most_sure(), 0.99)
	return step.share() if step is Steps.Wait or step is Steps.Loot else -1.0
