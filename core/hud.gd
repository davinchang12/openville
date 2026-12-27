extends CanvasLayer
## A minimal, mostly invisible HUD in the style of big open-world games:
## - money and the clock appear in the top-right corner only when money changes,
##   with a "+Rp 13.000" style line;
## - an energy bar appears only while it is changing or running low;
## - subtitles for people talking (street vendors...);
## - small system notices (game saved...);
## - a minimap in the bottom-left corner, with how far it still is to where you are going.
## On a touch screen the minimap is in the top-left corner, and what lies at the foot or the
## right keeps clear of the thumbs' controls.
## What is always in one place has it from `_place`, on a phone held upright too, where there
## is nothing beside the map. What comes and goes (a notice, what a mission wants now, the
## name of where you are) has the highest place that is free then (`_settle`): nobody has to
## know what else is there.
## There are no "press E to ..." prompts: usable things glow softly in the world instead.

const Style := preload("res://core/ui_style.gd")
const Screen := preload("res://core/screen.gd")
## A screen whose short side is less than this is a phone's: everything smaller and closer.
const SMALL := 560.0
## The least a phone's short side is worth in the HUD's pixels.
const SHORTEST := 360.0
## A larger screen's short side is worth this many.
const ROOMY := 900.0
## Room under the minimap for its bars, and what the way still to go and the bars take there.
const BARS := 54.0
const BARS_HIGH := 66.0
## What the thumb's buttons at the top right take of that corner (dp): the row of them, and
## the one under it.
const THUMB_ROW := Vector2(118, 57)
const THUMB_COLUMN := Vector2(60, 116)
## Money, the last change and the clock have this much kept for them, whether they show or not.
const MONEY_ROOM := Vector2(150, 74)
const MONEY_ROOM_LARGE := Vector2(180, 98)
## Between two things that come and go.
const GAP := 8.0
## Where they go is looked at once in so many pictures.
const SETTLES_EVERY := 4
## And beside it for the speed, three figures of it.
const SPEED_WIDE := 150.0
## The speed is said anew so often (s) where the device has little to spare.
const SPEED_EVERY := 0.1
## The widest a notice gets before it goes on underneath.
const NOTICE := 460.0

var player: Node
var day_night: Node
## How many of the screen's dots go to a point (0: asked of the screen).
var dots := 0.0:
	set(value):
		dots = value
		_fit_dots()

var _corner: VBoxContainer
var _clock: Label
var _money: Label
var _delta: Label
var _energy: ProgressBar
## Fuel gauge: only while driving, and only when it matters (low, filling up, or Tab).
var _fuel: ProgressBar
var _health: ProgressBar
## Body armour, over the health it is in front of.
var _armour: ProgressBar
## Speedometer, beside the minimap, while driving: "42 mph" (region "speed_unit": "mph" or "km/h").
var _speed: Label
var _speed_in := 0.0
var _settles_in := 0  # goes until it looks where they go
## Wanted stars, top-right under the money; they blink while no officer can see you.
var _stars: Control
var _stars_at := Vector2.ZERO
var _blink := 0.0
var _stars_now := Vector2.ZERO  # how many, and how bright
var _health_time := 0.0
var _fuel_time := 0.0
var _subtitle: RichTextLabel
var _notice: PanelContainer
var _notice_text: Label
## How far it still is to where you are going.
var _way: PanelContainer
var _way_text: Label
var _minimap: Control
var _phone: Control
var _touch: Control
var _root: Control
var _board: Control
var _board_was := Rect2()
## What comes and goes: [who, rank (the lowest has the first choice), centred, in the corner,
## waits until there is room],
## and where those that show are now, on the screen as it was `_laid_out`.
var _passing: Array[Array] = []
var _places := {}
var _waiting := {}
## What has its own place, whenever it shows.
var _fixed: Array[Control] = []
var _laid_out := []

var _corner_time := 0.0
var _energy_time := 0.0
var _subtitle_time := 0.0
var _notice_time := 0.0
var _last_energy := -1.0


