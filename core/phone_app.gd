extends Control
## One app on the phone (core/phone.gd): a title, the way back, and a list that scrolls.
## What is on the list is each app's own (`fill`); it is written again whenever something
## it shows has changed (`refresh`), and only while it is the one on the screen.

const Icons := preload("res://core/map_icons.gd")
const Style := preload("res://core/ui_style.gd")

var phone: Control
var world: Node
## Its name, as a key in the strings.
var title := ""

var _list: VBoxContainer
var _stale := false
var _listening := false


func setup(p_phone: Control, p_title: String) -> void:
	phone = p_phone
	world = phone.world
	title = p_title


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ground: Control = phone._layer(self)
	ground.draw.connect(func() -> void: ground.draw_rect(Rect2(Vector2.ZERO, ground.size), Style.INK))
	var back: Button = phone._round_button(&"back", go_back)
	back.position = Vector2(phone.EDGE - 2, phone.STATUS_HEIGHT + 4)
	add_child(back)
	var head := Style.label("", 22, Style.TEXT, true)
	Content.write(head, title)
	head.position = Vector2(phone.EDGE + 50, phone.STATUS_HEIGHT + 9)
	add_child(head)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.follow_focus = true
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = phone.EDGE - 2
	scroll.offset_right = -phone.EDGE + 2
	scroll.offset_top = phone.STATUS_HEIGHT + 56
	scroll.offset_bottom = -20
	add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)


## What it hears of changes from: asked the first time it is opened, when everything there
## is stands.
func listen() -> void:
	pass


## Puts on the list what there is now.
func fill() -> void:
	pass


## Back out of it, or out of a page of it.
func go_back() -> void:
	phone._show("home")


## Come to the screen.
func opened() -> void:
	if not _listening:
		_listening = true
		listen()
	refresh()


## Once a frame at most, however much has changed.
func refresh() -> void:
	if not _stale and is_visible_in_tree():
		_stale = true
		_write.call_deferred()


func _write() -> void:
	_stale = false
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	fill()
	phone._focus_first.call_deferred()


func system(system_name: String) -> Node:
	return world.systems.get(system_name)


# --- What a list is made of -------------------------------------------------------------

func note(text: String) -> void:
	_list.add_child(Style.label(text, 13, Style.MUTED))


func words(text: String, color := Style.TEXT, type := 14) -> Label:
	var made := Style.label(text, type, color)
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(made)
	return made


## A line of the list, all of it a button: a sign, a name, something about it, and a word
## or a number at its right end.
func row(sign_name: StringName, name_: String, about: String, right := "", tint := Style.MONEY, action := Callable(), color := Style.CARD) -> Button:
	var card := Button.new()
	card.custom_minimum_size.y = 64
	card.focus_mode = Control.FOCUS_NONE
	card.disabled = not action.is_valid()
	Style.faces(card, color, 18)
	card.add_theme_stylebox_override("disabled", Style.panel(color, 18))
	if sign_name != &"":
		card.draw.connect(func() -> void: Icons.draw(card, sign_name, Vector2(27, 32), 1.25))
	if right != "":
		var end := Style.label(right, 16, tint, true)
		end.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
		end.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		end.grow_vertical = Control.GROW_DIRECTION_BOTH
		end.offset_right = -14
		card.add_child(end)
	var room := -14.0 - (Style.font(true).get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 10.0 if right != "" else 0.0)
	for line: Array in [[name_, 11.0, 16, Style.TEXT, true], [about, 34.0, 13, Style.MUTED, false]]:
		var label := Style.label(line[0], line[2], line[3], line[4])
		label.set_anchors_preset(Control.PRESET_TOP_WIDE)
		label.offset_left = 52 if sign_name != &"" else 16
		label.offset_right = room
		label.offset_top = line[1]
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		card.add_child(label)
	if action.is_valid():
		card.pressed.connect(action)
	_list.add_child(card)
	return card


## Buttons side by side: [[text, what it does, whether it is the one to press], ...].
func pills(what: Array) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	for one: Array in what:
		var first: bool = one.size() > 2 and one[2]
		line.add_child(phone._pill(one[0], Style.WORK if first else Color("34424c"), Color("2b2415") if first else Style.TEXT, one[1]))
	_list.add_child(line)


## Marks a place and shows the way to it on the phone's map.
func show_way(to: Vector3) -> void:
	if to != Vector3.INF:
		world.route.mark(to)
	phone._show("map")
	phone.map.show_way()
