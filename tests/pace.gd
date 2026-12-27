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
## The same for somebody who presses Play at the first picture of the title there is (window.atOnce;
## tests/web_pace.py --at-once): the first minute, with everything still to be made.
const FIRST_MINUTE := {"arriving": 6.0, "standing": 4.0, "walking": 15.0, "driving": 35.0}
## name -> seconds of the game's own time
const ROUTE := {"arriving": 6.0, "standing": 12.0, "walking": 15.0, "driving": 35.0, "leaving_town": 30.0, "chase": 30.0, "arrested": 12.0, "changing": 16.0}
## A stretch ends early when it has taken this many times as long as it should.
const PATIENCE := 2.0
## After an arrest it is over this long (s) after the city round you stands. (As a phone it does
## not come to that: in 24 s two blocks of twelve stood in full.)
const STOOD_FOR := 4.0
const CAR := "base.sedan"
const FAST := 25.0
const YARDSTICK := 50000
const YARD_THINGS := 20000
const GOING := &"Going"

var _main: Node
var _player: Node3D
var _on_foot := false
var _stars := 0
var _line := PackedVector3Array()
var _next := 0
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
var _rest := {}  # of a frame, what of it is what (ms)
var _put_off_until := 0
var _freed_until := 0
var _went := 0
var _frames: Array[Array] = []
var _hitches: Array[Array] = []
var _drawn := []  # of the picture that is over: _what_is_seen
var _other: Node3D
var _walkers: Array[Node3D] = [null, null]  # somebody on foot, an animal
var _look_to := NAN


## Calls every script's _process or _physics_process itself, before the engine would, and adds
## up by script what it takes: who it is that takes the time, in a browser, where there is no
## script debugger.
class Each extends Node:
	var in_steps := false
	var all: Array[Node] = []
	var took := {}  # script -> [µs, calls, the longest]
	var just_now := {}  # script -> µs, in the picture that is being timed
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
			just_now[who] = int(just_now.get(who, 0)) + now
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
		if pace._measuring:
			pace._put_off_until = 0
			_said.call_deferred()
			# (The last to be freed in this frame. One with a script would have core/nearby.gd
			# throw away what it keeps, in every picture: that is not what the game does.)
			var going := Node.new()
			going.name = GOING
			going.tree_exited.connect(func() -> void: pace._freed_until = Time.get_ticks_usec())
			add_child(going)
			going.queue_free()

	## (All that was put off to the end of the frame before this has been called.)
	func _said() -> void:
		pace._put_off_until = Time.get_ticks_usec()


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
	get_tree().node_removed.connect(func(_node: Node) -> void: _went += 1)
	_run.call_deferred()


