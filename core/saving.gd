extends Node
## The player's games: eight slots and one the game keeps by itself. Each game has a slot of
## its own, which is where sleeping, F5 and the pause menu save it. Now and then, when
## nothing is going on that a save would spoil (`trouble`), it is kept in the one besides,
## which knows whose slot it is: carry on from there and you are back in that game.

const SaveFile := preload("res://core/save_file.gd")
const Settings := preload("res://core/settings.gd")

## Seconds of play from one save to the game keeping itself, and how often it looks again
## while there is trouble.
const EVERY := 90.0
const AGAIN := 4.0
const PICTURE := Vector2i(320, 180)

## The slot this game belongs to.
var slot := 1
## Seconds played, in this game.
var played := 0.0
## Whether the game keeps itself. (Only the one the player plays: the menu sees to it.)
var by_itself := false

var _world: Node
var _left := EVERY
var _to_write := {}  # what is kept in the next picture


func setup(world: Node) -> void:
	_world = world


## In the save: whose it is, for how long, and where and when, in words.
func save() -> Dictionary:
	return {"slot": slot, "played": roundi(played), "place": place(), "when": "%s, %s" % [_world.day_night.date_text(), _world.day_night.clock_text()]}


func restore(data: Dictionary) -> void:
	played = float(data.get("played", 0.0)) if SaveFile.is_number(data.get("played")) else 0.0


func _process(delta: float) -> void:
	if not by_itself:
		return
	played += delta
	_left -= delta
	if _left <= 0.0:
		_left = AGAIN
		if trouble() == "":
			_left = EVERY
			_to_write = _world.build_save_data()
	elif not _to_write.is_empty():
		# (In the picture after: both in one is felt.)
		SaveFile.write(SaveFile.path(SaveFile.AUTO), _to_write)
		_to_write = {}


## The game gone out of sight (another tab, another app) may never come back.
func _notification(what: int) -> void:
	if (what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED) and by_itself and (_left < EVERY - 10.0 or not _to_write.is_empty()) and trouble() == "":
		keep()


## Why a save now would be a poor one to come back to: "chase", "air", "water" or "busy".
## "": it would not.
func trouble() -> String:
	var player: CharacterBody3D = _world.player
	if GameState.health <= 0.0 or player.thrown:
		return "air"
	for system: Node in _world.systems.values():
		if system.has_method("may_save") and not system.may_save():
			return "busy"
	if _world.wanted.stars > 0:
		return "chase"
	if _world.systems["transit"].riding:
		return ""
	if player.vehicle:
		if player.vehicle.get("water"):
			return "water"
		return "" if player.vehicle.on_ground else "air"
	if player.swimming:
		return "water"
	return "" if player.is_on_floor() else "air"


## The game keeps itself, beside the player's own slots.
func keep() -> bool:
	_left = EVERY
	_to_write = {}
	return SaveFile.write(SaveFile.path(SaveFile.AUTO), _world.build_save_data())


## Saves this game in a slot, which is its own from then on.
func save_in(to: int, picture: Image = null) -> bool:
	_belongs_to(to)
	var beside := SaveFile.picture(GameState.save_path)
	if FileAccess.file_exists(beside):
		DirAccess.remove_absolute(beside)
	if picture:
		picture.save_jpg(beside, 0.8)
	_left = EVERY
	return _world.save_game()


## Carries on with the game in a slot (0: the one the game kept by itself).
func load_from(from: int) -> bool:
	var data: Dictionary = SaveFile.read(SaveFile.path(from))["data"]
	if data.is_empty():
		return false
	_to_write = {}
	_belongs_to(slot_of(from, data))
	_world.apply(data)
	_left = EVERY
	return true


func start_new(to: int) -> void:
	_to_write = {}
	_leave_nothing_behind()
	SaveFile.remove(SaveFile.path(to))
	_belongs_to(to)
	_world.apply({})
	_left = EVERY


func _belongs_to(to: int) -> void:
	slot = to
	GameState.save_path = SaveFile.path(to)