func _ready() -> void:
	get_window().size_changed.connect(_fit_dots)
	_fit_dots()

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Style.theme()
	add_child(root)
	_root = root

	# Top-right corner: money, the last change, and the clock under them.
	_corner = VBoxContainer.new()
	_corner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_corner.add_theme_constant_override("separation", -2)
	root.add_child(_corner)
	_money = _text(28, Style.TEXT, true)
	_delta = _text(20, Style.MONEY, true)
	_clock = _text(15, Style.TEXT, true)
	_clock.add_theme_constant_override("outline_size", 8)  # (small type, on bright walls too)
	_clock.add_theme_color_override("font_outline_color", Color(Style.INK, 0.8))
	for node: Label in [_money, _clock, _delta]:
		node.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_corner.add_child(node)
	_corner.modulate.a = 0.0

	# Health, energy and fuel, under the minimap, each only when it matters.
	_health = _bar(Style.HEALTH, GameState.MAX_HEALTH)
	_armour = _bar(Style.ARMOUR, GameState.MAX_ARMOUR)
	_energy = _bar(Style.ENERGY, GameState.MAX_ENERGY)
	_fuel = _bar(Style.FUEL, 100.0)
	GameState.health_changed.connect(func(_a: float) -> void: _health_time = 3.0)

	# Subtitles.
	_subtitle = RichTextLabel.new()
	_subtitle.bbcode_enabled = true
	_subtitle.fit_content = true
	_subtitle.scroll_active = false
	_subtitle.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_subtitle.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_subtitle.add_theme_font_override("bold_font", Style.font(true))
	_subtitle.add_theme_color_override("default_color", Style.TEXT)
	Style.over_game(_subtitle)
	_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_subtitle)

	# System notices (game saved, job accepted...), a card like a phone's notifications.
	_notice = PanelContainer.new()
	var card := Style.panel(Color(Style.INK, 0.82), 17, 9)
	card.content_margin_left = 16
	card.content_margin_right = 18
	_notice.add_theme_stylebox_override("panel", card)
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.modulate.a = 0.0
	_notice_text = Style.label("", 16)
	_notice.add_child(_notice_text)
	root.add_child(_notice)
	add_passing(_notice, 2)

	# How far it still is, under the minimap.
	_way = PanelContainer.new()
	var pill := Style.panel(Color(Style.INK, 0.94), 13, 3)
	pill.content_margin_left = 11
	pill.content_margin_right = 11
	_way.add_theme_stylebox_override("panel", pill)
	_way.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_way.visible = false
	_way_text = Style.label("", 14, Style.MARK, true)
	_way.add_child(_way_text)

	_speed = _text(32, Style.TEXT, true)
	var plate := Style.panel(Color(Style.INK, 0.5), 12, 3)
	plate.content_margin_left = 12
	plate.content_margin_right = 12
	_speed.add_theme_stylebox_override("normal", plate)
	_speed.visible = false
	root.add_child(_speed)

	_stars = Control.new()
	_stars.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stars.draw.connect(_draw_stars)
	root.add_child(_stars)

	_last_energy = GameState.energy
	GameState.money_changed.connect(_on_money_changed)
	GameState.subtitle.connect(show_subtitle)
	GameState.notice.connect(show_notice)
	root.resized.connect(_place)
	_place()


## Sizes are what they are to the finger and the eye, not to the screen's dots: a 6-inch
## phone's 1170 dots from top to bottom are 390 of the HUD's (three to the point, as the
## phone says), but never so few that the HUD has no room. A laptop's or a television's
## grow past `ROOMY`.
func _fit_dots() -> void:
	var window := get_window()
	var short_side := float(mini(window.size.x, window.size.y))
	var scale_now := dots
	if dots == 0.0:
		scale_now = DisplayServer.screen_get_scale() if OS.has_feature("mobile") or OS.has_feature("web") else short_side / ROOMY
	scale_now = clampf(scale_now, 1.0, maxf(short_side / SHORTEST, 1.0))
	if not is_equal_approx(window.content_scale_factor, scale_now):
		window.content_scale_factor = scale_now


## Text that stands on the game.
func _text(font_size: int, color: Color, bold := false) -> Label:
	var made := Style.label("", font_size, color, bold)
	Style.over_game(made)
	return made


