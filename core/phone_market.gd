extends "res://core/phone_app.gd"
## The market (core/market.gd) on the phone: every company with its price and the day it
## has had; behind each, three days of it as a line, and buttons to buy and sell.

var _picked := ""


func listen() -> void:
	system("market").changed.connect(refresh)
	GameState.money_changed.connect(func(_by: int) -> void: refresh())


func go_back() -> void:
	if _picked == "":
		super()
	else:
		_picked = ""
		refresh()


func opened() -> void:
	_picked = ""
	super()


func _open_page(id: String) -> void:
	_picked = id
	refresh()


static func _percent(share: float) -> String:
	return "%+.1f%%" % (share * 100.0)


func fill() -> void:
	var market := system("market")
	if _picked != "":
		_page(market, Content.companies[_picked])
		return
	if market.worth() > 0:
		note(Content.t("bank_shares", [GameState.format_money(market.worth())]))
	for def: Dictionary in market.companies():
		var id: String = def["id"]
		var change: float = market.day_change(id)
		var own: int = market.shares(id)
		var about := Content.t("market_own", [own]) if own > 0 else Content.display_name(def)
		row(&"", "%s   %.2f" % [def["code"], market.price(id)], about, _percent(change), Style.MONEY if change >= 0.0 else Style.LOSS, _open_page.bind(id))


func _page(market: Node, def: Dictionary) -> void:
	var id: String = def["id"]
	var change: float = market.day_change(id)
	words(Content.display_name(def), Style.TEXT, 20)
	words(Content.words(def["about"]), Style.MUTED, 13)
	words("%.2f   %s" % [market.price(id), _percent(change)], Style.MONEY if change >= 0.0 else Style.LOSS, 26)
	_list.add_child(_line(market.board[id]["past"], change >= 0.0))
	var own: int = market.shares(id)
	if own > 0:
		var paid := int(market.held[id]["paid"])
		words(Content.t("market_have", [own, GameState.format_money(market.brings(id, own)), GameState.format_money(paid)]))
		var some := maxi(1, own / 2)
		pills([[Content.t("market_sell", [some]), market.sell.bind(id, some)], [Content.t("market_sell_all"), market.sell.bind(id, own)]])
	var most := maxi(0, int(GameState.money / (market.price(id) * (1.0 + market.FEE))))
	var offers := []
	for count: int in [1, 10, most]:
		if count > 0 and count <= most and not offers.any(func(one: Array) -> bool: return one[2] == count):
			offers.append([Content.t("market_buy", [count]), market.buy.bind(id, count), count])
	if offers.is_empty():
		words(Content.t("market_short"), Style.MUTED, 13)
	else:
		pills(offers.map(func(one: Array) -> Array: return [one[0], one[1], true]))


## Three days of prices, on the scale they moved in.
func _line(past: Array, up: bool) -> Control:
	var paper := Control.new()
	paper.custom_minimum_size.y = 120
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.draw.connect(func() -> void:
		if past.size() < 2:
			return
		var low: float = past.min()
		var high: float = past.max()
		var room := maxf(high - low, high * 0.004)
		var color := Style.MONEY if up else Style.LOSS
		var points := PackedVector2Array()
		for k in past.size():
			points.append(Vector2(paper.size.x * k / (past.size() - 1.0), 10.0 + (high - float(past[k])) / room * 96.0))
		for k in 3:
			var y := 10.0 + 48.0 * k
			paper.draw_line(Vector2(0, y), Vector2(paper.size.x, y), Color(1, 1, 1, 0.07), 1.0)
		for k in range(1, points.size()):
			paper.draw_polygon(PackedVector2Array([points[k - 1], points[k], Vector2(points[k].x, 118), Vector2(points[k - 1].x, 118)]),
				PackedColorArray([Color(color, 0.22), Color(color, 0.22), Color(color, 0.0), Color(color, 0.0)]))
		paper.draw_polyline(points, color, 2.4, true)
		paper.draw_circle(points[-1], 4.0, color, true, -1.0, true))
	return paper
