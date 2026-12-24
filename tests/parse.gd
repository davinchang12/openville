extends Node
## Loads every script this branch touches, so that all of them say what is wrong with them.
func _ready() -> void:
	var bad := 0
	for path in FileAccess.get_file_as_string("res://scout.files").split("\n", false):
		var script: Variant = load("res://" + path)
		if script == null or not script.can_instantiate():
			bad += 1
			print("BAD ", path)
	print("PARSED, bad: ", bad)
	get_tree().quit(1 if bad else 0)
