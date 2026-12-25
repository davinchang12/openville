extends Control
## The in-game phone (P): a rounded body with a screen: the time and the signal along its
## top, a home screen with the hour, your money, what is next and the apps, and the apps: a
## map of the region to mark a place on, and those of APPS, a script each
## (core/phone_app.gd). The camera is the screen itself (core/phone_camera.gd).
## While it is open the mouse is free so you can tap the screen; walking still works. On a
## screen too low for a standing phone it lies on its side.

const MapView := preload("res://core/phone_map.gd")
const Icons := preload("res://core/map_icons.gd")
const Style := preload("res://core/ui_style.gd")
const Camera := preload("res://core/phone_camera.gd")

## What is on it besides the map: its screen's name -> its script and its title.
const APPS := {
	"jobs": ["res://core/phone_work.gd", "phone_jobs"],
	"messages": ["res://core/phone_messages.gd", "phone_messages"],
	"people": ["res://core/phone_people.gd", "phone_people"],
	"journal": ["res://core/phone_journal.gd", "phone_journal"],
	"photos": ["res://core/phone_photos.gd", "phone_photos"],
	"bank": ["res://core/phone_bank.gd", "phone_bank"],
	"market": ["res://core/phone_market.gd", "phone_market"],
	"weather": ["res://core/phone_weather.gd", "phone_weather"],
	"progress": ["res://core/phone_progress.gd", "phone_progress"],
}
## The signs on the home screen, in rows: a screen, its sign's two colours; the camera and
## the save are no screens.
const HOME := [
	["map", "phone_map", "1f5f6b", "2f8f86"], ["jobs", "phone_jobs", "b4532f", "e58a3f"],
	["messages", "phone_messages", "2f7a48", "4fb36b"], ["people", "phone_people", "5a45a0", "8a6fdc"],
	["journal", "phone_journal", "4d5a2a", "8a9a4a"], ["weather", "phone_weather", "2a62a8", "6fb0e6"],
	["camera", "phone_camera", "3c464e", "66747e"], ["bank", "phone_bank", "1d4f7c", "3a86c0"],
	["market", "phone_market", "1c262d", "33444f"], ["save", "phone_save", "8a3550", "cc5f78"],
	["progress", "phone_progress", "7a5a16", "d3a13a"],
]
const STANDING := Vector2(324, 640)
const LYING := Vector2(520, 366)
## Held upright a screen is no wider than the phone and this on both sides of it: then this much
## under it is left for the button that puts it away, if it stays as high as the second (px).
const UNDER := 60.0
const LEAST := 584.0
## The bar at its foot, for a thumb.
const BAR := Vector2(170, 34)
## The case round the glass, and the corners of the two.
const CASE := 11.0
const APP := 58.0
const CORNER := 42.0
const STATUS_HEIGHT := 34.0
const EDGE := 14.0
## A round button on it.
const ROUND := 48.0
## The button for the train or bus on the map's card: how high, and how far under the rest.
const RIDE_HIGH := 44
const RIDE_GAP := 8

var world: Node
var jobs: Node
var map: Control
var camera: Control

var _lying := false
var _body: Control
var _glass: Control
var _screens: Dictionary = {}  # name -> Control
var _open := "home"
var _status: Control
var _clock: Label
var _home_box: BoxContainer
var _big_clock: Label
var _today: Label
var _money: Label
var _next: Button
var _next_title: Label
var _next_line: Label
var _place_card: PanelContainer
var _place_spot: Control
var _place_title: Label
var _place_line: Label
var _clear_button: Button
## The train or the bus there, where that is faster than walking (core/route.gd).
var _ride_button: Button
var _dock: GridContainer
var _was_captured := false
var _by_pad := false
var _shown := 0


