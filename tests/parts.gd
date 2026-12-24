extends "res://tests/test_runner.gd"
## The checks in tests/parts/, one file for each part of the game, apart from the long run
## of test_runner.gd, which plays one world from start to end. A file has one function,
##   func run(t: Node) -> void
## and `t` gives it check(), frames() and world(). Run them all, or the ones you name:
##   godot --headless --path . res://tests/parts.tscn [-- --part=shapes,vehicles]

func _run() -> void:
	var wanted := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			wanted = arg.trim_prefix("--part=").split(",")
	var ran := 0
	for file in DirAccess.get_files_at("res://tests/parts"):
		var part := file.get_basename()
		if file.get_extension() != "gd" or not (wanted.is_empty() or wanted.has(part)):
			continue
		print("== %s ==" % part)
		await load("res://tests/parts/" + file).new().run(self)
		ran += 1
		await _leave_world()
	check(ran > 0 and ran >= wanted.size(), "every part asked for was run (%d)" % ran)
	check(_script_errors.count == 0, "no script raised an error (%d) %s" % [_script_errors.count, _script_errors.first])
	print("ALL PARTS PASSED" if _failures == 0 else "%d CHECKS FAILED" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)


## A world of this part's own, new each time it is asked for.
## `alive`: with what the street does by itself (see `hush`).
func world(alive := false) -> Node:
	await _leave_world()
	_main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(_main)
	hush(_main, not alive)
	await frames(5)
	return _main


func _leave_world() -> void:
	if _main:
		_main.queue_free()
		_main = null
		await frames(2)