func _bar(color: Color, most: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = most
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("fill", Style.panel(color, 3))
	bar.add_theme_stylebox_override("background", Style.panel(Color(0.04, 0.06, 0.08, 0.55), 3))
	bar.modulate.a = 0.0
	_root.add_child(bar)
	return bar


## Only where it is another one: a control told its type lays all it says anew, and this is
## done with every line that is spoken.
static func _set_type(one: Control, what: StringName, type: int) -> void:
	if not one.has_theme_font_size_override(what) or one.get_theme_font_size(what) != type:
		one.add_theme_font_size_override(what, type)


## Lays everything out for the screen as it is: a laptop's with the minimap at the foot, a
## touch screen's with it at the top, where no thumb rests, and smaller on a phone.
func _place() -> void:
	var screen := _root.size
	var small := is_small()
	var touched := _by_finger()
	var narrow := _is_narrow()
	var phone_out := _phone != null and _phone.visible
	var margin := _margin()
	var width := 128.0 if small else 200.0
	var thumb: float = _touch.dp() if touched else 1.0
	var laid_out := [screen, touched, phone_out]
	if laid_out != _laid_out:
		_laid_out = laid_out
		_places.clear()
	var top := margin if touched else screen.y - margin - BARS - width
	var map := Rect2(margin, top, width, width)
	if _minimap:
		_minimap.position = map.position
		_minimap.size = map.size
		_minimap.visible = not (narrow and phone_out)  # (it would look out from behind it)
	for k in 4:
		var bar: ProgressBar = [_health, _energy, _fuel, _armour][k]
		bar.position = Vector2(margin + width * 0.1, map.end.y + (35.0 if _way.visible else 9.0) + k * 8.0)
		bar.size = Vector2(width * 0.8, 5)
	_way.position = Vector2(map.get_center().x - _way.size.x * 0.5, map.end.y + 3.0)
	_speed.position = Vector2(map.end.x + 16.0, map.end.y - (48.0 if not (touched and small) else 28.0))
	# (Beside the map is where what comes and goes has its place. Lying down that takes a screen
	# wide enough for what is said to begin beside it.)
	if touched and small and (narrow or screen.x > 700.0):
		_speed.position = Vector2(margin, map.end.y + BARS_HIGH)
	_set_type(_speed, "font_size", 26 if small else 32)
	if _phone:
		_phone.size = _phone.size_on(screen)
		_phone.position = Vector2(screen.x - _phone.size.x - (12.0 if small else margin), (screen.y - _phone.size.y) * (0.5 if small else 1.0) - (0.0 if small else margin * 0.7))
		if narrow:  # (at the top, with the button that puts it away under it)
			_phone.position = Vector2((screen.x - _phone.size.x) * 0.5, minf(8.0, _phone.position.y))
	var line := minf(screen.x * (1.0 if screen.x < SMALL else 0.5 if small else 0.62), 860.0)
	# What is said is clear of the thumb's buttons, or of the minimap and the speed beside it.
	var room := Rect2(Vector2.ZERO, screen)
	if touched:
		room = _clear_of_thumbs()
	elif screen.x > _speed.position.x + SPEED_WIDE + 300.0:
		room = room.grow_side(SIDE_LEFT, -_speed.position.x - SPEED_WIDE)
		line = minf(line, maxf(screen.x - room.position.x * 2.0, 400.0))  # (in the middle, with room for that)
	else:
		room.end.y = map.position.y
	line = minf(line, room.size.x - margin)
	var from := clampf((screen.x - line) * 0.5, room.position.x, room.end.x - line) - screen.x * 0.5
	var type := 17 if small else 21
	_set_type(_subtitle, "normal_font_size", type)
	_set_type(_subtitle, "bold_font_size", type)
	_subtitle.offset_left = from
	_subtitle.offset_right = from + line
	_subtitle.offset_bottom = minf(-26.0 if small else -64.0, room.end.y - screen.y - (22.0 if narrow else 12.0))
	_subtitle.offset_top = _subtitle.offset_bottom - 10.0
	_subtitle.visible = not (small and phone_out)  # (there the phone leaves no line's width free)
	# (Beside the phone while it is out.)
	var right := margin if not phone_out or touched else screen.x - _phone.position.x + 20.0
	var under := (6.0 if touched else 12.0) if small else 20.0
	if narrow:  # (between the map and the thumb's buttons at the top there is no room: under those)
		right = THUMB_COLUMN.x * thumb
		under = THUMB_ROW.y * thumb
	elif touched:
		right = maxf(right, THUMB_ROW.x * thumb)
	_corner.offset_right = -right
	_corner.offset_left = _corner.offset_right
	_corner.offset_top = under
	_fit_money(screen.x - right - map.end.x - 10.0 if touched else INF)
	# (Beside the thumb's button for the phone, not on it.)
	_stars.offset_right = -(margin if narrow else right if small else maxf(margin + 64.0, THUMB_COLUMN.x * thumb) if touched else right + 2.0)
	_stars.offset_left = _stars.offset_right - STAR_STEP * 5
	_stars.offset_top = maxf(THUMB_COLUMN.y * thumb, under + MONEY_ROOM.y) + 3.0 if narrow else (under + MONEY_ROOM.y if touched else 88.0) if small else 128.0
	_stars.offset_bottom = _stars.offset_top + STAR_STEP
	_stars_at = _stars.position
	if _board:
		_board.queue_redraw()
	_settle()


func _by_finger() -> bool:
	return _touch != null and _touch.visible


## A phone's screen, whichever way up it is held.
func is_small() -> bool:
	return minf(_root.size.x, _root.size.y) < SMALL


## One that is held upright: there is no room beside the map.
func _is_narrow() -> bool:
	return _by_finger() and _root.size.x < SMALL


func _margin() -> float:
	return 14.0 if is_small() else 26.0


## The part of the screen, here, where the thumb's buttons are not.
func _clear_of_thumbs() -> Rect2:
	var room: Rect2 = _touch.beside(_root.get_global_rect())
	room.position -= _root.global_position
	return room


## Money in as large a type as there is room for: a fortune in a small coin is a long number.
func _fit_money(room: float) -> void:
	for one: Array in [[_money, 22 if is_small() else 28], [_delta, 17 if is_small() else 20]]:
		var label: Label = one[0]
		var wide := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, one[1]).x
		_set_type(label, "font_size", mini(one[1], int(one[1] * room / wide)) if wide > room else one[1])


