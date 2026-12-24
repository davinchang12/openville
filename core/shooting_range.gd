extends Node3D
## The shooting range out of town (region "world.ranges": a yard, core/yard.gd): five lanes
## under a roof, a weapon on the bench of each, and plates that stand up, run along a rail
## or swing before a bank of earth. Pick up the weapon and they ask; pay, and it is yours for
## one round of it, with as many cartridges as you can use, while your own things wait.
##
## What comes when is worked out from the course (content/regions/<region>/range/) and never
## changes: whoever has shot one twice knows it. The nearer the middle of a plate, the more
## it counts; points are bronze, silver and gold, for each kind of weapon its own, and what
## you have shot makes the cartridges for that kind cheaper at the gun store, for good.
##
## A shot fired here is nobody's business (core/shots.gd, `free_ground`).

const Yard := preload("res://core/yard.gd")
const Shapes := preload("res://core/shapes.gd")
const Weapon := preload("res://core/weapon.gd")
const WeaponInHand := preload("res://core/weapon_in_hand.gd")
const MissionThing := preload("res://core/mission_thing.gd")
const CastMember := preload("res://core/cast_member.gd")
const Board := preload("res://core/score_board.gd")
const Style := preload("res://core/ui_style.gd")
const Gunplay := preload("res://core/gunplay.gd")
const HitVolumes := preload("res://core/hit_volumes.gd")

## A round is over, with so many points and a medal or "".
signal ended(id: String, points: int, medal: String)
signal changed

enum {IDLE, COUNTING, ON}

const MEDALS := ["bronze", "silver", "gold"]
## What a medal is worth the first time (what a lesser one has paid is off it), and what the
## cartridges of that kind cost from then on.
const PAYS := {"": 0, "bronze": 80, "silver": 220, "gold": 600}
const ROUNDS_COST := {"": 1.0, "bronze": 0.9, "silver": 0.75, "gold": 0.6}
## The yard: where the benches stand (z), how far apart the lanes are, and the bank (z).
const LINE := 21.0
const LANE := 5.0
const BANK := -32.0
## A plate, and what it counts by how near its middle it is hit (share of its radius).
const PLATE := 0.3
const COUNTS := [[0.34, 10], [0.7, 7], [1.08, 4]]
const HIGH := 1.45
const PLATES := 7
## Up, or down again, in so long (s).
const RISES := 0.22
const STEPS_BACK := 9.0
## A thumb is drawn to the nearest plate as it is to people (core/gunplay.gd).
const ASSIST := 0.13

var world: Node
var state := IDLE
var def: Dictionary = {}
var points := 0
var time := 0.0
## course id -> {"best": points, "medal"}
var records := {}

var _yard: Yard
var _board: Control
var _shots: Node3D
var _plates: Array[Node3D] = []
## What there is to come, in order: {"at" (s), "stays", "kind", "x", "far", "from", "plate"}
var _coming: Array[Dictionary] = []
var _next := 0
var _shown: Array[Dictionary] = []
var _hit := 0
var _count := 0.0
var _mine := {}  # what you carried, while you shoot with theirs


func setup(p_world: Node) -> void:
	world = p_world
	var gen: RefCounted = world.world_gen
	for cfg: Dictionary in world.region.get("world", {}).get("ranges", []):
		if _yard == null and gen != null and gen.roads != null and gen.roads.yards.has(cfg["yard"]):
			_build(gen.roads.yards[cfg["yard"]], gen, cfg)
	if _yard == null:
		return
	_board = Board.of(world)
	_shots = world.get_node("Shots")  # (started before this one: core/systems.gd)
	_shots.free_ground.append(_is_here)
	_shots.fired.connect(_on_fired)
	GameState.taken_out.connect(func(_how: String) -> void: _stop())


func save() -> Dictionary:
	return {"records": records.duplicate(true)} if not records.is_empty() else {}


func restore(data: Dictionary) -> void:
	_stop()
	records = (data.get("records", {}) as Dictionary).duplicate(true)
	changed.emit()


func may_save() -> bool:
	return state == IDLE


## An arrest: your own things are on you again before they are looked through.
func busted(_car: Node3D) -> String:
	_stop()
	return ""


