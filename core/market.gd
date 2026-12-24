extends Node
## A small market in the companies you see around town (content/regions/<region>/companies/).
## Every hour each price takes a step: a little luck, a pull back to what the company is
## worth, and what has happened since: a hold-up is bad for whoever sells food, a fare is
## good for the cab company, and some things a mission makes true move a price for good.
##
## The luck is seeded by the company, the day and the hour, so the same hours always bring
## the same prices, whether you play through them or sleep.

## The share of the way back to its worth a price goes in an hour.
const PULL := 0.05
## What happened wears off: this share of it is left an hour later.
const WEARS := 0.93
const KEPT := 72
## The broker's part of every trade.
const FEE := 0.01
## Nothing falls below this share of where it started.
const FLOOR := 0.08
## At most this many hours are caught up with at once (a week).
const CATCH_UP := 168

signal changed

var world: Node
## company id -> {"price", "worth" (what it is pulled to), "stir" (what happened, as a
## share), "past": [prices, the newest last]}
var board := {}
## company id -> {"shares", "paid" (for all of them)}
var held := {}
## The hour it was last reckoned at, counted from the start of the game.
var _hour := 0


func setup(p_world: Node) -> void:
	world = p_world
	_open()
	_listen.call_deferred()  # (when all the systems stand)


func _listen() -> void:
	GameState.crime.connect(func(kind: String, _where: Vector3, by: Node) -> void:
		if by == world.player:
			stir(kind))
	world.systems["missions"].fact_changed.connect(_on_fact)
	world.systems["businesses"].bought.connect(func() -> void: stir("business"))
	world.systems["cash_van"].opened.connect(func(_amount: int) -> void: stir("cash_van"))
	world.taxi_fares.paid.connect(func(_amount: int) -> void: stir("fare"))


## Every price where it starts, with the days before the game behind it.
func _open() -> void:
	board.clear()
	held.clear()
	_hour = _hours_now() - KEPT
	for def: Dictionary in companies():
		board[def["id"]] = {"price": float(def["price"]), "worth": float(def["price"]), "stir": 0.0, "past": []}
	_catch_up()


func companies() -> Array:
	return Content.companies.values().filter(func(def: Dictionary) -> bool: return String(def["id"]).begins_with(GameState.region_id + "."))


func _hours_now() -> int:
	return world.day_night.day * 24 + int(world.day_night.time_of_day)


func _process(_delta: float) -> void:
	if _hours_now() > _hour:
		_catch_up()


func _catch_up() -> void:
	var now := _hours_now()
	_hour = clampi(_hour, now - CATCH_UP, now)
	while _hour < now:
		_hour += 1
		var sky: String = world.weather.state if _hour == now and world.get("weather") else ""
		for def: Dictionary in companies():
			_step(def, _hour, sky)
	changed.emit()


func _step(def: Dictionary, hour: int, sky: String) -> void:
	var one: Dictionary = board[def["id"]]
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([def["code"], hour])
	one["stir"] = (float(one["stir"]) + float(def["moved_by"].get(sky, 0.0))) * WEARS
	var price: float = one["price"]
	var pull: float = (float(one["worth"]) * (1.0 + float(one["stir"])) - price) * PULL
	price += pull + price * float(def["swing"]) * dice.randf_range(-1.0, 1.0)
	one["price"] = snappedf(maxf(price, float(def["price"]) * FLOOR), 0.01)
	one["past"].append(one["price"])
	if one["past"].size() > KEPT:
		one["past"].pop_front()


## Something happened that moves prices: at once by most of it, and it wears off.
func stir(what: String) -> void:
	for def: Dictionary in companies():
		var by := float(def["moved_by"].get(what, 0.0))
		if by != 0.0:
			var one: Dictionary = board[def["id"]]
			one["stir"] = clampf(float(one["stir"]) + by, -0.6, 0.6)
			one["price"] = snappedf(maxf(float(one["price"]) * (1.0 + by * 0.7), float(def["price"]) * FLOOR), 0.01)
			changed.emit()


## Something in the story came true: that is what the company is worth now, for good.
func _on_fact(fact: String) -> void:
	var missions: Node = world.systems["missions"]
	for def: Dictionary in companies():
		var worth := float(def["price"])
		var was: float = board[def["id"]]["worth"]
		for cause: String in def["moved_by"]:
			if cause.get_slice("=", 0) in missions.facts and missions.holds(cause):
				worth *= 1.0 + float(def["moved_by"][cause])
		board[def["id"]]["worth"] = worth
		if not is_equal_approx(worth, was) and fact != "":
			board[def["id"]]["price"] = snappedf(float(board[def["id"]]["price"]) * lerpf(1.0, worth / was, 0.6), 0.01)
			changed.emit()


# --- Yours ------------------------------------------------------------------------------

func price(id: String) -> float:
	return board[id]["price"]


## Since the same hour yesterday, as a share.
func day_change(id: String) -> float:
	var past: Array = board[id]["past"]
	if past.size() < 2:
		return 0.0
	return price(id) / float(past[maxi(0, past.size() - 25)]) - 1.0


func shares(id: String) -> int:
	return int(held.get(id, {}).get("shares", 0))


## What so many would cost you now, or bring you.
func cost(id: String, count: int) -> int:
	return ceili(price(id) * count * (1.0 + FEE))


func brings(id: String, count: int) -> int:
	return floori(price(id) * count * (1.0 - FEE))


func buy(id: String, count: int) -> bool:
	if count <= 0 or not GameState.try_spend(cost(id, count)):
		return false
	var mine: Dictionary = held.get_or_add(id, {"shares": 0, "paid": 0})
	mine["paid"] = int(mine["paid"]) + cost(id, count)
	mine["shares"] = int(mine["shares"]) + count
	changed.emit()
	return true


func sell(id: String, count: int) -> bool:
	if count <= 0 or shares(id) < count:
		return false
	var mine: Dictionary = held[id]
	GameState.earn(brings(id, count))
	mine["paid"] = roundi(float(mine["paid"]) * (1.0 - float(count) / float(mine["shares"])))
	mine["shares"] = int(mine["shares"]) - count
	if int(mine["shares"]) == 0:
		held.erase(id)
	changed.emit()
	return true


## What all of yours would bring now.
func worth() -> int:
	var sum := 0
	for id: String in held:
		sum += brings(id, shares(id))
	return sum


# --- Kept -------------------------------------------------------------------------------

func save() -> Dictionary:
	var prices := {}
	for id: String in board:
		prices[id] = [board[id]["price"], snappedf(board[id]["stir"], 0.001)]
	return {} if prices.is_empty() else {"prices": prices, "held": held.duplicate(true)}


func restore(data: Dictionary) -> void:
	_open()
	_on_fact("")
	var prices: Dictionary = data.get("prices", {})
	for id: String in prices:
		if board.has(id):
			board[id]["price"] = float(prices[id][0])
			board[id]["stir"] = float(prices[id][1])
			board[id]["past"][-1] = board[id]["price"]
	held = (data.get("held", {}) as Dictionary).duplicate(true)
	for id: String in held.keys():
		if not board.has(id):
			held.erase(id)
	changed.emit()
