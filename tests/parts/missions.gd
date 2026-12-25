extends RefCounted
## Missions from their files (docs/missions.md): a scripted player plays every one of them
## to its end, doing what each step asks for; on the way everything a step says can go wrong
## is made to go wrong, and at every checkpoint the game is saved and loaded. The player is
## put where they have to be rather than walked there: what is asked here is whether the
## steps can be done in the world as it is, not how long the way is.
##
## Here in the first three blocks. Those that need what these have not got (a station, a wreck,
## an airfield) are played in the whole of Bayport by tests/parts/story.gd, with the same hands.

const Places := preload("res://core/places.gd")
const CastMember := preload("res://core/cast_member.gd")
const Steps := preload("res://core/mission_steps.gd")
const Watchman := preload("res://core/watchman.gd")

## What a mission asks to be so before it can be played, and what is chosen in it: played
## once for each.
const WAYS := {
	"bayport.overalls": [[{"approach": "quiet"}, []]],
	"bayport.something_heavy": [[{"approach": "loud"}, []]],
	"bayport.box_212": [
		[{"approach": "quiet", "box": "bayport.kit", "wheels": "bayport.bex"}, []],
		[{"approach": "loud", "box": "bayport.owen", "wheels": "bayport.teo"}, []]],
	"bayport.high_water": [[{}, [0]], [{}, [1]]],
	"bayport.high_score": [[{"own_arcade": true}, []]],
	"bayport.spin_cycle": [[{"own_laundromat": true}, []]],
	"bayport.second_signature": [[{}, [0]], [{}, [1]]],
	"bayport.weather_permitting": [[{}, [0, 0]], [{}, [1, 1]]],
	"bayport.soup_of_the_day": [[{"way_in": "gate"}, []]],
	"bayport.ground_school": [[{"way_in": "sky"}, []]],
	"bayport.excess_baggage": [
		[{"way_in": "gate", "opener": "bayport.billie"}, []],
		[{"way_in": "sky", "opener": "bayport.teo"}, []]],
	"bayport.constance": [[{"pell": "forgiven"}, [0]], [{"pell": "unforgiven"}, [1]]],
	"bayport.lights_on_the_water": [
		[{"pell": "forgiven", "tide": "whole", "ending": "published"}, []],
		[{"pell": "unforgiven", "tide": "trimmed", "ending": "sold"}, []]],
}

var _t: Node
var _main: Node
var _missions: Node
var _why := ""


func run(t: Node) -> void:
	await in_a_world(t)
	_t.check(_missions.all().size() >= 20, "there is a story to play (%d missions)" % _missions.all().size())
	await _order_of_things()
	await _failing_and_letting_go()
	await _somebody_gone()
	await _with_guns_and_without()
	await _somebody_on_watch()
	for def: Dictionary in _missions.all():
		if at_home_here(def):
			await _play_every_way(def)
	await _medals_and_again()


## Is there everything here that it names? (Races and rides are for the whole city.)
func at_home_here(def: Dictionary) -> bool:
	var said: Array[Dictionary] = []
	_places_in(def, said)
	return said.all(func(where: Dictionary) -> bool: return Places.known(Places.find(_main, where))) \
			and not def["steps"].any(func(step: Dictionary) -> bool: return step["do"] in ["race", "ride"])


func _places_in(what: Variant, out: Array[Dictionary]) -> void:
	if what is Array:
		for one: Variant in what:
			_places_in(one, out)
	elif what is Dictionary:
		for key: String in what:
			if key in ["at", "to", "from", "of", "watch"] and what[key] is Dictionary and not what[key].has("who") and not what[key].has("car"):
				out.append(what[key])
			elif key != "model" and key != "scenes":
				_places_in(what[key], out)


func _play_every_way(def: Dictionary) -> void:
	for way: Array in WAYS.get(def["id"], [[{}, []]]):
		await _play(def, way[0], way[1])


## A clear day in a street where nobody is in the way of what is asked.
func in_a_world(t: Node) -> void:
	_t = t
	_main = await t.world()
	_missions = _main.systems["missions"]
	_missions.quick = true
	_main.weather.forced = "clear"
	_main.systems["population"].process_mode = Node.PROCESS_MODE_DISABLED
	for one: Node in _main.npc_root.get_children() + _main.get_tree().get_nodes_in_group("traffic"):
		one.process_mode = Node.PROCESS_MODE_DISABLED


