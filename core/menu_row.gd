extends Control
## One line of a menu (core/menu.gd), drawn whole: something to do, something to choose, a
## key to move, or the card of a saved game. The one you are on is lit: the sun's colour
## behind it, dark letters on it. A finger has no place it is on, so there only what you
## touch is lit, and the one line most people want.
##
## `row`: {"kind", "text", "under" (a smaller line), "first" (lit for a finger too),
##   "off" (cannot be chosen now)} and for its kind:
##   go      something to do
##   back    the same, as an arrow
##   tab     a page of the settings, "on" the one that is open
##   head    only words
##   tally   only words too: what there is, "said" how much of it is done, "share" the same as a bar
##   choice  "of" the names to pick from, "names" how they are said, "value"
##   level   "from", "to", "step", "value", "said" how the value is said
##   toggle  "value"
##   key     "desk", "pad": the names of the keys it is on, "warn": who else is on them
##   card    see core/menu_card.gd

const Style := preload("res://core/ui_style.gd")

## Pressed: do it.
signal pressed
## A choice, a level or a switch is this now.
signal changed(value: Variant)

const INSET := 20.0

## A finger was the last thing to touch the menu: nothing is lit for being the one you are on.
static var by_finger := false

var row: Dictionary
## Letter size; the rest goes by it.
var type := 22

var _down := false
var _pulling := false


func _init(p_row: Dictionary, p_type: int) -> void:
	row = p_row
	type = p_type
	focus_mode = Control.FOCUS_NONE if row["kind"] == "head" or row.get("off", false) else Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size.y = _height()


func _ready() -> void:
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	mouse_entered.connect(func() -> void:
		if focus_mode == Control.FOCUS_ALL and not by_finger:
			grab_focus())


func _height() -> float:
	if row["kind"] == "head":
		return type * 1.9
	return maxf(48.0, type * 1.75) + (_small() * 1.3 if row.get("under", "") != "" else 0.0)


func _small() -> int:
	return maxi(13, roundi(type * 0.62))


func lit() -> bool:
	return _down or (has_focus() if not by_finger else row.get("first", false))


# --- Used with a finger, a mouse, keys or a pad -------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if focus_mode == Control.FOCUS_NONE:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_down = true
			if row["kind"] == "level" and _track().grow(18.0).has_point(event.position):
				_pulling = true
				_pull(event.position.x)
				accept_event()
		else:
			var meant := _down and not _pulling and Rect2(Vector2.ZERO, size).has_point(event.position)
			_down = false
			_pulling = false
			if meant:
				_use(event.position.x)
		queue_redraw()
	elif event is InputEventMouseMotion and _pulling:
		_pull(event.position.x)
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		_use(INF)
		accept_event()
	elif row["kind"] in ["choice", "level", "toggle"] and (event.is_action_pressed("ui_left", true) or event.is_action_pressed("ui_right", true)):
		_step(-1 if event.is_action("ui_left") else 1)
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCROLL_BEGIN:  # (a finger that pulls the list along means none of its lines)
		_down = false
		queue_redraw()


func _use(x: float) -> void:
	match row["kind"]:
		"choice":
			_step(-1 if x < _values_from() + (size.x - _values_from()) * 0.4 and x > _values_from() else 1)
		"toggle":
			_step(1)
		"level":
			pass
		_:
			pressed.emit()


func _step(way: int) -> void:
	match row["kind"]:
		"choice":
			var of: Array = row["of"]
			_make_it(of[posmod(of.find(row["value"]) + way, of.size())])
		"toggle":
			_make_it(not row["value"])
		"level":
			_make_it(clampf(snappedf(row["value"] + way * row["step"], row["step"]), row["from"], row["to"]))


func _pull(x: float) -> void:
	var track := _track()
	var along := clampf((x - track.position.x) / track.size.x, 0.0, 1.0)
	_make_it(snappedf(lerpf(row["from"], row["to"], along), row["step"]))


func _make_it(value: Variant) -> void:
	if value != row["value"]:
		row["value"] = value
		changed.emit(value)
		queue_redraw()


# --- Drawn --------------------------------------------------------------------------------

func _values_from() -> float:
	return size.x * 0.5


func _track() -> Rect2:
	var from := _values_from() + 10.0
	return Rect2(from, _middle() - 3.0, size.x - from - INSET - type * 3.4, 6.0)


## The height of the line itself, without what is under it.
func _middle() -> float:
	return custom_minimum_size.y * 0.5 - (_small() * 0.65 if row.get("under", "") != "" else 0.0)


func _draw() -> void:
	var on := lit()
	var ink := Style.DUSK if on else Style.CREAM
	if row.get("off", false):
		ink = Color(ink, 0.45)
	if row["kind"] == "back":
		_draw_back(on, ink)
		return
	if row["kind"] == "tab":
		_draw_tab(on, ink)
		return
	if on:
		draw_style_box(Style.panel(Style.SUN, minf(size.y * 0.5, 26.0)), Rect2(Vector2.ZERO, size))
	var middle := _middle()
	if row["kind"] == "tally":
		var end := size.x - INSET - type * 3.4
		_say(row["text"], Vector2(INSET, middle + type * 0.36), end - INSET, type, ink)
		_say(row["said"], Vector2(end, middle + type * 0.36), type * 3.4, type, Style.SUN if row["share"] >= 1.0 and not on else ink)
		var bar := Rect2(INSET, size.y - 7.0, size.x - INSET * 2.0, 3.0)
		draw_rect(bar, Color(Style.CREAM, 0.16))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * row["share"], bar.size.y)), ink if on else Style.SUN)
		return
	if row["kind"] == "head":
		_say(row["text"], Vector2(INSET, size.y - type * 0.6), size.x - INSET, type, Color(Style.CREAM, 0.7))
		return
	var room := size.x - INSET * 2.0 if row["kind"] == "go" else _values_from() - INSET
	_say(row["text"], Vector2(INSET, middle + type * 0.36), room, type, ink)
	if row.get("under", "") != "":
		_say(row["under"], Vector2(INSET, middle + type * 0.36 + _small() * 1.5), size.x - INSET * 2.0, _small(), Color(ink, 0.8), false)
	match row["kind"]:
		"choice":
			_draw_choice(middle, ink)
		"level":
			_draw_level(middle, on, ink)
		"toggle":
			_draw_toggle(middle, on)
		"key":
			_draw_keys(middle, on, ink)