func _run() -> void:
	seed(20261224)
	if OS.has_feature("web") and JavaScriptBridge.eval("window.newLooks || 0", true):
		await _new_looks()
		return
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
	# (On a base from before there was such a thing, there is not.)
	var kept: Script = load("res://core/worked_out.gd") if ResourceLoader.exists("res://core/worked_out.gd") else null
	if kept and not OS.has_feature("editor") and not kept.missed.is_empty():
		print("WORKED OUT ANEW, though it should have come with the game: ", kept.missed)
	_player = _main.player
	var lane: int = _main.lanes.nearest_lane(_player.global_position)
	var line: PackedVector3Array = _main.lanes.lines[lane]
	_starts = Transform3D(Basis(Vector3.UP, _yaw(line[0], line[1])), line[0].lerp(line[1], 0.5))
	var menu: CanvasLayer = _main.systems["menu"]
	var hour: float = _main.day_night.time_of_day
	var at_once := OS.has_feature("web") and int(JavaScriptBridge.eval("window.atOnce || 0", true)) > 0
	menu.open_title()
	if at_once:
		await _curtain()
	# (By the clock, as whoever reads it: a timer of the game's counts less for a long picture, and
	# how much less goes by how many steps there may be in one.)
	var until := Time.get_ticks_msec() + int(ON_TITLE * 1000.0)
	while Time.get_ticks_msec() < until and not at_once:
		await get_tree().process_frame
	var pressed := _page_now()
	await menu._play(_main.day_night.set_time.bind(hour))
	print("PACE_START " + JSON.stringify({"pressed": pressed, "moves": _page_now()}))
	var route := FIRST_MINUTE if at_once else ROUTE
	for stretch: String in route:
		await _play(stretch, float(route[stretch]) * _share)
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
	_look_to = NAN
	_next = 0
	_past = 0
	_into = 0.0
	_came = 0.0
	_rescues = 0
	_cars = 0
	if not _on_foot and not _targets.is_empty():
		_take_a_car()
	var yard := _yardstick()
	var profiled := EngineDebugger.is_active() and EngineDebugger.has_profiler("scripts")
	print("PACE_BEGIN %s" % stretch)
	if stretch == "arrested":
		_main.wanted._set_stars(1)
		if _main.systems.has("going_down"):
			_main.systems["going_down"].at_once = true  # (what is measured is the place you wake up in)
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
	var still := 0.0
	var stood := []  # after how many ms the city round you was there, and after how many frames
	var light := []  # the same of the picture coming back, where it went dark
	var was := _player.global_position
	# (By the game's own time: how many steps there are in a second may change on the way, core/screen.gd.)
	var gone := 0.0
	var steps := 0
	var rate := Engine.physics_ticks_per_second
	var changes := []  # of that: [s into the stretch, how many from there on]
	while gone < seconds:
		await get_tree().physics_frame
		var step := 1.0 / Engine.physics_ticks_per_second
		var i := steps
		steps += 1
		gone += step
		if Engine.physics_ticks_per_second != rate:
			rate = Engine.physics_ticks_per_second
			changes.append([(Time.get_ticks_msec() - from) / 1000.0, rate])
		if stretch == "arrested" and stood.is_empty() and i > 6 and _is_built():
			stood = [Time.get_ticks_msec() - from, _frames.size()]
		if stretch == "arrested" and light.is_empty() and i > 6 and int(_main.systems["menu"].get("_dark")) == 0:
			light = [Time.get_ticks_msec() - from, _frames.size()]
		if stood and Time.get_ticks_msec() - from > stood[0] + STOOD_FOR * 1000.0:
			break
		if stretch == "changing" and (_is_now(0.5, gone, step) or _is_now(seconds / 2.0, gone, step)):
			_change_over()
		var went := minf(was.distance_to(_player.global_position), 3.0)
		way += went
		still += step if went < 0.01 else 0.0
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
		"stood": stood, "light": light, "blocks": _blocks(), "metres": roundi(way if _on_foot or _targets.is_empty() else _came), "still": roundi(still), "steps_a_second": steps / gone, "changes": changes, "rescues": _rescues, "taken": _cars, "stars": _main.wanted.stars, "people": get_tree().get_node_count_in_group(&"npc"),
		"cars": get_tree().get_node_count_in_group(&"traffic") + get_tree().get_node_count_in_group(&"highway_traffic"), "nodes": get_tree().get_node_count(),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"frames": _frames, "hitches": _hitches}))
	print("CENSUS %s %s" % [stretch, JSON.stringify(_census())])
	for one in _each:
		one.say(stretch, maxi(_frames.size(), 1))


## Is this the step that comes to `when`?
static func _is_now(when: float, gone: float, step: float) -> bool:
	return gone >= when and gone - step < when


## How many blocks of the city stand in full, and how many of those wanted do not yet.
func _blocks() -> Array:
	var city: Node3D = _main.city
	return [city.built_count(), city._wanted.size()] if city.has_method("wanting") else [0, 0]


## Is all of the city there that is wanted where you are?
func _is_built() -> bool:
	var city: Node3D = _main.city
	return not city.has_method("wanting") or (city._wanted.is_empty() and city._solid_wanted.is_empty() and city._making == null and city._making_solid == null)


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
		out["city"] = {"built": city.built_count(), "left": city._wanted.size(), "solid left": city._solid_wanted.size(), "far left": city._far_left.size(), "longest": city.longest_step}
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


## Until the page has taken its curtain away and the title is seen: nobody can press anything sooner.
func _curtain() -> void:
	while not JavaScriptBridge.eval("window.openville && openville.started > 0", true):
		await get_tree().process_frame


func _page_now() -> float:
	return float(JavaScriptBridge.eval("performance.now()", true)) if OS.has_feature("web") else float(Time.get_ticks_msec())


## (The page keeps a tally of its own by it: tests/web_pace.py.)
func _page_clock() -> float:
	return float(JavaScriptBridge.eval("window.mark ? mark() : performance.now()", true)) if OS.has_feature("web") else float(Time.get_ticks_msec())


# --- What nobody has made ready -----------------------------------------------------------

const NEW_LOOKS := ["one", "many", "see-through", "plain", "by a lamp", "in a searchlight", "by both", "in the sun", "in a shadow", "on the screen"]