# --- What comes and goes ------------------------------------------------------------------

## From here on it gets a place whenever it shows. rank: who chooses first. centred: in the
## middle, else at the left. cornered: without a finger on the screen it is in the lower right
## corner, over what is said where there is no room beside it. waits: not over the rest where
## all is taken, but there as soon as something goes (see `waiting`).
func add_passing(who: Control, rank: int, centred := false, cornered := false, waits := false) -> void:
	_passing.append([who, rank, centred, cornered, waits])
	_passing.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])


func waiting(who: Control) -> bool:
	return _waiting.has(who)


## This one stays where it was put, and the others keep off it while it shows.
func add_fixed(who: Control) -> void:
	_fixed.append(who)


## What a race or a game shows (core/score_board.gd).
func add_board(board: Control) -> void:
	_board = board


## Where the lines of the board go, so big as they are.
func board_at(size: Vector2) -> Vector2:
	var screen := _root.size
	if _is_narrow():
		return Vector2(screen.x - _margin() - size.x, _stars.offset_bottom + 6.0)
	if _by_finger() and is_small():  # (the right is the thumb's, down to the foot)
		return Vector2(_minimap.position.x + _minimap.size.x + 14.0, _margin())
	return Vector2(screen.x - _margin() - size.x - (62.0 if _by_finger() else 0.0), 116.0 if is_small() else 176.0)


## How wide what comes and goes may be, `most` where there is room for that.
func passing_width(most: float) -> float:
	if not _by_finger():
		return most
	var room := _beside_map()
	return minf(most, room.y - room.x if room.y - room.x > 200.0 else maxf(_root.size.x - _margin() * 2.0, 200.0))


## From where to where there is room for it (x). At a finger's screen beside the map, up to
## the money; upright, all of the width; and beside the phone in your hand.
func _beside_map() -> Vector2:
	var screen := _root.size
	if _is_narrow() or not _by_finger() or _minimap == null:
		return Vector2(_margin(), screen.x - _margin())
	if _phone and _phone.visible:
		return Vector2(_margin(), _phone.position.x - GAP)
	return Vector2(_minimap.position.x + _minimap.size.x + 14.0, _money_room().position.x - 12.0)


func _money_room() -> Rect2:
	var room := (MONEY_ROOM if is_small() else MONEY_ROOM_LARGE).max(_corner.get_combined_minimum_size())
	return Rect2(_root.size.x + _corner.offset_right - room.x, _corner.offset_top, room.x, room.y)


