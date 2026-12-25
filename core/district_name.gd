extends Node
## The name of the part of the city you have come into, said once in the corner of the
## screen and gone again: the region's "city.districts.<id>.name", and a town's outside.

const Style := preload("res://core/ui_style.gd")

const LOOK := 0.5
## You are in a district once you have been in it this long (s), not when you cross a corner
## of it; and it is not said again before this many seconds are over.
const STAYED := 1.5
const AGAIN := 150.0
const SHOWN := 4.5
const FADE := 0.6

## What was said last ("" so far: nothing).
var said := ""

var _world: Node
var _label: Label
var _look_in := 0.0
var _in := ""
var _since := 0.0
var _shown_for := INF
var _told := {}  # name -> when (s of this node's own clock)
var _clock := 0.0


func setup(world: Node) -> void:
	_world = world
	_label = Style.label("", 34, Style.TEXT, true)
	Style.over_game(_label)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.modulate.a = 0.0
	world.hud.add_child(_label)
	_fit()
	get_viewport().size_changed.connect(_fit)


## The name of a place: its district's or its town's, or "" in the country.
func name_of(at: Vector3) -> String:
	var district: String = _world.district_at(at)
	if district != "":
		return Content.display_name(_world.city_cfg["districts"][district])
	if _world.world_gen and _world.world_gen.roads:
		for town: Dictionary in _world.world_gen.roads.settlements:
			if town["center"].distance_to(Vector2(at.x, at.z)) < float(town["radius"]):
				return String(town["name"])
	return ""


func _process(delta: float) -> void:
	_clock += delta
	_shown_for += delta
	_label.modulate.a = clampf(minf(_shown_for, SHOWN - _shown_for) / FADE, 0.0, 1.0)
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = LOOK
	var here := name_of(_world.player.global_position)
	if here != _in:
		_in = here
		_since = _clock
	elif here != "" and here != said and _clock - _since >= STAYED:
		if _clock - float(_told.get(here, -INF)) > AGAIN:
			_say(here)
		said = here


func _say(what: String) -> void:
	_told[what] = _clock
	_label.text = what
	_shown_for = 0.0
	var small := _is_small()
	# On a touch screen, whose lower corner is the thumb's, under the minimap and its bars, or
	# where that is too low beside it, between the notices and the speed. Otherwise in that
	# corner, over what is said where there is no room beside it.
	var touched: bool = _world.touch != null and _world.touch.visible
	var grows := Control.GROW_DIRECTION_END if touched else Control.GROW_DIRECTION_BEGIN
	_label.grow_horizontal = grows
	_label.grow_vertical = grows
	_label.set_anchors_preset(Control.PRESET_TOP_LEFT if touched else Control.PRESET_BOTTOM_RIGHT)
	var map: Rect2 = _world.minimap.get_global_rect()
	var at := Vector2(-30.0, -110.0 if small else -26.0)
	if touched:
		at = Vector2(map.end.x + 14.0, map.position.y + 44.0) if small else Vector2(map.position.x, map.end.y + 68.0)
	_label.offset_left = at.x
	_label.offset_right = at.x
	_label.offset_top = at.y
	_label.offset_bottom = at.y


func _is_small() -> bool:
	return get_viewport().get_visible_rect().size.y < 500.0


## (Not as it is said: its letters are made ready in the size it has, core/letters_ready.gd.)
func _fit() -> void:
	_label.add_theme_font_size_override("font_size", 24 if _is_small() else 34)
