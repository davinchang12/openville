extends Node
## How long the frames of the running game take, and what in them takes it: a fixed route
## through the city (ROUTE) is played by itself, and for every frame it is written down how
## long the physics steps' scripts, the engine's own physics, the frame's scripts and the
## drawing took. It prints one line of JSON a stretch (`PACE {...}`), which tests/web_pace.py
## reads: that one plays this in the browser build, which is where it counts.
##
## With the script debugger on (`-d`) it also has the engine add up every function of every
## script, a stretch at a time (tests/pace_profile.py makes a table of it):
##   yes c | godot --headless -d --fixed-fps 60 --path . --rendering-method gl_compatibility \
##       res://tests/pace.tscn -- --quality=browser | python3 tests/pace_profile.py
## Shares carry over from there to a browser. Times do not.

## What a player spends on the title before going in (s): the game gets things ready there.
const ON_TITLE := 8.0
## name -> seconds of the game's own time
const ROUTE := {"arriving": 6.0, "standing": 12.0, "walking": 15.0, "driving": 35.0, "leaving_town": 30.0, "chase": 30.0, "arrested": 6.0, "changing": 16.0}
## A stretch ends early when it has taken this many times as long as it should.
const PATIENCE := 2.0
const CAR := "base.sedan"
const FAST := 25.0
const YARDSTICK := 50000
const YARD_THINGS := 20000

var _main: Node
var _player: Node3D
var _on_foot := false
var _stars := 0
var _line := PackedVector3Array()
var _next := 0
var _stuck := 0.0
var _rescues := 0
var _cars := 0  # taken in this stretch: a second one means the first was lost
var _targets: Array[Vector3] = []
var _target := 0
var _wait := 0  # steps until it may look for the way again
var _measuring := false
var _each: Array[Each] = []  # (for the steps, and for the frame)
var _yard: Array[Dictionary] = []
var _share := 1.0  # of each stretch that is played

# The frame that is being timed (µs), and those of the stretch so far.
var _began := 0
var _steps := 0
var _step_from := 0
var _step_until := 0
var _process_from := 0
var _process_until := 0
var _draw_from := 0
var _took := PackedInt32Array([0, 0, 0, 0, 0])  # steps' scripts, engine's physics, frame's scripts, the rest of the frame, drawing
var _added := 0
var _who_was_added := {}
var _frames: Array[Array] = []
var _hitches: Array[Array] = []


## Calls every script's _process or _physics_process itself, before the engine would, and adds
## up by script what it takes: who it is that takes the time, in a browser, where there is no
## script debugger.
class Each extends Node:
	var in_steps := false
	var all: Array[Node] = []
	var took := {}  # script -> [µs, calls, the longest]
	var again: Array[Node] = []

	func _init(p_in_steps: bool) -> void:
		in_steps = p_in_steps
		process_priority = -(1 << 20)
		process_physics_priority = -(1 << 20)

	func _ready() -> void:  # (and no sooner: the engine has just turned both on)
		set_process(not in_steps)
		set_physics_process(in_steps)

	func _enter_tree() -> void:
		get_tree().node_added.connect(func(node: Node) -> void:
			if node.get_script() and node.has_method("_physics_process" if in_steps else "_process") and node.get_script().resource_path.begins_with("res://core/"):
				all.append(node))

	func _process(delta: float) -> void:
		_call_all(delta)

	func _physics_process(delta: float) -> void:
		_call_all(delta)

	func _runs(node: Node) -> bool:
		return node.is_physics_processing() if in_steps else node.is_processing()

	func _let_run(node: Node, on: bool) -> void:
		if in_steps:
			node.set_physics_process(on)
		else:
			node.set_process(on)

	func _call_all(delta: float) -> void:
		again.clear()
		for i in range(all.size() - 1, -1, -1):
			var node: Variant = all[i]
			if not is_instance_valid(node):
				all.remove_at(i)
		for node: Variant in all.duplicate():
			if not is_instance_valid(node) or not node.is_inside_tree() or not _runs(node) or not node.can_process():
				continue
			var who: String = node.get_script().resource_path.get_file()
			var from := Time.get_ticks_usec()
			if in_steps:
				node._physics_process(delta)
			else:
				node._process(delta)
			var now := Time.get_ticks_usec() - from
			var one: Array = took.get_or_add(who, [0, 0, 0])
			one[0] += now
			one[1] += 1
			one[2] = maxi(one[2], now)
			if is_instance_valid(node) and _runs(node):
				_let_run(node, false)
				again.append(node)

	func give_back() -> void:
		for node: Variant in again:
			if is_instance_valid(node):
				_let_run(node, true)
		again.clear()

	func say(stretch: String, frames: int) -> void:
		var who := took.keys()
		who.sort_custom(func(a: String, b: String) -> bool: return took[a][0] > took[b][0])
		for name_: String in who.slice(0, 25):
			var one: Array = took[name_]
			print("EACH %s %s %-24s %6.2f ms a frame, %5.1f calls, longest %.1f ms" % [stretch, "steps" if in_steps else "frame", name_, one[0] / 1000.0 / frames, float(one[1]) / frames, one[2] / 1000.0])


