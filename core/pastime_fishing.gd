extends "res://core/pastime.gd"
## Fishing, against somebody with a rod of their own: three casts each, and the heavier bag
## wins. Hold and let go to cast: the fuller the meter the further out, and further out are
## the big ones. Then wait, until the float goes under: pull at once, or it is gone. On the
## hook, hold to wind in and let go to give it line: a line pulled too hard breaks, and off a
## slack one it slips. When it runs, let it.
##
## Which fish there are, when, and how hard they pull is the place's own ("fish" in its
## file). What you catch is weighed and paid for on the spot, and the heaviest of each kind
## is remembered.

const HandProps := preload("res://core/hand_props.gd")
const CASTS := 3
const FILLS := 1.1
## Out from the edge at the least and at the most (m).
const REACH := Vector2(7.0, 30.0)
## Seconds until something bites, and how long it holds on by itself.
const BITES := Vector2(3.0, 9.0)
const HOLDS := 0.95
const WINDS := 3.4
## The line: what winding, a run and giving line do to how tight it is (a second).
const TIGHTENS := 0.20
const RUNS := 0.95
const GIVES := 0.62
const SLACK := 0.05
const SLACK_FOR := 1.8
const TIRES := 0.018

enum {READY, FLYING, WAITING, BITE, FIGHT, SHOWN}

var state := READY
var bag := [0.0, 0.0]
var casts := [0, 0]
var tight := 0.0
var out := 0.0
var fish: Dictionary = {}
var kilos := 0.0

var _filling := 0.0
var _wait := 0.0
var _run := 0.0
var _rest := 0.0
var _fought := 0.0
var _slack := 0.0
var _time := 0.0
var _theirs := 0.0
var _float: Node3D
var _line: MeshInstance3D
var _shown: MeshInstance3D
var _aside := 0.0
var _level := -1.0


func build() -> void:
	var batch := MeshBatcher.new()
	# A bucket, a box of tackle, a folding stool.
	var rings: Array[PackedVector3Array] = []
	for level: Array in [[0.0, 0.13], [0.3, 0.17], [0.3, 0.155], [0.05, 0.12]]:
		var ring := PackedVector3Array()
		for k in 18:
			ring.append(Vector3(cos(TAU * k / 18.0) * level[1], sin(TAU * k / 18.0) * level[1], level[0]))
		rings.append(ring)
	batch.put(Shapes.loft(rings, true, false), Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(-0.75, 0, 0.25)), Color("2c7da0"), "plastic")
	batch.put(Shapes.rounded_box(Vector3(0.42, 0.2, 0.24), 0.04), Transform3D(Basis(Vector3.UP, 0.4), Vector3(-1.15, 0.1, 0.45)), Color("c8553d"), "plastic")
	batch.put(Shapes.rounded_box(Vector3(0.12, 0.025, 0.03), 0.01), Transform3D(Basis(Vector3.UP, 0.4), Vector3(-1.15, 0.215, 0.45)), Color("26282b"), "plastic")
	batch.put(Shapes.rounded_box(Vector3(0.4, 0.03, 0.34), 0.014), Transform3D(Basis.IDENTITY, Vector3(2.2, 0.42, 0.5)), Color("3f6b4f"), "cloth")
	for side: float in [-1.0, 1.0]:
		bar(batch, Vector3(2.2 - 0.17 * side, 0.42, 0.36), Vector3(2.2 + 0.17 * side, 0.0, 0.36), 0.022, Color("8f969b"))
		bar(batch, Vector3(2.2 - 0.17 * side, 0.42, 0.64), Vector3(2.2 + 0.17 * side, 0.0, 0.64), 0.022, Color("8f969b"))
	show_batch(batch, 60.0)
	batch = MeshBatcher.new()
	batch.put(MeshBatcher.unit_arrays("sphere"), Transform3D(Basis.from_scale(Vector3(0.13, 0.13, 0.13)), Vector3.ZERO), Color("e8462f"), "plastic")
	batch.put(MeshBatcher.unit_arrays("sphere"), Transform3D(Basis.from_scale(Vector3(0.125, 0.1, 0.125)), Vector3(0, -0.03, 0)), Color("f7f4ea"), "plastic")
	bar(batch, Vector3.ZERO, Vector3(0, 0.17, 0), 0.02, Color("f3d36b"), "plastic")
	_float = loose(batch)
	batch = MeshBatcher.new()
	batch.put(MeshBatcher.unit_arrays("box"), Transform3D(Basis.from_scale(Vector3(0.008, 0.008, 1.0)), Vector3.ZERO), Color("eef2f2"), "plastic")
	_line = loose(batch)
	_shown = MeshInstance3D.new()
	_shown.visible = false
	add_child(_shown)