## A moment for whatever goes by the frame and whatever goes by the step. (On a slow machine
## there are several steps in a frame.)
func _moment() -> void:
	for k in 2:
		await _t.get_tree().process_frame
		await _t.frames(1)


# --- The story --------------------------------------------------------------------------

## What is open at first, that doing it opens more, and that whoever has it stands there.
func _order_of_things() -> void:
	var first: Array = _missions.offered().map(func(def: Dictionary) -> String: return def["id"])
	_t.check(first == ["bayport.first_of_the_month"], "at first one person has work for you (%s)" % [first])
	var waiting: Array = _missions.waiting()
	if waiting.is_empty():
		_t.check(false, "and waits somewhere")
		return
	await _stand(waiting[0]["at"].origin + Vector3(0, 0, 1.2))
	await _t.frames(40)
	var giver: Node3D = _missions._givers.get(waiting[0]["who"])
	_t.check(giver != null and giver.can_interact(_main.player), "who waits there and can be spoken to")
	var signs: Array = _missions.signs()
	_t.check(signs.size() == 1 and String(signs[0]["sign"]).begins_with("giver_"), "with their letter on the map (%s)" % [signs])
	if giver:
		giver.interact(_main.player)
	_t.check(_missions.run != null and _missions.run.def["id"] == first[0], "speaking to them begins it")
	_missions.leave()
	await _moment()
	_t.check(_missions.run == null and _missions.offered().size() == 1, "left, it is there to be begun again")


## Three times failed, a mission can be let go, and what comes after it is open.
func _failing_and_letting_go() -> void:
	_missions.start("bayport.first_of_the_month")
	var asked := []
	for k in 3:
		await _moment()
		GameState.taken_out.emit("wasted")
		await _moment()
		asked.append(_missions.card._buttons.size())
		if k < 2:
			_missions.card.pick(0)
	var card: Control = _missions.card
	_t.check(card.get_global_rect().encloses(card._panel.get_global_rect()) and card._panel.size.x > 300.0, "it is asked on a card on the screen (%s of %s)" % [card._panel.get_global_rect(), card.size])
	_t.check(asked == [2, 2, 3], "the third time it fails it can be let go (%s answers)" % [asked])
	var before := GameState.money
	_missions.card.pick(2)
	await _moment()
	_t.check(_missions.run == null and _missions.done.get("bayport.first_of_the_month") == "" and GameState.money == before, "let go it is done, for no money and no medal")
	_t.check(_missions.offered().size() > 1, "and the story goes on (%d open)" % _missions.offered().size())
	_missions.restore({})
	GameState.heal(100.0)
	var long := "It takes a while to say all of this, and it has to stay inside its frame. ".repeat(3)
	card.ask("?", [{"text": {"en": "Yes"}, "detail": {"en": long}}], func(_k: int) -> void: pass)
	await _moment()
	await _moment()
	var frame: Button = card._buttons[0]
	var said: Control = frame.get_child(0)
	_t.check(said.get_combined_minimum_size().y > 60.0 and frame.size.y >= said.get_combined_minimum_size().y + 16.0 and card._panel.size.y < 400.0, "an answer's frame is as high as its words (%s round %s, card %s)" % [frame.size, said.get_combined_minimum_size(), card._panel.size])
	card.pick(0)


## Somebody of a mission's can be gone before it is over: it is saved all the same, and the rest
## of what it brought still goes when it does.
func _somebody_gone() -> void:
	_missions.start("bayport.house_call")
	await _moment()
	var run: Node = _missions.run
	var saved := [0]
	run.checkpoint.connect(func() -> void: saved[0] += 1)
	var rest: Array = [run.person("one"), run.person("two"), run.person("three"), run.car("truck")]
	var all_there: bool = rest.all(func(one: Variant) -> bool: return is_instance_valid(one))
	run.person("teo").free()
	run._keep()
	_t.check(saved[0] == 1, "with one of its people gone a mission is still kept at a checkpoint")
	_missions.leave()
	await _moment()
	var left: Array = rest.filter(func(one: Variant) -> bool: return is_instance_valid(one))
	_t.check(all_there and left.is_empty(), "and left, it takes the others and the car with it (%d of %d still there)" % [left.size(), rest.size()])
	_missions.restore({})


