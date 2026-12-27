extends Node
## How much is drawn, kept to what this device can do without anyone choosing. STEPS is the
## whole of it, from an old phone to a good laptop; the game starts on the one the device
## looks like (starting_step) and from then on goes by how long its frames take (Judge).
##
## `--quality=low` and `--quality=high`, or the name of a step, hold it to one step, for
## pictures and measurements. Which materials are used is not decided here but by the
## renderer (Materials.high_quality): that cannot change while the game runs.

## pixels: at most this many are drawn in 3D (millions); the rest is scaled up, never the
##     text and the buttons
## msaa: Viewport.MSAA_*
## shadows: how far off things cast one (m), 0 for none, and a soft dark patch where they
##     stand instead (ground_shade.gd); shadow_size: of their map (pixels);
##     splits: DirectionalLight3D.SHADOW_* (whatever throws a shadow is drawn again for each
##     split it reaches: never more than two)
## detail: how far things are drawn (every visibility range), and changed for simpler ones
## blocks: how far off the houses of a city that comes and goes around you (city_stream.gd)
##     stand there in full (m), beyond it a plain stand-in with its windows painted on
##     (core/city_far.gd); solid: how far off they can be hit
## coarse: how far off a coarser version of the ground may be before it is not used (pixels)
## people, cars: how many of the region's are out in the streets
## animals: how many there may be about you, wherever you are (core/wildlife.gd)
## spares: whoever is far off does less often what they do (Screen.sparing)
## glow: light spills over bright edges; contact: soft shadow in corners (Forward+ only)
const STEPS: Array[Dictionary] = [
	{"name": "least", "pixels": 0.3, "msaa": Viewport.MSAA_DISABLED, "shadows": 0.0, "shadow_size": 1024, "splits": DirectionalLight3D.SHADOW_ORTHOGONAL,
		"detail": 0.45, "blocks": 55.0, "solid": 85.0, "coarse": 4.0, "people": 0.4, "cars": 0.4, "animals": 6, "spares": true, "glow": false, "contact": false},
	{"name": "phone", "pixels": 0.55, "msaa": Viewport.MSAA_DISABLED, "shadows": 0.0, "shadow_size": 1024, "splits": DirectionalLight3D.SHADOW_ORTHOGONAL,
		"detail": 0.6, "blocks": 75.0, "solid": 95.0, "coarse": 3.0, "people": 0.6, "cars": 0.6, "animals": 9, "spares": true, "glow": false, "contact": false},
	{"name": "browser", "pixels": 0.95, "msaa": Viewport.MSAA_2X, "shadows": 0.0, "shadow_size": 1024, "splits": DirectionalLight3D.SHADOW_ORTHOGONAL,
		"detail": 0.8, "blocks": 95.0, "solid": 130.0, "coarse": 2.0, "people": 0.85, "cars": 0.85, "animals": 13, "spares": true, "glow": true, "contact": false},
	{"name": "laptop", "pixels": 2.1, "msaa": Viewport.MSAA_2X, "shadows": 60.0, "shadow_size": 2048, "splits": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
		"detail": 1.0, "blocks": 160.0, "solid": 130.0, "coarse": 1.0, "people": 1.0, "cars": 1.0, "animals": 18, "spares": false, "glow": true, "contact": false},
	{"name": "full", "pixels": 4.1, "msaa": Viewport.MSAA_4X, "shadows": 100.0, "shadow_size": 4096, "splits": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
		"detail": 1.0, "blocks": 185.0, "solid": 130.0, "coarse": 1.0, "people": 1.0, "cars": 1.0, "animals": 22, "spares": false, "glow": true, "contact": true},
]
## What the two tiers by name mean: what a browser starts with, and everything.
const TIERS := {"low": 2, "high": 4}