## What has a place of its own now.
func _standing() -> Array[Rect2]:
	var out: Array[Rect2] = [_money_room()]
	if _minimap and _minimap.visible:
		out.append(Rect2(_minimap.position, _minimap.size + Vector2(0, BARS_HIGH)))
	if _speed.visible:
		out.append(Rect2(_speed.position, Vector2(SPEED_WIDE, _speed.size.y)))
	if _stars_now.x > 0.0:
		out.append(Rect2(_stars.position, _stars.size))
	if _subtitle.visible and _subtitle_time > 0.0:
		out.append(Rect2(_subtitle.position, _subtitle.size))
	if _board and _board.box().has_area():
		out.append(_board.box())
	if _board and _board.meter >= 0.0:
		out.append(_board.meter_box())
	for who in _fixed:
		if _shows(who):
			out.append(Rect2(who.position, who.size))
	if _phone and _phone.visible:
		out.append(Rect2(_phone.position, _phone.size))
	if _by_finger():
		for button: Rect2 in _touch.places():
			out.append(Rect2(button.position - _root.global_position, button.size))
	return out


func _shows(who: Control) -> bool:
	return who.visible and (who.modulate.a > 0.0 or _waiting.has(who))


## Each that shows stays where it is as long as nothing else is there, and otherwise gets the
## highest place that is free.
func _settle() -> void:
	_stars_beside_buttons()
	var taken: Array[Rect2] = []
	for one in _passing:
		var who: Control = one[0]
		if not _shows(who):
			_places.erase(who)
			if _waiting.erase(who):
				who.modulate.a = 1.0
			continue
		if one[3] and not _by_finger():
			who.position = _root.size - who.size - Vector2(30.0, 110.0 if is_small() else 26.0)
			who.self_modulate.a = 1.0
			continue
		if taken.is_empty():
			taken = _standing()
		var here := Rect2(_places.get(who, Vector2.ZERO), who.size)
		if not _places.has(who) or taken.any(func(other: Rect2) -> bool: return other.intersects(here)):
			here.position = _highest_free(who.size, one[2], taken)
			who.self_modulate.a = 1.0 if here.position != Vector2.INF or not one[3] else 0.0
			if one[4]:
				who.modulate.a = 1.0 if here.position != Vector2.INF else 0.0
				if here.position != Vector2.INF:
					_waiting.erase(who)
				else:
					_waiting[who] = true
			if here.position == Vector2.INF:  # (over the rest, then, if it says more than where you are)
				here.position = Vector2(_beside_map().x, _margin())
			_places[who] = here.position
		who.position = here.position
		if _waiting.has(who):
			_places.erase(who)
		else:
			taken.append(here)


## The stars are where `_place` put them, or as far to the left as a button of the thumb's
## there leaves them no room.
func _stars_beside_buttons() -> void:
	if not _by_finger() or _is_narrow():
		return
	var here := Rect2(_stars_at, _stars.size)
	for button: Rect2 in _touch.places():
		button.position -= _root.global_position
		if button.intersects(here):
			here.position.x = button.position.x - here.size.x - 4.0
	_stars.position.x = here.position.x


## In the middle or, where that is taken all the way down, as anything else. INF: there is none.
func _highest_free(size: Vector2, centred: bool, taken: Array[Rect2]) -> Vector2:
	if centred and (_is_narrow() or not _by_finger()):
		var there := _highest_from([(_root.size.x - size.x) * 0.5], size, taken)
		if there != Vector2.INF:
			return there
	var room := _beside_map()
	var starts: Array[float] = [room.x]
	for other in taken:
		if other.end.x > room.x and other.end.x + GAP + size.x < room.y:
			starts.append(other.end.x + GAP)
	return _highest_from(starts, size, taken)


func _highest_from(starts: Array[float], size: Vector2, taken: Array[Rect2]) -> Vector2:
	var edge := _margin()
	var best := Vector2.INF
	for x in starts:
		var here := Rect2(Vector2(x, edge), size)
		var last := 0
		while last < taken.size():
			if taken[last].intersects(here):
				here.position.y = taken[last].end.y + GAP
				last = -1
			last += 1
		if here.end.x <= _root.size.x - edge * 0.5 and here.end.y <= _root.size.y and (here.position.y < best.y or (here.position.y == best.y and x < best.x)):
			best = here.position
	return best


