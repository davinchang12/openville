extends Node
## What people do about what they see, and what they remember of you.
##
## Who does what is data (content/**/reactions/*.json): a file for each kind of thing there
## is to see, with the answers people have to it. Which one someone gives goes by their
## temper (Person.temper), how near it is and the dice:
##   "sees"      the crimes (core/crimes.gd) and happenings (`happened`) it is about
##   "within"    how near it has to be to concern anyone (m)
##   "answers"   [{"do", "temper" (leave out: anyone), "from" and "to" (m), "weight", "line",
##               "seconds"}], where "do" is one of DOES
## Nobody whose temper and distance fit an answer does nothing about it, or, for a crime,
## runs: what everyone did before there were answers.
##
## A line ("react_film") is any of react_film_1, react_film_2... in the player's language that
## nobody has said for minutes; with none left they do it in silence.
##
## Whoever films you doing something knows what you look like: it reaches the police, as one
## more who saw it. And whoever you did something to knows you when you come back.

const Crimes := preload("res://core/crimes.gd")
const Description := preload("res://core/description.gd")

const EVERY := 0.125
const DOES := ["flee", "film", "watch", "shout", "help", "hands_up", "back_off", "join", "ignore"]
## Seconds of filming that make something the police can use; and until it reaches them.
const FOOTAGE := 3.0
## How near you have to be to hear someone (m), how long before a line is said again, and
## before anybody says anything (s).
const HEARD := 16.0
const SAID_AGAIN := 180.0
const HUSH := 2.5
## Minutes someone remembers what you did to them (s), and how near you come before they
## say so (m).
const REMEMBERS := 240.0
const KNOWS_YOU := 6.0
## Walking into someone: how near is into them (m), and how long they count it (s).
const BUMP := 0.62
const BUMPS_COUNT := 25.0
## You come running (m/s): so far ahead of you (s) whoever walks there and sees you lets you by.
const RUNS := 5.0
const LETS_BY := 1.6
const SEES_YOU := -0.2
## Seconds between two looks at the same siren.
const SIREN_AGAIN := 15.0
## No more than so many go for you at once: the others stand round.
const AT_ONCE := 3
## How near your weapon has to be for someone to stand still for it (m), and how much longer
## they do once it is off them (s).
const GUNPOINT := 9.0
const STILL_FOR := 1.6
const POINTED := 2.2
## A weapon in your hand and not up: who has seen it thinks no more of it for this long (s).
const USED_TO_IT := 60.0
## Backing off: how far (m), and how fast (m/s).
const BACKS_OFF := 5.0
const BACKS_AT := 2.6

var world: Node
var rng := RandomNumberGenerator.new()
var _now := 0.0
var _tick := 0.0
var _by_kind: Dictionary = {}  # what is seen -> its definition
var _for_region := "?"
var _said: Dictionary = {}  # a line's key -> when
var _quiet_until := 0.0
## Those filming: {"who", "incident", "seconds"}.
var _films: Array[Dictionary] = []
## What someone holds against you: their instance id -> {"who", "until", "count", "told", "bumped"}.
var _grudges: Dictionary = {}
var _was_at := Vector3.INF
var _sirens: Dictionary = {}  # a car's instance id -> when people last looked round for it
var _this_crime := {}
var _saw_gun := {}  # instance id of whoever saw it in your hand -> until when it is no news
## Whoever a passer-by last knelt down to.
var _helped := 0


func setup(p_world: Node) -> void:
	world = p_world
	rng.seed = hash("reactions")


func _process(delta: float) -> void:
	_now += delta
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = EVERY
	_look_for_bumps()
	if world.player.aiming:
		_hold_them_up()
	_look_at_the_films()
	_meet_again()
	_hear_sirens()


func _about(kind: String) -> Dictionary:
	if _for_region != GameState.region_id:
		_for_region = GameState.region_id
		_by_kind.clear()
		for what: Dictionary in Content.kinds("reactions").values():
			for seen: String in what["sees"]:
				_by_kind[seen] = what
	return _by_kind.get(kind, {})


# --- Seeing something --------------------------------------------------------------------

