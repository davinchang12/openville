extends CanvasLayer
## A minimal, mostly invisible HUD in the style of big open-world games:
## - money and the clock appear in the top-right corner only when money changes,
##   with a "+Rp 13.000" style line;
## - an energy bar appears only while it is changing or running low;
## - subtitles for people talking (street vendors...);
## - small system notices (game saved...);
## - a minimap in the bottom-left corner;
## - a controls card, hidden until H is pressed.
## There are no "press E to ..." prompts: usable things glow softly in the world instead.

var player: Node
var day_night: Node

var _corner: VBoxContainer
var _clock: Label
var _money: Label
var _delta: Label
var _energy: ProgressBar
## Fuel gauge: only while driving, and only when it matters (low, filling up, or Tab).
var _fuel: ProgressBar
var _health: ProgressBar
## Speedometer, bottom-right, while driving: "42 mph" (region "speed_unit": "mph" or "km/h").
var _speed: Label
## Wanted stars, top-right under the money; they blink while no officer can see you.
var _stars: Control
var _blink := 0.0
var _health_time := 0.0
var _fuel_time := 0.0
var _subtitle: RichTextLabel
var _notice: Label
var _help: PanelContainer
var _root: Control

var _corner_time := 0.0
var _energy_time := 0.0
var _subtitle_time := 0.0
var _notice_time := 0.0
var _last_energy := -1.0


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Top-right corner: clock, money and the last change.
	_corner = VBoxContainer.new()
	_corner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_corner.position += Vector2(-28, 22)
	root.add_child(_corner)
	_clock = _label("", 18, HORIZONTAL_ALIGNMENT_RIGHT)
	_money = _label("", 30, HORIZONTAL_ALIGNMENT_RIGHT)
	_money.add_theme_color_override("font_color", Color("e9f5e1"))
	_delta = _label("", 22, HORIZONTAL_ALIGNMENT_RIGHT)
	for node in [_clock, _money, _delta]:
		_corner.add_child(node)
	_corner.modulate.a = 0.0

	# Energy bar, bottom-left, only when relevant.
	_energy = ProgressBar.new()
	_energy.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_energy.position += Vector2(24, -30)
	_energy.custom_minimum_size = Vector2(260, 7)
	_energy.max_value = GameState.MAX_ENERGY
	_energy.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("f2c94c")
	fill.set_corner_radius_all(4)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0, 0, 0, 0.45)
	track.set_corner_radius_all(4)
	_energy.add_theme_stylebox_override("fill", fill)
	_energy.add_theme_stylebox_override("background", track)
	_energy.modulate.a = 0.0
	root.add_child(_energy)
	_root = root

	# Subtitles.
	_subtitle = RichTextLabel.new()
	_subtitle.bbcode_enabled = true
	_subtitle.fit_content = true
	_subtitle.scroll_active = false
	_subtitle.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_subtitle.custom_minimum_size = Vector2(900, 0)
	_subtitle.position += Vector2(-450, -120)
	_subtitle.add_theme_font_size_override("normal_font_size", 22)
	_subtitle.add_theme_font_size_override("bold_font_size", 22)
	_subtitle.add_theme_constant_override("outline_size", 6)
	_subtitle.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_subtitle)

	# System notices (game saved, job accepted...), top-left like phone notifications.
	_notice = _label("", 17, HORIZONTAL_ALIGNMENT_LEFT)
	_notice.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_notice.position = Vector2(28, 24)
	root.add_child(_notice)

	# Controls card (H).
	_help = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09, 0.8)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(16)
	_help.add_theme_stylebox_override("panel", style)
	_help.set_anchors_preset(Control.PRESET_CENTER)
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.add_child(_label(Content.t("help"), 16, HORIZONTAL_ALIGNMENT_LEFT))
	_help.visible = false
	root.add_child(_help)

	_fuel = ProgressBar.new()
	_fuel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_fuel.position += Vector2(24, -44)
	_fuel.custom_minimum_size = Vector2(260, 7)
	_fuel.show_percentage = false
	var fuel_fill := StyleBoxFlat.new()
	fuel_fill.bg_color = Color("e07a3a")
	_fuel.add_theme_stylebox_override("fill", fuel_fill)
	_fuel.modulate.a = 0.0
	root.add_child(_fuel)

	# Health: red, above the others, shown while hurt.
	_health = ProgressBar.new()
	_health.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_health.position += Vector2(24, -58)
	_health.custom_minimum_size = Vector2(260, 7)
	_health.max_value = GameState.MAX_HEALTH
	_health.show_percentage = false
	var health_fill := StyleBoxFlat.new()
	health_fill.bg_color = Color("d94a4a")
	health_fill.set_corner_radius_all(4)
	_health.add_theme_stylebox_override("fill", health_fill)
	_health.add_theme_stylebox_override("background", track)
	_health.modulate.a = 0.0
	root.add_child(_health)
	GameState.health_changed.connect(func(_a: float) -> void: _health_time = 3.0)

	_speed = _label("", 34, HORIZONTAL_ALIGNMENT_RIGHT)
	_speed.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_speed.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_speed.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_speed.position += Vector2(-28, -70)
	_speed.visible = false
	root.add_child(_speed)

	_stars = Control.new()
	_stars.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_stars.position += Vector2(-28 - STAR_STEP * 5, 128)
	_stars.custom_minimum_size = Vector2(STAR_STEP * 5, STAR_STEP)
	_stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stars.draw.connect(_draw_stars)
	root.add_child(_stars)

	_last_energy = GameState.energy
	GameState.money_changed.connect(_on_money_changed)
	GameState.subtitle.connect(show_subtitle)
	GameState.notice.connect(show_notice)


