extends Control
## What a mission has on the screen besides subtitles: what to do now, as the step begins;
## the clock while there is a hurry; how far along something slow is; and a card when you
## have to choose, or when it is over. The card stops the game until it is answered: by
## click or tap, or by the keys and the gamepad you move and act with.

const Style := preload("res://core/ui_style.gd")

const CARD_WIDE := 620.0
const TASK_SECONDS := 6.0
const RESULT_SECONDS := 7.0
const MEDALS := {"gold": Color("ffcf4d"), "silver": Color("d6dde2"), "bronze": Color("d9925a")}

var missions: Node

var _dark: ColorRect
var _fade: ColorRect
var _panel: PanelContainer
var _box: VBoxContainer
var _task: PanelContainer
var _task_text: Label
var _clock: PanelContainer
var _clock_text: Label
var _bar: ProgressBar
var _buttons: Array[Button] = []
var _on := 0
var _picked := Callable()
var _task_left := 0.0
var _task_was := ""
var _result_left := 0.0
var _mouse_was := Input.MOUSE_MODE_VISIBLE


func setup(p_missions: Node) -> void:
	missions = p_missions
	name = "MissionCard"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade = _sheet(Color.BLACK)
	_dark = _sheet(Color(0.03, 0.05, 0.07, 0.55))

	_task = _pill(17)
	_task_text = _task.get_child(0)
	_task_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock = _pill(24)
	_clock_text = _clock.get_child(0)
	missions.world.hud.add_passing(_clock, 0, true)
	missions.world.hud.add_passing(_task, 1, true, false, true)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_theme_stylebox_override("fill", Style.panel(Style.WORK, 4))
	_bar.add_theme_stylebox_override("background", Style.panel(Color(0.04, 0.06, 0.08, 0.6), 4))
	_bar.visible = false
	add_child(_bar)
	missions.world.hud.add_fixed(_bar)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", Style.panel(Color(Style.INK, 0.96), 26, 24))
	_panel.visible = false
	add_child(_panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	_panel.add_child(_box)
	# Lines only know how high they are once they know how wide: the card follows them.
	_box.minimum_size_changed.connect(_place, CONNECT_DEFERRED)
	resized.connect(_place)


func _sheet(color: Color) -> ColorRect:
	var sheet := ColorRect.new()
	sheet.color = color
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.visible = false
	add_child(sheet)
	return sheet


func _pill(type: int) -> PanelContainer:
	var pill := PanelContainer.new()
	var look := Style.panel(Color(Style.INK, 0.8), 18, 9)
	look.content_margin_left = 18
	look.content_margin_right = 18
	pill.add_theme_stylebox_override("panel", look)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.visible = false
	pill.add_child(Style.label("", type, Style.TEXT, true))
	add_child(pill)
	return pill


func _place() -> void:
	var wide := minf(CARD_WIDE, size.x - 40.0)
	_panel.custom_minimum_size.x = wide
	_panel.reset_size()
	var high := size.y * 0.16 if _result_left > 0.0 else (size.y - _panel.size.y) * 0.5
	_panel.position = Vector2((size.x - wide) * 0.5, maxf(12.0, high))
	var hud: Node = missions.world.hud
	var type := 15 if hud.is_small() else 17
	hud._set_type(_task_text, "font_size", type)
	var line: float = hud.passing_width(minf(size.x * 0.46, 520.0) if size.x > size.y else size.x) - 36.0  # (its own edges)
	_task_text.text = hud.in_lines(_task_was, _task_text.get_theme_font("font"), type, line)
	_task.reset_size()
	_clock.reset_size()
	_bar.size = Vector2(170, 8)
	_bar.position = hud.low_middle(170.0, 0.62)
	hud._settle()


# --- While it goes on -------------------------------------------------------------------

func _process(delta: float) -> void:
	if asking():
		get_tree().paused = true  # (a menu that was over it has let the game go on)
	if _fade.visible:
		_fade.color.a -= delta / 1.1
		_fade.visible = _fade.color.a > 0.0
	if _result_left > 0.0:
		_result_left -= delta
		if _result_left <= 0.0:
			_close()
	var run: Node = missions.run if missions.run else missions.guest
	var task: String = run.task if run else ""
	if task != _task_was:
		_task_was = task
		_task_left = TASK_SECONDS
		_task.visible = task != ""
		_place()
	if not missions.world.hud.waiting(_task):
		_task_left -= delta
	if _task.visible and _task_left <= 0.0:
		_task.visible = false
		_place()
	var left: float = run.time_left if run else -1.0
	if _clock.visible != (left >= 0.0):
		_clock.visible = left >= 0.0
		_place()
	if _clock.visible:
		_clock_text.text = "%d:%02d" % [int(ceilf(left)) / 60, int(ceilf(left)) % 60]
		_clock_text.add_theme_color_override("font_color", Style.LOSS if left < 10.0 else Style.TEXT)
	var share: float = run.share() if run else -1.0
	for other: String in ["robbery", "cash_van"]:
		if share < 0.0 and missions.world.systems.has(other):
			share = missions.world.systems[other].share()
	_bar.visible = share > 0.0 and share < 1.0
	_bar.value = maxf(share, 0.0)
	if _bar.visible:
		_bar.position = missions.world.hud.low_middle(_bar.size.x, 0.62)
	_bar.modulate = Color(1.0, 0.45, 0.4) if missions.run and missions.run.worried() else Color.WHITE


## Says again what there is to do (Tab, like the money and the time).
func remind() -> void:
	_task_left = TASK_SECONDS
	_task.visible = _task_was != ""
	_place()


## The screen dark, and light again: some hours later.
func blink() -> void:
	_fade.color.a = 1.4
	_fade.visible = true


# --- The card ---------------------------------------------------------------------------

func asking() -> bool:
	return _picked.is_valid()


## options: [{"text": {en, id}, "detail": {en, id}}, ...]. picked: called with which.
func ask(question: String, options: Array, picked: Callable) -> void:
	_open(question, "", options)
	_picked = picked
	_dark.visible = true
	_mouse_was = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true


func _open(title: String, line: String, options: Array, medal := "") -> void:
	for old in _box.get_children():
		_box.remove_child(old)
		old.queue_free()
	_buttons.clear()
	_result_left = 0.0
	var head := Style.label(title, 24, Style.TEXT, true)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(head)
	if medal != "":
		_box.add_child(_medal(medal))
	if line != "":
		var said := Style.label(line, 16, Style.MUTED)
		said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_box.add_child(said)
	for k in options.size():
		_box.add_child(_option(options[k], k))
	_panel.visible = true
	_on = 0
	_light()
	_place()


func _option(option: Dictionary, k: int) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 50
	Style.faces(button, Style.CARD, 18)
	var words := VBoxContainer.new()
	words.set_anchors_preset(Control.PRESET_FULL_RECT)
	words.offset_left = 18
	words.offset_right = -18
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", 0)
	button.add_child(words)
	words.add_child(Style.label(Content.words(option["text"]), 18, Style.TEXT, true))
	if option.has("detail"):
		var more := Style.label(Content.words(option["detail"]), 14, Style.MUTED)
		more.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(more)
	# (A button does not grow with what is laid over it.)
	words.minimum_size_changed.connect(func() -> void:
		button.custom_minimum_size.y = maxf(50.0, words.get_combined_minimum_size().y + 20.0))
	button.pressed.connect(pick.bind(k))
	_buttons.append(button)
	return button


func _medal(kind: String) -> Control:
	var row := Control.new()
	row.custom_minimum_size.y = 46
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.draw.connect(func() -> void:
		var at := Vector2(24, 24)
		var color: Color = MEDALS[kind]
		row.draw_colored_polygon(PackedVector2Array([Vector2(12, 0), Vector2(22, 0), Vector2(27, 16), Vector2(18, 16)]), Style.LOSS)
		row.draw_colored_polygon(PackedVector2Array([Vector2(36, 0), Vector2(26, 0), Vector2(21, 16), Vector2(30, 16)]), Style.MARK)
		row.draw_circle(at + Vector2(0, 6), 15.0, color.darkened(0.25), true, -1.0, true)
		row.draw_circle(at + Vector2(0, 6), 12.0, color, true, -1.0, true)
		row.draw_string(Style.font(true), Vector2(52, 37), Content.t("medal_" + kind), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, color))
	return row


## Which of the answers the keys are on.
func _light() -> void:
	for k in _buttons.size():
		Style.faces(_buttons[k], Style.CARD_LIT if k == _on else Style.CARD, 18)
		if k == _on:
			var lit := Style.panel(Style.CARD_LIT, 18)
			lit.border_color = Style.WORK
			lit.set_border_width_all(2)
			_buttons[k].add_theme_stylebox_override("normal", lit)


func pick(k: int) -> void:
	if not asking() or k < 0 or k >= _buttons.size():
		return
	var answer := _picked
	_close()
	Audio.play_ui("sounds/tap.wav", -10.0)
	answer.call(k)


func _close() -> void:
	if asking():
		_picked = Callable()
		get_tree().paused = false
		Input.mouse_mode = _mouse_was
	_panel.visible = false
	_dark.visible = false
	_result_left = 0.0


## Whatever it asked for a run that is over.
func put_away(_run: Node) -> void:
	if asking():
		_close()


## It is done: what it earned, for a few seconds and in nobody's way.
func done(title: String, line: String, medal: String) -> void:
	_open(title, line, [], medal)
	_result_left = RESULT_SECONDS
	_place()
	Audio.play_ui("sounds/mission_done.wav", -6.0)


func _input(event: InputEvent) -> void:
	if missions.world.systems["menu"].is_open():
		return
	if not asking():
		if event.is_action_pressed("show_status"):
			remind()
		return
	var step := 0
	if event is InputEventScreenTouch:
		if event.pressed:
			for k in _buttons.size():
				if _buttons[k].get_global_rect().has_point(event.position):
					pick(k)
					break
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse:
		return  # (the buttons see to a mouse)
	if event.is_action_pressed("move_back") or event.is_action_pressed("move_right") or event.is_action_pressed("ui_down"):
		step = 1
	elif event.is_action_pressed("move_forward") or event.is_action_pressed("move_left") or event.is_action_pressed("ui_up"):
		step = -1
	elif event.is_action_pressed("interact") or event.is_action_pressed("jump") or event.is_action_pressed("ui_accept"):
		pick(_on)
	if step != 0:
		_on = wrapi(_on + step, 0, _buttons.size())
		_light()
	get_viewport().set_input_as_handled()
