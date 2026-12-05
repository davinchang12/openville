extends CanvasLayer
## Minimal on-screen UI built in code: money, energy, inventory, interaction prompt,
## notifications and a help box.

var player: Node

var _money: Label
var _energy: ProgressBar
var _energy_label: Label
var _slots: Array[Label] = []
var _prompt: Label
var _toast: Label
var _help: Label
var _toast_time := 0.0


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Top-left: region, money, energy.
	var stats := _panel(root)
	stats.position = Vector2(16, 16)
	var stats_box := VBoxContainer.new()
	stats.add_child(stats_box)
	var region_label := _label(Content.display_name(GameState.region()), 15)
	region_label.modulate = Color(1, 1, 1, 0.7)
	stats_box.add_child(region_label)
	_money = _label("", 24)
	stats_box.add_child(_money)
	_energy_label = _label(Content.t("energy"), 14)
	stats_box.add_child(_energy_label)
	_energy = ProgressBar.new()
	_energy.custom_minimum_size = Vector2(200, 14)
	_energy.max_value = GameState.MAX_ENERGY
	_energy.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("f2c94c")
	fill.set_corner_radius_all(4)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.15)
	track.set_corner_radius_all(4)
	_energy.add_theme_stylebox_override("fill", fill)
	_energy.add_theme_stylebox_override("background", track)
	stats_box.add_child(_energy)

	# Bottom: inventory slots.
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.position.y -= 16
	bar.add_theme_constant_override("separation", 6)
	root.add_child(bar)
	for i in GameState.INVENTORY_SIZE:
		var slot := _panel(bar)
		slot.custom_minimum_size = Vector2(118, 0)
		var label := _label("", 14)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot.add_child(label)
		_slots.append(label)

	# Center-bottom: interaction prompt.
	_prompt = _label("", 20)
	_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.position.y -= 90
	_prompt.add_theme_constant_override("outline_size", 6)
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	root.add_child(_prompt)

	# Top-center: notifications.
	_toast = _label("", 20)
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.position.y += 24
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	root.add_child(_toast)

	# Top-right: controls.
	var help_panel := _panel(root)
	help_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	help_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	help_panel.position += Vector2(-16, 16)
	_help = _label(Content.t("help"), 13)
	help_panel.add_child(_help)

	GameState.changed.connect(_refresh)
	GameState.toast.connect(show_toast)
	_refresh()


func _process(delta: float) -> void:
	var text := ""
	if player:
		if player.vehicle:
			text = "[E] " + Content.t("get_off")
		elif player.focus:
			text = player.focus.get_prompt(player)
	_prompt.text = text
	if _toast_time > 0.0:
		_toast_time -= delta
		_toast.modulate.a = clampf(_toast_time, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_help"):
		_help.get_parent().visible = not _help.get_parent().visible


func show_toast(text: String) -> void:
	_toast.text = text
	_toast_time = 2.5
	_toast.modulate.a = 1.0


func _refresh() -> void:
	_money.text = GameState.format_money(GameState.money)
	_energy.value = GameState.energy
	for i in _slots.size():
		var name_text := Content.t("empty")
		if i < GameState.inventory.size():
			name_text = Content.display_name(Content.items.get(GameState.inventory[i], {}))
		_slots[i].text = "%d  %s" % [i + 1, name_text]
		_slots[i].get_parent().modulate = Color(1, 0.9, 0.5) if i == GameState.selected_slot else Color(1, 1, 1, 0.85)


func _panel(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.11, 0.72)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	return panel


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