## What is in no list anywhere (core/shader_warmth.gd) is there and right in the first picture it is in,
## however it is drawn: our engine makes programs when they are needed (tools/web_engine.patch), but
## never leaves anything out for want of one. tests/web_pace.py --new-looks reads what this prints.
func _new_looks() -> void:
	var eye := Camera3D.new()
	eye.environment = Environment.new()
	eye.environment.background_mode = Environment.BG_COLOR
	eye.environment.background_color = Color.BLACK
	eye.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	add_child(eye)
	eye.make_current()
	for what: String in NEW_LOOKS:
		await get_tree().process_frame
		var made := Node3D.new()
		add_child(made)
		var should := _new_look(what, made)
		await RenderingServer.frame_post_draw
		var picture := get_viewport().get_texture().get_image()
		var seen := picture.get_pixelv(picture.get_size() / 2)
		var right := (seen.r > 0.2) == (should.r > 0.5) and (seen.g > 0.2) == (should.g > 0.5) and (seen.b > 0.2) == (should.b > 0.5)
		print("NEW_LOOK %s %s: %s, should be %s" % ["PASS" if right else "FAIL", what, seen.to_html(false), should.to_html(false)])
		made.queue_free()
	print("PACE_DONE")
	get_tree().quit()


## Puts it into `made`, in front of the camera; returns what color it should have there, each part of
## it all or nothing. Every one has a shader of its own that the engine has not seen before.
func _new_look(what: String, made: Node3D) -> Color:
	var color := Color.from_hsv(NEW_LOOKS.find(what) % 6 / 6.0, 1.0, 1.0)
	var lit := what.begins_with("by") or what.begins_with("in ")
	var shader := Shader.new()
	shader.code = "shader_type %s;\n%s\nvoid fragment() { %s = vec%s; }" % (
			["canvas_item", "", "COLOR", "4(%.1f, %.1f, %.1f, 1.0)" % [color.r, color.g, color.b]] if what == "on the screen" else
			["spatial", "" if lit else "render_mode unshaded;", "ALPHA = 0.95; ALBEDO" if what == "see-through" else "ALBEDO", "3(%.1f, %.1f, %.1f)" % [color.r, color.g, color.b]])
	var material: Material = ShaderMaterial.new()
	material.shader = shader
	if what == "on the screen":
		var sheet := ColorRect.new()
		sheet.size = get_viewport().get_visible_rect().size
		sheet.material = material
		made.add_child(sheet)
		return color
	if what == "plain":
		material = StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = color
		material.grow = true
		material.uv1_triplanar = true
		material.disable_fog = true
	var wall := QuadMesh.new()
	wall.size = Vector2.ONE * 6.0
	wall.material = material
	var one: GeometryInstance3D
	if what == "many":
		one = MultiMeshInstance3D.new()
		one.multimesh = MultiMesh.new()
		one.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		one.multimesh.mesh = wall
		one.multimesh.instance_count = 1
		one.multimesh.set_instance_transform(0, Transform3D())
	else:
		one = MeshInstance3D.new()
		one.mesh = wall
	one.position.z = -4.0
	made.add_child(one)
	if what == "by a lamp" or what == "by both":
		var lamp := OmniLight3D.new()
		lamp.omni_range = 12.0
		lamp.light_energy = 6.0
		made.add_child(lamp)
	if what == "in a searchlight" or what == "by both":
		var beam := SpotLight3D.new()
		beam.spot_range = 12.0
		beam.light_energy = 6.0
		made.add_child(beam)
	if what == "in the sun" or what == "in a shadow":
		var sun := DirectionalLight3D.new()
		sun.basis = Basis.looking_at(Vector3(-1, 0, -1))
		sun.light_energy = 2.0
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 20.0
		made.add_child(sun)
	if what == "in a shadow":
		var between := MeshInstance3D.new()
		between.mesh = BoxMesh.new()
		between.mesh.material = material
		between.position = Vector3(2, 0, -2)
		made.add_child(between)
		return Color.BLACK
	return color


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
	_rest = {"put off": (_put_off_until - _process_until) / 1000, "freeing": (_freed_until - _put_off_until) / 1000, "nodes gone": _went}


func _on_drawn() -> void:
	_took[4] = Time.get_ticks_usec() - _draw_from
	if _measuring:
		_drawn = _what_is_seen()