# --- Those on your side and those who are not ---------------------------------------------

func _cast(id: String, at: Vector3, foe: bool, weapon := "") -> Node3D:
	var one: Node3D = CastMember.new()
	one.cast_as(id, Content.people[id])
	one.foe = foe
	one.weapon = weapon
	if foe:
		one.add_to_group("fair_game")
	_main.npc_root.add_child(one)
	one.place(Transform3D(Basis.IDENTITY, at))
	return one


func _with_guns_and_without() -> void:
	var here := Vector3(2.5, 0.1, 40)
	await _stand(here)
	_main.wanted.clear()
	GameState.health = 100.0
	var friend := _cast("bayport.teo", here + Vector3(1.4, 0, 0.6), false, "base.pistol")
	friend.follow(_main.player)
	await _t.frames(40)
	_t.check(friend._gun == null, "with nobody to shoot at, a friend keeps the gun where it is")
	var foe := _cast("bayport.guard", here + Vector3(0, 0, -9), true)
	foe.fight(_main.player)
	foe.set_process(false)
	for k in 60 * 15:
		await _t.frames(1)
		if friend._gun and k % 60 == 0:
			friend._gun.dice.seed = 5 + k
		if foe.down():
			break
	_t.check(foe.down(), "whoever comes for you is shot at by whoever is with you")
	_t.check(_main.wanted.stars == 0, "and that is not your crime (%d stars)" % _main.wanted.stars)
	await _t.frames(60)
	_t.check(friend.order == "follow" and friend._gun.hands.held == "", "then the gun is put away and they come along again")
	friend.free()
	foe.free()

	foe = _cast("bayport.guard", here + Vector3(0, 0, -7), true, "base.pistol")
	foe.fight(_main.player)
	for k in 60 * 15:
		await _t.frames(1)
		if k % 60 == 0:
			foe._gun.dice.seed = 5 + k
		if GameState.health < 100.0:
			break
	_t.check(GameState.health < 100.0, "one of theirs with a gun fires at you (health %.0f)" % GameState.health)
	foe.take_hit(1000.0, _main.player)
	await _moment()
	var lie := _main.get_tree().get_nodes_in_group("interactable").filter(func(node: Node) -> bool: return node.get("id") == "base.pistol")
	_t.check(foe.down() and lie.size() == 1, "and down they drop it (%d)" % lie.size())
	for one: Node in lie:
		one.free()
	foe.free()

	await _stand(here)
	GameState.health = 100.0
	foe = _cast("bayport.guard", here + Vector3(0, 0, -1), true)
	foe.fight(_main.player)
	var dodged := false
	for k in 60 * 6:
		await _t.frames(1)
		if _main.player._coming > 0.0:
			dodged = _main.player.dodge(Vector3.ZERO)
			break
	await _t.frames(25)
	_t.check(dodged and GameState.health == 100.0, "a blow is seen coming, and can be got out of the way of (health %.0f)" % GameState.health)
	foe.free()
	await _stand(here)


## Whoever minds a place has to be sure of you first, sees what is before them and not what is
## behind, and minds a noise.
func _somebody_on_watch() -> void:
	var here := Vector3(2.5, 0.1, 40)
	await _stand(here)
	_main.day_night.set_time(12.0)
	_main.wanted.clear()
	var one: Node3D = Watchman.new()
	one.cast_as("bayport.night_watch", Content.people["bayport.night_watch"])
	_main.npc_root.add_child(one)
	one.place(Transform3D(Basis(Vector3.UP, PI), here + Vector3(0, 0, 9)))  # (with their back to you)
	one.keep_watch(Places.NOWHERE)
	await _t.frames(150)
	_t.check(one.sure == 0.0, "behind the back of whoever minds a place you are not seen (sure %.2f)" % one.sure)
	one.hear(_main.player.global_position)
	var most := 0.0
	var soon := -1
	for k in 60 * 4:
		await _t.frames(1)
		most = maxf(most, one.sure)
		if most >= 1.0:
			soon = k
			break
	_t.check(soon > 12, "a noise turns them round, and in their sight it takes them a moment to be sure of you (%d steps, %.2f)" % [soon, most])
	_t.check(_main.wanted.stars == 0, "and what comes of it is for the mission to say, not the police")
	_main.player.global_position = here + Vector3(0, 0, 220)
	await _t.frames(60 * 6)
	_t.check(one.sure == 0.0, "out of their sight they forget it (%.2f)" % one.sure)
	one.free()
	await _stand(here)


