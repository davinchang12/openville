extends Node
## What is left of something that happened in the street once it is over (core/random_events.gd):
## the "after" of the way it ended, for as many days as it says. Kept in the save.
##
##   {"do": "knows", "line", "days", "glad"}   whoever it was ("who") is about there again within
##       so many days and knows you: they say `line`, or, not glad to see you, are off
##   {"do": "shop", "how", "days"}   the shop it was in: "grateful" (cheaper for you), "closed" (it
##       does not open), "barred" (you are not served in that shirt, as after a robbery of yours)
##   {"do": "word", "line", "days", "money"}   somebody writes to you after so many days
##       ([soonest, latest]), and may send something
##   {"do": "police", "by"}   they think better of you: the next small thing is let go, once
##       for each
##   {"do": "gang", "by"}     whoever's streets those are, by so much more (core/gangs.gd)

const DOES := ["knows", "shop", "word", "police", "gang"]
const HOWS := ["grateful", "closed", "barred"]
const EVERY := 1.0
## What you pay of the price where they are grateful.
const CHEAPER := 0.7
## The police let go no more than this (core/crimes.gd "heat"), and owe you so much at most.
const SMALL := 0.6
const OWED_AT_MOST := 2
## Nobody is met again sooner than so many days after, nor further than this from where it was (m).
const MET_AFTER := 0.15
const AROUND := 260.0
## Written to by day, one at a time.
const HOURS := Vector2(9.0, 21.0)
## A shop shuts once you are this far from its door (m).
const UNSEEN := 45.0
const MOST_KEPT := 12

var world: Node
var rng := RandomNumberGenerator.new()
## Who knows you: {"who" (one of the leads), "look", "name", "line", "glad", "at", "from", "until"}, in days.
var known: Array[Dictionary] = []
## What is still to be written: {"who", "name", "line", "money", "on"}.
var words: Array[Dictionary] = []
var shops: Dictionary = {}  # shop -> {"how", "until"}
var owed := 0
var _tick := 0.0


func setup(p_world: Node) -> void:
	world = p_world
	rng.seed = hash("aftermath")


## Days since the start, by the clock.
func today() -> float:
	return world.day_night.day + world.day_night.time_of_day / 24.0


## `events`: core/random_events.gd, with everyone still in it.
func left_by(events: Node, after: Array) -> void:
	for one: Dictionary in after:
		var days: Variant = one.get("days", 1)
		match String(one["do"]):
			"knows":
				var who: Node3D = events.one_of(one["who"])
				if who:
					known.append({"who": GameState.who, "look": events.look_of(who), "name": events.name_of(one["who"]), "line": one["line"], "glad": one.get("glad", true),
							"at": [snappedf(events.where.x, 0.1), snappedf(events.where.y, 0.1), snappedf(events.where.z, 0.1)], "from": snappedf(today() + MET_AFTER, 0.001), "until": snappedf(today() + float(days), 0.001)})
					if known.size() > MOST_KEPT:
						known.pop_front()
			"word":
				words.append({"who": GameState.who, "name": events.name_of(one.get("who", "")), "line": one["line"], "money": int(one.get("money", 0)),
						"on": snappedf(today() + rng.randf_range(float(days[0]), float(days[1])), 0.001)})
				if words.size() > MOST_KEPT:
					words.pop_front()
			"shop":
				_shop(events.shop(), one["how"], float(days))
			"police":
				owed = mini(owed + int(one.get("by", 1)), OWED_AT_MOST)
			"gang":
				var gang: String = world.systems["gangs"].turf_at(events.where)
				if gang != "":
					world.systems["gangs"].moved(gang, float(one["by"]))


# --- The shop it was in ----------------------------------------------------------------------

func _shop(shop: String, how: String, days: float) -> void:
	if shop == "":
		return
	if how == "barred":
		world.systems["robbery"].remember(shop)
		return
	shops[shop] = {"how": how, "until": snappedf(today() + days, 0.001)}


