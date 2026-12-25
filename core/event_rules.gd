extends RefCounted
## What takes a story in the street (core/random_events.gd) from one stage to the next: the
## "if" of each line of a stage's "next". Several in a list must all be so. "who" is one of the
## cast (or "dog", "place": where it is set up), "near" and "metres" are in m, and "for"
## asks that it is so for that many seconds.
##   time       so many "seconds" into this stage
##   beside     you are on foot beside "who" ("near"), who is on their feet and about it
##   between    you are on foot beside "who", in the middle of a fight
##   caught     you have hold of "who", who runs, or your weapon on them; or stand by them, down
##   got_away   "who" is more than "metres" from you
##   left       you are more than "metres" from where it is
##   stopped    everyone "foul" in it is down, or runs, or has had enough
##   down       "who" (or anyone in it) lies there
##   hurt       you did something to "who" (or to anyone in it who is not "foul"); did somebody
##              else, it is over, and nobody holds it against you
##   scared     "who" runs
##   bold       "who" is one to hit back
##   taken      you drive one of the cars in it
##   emptied    what lay there for the taking ("things") is gone
##   carrying   you have the "item" in your hands; "dropped": you have not
##   arrived    "who" is where they wanted to go
##   ready      your car stands beside theirs; "alongside": your boat lies by theirs
##   flew, fell   you were off a ramp again, and down on your wheels or not
##   first, beaten   you, or one of them, are at the end of the race
##   crowd      so many ("least") stand and watch "who"
##   police     an officer is beside "who" ("near")
##   led_away   "who" is in the hands of the police, or gone
##   pays       you have as much money as "money"

const CHECKS := ["time", "beside", "between", "caught", "got_away", "left", "stopped", "down", "hurt", "scared", "bold", "taken",
		"emptied", "carrying", "dropped", "arrived", "ready", "alongside", "flew", "fell", "first", "beaten", "crowd", "police", "led_away", "pays"]
const CAUGHT := 1.25
const BESIDE := 2.6
const ARRIVED := 7.0
const FINISH := 11.0
const ALONGSIDE := 11.0
## Someone who has taken this much, from you, has had enough.
const HAD_ENOUGH := 40.0

var events: Node
var world: Node


func _init(p_events: Node) -> void:
	events = p_events
	world = events.world


func so(rule: Dictionary) -> bool:
	var asked: Variant = rule["if"]
	for check: String in (asked if asked is Array else [asked]):
		if not _is(check, rule):
			return false
	return true


func _is(check: String, rule: Dictionary) -> bool:
	# (What needs nobody first: each is asked four times a second, core/random_events.gd.)
	if check == "time":
		return events.in_stage >= float(rule["seconds"])
	var you: Node3D = world.player
	var on_foot: bool = you.vehicle == null
	var name_of: String = rule.get("who", "")
	var who: Node3D = events.one_of(name_of)
	match check:
		"beside":
			return on_foot and _gap(name_of) < float(rule.get("near", BESIDE)) and (who == null or who.state in ["busy", "stand", "walk"])
		"between":
			return on_foot and _gap(name_of) < float(rule.get("near", 1.8)) and who != null and who.state == "fight"
		"caught":
			return _caught(name_of, who, _gap(name_of), on_foot)
		"got_away":
			return who == null and name_of != "dog" or _gap(name_of) > float(rule["metres"])
		"left":
			return _flat(events.where, world.wanted.player_position()) > float(rule["metres"])
		"stopped":
			return events.of_the("foul").all(_out_of_it)
		"down":
			return _those(rule, "").any(func(one: Node3D) -> bool: return one.state in ["down", "thrown"])
		"hurt":
			return _those(rule, "decent").any(_harmed)
		"scared":
			return who != null and who.state == "flee"
		"bold":
			return who != null and who.fighter
		"taken":
			return events.you_took_a_car()
		"emptied":
			return events.something_is_gone()
		"carrying":
			return GameState.carrying == rule["item"]
		"dropped":
			return GameState.carrying != rule["item"]
		"arrived":
			return events.goal != Vector3.INF and _flat(events.where_is(name_of), events.goal) < ARRIVED
		"ready":
			return not on_foot and not you.vehicle.def.get("water", false) and absf(you.vehicle.speed) < 2.0 \
					and _flat(you.vehicle.global_position, events.where_is("car")) < 12.0
		"alongside":
			return not on_foot and you.vehicle.def.get("water", false) and absf(you.vehicle.speed) < 2.5 \
					and _flat(you.vehicle.global_position, events.where_is("car")) < ALONGSIDE
		"flew", "fell":
			return events.flew == check
		"first":
			return not on_foot and _flat(world.wanted.player_position(), events.goal) < FINISH
		"beaten":
			return events.cars.any(func(car: Variant) -> bool: return is_instance_valid(car) and _flat(car.global_position, events.goal) < FINISH)
		"crowd":
			return who != null and events.watchers(who).size() >= int(rule["least"])
		"police":
			return who != null and Nearby.around(&"police", who.global_position, float(rule["near"])).any(func(cop: Node3D) -> bool: return cop.get("job") != null and _flat(cop.global_position, who.global_position) < float(rule["near"]))
		"led_away":
			return who == null or who.has_meta(&"led_away")
		"pays":
			return GameState.money >= int(rule["money"])
	return false


## How far you are from them (m).
func _gap(name_of: String) -> float:
	return _flat(events.where_is(name_of), world.wanted.player_position())


## Whoever a line is about: "who", or all in it, or all in it who are not up to something.
func _those(rule: Dictionary, kind: String) -> Array:
	var who: Node3D = events.one_of(rule.get("who", ""))
	return [who] if who else events.of_the(kind) if not rule.has("who") else []


func _caught(name_of: String, who: Node3D, gap: float, on_foot: bool) -> bool:
	if name_of == "dog":
		return on_foot and gap < CAUGHT + 0.3
	if who == null:
		return false
	if not on_foot:
		return false
	return gap < BESIDE and (who.state in ["down", "thrown"] or (who.state == "fight" and who.health < 80.0)) \
			or who.state == "flee" and (gap < CAUGHT or held_up(who, 9.0))


func _out_of_it(one: Node3D) -> bool:
	return one.state in ["down", "thrown", "flee"] or (one.health <= HAD_ENOUGH and _harmed(one))


## A rule about somebody "hurt", and they lie there, by a blow that was not yours: a stray
## bullet, a car, a quarrel of theirs. (Unless one of `all` is about whoever is down.)
func hurt_by_another(rule: Dictionary, all: Array) -> bool:
	if not (rule["if"] is String and rule["if"] == "hurt") or all.any(func(other: Dictionary) -> bool:
			return other["if"] is String and other["if"] == "down" and other.get("who", rule.get("who", "")) == rule.get("who", "")):
		return false
	return _those(rule, "decent").any(func(one: Node3D) -> bool:
		return one.state in ["down", "thrown"] and not _harmed(one))


## By you: they hold it against you, or lie there because of you.
func _harmed(one: Node3D) -> bool:
	var reactions: Node = world.systems.get("reactions")
	return (one.state in ["down", "thrown"] and one.hurt_by_you) or (reactions != null and reactions.holds_against_you(one) >= 2)


## Is your weapon up, and on this one?
func held_up(who: Node3D, within: float) -> bool:
	var reactions: Node = world.systems.get("reactions")
	return reactions != null and reactions.at_gunpoint(who, within)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
