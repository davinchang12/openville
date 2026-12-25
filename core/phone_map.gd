extends Control
## The phone's map: the whole region, north up. Drag to move it, pinch, turn the wheel or
## use the buttons to come closer, tap a place to mark it as your waypoint and tap the
## mark to take it off. On a gamepad or the keys (actions `map_*`) the cross in the middle
## is what you point with. It shows the way to where you are going, the towns by name and
## the same signs as the minimap.

const Minimap := preload("res://core/minimap.gd")
const Icons := preload("res://core/map_icons.gd")
const Style := preload("res://core/ui_style.gd")
const CityBuilder := preload("res://core/city_builder.gd")

## Pixels to the metre: the closest, and how the map opens. (The furthest shows it all.)
const CLOSEST := 3.0
const OPENS_AT := 0.55
## A press that moves less than this (px) is a tap; this near a mark is on it.
const TAP := 10.0
const ON_MARK := 24.0
const PAN_SPEED := 420.0  # px a second, with the stick right over
## Shops and stations are shown from this scale on; before that only what you look for.
const SHOPS_FROM := 0.16
const SERVICES_FROM := 0.12
## A town is a dot with a name up to this scale, then its houses are there to see.
const TOWN_DOTS := 0.3

var world: Node
## What of the map something lies over, from its edges in (left, top, right, bottom):
## what is looked at is put in the middle of the rest.
var covered := Vector4.ZERO
## The other way there, if there is one (core/phone.gd), for a key or a pad.
var other_way := func() -> void: pass

var _sheet: Node2D
var _over: Control
var _middle := Vector2.ZERO
var _zoom := OPENS_AT
var _zoom_to := OPENS_AT
var _zoom_at := Vector2.ZERO
var _by_stick := false
var _fingers: Dictionary = {}  # finger (-1: the mouse) -> where it is
var _travel := 0.0
var _shown := 0


func _ready() -> void:
	clip_contents = true
	_sheet = world.minimap.new_sheet()
	add_child(_sheet)
	_over = Control.new()
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.draw.connect(_draw_over)
	add_child(_over)
	resized.connect(func() -> void: _shown = 0)


## Opens on where you are.
func center_on_you() -> void:
	_zoom_to = maxf(_zoom_to, OPENS_AT)
	_zoom = _zoom_to
	_middle = _you()
	_by_stick = false


## Shows all of the way at once.
func show_way() -> void:
	var box := Rect2(_you(), Vector2.ZERO)
	for point: Vector3 in world.route.ahead:
		box = box.expand(Vector2(point.x, point.z))
	if world.route.goal != Vector3.INF:
		box = box.expand(Vector2(world.route.goal.x, world.route.goal.z))
	var room := _clear().size - Vector2(70, 90)
	_zoom_to = clampf(minf(room.x / maxf(box.size.x, 1.0), room.y / maxf(box.size.y, 1.0)), _furthest(), 1.2)
	_zoom = _zoom_to
	_middle = box.get_center()


func closer(times: float, at := Vector2.INF) -> void:
	_zoom_at = _clear().get_center() if at == Vector2.INF else at
	_zoom_to = clampf(_zoom_to * times, _furthest(), CLOSEST)


## What of the map is not lain over.
func _clear() -> Rect2:
	return Rect2(covered.x, covered.y, size.x - covered.x - covered.z, size.y - covered.y - covered.w)


func _furthest() -> float:
	return minf(size.x, size.y) / world.minimap.map_rect.size.x


func _you() -> Vector2:
	var player: Node3D = world.player
	var at: Vector3 = player.vehicle.global_position if player.vehicle else player.global_position
	return Vector2(at.x, at.z)


func to_map(p: Vector2) -> Vector2:
	return _clear().get_center() + (p - _middle) * _zoom


func to_world(point: Vector2) -> Vector2:
	return _middle + (point - _clear().get_center()) / _zoom


## Marks the place under a point of the map, or takes off the mark that stands there.
func mark_at(point: Vector2) -> void:
	var marked: Vector3 = world.route.waypoint
	if marked != Vector3.INF:
		var on_map := to_map(Vector2(marked.x, marked.z))
		if point.distance_to(on_map) < ON_MARK or point.distance_to(on_map - Vector2(0, 16)) < ON_MARK:
			world.route.mark(Vector3.INF)
			return
	var place := to_world(point)
	if world.minimap.map_rect.has_point(place):
		world.route.mark(world.surface_at(place.x, place.y))