## A new game is about to be kept where the last one was: if that is the furthest its
## player got, it goes to their own slot first.
func _leave_nothing_behind() -> void:
	var last: Dictionary = SaveFile.read(SaveFile.path(SaveFile.AUTO))["data"]
	if last.is_empty():
		return
	var own := SaveFile.path(slot_of(SaveFile.AUTO, last))
	if String(last.get("saved_at", "")) >= String(SaveFile.read(own)["data"].get("saved_at", "")):
		SaveFile.write(own, last)
		SaveFile.remove(SaveFile.path(SaveFile.AUTO))


static func slot_of(from: int, data: Dictionary) -> int:
	if from != SaveFile.AUTO:
		return from
	var told: Variant = data.get("systems", {}).get("saving", {}).get("slot")
	return clampi(int(told), 1, SaveFile.SLOTS) if SaveFile.is_number(told) else 1


# --- What there is to choose from ---------------------------------------------------------

## What is in a slot, for its card: {slot, state (see SaveFile.read; "elsewhere": in another
## region), place, when, played, saved_at, hour, picture}.
static func card(of: int) -> Dictionary:
	var file := SaveFile.path(of)
	var found := SaveFile.read(file)
	var data: Dictionary = found["data"]
	var out := {"slot": of, "state": found["state"], "place": "", "when": "", "played": 0.0, "saved_at": "", "hour": 12.0, "picture": SaveFile.picture(file)}
	if found["state"] != "fine":
		return out
	if data["region"] != GameState.region_id:
		out["state"] = "elsewhere"
		out["place"] = Content.display_name(Content.regions.get(data["region"], {"id": data["region"]}))
	out["saved_at"] = data.get("saved_at", "")
	out["hour"] = data.get("time_of_day", 12.0)
	var told: Dictionary = data.get("systems", {}).get("saving", {})
	for name: String in ["place", "when"]:
		if told.get(name) is String and out[name] == "":
			out[name] = told[name]
	if SaveFile.is_number(told.get("played")):
		out["played"] = told["played"]
	if out["place"] == "":  # (from before they said where)
		out["place"] = Content.display_name(GameState.region())
	return out


## Where the player got last, whoever kept it: the slot to carry on from, or -1.
static func latest() -> int:
	var best := -1
	var newest := ""
	for of in SaveFile.SLOTS + 1:
		var one := card(of)
		if one["state"] == "fine" and (best < 0 or one["saved_at"] > newest):
			best = of
			newest = one["saved_at"]
	return best


## The first slot nobody has saved in, or -1. (Nor one whose game the game itself keeps.)
static func free_slot() -> int:
	var kept: Dictionary = SaveFile.read(SaveFile.path(SaveFile.AUTO))["data"]
	for of in range(1, SaveFile.SLOTS + 1):
		if not SaveFile.exists(SaveFile.path(of)) and (kept.is_empty() or slot_of(SaveFile.AUTO, kept) != of):
			return of
	return -1


# --- Where you are, in words --------------------------------------------------------------

const BESIDE := 45.0

## "Sunset Diner, Bayport": by the nearest shop in the city, the town or village out of it.
func place() -> String:
	var at: Vector3 = _world.player.global_position
	var flat := Vector2(at.x, at.z)
	var city := Content.display_name(GameState.region())
	var gen: RefCounted = _world.world_gen
	if gen == null or gen.in_city(at.x, at.z):
		if _world.home and _world.home.global_position.distance_to(at) < 9.0:
			return "%s, %s" % [Content.t("place_home"), city]
		var nearest := ""
		var least := BESIDE
		for shop: Dictionary in _world.jobs.shops:
			var far := Vector2(shop["pos"].x, shop["pos"].z).distance_to(flat)
			if far < least:
				least = far
				nearest = String(shop["name"]).capitalize()
		return city if nearest == "" else "%s, %s" % [nearest, city]
	for settled: Dictionary in gen.roads.settlements if gen.roads else []:
		if settled["center"].distance_to(flat) < float(settled["radius"]) + BESIDE:
			return String(settled["name"])
	return Content.t("place_sea" if _world.water and _world.water.over_ground(at.x, at.z) > 0.0 else "place_country", [city])