# --- One mission, from its first step to its last ----------------------------------------

func _play(def: Dictionary, facts: Dictionary, choices: Array) -> void:
	var id: String = def["id"]
	_missions.restore({"facts": facts})
	_main.wanted.clear()
	GameState.heal(100.0)
	await _stand(Vector3(2.5, 0.1, 40))
	var picks := choices.duplicate()
	_missions.start(id)
	_missions.run.ended.connect(func(why: String) -> void: _why = why)
	var failed := {}
	var loaded := {}
	var stuck := ""
	for guard in 160:
		await _t.get_tree().process_frame
		if _missions.run == null:
			break
		var run: Node = _missions.run
		var at: int = run.objective.at
		if at < 0:
			continue
		var step: RefCounted = run.objective.current()
		if step.def.get("checkpoint", false) and not loaded.has(at):
			loaded[at] = true
			stuck = await _save_and_load(at)
			if stuck != "":
				break
			continue
		var way := _way_to_fail(step.def, failed, at)
		if way != "":
			failed["%d %s" % [at, way]] = true
			stuck = await _fail(run, step, way, at)
			if stuck != "":
				break
			continue
		await _satisfy(run, step, picks)
		for wait in 90:
			if _missions.run == null or run.objective.at != at:
				break
			await _t.frames(1)
		if _missions.run != null and run.objective.at == at:
			stuck = "stuck at step %d (%s), %.1f m from it" % [at, step.def["do"], Places.flat(run.you(), step.goal()) if step.goal() != Vector3.INF else -1.0]
			break
	var ways := " as " + ", ".join(facts.values().map(func(one: Variant) -> String: return str(one))) if not facts.is_empty() else ""
	_t.check(stuck == "" and _missions.run == null and _missions.done.has(id), "%s%s can be done, %d ways to fail and %d checkpoints on the way %s" % [id, ways, failed.size(), loaded.size(), stuck])
	if _missions.run:
		_missions.leave()
	if _main.player.vehicle:
		_main.player.exit_vehicle()
	await _moment()


## Saved and loaded, as a file would have it: the same step, the same people and cars.
func _save_and_load(at: int) -> String:
	var run: Node = _missions.run
	var before := [run._cast.size(), run._cars.size(), run._taken.size(), run._opened.size(), run.facts.size()]
	var where: Vector3 = run.you()
	var kept: Dictionary = JSON.parse_string(JSON.stringify(_missions.save()))
	if _main.player.vehicle:
		_main.player.exit_vehicle()  # (as main.gd `apply` does: what you sat in is not left behind)
	_missions.restore(kept)
	run = _missions.run
	if run == null:
		return "nothing under way after loading at step %d" % at
	run.ended.connect(func(why: String) -> void: _why = why)
	var after := [run._cast.size(), run._cars.size(), run._taken.size(), run._opened.size(), run.facts.size()]
	if run.objective.at != at or after != before or Places.flat(run.you(), where) > 6.0:
		return "loaded at step %d: on %d, %s for %s, %.1f m away" % [at, run.objective.at, after, before, Places.flat(run.you(), where)]
	return ""


## Something this step says ends the mission, that has not been tried here yet.
func _way_to_fail(def: Dictionary, tried: Dictionary, at: int) -> String:
	var ways: Array[String] = []
	var run: Node = _missions.run
	var fails: Dictionary = def.get("fails", {})
	var theirs: Array = fails.get("down", []) + def.get("with", [])
	if def["do"] in ["protect", "bring"] and def.has("who"):
		theirs.append(def["who"])
	if theirs.any(func(who: String) -> bool: return run.person(who) != null):
		ways.append("down")
	if not fails.get("wrecked", []).is_empty() or def["do"] == "get_in" or def["do"] == "bring" and def.has("car"):
		ways.append("wrecked")
	if fails.get("police", false):
		ways.append("police")
	if def.has("seconds") and def["do"] == "reach_before" or def.has("pace") and def["do"] == "reach_before" and not def.has("rival"):
		ways.append("late")
	if def.has("rival") or def["do"] == "race":
		ways.append("beaten")
	if def.has("limit"):
		ways.append("late")
	for way: String in ["calm", "seen"]:
		if fails.get(way, false):
			ways.append(way)
	if def.get("by", "") == "chute":
		ways.append("wide")
	if def["do"] == "change":
		ways.append("down")
	if def["do"] == "follow":
		ways.append_array(["lost", "noticed"])
	if def["do"] == "bring" and def.has("item") and GameState.carrying == def["item"]:
		ways.append("gone")
	for way in ways:
		if not tried.has("%d %s" % [at, way]):
			return way
	return ""


