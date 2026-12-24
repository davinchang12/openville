extends "res://core/pastime.gd"
## Darts, from 101 down to nothing exactly, three darts at a time. A throw that would take
## you below nothing counts for nothing, and so do the others of that turn.
##
## The hand is never still. Held, it steadies for a second or so and then tires; let go, the
## dart goes where it points, as near as the hand is steady.

## Round the board from the top, the way a clock goes.
const ORDER := [20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5]
## The rings: bull, the ring round it, the treble, the double (m; the board is as large as
## boards are, and half as large again).
const SIZE := 1.5
const BULL := 0.00635 * SIZE
const RING := 0.0159 * SIZE
const TREBLE := Vector2(0.097, 0.107) * SIZE
const DOUBLE := Vector2(0.160, 0.170) * SIZE
const FROM := 101
const HIGH := 1.73
const WALL := -2.55
const LINE := 0.1
## Sway of a hand that is not held still, and of one at its steadiest (m on the board), how
## long it takes to get there and when it begins to tire (s).
const SWAY := Vector2(0.034, 0.007)
const STEADY_IN := 1.1
const TIRES := 2.4
const FLIES := 0.22
const DARTS := 3

## What is left to get, yours and theirs.
var left := [FROM, FROM]
var aim := Vector2.ZERO

var _marks: Array[Node3D] = []
var _hand: Node3D
var _thrown := 0
var _was := 0  # what was left as the turn began
var _held := 0.0
var _time := 0.0
var _flying := -1.0
var _goes := Vector2.ZERO
var _think := 0.0
var _pause := -1.0  # before the next turn
var _cross: MeshInstance3D


## [what it counts, which ring: 1, 2, 3 times].
static func score_at(p: Vector2) -> Array[int]:
	var out := p.length()
	if out <= BULL:
		return [50, 2]
	if out <= RING:
		return [25, 1]
	if out > DOUBLE.y:
		return [0, 0]
	var turn := fposmod(atan2(p.x, p.y) + PI / 20.0, TAU)
	var number: int = ORDER[int(turn / (TAU / 20.0)) % 20]
	var times := 3 if out >= TREBLE.x and out <= TREBLE.y else 2 if out >= DOUBLE.x else 1
	return [number * times, times]


## Where on the board a number is: its treble, its double, or the broad part of it.
static func spot(number: int, times: int) -> Vector2:
	if number >= 25:
		return Vector2.ZERO
	var turn := TAU * ORDER.find(number) / 20.0
	var out := (TREBLE.x + TREBLE.y) * 0.5 if times == 3 else (DOUBLE.x + DOUBLE.y) * 0.5 if times == 2 else (TREBLE.y + DOUBLE.x) * 0.5
	return Vector2(sin(turn), cos(turn)) * out


## What someone who knows the game goes for with so much left.
static func goes_for(rest: int) -> Vector2:
	if rest >= 60:
		return spot(20, 3)
	if rest <= 20:
		return spot(rest, 1)
	if rest == 50 or rest == 25:
		return Vector2.ZERO
	if rest % 2 == 0 and rest <= 40:
		return spot(rest / 2, 2)
	return spot(rest - 20, 1) if rest <= 40 else spot(20, 1)