func all() -> Array:
	var out := Content.kinds("range").values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["lane"]) < int(b["lane"]))
	return out


func medal_of(id: String) -> String:
	return String(records.get(id, {}).get("medal", ""))


## What a cartridge for a kind of weapon costs you, beside what it costs a stranger.
func rounds_cost(kind: String) -> float:
	for course: Dictionary in all():
		if course["class"] == kind:
			return ROUNDS_COST[medal_of(course["id"])]
	return 1.0


func signs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _yard:
		out.append({"sign": &"range", "at": _yard.global_position, "pin": &""})
	return out


func tally() -> Array[Dictionary]:
	var done := 0
	for course: Dictionary in all():
		done += MEDALS.find(medal_of(course["id"])) + 1
	return [{"name": "tally_range", "sign": &"range", "done": done, "of": all().size() * MEDALS.size(), "weight": 5.0}]


## Where you stand to shoot in a lane.
func stand_of(id: String) -> Transform3D:
	return _yard.global_transform * Transform3D(Basis.IDENTITY, Vector3(_lane_x(Content.kinds("range")[id]), Yard.UP, LINE + 1.1))


static func _lane_x(course: Dictionary) -> float:
	return (int(course["lane"]) - 2) * LANE


func _is_here(at: Vector3) -> bool:
	var here := _yard.to_local(at)
	return absf(here.x) < _yard.half.x and absf(here.z) < _yard.half.y


# --- What stands there ----------------------------------------------------------------------

func _build(place: Dictionary, gen: RefCounted, cfg: Dictionary) -> void:
	_yard = Yard.new()
	_yard.name = "Range"
	_yard.setup(place, Vector2(place["size"].x * 0.5 - 6.0, 8.0), gen)
	add_child(_yard)
	var half := _yard.half
	# Sand to shoot over, and the earth that stops it.
	_yard.block(Vector3(half.x * 2.0 - 1.0, 0.02, LINE - 0.5 - BANK), Vector3(0, Yard.UP + 0.01, (LINE - 0.5 + BANK) * 0.5), Color("a9936a"))
	_bank(Vector3(0, 0, BANK - 1.0), half.x * 2.0, 4.0, 4.8, 0.0)
	_bank(Vector3(-half.x + 1.6, 0, (LINE + BANK) * 0.5 - 1.0), LINE - BANK - 2.0, 2.4, 2.6, PI * 0.5)
	_bank(Vector3(half.x - 1.6, 0, (LINE + BANK) * 0.5 - 1.0), LINE - BANK - 2.0, 2.4, 2.6, PI * 0.5)
	for metres: float in [10.0, 20.0, 30.0, 40.0, 50.0]:
		for side: float in [-1.0, 1.0]:
			var at := Vector3(side * (half.x - 4.6), 0, LINE - metres)
			_yard.pole(at, at + Vector3(0, 1.0, 0), 0.07, Color("6d7479"))
			_yard.rounded(Vector3(0.9, 0.5, 0.06), 0.03, at + Vector3(0, 1.15, 0), Color("f1ead8"))
			_yard.words("%d" % metres, at + Vector3(0, 1.15, 0.045), 0.36, Color("30363b"))
	_roof()
	for course: Dictionary in all():
		_bench(course)
	_hut(cfg)
	_yard.floodlight(Vector3(-half.x + 3.0, 0, LINE - 3.0), 7.0, Vector3(0.6, 0, -1))
	_yard.floodlight(Vector3(half.x - 3.0, 0, LINE - 3.0), 7.0, Vector3(-0.6, 0, -1))
	_yard.finish()
	for k in PLATES:
		_plates.append(_plate())
	world.landmarks.append({"name": Content.words(cfg["name"]).to_upper(), "role": "range", "pos": _yard.global_position, "yaw": _yard.rotation.y})


