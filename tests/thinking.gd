extends SceneTree
## What everyone's thinking costs: the own step of every traffic car, every car between
## towns, every person and the player, timed inside the frames of the running game and
## added up by kind. After them, how long the engine took to step every other node in
## the same step and the same frame: the other scripts (parked cars, lamps, the screen)
## and the engine's own nodes (sounds, the camera's arm, rain). That line is a ceiling on
## the rest of the scripting, not a count of it: it has engine work in it, and it leaves
## out what scripts do outside their steps (drawing the minimap, timers, input).
##
## Beside it, in the same frames, a fixed piece of work (the yardstick: 5,000 square
## roots), because how the game is run sets how fast the machine runs it, and so does how
## much the game has to do: the busier the frame, the faster the same work goes. A number
## from another machine, another way of running or another population is compared by its
## yardstick, not directly.
##
##   godot --path . -s tests/thinking.gd
##   godot --path . -s tests/thinking.gd -- --cars=26 --road-cars=12 --people=150
##
## Run it in a window, alone on the machine, and leave the window in front. The options
## change how many there are (the region's own numbers when left out): --cars for the
## streets (patrol cars come on top), --road-cars for between the towns, --people for
## people on foot (only those near the camera are awake; the report says how many were),
## --region as in the game. The second line above is the population the plan budgets for:
## up to 40 vehicles (cars between towns come and go, so 37 to 40 at a time) and about 60
## people awake. Hands off while it runs: the player stands where the game starts. A
## person the game itself stops (a fare waiting at the curb, a clerk behind the till) is
## not stepped, as the game would not, until the game sets them going again.
##
## Headless numbers are not what a player pays: with --headless the process sleeps most
## of each frame and everything reads about twice as slow, and with --fixed-fps as well
## the frames run back to back and everything reads about twice as fast. Nor are the
## engine's own monitors (Performance.TIME_PROCESS and TIME_PHYSICS_PROCESS) a check on
## these: they give the worst step of the last second, not the usual one.

const WARM_UP := 600  # steps before the first round (cars between towns arrive one a second, ten by then)
const ROUNDS := 3
const ROUND_STEPS := 600
const YARDSTICK := 5000

var _main: Node
var _player: Node3D
var _step := 0
var _frames := 0
## People stepped here instead of by the game (see `_on_frame`).
var _ours := {}
var _usec := {"cars": 0, "road_cars": 0, "player": 0, "people": 0, "asleep": 0, "yardstick": 0, "other_steps": 0, "other_frames": 0}
var _count := {"cars": 0, "road_cars": 0, "people": 0, "asleep": 0}
var _worst := 0  # the dearest single step of the cars and the player together
var _since := 0  # when the engine began stepping the nodes, this step or this frame


## Stepped before every other node, and again after them all: between the two is the
## engine stepping everything this tool does not step by hand. (Not from the end of our
## own work: between the step's signal and the nodes the engine tells every node we moved
## that it has moved, which in the game happens after the nodes and in nobody's time.)
class Edge extends Node:
	var tool: SceneTree
	var last := false

	func _physics_process(_delta: float) -> void:
		tool._edge(last, &"other_steps")

	func _process(_delta: float) -> void:
		tool._edge(last, &"other_frames")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var content: Node = root.get_node("Content")
	var region_id := "bayport"
	var asked := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--region="):
			region_id = arg.trim_prefix("--region=")
		for key in ["cars", "road-cars", "people"]:
			if arg.begins_with("--%s=" % key):
				asked[key] = int(arg.trim_prefix("--%s=" % key))
	var region: Dictionary = content.regions.get(region_id, {})
	if region.is_empty():
		printerr("thinking: no region '%s'" % region_id)
		quit(1)
		return
	if asked.has("cars"):
		region["traffic"]["count"] = asked["cars"]
	if asked.has("road-cars") and region.has("world"):
		region["world"]["traffic"]["count"] = asked["road-cars"]
	if asked.has("people"):
		region["npc_count"] = asked["people"]
	seed(20261207)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	_player = _main.player
	_player.set_physics_process(false)
	for last in [false, true]:
		var edge := Edge.new()
		edge.tool = self
		edge.last = last
		edge.process_physics_priority = (1 << 20) if last else -(1 << 20)
		edge.process_priority = edge.process_physics_priority
		root.add_child(edge)
	physics_frame.connect(_on_step)
	process_frame.connect(_on_frame)
	print("THINKING %s, %s. Microseconds, each kind's own steps added up." % [
		region_id, "headless (not what a player pays)" if DisplayServer.get_name() == "headless" else "in a window"])
	for round in ROUNDS:
		var until := WARM_UP + (round + 1) * ROUND_STEPS
		while _step < until:
			await physics_frame
		_report(round)
	quit()