func build() -> void:
	var batch := MeshBatcher.new()
	# A wall of boards under a little roof, on two posts.
	for side: float in [-1.0, 1.0]:
		bar(batch, Vector3(side * 0.95, 0, WALL - 0.12), Vector3(side * 0.95, 2.6, WALL - 0.12), 0.12, Color("4d3a2b"), "wood")
	for k in 7:
		batch.put(Shapes.rounded_box(Vector3(1.9, 0.25, 0.05), 0.012), Transform3D(Basis.IDENTITY, Vector3(0, 0.95 + k * 0.245, WALL - 0.075)), Color("7d5f43").darkened(0.12 * (k % 2)), "wood")
	var rings: Array[PackedVector3Array] = []
	for x: float in [-1.25, 1.25]:
		var ring := PackedVector3Array()
		for k in 7:
			var u := k / 6.0
			ring.append(Vector3(x, 2.62 + 0.16 * sin(PI * u), lerpf(WALL + 0.75, WALL - 0.45, u)))
		ring.append(Vector3(x, 2.56, WALL - 0.45))
		ring.append(Vector3(x, 2.56, WALL + 0.75))
		rings.append(ring)
	batch.put(Shapes.loft(rings), Transform3D.IDENTITY, Color("23606b"), "metal")
	batch.put(Shapes.rounded_box(Vector3(0.9, 0.05, 0.12), 0.02), Transform3D(Basis.IDENTITY, Vector3(0, 2.5, WALL + 0.45)), Color("f7ecc8"), "light", MeshBatcher.MAIN, Color(1.5, 1.3, 0.95))
	# The board, painted ring by ring.
	batch.put(disc(DOUBLE.y * 1.3, 0.035, 40), Transform3D(Basis.IDENTITY, Vector3(0, HIGH, WALL - 0.03)), Color("17181a"), "rubber")
	_paint_board(batch)
	show_batch(batch)
	solid(Vector3(2.1, 2.6, 0.2), Vector3(0, 1.3, WALL - 0.1))
	# The line to stand behind.
	batch = MeshBatcher.new()
	batch.put(Shapes.rounded_box(Vector3(0.9, 0.02, 0.06), 0.008), Transform3D(Basis.IDENTITY, Vector3(0, 0.015, LINE - 0.3)), Color("e8e3d5"), "paint")
	batch.put(Shapes.rounded_box(Vector3(1.6, 0.012, 2.7), 0.005), Transform3D(Basis.IDENTITY, Vector3(0, 0.006, -1.3)), Color("2c3f3a"), "rubber")
	show_batch(batch, 50.0)
	for k in DARTS + 1:
		_marks.append(loose(_dart(Color("e2525c"))))
	_hand = _marks[DARTS]
	_cross = MeshInstance3D.new()
	var dot := QuadMesh.new()
	dot.size = Vector2(0.012, 0.012)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("fff3b0")
	dot.material = glow
	_cross.mesh = dot
	_cross.visible = false
	add_child(_cross)


func _paint_board(batch: MeshBatcher) -> void:
	const DARK := Color("1d1e20")
	const PALE := Color("e9dfc3")
	const RED := Color("c4392f")
	const GREEN := Color("2f7a4a")
	for k in 20:
		var even := k % 2 == 0
		for band: Array in [[RING, TREBLE.x, DARK if even else PALE], [TREBLE.x, TREBLE.y, RED if even else GREEN], [TREBLE.y, DOUBLE.x, DARK if even else PALE], [DOUBLE.x, DOUBLE.y, RED if even else GREEN]]:
			batch.put(_slice(TAU * (k - 0.5) / 20.0, TAU * (k + 0.5) / 20.0, band[0], band[1]), Transform3D(Basis.IDENTITY, Vector3(0, HIGH, WALL)), band[2], "paint")
		var label := Label3D.new()
		label.text = str(ORDER[k])
		label.font_size = 48
		label.pixel_size = 0.0009
		label.outline_size = 0
		label.modulate = PALE
		label.position = Vector3(sin(TAU * k / 20.0), cos(TAU * k / 20.0), 0) * DOUBLE.y * 1.15 + Vector3(0, HIGH, WALL - 0.008)
		label.visibility_range_end = 14.0
		add_child(label)
	batch.put(_slice(0.0, TAU, 0.0, RING), Transform3D(Basis.IDENTITY, Vector3(0, HIGH, WALL + 0.001)), GREEN, "paint")
	batch.put(_slice(0.0, TAU, 0.0, BULL), Transform3D(Basis.IDENTITY, Vector3(0, HIGH, WALL + 0.002)), RED, "paint")


## A flat piece of a ring, facing you.
static func _slice(from: float, to: float, inner: float, outer: float) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var steps := maxi(2, int((to - from) / 0.16))
	for k in steps:
		var a := lerpf(from, to, float(k) / steps)
		var b := lerpf(from, to, float(k + 1) / steps)
		var one := Vector3(sin(a), cos(a), 0)
		var two := Vector3(sin(b), cos(b), 0)
		points.append_array([one * inner, one * outer, two * outer, one * inner, two * outer, two * inner])
	normals.resize(points.size())
	normals.fill(Vector3.BACK)
	return [points, normals]


## A dart that points to -Z, its point on 0.
static func _dart(color: Color) -> MeshBatcher:
	var batch := MeshBatcher.new()
	bar(batch, Vector3.ZERO, Vector3(0, 0, 0.05), 0.004, Color("b9bec2"))
	bar(batch, Vector3(0, 0, 0.045), Vector3(0, 0, 0.1), 0.012, Color("8d7a45"))
	bar(batch, Vector3(0, 0, 0.1), Vector3(0, 0, 0.15), 0.006, Color("26282b"), "plastic")
	for k in 2:
		batch.put(Shapes.rounded_box(Vector3(0.04, 0.0025, 0.036), 0.001), Transform3D(Basis(Vector3.BACK, PI * 0.5 * k + PI * 0.25), Vector3(0, 0, 0.158)), color, "plastic")
	return batch


