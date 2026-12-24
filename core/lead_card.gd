extends Control
## Whose turn it is: their name as you come down behind them, and what they were at, for a few
## seconds at the side of the screen (core/leads.gd).

const Style := preload("res://core/ui_style.gd")

const SHOWN := 4.0
const IN := 0.35
const OUT := 0.7
## The line beside the name, by whose it is: the first's, the second's, and so on.
const COLORS: Array[Color] = [Color("6fb7ff"), Color("ff9d5c"), Color("9be27a")]

var _name: Label
var _about: Label
var _color := COLORS[0]
var _time := INF


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_name = Style.label("", 40, Style.TEXT, true)
	_about = Style.label("", 17, Color(Style.TEXT, 0.92))
	for one: Label in [_name, _about]:
		Style.over_game(one)
		one.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(one)
	modulate.a = 0.0
	set_process(false)


func show_who(id: String, about: String) -> void:
	var leads := Content.kinds("leads")
	_color = COLORS[(int(leads.get(id, {}).get("order", 1)) - 1) % COLORS.size()]
	_name.text = Content.display_name(Content.people.get(id, {}))
	_about.text = about
	_time = 0.0
	_place()
	set_process(true)


## At the left, a little under the middle: between the maps of a big screen and of a small one,
## and clear of the thumbs.
func _place() -> void:
	var small := size.y < 500.0
	_name.add_theme_font_size_override("font_size", 27 if small else 40)
	_about.add_theme_font_size_override("font_size", 14 if small else 17)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var wide := minf(size.x - 60.0, 420.0)
	var top := size.y * (0.46 if size.x > size.y else 0.40)
	_name.position = Vector2(44.0, top)
	_about.position = Vector2(44.0, top + (34.0 if small else 50.0))
	_about.size = Vector2(wide, 0.0)
	_name.reset_size()


func _process(delta: float) -> void:
	_time += delta
	modulate.a = clampf(minf(_time / IN, (SHOWN - _time) / OUT), 0.0, 1.0)
	queue_redraw()
	if _time > SHOWN:
		set_process(false)


func _draw() -> void:
	var small := size.y < 500.0
	var high := (_name.size.y + (_about.size.y if _about.text != "" else 0.0)) * smoothstep(0.0, IN * 1.6, _time)
	draw_line(Vector2(32.0, _name.position.y + 5.0), Vector2(32.0, _name.position.y + maxf(high - 3.0, 6.0)), _color, 3.0 if small else 4.0, true)