## Something has happened that is no crime of yours: someone lies there ("down"), a car is
## on fire ("fire"), two go at each other ("fight"). `by`: whoever or whatever it is about.
func happened(kind: String, where: Vector3, by: Node3D = null) -> void:
	var what := _about(kind)
	if what.is_empty():
		return
	for person: Node3D in Nearby.around(&"npc", where, float(what["within"])):
		if person != by and person.role == &"pedestrian" and person.visible and not person.needed and (person.state == "walk" or person.state == "busy") and not person.is_crossing():
			answer(person, kind, where, by)


## What this person does about it. False: nothing of their own (they run from a crime, as
## anyone would).
func answer(person: Node3D, kind: String, where: Vector3, by: Node) -> bool:
	var what := _about(kind)
	if what.is_empty() or person.role != &"pedestrian" or not person.visible or person.is_crossing():
		return false
	var gap := _flat(person.global_position, where)
	if gap > float(what["within"]):
		return false
	var temper := String(person.temper())
	var could: Array[Dictionary] = []
	var weights := PackedFloat32Array()
	for one: Dictionary in what["answers"]:
		if (one.has("temper") and not temper in one["temper"]) or gap < float(one.get("from", 0.0)) or gap > float(one.get("to", INF)):
			continue
		could.append(one)
		weights.append(float(one.get("weight", 1.0)))
	if could.is_empty():
		return false
	return _does(person, could[rng.rand_weighted(weights)], kind, where, by)


func _does(person: Node3D, one: Dictionary, kind: String, where: Vector3, by: Node) -> bool:
	var line: String = one.get("line", "")
	var lasts: Array = one.get("seconds", [4.0, 9.0])
	var seconds := rng.randf_range(float(lasts[0]), float(lasts[1]))
	var at: Variant = by if by is Node3D else where
	match one["do"]:
		"ignore":
			return true
		"flee":
			if not person.may("flee"):
				return false
			person.flee(where)
		"film":
			if not person.do({"pose": "film", "face": at, "seconds": seconds}):
				return false
			if by != null and by.is_in_group("player") and Crimes.TABLE.has(kind):
				_films.append({"who": person, "incident": _incident(kind, where), "seconds": 0.0, "job": person.job})
		"watch":
			# (A step nearer, to a place of their own in the ring round it.)
			var off := (person.global_position - where) * Vector3(1, 0, 1)
			var ring := clampf(off.length(), 3.2, 6.5)
			var spot := where + off.normalized() * ring
			spot.y = person.global_position.y
			if not person.do({"way": [spot] if off.length() > 7.0 and _open(person.global_position, spot) else [], "face": at, "pose": one.get("pose", "stand"), "seconds": seconds, "pace": 2.2}):
				return false
		"shout":
			var shouted := {"pose": "point", "face": at, "seconds": POINTED}
			if Crimes.TABLE.has(kind):
				shouted["then"] = func(who: Node3D) -> void: who.flee(where)
			if not person.do(shouted):
				return false
		"hands_up":
			if not person.do({"pose": "hands_up", "face": at, "seconds": seconds, "then": func(who: Node3D) -> void: who.flee(where)}):
				return false
		"back_off":
			var from := (person.global_position - where) * Vector3(1, 0, 1)
			var away := person.global_position + from.normalized() * BACKS_OFF
			if not person.do({"way": [away] if _open(person.global_position, away) and not is_nan(person._footing(away)) else [], "face": at, "seconds": seconds, "pace": BACKS_AT}):
				return false
		"help":
			if not (by is Node3D) or not _helps(person, by):
				return false
		"join":
			if by == null or _going_for_you() >= AT_ONCE or not person.may("fight"):
				return false
			person.confront(by)
	if line != "":
		say(person, line)
	return true


