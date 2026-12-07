extends SceneTree
## Writes down where everyone on foot is and what they are doing, four times a second,
## through two minutes in which things happen to them: a punch (and the people who saw
## it), a touch and a blow from something on wheels, a fighter hit, someone knocked
## out, three stars in town (officers hit and run into while they chase), three stars
## out of town by the road, and the chase called off.
## Nothing in it depends on the clock, so one build writes the same file every time, and
## two builds that write the same file had the same people do the same things: the way
## to show that a change to how people are built changed nothing about what they do.
## (What it cannot show: anything it does not do to them.)
##
##   godot --headless --fixed-fps 60 --path . -s tests/people_trace.gd -- --out=/tmp/a.txt
##
## Run it on main and on the branch and compare the two files. It uses only what a
## person has always had (`state`, `health`, `take_hit`, `struck`), so it runs on both.

const STEPS := 7200


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			path = arg.trim_prefix("--out=")
	# (With --fixed-fps 60 every frame is told it took a sixtieth of a second.)
	var fixed := true
	for i in 3:
		await process_frame
		fixed = fixed and is_equal_approx(root.get_process_delta_time(), 1.0 / 60.0)
	var out := FileAccess.open(path, FileAccess.WRITE) if fixed else null
	if out == null:
		printerr("people_trace: run with --fixed-fps 60, and give a file to write with -- --out=<file>")
		quit(1)
		return
	seed(20261207)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var game: Node = root.get_node("GameState")  # (an autoload: not a name a script run with -s can use)
	var player: Node3D = main.player
	player.set_physics_process(false)
	player.set_process(false)
	var here := Vector3(60, 1, 60)
	player.global_position = here
	var up_the_road := here
	if main.world_gen and main.world_gen.roads:
		up_the_road = main.world_gen.roads.edges[0]["points"][12] + Vector3(9, 1, 0)
	for step in STEPS:
		await physics_frame
		var what := ""
		match step:
			600:
				var one: Node3D = _nearest(player, 0, false)
				one.take_hit(34.0, player)
				game.crime.emit("assault", one.global_position, player)
				what = "a punch, seen"
			900:
				_nearest(player, 0, false).struck(Vector3(0, 0, 14), player)
				_nearest(player, 1, false).struck(Vector3(0, 0, 2.5), player)
				what = "a blow and a touch from something on wheels"
			1200:
				var one: Node3D = _nearest(player, 2, false)
				one.fighter = true
				one.take_hit(10.0, player)
				what = "a fighter hit"
			1500:
				_nearest(player, 3, false).take_hit(500.0, player)
				what = "knocked out"
			2400:
				main.wanted._set_stars(3)
				what = "three stars in town"
			3000:
				_each(_nearest(player, 0, true), func(one: Node3D) -> void: one.take_hit(10.0, player))
				what = "an officer hit"
			3300:
				_each(_nearest(player, 0, true), func(one: Node3D) -> void: one.struck(Vector3(0, 0, 14), player))
				_each(_nearest(player, 1, true), func(one: Node3D) -> void: one.take_hit(500.0, player))
				what = "an officer run into, another knocked out"
			4200:
				player.global_position = up_the_road
				if main.terrain:
					main.terrain.build_near_now(up_the_road)
				main.wanted._set_stars(3)
				what = "three stars by the road out of town"
			6000:
				main.wanted.clear()
				what = "the chase called off"
		if what != "":
			out.store_line("== step %d: %s" % [step, what])
		if step % 15 == 0:
			out.store_line("-- %d stars %d health %s" % [step, main.wanted.stars, var_to_str(game.health)])
			for one in get_nodes_in_group("npc"):
				out.store_line("%s %s %s %s %s %s" % ["officer" if one.is_in_group("police") else "pedestrian", one.state, var_to_str(one.global_position),
						var_to_str(one.rotation.y), var_to_str(one.health), one.visible])
	out.close()
	quit()


## The k-th nearest to someone of those on their feet: officers, or everyone else.
func _nearest(to: Node3D, k: int, officers: bool) -> Node3D:
	var people: Array = get_nodes_in_group("npc").filter(func(one: Node) -> bool:
		return one.is_in_group("police") == officers and one.state != "down" and one.state != "thrown")
	people.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(to.global_position) < b.global_position.distance_squared_to(to.global_position))
	return people[mini(k, people.size() - 1)] if not people.is_empty() else null


## (A region may have no officers at all.)
func _each(one: Node3D, what: Callable) -> void:
	if one:
		what.call(one)
