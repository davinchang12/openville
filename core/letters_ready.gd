extends Control
## Has the big letters of what is said over the game drawn before they are needed.
##
## A letter is drawn from its outlines the first time it is shown in a size, and once more
## for each edge and shadow round it, and kept from then on. The name of a district or of who
## you are now is many of them at once, in a size nothing else has, in the middle of play.

const Screen := preload("res://core/screen.gd")

## Smaller ones than this take little, and are kept in several places between two pixels.
const BIG := 21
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
	for one: Label in _world.find_children("*", "Label", true, false):
		var type := one.get_theme_font_size("font_size")
		if type < BIG:
			continue
		var edges := [0, one.get_theme_constant("outline_size")]
		if one.get_theme_color("font_shadow_color").a > 0.0:
			edges.append(one.get_theme_constant("shadow_outline_size"))
		for edge: int in edges:
			var what := [one.get_theme_font("font"), type, edge, FIRST]
			if not _todo.has(what):
				_todo.append(what)
	_todo.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])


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
		if what[2] > 0:
			draw_char_outline(what[0], Vector2(-200, -200), letter, what[1], what[2])
		else:
			draw_char(what[0], Vector2(-200, -200), letter, what[1])
		what[3] += 1
		if what[3] > LAST:
			_todo.pop_back()