## Makes that happen, sees that it is over for that reason, and tries again.
func _fail(run: Node, step: RefCounted, way: String, at: int) -> String:
	var def: Dictionary = step.def
	_why = ""
	match way:
		"down" when def["do"] == "change":
			run.person(run.partner(step.whom())).take_hit(1000.0, _main.player)
		"down":
			for who: String in def.get("fails", {}).get("down", []) + def.get("with", []) + ([def["who"]] if def.get("who") is String else []):
				if run.person(who):
					run.person(who).foe = false
					run.person(who).take_hit(1000.0, _main.player)
					break
		"wrecked":
			for car: String in def.get("fails", {}).get("wrecked", []) + ([def["car"]] if def.has("car") else []):
				run.car(car).set_condition(0.0)
				break
		"police":
			_main.wanted.alarmed("stolen_car", run.you())
		"late":
			run.time_left = 0.01
		"calm":
			_main.wanted.clear()
		"seen":
			for who: String in run._cast:
				if run.person(who) is Watchman:
					run.person(who).sure = 1.5  # (forgetting it starts at once)
		"wide":
			step.hung = true
			# (On the ground as it is there, not as high as at the goal: beside this one is a hill.)
			var beside: Vector3 = step.goal() + Vector3(float(def.get("within", 0.0)) + 40.0, 0, 0)
			beside.y = _main.surface_at(beside.x, beside.z).y
			await _stand(beside)
		"beaten" when def["do"] == "race":
			_main.systems["races"]._lose("late")
		"beaten":
			step._rival.global_position = step.goal()
		"lost", "noticed":
			# (A moment before it matters.)
			var them: Node3D = step._whom()
			step._off = true
			await _stand(them.global_position + Vector3(0, 0, step.reach().y + 30.0 if way == "lost" else (3.0 if def.has("car") else 1.0)))
			step._lost = step.LOST_AFTER - 0.02
			step._seen = step.NOTICED_AFTER - 0.02
		"gone":
			GameState.put_down()
	for k in 60:
		await _t.frames(1)
		if _missions.card.asking():
			break
	if _why != way or not _missions.card.asking():
		return "step %d did not fail with '%s' but with '%s'" % [run.objective.at, way, _why]
	_missions.failures = 0  # (as often as you like, here)
	_why = ""
	_missions.card.pick(0)
	await _moment()
	# (On from there already, where the checkpoint is at something said.)
	var back: int = _missions.run.objective.at
	if back < int(_missions.run.kept["step"]) or back > at:
		return "after failing with '%s' at step %d it is not back at its checkpoint %d but at %d (%s)" % [way, at, int(_missions.run.kept["step"]), back, _why]
	return ""


# --- What each step asks for --------------------------------------------------------------