## The crime they saw, as the police have it already from someone else who saw it, so that
## one deed counts once however many tell of it.
func _incident(kind: String, where: Vector3) -> Dictionary:
	if _this_crime.get("kind") == kind and _this_crime["where"] == where:
		return _this_crime
	for person: Node3D in Nearby.around(&"npc", where, 30.0):
		for report: Dictionary in person.reports:
			if report["kind"] == kind and report["where"] == where:
				_this_crime = report
				return report
	# (Nobody phones: an officer saw it, and what is on film only says what you look like.)
	_this_crime = {"kind": kind, "where": where, "when": world.wanted._now, "known": true, "saw": Description.of(world.player), "who": GameState.who}
	return _this_crime


func _helps(person: Node3D, hurt: Node3D) -> bool:
	if hurt.get("state") != "down" or _helped == hurt.get_instance_id():
		return false  # (nobody down there, or someone is with them already)
	var off := (person.global_position - hurt.global_position) * Vector3(1, 0, 1)
	var beside := hurt.global_position + off.normalized() * 0.75
	if not _open(person.global_position, beside):
		return false
	var up := func(_who: Node3D) -> void:
		if is_instance_valid(hurt) and hurt.state == "down" and not hurt.hurt_badly:
			hurt.treated()
	_helped = hurt.get_instance_id()
	return person.do({"way": [beside], "face": hurt, "pose": "kneel", "seconds": 5.0, "pace": 3.4, "then": up})


func _going_for_you() -> int:
	return Nearby.around(&"npc", world.player.global_position, 15.0).filter(func(p: Node3D) -> bool: return p.state == "fight" and p._foe == world.player).size()


func _open(from: Vector3, to: Vector3) -> bool:
	return world.wanted._clear_line(from, to)


# --- A weapon in your hand ------------------------------------------------------------------

## You carry one openly, without holding it on anyone. Who looks your way and is near sees
## it, once; some mind, and some of those tell the police.
func gun_in_hand() -> void:
	var what := _about("gun_out")
	if what.is_empty():
		return
	var you: Node3D = world.player
	if _saw_gun.size() > 80:
		_saw_gun = _saw_gun.duplicate()
		for id: int in _saw_gun.keys():
			if _saw_gun[id] < _now:
				_saw_gun.erase(id)
	for person: Node3D in Nearby.around(&"npc", you.global_position, float(what["within"])):
		var id := person.get_instance_id()
		if float(_saw_gun.get(id, 0.0)) > _now or person.role != &"pedestrian" or not person.visible or person.needed or person.state != "walk":
			continue
		var to := (you.global_position - person.global_position) * Vector3(1, 0, 1)
		if (-person.global_basis.z).dot(to.normalized()) < 0.2 or not _open(person.global_position, you.global_position):
			continue
		_saw_gun[id] = _now + USED_TO_IT
		answer(person, "gun_out", you.global_position, you)


# --- At gunpoint ---------------------------------------------------------------------------

## Is your weapon up, and on this one, no further off than this (m)?
func at_gunpoint(person: Node3D, within := GUNPOINT) -> bool:
	var you: Node3D = world.player
	if not you.aiming or you.vehicle != null or absf(person.global_position.y - you.global_position.y) > 2.5:
		return false
	var to := (person.global_position - you.global_position) * Vector3(1, 0, 1)
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, you.facing())
	var far := to.dot(ahead)
	return far > 0.0 and far < within and (to - ahead * far).length() < 0.45 + far * 0.06 and _open(you.global_position, person.global_position)


## Everyone it is on: hands up for as long as it is, and then they run (and whoever has
## something to tell the police does so once they are clear). A gang does not stand for it.
func _hold_them_up() -> void:
	for person: Node3D in Nearby.around(&"npc", world.player.global_position, GUNPOINT):
		if person.role == &"gang":
			if person.state == "busy" and person.visible and at_gunpoint(person):
				world.systems["gangs"].aimed_at(person)
		else:
			holds_up(person)


## True: they stand there with their hands up.
func holds_up(person: Node3D) -> bool:
	if person.role != &"pedestrian" or not person.visible or person.needed or not (person.state == "walk" or person.state == "busy") or person.is_crossing() or not at_gunpoint(person):
		return false
	if person.job.has("held_up"):
		person._state_time = maxf(person._state_time, STILL_FOR)
		return true
	var you: Node3D = world.player
	var off := func(who: Node3D) -> void: who.flee(you.global_position)
	if not person.do({"pose": "hands_up", "face": you, "seconds": STILL_FOR, "then": off, "held_up": true}):
		return false
	say(person, "react_please")
	return true


