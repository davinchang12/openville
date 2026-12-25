extends "res://tests/test_runner.gd"
## The checks in tests/parts/, one file for each part of the game, apart from the long run
## of test_runner.gd, which plays one world from start to end. A file has one function,
##   func run(t: Node) -> void
## and `t` gives it check(), frames() and world(). Run them all, or the ones you name:
##   godot --headless --path . res://tests/parts.tscn [-- --part=shapes,vehicles]
## or a share of them, so that CI has several machines at it: --share=2/4.

## The parts that take minutes, dealt out first and one to a machine, so that a new file
## early in the alphabet cannot land two of them on the same one.
const LONG: PackedStringArray = [
	"games", "street_life", "pastimes", "sea", "air", "with_city", "passenger",
	"leads", "guns", "arms", "police", "wild", "story", "camera",
]


func _run() -> void:
	var wanted := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			wanted = arg.trim_prefix("--part=").split(",")
		elif arg.begins_with("--share="):
			var share := arg.trim_prefix("--share=").split("/")
			var all := LONG.duplicate()
			for file in DirAccess.get_files_at("res://tests/parts"):
				if file.get_extension() == "gd" and not all.has(file.get_basename()):
					all.append(file.get_basename())
			for i in range(int(share[0]) - 1, all.size(), int(share[1])):
				wanted.append(all[i])
	var ran := 0
	for file in DirAccess.get_files_at("res://tests/parts"):
		var part := file.get_basename()
		if file.get_extension() != "gd" or not (wanted.is_empty() or wanted.has(part)):
			continue
		print("== %s ==" % part)
		small_bayport()  # (a part may have asked for the whole one)
		await load("res://tests/parts/" + file).new().run(self)
		ran += 1
		await _leave_world()
	check(ran > 0 and ran >= wanted.size(), "every part asked for was run (%d)" % ran)
	check(_script_errors.count == 0, "no script raised an error (%d) %s" % [_script_errors.count, _script_errors.first])
	print("ALL PARTS PASSED" if _failures == 0 else "%d CHECKS FAILED" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)


## A world of this part's own, new each time it is asked for, under a clear sky (who wants
## another says so: what a date has is no part of any other check).
## `alive`: with what the street does by itself (see `hush`).
func world(alive := false) -> Node:
	await _leave_world()
	get_tree().root.size = Vector2i(1280, 720)  # (without a screen it starts at 64 x 64)
	_main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(_main)
	hush(_main, not alive)
	_main.weather.at_once("clear")
	await frames(5)
	return _main


## Long waits need not go by the clock: on, the game runs as fast as the machine manages
## (up to ten times). A physics step is still 1/60 s of play, and no frame has more than
## three of them.
func quickly(on := true) -> void:
	Engine.time_scale = 10.0 if on else 1.0
	Engine.physics_ticks_per_second = 600 if on else 60
	Engine.max_physics_steps_per_frame = 3 if on else 8


func _leave_world() -> void:
	quickly(false)
	if _main:
		_main.queue_free()
		_main = null
		await frames(2)