## Comes last of all nodes, in the step and in the frame.
class Last extends Node:
	var pace: Node

	func _physics_process(_delta: float) -> void:
		var now := Time.get_ticks_usec()
		if pace._each:
			pace._each[0].give_back()
		pace._took[0] += now - pace._step_from
		pace._step_until = now

	func _process(_delta: float) -> void:
		var now := Time.get_ticks_usec()
		if pace._each:
			pace._each[1].give_back()
		pace._took[2] += now - pace._process_from
		pace._process_until = now


func _ready() -> void:
	var last := Last.new()
	last.pace = self
	last.process_priority = 1 << 20
	last.process_physics_priority = 1 << 20
	add_child(last)
	get_tree().physics_frame.connect(_on_step)
	get_tree().process_frame.connect(_on_frame)
	RenderingServer.frame_pre_draw.connect(_on_draw)
	RenderingServer.frame_post_draw.connect(_on_drawn)
	get_tree().node_added.connect(_on_added)
	_run.call_deferred()


func _run() -> void:
	seed(20261224)
	if OS.has_feature("web"):
		_share = float(JavaScriptBridge.eval("window.share || 1", true))
	if OS.has_feature("web") and JavaScriptBridge.eval("window.each || 0", true):
		_each = [Each.new(true), Each.new(false)]
		for one in _each:
			add_child(one)
	var from := Time.get_ticks_msec()
	_main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(_main)
	while _main.minimap._fine_task >= 0:  # (what other threads run confuses the script debugger)
		await get_tree().process_frame
	print("PACE_READY %d" % (Time.get_ticks_msec() - from))
	_player = _main.player
	var menu: CanvasLayer = _main.systems["menu"]
	var hour: float = _main.day_night.time_of_day
	menu.open_title()
	await get_tree().create_timer(ON_TITLE).timeout
	await menu._play(_main.day_night.set_time.bind(hour))
	for stretch: String in ROUTE:
		await _play(stretch, float(ROUTE[stretch]) * _share)
	print("PACE_DONE")
	get_tree().quit()


func _play(stretch: String, seconds: float) -> void:
	_on_foot = stretch == "walking"
	_stars = 3 if stretch == "chase" else 0
	_targets.clear()
	if stretch == "walking" or stretch == "driving" or stretch == "chase":
		for place: Dictionary in _main.landmarks:
			_targets.append(place["pos"])
	elif stretch == "leaving_town":
		for place: Node3D in get_tree().get_nodes_in_group("gas_station"):
			_targets.append(place.global_position)
	_target = 0
	_line.clear()
	_rescues = 0
	_cars = 0
	if not _on_foot and not _targets.is_empty():
		_take_a_car()
	var yard := _yardstick()
	var profiled := EngineDebugger.is_active() and EngineDebugger.has_profiler("scripts")
	print("PACE_BEGIN %s" % stretch)
	if stretch == "arrested":
		_main.wanted._set_stars(1)
		_main.busted()
	if profiled:
		EngineDebugger.profiler_enable("scripts", true)
	var page_from := _page_clock()
	_frames.clear()
	_hitches.clear()
	_began = 0
	_measuring = true
	for one in _each:
		one.took.clear()
	var from := Time.get_ticks_msec()
	var way := 0.0
	var still := 0  # steps
	var was := _player.global_position
	var steps := int(seconds * 60.0)
	for i in steps:
		await get_tree().physics_frame
		if stretch == "changing" and i in [30, steps / 2]:
			_change_over()
		var went := minf(was.distance_to(_player.global_position), 3.0)
		way += went
		still += 1 if went < 0.01 else 0
		was = _player.global_position
		if Time.get_ticks_msec() - from > seconds * PATIENCE * 1000.0:
			break
	_measuring = false
	if profiled:
		EngineDebugger.profiler_enable("scripts", false)
	for action in ["move_forward", "move_back", "move_left", "move_right", "run"]:
		Input.action_release(action)
	print("PACE " + JSON.stringify({
		"stretch": stretch, "page": [page_from, _page_clock()], "yardstick": (yard + _yardstick()) / 2.0,
		"metres": roundi(way), "still": roundi(still / 60.0), "rescues": _rescues, "taken": _cars, "stars": _main.wanted.stars, "people": get_tree().get_node_count_in_group(&"npc"),
		"cars": get_tree().get_node_count_in_group(&"traffic") + get_tree().get_node_count_in_group(&"highway_traffic"), "nodes": get_tree().get_node_count(),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"frames": _frames, "hitches": _hitches}))
	print("CENSUS %s %s" % [stretch, JSON.stringify(_census())])
	for one in _each:
		one.say(stretch, maxi(_frames.size(), 1))


