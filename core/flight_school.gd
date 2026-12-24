extends Node3D
## The flying school at the airfield (region "world.airfield.lessons"): a board on the
## clubhouse with its lessons, each flown in the school's own craft and measured by one
## number: the runway it took, how far off the mark, how long. Less is better, and says
## which medal it was. A lesson can be tried again at once; a craft broken in one costs
## nothing but the lesson. What you learn is the skill of flying (core/skills.gd).
##
## A lesson:
##   "id", "name", "brief"  the last two in each language
##   "vehicle"   what is flown (none: you jump)
##   "starts"    "runway" (standing), "air" or "stand" (on its skids)
##   "at"        [x, y, z] on the airfield's yard, "way" it looks: 1 along the runway, -1 back
##   "speed", "lever", "dead"  how it is flying when it starts in the air ("dead": engine out)
##   "steps"     what there is to do (core/lesson_steps.gd)
##   "limit"     seconds, if there is a hurry
##   "score"     "run" (m of runway), "off" (m off the mark) or "time" (s)
##   "medals"    the most of it for [gold, silver, bronze]

signal finished(lesson: String, medal: String, score: float)

const Objective := preload("res://core/objective.gd")
const Steps := preload("res://core/lesson_steps.gd")
const Airfield := preload("res://core/airfield.gd")
const MissionThing := preload("res://core/mission_thing.gd")
const MissionMarker := preload("res://core/mission_marker.gd")
const Parachute := preload("res://core/parachute.gd")

const RING := 15.0
const MEDALS := ["bronze", "silver", "gold"]
const PAYS := {"": 0, "bronze": 100, "silver": 250, "gold": 500}
const TEACHES := {"": 1.0, "bronze": 5.0, "silver": 9.0, "gold": 14.0}
## Further than this from the field (m) you are on your own.
const AWAY := 2200.0
const ON_A_PAGE := 4
const BOARD := "bayport.plan_board"
const BOARD_AT := Vector3(6.1, 0.0, -3.66)
const RACK_AT := Vector3(9.3, 0.0, -4.4)
const RACK := {"parts": [
	{"type": "cylinder", "size": [0.09, 2.1, 0.09], "offset": [0, 1.05, 0.22], "color": "trunk", "material": "wood"},
	{"type": "rounded", "size": [1.1, 0.12, 0.08], "radius": 0.03, "offset": [0, 1.9, 0.2], "color": "trunk", "material": "wood"},
	{"type": "rounded", "size": [0.36, 0.5, 0.2], "radius": 0.08, "offset": [-0.3, 1.52, 0.06], "color": "navy", "material": "cloth"},
	{"type": "rounded", "size": [0.3, 0.16, 0.06], "radius": 0.028, "offset": [-0.3, 1.62, -0.05], "color": "orange", "material": "cloth"},
	{"type": "rounded", "size": [0.36, 0.5, 0.2], "radius": 0.08, "offset": [0.3, 1.52, 0.06], "color": "teal_dark", "material": "cloth"},
	{"type": "rounded", "size": [0.3, 0.16, 0.06], "radius": 0.028, "offset": [0.3, 1.62, -0.05], "color": "yellow", "material": "cloth"}]}

var world: Node
var airfield: Airfield
var parachute: Parachute
var lessons: Array = []
## lesson id -> the medal, and the best of its number.
var medals := {}
var best := {}
## The one under way ({}: none), what it is flown in, and its numbers so far.
var lesson: Dictionary = {}
var craft: Node3D
var run_used := 0.0
var off := INF
var time := 0.0
## For the card (core/mission_card.gd): what to do, and the clock.
var task := ""
var time_left := -1.0

var _objective := Objective.new()
var _board: Node3D
var _marker: MissionMarker
var _rings: Array[MeshInstance3D] = []
var _back := Transform3D()
var _ran_from := Vector3.INF
var _count := 0
var _had_pack := false
var _crashed := false