## A fish: a body that thins to its tail, fins, an eye; `tint` its back.
static func fish_mesh(tint: Color, deep: float) -> Mesh:
	var batch := MeshBatcher.new()
	var rings: Array[PackedVector3Array] = []
	for level: Array in [[-0.5, 0.015], [-0.44, 0.07], [-0.3, 0.125], [-0.1, 0.15], [0.12, 0.12], [0.32, 0.055], [0.42, 0.026]]:
		rings.append(Shapes.ring(level[0], level[1] * 0.42, level[1] * 0.42, -level[1] * deep, level[1] * deep, 1.0, 16))
	batch.put(Shapes.loft(rings), Transform3D.IDENTITY, tint, "metal")
	var belly: Array[PackedVector3Array] = []
	for level: Array in [[-0.42, 0.05], [-0.28, 0.1], [-0.1, 0.122], [0.12, 0.095], [0.3, 0.035]]:
		belly.append(Shapes.ring(level[0], level[1] * 0.44, level[1] * 0.46, -level[1] * deep * 1.2, -level[1] * deep * 0.1, 1.0, 14))
	batch.put(Shapes.loft(belly), Transform3D.IDENTITY, Color("e9eae2"), "metal")
	for fin: Array in [[Vector3(0, 0.05, 0.5), Vector3(0.012, 0.2, 0.09), 0.5], [Vector3(0, -0.05, 0.5), Vector3(0.012, 0.2, 0.09), -0.5], [Vector3(0, 0.15 * deep, -0.02), Vector3(0.012, 0.1, 0.26), 0.12], [Vector3(0, -0.13 * deep, 0.16), Vector3(0.012, 0.08, 0.12), -0.2]]:
		batch.put(Shapes.rounded_box(fin[1], 0.005), Transform3D(Basis(Vector3.RIGHT, fin[2]), fin[0]), tint.darkened(0.25), "plastic")
	for side: float in [-1.0, 1.0]:
		batch.put(MeshBatcher.unit_arrays("sphere"), Transform3D(Basis.from_scale(Vector3(0.02, 0.035, 0.035)), Vector3(side * 0.034, 0.03 * deep, -0.41)), Color("15171a"), "plastic")
	return batch.build("Fish").mesh


func start() -> void:
	bag = [0.0, 0.0]
	casts = [0, 0]
	_theirs = dice.randf_range(9.0, 14.0)
	_level = world.water.level - global_position.y
	stand_at(Vector3.ZERO)
	place_rival(Vector3(1.7, 0, 0.1), -0.12)
	if rival:
		HandProps.give(rival._body, "rod")
	_ready_to_cast()


func clear() -> void:
	world.player.body().carrying = false
	for one: Node3D in [_float, _line, _shown]:
		one.visible = false


func _ready_to_cast() -> void:
	state = READY
	world.player.body().carrying = false
	HandProps.give(world.player.body(), "rod")
	_filling = 0.0
	_float.visible = false
	_line.visible = false
	_shown.visible = false
	_aside = 0.0
	_show()


func _place_of(metres: float) -> Vector3:
	return Vector3(sin(_aside) * metres, _level, -cos(_aside) * metres)