## Over the city to the other one you can be, and back. (On a base from before there were two,
## you stand there.)
func _change_over() -> void:
	var leads: Node = _main.systems.get("leads")
	if leads:
		print("PACE_CHANGE to %s: %s" % [leads.other(), "off" if leads.switch() else leads.why_not(leads.other())])


## Who and what is there: people by what they are and how far off, everything drawn by what
## draws it, and what is still being built.
func _census() -> Dictionary:
	var out := {"people": {}, "drawn": {}, "others": {}}
	var at := _player.global_position
	for one: Node3D in get_tree().get_nodes_in_group(&"npc"):
		var off := one.global_position.distance_to(at)
		var what := "%s %s %s" % [one.get("role"), one.get("state"), "near" if off < 60.0 else ("mid" if off < 140.0 else "far")]
		out["people"][what] = int(out["people"].get(what, 0)) + 1
	for node: Node in get_tree().root.find_children("*", "", true, false):
		var owner_script: Script = node.get_script()
		var parent_script: Script = node.get_parent().get_script() if node.get_parent() else null
		var what := owner_script.resource_path.get_file() if owner_script else node.get_class()
		if node is VisualInstance3D:
			what += " of " + (parent_script.resource_path.get_file() if parent_script else node.get_parent().get_class())
			out["drawn"][what] = int(out["drawn"].get(what, 0)) + 1
		else:
			out["others"][what] = int(out["others"].get(what, 0)) + 1
	for kind: String in ["drawn", "others"]:
		for what: String in out[kind].keys():
			if out[kind][what] < 15:
				out[kind].erase(what)
	var city: Node3D = _main.city
	if city.has_method("wanting"):
		out["city"] = {"built": city.built_count(), "left": city._wanted.size(), "solid left": city._solid_wanted.size(), "far left": city._far_left.size(), "ease": city._ease, "longest": city.longest_step}
		city.longest_step = 0
	return out


## A fixed piece of script (ms), so that two machines, or one on two days, can be compared:
## sums, and things looked up here and there in more memory than a processor keeps at hand.
func _yardstick() -> float:
	if _yard.is_empty():
		for i in YARD_THINGS:
			_yard.append({"at": Vector3(i, 0, 0)})
	var from := Time.get_ticks_usec()
	var x := 0.0
	for i in YARDSTICK:
		x += sqrt(float(i))
	for i in YARD_THINGS:
		x += (_yard[(i * 7919) % YARD_THINGS]["at"] as Vector3).x
	return (Time.get_ticks_usec() - from) / 1000.0


## (The page keeps a tally of its own by it: tests/web_pace.py.)
func _page_clock() -> float:
	return float(JavaScriptBridge.eval("window.mark ? mark() : performance.now()", true)) if OS.has_feature("web") else float(Time.get_ticks_msec())


# --- The frame ----------------------------------------------------------------------------

func _on_step() -> void:
	var now := Time.get_ticks_usec()
	if _steps == 0:
		_new_frame(now)
	elif _step_until > 0:
		_took[1] += now - _step_until
	_steps += 1
	if _measuring:
		_go_on()
	_step_from = Time.get_ticks_usec()


func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	if _steps == 0:
		_new_frame(now)
	elif _step_until > 0:
		_took[1] += now - _step_until
	_step_until = 0
	_process_from = Time.get_ticks_usec()


func _on_draw() -> void:
	_draw_from = Time.get_ticks_usec()
	_took[3] = _draw_from - _process_until


func _on_drawn() -> void:
	_took[4] = Time.get_ticks_usec() - _draw_from