## Where something so wide stands, so far down the screen (0 to 1), its left end: in the
## middle, or as near to it as the thumb's buttons and what is said leave.
func low_middle(wide: float, down: float) -> Vector2:
	var at := Vector2((_root.size.x - wide) * 0.5, _root.size.y * down)
	if _by_finger():
		var room := _clear_of_thumbs()
		if _root.size.x < _root.size.y:
			at.y = minf(at.y, room.end.y - 100.0)
		else:
			at.x = clampf(at.x, _margin(), maxf(room.end.x - wide, _margin()))
	return at


## The middle of the foot of the whole screen, `up` from its edge, or over the thumb's buttons
## where they leave no room there.
func foot(up: float) -> Vector2:
	var all := _root.get_global_rect()
	return Vector2(all.get_center().x, all.end.y - up if not _is_narrow() else all.position.y + _clear_of_thumbs().end.y - up + 14.0)


func _process(delta: float) -> void:
	_corner_time -= delta
	_corner.modulate.a = clampf(_corner_time, 0.0, 1.0)
	_show_way()
	if _corner.modulate.a > 0.0 and day_night:
		_clock.text = "%s  %s" % [day_night.date_text(), day_night.clock_text()]

	var energy := GameState.energy
	if absf(energy - _last_energy) > 0.01:
		_energy_time = 2.5
		_last_energy = energy
	_energy_time -= delta
	_energy.value = energy
	_energy.modulate.a = 1.0 if energy < 25.0 else clampf(_energy_time, 0.0, 1.0)

	_fuel_time -= delta
	var player := get_tree().get_first_node_in_group("player")
	var car: Node = player.vehicle if player else null
	_speed.visible = car != null
	_speed_in -= delta
	if car and (_speed_in <= 0.0 or not Screen.sparing):
		_speed_in = SPEED_EVERY
		var now := speed_text(car.speed, String(GameState.region().get("speed_unit", "km/h")))
		if _speed.text != now:
			_speed.text = now
			_speed.reset_size()
	if car and car.fuel_capacity > 0.0:
		var ratio: float = car.fuel / car.fuel_capacity
		_fuel.value = ratio * 100.0
		var stations := get_tree().get_first_node_in_group("gas_stations")
		var filling: bool = stations != null and stations.refuelling
		_fuel.modulate.a = 1.0 if ratio < 0.25 or filling else clampf(_fuel_time, 0.0, 1.0)
	else:
		_fuel.modulate.a = 0.0

	_blink += delta
	var wanted := _wanted()
	var stars := Vector2(wanted.stars, _star_light(wanted)) if wanted else Vector2.ZERO
	if stars != _stars_now:
		_stars_now = stars
		_stars.queue_redraw()

	_health_time -= delta
	_health.value = GameState.health
	var hurt := GameState.health < GameState.MAX_HEALTH - 0.5
	_health.modulate.a = 1.0 if GameState.health < 35.0 else clampf(_health_time, 0.0, 1.0 if hurt else 0.0)
	_armour.value = GameState.armour
	_armour.modulate.a = clampf(_health_time, 0.0, 1.0) if GameState.armour > 0.0 else 0.0

	_subtitle_time -= delta
	_subtitle.modulate.a = clampf(_subtitle_time * 2.0, 0.0, 1.0)
	_notice_time -= delta
	_notice.modulate.a = clampf(_notice_time, 0.0, 1.0)
	_settles_in -= 1
	if _settles_in <= 0:
		_settles_in = SETTLES_EVERY
		if _board and _board.box() != _board_was:
			_board_was = _board.box()
			_place()
		_settle()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("show_status"):
		flash_status()
		_fuel_time = 3.0


## The minimap, and under it what is left of the way and the bars.
func add_minimap(map: Control) -> void:
	_minimap = map
	_root.add_child(map)
	_root.add_child(_way)
	_way.resized.connect(_place)
	_way.visibility_changed.connect(_place)
	_place()


func add_touch_controls(controls: Control) -> void:
	_touch = controls
	_root.add_child(controls)
	controls.visibility_changed.connect(_place)
	controls.resized.connect(_place)  # (after the root's own: where its buttons are now)


## Everything stays this far from the window's edges (left, top, right, bottom): a notch,
## round corners.
func keep_clear(margins: Vector4) -> void:
	_root.offset_left = margins.x
	_root.offset_top = margins.y
	_root.offset_right = -margins.z
	_root.offset_bottom = -margins.w