func _gui_input(event: InputEvent) -> void:
	# (A touch comes a second time as a mouse the engine makes of it: that one is left.)
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event()
		return
	if event is InputEventScreenTouch:
		_press(event.index, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_press(-1, event.position, event.pressed)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			closer(1.25, event.position)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			closer(0.8, event.position)
	elif event is InputEventMouseMotion:
		_drag(-1, event.position)
	elif event is InputEventMagnifyGesture:
		closer(event.factor, event.position)
	elif event is InputEventPanGesture:
		_move_by(-event.delta * 12.0)
	else:
		return
	accept_event()


func _press(finger: int, at: Vector2, down: bool) -> void:
	_by_stick = false
	if down:
		if _fingers.is_empty():
			_travel = 0.0
		else:
			_travel = INF  # (a second finger: a pinch, no tap)
		_fingers[finger] = at
	elif _fingers.has(finger):
		_fingers.erase(finger)
		if _fingers.is_empty() and _travel < TAP:
			mark_at(at)


## One finger moves the map; two move it and bring it closer about the point between them.
func _drag(finger: int, at: Vector2) -> void:
	if not _fingers.has(finger):
		return
	var was: Vector2 = _fingers[finger]
	_travel += was.distance_to(at)
	if _fingers.size() == 1:
		if _travel >= TAP:
			_move_by(at - was)
	else:
		for other: int in _fingers:
			if other != finger:
				var still: Vector2 = _fingers[other]
				var under := to_world((was + still) * 0.5)
				_zoom = clampf(_zoom * at.distance_to(still) / maxf(was.distance_to(still), 1.0), _furthest(), CLOSEST)
				_zoom_to = _zoom
				_middle += under - to_world((at + still) * 0.5)
				break
	_fingers[finger] = at


func _move_by(pixels: Vector2) -> void:
	_middle -= pixels / _zoom
	var rect: Rect2 = world.minimap.map_rect
	_middle = _middle.clamp(rect.position, rect.end)


## (Before the game hears it: the button that marks does something else in the street.)
func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("map_mark"):
		_by_stick = true
		mark_at(_clear().get_center())
		get_viewport().set_input_as_handled()
	elif is_visible_in_tree() and event.is_action_pressed("cycle"):
		other_way.call()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_fingers.clear()
		return
	var push := Input.get_vector("map_left", "map_right", "map_up", "map_down")
	if push != Vector2.ZERO:
		_by_stick = true
		_move_by(-push * PAN_SPEED * delta)
	var nearer := Input.get_axis("map_zoom_out", "map_zoom_in")
	if nearer != 0.0:
		_by_stick = true
		closer(pow(3.0, nearer * delta))
	if absf(_zoom_to / _zoom - 1.0) > 0.002:
		var under := to_world(_zoom_at)
		_zoom *= pow(_zoom_to / _zoom, minf(delta * 14.0, 1.0))
		_middle += under - to_world(_zoom_at)
	var player: Node3D = world.player
	var heading: float = player.vehicle.rotation.y if player.vehicle else player.facing()
	var now := hash([_middle, _zoom, _by_stick, _you().snappedf(0.2), snappedf(heading, 0.02), snappedf(Materials.night, 0.05), world.minimap._signs, world.route.ahead.size(), snappedf(world.route.metres, 0.5), world.route.goal, covered])
	if now == _shown:
		return
	_shown = now
	_sheet.aim(_middle, _clear().get_center(), _zoom)
	_sheet.light(lerpf(1.0, 0.8, Materials.night))
	_over.queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("193a4b"))


func _draw_over() -> void:
	Minimap.draw_way(_over, world.route, Transform2D(0.0, Vector2.ONE * _zoom, 0.0, _clear().get_center() - _middle * _zoom), lerpf(3.4, 5.0, clampf(_zoom / OPENS_AT, 0.0, 1.0)))
	var window := Rect2(Vector2.ZERO, size).grow(20.0)
	var you := to_map(_you())
	var shown: Array[Dictionary] = []
	for one: Dictionary in world.minimap._signs:
		var least := 0.0
		match one["sign"]:
			&"shop", &"parcel":
				least = SHOPS_FROM
			&"fuel", &"police", &"hospital", &"garage", &"dealer", &"bus":
				least = SERVICES_FROM
		var at := to_map(Vector2(one["at"].x, one["at"].z))
		if _zoom >= least and window.has_point(at):
			shown.append({"sign": one["sign"], "at": at, "pin": one["pin"]})
	# (A name goes under its place where you or a goal stand on it.)
	var standing: Array[Vector2] = [you]
	for one in shown:
		if one["pin"] != &"":
			standing.append(one["at"])
	# The city's name first, then the towns', then the villages': one that would run into a
	# name already there is left out, its dot stays.
	var written: Array[Rect2] = []
	if _zoom < TOWN_DOTS:
		_draw_name(Content.display_name(world.region), CityBuilder.footprint(world.city_cfg).get_center(), 15, standing, written)
	elif world.city.get("lots"):
		var middles: Dictionary = world.city.lots.district_middles()
		for id: String in middles:
			_draw_name(Content.display_name(world.city_cfg["districts"][id]), middles[id], 13, standing, written)
	if world.world_gen and world.world_gen.roads:
		for font_size: int in [14, 12]:
			for town: Dictionary in world.world_gen.roads.settlements:
				if (town["kind"] == "town") == (font_size == 14):
					_draw_name(String(town["name"]), town["center"], font_size, standing, written)
	Minimap.draw_signs(_over, shown, 0.95)
	var player: Node3D = world.player
	Icons.draw(_over, &"me", you, 1.0, -(player.vehicle.rotation.y if player.vehicle else player.facing()))
	if _by_stick:
		Icons.draw(_over, &"cross_hair", _clear().get_center())


func _draw_name(text: String, place: Vector2, font_size: int, standing: Array[Vector2], written: Array[Rect2]) -> void:
	var at := to_map(place)
	if text == "" or not Rect2(Vector2.ZERO, size).grow(60.0).has_point(at):
		return
	var font := Style.font(true)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if _zoom < TOWN_DOTS:
		Icons.draw(_over, &"town", at)
	var under := standing.any(func(on: Vector2) -> bool: return on.distance_to(at) < 26.0)
	var from := Vector2.ZERO
	var free := false
	for below: bool in [under, not under]:  # (the other side of its dot, if this one is taken)
		from = at + Vector2(-width * 0.5, 14.0 + font_size if below else -10.0)
		from.x = clampf(from.x, 8.0, maxf(size.x - width - 8.0, 8.0))
		var lies := Rect2(from.x, from.y - font_size, width, font_size * 1.2)
		if not written.any(func(other: Rect2) -> bool: return other.intersects(lies)):
			written.append(lies)
			free = true
			break
	if not free:
		return
	_over.draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0.05, 0.09, 0.11, 0.75))
	_over.draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Style.TEXT)