## A long heap of earth: rounded, not quite even, and solid enough to stop anything.
func _bank(at: Vector3, long: float, wide: float, high: float, turn: float) -> void:
	const STEPS := 12
	const AROUND := 9
	var rings: Array[PackedVector3Array] = []
	for k in STEPS + 1:
		var z := lerpf(-long * 0.5, long * 0.5, float(k) / STEPS)
		var ends := smoothstep(0.0, 0.12, minf(float(k), float(STEPS - k)) / STEPS + 0.03)
		var up := high * ends * (0.92 + 0.08 * sin(k * 2.3 + at.x))
		var ring := PackedVector3Array()
		for i in AROUND + 1:
			var a := PI * i / AROUND
			ring.append(Vector3(cos(a) * wide * (0.94 + 0.06 * sin(k * 1.7 + i)), pow(sin(a), 1.25) * up, z))
		rings.append(ring)
	var lying := Basis(Vector3.UP, turn + PI * 0.5)
	_yard.batch.put(Shapes.loft(rings), Transform3D(lying, at), Color("7d7a4d"), "paint")
	_yard.solid(Vector3(long, high * 0.55, wide * 1.1), at + Vector3(0, high * 0.27, 0), turn)
	_yard.solid(Vector3(long * 0.94, high * 0.4, wide * 0.5), at + Vector3(0, high * 0.7, 0), turn)


## Over the benches: posts, a beam, and a roof that rises towards the targets in one curve.
func _roof() -> void:
	var wide := LANE * 5.0 + 1.6
	for k in 6:
		var x := (k - 2.5) * LANE  # (between the lanes, out of everybody's sight)
		_yard.pole(Vector3(x, 0, LINE + 4.6), Vector3(x, 2.75, LINE + 4.6), 0.16, Color("5b4433"), "wood")
		_yard.pole(Vector3(x, 0, LINE - 1.0), Vector3(x, 3.35, LINE - 1.0), 0.16, Color("5b4433"), "wood")
		_yard.solid(Vector3(0.2, 2.8, 0.2), Vector3(x, 1.4, LINE + 4.6))
		_yard.solid(Vector3(0.2, 3.3, 0.2), Vector3(x, 1.65, LINE - 1.0))
	var rings: Array[PackedVector3Array] = []
	for x: float in [-wide * 0.5, wide * 0.5]:
		var ring := PackedVector3Array()
		for k in 9:
			var u := k / 8.0
			ring.append(Vector3(x, 2.72 + sin(u * PI * 0.62) * 0.86, lerpf(LINE + 5.6, LINE - 2.0, u)))
		for k in 9:
			var u := 1.0 - k / 8.0
			ring.append(Vector3(x, 2.6 + sin(u * PI * 0.62) * 0.86, lerpf(LINE + 5.6, LINE - 2.0, u)))
		rings.append(ring)
	_yard.batch.put(Shapes.loft(rings), Transform3D.IDENTITY, Color("9c4a34"), "metal")
	for k in 5:
		var at := Vector3((k - 2) * LANE, 3.12, LINE + 1.6)
		_yard.rounded(Vector3(1.5, 0.07, 0.24), 0.03, at, Color("3c4146"))
		_yard.batch.put(Shapes.rounded_box(Vector3(1.4, 0.03, 0.18), 0.01), Transform3D(Basis.IDENTITY, at + Vector3(0, -0.045, 0)), Color("f4f1e2"), "light", Yard.MeshBatcher.MAIN, Color(1.4, 1.3, 1.05))


## A lane: a bench with a mat, a board to either side, its number, and the weapon.
func _bench(course: Dictionary) -> void:
	var x := _lane_x(course)
	_yard.rounded(Vector3(3.4, 0.09, 0.75), 0.035, Vector3(x, 0.98, LINE), Color("8a6848"), "wood")
	_yard.rounded(Vector3(3.2, 0.82, 0.5), 0.05, Vector3(x, 0.5, LINE), Color("6b4f37"), "wood")
	_yard.rounded(Vector3(1.5, 0.02, 0.5), 0.008, Vector3(x, 1.035, LINE), Color("2f5a4a"), "cloth")
	_yard.solid(Vector3(LANE, 1.0, 0.75), Vector3(x, 0.5, LINE))
	for side: float in ([-1.0, 1.0] if int(course["lane"]) == 0 else [1.0]):
		_yard.rounded(Vector3(0.09, 2.0, 1.5), 0.04, Vector3(x + side * LANE * 0.5, 1.05, LINE + 0.1), Color("b39a72"), "wood")
		_yard.solid(Vector3(0.1, 2.0, 1.5), Vector3(x + side * LANE * 0.5, 1.05, LINE + 0.1))
	_yard.rounded(Vector3(1.9, 0.4, 0.05), 0.02, Vector3(x, 2.62, LINE + 4.55), Color("26343d"))
	_yard.words(Content.words(course["name"]).to_upper(), Vector3(x, 2.62, LINE + 4.6), 0.2, Color("f1ead8"))
	var lying := MissionThing.new()
	lying.setup({}, Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, PI * 0.5), Vector3(x, 1.08, LINE)))
	var model := WeaponInHand.model_of(course["weapon"])
	for part in model.get_children():
		if part is GeometryInstance3D:
			part.visibility_range_end = 45.0
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lying.add_child(model)
	lying.when = func() -> bool: return state == IDLE and world.wanted.stars == 0
	lying.used.connect(_ask.bind(course["id"]))
	_yard.add_child(lying)


