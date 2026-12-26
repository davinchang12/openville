extends SceneTree
## Writes down where everyone on foot is and what they are doing, four times a second,
## through 140 seconds in which things happen to them: officers on the beat touched and
## punched, a punch (and the people who saw it), a touch and a blow from something on
## wheels, a fighter hit, someone knocked out, three stars in town until the arrest,
## three stars across town (officers hit and run into while they chase), three stars
## kept up by the road out of town, and the chase called off with officers out there.
## Each line: their role, what they are doing, where, facing, health, awake, which way
## round which block and to which corner, crossing, pose, thinking.
## Nothing in it depends on the clock, so one build writes the same file every time, and
## two builds that write the same file had the same people do the same things: the way
## to show that a change to how people are built changed nothing about what they do.
## (What it cannot show: anything it does not do to them.)
##
##   godot --headless --fixed-fps 60 --path . -s tests/people_trace.gd -- --out=/tmp/a.txt
##
## Run it on main and on the branch and compare the two files. It uses only what a
## person has had since people became one script (`role`, `state`, `health`,
## `take_hit`, `struck`), so it runs on both. Things are done to the people of the
## street: nothing is done to someone with a place of their own (a clerk), who is
## written down all the same, so a build that adds such people writes main's file
## with their lines added (`grep -v "^clerk "` and compare; and look that those
## lines say "stand" throughout).

const Screen := preload("res://core/screen.gd")
const STEPS := 8400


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
	Screen.by_the_clock = false
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var game: Node = root.get_node("GameState")  # (an autoload: not a name a script run with -s can use)
	var player: Node3D = main.player
	player.set_physics_process(false)
	player.set_process(false)
	var here := Vector3(60, 1, 60)
	var across := Vector3(150, 1, 10)
	player.global_position = here
	var up_the_road := here
	if main.world_gen and main.world_gen.roads:
		up_the_road = main.world_gen.roads.edges[0]["points"][12] + Vector3(9, 1, 0)
	var wanted: Node = main.wanted
	var held := Vector3.INF  # where you are kept, wanted and seen, whatever the police do
	for step in STEPS:
		await physics_frame
		var what := ""
		match step:
			300:
				_each(_nearest(player, 0, true), func(one: Node3D) -> void: one.struck(Vector3(0, 0, 2.5), player))
				_each(_nearest(player, 1, true), func(one: Node3D) -> void: one.take_hit(10.0, _nearest(player, 0, false)))
				_each(_nearest(player, 2, true), func(one: Node3D) -> void: one.take_hit(10.0, player))
				what = "officers on the beat: one touched by something on wheels, one punched by a passer-by, one by you"
			600:
				var one: Node3D = _nearest(player, 0, false)
				one.take_hit(34.0, player)
				game.crime.emit("assault", one.global_position, player)
				wanted.clear()  # (this part is about who saw it, not about the police)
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
				_wanted_at(wanted, player.global_position)
				what = "three stars in town, until the arrest"
			3000:
				player.global_position = across
				_wanted_at(wanted, across)
				what = "three stars across town"
			3060:
				_each(_nearest(player, 0, true), func(one: Node3D) -> void: one.take_hit(10.0, player))
				what = "an officer on the chase hit"
			3120:
				_each(_nearest(player, 0, true), func(one: Node3D) -> void: one.struck(Vector3(0, 0, 14), player))
				_each(_nearest(player, 1, true), func(one: Node3D) -> void: one.take_hit(500.0, player))
				what = "an officer run into, another knocked out"
			4200:
				held = up_the_road
				if main.terrain:
					main.terrain.build_near_now(up_the_road)
				what = "three stars by the road out of town, kept up for 40 s"
			6600:
				held = Vector3.INF
				wanted.clear()
				what = "the chase called off, officers out of town"
		if held != Vector3.INF:
			player.global_position = held
			if wanted.stars == 0:
				wanted._set_stars(3)
			wanted.unseen_time = 0.0
			wanted.last_seen = held
		if what != "":
			out.store_line("== step %d: %s" % [step, what])
		if step % 15 == 0:
			out.store_line("-- %d stars %d health %s player %s" % [step, wanted.stars, var_to_str(game.health), var_to_str(player.global_position)])
			for one in get_nodes_in_group("npc"):
				out.store_line("%s %s %s %s %s %s %d %d %s %s %s %s" % [one.role, one.state, var_to_str(one.global_position),
						var_to_str(one.rotation.y), var_to_str(one.health), one.visible, one.direction, one._index, one.block, one.is_crossing(), one._body.pose, one.is_processing()])
	out.close()
	quit()


## Three stars, and the police know where: `_set_stars` alone leaves how long you have
## been out of sight as it was, and the stars would be gone again at once.
func _wanted_at(wanted: Node, where: Vector3) -> void:
	wanted._set_stars(3)
	wanted.unseen_time = 0.0
	wanted.last_seen = where


## The k-th nearest to someone of those on their feet: officers, or everyone else.
func _nearest(to: Node3D, k: int, officers: bool) -> Node3D:
	var people: Array = get_nodes_in_group("npc").filter(func(one: Node) -> bool:
		return one.is_in_group("police") == officers and one.state != "down" and one.state != "thrown" and not (one.has_method("posted") and one.posted()))
	people.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(to.global_position) < b.global_position.distance_squared_to(to.global_position))
	return people[mini(k, people.size() - 1)] if not people.is_empty() else null


## (A region may have no officers at all.)
func _each(one: Node3D, what: Callable) -> void:
	if one:
		what.call(one)
