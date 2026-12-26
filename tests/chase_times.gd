extends SceneTree
## How long the police take to get to you, by car. You stand in one place (--stand=N)
## while the game runs for 20 s; then you have three stars there and the police know
## where, and for 90 s it watches the patrol cars and the officers on foot. One line:
## when a patrol car first stopped to let its officers out and how far from you that
## was, when the first officer on foot got to you, and how near a patrol car came (the
## nearest, and on average over the 90 s).
## Nothing in it depends on the clock, and until the chase begins a build drives its
## traffic as traffic_trace.gd shows, so two builds start their chases from the same
## streets: the way to compare how they chase. (You do not move and are never arrested:
## an officer who reaches you is counted and taken away.)
##
##   godot --headless --fixed-fps 60 --path . -s tests/chase_times.gd -- --stand=4
##
## Stands: 0 beside a street, 1 at a corner of the city, 2 in the middle of a block,
## 3 by the road just outside a gate, 4 by the road 40 points up it, 5 60 m off that
## road, 6 by another road. (3 to 6 need a region with country around it.)

const Screen := preload("res://core/screen.gd")
const BEFORE := 1200
const WATCHED := 5400
const NAMES := ["beside a street", "at a corner of the city", "in the middle of a block", "by the road outside the gate", "by the road, 40 points up", "60 m off the road", "by another road"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stand := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stand="):
			stand = int(arg.trim_prefix("--stand="))
	var fixed := true
	for i in 3:
		await process_frame
		fixed = fixed and is_equal_approx(root.get_process_delta_time(), 1.0 / 60.0)
	if not fixed:
		printerr("chase_times: run with --fixed-fps 60")
		quit(1)
		return
	seed(20261207)
	Screen.by_the_clock = false
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var player: Node3D = main.player
	player.set_physics_process(false)
	player.set_process(false)
	var lanes: RefCounted = main.lanes
	var at: Vector3 = lanes.junctions[lanes.corner(1, 1)].lerp(lanes.junctions[lanes.corner(2, 1)], 0.5) + Vector3(0, 0, 5)
	if stand == 1:
		at = lanes.junctions[lanes.corner(3, 0)] + Vector3(4, 0, 4)
	elif stand == 2:
		at = lanes.junctions[lanes.corner(1, 1)].lerp(lanes.junctions[lanes.corner(2, 2)], 0.5)
	elif stand >= 3:
		var net: RefCounted = main.world_gen.roads
		var road: PackedVector3Array = net.edges[1 if stand == 6 else 0]["points"]
		var k: int = [6, 40, 30, 40][stand - 3]
		var side := (road[k + 1] - road[k - 1]).normalized().cross(Vector3.UP)
		at = road[k] + side * (60.0 if stand == 5 else 6.0)
	at.y += 1.0
	player.global_position = at
	if main.terrain:
		main.terrain.build_near_now(at)
	var wanted: Node = main.wanted
	var stopped := -1.0
	var stopped_gap := 0.0
	var reached := -1.0
	var officers := 0
	var nearest := INF
	var total := 0.0
	for step in BEFORE + WATCHED:
		await physics_frame
		if step < BEFORE:
			continue
		if step == BEFORE:
			wanted._set_stars(3)
			wanted.last_seen = at
		wanted.unseen_time = 0.0
		var seconds := (step - BEFORE) / 60.0
		var gap := INF
		for cop in get_nodes_in_group("police"):
			var away := Vector2(cop.global_position.x - at.x, cop.global_position.z - at.z).length()
			if cop.is_in_group("on_wheels"):
				gap = minf(gap, away)
				if stopped < 0.0 and cop._deploy_cool > 0.0:
					stopped = seconds
					stopped_gap = away
			elif away < 6.0 and not cop.is_queued_for_deletion():
				officers += 1
				if reached < 0.0:
					reached = seconds
				cop.queue_free()
		nearest = minf(nearest, gap)
		total += gap
	print("chase %d, %s: a patrol car stopped for you after %s (%.0f m away); the first officer on foot got to you after %s (%d in 90 s); the nearest a patrol car came: %.0f m, %.0f m on average" % [
			stand, NAMES[stand], "%.1f s" % stopped if stopped >= 0.0 else "never", stopped_gap, "%.1f s" % reached if reached >= 0.0 else "never", officers, nearest, total / WATCHED])
	quit()