## When this picture was begun (us), and where in it are (m): the camera, you or what you
## drive, a car of the traffic that is seen (one behind the camera is moved only every so
## often), somebody on foot and an animal. By these tests/web_pace.py tells how evenly things move.
func _what_is_seen() -> Array:
	var you: Node3D = _player.vehicle if _player.vehicle else _player
	var camera: Camera3D = _main.camera_rig._camera
	if not is_instance_valid(_other) or not _other.is_inside_tree() or not camera.is_position_in_frustum(_other.global_position) or Engine.get_process_frames() % 60 == 0:
		_other = null
		var near := 60.0
		for car: Node3D in get_tree().get_nodes_in_group(&"on_wheels"):
			var off := car.global_position.distance_to(you.global_position)
			if car != you and off < near and absf(car.get("speed")) > 3.0 and camera.is_position_in_frustum(car.global_position):
				near = off
				_other = car
	var out := [_began]
	for one: Node3D in [camera, you, _other]:
		var at := one.global_position if one else Vector3.ZERO
		if one != null and one != camera and one.get("_model"):  # (what is drawn of it: core/onward.gd)
			at += (one._model.global_position - at) * Vector3(1, 0, 1)
		out.append_array([snappedf(at.x, 0.0001), snappedf(at.y, 0.0001), snappedf(at.z, 0.0001)])
	out.append_array([_number(you), _number(_other)])
	for k in 2:
		if not is_instance_valid(_walkers[k]) or not _walkers[k].is_inside_tree() or not camera.is_position_in_frustum(_walkers[k].global_position) or Engine.get_process_frames() % 60 == 0:
			_walkers[k] = _nearest([&"npc", &"animal"][k], camera)
		var one: Node3D = _walkers[k]
		var at := one.global_position if one else Vector3.ZERO
		out.append_array([snappedf(at.x, 0.0001), snappedf(at.y, 0.0001), snappedf(at.z, 0.0001), _number(one)])
	return out


## The nearest of these that is seen, no further off than 30 m. (Not looked for in every picture.)
func _nearest(group: StringName, camera: Camera3D) -> Node3D:
	if Engine.get_process_frames() % 10 != 0:
		return null
	var out: Node3D = null
	var near := 30.0
	for one: Node3D in get_tree().get_nodes_in_group(group):
		var off := one.global_position.distance_to(camera.global_position)
		if off < near and one.visible and camera.is_position_in_frustum(one.global_position):
			near = off
			out = one
	return out


static func _number(one: Node3D) -> int:
	return one.get_instance_id() % 1000003 if one else 0



## The frame before this one is over: written down, and everything back to nothing.
func _new_frame(now: int) -> void:
	if _measuring and _began > 0:
		var work := 0
		for part in _took:
			work += part
		_frames.append([now - _began, _last_steps] + Array(_took) + [_added] + _drawn)
		if work > 30000:
			_hitches.append([_frames.size() - 1, _who_was_added, _who_took(), _rest])
	for one in _each:
		one.just_now.clear()
	_began = now
	_took.fill(0)
	_added = 0
	_went = 0
	_who_was_added = {}


## Script -> ms, those that took one or more of the picture that is over.
func _who_took() -> Dictionary:
	var out := {}
	for one in _each:
		for who: String in one.just_now:
			if one.just_now[who] >= 1000:
				out[who + (" (steps)" if one.in_steps else "")] = snappedf(one.just_now[who] / 1000.0, 0.1)
	return out


var _last_steps := 0


func _process(delta: float) -> void:
	_last_steps = _steps
	_steps = 0
	if _measuring and not is_nan(_look_to):
		# (A hand turns the camera from picture to picture, not in the game's steps.)
		_main.camera_rig.yaw = lerp_angle(_main.camera_rig.yaw, _look_to, 1.0 - pow(0.9, delta * 60.0))


func _on_added(node: Node) -> void:
	if node.name == GOING:
		return
	_added += 1
	if _measuring:
		var script: Script = node.get_script()
		var who := script.resource_path.get_file() if script else node.get_class()
		_who_was_added[who] = int(_who_was_added.get(who, 0)) + 1


# --- The route ----------------------------------------------------------------------------

## A drive goes by the clock: how far along the way it has come after so many steps is the
## same in every build and on every machine, whatever the traffic lets through. The car is
## driven after that place as a player would, and put there where it has lost it.
const CRUISE := 15.0  # m/s, and round a corner:
const CORNER := 7.0
const LOST := 16.0  # m behind
var _starts := Transform3D()  # where the drive goes on
var _past := 0  # the point of the line the clock went by last
var _into := 0.0  # m from there
var _came := 0.0  # m in this stretch


func _go_on() -> void:
	if GameState.health < 50.0:
		GameState.heal(GameState.MAX_HEALTH)
	if _stars > 0 and _main.wanted.stars < _stars:
		_main.wanted._set_stars(_stars)
	if _targets.is_empty():
		return
	if _stars == 0 and _main.wanted.stars > 0:
		_main.wanted.clear()  # (whether the drive hits somebody is luck, and with the police after you it is another drive)
	if _on_foot:
		_walk()
	else:
		_drive()


