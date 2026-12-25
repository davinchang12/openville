extends "res://tests/parts/missions.gd"
## The rest of the story (tests/parts/missions.gd), where it happens: in the whole of Bayport,
## with its trains, its bay and its airfield. And what is left of it in the town afterwards:
## who says what on the telephone, what is said in the street, and what comes up for whom.

const JUN := "bayport.jun"
const DITA := "bayport.dita"


func run(t: Node) -> void:
	await in_a_world(t)
	var here: Array = _missions.all().filter(at_home_here).map(func(def: Dictionary) -> String: return def["id"])
	t.small_bayport(false)
	await in_a_world(t)
	var played := 0
	for def: Dictionary in _missions.all():
		if not here.has(def["id"]):
			await _play_every_way(def)
			played += 1
	t.check(played > 5 and here.size() > 20, "%d were played in the first streets and %d here" % [here.size(), played])
	await _one_plane_to_a_hangar()
	await _nothing_stands_before_a_scene()
	_from_the_first_to_the_last()
	_what_is_said_of_it()
	await _heard_in_the_street()


## Saved in the middle of the job at the airfield and loaded: the plane that is parked there
## anyway is the one the job means, and there are not two in one place.
func _one_plane_to_a_hangar() -> void:
	_missions.restore({"facts": {"way_in": "sky", "opener": "bayport.teo"}})
	_missions.start("bayport.excess_baggage")
	_missions.run.come_to({"enter": ["nightjar"]})
	_missions.run._keep()
	_main.apply(JSON.parse_string(JSON.stringify(_main.build_save_data())))
	await _t.frames(60)
	var plane: Node3D = _missions.run.car("nightjar") if _missions.run else null
	var there: Array = _main.dynamic_root.get_children().filter(func(one: Node) -> bool:
		return plane and one.get("vehicle_id") == "base.nightjar" and one.global_position.distance_to(plane.global_position) < 12.0)
	_t.check(there.size() == 1 and plane.health > 99.0, "loaded in the middle of that job, one plane stands in the hangar, and whole (%d, %.0f)" % [there.size(), plane.health if plane else -1.0])
	_missions.leave()
	_missions.restore({})
	await _moment()


## A car that stops where a scene has its camera is not in the picture, and is there again after.
func _nothing_stands_before_a_scene() -> void:
	var quick: bool = _missions.quick
	_missions.quick = false
	_missions.start("bayport.first_of_the_month")
	for k in 180:
		if _missions.run and _missions.run.playing():
			break
		await _t.frames(1)
	var plays: bool = _missions.run != null and _missions.run.playing()
	_t.check(plays, "the story begins with a scene")
	if plays:
		var eye: Vector3 = _missions.run._scene._camera.global_position
		var back: Vector3 = _missions.run._scene._camera.global_basis.z
		var out := Vector3(back.x, 0.0, back.z).normalized()
		var before: Node3D = _main.spawn_taken_vehicle("base.hatchback", Vector3(eye.x, 0.1, eye.z), 0.0)
		var behind: Node3D = _main.spawn_taken_vehicle("base.hatchback", Vector3(eye.x, 0.1, eye.z) + out * 9.0, 0.0)
		await _t.frames(5)
		_t.check(not before.visible and behind.visible, "a car round its camera is not drawn, one behind it is (%s, %s)" % [before.visible, behind.visible])
		_missions.run.stop_playing()
		_t.check(before.visible, "and when the scene is over the car stands there again")
		before.queue_free()
		behind.queue_free()
	_missions.leave()
	_missions.quick = quick
	_missions.restore({})
	await _moment()


## However it is chosen, the story gets to its end, the two of them take turns, and what was
## not chosen is not missed.
func _from_the_first_to_the_last() -> void:
	var leads: Node = _main.systems["leads"]
	for way: Dictionary in [{"approach": "quiet", "way_in": "gate"}, {"approach": "loud", "way_in": "sky"}]:
		_missions.restore({"facts": way})
		var turns: Array[String] = []
		for guard in 80:
			var next := ""
			for who: String in [GameState.who, leads.other()]:
				for def: Dictionary in _missions.all():
					if next == "" and _missions.lead_of(def) == who and not _missions.done.has(def["id"]) and _missions._comes_up(def):
						next = def["id"]
				if next != "":
					leads.be(who)
					break
			if next == "":
				break
			_missions.done[next] = ""
			_missions.facts.merge(Content.missions[next].get("skipped", {}))
			_missions.facts.merge(Content.missions[next].get("sets", {}))
			if turns.is_empty() or turns[-1] != GameState.who:
				turns.append(GameState.who)
		var tally: Dictionary = _missions.tally()[0]
		_t.check(_missions.facts.get("tide_over", false) and turns.size() >= 4, "%s: the story gets to its end, with %d turns between the two" % [way, turns.size()])
		_t.check(tally["done"] == tally["of"], "and all of it that can be done is (%d of %d)" % [tally["done"], tally["of"]])
	_missions.restore({})
	leads.be(JUN)


## The same people say something else once things are otherwise.
func _what_is_said_of_it() -> void:
	var changed := {}
	for id: String in Content.people:
		var hello: Variant = Content.people[id].get("hello")
		if not hello is Array:
			continue
		var heard := {}
		for facts: Dictionary in [{}, {"ending": "published"}, {"ending": "sold"}, {"pell": "forgiven"}, {"pell": "unforgiven"}, {"tide": "whole"}, {"tide": "trimmed"}, {"tide_over": true}, {"linnet_seen": true},
				{"constance_safe": true}, {"gideon_safe": true}, {"grey_ledgers": true, "way_in": "gate"}, {"grey_ledgers": true, "way_in": "sky"}, {"wheels": "bayport.teo"}]:
			_missions.facts = facts.duplicate()
			heard[_missions.now_said(hello)["en"]] = true
		changed[id] = heard.size()
	_t.check(changed.size() >= 10 and changed.values().min() >= 2, "what somebody says when you ring depends on what you did (%s)" % changed)
	_missions.restore({"done": {"bayport.high_water": "", "bayport.second_signature": ""}})
	_main.systems["leads"].be(DITA)
	for k in 80:
		_missions._ring_round(1.0)
	var told: Array = _missions.yours().filter(func(one: Dictionary) -> bool: return one["from"] == JUN)
	_t.check(told.size() == 1, "of a job for two that waits for the other one, the other one tells you, once (%d)" % told.size())
	_main.systems["leads"].be(JUN)
	_missions.restore({})


## Somebody you pass has a word about it, each of them once before any again.
func _heard_in_the_street() -> void:
	var talk: Node = _main.systems["street_talk"]
	talk.restore({})
	_t.check(talk.going_round().is_empty(), "before anything has happened nobody has anything to say about it")
	_missions.facts = {"ending": "sold", "pell": "unforgiven"}
	var about: int = talk.going_round().size()
	var said := {}
	var walker := _cast("bayport.night_watch", _main.player.global_position + Vector3(0, 0, -2), false)
	var on_said := func(_who: String, text: String) -> void: said[text] = true
	GameState.subtitle.connect(on_said)
	for k in about:
		talk.tell(walker)
	GameState.subtitle.disconnect(on_said)
	_t.check(about >= 3 and said.size() == about, "sold, the street has %d things to say about it, and says each before it says one again (%d)" % [about, said.size()])
	walker.free()
	_missions.restore({})
	await _moment()