const GroundShade := preload("res://core/ground_shade.gd")
const SunShade := preload("res://core/sun_shade.gd")
const Settings := preload("res://core/settings.gd")
const Screen := preload("res://core/screen.gd")
const SETTLED_PATH := "user://quality.cfg"
## Pictures a second where the device cannot keep up with more.
const HALF := 30
## The page learns how fast the screen is by watching it, and the window may be moved to
## another one: how often to ask again (s).
const PACE_EVERY := 5.0
## Nobody is taken off the street this near the camera (m).
const UNSEEN := 95.0


## Which step to be on, by nothing but how long frames took, so it can be checked without
## drawing any. Frames are added up by the second, and the worst one of a second is left
## out: a single hitch says nothing about the usual frame.
class Judge:
	## Down when this many seconds in a row were slow: a short spike is not worth a change.
	const SLOW_SECONDS := 4
	## Slow is a frame that takes this many times as long as it should, on time one that
	## takes no more than that many. In between, nothing changes.
	const SLOW := 1.2
	const ON_TIME := 1.06
	## Up after this many good seconds, and four times as many each time that was too much.
	const PATIENCE := 20.0
	const LONGEST_PATIENCE := 3600.0
	## After a change the first second is not counted: everything is made anew in it.
	const SETTLE := 1.0
	## Longer than this and it was no frame: the tab was in the background.
	const AWAY := 1.0

	var step: int
	var _highest: int
	var _should_take: float
	var _patience := PATIENCE
	var _climbed := false  # this step was tried from below, and has not proved itself yet
	var _good := 0.0
	var _slow := 0
	var _skip := SETTLE
	var _sum := 0.0
	var _worst := 0.0
	var _frames := 0

	func _init(p_step: int, highest: int, should_take: float) -> void:
		step = p_step
		_highest = highest
		_should_take = should_take

	## One frame that took this long (s). True when `step` has changed.
	func frame(took: float) -> bool:
		if took > AWAY:
			_forget()
			return false
		if _skip > 0.0:
			_skip -= took
			return false
		_sum += took
		_worst = maxf(_worst, took)
		_frames += 1
		if _sum < 1.0 or _frames < 3:
			return false
		var usual := (_sum - _worst) / (_frames - 1)
		_sum = 0.0
		_worst = 0.0
		_frames = 0
		if usual > _should_take * SLOW:
			_slow += 1
			_good = maxf(0.0, _good - 4.0)
		else:
			_slow = 0
			_good += 1.0 if usual < _should_take * ON_TIME else 0.0
		if _slow >= SLOW_SECONDS and step > 0:
			if _climbed:
				_patience = minf(_patience * 4.0, LONGEST_PATIENCE)
			return _go(step - 1, false)
		if _good >= _patience:
			if step < _highest:
				return _go(step + 1, true)
			_climbed = false
		return false

	## On the lowest step, and still slow: only fewer pictures will help.
	func beaten() -> bool:
		return step == 0 and _slow >= SLOW_SECONDS

	func _go(to: int, climbed: bool) -> bool:
		step = to
		_climbed = climbed
		_forget()
		return true

	func _forget() -> void:
		_good = 0.0
		_slow = 0
		_skip = SETTLE
		_sum = 0.0
		_worst = 0.0
		_frames = 0


var step := TIERS["high"] as int
## Held to one step: asked for on the command line, or nothing is drawn (headless).
var held := false

## Half as many pictures a second as the device could show, evenly apart: for one that
## cannot keep up even on the lowest step. From there it may climb the steps again.
var halved := false

var _judge: Judge
var _world: Node
var _sun: DirectionalLight3D
var _environment: Environment
var _last_frame := 0
## Things that have come into the world since the last frame, for their visibility range.
var _new: Array = []  # (some may be gone again by then)
var _indoors: Array[Node] = []  # people taken off the street
var _count_timer := 0.0
var _pace_timer := PACE_EVERY