## The phone, in the bottom-right corner.
func add_phone(phone: Control) -> void:
	_phone = phone
	_place()
	_root.add_child(phone)
	_root.move_child(_notice, -1)  # (over the phone where there is no room beside it)
	phone.visibility_changed.connect(_place)


func _show_way() -> void:
	var world := get_tree().get_first_node_in_group("world_root")
	var route: Node = world.get("route") if world else null
	_way.visible = route != null and route.kind != route.Kind.NONE
	if _way.visible and _way_text.text != Style.distance(route.metres):
		_way_text.text = Style.distance(route.metres)
		_way.reset_size()
		_way_text.add_theme_color_override("font_color", Style.MARK if route.kind == route.Kind.WAYPOINT else Style.WORK)


func _on_money_changed(amount: int) -> void:
	if amount > 0:
		Audio.play_ui("sounds/cash.wav", -6.0)
	_money.text = GameState.format_money(GameState.money)
	_delta.text = ("+" if amount >= 0 else "-") + GameState.format_money(absi(amount))
	_delta.add_theme_color_override("font_color", Style.MONEY if amount >= 0 else Style.LOSS)
	_corner_time = 4.0
	_place()


## Shows money and the time for a moment (Tab), like glancing at your wallet and watch.
func flash_status() -> void:
	_money.text = GameState.format_money(GameState.money)
	_delta.text = ""
	_corner_time = 3.0
	_place()


func show_subtitle(speaker: String, text: String) -> void:
	var line := text
	if speaker != "":
		line = "[color=#%s][b]%s[/b][/color]  %s" % [Style.WORK.to_html(false), speaker, text]
	_subtitle.text = "[center]%s[/center]" % line
	_place()
	_subtitle_time = maxf(3.5, text.length() * 0.06)  # (the police radio takes some reading)


func show_notice(text: String) -> void:
	var room := passing_width(NOTICE + 34.0) - 34.0  # (the card's own edges)
	_notice_text.text = in_lines(text, _notice_text.get_theme_font("font"), _notice_text.get_theme_font_size("font_size"), room)
	_notice.reset_size()
	_notice_time = maxf(2.5, text.length() * 0.05)
	_notice.modulate.a = 1.0
	_settle()


## What is wider than there is room for goes on underneath. (A label that wraps by itself does
## not know how high it is until the next picture, and the card round it would be too high.)
static func in_lines(text: String, font: Font, font_size: int, room: float) -> String:
	var lines := PackedStringArray()
	var line := ""
	for word in text.split(" "):
		var longer := word if line == "" else line + " " + word
		if line != "" and font.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > room:
			lines.append(line)
			longer = word
		line = longer
	lines.append(line)
	return "\n".join(lines)


## m/s -> "42 mph" / "68 km/h".
static func speed_text(metres_per_second: float, unit: String) -> String:
	var factor := 2.23694 if unit == "mph" else 3.6
	return "%d %s" % [roundi(absf(metres_per_second) * factor), unit]


const STAR_STEP := 30.0


func _wanted() -> Node:
	return get_tree().get_first_node_in_group("wanted")


## How bright the stars are: they pulse while nobody sees you, in steps nobody can tell.
func _star_light(wanted: Node) -> float:
	return 1.0 if wanted.seen else 0.35 + 0.65 * snappedf(absf(sin(_blink * 4.0)), 0.1)


func _draw_stars() -> void:
	var wanted := _wanted()
	if wanted == null or wanted.stars == 0:
		return
	var lit_alpha := _star_light(wanted)
	for i in 5:
		var center := Vector2(STAR_STEP * (i + 0.5), STAR_STEP * 0.5)
		var points := PackedVector2Array()
		for k in 10:
			var radius := 13.0 if k % 2 == 0 else 5.5
			var angle := -PI * 0.5 + k * PI / 5.0
			points.append(center + Vector2(cos(angle), sin(angle)) * radius)
		var outline := points.duplicate()
		outline.append(points[0])
		if i < wanted.stars:
			_stars.draw_colored_polygon(points, Color(0.98, 0.8, 0.25, lit_alpha))
			_stars.draw_polyline(outline, Color(0, 0, 0, 0.8 * lit_alpha), 2.0)
		else:
			_stars.draw_colored_polygon(points, Color(0, 0, 0, 0.35))
			_stars.draw_polyline(outline, Color(1, 1, 1, 0.35), 1.5)