func _satisfy(run: Node, step: RefCounted, picks: Array) -> void:
	var def: Dictionary = step.def
	GameState.heal(100.0)
	match String(def["do"]):
		"go", "reach_before":
			if def.get("by", "") == "chute":
				step.hung = true
			await _be_at(run, step.goal(), def)
		"change":
			var said_no: String = _main.systems["leads"].why_not(step.whom())
			_t.check(said_no == "", "  %s can be changed over to there (%s)" % [step.whom(), said_no])
			await change_over(step.whom())
		"ride":
			await _ride(run, step)
		"race":
			var races: Node = _main.systems["races"]
			_t.check(races.state != races.IDLE and _main.player.vehicle != null, "  you are on the grid of it")
			races.state = races.RACING
			races._place = int(def["place"])
			races._finish()
		"get_in":
			await _get_in(run.car(def["car"]))
		"get_vehicle":
			var here: Vector3 = _main.player.global_position
			var one: Node3D = _main.spawn_vehicle(def["kinds"][0], here + Vector3(3, 0.3, 0), 0.0, "taken:test")
			await _get_in(one)
		"take":
			await _stand(step.goal() + Vector3(0, 0, 0.8))
			if run.thing(def["thing"]).can_interact(_main.player):
				run.thing(def["thing"]).interact(_main.player)
		"bring":
			if def.has("item") and GameState.carrying != def["item"]:
				GameState.carry(def["item"])
			if def.has("car") and run.your_car() != run.car(def["car"]):
				await _get_in(run.car(def["car"]))
			await _be_at(run, step.spot("to"), def, [def["who"]] if def.has("who") else [])
		"follow":
			await _follow(run, step)
		"lose_police":
			_main.wanted.clear()
		"shake_off":
			for k in 60 * 8:
				if step.hunt:
					break
				await _t.frames(1)
			_t.check(step.hunt != null, "  somebody comes after you")
			if step.hunt:
				_main.get_node("Hunters").call_off(step.hunt)
		"protect", "knock_out":
			if def["do"] == "knock_out":
				await _stand(step.goal() + Vector3(1.5, 0, 0))
			for who: String in def.get("foes", []) if def["do"] == "protect" else def["who"]:
				if run.person(who):
					run.person(who).take_hit(1000.0, _main.player)
		"wait", "loot":
			if def.has("at"):
				await _be_at(run, step.goal(), def)
			while _missions.run == run and run.objective.current() == step:
				step._left = minf(step._left, 0.01)
				await _t.frames(1)
		"talk":
			if step.goal() != Vector3.INF:
				var them: Node3D = run.person(def["who"])
				await _stand(them.global_position + Vector3(0, 0, 1.2))
				if not them.can_interact(_main.player):
					them.stand()
				them.interact(_main.player)
		"photograph":
			_take_picture_of(step.subject(), float(def.get("near", 45.0)))
		"choose":
			_missions.card.pick(picks.pop_front() if not picks.is_empty() else 0)


## Over to the other one, without the way there.
func change_over(id: String) -> void:
	var leads: Node = _main.systems["leads"]
	if not leads.switch(id):
		return
	leads.flight.do_the_rest()
	leads.flight.stop()
	if leads.flight.landed.is_valid():
		leads.flight.landed.call()
	await _moment()


## In at its doors, stop after stop until the one it is to, and out.
func _ride(run: Node, step: RefCounted) -> void:
	var transit: Node = _main.systems["transit"]
	var service: Node = step._service()
	var to: String = step.def["to"]
	var unit := 0
	if step.def["on"] == "bus":
		while unit < 40 and not _calls_at(service, unit, to):
			unit += 1
	_main.wanted.clear()
	transit._sit_down(service, unit, Vector2i.ZERO)
	transit.paid = true
	await _t.frames(3)
	for who: String in step.def.get("with", []):
		_t.check(run.person(who).global_position.distance_to(_main.player.global_position) < 9.0, "  %s is on it with you (%.1f m)" % [who, run.person(who).global_position.distance_to(_main.player.global_position)])
	for k in 24:
		transit.skip()
		await _t.frames(5)
		var stop: int = service.open_at(unit)
		if stop >= 0 and (Places.english_of(service, stop) if step.def["on"] == "bus" else String(service.line.stations[service.station_of(stop)]["name"])) == to:
			break
	transit.get_off()
	await _t.frames(3)


## Is that bus one of the line that calls there?
func _calls_at(buses: Node, unit: int, to: String) -> bool:
	if not buses.has_unit(unit):
		return false
	var line: RefCounted = buses._units[unit][0]
	return line.stops.any(func(stop: Dictionary) -> bool: return (stop["name"]["en"] if stop["name"] is Dictionary else stop["name"]) == to)


## A picture from somewhere that sees it.
func _take_picture_of(at: Vector3, near: float) -> void:
	for k in 32:
		var from := at + Vector3(0, 1.5 + k / 8, minf(8.0, near * 0.5)).rotated(Vector3.UP, k * TAU / 8.0)
		var taken := {"from": Transform3D(Basis.IDENTITY, from).looking_at(at), "fov": 50.0, "aspect": 1.78}
		if _missions.in_picture(_main, taken, at, near):
			_missions.picture_taken(taken["from"], 50.0, 1.78)
			return