# --- Footage -------------------------------------------------------------------------------

## Who has had you in the picture for long enough has something to send.
func _look_at_the_films() -> void:
	for i in range(_films.size() - 1, -1, -1):
		var film := _films[i]
		var who: Variant = film["who"]
		if not is_instance_valid(who) or not is_same(who.job, film["job"]):
			_films.remove_at(i)
			continue
		if film["incident"].get("who", GameState.who) != GameState.who:
			_films.remove_at(i)  # (whoever they had in the picture is not you any more)
			continue
		if not who._arrived or not _open(who.global_position, world.wanted.player_position()):
			continue
		film["seconds"] += EVERY
		if film["seconds"] < FOOTAGE:
			continue
		_films.remove_at(i)
		var incident: Dictionary = film["incident"].duplicate() if film["incident"]["known"] else film["incident"]
		incident["saw"] = Description.of(world.player)
		world.wanted.learn(incident)
		if _flat(who.global_position, world.player.global_position) < HEARD * 2.0:
			GameState.notify(Content.t("filmed"))


# --- What you did to them ------------------------------------------------------------------

## You hit them: whoever they are with minds, and they will know you again.
func wronged(person: Node3D, by: Node3D) -> void:
	_grudge(person)["count"] += 2
	var gangs: Node = world.systems.get("gangs")
	if person.role == &"gang" and gangs:
		gangs.hurt_one(person)
	for mate: Variant in person.company:
		if not is_instance_valid(mate) or mate == person or _flat(mate.global_position, person.global_position) > 12.0:
			continue
		if (mate.role == &"gang" or mate.fighter or rng.randf() < 0.3) and _going_for_you() < AT_ONCE and mate.go("fight"):
			mate._foe = by
			mate._state_time = mate.FIGHT_SECONDS
			say(mate, "react_join")


func _grudge(person: Node3D) -> Dictionary:
	var id := person.get_instance_id()
	if not _grudges.has(id):
		_grudges[id] = {"who": person, "count": 0, "until": 0.0, "told": 0.0, "bumped": -INF, "bumps": 0}
	_grudges[id]["until"] = _now + REMEMBERS
	_grudges[id]["told"] = _now + 20.0
	return _grudges[id]


func holds_against_you(person: Node3D) -> int:
	return _grudges.get(person.get_instance_id(), {}).get("count", 0)


## Someone who remembers you sees you coming: a fighter has something to settle, anyone
## else is off.
func _meet_again() -> void:
	for id: int in _grudges.keys():
		var grudge: Dictionary = _grudges[id]
		var who: Variant = grudge["who"]
		if not is_instance_valid(who) or _now > grudge["until"]:
			_grudges.erase(id)
			continue
		if grudge["count"] < 2 or _now < grudge["told"] or world.player.vehicle != null or not (who.state == "walk" or who.state == "busy") or who.needed or not who.visible:
			continue
		if _flat(who.global_position, world.player.global_position) > KNOWS_YOU or not _open(who.global_position, world.player.global_position):
			continue
		grudge["told"] = _now + 40.0
		say(who, "react_again")
		who.confront(world.player)


## Walking into someone: they give way and say something; again, they stand up to you; and
## once more, whoever has the temper for it goes for you.
func _look_for_bumps() -> void:
	var player: Node3D = world.player
	var from := _was_at
	_was_at = player.global_position
	if player.vehicle != null or player.thrown or from == Vector3.INF:
		return
	var went := _flat(from, _was_at)
	if went < 1.2 * EVERY or went > 3.0:
		return
	for person: Node3D in Nearby.around(&"npc", _was_at, BUMP + went):
		if person.is_in_group("police") or not (person.state == "walk" or person.state == "busy") or person.needed or absf(person.global_position.y - _was_at.y) > 1.0:
			continue
		var on := Geometry3D.get_closest_point_to_segment(person.global_position, from, _was_at)
		if _flat(on, person.global_position) < BUMP:
			_bumped(person, _was_at - from)
	if went > RUNS * EVERY:
		_let_you_by((_was_at - from) / EVERY)


