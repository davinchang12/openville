extends Node
## Works out what every model of the game comes to (core/recipe.gd), and what of the world is the same
## each time (core/worked_out.gd), and writes it to a file for core/kept_shapes.gd to read. The game is exported with it (addons/at_export), so nobody has
## to call this by hand:
##   godot --headless --path . res://tools/make_shapes.tscn -- --out=<file>

const Main := preload("res://core/main.gd")
const MadeReady := preload("res://core/made_ready.gd")
const Recipe := preload("res://core/recipe.gd")
const KeptShapes := preload("res://core/kept_shapes.gd")
const WorkedOut := preload("res://core/worked_out.gd")


func _ready() -> void:
	_run.call_deferred()  # (the world cannot be put up while this is)


func _run() -> void:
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
	var models_made := shapes.size()
	if not _world_into(shapes):
		get_tree().quit(1)
		return
	KeptShapes.write(to, shapes)
	print("[shapes] %d models and %d parts of the world, %d bytes" % [models_made, shapes.size() - models_made, FileAccess.get_file_as_bytes(to).size()])
	get_tree().quit()


## The game is started once, and what it works out for good is kept. False: some of it was not asked for.
func _world_into(shapes: Dictionary) -> bool:
	WorkedOut.is_exported = true
	add_child(load("res://scenes/main.tscn").instantiate())
	WorkedOut.is_exported = false
	for name in WorkedOut.ALL:
		if not WorkedOut.missed.has(name):
			push_error("Nobody asked for '%s' (core/worked_out.gd)" % name)
			return false
	shapes.merge(WorkedOut.made)
	return true


## Every model in a definition, however deep: the wheels a plane draws in, the chairs of a hall.
func _find_in(what: Variant, models: Array[Dictionary]) -> void:
	if what is Dictionary and what.get("parts") is Array:
		models.append(what)
	elif what is Dictionary or what is Array:
		for one: Variant in (what.values() if what is Dictionary else what):
			_find_in(one, models)