## They set off when you are near, and are seen to; the rest of their way is not waited for.
func _follow(run: Node, step: RefCounted) -> void:
	var them: Node3D = step._whom()
	var from := them.global_position
	var aside := Vector3(0, 0, step.reach().x + 6.0)
	if _main.player.vehicle:
		_put_car(_main.player.vehicle, from + aside)
	else:
		await _stand(from + aside)
	for k in 240:
		await _t.frames(1)
		if Places.flat(them.global_position, from) > 1.0:
			break
	_t.check(Places.flat(them.global_position, from) > 1.0, "  whoever is followed sets off (%.1f m)" % Places.flat(them.global_position, from))
	if them.has_method("drive_to"):
		them.drive_to(them.global_position)
	else:
		them.walk_to(them.global_position)


func _get_in(car: Node3D) -> void:
	if _main.player.vehicle == car:
		return
	if _main.player.vehicle:
		_main.player.exit_vehicle()
	await _stand(car.global_position + Vector3(2.5, 0.2, 0))
	_main.player.enter_vehicle(car)


## There, on foot or at the wheel as the step has it, with whoever is to be with you.
func _be_at(run: Node, to: Vector3, def: Dictionary, others := []) -> void:
	const IN := {"wheels": "base.hatchback", "boat": "base.boat", "plane": "base.wagtail"}
	if IN.has(def.get("by", "")) and not Steps.Act._by(def["by"], _main.player.vehicle):
		await _get_in(_main.spawn_vehicle(IN[def["by"]], _main.player.global_position + Vector3(3, 0.3, 0), 0.0, "taken:test"))
	if def.get("by", "") in ["foot", "chute"] and _main.player.vehicle:
		_main.player.exit_vehicle()
	if _main.player.vehicle:
		_put_car(_main.player.vehicle, to)
	else:
		await _stand(to)
	if not is_instance_valid(run):
		return  # (that was the end of it)
	for who: String in others + def.get("with", []):
		if run.person(who) and not run.person(who).riding():
			run.person(who).global_position = to + Vector3(3, 0, 0)


func _put_car(car: Node3D, to: Vector3) -> void:
	_main.terrain.build_near_now(to)
	car.global_position = to + Vector3.UP * 0.4
	car.velocity = Vector3.ZERO
	car.speed = 0.0


func _stand(at: Vector3) -> void:
	if _main.player.vehicle:
		_main.player.exit_vehicle()
	_main.terrain.build_near_now(at)
	_main.player.global_position = at + Vector3.UP * 0.15
	_main.player.velocity = Vector3.ZERO
	await _moment()


# --- How well -----------------------------------------------------------------------------

func _medals_and_again() -> void:
	var def := {"extras": [{"kind": "under", "seconds": 60}, {"kind": "unhurt"}, {"kind": "unseen"}]}
	var good := {"seconds": 40.0, "hurt": 0.0, "bumps": 0.0, "wanted": false}
	_t.check(_missions.medal_for(def, good) == "gold", "all of the extra goals are gold")
	_t.check(_missions.medal_for(def, good.merged({"wanted": true}, true)) == "silver", "most of them silver")
	_t.check(_missions.medal_for(def, {"seconds": 90.0, "hurt": 10.0, "bumps": 0.0, "wanted": false}) == "bronze", "and none of them bronze")
	_missions.restore({"done": {"bayport.night_shift": "bronze"}})
	_main.systems["leads"].be(_missions.lead_of(Content.missions["bayport.night_shift"]))  # (the last one played was somebody else's)
	var before := GameState.money
	var facts: int = _missions.facts.size()
	_t.check(_missions.start("bayport.night_shift", true), "one that is done can be played again")
	_missions.run.tally["seconds"] = 1.0
	_missions.run.objective.stop()
	_missions.run.objective.ended.emit("")
	await _moment()
	var pay := int(Content.missions["bayport.night_shift"]["pay"])
	_t.check(GameState.money - before == roundi(pay * 0.1) and _missions.facts.size() == facts, "for a tenth of the money, and the story stays as it was")
	_t.check(_missions.done["bayport.night_shift"] != "bronze", "with a better medal if you did better (%s)" % _missions.done["bayport.night_shift"])
	_missions.restore({})