func _is(shop: String, how: String) -> bool:
	return shops.has(shop) and shops[shop]["how"] == how and today() < float(shops[shop]["until"])


## Shut for now, whatever the hour? (Not with you in it, nor before your eyes.)
func closed(shop: String) -> bool:
	return _is(shop, "closed") and shops[shop].get("shut", false)


func _shut_and_open() -> void:
	for shop: String in shops.keys():
		if today() >= float(shops[shop]["until"]):
			shops.erase(shop)
			world.update_shops()
		elif shops[shop]["how"] == "closed" and not shops[shop].get("shut", false) and _far_from(shop):
			shops[shop]["shut"] = true
			world.update_shops()


func _far_from(shop: String) -> bool:
	return not world.shop_counters.any(func(counter: Dictionary) -> bool:
		return counter["shop"] == shop and (counter["door"] as Transform3D).origin.distance_to(world.wanted.player_position()) < UNSEEN)


## What of a price is asked of you at a till by its key ("shop:..."; core/world_item.gd).
func share_of_price(key: String) -> float:
	return CHEAPER if _is(key.trim_prefix("shop:"), "grateful") else 1.0


# --- The police ------------------------------------------------------------------------------

## Something small, and they owe you one: they let it go.
func looks_away(heat: float) -> bool:
	if owed <= 0 or heat > SMALL:
		return false
	owed -= 1
	return true


# --- Somebody you know -----------------------------------------------------------------------

## Whoever could be met again where you are, as something to begin (core/random_events.gd), or {}.
func somebody_you_know() -> Dictionary:
	var now := today()
	known = known.filter(func(one: Dictionary) -> bool: return now < float(one["until"]))
	for one in known:
		if one["who"] == GameState.who and now > float(one["from"]) and Content.vec3(one["at"]).distance_to(world.wanted.player_position()) < AROUND:
			known.erase(one)
			return _met(one)
	return {}


## Somebody stands there. Come by, and they know you.
func _met(one: Dictionary) -> Dictionary:
	var glad: bool = one["glad"]
	return {"id": "base.again", "place": "corner", "about": "them", "cast": [{"as": "them", "name": one["name"], "at": [0.0, 0.0], "pose": "phone", "look": one["look"]}],
			"stages": {"there": {"next": [{"if": "beside", "who": "them", "near": 6.0, "to": "met"}, {"if": "time", "seconds": 90.0, "to": "passed"}]}},
			"ends": {"met": {"say": one["line"], "by": "them", "cast": {"them": {"faces": "you", "pose": "talk", "seconds": 5.0} if glad else {"wants": "flee"}}}, "passed": {}}}


# --- Word from them --------------------------------------------------------------------------

func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = EVERY
	_shut_and_open()
	if words.is_empty() or world.wanted.stars > 0 or world.systems["missions"].run:
		return
	var hour: float = world.day_night.time_of_day
	if hour < HOURS.x or hour > HOURS.y:
		return
	for word in words:
		if word["who"] == GameState.who and today() >= float(word["on"]):
			words.erase(word)
			_write(word)
			return


func _write(word: Dictionary) -> void:
	world.systems["missions"].tell(word["name"], Content.said(word["line"]))
	if int(word["money"]) > 0:
		GameState.earn(int(word["money"]))


# --- Kept ------------------------------------------------------------------------------------

func save() -> Dictionary:
	var kept := {}
	if not known.is_empty():
		kept["known"] = known.duplicate(true)
	if not words.is_empty():
		kept["words"] = words.duplicate(true)
	if not shops.is_empty():
		kept["shops"] = shops.duplicate(true)
	if owed > 0:
		kept["owed"] = owed
	return kept


func restore(data: Dictionary) -> void:
	known.assign((data.get("known", []) as Array).duplicate(true))
	words.assign((data.get("words", []) as Array).duplicate(true))
	shops = (data.get("shops", {}) as Dictionary).duplicate(true)
	owed = int(data.get("owed", 0))
	world.update_shops()
