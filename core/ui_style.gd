extends RefCounted
## The one look of everything drawn over the game: its colours, its type and its panels.
## The HUD, the phone and the maps take theirs from here.

const INK := Color("11171c")
const CARD := Color("1d262d")
const CARD_LIT := Color("28343d")
const TEXT := Color("f5f2ea")
const MUTED := Color("a9b4bb")
const MONEY := Color("8ce5a4")
const LOSS := Color("ff8d7c")
## The place you marked, and the way to it.
const MARK := Color("37e6c4")
## Work: a job's or a fare's goal, and the way to it.
const WORK := Color("ffc850")
const HEALTH := Color("ef6a5e")
const ENERGY := Color("f4cf5d")
const ARMOUR := Color("7fb4e6")
const FUEL := Color("f0914c")
## The hour the menus are drawn in, the one the page loads in too (web/shell.html).
const SUN := Color("ffd98a")
const EMBER := Color("f0905a")
const DUSK := Color("231a3a")
const CREAM := Color("fff4df")

static var _regular: FontVariation
static var _bold: FontVariation


static func font(bold := false) -> Font:
	if _regular == null:
		_regular = FontVariation.new()
		_regular.base_font = ThemeDB.fallback_font
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.7
	return _bold if bold else _regular


static func theme() -> Theme:
	var made := Theme.new()
	made.default_font = font()
	made.default_font_size = 16
	return made


static func label(text: String, size: int, color := TEXT, bold := false) -> Label:
	var made := Label.new()
	made.text = text
	made.add_theme_font_size_override("font_size", size)
	made.add_theme_color_override("font_color", color)
	if bold:
		made.add_theme_font_override("font", font(true))
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


## For text that stands on the game itself: a thin dark edge and a soft shadow.
static func over_game(made: Control) -> void:
	made.add_theme_constant_override("outline_size", 5)
	made.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.08, 0.6))
	made.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	made.add_theme_constant_override("shadow_offset_x", 0)
	made.add_theme_constant_override("shadow_offset_y", 2)
	made.add_theme_constant_override("shadow_outline_size", 6)


static func panel(color: Color, corner: float, margin := 0.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(corner))
	box.set_content_margin_all(margin)
	box.corner_detail = 10
	return box


## A button's faces: lighter under the pointer, a bright edge when a gamepad is on it.
static func faces(button: Button, color: Color, corner: float, margin := 0.0) -> void:
	button.add_theme_stylebox_override("normal", panel(color, corner, margin))
	button.add_theme_stylebox_override("hover", panel(color.lightened(0.08), corner, margin))
	button.add_theme_stylebox_override("pressed", panel(color.darkened(0.18), corner, margin))
	var focus := panel(Color.TRANSPARENT, corner)
	focus.draw_center = false
	focus.border_color = TEXT
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)


## A distance as the region says them: "350 ft", "1.2 mi", "240 m", "3.4 km".
static func distance(metres: float) -> String:
	if String(GameState.region().get("speed_unit", "km/h")) == "mph":
		var feet := metres * 3.28084
		return "%d ft" % (roundi(feet / 10.0) * 10) if feet < 1000.0 else "%.1f mi" % (metres / 1609.344)
	return "%d m" % (roundi(metres / 10.0) * 10) if metres < 1000.0 else "%.1f km" % (metres / 1000.0)
