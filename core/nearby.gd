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
## step, or the frame's own) or anyone who may be in it leaves the scene. So nobody has to
## tell it when they move, are put somewhere else, or are freed: there is no state here to
## keep right, and a group nobody asks about costs nothing.
##
## What a view can be wrong about, and what is done about it:
## - Someone who moved since it was drawn up is filed where they were. Every question
##   reaches `SLACK` further than it was asked to, so nobody who moves by themselves
##   is missed (see `SLACK` for who could outrun it).
## - Someone who joined or left the group since. The view is drawn up again when the
##   head count is not what it was. One leaving the group as another joins, in the same
##   step and without leaving the scene, goes unseen until the step ends.
## - Where the device has little to spare (Screen.sparing) the views are kept for as many
##   pictures as fit into `KEPT` with the steps between them, and questions reach
##   `SLACK_KEPT` further.
## - Someone who is in the group and not there to be met (`leave_out`): nobody finds them.
## - Someone picked up and put down further than `SLACK` away is found where they were
##   until the step ends. (A car asking who is ahead misses them for a sixtieth of a second;
##   for as long as `KEPT`, where the views are kept.)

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
## The same for a view that is kept this long (s): 6 m is a car doing 40 m/s.
const KEPT := 0.15
const SLACK_KEPT := 6.0

const Screen := preload("res://core/screen.gd")

## Group name -> {Vector2i cell -> Array of nodes}, and the group's head count when drawn up.
var _cells: Dictionary = {}
var _counts: Dictionary = {}
## Questions answered, and views drawn up to answer them (for tests and perf notes).
var lookups := 0
var rebuilds := 0
var _left_out := {}  # who is in a group, and in nobody's way
var _kept_for := 0.0  # how old the oldest view may be by now (s)


func _ready() -> void:
	# (Connected before the first scene exists, so before anything that waits for a
	# step: the views are gone by the time anyone else hears the step has begun.)
	get_tree().physics_frame.connect(func() -> void:
		if not Screen.sparing:
			_forget())
	get_tree().process_frame.connect(_on_picture)
	get_tree().node_removed.connect(_on_node_removed)


func around(group: StringName, at: Vector3, radius: float) -> Array:
	var reach := radius + (SLACK_KEPT if Screen.sparing else SLACK)
	return _within(group, Vector2i(floori((at.x - reach) / CELL), floori((at.z - reach) / CELL)), Vector2i(floori((at.x + reach) / CELL), floori((at.z + reach) / CELL)))


func along(group: StringName, from: Vector3, to: Vector3, width: float) -> Array:
	return along_each([group], from, to, width)[0]


## The same for several groups, an answer for each.
func along_each(groups: Array[StringName], from: Vector3, to: Vector3, width: float) -> Array[Array]:
	var reach := width + (SLACK_KEPT if Screen.sparing else SLACK)
	var low := Vector2i(floori((minf(from.x, to.x) - reach) / CELL), floori((minf(from.z, to.z) - reach) / CELL))
	var high := Vector2i(floori((maxf(from.x, to.x) + reach) / CELL), floori((maxf(from.z, to.z) + reach) / CELL))
	var out: Array[Array] = []
	for group in groups:
		out.append(_within(group, low, high))
	return out


## A car that is on the road as something else (core/leads.gd `hide_car`) stays a car of the
## game's, saved with the others, but nobody waits for it, runs into it or hits it.
func leave_out(who: Node3D, out: bool) -> void:
	if out:
		_left_out[who] = true
	else:
		_left_out.erase(who)
	_cells.clear()


func _within(group: StringName, low: Vector2i, high: Vector2i) -> Array:
	lookups += 1
	var cells: Variant = _cells.get(group)
	if cells == null or _counts[group] != get_tree().get_node_count_in_group(group):
		cells = _draw_up(group)
	var found: Array = []
	for x in range(low.x, high.x + 1):
		for z in range(low.y, high.y + 1):
			var cell: Variant = cells.get(Vector2i(x, z))
			if cell != null:
				found.append_array(cell)
	return found


func _draw_up(group: StringName) -> Dictionary:
	rebuilds += 1
	var cells: Dictionary = {}
	var members := get_tree().get_nodes_in_group(group)
	for node: Node3D in members:
		if not _left_out.is_empty() and _left_out.has(node):
			continue
		var at := node.get_global_position()
		var key := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
		var cell: Variant = cells.get(key)
		if cell == null:
			cells[key] = [node]
		else:
			cell.append(node)
	_cells[group] = cells
	_counts[group] = members.size()
	return cells


## (The one that is due now asks before the next one comes, and that may be as long as this
## one took.)
func _on_picture() -> void:
	var took := get_process_delta_time()
	_kept_for += took
	if not Screen.sparing or _kept_for + took > KEPT:
		_forget()


func _forget() -> void:
	_cells.clear()
	_kept_for = 0.0


## (A sound that has ended leaves the scene too, many times a second: that is no reason. Whoever
## has a script may have left their group just before, so for them the group is not asked.)
func _on_node_removed(node: Node) -> void:
	if not _left_out.is_empty():
		_left_out.erase(node)
	if _cells.is_empty():
		return
	if node.get_script():
		_cells.clear()
		return
	for group: StringName in _cells.keys():
		if node.is_in_group(group):
			_cells.erase(group)