func setup(p_world: Node, p_jobs: Node) -> void:
	world = p_world
	jobs = p_jobs


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	if size.x < 1.0:
		size = STANDING
	_body = _layer(self)
	var case := _layer(_body)
	case.draw.connect(_draw_case.bind(case))
	_glass = _layer(_body)
	_glass.clip_contents = true
	var paper := _layer(_glass)
	paper.draw.connect(_draw_paper.bind(paper))
	for screen_name: String in ["home", "map"]:
		_screens[screen_name] = _layer(_glass)
	for app: String in APPS:
		_screens[app] = load(APPS[app][0]).new()
		_screens[app].setup(self, APPS[app][1])
		_glass.add_child(_screens[app])
	_build_home(_screens["home"])
	_build_map(_screens["map"])
	camera = Camera.new()
	camera.setup(world)
	get_parent().add_child.call_deferred(camera)
	_status = _layer(_glass)
	_status.draw.connect(_draw_status)
	_clock = Style.label("", 14, Style.TEXT, true)
	_status.add_child(_clock)
	var bezel := _layer(_body)
	bezel.draw.connect(_draw_bezel.bind(bezel))
	_add_bar()
	resized.connect(_fit)
	if world.get("route"):
		world.route.changed.connect(_refresh_next)
	_fit()
	_show("home")


func _layer(parent: Control) -> Control:
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(layer)
	return layer


## The bar at the foot goes back to the home screen, and from there puts the phone away.
func _add_bar() -> void:
	var bar := Button.new()
	bar.flat = true
	bar.focus_mode = Control.FOCUS_NONE
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar.offset_left = -BAR.x * 0.5
	bar.offset_right = BAR.x * 0.5
	bar.offset_top = -BAR.y
	bar.pressed.connect(func() -> void:
		if _open == "home":
			toggle()
		else:
			_show("home"))
	_body.add_child(bar)


## How big the phone is on a screen, and which way up.
static func size_on(screen: Vector2) -> Vector2:
	var margin := 24.0
	if screen.y >= STANDING.y * 0.86 + margin or screen.y > screen.x:
		var high := screen.y - margin
		if screen.x < STANDING.x + 2.0 * UNDER and high - UNDER >= LEAST:
			high -= UNDER
		return Vector2(minf(STANDING.x, screen.x - 12.0), minf(STANDING.y, high))
	return Vector2(minf(LYING.x, screen.x * 0.62), minf(LYING.y, screen.y - margin))


func _fit() -> void:
	_lying = size.x > size.y
	_glass.set_anchors_preset(Control.PRESET_FULL_RECT)
	_glass.offset_left = CASE
	_glass.offset_top = CASE
	_glass.offset_right = -CASE
	_glass.offset_bottom = -CASE
	_clock.position = Vector2(24, 7)
	_home_box.vertical = not _lying
	# (Lying down there is room for three rows, close together beside the clock.)
	_dock.add_theme_constant_override("h_separation", 4 if _lying else 10)
	_next_title.custom_minimum_size.x = 134 if _lying else 170
	_fit_card()
	_place_card.anchor_right = 0.62 if _lying else 1.0
	_place_card.offset_right = 0.0 if _lying else -EDGE + 4.0


func toggle() -> void:
	visible = not visible
	if visible:
		_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_show("home")
		_body.position.y = 70.0
		_body.modulate.a = 0.0
		var up := create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		up.tween_property(_body, "position:y", 0.0, 0.24)
		up.tween_property(_body, "modulate:a", 1.0, 0.12)
	elif _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _show(screen_name: String) -> void:
	_open = screen_name
	for one: String in _screens:
		_screens[one].visible = one == screen_name
	if APPS.has(screen_name):
		_screens[screen_name].opened()
	elif screen_name == "map":
		map.center_on_you()
	_refresh_next()
	_status.queue_redraw()
	_focus_first.call_deferred()


## A gamepad goes through the buttons with its cross, from the first of the screen it is
## on. The mouse and the keys leave them be (or the jump key would press the last again).
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey:
		_by_pad = event is InputEventJoypadButton
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		if _open == "home":
			toggle()
		elif APPS.has(_open):
			_screens[_open].go_back()
		else:
			_show("home")
		get_viewport().set_input_as_handled()
	elif not _by_pad:
		var on := get_viewport().gui_get_focus_owner()
		if on and is_ancestor_of(on):
			on.release_focus()


## Open, and used with a gamepad: its A button presses what is on the screen.
func has_the_pad() -> bool:
	return visible and _by_pad


func _focus_first() -> void:
	if not _by_pad or not visible:
		return
	var first: Button = null
	for button: Button in find_children("*", "Button", true, false):
		button.focus_mode = Control.FOCUS_ALL
		if first == null and button.is_visible_in_tree() and not button.is_queued_for_deletion():
			first = button
	if first:
		first.grab_focus()


