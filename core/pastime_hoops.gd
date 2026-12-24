extends "res://core/pastime.gd"
## Shots at a basket: from five spots, twice round, a ball each. Hold for how hard, let go to
## throw, and look to either side to put it straight. The ball is a ball: it drops through,
## rattles on the rim or comes back off the board. Whoever has more in the net after ten has
## won; if you have as many, one more each until one of you misses alone.

const RIM := Vector3(0, 3.05, -4.6)
const RIM_RADIUS := 0.2286
const BALL := 0.12
const BOARD_Z := -5.02  # its face
const BOARD_HALF := Vector2(0.91, 0.55)
const BOARD_MIDDLE := 3.45
const GRAVITY := 9.8
## Where the shots are taken from: along the court's own ground (m).
const SPOTS := [Vector2(2.3, -3.6), Vector2(1.9, -1.4), Vector2(0.0, -0.4), Vector2(-1.9, -1.4), Vector2(-2.3, -3.6)]
const ROUNDS := 2
const RELEASE := 2.15
const UP := 0.94  # radians: how steeply it is thrown
## The meter: full in so long (s), and back; how much of the speed it stands for, and where
## on it a clean shot is.
const FILLS := 0.95
const RANGE := 0.34
const CLEAN := 0.62
const BOUNCE := 0.55

var score := [0, 0]
var shots := [0, 0]

var _ball: Node3D
var _velocity := Vector3.ZERO
var _flying := false
var _flown := 0.0
var _in := false
var _touched := false
var _power := -1.0
var _filling := 0.0
var _off := 0.0  # radians beside the basket
var _think := 0.0
var _net: Node3D
var _swung := 0.0


func build() -> void:
	var batch := MeshBatcher.new()
	# The court: a coloured ground with its lines.
	batch.put(Shapes.rounded_box(Vector3(5.8, 0.03, 7.4), 0.012), Transform3D(Basis.IDENTITY, Vector3(0, 0.0, -2.0)), Color("2f6f8a"), "rubber")
	batch.put(Shapes.rounded_box(Vector3(2.6, 0.012, 3.6), 0.004), Transform3D(Basis.IDENTITY, Vector3(0, 0.018, -3.7)), Color("d0673c"), "rubber")
	for k in 24:
		var a := PI * (k + 0.5) / 24.0
		batch.put(Shapes.rounded_box(Vector3(0.36, 0.01, 0.06), 0.004), Transform3D(Basis(Vector3.UP, -a + PI * 0.5), Vector3(cos(a) * 2.6, 0.022, -4.6 + sin(a) * 4.3)), Color("f1ead8"), "paint")
	for spot: Vector2 in SPOTS:
		batch.put(disc(0.2, 0.012, 20), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(spot.x, 0.02, spot.y)), Color("f3d36b"), "paint")
	# The post with its bent arm, the board, the rim.
	bar(batch, Vector3(0, 0, -5.75), Vector3(0, 2.7, -5.75), 0.16, Color("3c4146"))
	bar(batch, Vector3(0, 2.66, -5.77), Vector3(0, 3.3, -5.1), 0.13, Color("3c4146"))
	batch.put(Shapes.rounded_box(Vector3(BOARD_HALF.x * 2.0, BOARD_HALF.y * 2.0, 0.05), 0.02), Transform3D(Basis.IDENTITY, Vector3(0, BOARD_MIDDLE, BOARD_Z - 0.026)), Color("f4f2ea"), "plastic")
	for line: Array in [[Vector3(0, 3.55, 0), Vector3(0.62, 0.045, 0.01)], [Vector3(0, 3.12, 0), Vector3(0.62, 0.045, 0.01)], [Vector3(-0.29, 3.33, 0), Vector3(0.045, 0.45, 0.01)], [Vector3(0.29, 3.33, 0), Vector3(0.045, 0.45, 0.01)]]:
		batch.put(MeshBatcher.unit_arrays("box"), Transform3D(Basis.from_scale(line[1]), line[0] + Vector3(0, 0, BOARD_Z + 0.003)), Color("c4392f"), "paint")
	const AROUND := 18
	for k in AROUND:
		var one := _on_rim(TAU * k / AROUND)
		bar(batch, one, _on_rim(TAU * (k + 1) / AROUND), 0.026, Color("e2571e"))
	bar(batch, Vector3(0, 3.05, BOARD_Z), Vector3(0, 3.05, RIM.z - RIM_RADIUS), 0.06, Color("e2571e"))
	show_batch(batch)
	solid(Vector3(0.2, 3.0, 0.2), Vector3(0, 1.5, -5.75))
	batch = MeshBatcher.new()
	for k in 12:
		for way: float in [-1.0, 1.0]:
			var a := TAU * k / 12.0
			var top := _on_rim(a) - RIM
			var low := (_on_rim(a + way * 0.52) - RIM) * 0.62 + Vector3(0, -0.42, 0)
			bar(batch, top, low, 0.009, Color("f6f3e8"), "cloth")
	_net = show_batch(batch, 60.0)
	_net.position = RIM
	batch = MeshBatcher.new()
	batch.put(MeshBatcher.unit_arrays("sphere"), Transform3D(Basis.from_scale(Vector3.ONE * BALL * 2.0), Vector3.ZERO), Color("c9692c"), "rubber")
	for turn: Array in [[Vector3.RIGHT, 0.0], [Vector3.RIGHT, PI * 0.5], [Vector3.UP, PI * 0.5]]:
		batch.put(_seam(), Transform3D(Basis(turn[0], turn[1]), Vector3.ZERO), Color("2a1d15"), "rubber")
	_ball = loose(batch)