## Where they sit: a small house with a porch, and the man who has the say.
func _hut(cfg: Dictionary) -> void:
	var at := Vector3(-_yard.half.x + 4.6, Yard.UP, LINE + 11.0)
	_yard.rounded(Vector3(6.4, 2.9, 4.6), 0.2, at + Vector3(0, 1.45, 0), Color("d9cba8"))
	_yard.solid(Vector3(6.4, 2.9, 4.6), at + Vector3(0, 1.45, 0))
	_yard.batch.put(Shapes.rounded_box(Vector3(2.4, 1.1, 0.1), 0.04), Transform3D(Basis(Vector3.UP, PI * 0.5), at + Vector3(3.2, 1.65, -0.8)), Color("4f6f86"), "window", Yard.MeshBatcher.MAIN, Color(0.95, 0.75, 0.45))
	_yard.block(Vector3(0.1, 2.1, 1.0), at + Vector3(3.2, 1.05, 1.4), Color("7a3326"))
	var rings: Array[PackedVector3Array] = []
	for z: float in [-2.7, 2.7]:
		var ring := PackedVector3Array()
		for k in 9:
			ring.append(Vector3(lerpf(4.6, -3.6, k / 8.0), 2.9 + sin(PI * k / 8.0) * 0.7, z))
		ring.append(Vector3(-3.6, 2.78, z))
		ring.append(Vector3(4.6, 2.78, z))
		rings.append(ring)
	_yard.batch.put(Shapes.loft(rings), Transform3D(Basis.IDENTITY, at), Color("9c4a34"), "metal")
	_yard.rounded(Vector3(0.1, 0.9, 5.2), 0.04, at + Vector3(3.3, 4.0, 0), Color("26343d"))
	_yard.words(Content.words(cfg["name"]).to_upper(), at + Vector3(3.36, 4.0, 0), 0.46, Color("f1ead8"), PI * 0.5)
	var keeper := CastMember.new()
	world.npc_root.add_child(keeper)
	keeper.cast_as("range_keeper", cfg["keeper"])
	keeper.place(_yard.global_transform * Transform3D(Basis(Vector3.UP, -PI * 0.5), at + Vector3(4.6, 0, 0.2)))
	keeper.ready_to_talk = true
	keeper.spoken_to.connect(func() -> void: GameState.say(keeper.display_name(), Content.t("range_keeper"), keeper))


