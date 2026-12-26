extends Node
## Works out what every model of the game comes to (core/recipe.gd) and writes it to a file for
## core/kept_shapes.gd to read. The game is exported with it (addons/at_export), so nobody has
## to call this by hand:
##   godot --headless --path . res://tools/make_shapes.tscn -- --out=<file>

const Main := preload("res://core/main.gd")
const MadeReady := preload("res://core/made_ready.gd")
const Recipe := preload("res://core/recipe.gd")
const KeptShapes := preload("res://core/kept_shapes.gd")


func _ready() -> void:
	var to := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			to = arg.trim_prefix("--out=")
	GameState.region_id = Main.DEFAULT_REGION
	var side := Content._side()
	var shapes := {}
	var models := MadeReady.models(GameState.region())
	for id in MadeReady.kinds(GameState.region()):
		_find_in(Content.vehicles[id], models)
	_find_in(Content.interiors, models)
	_find_in(Content.kinds("sites"), models)
	for model in models:
		var number := KeptShapes.number_of(model, side)
		if model.is_empty() or shapes.has(number):
			continue
		var recipe := Recipe.new(model, side)
		recipe.advance()
		shapes[number] = recipe.to_keep()
	KeptShapes.write(to, shapes)
	print("[shapes] %d models, %d bytes" % [shapes.size(), FileAccess.get_file_as_bytes(to).size()])
	get_tree().quit()


## Every model in a definition, however deep: the wheels a plane draws in, the chairs of a hall.
func _find_in(what: Variant, models: Array[Dictionary]) -> void:
	if what is Dictionary and what.get("parts") is Array:
		models.append(what)
	elif what is Dictionary or what is Array:
		for one: Variant in (what.values() if what is Dictionary else what):
			_find_in(one, models)
