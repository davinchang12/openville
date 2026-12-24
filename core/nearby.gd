extends Node
## Who is near (autoload).
##
## Two questions about a scene group, both along the ground:
##   around(group, at, radius)       everyone who may be within `radius` of a point
##   along(group, from, to, width)   everyone who may be within `width` of a line
## May be: the answer is whoever is in the grid cells the question touches, so the asker
## still makes its own exact test, as it did when it went through the whole group.
##
## The groups stay the truth. The grid is a view of one group, drawn up on the first
## question about it and thrown away when the next step of the game begins (a physics
## step, or the frame's own) or anyone at all leaves the scene. So nobody has to tell it
## when they move, are put somewhere else, or are freed: there is no state here to keep
## right, and a group nobody asks about costs nothing.
##
## What a view can be wrong about, and what is done about it:
## - Someone who moved since it was drawn up is filed where they were. Every question
##   reaches `SLACK` further than it was asked to, so nobody who moves by themselves
##   is missed (see `SLACK` for who could outrun it).
## - Someone who joined or left the group since. The view is drawn up again when the
##   head count is not what it was. One leaving the group as another joins, in the same
##   step and without leaving the scene, goes unseen until the step ends.
## - Where the device has little to spare (Screen.sparing) a view is kept for all the steps
##   between two pictures, and questions reach `SLACK_KEPT` further.
## - Someone picked up and put down further than `SLACK` away is found where they were
##   until the step ends. (A car asking who is ahead misses them for a sixtieth of a second.)

## Cell width (m). Measured from 8 to 48 with the city's traffic asking who is ahead:
## nothing between 16 and 32 differs by more than the noise, so the wide end of that,
## for the questions that reach far (a witness at 20 m, an officer's sight at 35).
const CELL := 32.0
## Further than anyone moves between a view being drawn up and thrown away (m). Cars
## move in the physics step: 1 m is 60 m/s. People move once a frame, however long the
## frame: 1 m is someone running (6 m/s) through a frame of 170 ms. A body thrown by a
## blast (47 m/s) outruns it in a frame over 21 ms, and nobody asks after those: who is
## in the air cannot be hit again, cannot tell, and is not braked for.
const SLACK := 1.0
## The same for a view that lasts a picture and the three steps after it, 50 ms each: 4 m
## is a car doing 40 m/s.
const SLACK_KEPT := 4.0

const Screen := preload("res://core/screen.gd")

## Group name -> {Vector2i cell -> Array of nodes}, and the group's head count when drawn up.
var _cells: Dictionary = {}
var _counts: Dictionary = {}
## Questions answered, and views drawn up to answer them (for tests and perf notes).
var lookups := 0
var rebuilds := 0


func _ready() -> void:
	# (Connected before the first scene exists, so before anything that waits for a
	# step: the views are gone by the time anyone else hears the step has begun.)
	get_tree().physics_frame.connect(func() -> void:
		if not Screen.sparing:
			_forget())
	get_tree().process_frame.connect(_forget)
	get_tree().node_removed.connect(_on_node_removed)


func around(group: StringName, at: Vector3, radius: float) -> Array:
	var reach := radius + (SLACK_KEPT if Screen.sparing else SLACK)
	return _within(group, at.x - reach, at.x + reach, at.z - reach, at.z + reach)


func along(group: StringName, from: Vector3, to: Vector3, width: float) -> Array:
	var reach := width + (SLACK_KEPT if Screen.sparing else SLACK)
	return _within(group, minf(from.x, to.x) - reach, maxf(from.x, to.x) + reach, minf(from.z, to.z) - reach, maxf(from.z, to.z) + reach)


func _within(group: StringName, x_low: float, x_high: float, z_low: float, z_high: float) -> Array:
	lookups += 1
	var cells: Variant = _cells.get(group)
	if cells == null or _counts[group] != get_tree().get_node_count_in_group(group):
		cells = _draw_up(group)
	var found: Array = []
	var z_from := floori(z_low / CELL)
	var z_to := floori(z_high / CELL) + 1
	for x in range(floori(x_low / CELL), floori(x_high / CELL) + 1):
		for z in range(z_from, z_to):
			var cell: Variant = cells.get(Vector2i(x, z))
			if cell != null:
				found.append_array(cell)
	return found


func _draw_up(group: StringName) -> Dictionary:
	rebuilds += 1
	var cells: Dictionary = {}
	var members := get_tree().get_nodes_in_group(group)
	for node in members:
		var at: Vector3 = node.global_position
		var key := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
		var cell: Variant = cells.get(key)
		if cell == null:
			cells[key] = [node]
		else:
			cell.append(node)
	_cells[group] = cells
	_counts[group] = members.size()
	return cells


func _forget() -> void:
	_cells.clear()


func _on_node_removed(_node: Node) -> void:
	_cells.clear()