func _process(_delta: float) -> void:
	if not visible or world.day_night == null:
		return
	var time: String = world.day_night.clock_text()
	var now := hash([time, GameState.money, _open, roundi(world.route.metres / 10.0), _unread()])
	if now == _shown:
		return
	_shown = now
	_clock.text = time
	_big_clock.text = time
	_today.text = "%s · %s" % [world.day_night.date_text(), world.weather.label() if world.get("weather") else ""]
	_money.text = GameState.format_money(GameState.money)
	_dock.get_child(2).get_child(0).queue_redraw()
	_refresh_next()


func _unread() -> int:
	return world.systems["missions"].unread() if world.systems.has("missions") else 0


# --- The home screen --------------------------------------------------------------------

func _build_home(screen: Control) -> void:
	_home_box = BoxContainer.new()
	_home_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_box.offset_left = 20
	_home_box.offset_right = -20
	_home_box.offset_top = STATUS_HEIGHT + 10
	_home_box.offset_bottom = -26
	_home_box.add_theme_constant_override("separation", 20)
	screen.add_child(_home_box)

	var today := _column(_home_box, 2)
	today.size_flags_vertical = Control.SIZE_EXPAND_FILL
	today.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_big_clock = Style.label("", 62, Style.TEXT, true)
	_today = Style.label("", 15, Color(Style.TEXT, 0.85))
	today.add_child(_big_clock)
	today.add_child(_today)
	today.add_child(_gap(12))

	var wallet := PanelContainer.new()
	wallet.add_theme_stylebox_override("panel", Style.panel(Color(0.05, 0.09, 0.12, 0.5), 20, 14))
	wallet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	today.add_child(wallet)
	var purse := _column(wallet, 0)
	var wallet_name := Style.label("", 13, Color(Style.TEXT, 0.7))
	Content.write(wallet_name, "phone_wallet")
	purse.add_child(wallet_name)
	_money = Style.label("", 26, Style.MONEY, true)
	purse.add_child(_money)
	today.add_child(_gap(8))

	_next = Button.new()
	_next.custom_minimum_size.y = 62
	_next.focus_mode = Control.FOCUS_NONE
	Style.faces(_next, Color(0.05, 0.09, 0.12, 0.5), 20)
	_next.pressed.connect(func() -> void:
		_show("map")
		map.show_way())
	_next.draw.connect(func() -> void: Icons.draw(_next, &"mark_far" if world.route.kind == world.route.Kind.WAYPOINT else &"goal_far", Vector2(27, 31), 1.3))
	today.add_child(_next)
	var lines := _column(_next, 0)
	lines.position = Vector2(50, 11)
	_next_title = Style.label("", 15, Style.TEXT, true)
	_next_line = Style.label("", 13, Color(Style.TEXT, 0.75))
	_next_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_next_title.clip_text = true
	lines.add_child(_next_title)
	lines.add_child(_next_line)

	_dock = GridContainer.new()
	_dock.columns = 4
	_dock.size_flags_vertical = Control.SIZE_SHRINK_END
	_dock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock.add_theme_constant_override("v_separation", 12)
	_home_box.add_child(_dock)
	for one: Array in HOME:
		_dock.add_child(_app(StringName("app_" + String(one[0])), one[1], Color(String(one[2])), Color(String(one[3])), _open_app.bind(one[0])))


func _open_app(app: String) -> void:
	match app:
		"camera":
			toggle()
			camera.open()
		"save":
			world.save_game()
		_:
			_show(app)


## An app: its drawn sign on a rounded square, its name under it, and how many messages
## nobody has read yet.
func _app(sign_name: StringName, title: String, low: Color, high: Color, action: Callable) -> Control:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	var button := Button.new()
	button.custom_minimum_size = Vector2(APP, APP)
	button.focus_mode = Control.FOCUS_NONE
	Style.faces(button, low, 17)
	button.draw.connect(func() -> void:
		button.draw_style_box(Style.panel(high, 15), Rect2(2, 2, APP - 4, APP - 7))
		Icons.draw(button, sign_name, Vector2(APP * 0.5, APP * 0.5 - 1.0), 0.86)
		if sign_name == &"app_messages" and _unread() > 0:
			var at := Vector2(APP - 5, 5)
			button.draw_circle(at, 10.0, Color("e2525c"), true, -1.0, true)
			button.draw_string(Style.font(true), at + Vector2(-9, 5), str(mini(_unread(), 9)), HORIZONTAL_ALIGNMENT_CENTER, 18, 13, Color.WHITE))
	button.pressed.connect(action)
	box.add_child(button)
	var label := Style.label("", 12)
	Content.write(label, title)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.09, 0.12, 0.5))  # (over the sun)
	label.add_theme_constant_override("outline_size", 5)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	return box


