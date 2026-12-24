extends "res://core/phone_app.gd"
## Money: what you have and what your shares are worth, what came in and went out lately,
## what your places bring, and what there is to buy.

const MOVES := 8

## What came and went: [{"by": credits, "at": the clock}], the newest last.
var _moves: Array[Dictionary] = []


func _ready() -> void:
	super()
	GameState.money_changed.connect(func(by: int) -> void:
		_moves.append({"by": by, "at": world.day_night.clock_text()})
		if _moves.size() > MOVES:
			_moves.pop_front()
		refresh())


func listen() -> void:
	system("businesses").changed.connect(refresh)


func fill() -> void:
	note(Content.t("bank_have"))
	words(GameState.format_money(GameState.money), Style.MONEY, 34)
	var shares: int = system("market").worth()
	if shares > 0:
		words(Content.t("bank_shares", [GameState.format_money(shares)]), Style.MUTED, 14)
	_places(system("businesses"))
	if not _moves.is_empty():
		note(Content.t("bank_moves"))
		for k in _moves.size():
			var one := _moves[-1 - k]
			var came := int(one["by"]) > 0
			row(&"", Content.t("bank_in" if came else "bank_out"), one["at"], ("+" if came else "") + GameState.format_money(int(one["by"])), Style.MONEY if came else Style.LOSS)


func _places(businesses: Node) -> void:
	var mine: Array = businesses.all().filter(func(def: Dictionary) -> bool: return businesses.owned.has(def["id"]))
	var others: Array = businesses.all().filter(func(def: Dictionary) -> bool: return not businesses.owned.has(def["id"]))
	if not mine.is_empty():
		note(Content.t("bank_yours"))
	for def: Dictionary in mine:
		var own: Dictionary = businesses.owned[def["id"]]
		var days: int = businesses.WEEK - (world.day_night.day - int(own["paid"]))
		row(&"yours", Content.display_name(def), Content.t("bank_pays_in", [days]), GameState.format_money(int(def["weekly"])), Style.MONEY, show_way.bind(businesses.where(def["id"])))
	if not others.is_empty():
		note(Content.t("bank_for_sale"))
	for def: Dictionary in others:
		row(&"sale", Content.display_name(def), Content.t("business_pays", [GameState.format_money(int(def["weekly"]))]), GameState.format_money(int(def["price"])), Style.TEXT, show_way.bind(businesses.where(def["id"])))