## A plate on its stand, lying down until it is wanted: painted rings on steel, its foot a rail
## car, and over it, for one that swings, the frame it hangs from.
func _plate() -> Node3D:
	var foot := Node3D.new()
	foot.visible = false
	_yard.add_child(foot)
	var arm := Node3D.new()
	arm.name = "Arm"
	foot.add_child(arm)
	var batch := Yard.MeshBatcher.new()
	var face := Basis(Vector3.RIGHT, PI * 0.5)
	for ring: Array in [[1.0, 0.0, "e8e3d5"], [0.7, 0.004, "d3562f"], [0.34, 0.008, "f3d36b"]]:
		batch.put(Yard.MeshBatcher.unit_arrays("cylinder"), Transform3D(face * Basis.from_scale(Vector3(PLATE * 2.0 * ring[0], 0.03, PLATE * 2.0 * ring[0])), Vector3(0, 0, ring[1])), Color(ring[2]), "metal")
	batch.put(Yard.MeshBatcher.unit_arrays("cylinder"), Transform3D(Basis.from_scale(Vector3(0.06, HIGH - PLATE, 0.06)), Vector3(0, -(HIGH + PLATE) * 0.5, -0.03)), Color("565d62"), "metal")
	var plate := batch.build("Plate")
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plate.position.y = HIGH
	arm.add_child(plate)
	# (Something for a shot to stop at, and for the aim to fall on: from the muzzle to a point
	# far behind it, a shot would pass beside what is in the middle of the picture.)
	var steel := StaticBody3D.new()
	steel.name = "Steel"
	steel.collision_layer = 0
	steel.collision_mask = 0
	var round_ := CollisionShape3D.new()
	var disc := CylinderShape3D.new()
	disc.radius = PLATE
	disc.height = 0.04
	round_.shape = disc
	round_.basis = face
	steel.add_child(round_)
	plate.add_child(steel)
	batch = Yard.MeshBatcher.new()
	for side: float in [-1.0, 1.0]:
		batch.put(Yard.MeshBatcher.unit_arrays("cylinder"), Transform3D(Basis.from_scale(Vector3(0.09, 3.0, 0.09)), Vector3(side * 1.25, 1.5, -0.1)), Color("7b8187"), "metal")
	batch.put(Yard.MeshBatcher.unit_arrays("cylinder"), Transform3D(Basis(Vector3.BACK, PI * 0.5) * Basis.from_scale(Vector3(0.09, 2.6, 0.09)), Vector3(0, 3.0, -0.1)), Color("7b8187"), "metal")
	var frame := batch.build("Frame")
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	foot.add_child(frame)
	return foot


# --- A round --------------------------------------------------------------------------------

func _ask(id: String) -> void:
	var course: Dictionary = Content.kinds("range")[id]
	var medals: Dictionary = course["medals"]
	var said := Content.t("range_terms", [int(course["plates"]), int(medals["bronze"]), int(medals["silver"]), int(medals["gold"])])
	if records.has(id):
		said += "  " + Content.t("range_best", [int(records[id]["best"])])
	world.systems["missions"].card.ask(Content.words(course["name"]), [
		{"text": {"en": Content.t("range_enter", [GameState.format_money(int(course["fee"]))])}, "detail": {"en": said}},
		{"text": {"en": Content.t("game_no")}},
	], func(k: int) -> void:
		if k == 0:
			begin(id))


func begin(id: String) -> bool:
	var course: Dictionary = Content.kinds("range")[id]
	if not GameState.try_spend(int(course["fee"])):
		GameState.notify(Content.t("game_no_money"))
		return false
	def = course
	points = 0
	time = 0.0
	_hit = 0
	_next = 0
	_coming = what_comes(course)
	_take_theirs(course["weapon"])
	var player: Node3D = world.player
	var stand := stand_of(id)
	player.global_position = stand.origin + Vector3.UP * 0.05
	player.velocity = Vector3.ZERO
	player.set_facing(stand.basis.get_euler().y)
	world.camera_rig.yaw = stand.basis.get_euler().y
	world.camera_rig.snap_to_target()
	state = COUNTING
	_count = 3.99
	changed.emit()
	return true