# --- The map ----------------------------------------------------------------------------

func _build_map(screen: Control) -> void:
	map = MapView.new()
	map.world = world
	map.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.add_child(map)

	var back := _round_button(&"back", _show.bind("home"))
	back.position = Vector2(EDGE - 2, STATUS_HEIGHT + 4)
	screen.add_child(back)
	var tools := _column(screen, 8)
	tools.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tools.offset_left = -EDGE - ROUND
	tools.offset_top = STATUS_HEIGHT + 4
	tools.add_child(_round_button(&"plus", func() -> void: map.closer(1.7)))
	tools.add_child(_round_button(&"minus", func() -> void: map.closer(1.0 / 1.7)))
	tools.add_child(_round_button(&"locate", func() -> void: map.center_on_you()))

	# Where you are going, over the map's foot.
	_place_card = PanelContainer.new()
	_place_card.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_place_card.offset_left = EDGE - 4
	_place_card.offset_right = -EDGE + 4
	_place_card.offset_top = -82
	_place_card.offset_bottom = -20
	_place_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_card.add_theme_stylebox_override("panel", Style.panel(Color(Style.INK, 0.92), 20, 10))
	screen.add_child(_place_card)
	var rows := _column(_place_card, RIDE_GAP)
	rows.alignment = BoxContainer.ALIGNMENT_END
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(row)
	_place_spot = Control.new()
	_place_spot.custom_minimum_size = Vector2(26, 0)
	_place_spot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_spot.draw.connect(func() -> void: Icons.draw(_place_spot, &"mark_far" if world.route.kind == world.route.Kind.WAYPOINT else &"goal_far", Vector2(15, _place_spot.size.y * 0.5), 1.15))
	row.add_child(_place_spot)
	var words := _column(row, -2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	_place_title = Style.label("", 15, Style.TEXT, true)
	_place_title.clip_text = true
	_place_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_place_line = Style.label("", 13, Style.MUTED)
	_place_line.clip_text = true
	words.add_child(_place_title)
	words.add_child(_place_line)
	_clear_button = _round_button(&"close", func() -> void: world.route.mark(Vector3.INF))
	row.add_child(_clear_button)
	_ride_button = Button.new()
	_ride_button.custom_minimum_size.y = RIDE_HIGH
	_ride_button.focus_mode = Control.FOCUS_NONE
	_ride_button.clip_text = true
	_ride_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_ride_button.add_theme_font_size_override("font_size", 13)
	Style.faces(_ride_button, Color(Style.WORK, 0.24), 14)
	_ride_button.visible = false
	_ride_button.pressed.connect(func() -> void: world.route.take_ride(not world.route.by_ride))
	rows.add_child(_ride_button)
	map.other_way = func() -> void:
		if _ride_button.visible:
			_ride_button.pressed.emit()


## A round button with a sign on it, big enough for a thumb.
func _round_button(sign_name: StringName, action: Callable) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(ROUND, ROUND)
	button.size = button.custom_minimum_size
	button.focus_mode = Control.FOCUS_NONE
	Style.faces(button, Color(Style.INK, 0.86), ROUND * 0.5)
	button.draw.connect(func() -> void: Icons.draw(button, sign_name, button.size * 0.5, 1.05))
	button.pressed.connect(action)
	return button


## The card is as high as what is on it, and the map's middle is the middle of the rest.
func _fit_card() -> void:
	var more := RIDE_HIGH + RIDE_GAP if _ride_button.visible else 0
	_place_card.offset_top = -82 - more
	map.covered = Vector4(0, STATUS_HEIGHT, 0, 86 + more)


## What the home screen and the map say of where you are going.
func _refresh_next() -> void:
	if _next == null or _place_card == null or world.get("route") == null:
		return
	var route: Node = world.route
	var going: bool = route.kind != route.Kind.NONE
	var title := _name_of_goal() if going else Content.t("map_mark_hint")
	var far := Style.distance(route.metres) if going else Content.t("map_mark_hint_more")
	_next.visible = going
	_next_title.text = title
	_next_line.text = far
	_next.queue_redraw()
	_place_title.text = title
	_place_line.text = far
	_clear_button.visible = route.waypoint != Vector3.INF
	_place_spot.queue_redraw()
	var offers: bool = not route.ride.is_empty()
	if offers:
		# (Both to the second where in whole minutes they are the same.)
		var rides := maxi(1, roundi(route.ride["seconds"] / 60.0))
		var walks := maxi(1, roundi(route.ride["on_foot"] / 60.0))
		var to_the_second := func(seconds: float) -> String: return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]
		var times: Array = [rides, walks] if rides != walks else [to_the_second.call(route.ride["seconds"]), to_the_second.call(route.ride["on_foot"])]
		_ride_button.text = Content.t("ride_not", [walks]) if route.by_ride else Content.t("ride_offer", [
			Content.t("ride_train" if route.ride["service"] == world.systems["railway"] else "ride_bus"), route.ride["service"].stop_name(route.ride["from"])] + times)
	if _ride_button.visible != offers:
		_ride_button.visible = offers
		_fit_card()


