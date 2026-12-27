extends "res://tests/test_runner.gd"
## The checks in tests/parts/, one file for each part of the game, apart from the long run
## of test_runner.gd, which plays one world from start to end. A file has one function,
##   func run(t: Node) -> void
## and `t` gives it check(), frames() and world(). Run them all, or the ones you name:
##   godot --headless --path . res://tests/parts.tscn [-- --part=shapes,vehicles]
## or a share of them, so that CI has several machines at it: --share=2/4. What failed by lot is
## played again with the number the run printed at its start: --part=games --seed=1234.

## Those that take long (s, on a machine of CI's), so that no share gets all of them. The others
## take about OTHERS. Rough will do: with a new one a share is only a little longer.
const LONG := {"games": 350, "pastimes": 320, "street_life": 230, "air": 215, "sea": 215, "passenger": 170, "with_city": 170, "story": 140,
		"police": 135, "wild": 130, "camera": 115, "weather": 105, "city": 110, "events": 105, "chase": 100, "trees": 100, "cars": 90, "guns": 85, "arms": 85, "leads": 80, "missions": 70, "falls_wild": 60, "going_down": 90, "air_races": 120}
const OTHERS := 20

func _run() -> void:
	var wanted := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			wanted = arg.trim_prefix("--part=").split(",")
		elif arg.begins_with("--share="):
			var share := arg.trim_prefix("--share=").split("/")
			wanted = _share(int(share[0]) - 1, int(share[1]))
	var ran := 0
	for file in ResourceLoader.list_directory("res://tests/parts"):
		var part := file.get_basename()
		if file.get_extension() != "gd" or not (wanted.is_empty() or wanted.has(part)):
			continue
		print("== %s ==" % part)
		small_bayport()  # (a part may have asked for the whole one)
		seed(_seed)  # (each draws as it does when it runs alone)
		await load("res://tests/parts/" + file).new().run(self)
		ran += 1
		await _leave_world()
	check(ran > 0 and ran >= wanted.size(), "every part asked for was run (%d)" % ran)
	check(_script_errors.count == 0, "no script raised an error (%d) %s" % [_script_errors.count, _script_errors.first])
	print("ALL PARTS PASSED" if _failures == 0 else "%d CHECKS FAILED" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)


## The longest first, each to whichever share has least so far.
func _share(which: int, of: int) -> PackedStringArray:
	var all := Array(ResourceLoader.list_directory("res://tests/parts")).filter(func(f: String) -> bool: return f.get_extension() == "gd").map(func(f: String) -> String: return f.get_basename())
	all.sort_custom(func(a: String, b: String) -> bool:
		return a < b if LONG.get(a, OTHERS) == LONG.get(b, OTHERS) else LONG.get(a, OTHERS) > LONG.get(b, OTHERS))
	var mine := PackedStringArray()
	var seconds := PackedInt32Array()
	seconds.resize(of)
	for part: String in all:
		var least := 0
		for i in of:
			if seconds[i] < seconds[least]:
				least = i
		if least == which:
			mine.append(part)
		seconds[least] += int(LONG.get(part, OTHERS))
	return mine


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