static func _on_rim(a: float) -> Vector3:
	return RIM + Vector3(cos(a), 0, sin(a)) * RIM_RADIUS


## A thin band round the ball.
static func _seam() -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	const AROUND := 20
	for k in AROUND:
		var one := Vector3(cos(TAU * k / AROUND), sin(TAU * k / AROUND), 0)
		var two := Vector3(cos(TAU * (k + 1) / AROUND), sin(TAU * (k + 1) / AROUND), 0)
		var wide := Vector3(0, 0, 0.004)
		var out := BALL * 1.012
		points.append_array([one * out - wide, two * out - wide, two * out + wide, one * out - wide, two * out + wide, one * out + wide])
		normals.append_array([one, two, two, one, two, one])
	return [points, normals]


func start() -> void:
	score = [0, 0]
	shots = [0, 0]
	_next(true)


func clear() -> void:
	_ball.visible = false


func _spot() -> Vector3:
	var nth: int = shots[0 if yours else 1]
	var at: Vector2 = SPOTS[nth % SPOTS.size()]
	return Vector3(at.x, 0.0, at.y)


func _facing_basket(from: Vector3) -> float:
	var to := RIM - from
	return atan2(-to.x, -to.z)


func _next(you: bool) -> void:
	yours = you
	var at := _spot()
	var turn := _facing_basket(at)
	var beside := Vector3(2.75 if at.x < 0.5 else -2.75, 0, 0.6)
	stand_at(at if you else beside, turn if you else _facing_basket(beside))
	place_rival(at if not you else beside, turn if not you else _facing_basket(beside))
	_flying = false
	_power = -1.0
	_filling = 0.0
	_off = 0.0
	_think = 0.9
	_ball.visible = true
	board.meter = 0.0 if you else -1.0
	board.sweet = Vector2(CLEAN - 0.09, CLEAN + 0.09)
	_show()


func _hands(at: Vector3) -> Vector3:
	var to := (RIM - at) * Vector3(1, 0, 1)
	return at + Vector3(0, RELEASE, 0) + to.normalized() * 0.22


## How fast a ball has to leave the hands to drop through the middle from here.
static func clean_speed(from: Vector3) -> float:
	var to := RIM - from
	var far := Vector2(to.x, to.z).length()
	return sqrt(GRAVITY * far * far / (2.0 * cos(UP) * cos(UP) * (far * tan(UP) - to.y)))


func step(delta: float) -> void:
	_swung = maxf(0.0, _swung - delta * 2.2)
	_net.scale = Vector3(1.0 - 0.12 * _swung, 1.0 + 0.16 * sin(_swung * 9.0) * _swung, 1.0 - 0.12 * _swung)
	var at := _spot()
	if _flying:
		_fly(delta)
	else:
		_ball.position = _hands(at) + Vector3(0, -0.45 + 0.4 * clampf(_filling, 0.0, 1.0), 0)
		if yours:
			_aim(delta)
		else:
			_think -= delta
			if _think <= 0.0:
				_throw(CLEAN + dice.randfn(0.0, lerpf(0.17, 0.045, skill())), dice.randfn(0.0, lerpf(0.05, 0.012, skill())))
	var back := (at - RIM) * Vector3(1, 0, 1)
	var from := at + back.normalized().rotated(Vector3.UP, 0.42) * 2.3 + Vector3(0, 2.1, 0)
	film(from, RIM.lerp(at + Vector3(0, 1.8, 0), 0.32), 58.0, 1.0 if _think > 0.85 and not _flying else minf(1.0, 7.0 * delta))