func _process(delta: float) -> void:
	_corner_time -= delta
	_corner.modulate.a = clampf(_corner_time, 0.0, 1.0)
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
	if car:
		_speed.text = speed_text(car.speed, String(GameState.region().get("speed_unit", "km/h")))
	if car and car.fuel_capacity > 0.0:
		var ratio: float = car.fuel / car.fuel_capacity
		_fuel.value = ratio * 100.0
		var stations := get_tree().get_first_node_in_group("gas_stations")
		var filling: bool = stations != null and stations.refuelling
		_fuel.modulate.a = 1.0 if ratio < 0.25 or filling else clampf(_fuel_time, 0.0, 1.0)
	else:
		_fuel.modulate.a = 0.0

	_blink += delta
	_stars.queue_redraw()

	_health_time -= delta
	_health.value = GameState.health
	var hurt := GameState.health < GameState.MAX_HEALTH - 0.5
	_health.modulate.a = 1.0 if GameState.health < 35.0 else clampf(_health_time, 0.0, 1.0 if hurt else 0.0)

	_subtitle_time -= delta
	_subtitle.modulate.a = clampf(_subtitle_time * 2.0, 0.0, 1.0)
	_notice_time -= delta
	_notice.modulate.a = clampf(_notice_time, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_help"):
		_help.visible = not _help.visible
	elif event.is_action_pressed("show_status"):
		flash_status()
		_fuel_time = 3.0


## The minimap sits in the bottom-left corner, just above the energy bar.
func add_minimap(map: Control) -> void:
	map.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	map.position += Vector2(24, -map.custom_minimum_size.y - 38)
	_root.add_child(map)


func add_touch_controls(controls: Control) -> void:
	_root.add_child(controls)
	controls.visibility_changed.connect(_make_way_for.bind(controls))
	_make_way_for(controls)


## The thumb's buttons have the bottom right corner: the speed is read in the middle then.
func _make_way_for(controls: Control) -> void:
	if controls.visible:
		_speed.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_speed.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_speed.position.y -= 24


## Everything stays this far from the window's edges (left, top, right, bottom).
func keep_clear(margins: Vector4) -> void:
	_root.offset_left = margins.x
	_root.offset_top = margins.y
	_root.offset_right = -margins.z
	_root.offset_bottom = -margins.w


## The phone slides up in the bottom-right corner.
func add_phone(phone: Control) -> void:
	_root.add_child(phone)
	phone.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	phone.offset_left = -326
	phone.offset_top = -594
	phone.offset_right = -26
	phone.offset_bottom = -26


func _on_money_changed(amount: int) -> void:
	if amount > 0:
		Audio.play_ui("sounds/cash.wav", -6.0)
	_money.text = GameState.format_money(GameState.money)
	_delta.text = ("+" if amount >= 0 else "-") + GameState.format_money(absi(amount))
	_delta.add_theme_color_override("font_color", Color("7ee08a") if amount >= 0 else Color("ff8a7a"))
	_corner_time = 4.0


## Shows money and the time for a moment (Tab), like glancing at your wallet and watch.
func flash_status() -> void:
	_money.text = GameState.format_money(GameState.money)
	_delta.text = ""
	_corner_time = 3.0


func show_subtitle(speaker: String, text: String) -> void:
	var line := text
	if speaker != "":
		line = "[color=#f2c94c][b]%s:[/b][/color] %s" % [speaker, text]
	_subtitle.text = "[center]%s[/center]" % line
	_subtitle_time = 3.5


func show_notice(text: String) -> void:
	_notice.text = text
	_notice_time = 2.5


## m/s -> "42 mph" / "68 km/h".
static func speed_text(metres_per_second: float, unit: String) -> String:
	var factor := 2.23694 if unit == "mph" else 3.6
	return "%d %s" % [roundi(absf(metres_per_second) * factor), unit]


const STAR_STEP := 30.0


func _wanted() -> Node:
	return get_tree().get_first_node_in_group("wanted")


func _draw_stars() -> void:
	var wanted := _wanted()
	if wanted == null or wanted.stars == 0:
		return
	var lit_alpha := 1.0 if wanted.seen else 0.35 + 0.65 * absf(sin(_blink * 4.0))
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


func _label(text: String, font_size: int, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