func step(delta: float) -> void:
	_time += delta
	_they_fish(delta)
	match state:
		READY:
			_aside = clampf(_aside + look.x * 0.5 + move.x * 0.4 * delta, -0.6, 0.6)
			board.sweet = Vector2(0.7, 1.0)
			if holding:
				_filling += delta / FILLS
			board.meter = pingpong(_filling, 1.0)
			if released and _filling > 0.08:
				out = lerpf(REACH.x, REACH.y, pingpong(_filling, 1.0))
				state = FLYING
				_wait = 0.0
				board.meter = -1.0
				world.player.body().punch()
				sound("sounds/swing.wav", Vector3(0, 1.8, -0.5), -4.0, 0.8)
		FLYING:
			_wait += delta / 0.9
			_float.visible = true
			_float.position = Vector3(0.1, 1.9, -1.5).lerp(_place_of(out), minf(1.0, _wait)) + Vector3.UP * sin(PI * minf(1.0, _wait)) * 3.0
			if _wait >= 1.0:
				state = WAITING
				_wait = dice.randf_range(BITES.x, BITES.y)
				sound("sounds/splash.wav", _float.position, -10.0, 1.6)
		WAITING:
			_wait -= delta
			# (It nibbles before it bites: whoever pulls at that has pulled too soon.)
			var nibble := 0.05 * maxf(0.0, sin(_time * 19.0)) if _wait < 1.0 and _wait > 0.55 else 0.0
			_float.position = _place_of(out) + Vector3.UP * (0.02 * sin(_time * 2.2) - nibble)
			if pressed:
				board.say(Content.t("fish_too_soon"))
				_lost()
			elif _wait <= 0.0:
				state = BITE
				_wait = HOLDS
				_hook()
				sound("sounds/splash.wav", _float.position, 0.0, 1.2)
				board.say(Content.t("fish_bite"), Style.WORK, true)
		BITE:
			_wait -= delta
			_float.position = _place_of(out) + Vector3.DOWN * 0.28
			if pressed:
				state = FIGHT
				_fought = 0.0
				tight = 0.35
				_run = 0.0
				_rest = 1.0
				_slack = 0.0
			elif _wait <= 0.0:
				board.say(Content.t("fish_gone"))
				_lost()
		FIGHT:
			_fight(delta)
		SHOWN:
			_wait -= delta
			if _wait <= 0.0:
				_next()
	_draw_line()
	var to := _float.position if _float.visible else _place_of(16.0)
	if state == SHOWN and _shown.visible:
		world.player.body().carrying = true  # (held up before you; being paid for it lets the arms down)
		film(Vector3(-0.75, 1.7, -2.2), Vector3(0.05, 1.42, 0.0), 48.0, minf(1.0, 8.0 * delta))
	else:
		film(Vector3(-0.7, 2.25, 2.3), to.lerp(Vector3(0, 1.0, -4.0), 0.45), 46.0 if state == FIGHT else 56.0, 1.0 if _time < 0.1 else minf(1.0, 4.0 * delta))


## Which one it is: of those about at this hour, the further out the sooner a big one.
func _hook() -> void:
	fish = pick(def["fish"], world.day_night.time_of_day, inverse_lerp(REACH.x, REACH.y, out), dice)
	var heavy: Array = fish["kilos"]
	kilos = lerpf(float(heavy[0]), float(heavy[1]), pow(dice.randf(), 1.7))


static func pick(kinds: Array, hour: float, far: float, p_dice: RandomNumberGenerator) -> Dictionary:
	var about_now: Array = []
	var sum := 0.0
	for one: Dictionary in kinds:
		var hours: Array = one.get("hours", [0, 24])
		var from := float(hours[0])
		var to := float(hours[1])
		if (hour >= from and hour < to) if from < to else (hour >= from or hour < to):
			var often := float(one["often"]) * lerpf(1.0, 0.35 + 0.35 * minf(6.0, float(one["kilos"][1])), far)
			sum += often
			about_now.append([one, sum])
	var draw := p_dice.randf() * sum
	for one: Array in about_now:
		if draw <= float(one[1]):
			return one[0]
	return kinds[0]


## The longer it is on the hook the less it has left.
func _pull() -> float:
	return float(fish["fight"]) * lerpf(0.65, 1.0, kilos / (kilos + 3.0)) * maxf(0.25, 1.0 - _fought * TIRES)