func setup(p_world: Node) -> void:
	world = p_world
	airfield = world.get_node("Airfield")
	parachute = world.get_node("Parachute")
	lessons = airfield.cfg.get("lessons", [])
	set_physics_process(not lessons.is_empty())
	if lessons.is_empty():
		return
	world.get_node("Missions").guest = self
	_objective.ended.connect(_ended)
	_board = MissionThing.new()
	add_child(_board)
	_board.setup(Content.items[BOARD]["model"], airfield.yard.global_transform * Transform3D(Basis.IDENTITY, Airfield.CLUBHOUSE + BOARD_AT))
	_board.when = func() -> bool: return lesson.is_empty() and world.wanted.stars == 0
	_board.used.connect(show_lessons)
	var rack := MissionThing.new()
	add_child(rack)
	rack.setup(RACK, airfield.yard.global_transform * Transform3D(Basis.IDENTITY, Airfield.CLUBHOUSE + RACK_AT))
	rack.when = func() -> bool: return not parachute.packed
	rack.used.connect(func() -> void:
		parachute.packed = true
		Audio.play_at("sounds/pick_up.wav", rack.global_position, -6.0)
		GameState.notify(Content.t("parachute_taken")))
	_marker = MissionMarker.new()
	_marker.visibility_range_end = 1500.0
	add_child(_marker)
	_marker.show_at(Vector3.INF, 1.0)


func save() -> Dictionary:
	return {"medals": medals, "best": best} if not medals.is_empty() else {}


func restore(data: Dictionary) -> void:
	if not lesson.is_empty():
		_clear_away()
	medals = {}
	best = {}
	for one: Dictionary in lessons:
		var medal: Variant = data.get("medals", {}).get(one["id"])
		if medal in MEDALS:
			medals[one["id"]] = medal
			best[one["id"]] = float(data.get("best", {}).get(one["id"], one["medals"][2]))


## For the list of all there is to do (core/completion.gd).
func tally() -> Array[Dictionary]:
	var done := 0
	for one: Dictionary in lessons:
		done += MEDALS.find(medals.get(one["id"], "")) + 1
	return [{"name": "tally_flying", "sign": &"airfield", "done": done, "of": lessons.size() * MEDALS.size(), "weight": 5.0}]


## (What is under way here is not kept.)
func may_save() -> bool:
	return lesson.is_empty()


## Where it wants you, for the map and the way there.
func goal() -> Vector3:
	return _objective.goal() if not lesson.is_empty() else Vector3.INF


func share() -> float:
	return -1.0


# --- The board ----------------------------------------------------------------------------

func show_lessons(page := 0) -> void:
	var options := []
	var picks: Array[Callable] = []
	for one: Dictionary in lessons.slice(page * ON_A_PAGE, (page + 1) * ON_A_PAGE):
		var medal := String(medals.get(one["id"], ""))
		var how := Content.t("medal_" + medal) + ", " + measured(one, best[one["id"]]) if medal != "" else Content.t("school_new")
		options.append({"text": one["name"], "detail": {"en": how}})
		picks.append(brief.bind(one))
	if lessons.size() > ON_A_PAGE:
		options.append({"text": {"en": Content.t("school_more")}})
		picks.append(show_lessons.bind((page + 1) % ceili(float(lessons.size()) / ON_A_PAGE)))
	options.append({"text": {"en": Content.t("school_leave")}})
	picks.append(func() -> void: pass)
	_card().ask(Content.t("school_title", [airfield.name_of_it]), options, func(k: int) -> void: picks[k].call())