func _name_of_goal() -> String:
	var route: Node = world.route
	if route.kind == route.Kind.MISSION:
		var run: Node = world.systems["missions"].run
		return Content.words(run.def["title"]) if run else ""
	if route.kind == route.Kind.RACE:
		return Content.words(world.systems["races"].def["name"])
	if route.kind == route.Kind.FARE:
		return Content.t("map_fare")
	if route.kind == route.Kind.JOB and not jobs.active.is_empty():
		return String(jobs.active["to"] if GameState.carrying_job else jobs.active["from"])
	return name_of(route.goal)


## What a place is called: the shop it is in front of, the town it is in, or just the mark.
func name_of(place: Vector3) -> String:
	var flat := Vector2(place.x, place.z)
	for shop: Dictionary in jobs.shops:
		if Vector2(shop["pos"].x, shop["pos"].z).distance_to(flat) < 9.0:
			return String(shop["name"])
	if world.world_gen and world.world_gen.roads:
		for town: Dictionary in world.world_gen.roads.settlements:
			if town["center"].distance_to(flat) < town["radius"]:
				return String(town["name"])
	return Content.t("map_waypoint")


# --- Small helpers and what is drawn ----------------------------------------------------

func _pill(text: String, color: Color, ink: Color, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 46
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_text = true
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", Style.font(true))
	button.add_theme_font_size_override("font_size", 14)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, ink)
	Style.faces(button, color, 23, 10)
	button.pressed.connect(action)
	return button