func _aim(delta: float) -> void:
	_off = clampf(_off + look.x * 0.5 + move.x * 0.25 * delta, -0.25, 0.25)
	if holding:
		_filling += delta / FILLS
		_power = pingpong(_filling, 1.0)
		board.meter = _power
	elif released and _power > 0.05:
		_throw(_power, _off + dice.randfn(0.0, 0.004))


## `power`: the meter. `aside`: how far off straight, in radians, to the right.
func _throw(power: float, aside: float) -> void:
	var from := _hands(_spot())
	var speed := clean_speed(from) * (1.0 + (power - CLEAN) * RANGE)
	var to := ((RIM - from) * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, -aside)
	_ball.position = from
	_velocity = to * cos(UP) * speed + Vector3.UP * sin(UP) * speed
	_flying = true
	_flown = 0.0
	_in = false
	_touched = false
	shots[0 if yours else 1] += 1
	body().punch()
	board.meter = -1.0


func _fly(delta: float) -> void:
	const STEPS := 4
	_flown += delta
	for k in STEPS:
		_fly_on(delta / STEPS)
	_ball.rotate(Vector3.RIGHT, -6.0 * delta)
	if _flown > (1.9 if _in or _ball.position.y > 1.0 else 1.5) and _ball.position.y < 1.2 or _flown > 4.0:
		_settle()


func _fly_on(delta: float) -> void:
	var was := _ball.position
	_velocity.y -= GRAVITY * delta
	var now := was + _velocity * delta
	# The rim: the point of it that is nearest.
	var flat := (now - RIM) * Vector3(1, 0, 1)
	var nearest := RIM + (flat.normalized() if flat.length() > 0.001 else Vector3.RIGHT) * RIM_RADIUS
	var off := now - nearest
	if off.length() < BALL and off.dot(_velocity) < 0.0:
		_velocity = _velocity.bounce(off.normalized()) * BOUNCE
		now = nearest + off.normalized() * BALL
		_knock("sounds/rim.wav")
	# The board.
	if now.z - BALL < BOARD_Z and was.z - BALL >= BOARD_Z - 0.03 and absf(now.x) < BOARD_HALF.x + 0.05 and absf(now.y - BOARD_MIDDLE) < BOARD_HALF.y + 0.05 and _velocity.z < 0.0:
		_velocity.z *= -0.62
		now.z = BOARD_Z + BALL
		_knock("sounds/rim.wav")
	if now.y < BALL and _velocity.y < 0.0:
		_velocity = Vector3(_velocity.x * 0.8, -_velocity.y * 0.68, _velocity.z * 0.8)
		now.y = BALL
		if absf(_velocity.y) > 0.6:
			sound("sounds/ball_bounce.wav", now, -4.0)
	if not _in and was.y >= RIM.y and now.y < RIM.y and flat.length() < RIM_RADIUS - 0.03:
		_in = true
		_swung = 1.0
		score[0 if yours else 1] += 1
		_velocity *= Vector3(0.35, 0.6, 0.35)
		sound("sounds/swish.wav", RIM, 2.0)
		board.say(Content.t("hoops_clean" if not _touched else "hoops_in"), Style.WORK if yours else Style.TEXT)
		_show()
	_ball.position = now


func _knock(path: String) -> void:
	if not _touched:
		sound(path, RIM, 0.0)
	_touched = true


func _settle() -> void:
	_flying = false
	if not _in and yours:
		board.say(Content.t("hoops_out"))
	var enough := ROUNDS * SPOTS.size()
	if not yours and shots[0] == shots[1] and shots[0] >= enough and score[0] != score[1]:
		over.emit(1 if score[0] > score[1] else -1)
		return
	# (Out of reach before the last ball: no use going on.)
	if shots[0] < enough or shots[1] < enough:
		if score[0] > score[1] + maxi(0, enough - shots[1]) or score[1] > score[0] + maxi(0, enough - shots[0]):
			over.emit(1 if score[0] > score[1] else -1)
			return
	_next(not yours)


func _show() -> void:
	var enough := maxi(ROUNDS * SPOTS.size(), shots[0])
	board.lines = [
		[Content.t("game_you"), str(score[0]), Style.WORK if yours else Style.TEXT],
		[rival.display_name() if rival else "", str(score[1]), Style.TEXT if yours else Style.WORK],
		[Content.t("hoops_ball"), "%d/%d" % [mini(shots[0] + int(yours and not _flying), enough), enough]],
	]