## What a lesson is about and what it takes, before it begins.
func brief(one: Dictionary) -> void:
	var takes := "%s  %s\n%s: %s   %s: %s   %s: %s" % [Content.words(one["brief"]), Content.t("school_by_" + one["score"]),
			Content.t("medal_gold"), measured(one, one["medals"][0]), Content.t("medal_silver"), measured(one, one["medals"][1]), Content.t("medal_bronze"), measured(one, one["medals"][2])]
	_card().ask(Content.words(one["name"]), [{"text": {"en": Content.t("school_begin")}, "detail": {"en": takes}}, {"text": {"en": Content.t("school_back")}}], func(k: int) -> void:
		if k == 0:
			_back = world.player.global_transform
			begin(one["id"])
		else:
			show_lessons(lessons.find(one) / ON_A_PAGE))


## A lesson's number in words: "120 m", "3.4 m", "41.2 s".
static func measured(one: Dictionary, value: float) -> String:
	if one["score"] == "time":
		return "%.1f s" % value
	return ("%.0f m" if value >= 10.0 else "%.1f m") % value


func _card() -> Control:
	return world.systems["missions"].card


# --- A lesson -----------------------------------------------------------------------------

func begin(id: String) -> void:
	if not lesson.is_empty():
		_clear_away()
	if _back == Transform3D():
		_back = world.player.global_transform
	for one: Dictionary in lessons:
		if one["id"] == id:
			lesson = one
	run_used = 0.0
	off = INF
	time = 0.0
	time_left = float(lesson.get("limit", -1.0))
	_ran_from = Vector3.INF
	_crashed = false
	_had_pack = parachute.packed
	var player: CharacterBody3D = world.player
	var at: Transform3D = airfield.on_the_runway(0.0, float(lesson["way"]))
	at.origin = airfield.yard.to_global(Content.vec3(lesson["at"]))
	if world.terrain:
		world.terrain.build_near_now(at.origin)
	var rig: Node3D = world.camera_rig
	if lesson.has("vehicle"):
		_count += 1
		craft = world.spawn_vehicle(lesson["vehicle"], at.origin, at.basis.get_euler().y, "lesson:%d" % _count)
		craft.taught = func(_hard: float) -> void: _crashed = true
		player.get_up()
		player.enter_vehicle(craft)
		if lesson["starts"] == "air":
			_in_the_air()
		if lesson["starts"] == "runway":
			_ran_from = craft.global_position
		craft.velocity.y = 0.0
	else:
		craft = null
		player.get_up()
		player.global_position = at.origin
		player.velocity = -at.basis.z * float(lesson.get("speed", 20.0)) + Vector3.DOWN * 10.0
		player.set_facing(at.basis.get_euler().y)
		parachute.packed = true
	rig.yaw = at.basis.get_euler().y
	rig.pitch = -0.2
	rig.snap_to_target()
	task = Content.words(lesson["brief"])
	_objective.start(lesson["steps"].map(func(step: Dictionary) -> Objective.Step: return Steps.make(self, step)))


func _in_the_air() -> void:
	if craft.has_method("_launch"):
		craft._launch(float(lesson.get("speed", 40.0)), 0.0 if lesson.get("dead", false) else float(lesson.get("lever", 0.7)))
		if lesson.get("dead", false):
			for engine: Dictionary in craft.engines:
				craft.hurt_engine(engine, 100.0)
				engine["spin"] = 0.0
	else:
		craft.spin = 1.0
		craft.landed = false


func _physics_process(delta: float) -> void:
	if lesson.is_empty():
		return
	time += delta
	if craft and _ran_from != Vector3.INF:
		run_used = Vector2(craft.global_position.x - _ran_from.x, craft.global_position.z - _ran_from.z).length()
		if airfield.yard.to_local(craft.global_position).y > 3.0:
			_ran_from = Vector3.INF
	var why := _over()
	if why != "":
		_objective.stop()
		_ended(why)
		return
	if time_left > 0.0:
		time_left = maxf(0.0, time_left - delta)
	_objective.tick(delta)