## What the device looks like it can do. `device`: {strong (not the renderer for phones
## and browsers), integrated (graphics on the processor, not Apple's), browser, handheld,
## cores}. `settled`: the step it was on when it was last played on, or -1.
static func starting_step(device: Dictionary, settled := -1) -> int:
	if settled >= 0 and settled < STEPS.size():
		return settled
	if device.get("handheld", false):
		return 0 if int(device.get("cores", 8)) <= 4 else 1
	if device.get("browser", false):
		return 2
	return 3 if not device.get("strong", true) or device.get("integrated", false) else 4


## The step that `--quality=` asks for, or -1.
static func asked_for(args: PackedStringArray) -> int:
	for arg in args:
		if arg.begins_with("--quality="):
			var wanted := arg.trim_prefix("--quality=")
			return TIERS[wanted] if TIERS.has(wanted) else named(wanted)
	return -1


## Which step has this name, or -1.
static func named(wanted: String) -> int:
	return STEPS.map(func(one: Dictionary) -> String: return one["name"]).find(wanted)


## How much of the window's size is drawn in 3D so as to stay within a step's pixels.
static func render_scale(window: Vector2, pixels: float) -> float:
	return clampf(sqrt(pixels * 1e6 / maxf(window.x * window.y, 1.0)), 0.25, 1.0)


## The step it is held to by hand, or -1.
static func _asked() -> int:
	var asked := asked_for(OS.get_cmdline_user_args())
	return asked if asked >= 0 else named(Settings.value("quality"))


## Tells a city that comes and goes around you what there is room for. Before begin() by
## the step this device is about to start on.
func fit_city(city: Node3D) -> void:
	var now := STEPS[step]
	if _world == null:
		var settled := ConfigFile.new()
		settled.load(SETTLED_PATH)
		if _asked() >= 0:
			now = STEPS[_asked()]
		elif DisplayServer.get_name() != "headless":
			now = STEPS[starting_step(_device(), int(settled.get_value("quality", "step", -1)))]
	city.fit(now["blocks"], now["solid"], now["detail"], now["shadows"] > 0.0)


## Once the world stands.
func begin(world: Node, sun: DirectionalLight3D, environment: Environment) -> void:
	_world = world
	_sun = sun
	_environment = environment
	var asked := _asked()
	held = asked >= 0 or DisplayServer.get_name() == "headless"
	if asked >= 0:
		step = asked
	elif not held:
		var settled := ConfigFile.new()
		settled.load(SETTLED_PATH)
		step = starting_step(_device(), int(settled.get_value("quality", "step", -1)))
		halved = bool(settled.get_value("quality", "halved", false))
	if not held:
		_start_judging()
	var shade := GroundShade.new()
	shade.name = "GroundShade"
	add_child(shade)
	shade.setup(world)
	if SunShade.wanted:
		var by_day := SunShade.new()
		add_child(by_day)
		by_day.setup(world)
	get_tree().node_added.connect(_on_node_added)
	get_tree().root.size_changed.connect(_fit_pixels)
	for thing in world.find_children("*", "GeometryInstance3D", true, false):
		_new.append(thing)
	apply()


func _start_judging() -> void:
	_judge = Judge.new(step, STEPS.size() - 1, _set_pace())


func _set_pace() -> float:
	return Screen.pace(mini(Screen.fastest(), HALF) if halved else Screen.fastest())


## The player's own choice (core/settings.gd): a step by name, kept whatever it costs, or
## "auto", which goes on by itself from the step it is on. Either way it starts again from
## all the pictures a second there can be.
func choose(wanted: String) -> void:
	halved = false
	_set_pace()
	if named(wanted) >= 0:
		hold(named(wanted))
	else:
		held = DisplayServer.get_name() == "headless"
		_start_judging()


