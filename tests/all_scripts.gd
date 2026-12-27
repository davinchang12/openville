extends Node
## Loads every script there is, each with nothing said of it before.


func _ready() -> void:
	var began := Time.get_ticks_usec()
	var bad := 0
	var count := 0
	for folder: String in ["res://core", "res://tests/parts", "res://tests"]:
		for file in ResourceLoader.list_directory(folder):
			if not file.ends_with(".gd"):
				continue
			var script := load(folder.path_join(file)) as GDScript
			count += 1
			if script == null or not script.can_instantiate() and not script.is_abstract():
				bad += 1
				print("BAD ", folder, "/", file)
	print("ALL SCRIPTS: %d, %d of them bad, %.0f ms" % [count, bad, (Time.get_ticks_usec() - began) / 1000.0])
	get_tree().quit(1 if bad else 0)
