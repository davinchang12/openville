extends PanelContainer
## The in-game phone (P): a map of the whole city and a jobs app with delivery work.
## While it is open the mouse is free so you can tap the screen; walking still works.

const MapView := preload("res://core/phone_map.gd")

var world: Node
var jobs: Node

var _clock: Label
var _money: Label
var _screens: Control
var _home: VBoxContainer
var _map_screen: VBoxContainer
var _jobs_screen: VBoxContainer
var _jobs_list: VBoxContainer
var _was_captured := false


func setup(p_world: Node, p_jobs: Node) -> void:
	world = p_world
	jobs = p_jobs


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(300, 520)
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("0e1013")
	frame.set_corner_radius_all(28)
	frame.set_content_margin_all(14)
	frame.border_color = Color("2c3036")
	frame.set_border_width_all(3)
	add_theme_stylebox_override("panel", frame)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	var bar := HBoxContainer.new()
	column.add_child(bar)
	_clock = _text("", 15)
	bar.add_child(_clock)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	_money = _text("", 15)
	bar.add_child(_money)

	_screens = Control.new()
	_screens.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_screens.custom_minimum_size = Vector2(272, 440)
	column.add_child(_screens)

	# Home screen with two apps.
	_home = _screen()
	var apps := HBoxContainer.new()
	apps.alignment = BoxContainer.ALIGNMENT_CENTER
	apps.add_theme_constant_override("separation", 18)
	_home.add_child(_spacer(40))
	_home.add_child(apps)
	apps.add_child(_app_button(Content.t("phone_map"), Color("2f80ed"), _show.bind("map")))
	apps.add_child(_app_button(Content.t("phone_jobs"), Color("f2994a"), _show.bind("jobs")))

	# Map app.
	_map_screen = _screen()
	_map_screen.add_child(_header(Content.t("phone_map")))
	var map := MapView.new()
	map.world = world
	map.jobs = jobs
	map.custom_minimum_size = Vector2(272, 380)
	_map_screen.add_child(map)

	# Jobs app.
	_jobs_screen = _screen()
	_jobs_screen.add_child(_header(Content.t("phone_jobs")))
	_jobs_list = VBoxContainer.new()
	_jobs_list.add_theme_constant_override("separation", 8)
	_jobs_screen.add_child(_jobs_list)
	if jobs:
		jobs.changed.connect(_refresh_jobs)
	_show("home")


func _process(_delta: float) -> void:
	if not visible:
		return
	if world and world.day_night:
		_clock.text = "%s  %s · %s" % [world.day_night.clock_text(), world.day_night.date_text(), world.weather.label() if world.get("weather") else ""]
	_money.text = GameState.format_money(GameState.money)


func toggle() -> void:
	visible = not visible
	if visible:
		_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_show("home")
	elif _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _show(screen_name: String) -> void:
	_home.visible = screen_name == "home"
	_map_screen.visible = screen_name == "map"
	_jobs_screen.visible = screen_name == "jobs"
	if screen_name == "jobs":
		_refresh_jobs()


func _refresh_jobs() -> void:
	if _jobs_list == null:
		return
	for child in _jobs_list.get_children():
		child.queue_free()
	if jobs == null:
		return
	if not jobs.active.is_empty():
		var job: Dictionary = jobs.active
		_jobs_list.add_child(_text(Content.t("job_active"), 13, Color("9aa0a6")))
		_jobs_list.add_child(_text("%s  →  %s" % [job["from"], job["to"]], 17, Color.WHITE, true))
		_jobs_list.add_child(_text(GameState.format_money(job["reward"]), 22, Color("7ee08a")))
		var hint := Content.t("job_go_drop") if GameState.carrying_job else Content.t("job_go_pickup", [job["from"]])
		_jobs_list.add_child(_text(hint, 14, Color("c9cdd2"), true))
		_jobs_list.add_child(_button(Content.t("job_cancel"), Color("4a2a2a"), jobs.cancel))
		return
	_jobs_list.add_child(_text(Content.t("job_offers"), 13, Color("9aa0a6")))
	for i in jobs.offers.size():
		var offer: Dictionary = jobs.offers[i]
		var label := "%s  →  %s\n%s · %d m" % [offer["from"], offer["to"], GameState.format_money(offer["reward"]), int(offer["distance"])]
		_jobs_list.add_child(_button(label, Color("1f2a36"), jobs.accept.bind(i)))


# --- Small UI helpers -------------------------------------------------------------------

func _screen() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 10)
	_screens.add_child(box)
	return box


func _header(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var back := Button.new()
	back.text = "‹"
	back.flat = true
	back.add_theme_font_size_override("font_size", 26)
	back.pressed.connect(_show.bind("home"))
	row.add_child(back)
	row.add_child(_text(title, 20))
	return row


func _text(value: String, font_size: int, color := Color.WHITE, wrap := false) -> Label:
	var label := Label.new()
	label.text = value
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 268
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _spacer(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	return c


func _button(value: String, color: Color, action: Callable) -> Button:
	var b := Button.new()
	b.text = value
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(272, 58)
	b.add_theme_font_size_override("font_size", 15)
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = color.lightened(0.12 if state == "hover" else 0.0)
		box.set_corner_radius_all(12)
		box.set_content_margin_all(10)
		b.add_theme_stylebox_override(state, box)
	b.pressed.connect(action)
	return b


func _app_button(title: String, color: Color, action: Callable) -> VBoxContainer:
	var box := VBoxContainer.new()
	var icon := Button.new()
	icon.custom_minimum_size = Vector2(76, 76)
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(20)
	for state in ["normal", "hover", "pressed", "focus"]:
		icon.add_theme_stylebox_override(state, style)
	icon.pressed.connect(action)
	box.add_child(icon)
	var label := _text(title, 14)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	return box