func _walk() -> void:
	var at := _player.global_position
	while _next < _line.size() and _flat(at, _line[_next]) < 2.0:
		_next += 1
	if _next >= _line.size():
		_wait -= 1
		if _wait <= 0:
			_target += 1
			_line = _main.ways_on_foot.route(at, _targets[_target % _targets.size()])
			_next = 0
			_wait = Engine.physics_ticks_per_second / 2
		return
	_look_to = _yaw(at, _line[_next])
	Input.action_press("move_forward")


func _drive() -> void:
	var pace := _clock()
	if _player.vehicle == null:
		_take_a_car()
	var car: Node3D = _player.vehicle
	if car.health < 60.0:
		car.repair()  # (whether it lives through the chase is luck, and another car another drive)
	var at := car.global_position
	var speed := absf(car.speed)
	while _next < _line.size() - 1 and _flat(at, _line[_next]) < 5.0 + speed * 0.35:
		_next += 1
	if _flat(at, _starts.origin) > LOST and _is_free(_starts.origin, car):
		_rescues += 1
		_put_on_the_way(car, pace)
		return
	if _line.is_empty():
		return
	var off := angle_difference(car.rotation.y, _yaw(at, _line[_next]))
	Input.action_press("move_left", clampf(off * 2.0, 0.0, 1.0))
	Input.action_press("move_right", clampf(-off * 2.0, 0.0, 1.0))
	var ahead := -_starts.basis.z.dot(_starts.origin - at)
	var want := lerpf(FAST, CORNER, clampf(absf(off) / 1.2, 0.0, 1.0))
	want = clampf(pace + ahead * 0.8, 0.0, want)
	Input.action_press("move_forward", 1.0 if speed < want else 0.0)
	Input.action_press("move_back", 1.0 if speed > want + 3.0 else 0.0)


## One step along the way. How fast it goes there (m/s).
func _clock() -> float:
	for again in _targets.size():  # (where one leads nowhere, the next)
		if _past + 3 < _line.size():
			break
		_plan()
	if _past + 3 >= _line.size():
		return 0.0
	var going := _yaw(_line[_past], _line[_past + 1])
	var bend := 0.0
	var seen := -_into
	for k in range(_past + 1, _line.size() - 1):
		seen += _flat(_line[k - 1], _line[k])
		if seen > CRUISE:
			break
		bend = maxf(bend, absf(angle_difference(going, _yaw(_line[k], _line[k + 1]))))
	var pace := lerpf(CRUISE, CORNER, clampf(bend / 1.2, 0.0, 1.0))
	_into += pace / Engine.physics_ticks_per_second
	_came += pace / Engine.physics_ticks_per_second
	while _past + 2 < _line.size() and _into >= _flat(_line[_past], _line[_past + 1]):
		_into -= _flat(_line[_past], _line[_past + 1])
		_past += 1
	var from := _line[_past]
	var to := _line[_past + 1]
	_starts = Transform3D(Basis(Vector3.UP, _yaw(from, to)), from.lerp(to, clampf(_into / maxf(_flat(from, to), 0.01), 0.0, 1.0)))
	return pace


## On to the next place, from the end of the way there is.
func _plan() -> void:
	_target += 1
	var end := _line[-1] if _line else _starts.origin
	var heading := end - _line[-2] if _line.size() > 1 else -_starts.basis.z
	for point in _main.lanes.route(_main.lanes.lane_for(end, heading), end, _targets[_target % _targets.size()]):
		if _line.is_empty() or _flat(_line[-1], point) > 0.3:
			_line.append(point)


## No other car there: put into one, it would be thrown who knows where.
func _is_free(at: Vector3, car: Node3D) -> bool:
	for group: StringName in [&"on_wheels", &"vehicle"]:
		for other: Node3D in get_tree().get_nodes_in_group(group):
			if other != car and _flat(other.global_position, at) < 6.0:
				return false
	return true


func _put_on_the_way(car: Node3D, pace: float) -> void:
	car.global_position = _starts.origin + Vector3.UP * 0.5
	car.rotation.y = _starts.basis.get_euler().y
	car.speed = pace
	car.velocity = -_starts.basis.z * pace
	_next = _past + 1


func _take_a_car() -> void:
	if _player.vehicle == null:
		_player.enter_vehicle(_main.spawn_taken_vehicle(CAR, _starts.origin + Vector3.UP * 0.3, _starts.basis.get_euler().y))
		_cars += 1
	_put_on_the_way(_player.vehicle, CRUISE)


static func _yaw(from: Vector3, to: Vector3) -> float:
	return atan2(from.x - to.x, from.z - to.z)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