func _column(parent: Node, gap: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", gap)
	parent.add_child(box)
	return box


func _gap(height: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


## The case: a dark metal edge with its buttons, on a soft shadow.
func _draw_case(on: Control) -> void:
	var metal := Style.panel(Color("4a545b"), 2)
	if _lying:
		on.draw_style_box(metal, Rect2(size.x * 0.30, -2, 64, 6))
	else:
		on.draw_style_box(metal, Rect2(size.x - 4, size.y * 0.24, 6, 64))
		on.draw_style_box(metal, Rect2(-2, size.y * 0.20, 6, 40))
		on.draw_style_box(metal, Rect2(-2, size.y * 0.28, 6, 40))
	var case := Style.panel(Color("0b0e11"), CORNER)
	case.corner_detail = 16
	case.shadow_color = Color(0, 0, 0, 0.4)
	case.shadow_size = 18
	case.shadow_offset = Vector2(0, 6)
	on.draw_style_box(case, Rect2(Vector2.ZERO, size))


## The edge of the glass, over the screen: it gives the screen its round corners.
func _draw_bezel(on: Control) -> void:
	var ring := Style.panel(Color.TRANSPARENT, CORNER - 1.5)
	ring.corner_detail = 16
	ring.draw_center = false
	ring.border_color = Color("0b0e11")
	ring.set_border_width_all(int(CASE))
	on.draw_style_box(ring, Rect2(Vector2.ONE * 1.5, size - Vector2.ONE * 3.0))
	var metal := Style.panel(Color.TRANSPARENT, CORNER)
	metal.corner_detail = 16
	metal.draw_center = false
	metal.border_color = Color("5a656d")
	metal.set_border_width_all(2)
	on.draw_style_box(metal, Rect2(Vector2.ZERO, size))
	# The bar you would swipe, at the foot.
	var bar := Style.panel(Color(1, 1, 1, 0.6), 2)
	on.draw_style_box(bar, Rect2(size.x * 0.5 - 52, size.y - CASE - 9, 104, 4))


## The hour, the camera, the signal and the battery.
func _draw_status() -> void:
	if _open == "map":
		var shade := Color(0.05, 0.08, 0.1, 0.55)
		_status.draw_rect(Rect2(0, 0, _status.size.x, STATUS_HEIGHT - 6), shade)
		_status.draw_polygon(PackedVector2Array([Vector2(0, STATUS_HEIGHT - 6), Vector2(_status.size.x, STATUS_HEIGHT - 6), Vector2(_status.size.x, STATUS_HEIGHT + 8), Vector2(0, STATUS_HEIGHT + 8)]), PackedColorArray([shade, shade, Color(shade, 0), Color(shade, 0)]))
	var right := _status.size.x - 24
	var ink := Style.TEXT
	_status.draw_circle(Vector2(_status.size.x * 0.5, 15), 6.5, Color("0b0e11"), true, -1.0, true)
	_status.draw_circle(Vector2(_status.size.x * 0.5, 15), 2.4, Color("24354a"), true, -1.0, true)
	for k in 4:
		var high := 4.0 + k * 2.6
		_status.draw_style_box(Style.panel(ink, 1), Rect2(right - 52 + k * 5, 22 - high, 3.2, high))
	var shell := Style.panel(Color.TRANSPARENT, 4)
	shell.draw_center = false
	shell.border_color = Color(ink, 0.6)
	shell.set_border_width_all(1)
	_status.draw_style_box(shell, Rect2(right - 25, 11, 22, 11))
	_status.draw_style_box(Style.panel(ink, 2), Rect2(right - 23, 13, 14, 7))
	_status.draw_style_box(Style.panel(Color(ink, 0.6), 1), Rect2(right - 2, 14.5, 2, 4))


## Evening over the bay: the home screen's picture.
func _draw_paper(on: Control) -> void:
	var w := on.size.x
	var h := on.size.y
	var bands := [[0.0, Color("20344f")], [0.34, Color("6b5478")], [0.58, Color("e0825f")], [0.7, Color("f6bd74")]]
	for k in range(1, bands.size()):
		var a: Array = bands[k - 1]
		var b: Array = bands[k]
		on.draw_polygon(PackedVector2Array([Vector2(0, h * a[0]), Vector2(w, h * a[0]), Vector2(w, h * b[0]), Vector2(0, h * b[0])]), PackedColorArray([a[1], a[1], b[1], b[1]]))
	var sun := Vector2(w * 0.7, h * 0.655)
	for k in 5:
		on.draw_circle(sun, 78.0 - k * 9.0, Color(1.0, 0.88, 0.62, 0.07), true, -1.0, true)
	on.draw_circle(sun, 30.0, Color("ffe9b8"), true, -1.0, true)
	on.draw_polygon(PackedVector2Array([Vector2(0, h * 0.7), Vector2(w, h * 0.7), Vector2(w, h), Vector2(0, h)]), PackedColorArray([Color("c5735c"), Color("c5735c"), Color("1c3a4c"), Color("1c3a4c")]))
	for k in 6:
		var wide := 58.0 - k * 7.0
		on.draw_style_box(Style.panel(Color(1.0, 0.9, 0.7, 0.42 - k * 0.055), 2), Rect2(sun.x - wide * 0.5 + (4.0 if k % 2 == 0 else -5.0), h * 0.7 + 5.0 + k * 8.5, wide, 3))
	# Two headlands, the far one paler.
	for land: Array in [[0.70, 0.075, 1.2, Color("8f5a63")], [0.735, 0.12, 0.4, Color("37384f")]]:
		var shore := PackedVector2Array([Vector2(-2, h * land[0])])
		for k in 25:
			var t := k / 24.0
			var rise := pow(maxf(1.0 - t * (1.0 if land[2] > 1.0 else 1.5), 0.0), 1.3) * (0.8 + 0.2 * sin(t * 9.0 + land[2] * 3.0))
			shore.append(Vector2(w * t, h * land[0] - h * land[1] * rise - 0.5))
		shore.append(Vector2(w + 2, h * land[0]))
		if Geometry2D.triangulate_polygon(shore).size() > 0:
			on.draw_colored_polygon(shore, land[3])