## Words with their foot at `at`, cut off with dots where there is no more room.
func _say(words: String, at: Vector2, room: float, height: int, color: Color, bold := true, side := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := Style.font(bold)
	while words.length() > 2 and font.get_string_size(words, side, -1, height).x > room:
		words = words.trim_suffix("…").left(-1).strip_edges() + "…"
		if words.length() <= 2:
			break
	draw_string(font, at, words, side, room, height, color)


func _draw_choice(middle: float, ink: Color) -> void:
	var from := _values_from()
	var reach := type * 0.3
	for side: float in [-1.0, 1.0]:
		var tip := Vector2(from + 16.0 if side < 0.0 else size.x - INSET, middle)
		_line([tip + Vector2(-side * reach * 0.7, -reach), tip, tip + Vector2(-side * reach * 0.7, reach)], ink)
	_say(row["names"][row["of"].find(row["value"])], Vector2(from + 30.0, middle + type * 0.36), size.x - INSET - 14.0 - from - 30.0, type, ink, true, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_level(middle: float, on: bool, ink: Color) -> void:
	var track := _track()
	var share: float = (row["value"] - row["from"]) / (row["to"] - row["from"])
	var knob := Vector2(track.position.x + track.size.x * share, middle)
	draw_line(Vector2(track.position.x, middle), Vector2(track.end.x, middle), Color(ink, 0.28), 6.0, true)
	draw_line(Vector2(track.position.x, middle), knob, ink if on else Style.SUN, 6.0, true)
	draw_circle(knob, 11.0, ink if on else Style.SUN, true, -1.0, true)
	_say(row["said"].call(row["value"]), Vector2(track.end.x + 12.0, middle + type * 0.36), size.x - INSET - track.end.x - 12.0, type, ink, true, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_toggle(middle: float, on: bool) -> void:
	var box := Rect2(size.x - INSET - 50.0, middle - 14.0, 50.0, 28.0)
	var set_to: bool = row["value"]
	var body := Style.DUSK if on else Style.SUN
	draw_style_box(Style.panel(body if set_to else Color(Style.DUSK if on else Style.CREAM, 0.28), 14.0), box)
	draw_circle(Vector2(box.end.x - 14.0 if set_to else box.position.x + 14.0, middle), 10.0, Style.SUN if on else (Style.DUSK if set_to else Style.CREAM), true, -1.0, true)


## The key and the pad's button, each a cap in a column of its own.
func _draw_keys(middle: float, on: bool, ink: Color) -> void:
	var from := _values_from()
	if row.get("waits", false):
		_say(Content.t("key_waits"), Vector2(from, middle + type * 0.36), size.x - INSET - from, type, ink, true, HORIZONTAL_ALIGNMENT_RIGHT)
		return
	var clash: bool = row.get("warn", false)
	var wide := (size.x - INSET - from) * 0.5
	var small := _small()
	for k in 2:
		var name: String = row[["desk", "pad"][k]]
		if name == "":
			continue
		var width := clampf(Style.font(true).get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x + 22.0, 34.0, wide - 8.0)
		var cap := Rect2(from + wide * (k + 1) - width, middle - 14.0, width, 28.0)
		draw_style_box(Style.panel(Style.LOSS if clash else Color(ink, 0.16), 9.0 if k == 0 else 14.0), cap)
		_say(name, Vector2(cap.position.x + 8.0, middle + small * 0.36), width - 16.0, small, Style.DUSK if clash or on else Style.CREAM, true, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_back(on: bool, ink: Color) -> void:
	var middle := size * 0.5
	if on:
		draw_circle(middle, minf(size.x, size.y) * 0.5, Style.SUN, true, -1.0, true)
	var reach := size.y * 0.17
	_line([middle + Vector2(0.0, -reach), middle + Vector2(-reach, 0.0), middle + Vector2(0.0, reach)], ink)
	_line([middle + Vector2(-reach, 0.0), middle + Vector2(reach * 1.1, 0.0)], ink)


func _draw_tab(on: bool, ink: Color) -> void:
	var open: bool = row["on"]
	if on:
		draw_style_box(Style.panel(Style.SUN, 18.0), Rect2(0.0, size.y * 0.5 - 18.0, size.x, 36.0))
	_say(row["text"], Vector2(0.0, size.y * 0.5 + type * 0.36), size.x, type, ink if on or open else Color(ink, 0.6), true, HORIZONTAL_ALIGNMENT_CENTER)
	if open and not on:
		draw_line(Vector2(size.x * 0.5 - 14.0, size.y - 3.0), Vector2(size.x * 0.5 + 14.0, size.y - 3.0), Style.SUN, 4.0, true)


func _line(points: Array, color: Color) -> void:
	var width := maxf(2.5, type * 0.13)
	draw_polyline(PackedVector2Array(points), color, width, true)
	for point: Vector2 in points:
		draw_circle(point, width * 0.5, color, true, -1.0, true)
