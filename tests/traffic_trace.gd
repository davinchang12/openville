extends SceneTree
## Writes down where every traffic car is, twice a second, while the player is stood in a
## fixed list of places: the city, beside a road in the country, by a gate (cars drive in
## and out through it), by a town, up the road from a gate, and then in three places
## across the city with three stars.
## Nothing in it depends on the clock, so one build writes the same file every time, and
## two builds that write the same file drove their cars the same: the way to show that a
## change to how traffic is built changed nothing. (What it cannot show: anything about a
## place it never stands near, such as the other towns, or about what does not move, such
## as the signal poles.)
##
##   godot --headless --fixed-fps 60 --path . -s tests/traffic_trace.gd -- --out=/tmp/a.txt
##
## Run it on main and on the branch and compare the two files. Without --fixed-fps the
## traffic lights run on the real clock and no two runs agree. For a region with no
## country around it (add --region=jakarta after the --) the player stays in the city.

const Screen := preload("res://core/screen.gd")
const STEPS := 18500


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
		printerr("traffic_trace: run with --fixed-fps 60, and give a file to write with -- --out=<file>")
		quit(1)
		return
	seed(20261207)
	Screen.by_the_clock = false
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var player: Node3D = main.player
	player.set_physics_process(false)
	player.set_process(false)
	# In the city, wanted, and then across it (so some patrol car has to turn back).
	var stands := {13500: Vector3(60, 1, 60), 15500: Vector3(150, 1, 10), 17000: Vector3(10, 1, 150)}
	if main.world_gen and main.world_gen.roads:
		var net: RefCounted = main.world_gen.roads
		var town_road: PackedVector3Array = net.edges[3]["points"]
		stands[3000] = net.edges[1]["points"][40] + Vector3(9, 1, 0)  # beside a road in the country
		stands[6000] = net.edges[0]["points"][12] + Vector3(9, 1, 0)  # by a gate: cars come and go through it
		stands[8000] = town_road[town_road.size() - 20] + Vector3(9, 1, 0)  # by a town
		stands[11000] = net.edges[0]["points"][30] + Vector3(9, 1, 0)  # up the road from a gate, out of sight of it
	var wanted_from := 13500
	for step in STEPS:
		await physics_frame
		if stands.has(step):
			player.global_position = stands[step]
			if main.terrain:
				main.terrain.build_near_now(stands[step])
			out.store_line("== step %d: player to %s" % [step, var_to_str(stands[step])])
		if step >= wanted_from and stands.has(step):
			main.wanted._set_stars(3)
		if step % 30 == 0:
			out.store_line("-- %d city rng %d road rng %d" % [step, main.traffic.rng.state, main.highway.rng.state if main.highway else 0])
			for group in ["traffic", "highway_traffic"]:
				for car in get_nodes_in_group(group):
					out.store_line("%s %s %s %s %s %d" % [group, car.vehicle_id, var_to_str(car.global_position), var_to_str(car.rotation), var_to_str(car.speed), car._waypoints.size()])
	out.close()
	quit()