## Whoever is about to be run into, and sees it coming, takes a step out of the way.
func _let_you_by(goes: Vector3) -> void:
	goes.y = 0.0
	var to := _was_at + goes * LETS_BY
	for person: Node3D in Nearby.around(&"npc", (_was_at + to) * 0.5, goes.length() * LETS_BY * 0.5 + BUMP):
		if person.role != &"pedestrian" or person.state != "walk" or person.needed or not person.visible or person.is_crossing() or absf(person.global_position.y - _was_at.y) > 1.0:
			continue
		var off := person.global_position - Geometry3D.get_closest_point_to_segment(person.global_position, _was_at, to)
		off.y = 0.0
		if off.length() > BUMP or (-person.global_basis.z).dot((_was_at - person.global_position).normalized()) < SEES_YOU:
			continue
		var over := Vector3(-goes.z, 0.0, goes.x).normalized()
		if over.dot(off) < 0.0 or (off.length() < 0.05 and person.get_instance_id() % 2 == 0):
			over = -over
		var aside := person.position + over * (BUMP + 0.3 - absf(off.dot(over)))
		if world.wanted._clear_line(person.global_position, aside, false):
			person.do({"way": [aside], "pace": 2.6, "face": world.player, "seconds": 1.1})


func _bumped(person: Node3D, along: Vector3) -> void:
	var known: Dictionary = _grudges.get(person.get_instance_id(), {})
	if known.get("bumped", -INF) > _now - 1.2:
		return  # (the same step into them)
	var again: bool = known.get("bumped", -INF) > _now - BUMPS_COUNT
	var grudge := _grudge(person)
	grudge["bumped"] = _now
	grudge["bumps"] = grudge["bumps"] + 1 if again else 1
	if grudge["bumps"] >= 3 and (person.fighter or person.role == &"gang") and person.may("fight"):
		grudge["count"] += 1
		say(person, "react_enough")
		person.confront(world.player)
		return
	person.jostled(along)
	# A step out of your way, to whichever side of it they are on, and round to face you.
	var over := Vector3(-along.z, 0.0, along.x).normalized()
	if over.dot(person.global_position - _was_at) < 0.0:
		over = -over
	var argues: bool = grudge["bumps"] >= 2
	var role_line := "react_argue" if argues else "react_bump"
	person.do({"way": [person.position + over * 0.55], "pace": 2.6, "face": world.player, "pose": "talk" if argues else "stand", "seconds": 4.0 if argues else 1.4})
	say(person, role_line)


# --- Sirens --------------------------------------------------------------------------------

func _hear_sirens() -> void:
	for car: Node3D in Nearby.around(&"on_wheels", world.player.global_position, 60.0):
		if not car.siren_on():
			continue
		var id := car.get_instance_id()
		if _sirens.get(id, -INF) > _now - SIREN_AGAIN:
			continue
		_sirens[id] = _now
		happened("siren", car.global_position, car)


# --- What they say -------------------------------------------------------------------------

## Any line of this name nobody has said for a while, if you are near enough to hear it.
func say(person: Node3D, line: String, always := false) -> bool:
	if _flat(person.global_position, world.wanted.player_position()) > HEARD or (_now < _quiet_until and not always):
		return false
	var fresh: Array[String] = []
	var n := 1
	while Content.strings["en"].has("%s_%d" % [line, n]):
		var key := "%s_%d" % [line, n]
		if _said.get(key, -INF) < _now - SAID_AGAIN:
			fresh.append(key)
		n += 1
	if fresh.is_empty():
		return false
	var chosen: String = fresh[rng.randi() % fresh.size()]
	_said[chosen] = _now
	_quiet_until = _now + HUSH
	GameState.say(person.name_text if person.get("name_text") else Content.t("gang_member" if person.role == &"gang" else "police_officer" if person.is_in_group("police") else "bystander"), Content.t(chosen), person)
	return true


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