## What a course has in store: the same every time.
static func what_comes(course: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(course["id"])
	var kinds: Array = course["kinds"]
	var many := int(course["plates"])
	var far: Array = course["far"]
	var stays: Array = course["stays"]
	var at := 0.6
	for k in many:
		# (Harder as it goes: further off, and not up for as long.)
		var late := float(k) / maxi(1, many - 1)
		var metres := lerpf(float(far[0]), float(far[1]), clampf(late * 0.7 + dice.randf() * 0.4, 0.0, 1.0))
		# (In front of the lane, all of them: from the bench there are the boards to either side.)
		var aside := _lane_x(course) * (1.0 - metres / 70.0) + dice.randf_range(-1.0, 1.0) * (0.4 + metres * 0.12)
		var one := {"at": at, "stays": lerpf(float(stays[0]), float(stays[1]), late), "kind": String(kinds[k % kinds.size()]), "far": metres, "x": clampf(aside, -10.0, 10.0), "from": 1.0 if dice.randf() < 0.5 else -1.0}
		out.append(one)
		# (Now and then two at once.)
		at += float(course["every"]) * (0.25 if k % 5 == 3 else 1.1)
	return out


func _take_theirs(id: String) -> void:
	var gunplay: Node = world.player.gunplay
	_mine = {"carried": gunplay.carried, "held": gunplay.held, "rounds": gunplay.rounds}
	var theirs: Array[Weapon] = [Weapon.new(id)]
	gunplay.carried = theirs
	gunplay.rounds = {theirs[0].ammo(): 600}
	gunplay.held = 0


func _give_back() -> void:
	if _mine.is_empty():
		return
	var gunplay: Node = world.player.gunplay
	gunplay.carried = _mine["carried"]
	gunplay.rounds = _mine["rounds"]
	gunplay.held = _mine["held"]
	_mine = {}


func _physics_process(delta: float) -> void:
	match state:
		COUNTING:
			var was := int(_count)
			_count -= delta
			if _count < 1.0:
				state = ON
				_board.say(Content.t("race_go"), Style.MONEY, true)
				Audio.play_ui("sounds/game_go.wav", -6.0)
			elif int(_count) != was:
				_board.say(str(int(_count)), Style.TEXT, true)
				Audio.play_ui("sounds/game_count.wav", -8.0)
			_show()
		ON:
			_run(delta)


func _run(delta: float) -> void:
	time += delta
	if _yard.to_local(world.player.global_position).distance_to(Vector3(0, 0, LINE)) > STEPS_BACK + LANE * 2.0 or world.player.vehicle:
		_stop()
		GameState.notify(Content.t("range_left"))
		return
	while _next < _coming.size() and time >= _coming[_next]["at"] and _shown.size() < PLATES:
		_raise(_coming[_next])
		_next += 1
	for one: Dictionary in _shown.duplicate():
		_move(one)
	_help_a_thumb(delta)
	_show()
	if _next >= _coming.size() and _shown.is_empty():
		_finish()


func _raise(one: Dictionary) -> void:
	for plate in _plates:
		if not _shown.any(func(other: Dictionary) -> bool: return other["plate"] == plate):
			one["plate"] = plate
			break
	one["until"] = time + float(one["stays"])
	one["since"] = time
	one["down"] = false
	(one["plate"].get_node(^"Arm/Plate/Steel") as StaticBody3D).collision_layer = HitVolumes.SOLID
	(one["plate"].get_node(^"Frame") as Node3D).visible = one["kind"] == "swing"
	(one["plate"] as Node3D).position = Vector3(one["x"], Yard.UP, LINE - float(one["far"]))
	(one["plate"] as Node3D).visible = true
	_shown.append(one)


func _move(one: Dictionary) -> void:
	var plate: Node3D = one["plate"]
	var arm: Node3D = plate.get_node(^"Arm")
	var age := time - float(one["since"])
	var left := float(one["until"]) - time
	var up := clampf(age / RISES, 0.0, 1.0) * clampf(left / RISES, 0.0, 1.0)
	if one["kind"] == "swing":
		# (It hangs from the frame, and comes down from under its beam.)
		var side := float(one["from"])
		arm.transform = Transform3D(Basis(Vector3.BACK, PI + lerpf(PI * 0.5, sin(age * 3.0) * 0.62, up) * side), Vector3(0, 3.0, 0))
	else:
		arm.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.48 * (1.0 - up)), Vector3.ZERO)
	if one["kind"] == "move":
		plate.position.x = float(one["x"]) + float(one["from"]) * (float(one["stays"]) * 0.5 - age) * 2.1
	if left <= 0.0:
		plate.visible = false
		(plate.get_node(^"Arm/Plate/Steel") as StaticBody3D).collision_layer = 0
		_shown.erase(one)


## Where a plate's middle is.
static func middle(one: Dictionary) -> Vector3:
	return (one["plate"] as Node3D).get_node(^"Arm/Plate").global_position


## A shot of yours: which plates it has gone through, by the lines it took.
func _on_fired(by: Node3D, muzzle: Vector3, hits: Array[Dictionary]) -> void:
	if state != ON or by != world.player:
		return
	var ahead: Vector3 = _yard.global_basis.z
	for one: Dictionary in _shown.duplicate():
		if one["down"]:
			continue
		var to := middle(one) - muzzle
		var off := INF
		for hit in hits:
			var way: Vector3 = (hit["at"] as Vector3) - muzzle
			var share := to.dot(ahead) / minf(way.dot(ahead), -0.01)
			if share > 0.0 and share < 1.02:
				off = minf(off, (way * share).distance_to(to) / PLATE)
		if off <= float(COUNTS[-1][0]):
			_struck(one, off)