static func _device() -> Dictionary:
	var cores := OS.get_processor_count()
	if OS.has_feature("web"):
		cores = int(JavaScriptBridge.eval("navigator.hardwareConcurrency || 4", true))  # (the engine says 2 at most there)
	return {
		"strong": RenderingServer.get_current_rendering_method() == "forward_plus",
		"integrated": RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU and not "Apple" in RenderingServer.get_video_adapter_vendor(),
		"browser": OS.has_feature("web"),
		"handheld": OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") or (OS.has_feature("web") and DisplayServer.is_touchscreen_available()),
		"cores": cores,
	}


## Goes to a step by hand (pictures, checks).
func hold(at: int) -> void:
	held = true
	step = at
	apply()


func apply() -> void:
	var now := STEPS[step]
	var view := get_viewport()
	view.msaa_3d = now["msaa"]
	view.mesh_lod_threshold = now["coarse"]
	Screen.sparing = now["spares"]
	_fit_pixels()
	_sun.shadow_enabled = now["shadows"] > 0.0
	if _sun.shadow_enabled:
		_sun.directional_shadow_max_distance = now["shadows"]
		_sun.directional_shadow_mode = now["splits"]
		RenderingServer.directional_shadow_atlas_set_size(now["shadow_size"], true)
	GroundShade.show_all(get_tree(), not _sun.shadow_enabled)
	_environment.glow_enabled = now["glow"]
	_environment.ssao_enabled = now["contact"] and Materials.high_quality
	if _world.terrain:
		_world.terrain.fit(now["detail"])
	for thing in get_tree().get_nodes_in_group(RANGED):
		_set_range(thing)
	if _comes_and_goes():
		fit_city(_world.city)
	for traffic: Node in [_world.traffic, _world.highway]:
		if traffic and not (_comes_and_goes() and traffic == _world.traffic):
			_ask_for_cars(traffic)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.openville && (openville.step = '%s')" % now["name"], true)


func _fit_pixels() -> void:
	var view := get_viewport()
	if view:
		view.scaling_3d_scale = render_scale(Vector2(get_tree().root.size), STEPS[step]["pixels"])


func _process(delta: float) -> void:
	if _world == null:
		return
	for thing: Variant in _new:
		if is_instance_valid(thing) and not thing.is_in_group(GroundShade.SHADES) and (thing.visibility_range_end > 0.0 or thing.visibility_range_begin > 0.0):
			thing.set_meta(RANGED, [thing.visibility_range_begin, thing.visibility_range_begin_margin, thing.visibility_range_end, thing.visibility_range_end_margin])
			thing.add_to_group(RANGED)
			_set_range(thing)
	_new.clear()
	var now := Time.get_ticks_usec()
	# (Not by the title, which is quicker to draw than the streets.)
	if _judge and not held and _last_frame > 0 and not _world.systems["menu"].is_open():
		if _judge.frame((now - _last_frame) / 1e6):
			step = _judge.step
			apply()
			_remember()
		elif _judge.beaten() and not halved and Screen.fastest() > HALF:
			halved = true
			_start_judging()
			_remember()
	_last_frame = now
	if _world.systems["menu"].is_played() and Engine.time_scale >= 1.0:  # (slowed, a picture has fewer steps to take)
		Screen.played(_is_quiet(_world.player))
	_pace_timer -= delta
	if _pace_timer <= 0.0 and OS.has_feature("web"):
		_pace_timer = PACE_EVERY
		var was := Screen.between
		if absf(_set_pace() / was - 1.0) > 0.05 and _judge:
			_start_judging()
	_count_timer -= delta
	if _count_timer <= 0.0:
		_count_timer = 1.0
		if not _comes_and_goes():
			_count_people()
			_count_cars()


## Nothing is under way that another number of steps could spoil: no jump, fall, slide or crash.
static func _is_quiet(player: CharacterBody3D) -> bool:
	var car: Node3D = player.vehicle
	if car == null:
		return player.is_on_floor() and not player.thrown and not player.busy and player.sliding <= 0.0 and player.rolling <= 0.0 and player.getting_in.is_empty()
	return car.on_ground and car._crash_cool <= 0.0 and not (car.handling and car.handling.sliding)


