extends Control
## Has the letters of what is said over the game drawn before they are needed.
##
## A letter is drawn from its outlines the first time it is shown in a size, and once more
## for each edge and shadow round it, and kept from then on. The first line somebody speaks,
## and the name of a district, are many of them at once in the middle of play.

const Screen := preload("res://core/screen.gd")

## Of what is no subtitle and smaller than this, there is little at a time.
const BIG := 21
## Up to so big a letter is kept in this many places between two pixels.
const PLACES := {16: 4, 20: 2}
## The share of a picture's time for it: in play, and under a menu.
const IN_PLAY := 0.03
const IN_MENU := 0.15
const FIRST := 33
const LAST := 126

var _todo: Array[Array] = []  # [font, size, width of the edge (0: the letter itself), next letter]
var _world: Node


## `world`: whose words these are.
func setup(world: Node) -> void:
	_world = world
	name = "LettersReady"
	mouse_filter = MOUSE_FILTER_IGNORE
	_find()
	# (In another window each is another size.)
	get_viewport().size_changed.connect(_find, CONNECT_DEFERRED)


func _find() -> void:
	_todo.clear()
	set_process(true)
	for one: Control in _world.find_children("*", "Label", true, false):
		if one.get_theme_font_size("font_size") >= BIG:
			_add(one, one.get_theme_font("font"), one.get_theme_font_size("font_size"))
	for one: Control in _world.hud.find_children("*", "RichTextLabel", true, false):
		for face: String in ["bold", "normal"]:
			_add(one, one.get_theme_font(face + "_font"), one.get_theme_font_size(face + "_font_size"))
	# (The last are the first to be drawn: subtitles, and of those the words.)


func _add(one: Control, font: Font, type: int) -> void:
	var edges := [0, one.get_theme_constant("outline_size")]
	if one.get_theme_color("font_shadow_color").a > 0.0:
		edges.append(one.get_theme_constant("shadow_outline_size"))
	for edge: int in edges:
		var what := [font, type, edge, FIRST]
		if not _todo.has(what):
			_todo.append(what)


func _process(_delta: float) -> void:
	if _todo.is_empty():
		set_process(false)
	queue_redraw()


## The next ones, for one picture.
func _draw() -> void:
	if _todo.is_empty():
		return
	var share := IN_MENU if _world.systems["menu"].is_open() else IN_PLAY
	var until := Time.get_ticks_usec() + int(Screen.between * 1e6 * share)
	while not _todo.is_empty() and Time.get_ticks_usec() < until:
		var what: Array = _todo[-1]
		var letter := char(what[3])
		var places: int = PLACES[16] if what[1] <= 16 else PLACES[20] if what[1] <= 20 else 1
		for k in places:
			var at := Vector2(-200.0 + float(k) / places, -200.0)
			if what[2] > 0:
				draw_char_outline(what[0], at, letter, what[1], what[2])
			else:
				draw_char(what[0], at, letter, what[1])
		what[3] += 1
		if what[3] > LAST:
			_todo.pop_back()