func _fight(delta: float) -> void:
	_fought += delta
	_rest -= delta
	if _run > 0.0:
		_run -= delta
		_aside = clampf(_aside + sin(_time * 1.3) * 0.25 * delta, -0.7, 0.7)
	elif _rest <= 0.0:
		_run = dice.randf_range(0.7, 1.5)
		_rest = _run + dice.randf_range(1.2, 2.6)
		sound("sounds/splash.wav", _place_of(out), -4.0, 1.4)
	var pull := _pull() if _run > 0.0 else 0.0
	if holding:
		out -= WINDS * (1.0 - 0.7 * pull) * delta
		tight += (TIGHTENS + RUNS * pull) * delta
		if fmod(_time, 0.28) < delta:
			Audio.play_ui("sounds/reel.wav", -12.0)
	else:
		out += 2.4 * pull * delta
		tight += (0.34 * pull - GIVES) * delta
	tight = clampf(tight, 0.0, 1.0)
	_slack = _slack + delta if tight < SLACK else 0.0
	board.meter = tight
	board.sweet = Vector2(SLACK + 0.03, 0.82)
	_float.position = _place_of(out) + Vector3.DOWN * (0.05 + 0.18 * pull) + Vector3(sin(_time * 7.0), 0, 0) * 0.06
	if tight >= 1.0:
		board.say(Content.t("fish_snapped"), Style.LOSS)
		_lost()
	elif _slack > SLACK_FOR or out > REACH.y + 14.0:
		board.say(Content.t("fish_slipped"), Style.LOSS)
		_lost()
	elif out <= 2.0:
		_landed()


func _landed() -> void:
	state = SHOWN
	_wait = 2.6
	casts[0] += 1
	bag[0] += kilos
	board.meter = -1.0
	_float.visible = false
	var tint := Color(String(fish["color"]))
	_shown.mesh = fish_mesh(tint, float(fish.get("deep", 1.0)))
	_shown.scale = Vector3.ONE * clampf(0.42 * pow(kilos, 0.33), 0.25, 1.3)
	_shown.position = Vector3(0.0, 1.13, -0.44)
	_shown.rotation = Vector3(0, PI * 0.5 + 0.12, 0)
	_shown.visible = true
	HandProps.give(world.player.body(), "")
	var pay := roundi(kilos * float(fish["worth"]))
	GameState.earn(pay)
	sound("sounds/splash.wav", Vector3(0, _level, -2.0), 0.0)
	board.say(Content.t("fish_caught", [Content.words(fish["name"]), "%.1f" % kilos]), Style.WORK)
	told.emit(String(fish["id"]), kilos)
	_show()


func _lost() -> void:
	casts[0] += 1
	state = SHOWN
	_wait = 1.2
	_shown.visible = false
	_float.visible = false
	board.meter = -1.0
	_show()


func _next() -> void:
	if casts[0] < CASTS:
		_ready_to_cast()
		return
	# (Theirs are in soon after yours.)
	while casts[1] < CASTS:
		_their_cast()
	_show()
	over.emit(1 if bag[0] > bag[1] + 0.05 else -1 if bag[1] > bag[0] + 0.05 else 0)


func _they_fish(delta: float) -> void:
	if casts[1] >= CASTS:
		return
	_theirs -= delta
	if _theirs <= 0.0:
		_theirs = dice.randf_range(14.0, 22.0)
		_their_cast()


func _their_cast() -> void:
	casts[1] += 1
	if dice.randf() < lerpf(0.25, 0.85, skill()):
		var one := pick(def["fish"], world.day_night.time_of_day, 0.5, dice)
		var heavy: Array = one["kilos"]
		var weighs := lerpf(float(heavy[0]), float(heavy[1]), pow(dice.randf(), 2.2))
		bag[1] += weighs
		GameState.say(rival.display_name(), Content.t("fish_theirs", [Content.words(one["name"]), "%.1f" % weighs]))
	_show()


## The line, from the end of the rod to the float.
func _draw_line() -> void:
	_line.visible = _float.visible
	if not _line.visible:
		return
	var tip := Vector3(0.18, 1.95 - 0.35 * tight * float(state == FIGHT), -1.5)
	var to := _float.position - tip
	_line.transform = Transform3D(Basis.looking_at(to, Vector3.UP), tip + to * 0.5)
	_line.scale = Vector3(1, 1, to.length())


func _show() -> void:
	board.lines = [
		[Content.t("game_you"), Content.t("fish_kilos", ["%.1f" % bag[0]]), Style.WORK if bag[0] >= bag[1] else Style.TEXT],
		[rival.display_name() if rival else "", Content.t("fish_kilos", ["%.1f" % bag[1]])],
		[Content.t("fish_casts"), "%d/%d" % [mini(casts[0] + 1, CASTS), CASTS]],
	]