## Everything that thinks in the physics step: the cars and the player, then the yardstick.
func _on_step() -> void:
	_step += 1
	var measured := _step > WARM_UP
	var delta := 1.0 / Engine.physics_ticks_per_second
	# (Who is whose is settled before anyone is stepped: a car that drives through a gate
	# in its step changes hands, and would be stepped again with the others.)
	var streets := get_nodes_in_group(&"traffic")
	var roads := get_nodes_in_group(&"highway_traffic")
	var t0 := Time.get_ticks_usec()
	var cars := _each(streets, delta)
	var t1 := Time.get_ticks_usec()
	var road_cars := _each(roads, delta)
	var t2 := Time.get_ticks_usec()
	_player._physics_process(delta)
	var t3 := Time.get_ticks_usec()
	var x := 0.0
	for i in YARDSTICK:
		x += sqrt(float(i))
	var t4 := Time.get_ticks_usec()
	if not measured:
		return
	_usec["cars"] += t1 - t0
	_usec["road_cars"] += t2 - t1
	_usec["player"] += t3 - t2
	_usec["yardstick"] += t4 - t3
	_count["cars"] += cars
	_count["road_cars"] += road_cars
	_worst = maxi(_worst, t3 - t0)


## Everything that thinks once a drawn frame: the people. One who is asleep (too far from
## the camera to be seen) costs next to nothing and is counted apart.
func _on_frame() -> void:
	var measured := _step > WARM_UP
	var delta := root.get_process_delta_time()
	for person in get_nodes_in_group(&"npc"):
		if person.is_queued_for_deletion():
			continue
		# Stepped here, with the game's own stepping switched off, for as long as the
		# game would step them: from when it sets them going (or from the start) until it
		# stops them itself, which shows as their being switched off after a step.
		if person.is_processing():
			_ours[person] = true
		elif not _ours.has(person):
			continue  # (stopped by the game, not by us)
		person.set_process(true)
		var t0 := Time.get_ticks_usec()
		person._process(delta)
		var spent := Time.get_ticks_usec() - t0
		if person.is_processing():
			person.set_process(false)  # (this frame's step was ours: the game's is not wanted)
		else:
			_ours.erase(person)
		var kind := "people" if person.visible else "asleep"
		if measured:
			_usec[kind] += spent
			_count[kind] += 1
	if measured:
		_frames += 1


func _edge(last: bool, key: StringName) -> void:
	if not last:
		_since = Time.get_ticks_usec()
	elif _step > WARM_UP:
		_usec[key] += Time.get_ticks_usec() - _since


## Steps every one of these cars, and says how many there were.
func _each(these: Array[Node], delta: float) -> int:
	var n := 0
	for node in these:
		if node.is_queued_for_deletion():
			continue
		if node.is_physics_processing():
			node.set_physics_process(false)
		node._physics_process(delta)
		n += 1
	return n


func _report(round: int) -> void:
	var steps := float(ROUND_STEPS)
	var frames := maxf(float(_frames), 1.0)
	var yard: float = _usec["yardstick"] / steps
	var total: float = (_usec["cars"] + _usec["road_cars"] + _usec["player"]) / steps + (_usec["people"] + _usec["asleep"]) / frames
	var vehicles: float = (_count["cars"] + _count["road_cars"]) / steps
	print("THINKING round %d: %.0f a frame = %.1f yardsticks (the yardstick: %.0f), with %.1f vehicles and %.1f people awake; worst step %d; %d frames drawn in %d steps" % [
		round + 1, total, total / maxf(yard, 1.0), yard, vehicles, _count["people"] / frames, _worst, _frames, ROUND_STEPS])
	_kind("street cars ", "cars", steps, "step")
	_kind("road cars   ", "road_cars", steps, "step")
	_kind("people awake", "people", frames, "frame")
	_kind("asleep      ", "asleep", frames, "frame")
	print("  the player                  %6.0f a step" % (_usec["player"] / steps))
	print("  every other node            %6.0f a step and %.0f a frame (other scripts and the engine's own: a ceiling, see above)" % [_usec["other_steps"] / steps, _usec["other_frames"] / frames])
	for key in _usec:
		_usec[key] = 0
	for key in _count:
		_count[key] = 0
	_worst = 0
	_frames = 0


## One kind's line: how many there were at a time, what they took together, and each.
func _kind(label: String, key: String, times: float, per: String) -> void:
	if _count[key] == 0:
		return
	print("  %s %5.1f of them, %6.0f a %s, %5.1f each" % [label, _count[key] / times, _usec[key] / times, per, float(_usec[key]) / _count[key]])
