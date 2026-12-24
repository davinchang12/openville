extends Node
## Places of your own: shops of the city that are for sale (content/regions/<region>/
## businesses/). A board on the pavement says so; walk up to it and it says for how much.
## Bought, it pays you once a week, whoever runs it writes to you when it does, and now and
## then there is something only the owner can see to (missions with "if": "own_...").

const Places := preload("res://core/places.gd")
const MissionThing := preload("res://core/mission_thing.gd")

const WEEK := 7
## Where the board stands, seen with your back to the shop.
const BOARD_AT := [-1.7, 0.0, 1.0]
const BOARD := {"parts": [
	{"type": "rounded", "size": [0.62, 0.86, 0.035], "radius": 0.015, "offset": [0, 0.46, -0.11], "rot": [12, 0, 0], "color": "wall_white", "material": "paint"},
	{"type": "rounded", "size": [0.62, 0.86, 0.035], "radius": 0.015, "offset": [0, 0.46, 0.11], "rot": [-12, 0, 0], "color": "wall_white", "material": "paint"},
	{"type": "box", "size": [0.5, 0.2, 0.01], "offset": [0, 0.6, -0.105], "rot": [12, 0, 0], "color": "awning_green", "material": "paint"},
	{"type": "box", "size": [0.4, 0.035, 0.01], "offset": [0, 0.4, -0.147], "rot": [12, 0, 0], "color": "dark", "material": "paint"},
	{"type": "box", "size": [0.3, 0.035, 0.01], "offset": [0, 0.31, -0.166], "rot": [12, 0, 0], "color": "dark", "material": "paint"},
]}

signal changed
signal bought

var world: Node
## business id -> {"since": the day it was bought, "paid": the last day it paid, "made": all of it}
var owned := {}
var _boards := {}  # business id -> MissionThing
var _day := -1


func setup(p_world: Node) -> void:
	world = p_world
	for def: Dictionary in all():
		var at := Places.find(world, {"shop": def["shop"], "offset": BOARD_AT, "turn": 24})
		if not Places.known(at):
			continue
		var board: Node3D = MissionThing.new()
		board.setup(BOARD, at)
		board.when = func() -> bool: return board.visible and world.systems["missions"].run == null
		board.used.connect(func() -> void: offer(def["id"]))
		world.add_child(board)
		_boards[def["id"]] = board
	_day = world.day_night.day


## Those of this region, the cheapest first.
func all() -> Array:
	var mine := Content.businesses.values().filter(func(def: Dictionary) -> bool: return String(def["id"]).begins_with(GameState.region_id + "."))
	mine.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["price"]) < int(b["price"]))
	return mine


## How it stands with them (core/completion.gd).
func tally() -> Array[Dictionary]:
	return [{"name": "tally_properties", "sign": &"yours", "done": owned.size(), "of": all().size(), "weight": 7.0}]


func owns_shop(shop: String) -> bool:
	return owned.keys().any(func(id: String) -> bool: return Content.businesses.has(id) and Content.businesses[id]["shop"] == shop)


## Where it is, to go and see.
func where(id: String) -> Vector3:
	return _boards[id].global_position if _boards.has(id) else Vector3.INF


## Signs for the maps: what is for sale, once you have the money for it, and what is yours.
func signs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in _boards:
		if owned.has(id) or GameState.money >= int(Content.businesses[id]["price"]):
			out.append({"sign": &"yours" if owned.has(id) else &"sale", "at": _boards[id].global_position, "pin": &""})
	return out


## The board says what it costs, and you may say yes.
func offer(id: String) -> void:
	var def: Dictionary = Content.businesses[id]
	var price := GameState.format_money(int(def["price"]))
	var week := GameState.format_money(int(def["weekly"]))
	if GameState.money < int(def["price"]):
		GameState.say(Content.display_name(def), Content.t("business_dear", [price, week]))
		return
	world.systems["missions"].card.ask(Content.t("business_ask", [Content.display_name(def)]), [
		{"text": {"en": Content.t("business_buy", [price])}, "detail": {"en": Content.t("business_pays", [week]) + " " + Content.words(def["about"])}},
		{"text": {"en": Content.t("business_leave")}}], func(k: int) -> void:
			if k == 0:
				buy(id))


func buy(id: String) -> bool:
	var def: Dictionary = Content.businesses[id]
	if owned.has(id) or not GameState.try_spend(int(def["price"])):
		return false
	owned[id] = {"since": world.day_night.day, "paid": world.day_night.day, "made": 0}
	_take_in(id)
	bought.emit()
	GameState.notify(Content.t("business_yours", [Content.display_name(def)]))
	Audio.play_ui("sounds/cash.wav", -4.0)
	return true


## What being its owner makes so: no board, and the fact missions ask for.
func _take_in(id: String) -> void:
	if _boards.has(id):
		_boards[id].visible = false
	world.systems["missions"].come_true("own_" + id.get_slice(".", 1))
	changed.emit()


func _process(_delta: float) -> void:
	if world.day_night.day != _day:
		_day = world.day_night.day
		_pay()


## Every seven days from the day it was bought (several weeks at once, if they went by).
func _pay() -> void:
	for id: String in owned:
		var mine: Dictionary = owned[id]
		var weeks := (_day - int(mine["paid"])) / WEEK
		if weeks <= 0 or not Content.businesses.has(id):
			continue
		var def: Dictionary = Content.businesses[id]
		var amount := weeks * int(def["weekly"])
		mine["paid"] = int(mine["paid"]) + weeks * WEEK
		mine["made"] = int(mine["made"]) + amount
		GameState.earn(amount)
		GameState.notify(Content.t("business_week", [Content.display_name(def), GameState.format_money(amount)]))
		changed.emit()


# --- Kept -------------------------------------------------------------------------------

func save() -> Dictionary:
	return {} if owned.is_empty() else {"owned": owned.duplicate(true)}


func restore(data: Dictionary) -> void:
	owned = (data.get("owned", {}) as Dictionary).duplicate(true)
	_day = world.day_night.day
	for id: String in _boards:
		_boards[id].visible = not owned.has(id)
	changed.emit()