func start() -> void:
	left = [FROM, FROM]
	aim = Vector2(0.0, -0.05)
	_turn(true)


func clear() -> void:
	for mark in _marks:
		mark.visible = false
	_cross.visible = false


func _turn(you: bool) -> void:
	yours = you
	_thrown = 0
	_was = left[0 if you else 1]
	_held = 0.0
	_flying = -1.0
	_pause = -1.0
	_think = 1.0
	for k in DARTS:
		_marks[k].visible = false
	stand_at(Vector3(0.0 if you else -1.1, 0, LINE if you else 0.7))
	place_rival(Vector3(0.0 if not you else 1.1, 0, LINE if not you else 0.7), 0.0 if not you else 0.3)
	_show()


## Where the hand points now, all its trembling with it.
func point() -> Vector2:
	var tired := maxf(0.0, _held - TIRES) * 0.012
	var sway := lerpf(SWAY.x, SWAY.y, smoothstep(0.0, STEADY_IN, _held)) + tired
	return aim + Vector2(sin(_time * 2.1) + 0.5 * sin(_time * 4.7 + 1.0), cos(_time * 1.7) + 0.5 * sin(_time * 5.3)) * sway * 0.66


func step(delta: float) -> void:
	_time += delta
	# (The board in the upper part of the picture: what is said stands under it.)
	film(Vector3(0.16, 1.74, -0.75), Vector3(0.0, HIGH - 0.075, WALL), 29.0 if yours else 30.0)
	if _flying >= 0.0:
		_fly(delta)
		return
	if _pause > 0.0:
		_pause -= delta
		if _pause <= 0.0:
			_turn(not yours)
		return
	if not yours:
		_theirs(delta)
		return
	aim += look * 0.55 + move * 0.16 * delta
	aim = aim.limit_length(DOUBLE.y * 1.35)
	var at := point()
	_cross.visible = true
	_cross.position = Vector3(at.x, HIGH + at.y, WALL + 0.02)
	_hand.visible = true
	_hand.position = Vector3(at.x * 0.45 + 0.05, HIGH - 0.09 + at.y * 0.45, -1.2 + 0.07 * clampf(_held, 0.0, 1.0))
	_hand.rotation = Vector3(0.12, 0, 0)
	_held = _held + delta if holding else 0.0 if not released else _held
	if released and _held > 0.08:
		_throw(at + about(0.0022))
	elif released:
		_held = 0.0


func _theirs(delta: float) -> void:
	_cross.visible = false
	_think -= delta
	if _think <= 0.0:
		_throw(goes_for(left[1]) + about(lerpf(0.052, 0.012, skill())))


func _throw(to: Vector2) -> void:
	_goes = to
	_flying = 0.0
	_held = 0.0
	_cross.visible = false
	_hand.visible = false
	_marks[_thrown].visible = true
	body().punch()
	sound("sounds/swing.wav", Vector3(0, HIGH, -0.4), -12.0, 1.5)


func _fly(delta: float) -> void:
	_flying += delta
	var share := minf(1.0, _flying / FLIES)
	var from := Vector3(0.1, 1.66, -0.35)
	var to := Vector3(_goes.x, HIGH + _goes.y, WALL + 0.004)
	var at := from.lerp(to, share) + Vector3.UP * 0.09 * sin(PI * share)
	_marks[_thrown].position = at
	_marks[_thrown].rotation = Vector3(lerpf(0.2, -0.12, share), 0, 0)
	if share < 1.0:
		return
	_flying = -1.0
	_land()


func _land() -> void:
	var who := 0 if yours else 1
	var got := score_at(_goes)
	sound("sounds/dart.wav", Vector3(0, HIGH, WALL), 0.0, randf_range(0.95, 1.06))
	_thrown += 1
	var rest: int = left[who] - got[0]
	if rest < 0:
		left[who] = _was
		board.say(Content.t("darts_bust"), Style.LOSS)
		_pause = 1.3
		return
	left[who] = rest
	if yours:
		board.say(Content.t("darts_bull") if got[0] == 50 else str(got[0]), Style.WORK if got[1] == 3 or got[0] == 50 else Style.TEXT)
	_show()
	if rest == 0:
		over.emit(1 if yours else -1)
	elif _thrown >= DARTS:
		_pause = 1.0
	else:
		_think = 0.85


func _show() -> void:
	board.lines = [
		[Content.t("game_you"), str(left[0]), Style.WORK if yours else Style.TEXT],
		[rival.display_name() if rival else "", str(left[1]), Style.TEXT if yours else Style.WORK],
		[Content.t("darts_darts"), str(DARTS - _thrown)],
	]
