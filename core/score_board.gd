extends Control
## What a race or a game has on the screen while it is on (core/races.gd, core/pastimes.gd,
## core/shooting_range.gd): a few lines at the right edge (your place, the lap, the score), a
## word in the middle that comes and goes (the countdown, "Bullseye"), and a meter under it
## for whatever has to be held or timed, with the stretch of it that is good marked on it.
## Empty, it draws nothing. One for the whole game: `Board.of(world)`.

const Style := preload("res://core/ui_style.gd")
const Self := "res://core/score_board.gd"

const WORD_SECONDS := 1.3
const BAR := Vector2(260, 12)

## [what it is, how it stands, colour or nothing], from the top down.
var lines: Array = []:
	set(value):
		if value != lines:
			lines = value
			queue_redraw()
## Where the needle of the meter stands (0 to 1), or below 0 for no meter.
var meter := -1.0:
	set(value):
		if value != meter:
			meter = value
			queue_redraw()
## The good stretch of it, from and to, and how full it is behind the needle.
var sweet := Vector2(0.4, 0.6):
	set(value):
		if value != sweet:
			sweet = value
			queue_redraw()

var _word := ""
var _word_left := 0.0
var _tint := Style.TEXT
var _big := false
var _hud: Node
var _box := Rect2()


static func of(world: Node) -> Control:
	var there: Control = world.hud._root.get_node_or_null(^"ScoreBoard")
	if there == null:
		there = load(Self).new()
		there.name = "ScoreBoard"
		there._hud = world.hud
		world.hud.add_board(there)
		world.hud._root.add_child(there)
		# (Under the cards that ask something, and under the phone.)
		world.hud._root.move_child(there, 0)
	return there


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## What its lines take of the screen, as they were drawn last. Empty: there are none.
func box() -> Rect2:
	return _box if not lines.is_empty() else Rect2()


func meter_box() -> Rect2:
	return Rect2(_hud.low_middle(BAR.x, 0.66) - Vector2(5, 6), BAR + Vector2(10, 12))


## A word in the middle for a moment: `big` for a countdown.
func say(text: String, tint := Style.TEXT, big := false) -> void:
	_word = text
	_word_left = WORD_SECONDS
	_tint = tint
	_big = big
	queue_redraw()


func word() -> String:
	return _word if _word_left > 0.0 else ""


func clear() -> void:
	lines = []
	meter = -1.0


func _process(delta: float) -> void:
	if _word_left > 0.0:
		_word_left -= delta
		queue_redraw()


func _draw() -> void:
	var small: bool = _hud.is_small()
	if _word_left > 0.0:
		_draw_word(small)
	if meter >= 0.0:
		_draw_meter()
	if not lines.is_empty():
		_draw_lines(small)


func _draw_word(small: bool) -> void:
	var bold := Style.font(true)
	var fresh := clampf((_word_left - WORD_SECONDS + 0.16) / 0.16, 0.0, 1.0)
	var type := int((104 if _big else 34) * (0.72 if small else 1.0) * (1.0 + 0.35 * fresh))
	var shown := Color(_tint, clampf(_word_left / 0.35, 0.0, 1.0))
	var wide := bold.get_string_size(_word, HORIZONTAL_ALIGNMENT_LEFT, -1, type).x
	if wide > size.x - 24.0:
		type = int(type * (size.x - 24.0) / wide)
		wide = size.x - 24.0
	var at := Vector2((size.x - wide) * 0.5, size.y * (0.36 if _big else 0.3))
	draw_string_outline(bold, at, _word, HORIZONTAL_ALIGNMENT_LEFT, -1, type, 10, Color(0.04, 0.06, 0.08, 0.55 * shown.a))
	draw_string(bold, at, _word, HORIZONTAL_ALIGNMENT_LEFT, -1, type, shown)


func _draw_meter() -> void:
	var at: Vector2 = _hud.low_middle(BAR.x, 0.66)
	draw_style_box(Style.panel(Color(Style.INK, 0.72), 9), Rect2(at - Vector2(5, 5), BAR + Vector2(10, 10)))
	draw_style_box(Style.panel(Color(Style.MONEY, 0.75), 5), Rect2(at + Vector2(BAR.x * sweet.x, 0), Vector2(BAR.x * (sweet.y - sweet.x), BAR.y)))
	var x := at.x + BAR.x * clampf(meter, 0.0, 1.0)
	var good := meter >= sweet.x and meter <= sweet.y
	draw_style_box(Style.panel(Style.TEXT if good else Style.WORK, 3), Rect2(x - 3.0, at.y - 6.0, 6.0, BAR.y + 12.0))


func _draw_lines(small: bool) -> void:
	var plain := Style.font()
	var bold := Style.font(true)
	var type := 19 if small else 25
	var note := 12 if small else 14
	var row := type + 9.0
	var wide := 0.0
	for line: Array in lines:
		wide = maxf(wide, bold.get_string_size(String(line[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, type).x + plain.get_string_size(String(line[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, note).x + 14.0)
	var takes := Vector2(wide + 26.0, row * lines.size() + 14.0)
	_box = Rect2(_hud.board_at(takes), takes)
	var right := _box.end.x
	var top := _box.position.y
	draw_style_box(Style.panel(Color(Style.INK, 0.62), 16), _box)
	for k in lines.size():
		var line: Array = lines[k]
		var y := top + 7.0 + row * (k + 1) - 9.0
		var value := String(line[1])
		var long := bold.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, type).x
		draw_string(bold, Vector2(right - 13.0 - long, y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, type, line[2] if line.size() > 2 else Style.TEXT)
		draw_string(plain, Vector2(right - wide - 13.0, y - 2.0), String(line[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, note, Style.MUTED)