func _remember() -> void:
	var settled := ConfigFile.new()
	settled.set_value("quality", "step", step)
	settled.set_value("quality", "halved", halved)
	settled.save(SETTLED_PATH)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for person in _indoors:
			if is_instance_valid(person):
				person.free()


# --- How far things are drawn -------------------------------------------------------------

## Everything with a visibility range, with the range it was made with as meta.
const RANGED := &"seen_within"
## Meta: a distance at which it is swapped for a simpler version whatever the step, because
## any nearer you would see the simple one right in front of you.
const SWAPS_AT := &"swaps_at"


func _on_node_added(node: Node) -> void:
	if node is GeometryInstance3D and not node.has_meta(RANGED):
		_new.append(node)  # (looked at next frame: its range may be set after it is added)


func _set_range(thing: GeometryInstance3D) -> void:
	var detail: float = STEPS[step]["detail"]
	var made: Array = thing.get_meta(RANGED)
	var kept: float = thing.get_meta(SWAPS_AT, -1.0)
	thing.visibility_range_begin = made[0] * (1.0 if made[0] == kept else detail)
	thing.visibility_range_begin_margin = made[1] * detail
	thing.visibility_range_end = made[2] * (1.0 if made[2] == kept else detail)
	thing.visibility_range_end_margin = made[3] * detail


# --- How many are out ---------------------------------------------------------------------

## In a city that is there only around you, so are its people and cars: how many this step
## has room for is asked by core/population.gd.
func _comes_and_goes() -> bool:
	return _world.city != null and _world.city.has_method("settle")


## The region's pedestrians that this step has no room for go in while nobody is looking,
## and come out again, where they were, when there is.
func _count_people() -> void:
	var out: Array[Node] = _world.npc_root.get_children().filter(func(p: Node) -> bool: return p.get("role") == &"pedestrian")
	var too_many := out.size() - ceili((out.size() + _indoors.size()) * float(STEPS[step]["people"]))
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	for person: Node3D in out:
		if too_many <= 0:
			break
		if person.state == "walk" and not person.is_crossing() and _unseen(person, camera):
			_world.npc_root.remove_child(person)
			_indoors.append(person)
			too_many -= 1
	for person: Node3D in _indoors.duplicate():
		if too_many >= 0:
			break
		if camera.global_position.distance_to(person.position) > UNSEEN:
			_indoors.erase(person)
			_world.npc_root.add_child(person)
			too_many += 1


static func _unseen(thing: Node3D, camera: Camera3D) -> bool:
	return camera.global_position.distance_to(thing.global_position) > UNSEEN


## How many cars the region asks for, less what this step has no room for.
func _ask_for_cars(traffic: Node) -> void:
	var streets: bool = traffic == _world.traffic
	if not traffic.has_meta("asked_for"):
		if STEPS[step]["cars"] == 1.0:
			return
		traffic.set_meta("asked_for", int(traffic.settings.get("count", 0)) if streets else traffic.count)
		if streets:
			traffic.settings = traffic.settings.duplicate()  # (it was the region's own)
	var count := roundi(int(traffic.get_meta("asked_for")) * float(STEPS[step]["cars"]))
	if streets:
		traffic.settings["count"] = count
	else:
		traffic.count = count


## One car too many in the streets a second is gone, once it is out of sight. (Those
## between the towns come and go by themselves.)
func _count_cars() -> void:
	var traffic: Node = _world.traffic
	var camera := get_viewport().get_camera_3d()
	if camera == null or not traffic.has_meta("asked_for"):
		return
	var own: Array = traffic.cars().filter(func(c: Node) -> bool: return not c.police)
	if own.size() <= int(traffic.settings["count"]):
		return
	for car: Node3D in own:
		if _unseen(car, camera):
			traffic.retire(car)
			return