func _struck(one: Dictionary, off: float) -> void:
	one["down"] = true
	(one["plate"].get_node(^"Arm/Plate/Steel") as StaticBody3D).collision_layer = 0
	one["until"] = minf(float(one["until"]), time + RISES)
	_hit += 1
	var worth := 0
	for ring: Array in COUNTS:
		if off <= float(ring[0]):
			worth = ring[1]
			break
	points += worth
	_shots.puff(&"metal", middle(one), _yard.global_basis.z)
	_shots.sound("sounds/plate.wav", middle(one), 4.0, 1.12 if worth == 10 else 1.0)
	world.player.did.emit(&"shooting", Gunplay.PRACTICE / float(Content.weapons[def["weapon"]]["rate"]))
	if worth == COUNTS[0][1]:
		_board.say("+%d" % worth, Style.WORK)


## On a pad and on glass the aim is drawn towards the plate it is nearest to.
func _help_a_thumb(delta: float) -> void:
	var gunplay: Node = world.player.gunplay
	if gunplay.device == &"mouse" or not gunplay.raised:
		return
	var sight: Array[Vector3] = gunplay._sight()
	var least := ASSIST
	var to := Vector3.ZERO
	for one in _shown:
		var way := middle(one) - sight[0]
		if not one["down"] and sight[1].angle_to(way) < least:
			least = sight[1].angle_to(way)
			to = way.normalized()
	if to != Vector3.ZERO:
		var aside := angle_difference(atan2(-sight[1].x, -sight[1].z), atan2(-to.x, -to.z))
		world.camera_rig.turn(Vector2(-aside, -(asin(to.y) - asin(sight[1].y))) * minf(1.0, Gunplay.ASSIST_PULL * delta))


func _show() -> void:
	var medals: Dictionary = def["medals"]
	var got := _medal_for(points)
	var next := "bronze" if got == "" else "silver" if got == "bronze" else "gold"
	_board.lines = [
		[Content.t("range_points"), str(points), Style.WORK if got == "gold" else Style.TEXT],
		[Content.t("medal_" + next), str(int(medals[next]))],
		[Content.t("range_plates"), "%d/%d" % [_next, _coming.size()]],
	]


func _medal_for(p_points: int) -> String:
	var got := ""
	for medal: String in MEDALS:
		if p_points >= int(def["medals"][medal]):
			got = medal
	return got


func _finish() -> void:
	var id := String(def["id"])
	var medal := _medal_for(points)
	var before := medal_of(id)
	var better: bool = MEDALS.find(medal) > MEDALS.find(before)
	records[id] = {"best": maxi(points, int(records.get(id, {}).get("best", 0))), "medal": medal if better else before}
	var line := Content.t("range_came", [points, _hit, _coming.size()])
	var card: Control = world.systems["missions"].card
	_stop()
	if better:
		var pay: int = PAYS[medal] - PAYS[before]
		GameState.earn(pay)
		line += "\n" + GameState.format_money(pay) + "\n" + Content.t("range_cheaper", [roundi(100.0 - 100.0 * ROUNDS_COST[medal])])
		card.done(Content.words(def["name"]), line, medal)
	elif not card.asking():
		card.ask(Content.words(def["name"]) + "\n" + line, [{"text": {"en": Content.t("game_again")}, "detail": {"en": Content.t("range_enter", [GameState.format_money(int(def["fee"]))])}}, {"text": {"en": Content.t("game_enough")}}],
			func(k: int) -> void:
				if k == 0:
					begin(id))
	ended.emit(id, points, medal)


## It is over, however it came to be: the plates down, your own things in your hands.
func _stop() -> void:
	if state == IDLE:
		return
	state = IDLE
	for plate in _plates:
		plate.visible = false
		(plate.get_node(^"Arm/Plate/Steel") as StaticBody3D).collision_layer = 0
	_shown.clear()
	_give_back()
	_board.clear()
	changed.emit()