## The frame before this one is over: written down, and everything back to nothing.
func _new_frame(now: int) -> void:
	if _measuring and _began > 0:
		var work := 0
		for part in _took:
			work += part
		_frames.append([now - _began, _last_steps] + Array(_took) + [_added])
		if work > 30000:
			_hitches.append([_frames.size() - 1, _who_was_added])
	_began = now
	_took.fill(0)
	_added = 0
	_who_was_added = {}


var _last_steps := 0


func _process(_delta: float) -> void:
	_last_steps = _steps
	_steps = 0


func _on_added(node: Node) -> void:
	_added += 1
	if _measuring:
		var script: Script = node.get_script()
		var who := script.resource_path.get_file() if script else node.get_class()
		_who_was_added[who] = int(_who_was_added.get(who, 0)) + 1


# --- The route ----------------------------------------------------------------------------

func _go_on() -> void:
	if GameState.health < 50.0:
		GameState.heal(GameState.MAX_HEALTH)
	if _stars > 0 and _main.wanted.stars < _stars:
		_main.wanted._set_stars(_stars)
	if _targets.is_empty():
		return
	if not _on_foot and _player.vehicle == null:
		_take_a_car()
	var who: Node3D = _player if _on_foot else _player.vehicle
	var at := who.global_position
	var speed := Vector2(_player.velocity.x, _player.velocity.z).length() if _on_foot else absf(who.speed)
	while _next < _line.size() and _flat(at, _line[_next]) < (2.0 if _on_foot else 5.0 + speed * 0.35):
		_next += 1
	if _next >= _line.size():
		_wait -= 1
		if _wait <= 0:
			_plan(who)
		return
	var ahead := _yaw(at, _line[_next])
	if _on_foot:
		_main.camera_rig.yaw = lerp_angle(_main.camera_rig.yaw, ahead, 0.1)
		Input.action_press("move_forward")
		return
	var off := angle_difference(who.rotation.y, ahead)
	Input.action_press("move_left", clampf(off * 2.0, 0.0, 1.0))
	Input.action_press("move_right", clampf(-off * 2.0, 0.0, 1.0))
	var bend := absf(off)
	var seen := _flat(at, _line[_next])
	for k in range(_next + 1, _line.size()):
		seen += _flat(_line[k - 1], _line[k])
		if seen > 12.0 + speed * 1.6:
			break
		bend = maxf(bend, absf(angle_difference(who.rotation.y, _yaw(_line[k - 1], _line[k]))))
	var want := lerpf(FAST, 7.0, clampf(bend / 1.2, 0.0, 1.0))
	Input.action_press("move_forward", 1.0 if speed < want else 0.0)
	Input.action_press("move_back", 1.0 if speed > want + 3.0 else 0.0)
	_stuck = _stuck + 1.0 / 60.0 if speed < 1.0 else 0.0
	if _stuck > 3.0:  # (in a wall or behind a queue: put down a little further on)
		_rescues += 1
		_put_on_the_way(who)


func _plan(who: Node3D) -> void:
	_target += 1
	var to := _targets[_target % _targets.size()]
	if _on_foot:
		_line = _main.ways_on_foot.route(who.global_position, to)
	else:
		_line = _main.lanes.route(_main.lanes.lane_for(who.global_position, -who.global_basis.z), who.global_position, to)
	_next = 0
	_wait = 30


func _put_on_the_way(car: Node3D) -> void:
	_stuck = 0.0
	_next = mini(_next + 1, _line.size() - 1)
	if _next < 1:
		return
	car.global_position = _line[_next] + Vector3.UP * 0.5
	car.rotation.y = _yaw(_line[_next - 1], _line[_next])
	car.speed = 0.0
	car.velocity = Vector3.ZERO


func _take_a_car() -> void:
	if _player.vehicle and _player.vehicle.health > 60.0:
		return
	if _player.vehicle:
		_player.exit_vehicle()
	var lane: int = _main.lanes.nearest_lane(_player.global_position)
	var line: PackedVector3Array = _main.lanes.lines[lane]
	var car: Node3D = _main.spawn_taken_vehicle(CAR, line[0].lerp(line[1], 0.5) + Vector3.UP * 0.3, _yaw(line[0], line[1]))
	_player.enter_vehicle(car)
	_cars += 1
	_line.clear()
	_next = 0


static func _yaw(from: Vector3, to: Vector3) -> float:
	return atan2(from.x - to.x, from.z - to.z)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