## Why the lesson cannot go on, whatever its step ("": it can).
func _over() -> String:
	var player: Node3D = world.player
	if time_left == 0.0:
		return "late"
	if lesson.has("vehicle"):
		if not is_instance_valid(craft) or _crashed or craft.wrecked or craft.sunk:
			return "crashed"
		if player.vehicle != craft:
			return "got_out"
	var at: Vector3 = (craft if craft else player).global_position
	return "away" if at.distance_to(airfield.yard.global_position) > AWAY else ""


func score() -> float:
	return {"run": run_used, "off": off, "time": time}[lesson["score"]]


## The medal for a number: less is better.
static func medal_for(one: Dictionary, value: float) -> String:
	for k in 3:
		if value <= float(one["medals"][k]):
			return MEDALS[2 - k]
	return ""


func _ended(why: String) -> void:
	if lesson.is_empty():
		return
	var one := lesson
	if why != "":
		_failed(one, Content.t("school_" + why) if why != "late" else Content.t("fail_late"))
		return
	var value := score()
	var medal := medal_for(one, value)
	finished.emit(one["id"], medal, value)
	if medal == "":
		_failed(one, Content.t("school_short", [measured(one, value), measured(one, one["medals"][2])]))
		return
	var before := String(medals.get(one["id"], ""))
	var better: bool = MEDALS.find(medal) > MEDALS.find(before)
	if better:
		medals[one["id"]] = medal
	best[one["id"]] = minf(value, best.get(one["id"], INF))
	var pay: int = PAYS[medal] - PAYS[before] if better else 0
	world.systems["skills"].practise(&"flying", TEACHES[medal] if better else TEACHES[""])
	_clear_away()
	_card().blink()
	if pay > 0:
		GameState.earn(pay)
	_card().done(Content.words(one["name"]), measured(one, value) + ("\n" + GameState.format_money(pay) if pay > 0 else ""), medal)


func _failed(one: Dictionary, said: String) -> void:
	_objective.stop()
	_card().ask(said, [{"text": {"en": Content.t("mission_retry")}}, {"text": {"en": Content.t("mission_leave")}}], func(k: int) -> void:
		var back := _back
		_clear_away()
		if k == 0:
			_back = back
			begin(one["id"])
		else:
			_card().blink())


## The craft gone, everything of the lesson put away, and you before the board again.
func _clear_away() -> void:
	_objective.stop()
	lesson = {}
	task = ""
	time_left = -1.0
	var player: CharacterBody3D = world.player
	if is_instance_valid(craft):
		if player.vehicle == craft:
			player.exit_vehicle()
		craft.queue_free()
	craft = null
	player.get_up()
	parachute.packed = _had_pack
	player.velocity = Vector3.ZERO
	if world.terrain:
		world.terrain.build_near_now(_back.origin)
	player.global_position = _back.origin + Vector3.UP * 0.05
	_back = Transform3D()
	world.camera_rig.snap_to_target()


# --- What shows the way -------------------------------------------------------------------

## A ring on the ground where to come down (Vector3.INF: none).
func mark(at: Vector3, radius: float) -> void:
	_marker.show_at(at, radius)
	if at != Vector3.INF:
		_marker.scale.y = 9.0


## A ring in the air: 0 is the one to fly through now, 1 the one after it.
func hang_ring(n: int, at: Vector3, way: Vector3) -> void:
	while _rings.size() < 2:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = RING - 0.5
		torus.outer_radius = RING + 0.5
		torus.rings = 48
		torus.ring_segments = 8
		ring.mesh = torus
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = Color(1.0, 0.62, 0.16) if _rings.is_empty() else Color(1.0, 0.93, 0.78, 0.45)
		glow.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if _rings.is_empty() else BaseMaterial3D.TRANSPARENCY_ALPHA
		ring.material_override = glow
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		_rings.append(ring)
	var one := _rings[n]
	one.visible = at != Vector3.INF
	if one.visible:
		one.global_transform = Transform3D(Basis.looking_at(way, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5), at)
