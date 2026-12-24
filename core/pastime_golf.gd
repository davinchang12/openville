extends "res://core/pastime.gd"
## Three short holes on the links out of town, stroke for stroke against somebody who knows
## them. Look to turn where you face, hold for how hard, let go to hit; which club it takes
## is chosen for you. The mark on the meter is what would do it on a day without wind.
## Whoever lies further from the hole plays first; the fewer strokes, the better.
##
## A ball flies, bounces and rolls as the ground lets it: far on the green, less on the
## fairway, little in the rough and hardly at all out of the sand.

const Yard := preload("res://core/yard.gd")
const Plants := preload("res://core/plants.gd")

## tee, cup, how long the fairway is wide, and the sand: [x, z, how large].
const HOLES := [
	{"tee": Vector2(-44, -25), "cup": Vector2(20, -22), "sand": [Vector3(11, -28, 3.6), Vector3(24, -13.5, 3.0)]},
	{"tee": Vector2(44, -3), "cup": Vector2(-30, 3), "sand": [Vector3(-20, -3.5, 3.4), Vector3(-37.5, 8.5, 3.2)]},
	{"tee": Vector2(-44, 26), "cup": Vector2(36, 23), "sand": [Vector3(26, 28.5, 3.6), Vector3(29, 15.5, 3.0)]},
]
const GREEN := 7.5
const FAIRWAY := 7.0
const CUP := 0.12
const GRAVITY := 9.8
## Rolling is lost at so many m/s a second on each ground, and what is left of a bounce.
const ROLLS := {"green": 0.9, "fairway": 2.4, "rough": 5.5, "sand": 16.0}
const LIE := {"green": 1.0, "fairway": 1.0, "rough": 0.86, "sand": 0.62}
## [how fast at the fullest (m/s), how steep (radians), up to how far from the hole].
const CLUBS := {
	"iron": [31.0, 0.82, 999.0], "wedge": [21.0, 0.95, 38.0], "chip": [13.0, 0.9, 15.0], "putter": [6.5, 0.0, 12.0],
}
const FILLS := 1.25
const MOST := 7
const DROPS := 2.4  # m/s: faster than this it runs over the hole

var hole := 0
var strokes := [0, 0]
var here := [0, 0]  # strokes on this hole
var balls := [Vector3.ZERO, Vector3.ZERO]
var home := [false, false]
var facing := 0.0
var club := "iron"
var wind := Vector2.ZERO

var _level := 0.0
var _balls: Array[Node3D] = []
var _stick: Node3D
var _velocity := Vector3.ZERO
var _rolling := false
var _moving := false
var _moved := 0.0
var _filling := 0.0
var _ideal := 0.5
var _think := 0.0
var _swing := -1.0
var _from := Vector3.ZERO
var _hits := 0.0  # the meter it was hit at


func build() -> void:
	var gen: RefCounted = world.world_gen
	var place: Dictionary = gen.roads.yards[def["at"]["yard"]]
	var yard := Yard.new()
	yard.name = "Links"
	yard.setup(place, Vector2(0.0, 7.0), gen)
	yard.top_level = true
	add_child(yard)
	yard.finish()
	_level = place["center"].y + Yard.UP + 0.02 - global_position.y
	var half: Vector2 = place["size"] * 0.5
	var batch := MeshBatcher.new()
	_lay(batch, _slab(half.x - 0.2, half.y - 0.2), Vector3(0, 0.0, 0), 0.0, Color("5f7f3a"))
	for one: Dictionary in HOLES:
		var tee: Vector2 = one["tee"]
		var cup: Vector2 = one["cup"]
		var way := (cup - tee).normalized()
		var turn := atan2(way.x, way.y)
		var long := tee.distance_to(cup)
		# The fairway in stripes, as it is mown.
		for k in 10:
			var at := tee + way * (long * (k + 0.5) / 10.0)
			_lay(batch, _slab(FAIRWAY * (0.62 + 0.38 * sin(PI * (k + 0.8) / 10.6)), long / 20.0), Vector3(at.x, 0.006, at.y), turn, Color("6f9a41") if k % 2 == 0 else Color("7dab4b"))
		_lay(batch, _round(GREEN + 0.9, 0.05, 1.0), Vector3(cup.x, 0.012, cup.y), 0.0, Color("6f9a41"))
		_lay(batch, _round(GREEN, 0.04, 2.0), Vector3(cup.x, 0.018, cup.y), 0.0, Color("8cc257"))
		_lay(batch, _slab(2.2, 1.6), Vector3(tee.x, 0.016, tee.y), turn, Color("8cc257"))
		for side: float in [-1.0, 1.0]:
			var mark := tee + way.orthogonal() * side * 1.7
			batch.put(MeshBatcher.unit_arrays("sphere"), Transform3D(Basis.from_scale(Vector3.ONE * 0.16), Vector3(mark.x, _level + 0.08, mark.y)), Color("e8462f"), "plastic")
		for pit: Vector3 in one["sand"]:
			_lay(batch, _round(pit.z + 0.35, 0.12, pit.x), Vector3(pit.x, 0.02, pit.y), 0.0, Color("4f6d31"))
			_lay(batch, _round(pit.z, 0.12, pit.x), Vector3(pit.x, 0.026, pit.y), 0.0, Color("e4cf9a"))
		# The hole, its pin and its flag.
		_lay(batch, _round(CUP, 0.0, 0.0), Vector3(cup.x, 0.03, cup.y), 0.0, Color("141a10"))
		var foot := Vector3(cup.x, _level, cup.y)
		bar(batch, foot, foot + Vector3(0, 2.3, 0), 0.03, Color("f4f2ea"), "plastic")
		var flag: Array[PackedVector3Array] = []
		for k in 6:
			var u := k / 5.0
			flag.append(PackedVector3Array([Vector3(0.012, lerpf(1.86, 2.06, u), 0), Vector3(0, lerpf(2.28, 2.1, u), 0), Vector3(-0.012, lerpf(1.86, 2.06, u), 0)]))
			for i in 3:
				flag[k][i] += Vector3(sin(u * 5.0) * 0.05, 0, u * 0.62)
		batch.put(Shapes.loft(flag), Transform3D(Basis.IDENTITY, foot), Color("e8462f"), "cloth")
	show_batch(batch, 520.0)
	_plant(half)
	for k in 2:
		batch = MeshBatcher.new()
		batch.put(MeshBatcher.unit_arrays("sphere"), Transform3D(Basis.from_scale(Vector3.ONE * 0.075), Vector3(0, 0.037, 0)), Color("fbfaf5") if k == 0 else Color("f3a13b"), "plastic")
		_balls.append(loose(batch))
	batch = MeshBatcher.new()
	bar(batch, Vector3(0, -1.0, 0), Vector3(0, 0.0, 0), 0.016, Color("b9bec2"))
	bar(batch, Vector3(0, -0.22, 0), Vector3(0, 0.06, 0), 0.03, Color("26282b"), "rubber")
	batch.put(Shapes.rounded_box(Vector3(0.05, 0.06, 0.12), 0.015), Transform3D(Basis.IDENTITY, Vector3(0, -1.0, -0.03)), Color("8d949a"), "metal")
	_stick = loose(batch)


## Flat things lying on each other: each a little above the last.
func _lay(batch: MeshBatcher, shape: Array, at: Vector3, turn: float, color: Color) -> void:
	batch.put(shape, Transform3D(Basis(Vector3.UP, turn), Vector3(at.x, _level + at.y, at.z)), color, "paint")


static func _slab(half_wide: float, half_long: float) -> Array:
	var points := PackedVector3Array([Vector3(-half_wide, 0, -half_long), Vector3(half_wide, 0, -half_long), Vector3(half_wide, 0, half_long), Vector3(-half_wide, 0, -half_long), Vector3(half_wide, 0, half_long), Vector3(-half_wide, 0, half_long)])
	var normals := PackedVector3Array()
	normals.resize(6)
	normals.fill(Vector3.UP)
	return [points, normals]


## A round patch, not quite round (`wild`), each in its own way (`own`).
static func _round(radius: float, wild: float, own: float) -> Array:
	const AROUND := 36
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var rim: Array[Vector3] = []
	for k in AROUND:
		var a := TAU * k / AROUND
		rim.append(Vector3(cos(a), 0, sin(a)) * radius * (1.0 - wild + wild * (sin(a * 2.0 + own) + 0.6 * sin(a * 3.0 + own * 1.7)) * 0.62))
	for k in AROUND:
		points.append_array([Vector3.ZERO, rim[k], rim[(k + 1) % AROUND]])
	normals.resize(points.size())
	normals.fill(Vector3.UP)
	return [points, normals]


## Trees between the holes and round about, one mesh for all of them.
func _plant(half: Vector2) -> void:
	var own := RandomNumberGenerator.new()
	own.seed = 41
	var spots: Array[Transform3D] = []
	while spots.size() < 34:
		var at := Vector2(own.randf_range(-half.x + 2.0, half.x - 2.0), own.randf_range(-half.y + 2.0, half.y - 2.0))
		var edge := minf(half.x - absf(at.x), half.y - absf(at.y))
		if ground_at(Vector3(at.x, 0, at.y)) == "rough" and (edge < 5.0 or absf(absf(at.y) - 12.5) < 2.2) and _clear_of_play(at):
			spots.append(Transform3D(Basis(Vector3.UP, own.randf() * TAU).scaled(Vector3.ONE * own.randf_range(0.65, 1.05)), Vector3(at.x, _level, at.y)))
	for near: bool in [true, false]:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = Plants.mesh("tree", near)
		many.instance_count = spots.size()
		for k in spots.size():
			many.set_instance_transform(k, spots[k])
		var trees := MultiMeshInstance3D.new()
		trees.multimesh = many
		trees.material_override = Plants.material()
		trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		trees.visibility_range_end = 90.0 if near else 600.0
		trees.visibility_range_begin = 0.0 if near else 90.0
		add_child(trees)


static func _clear_of_play(at: Vector2) -> bool:
	for one: Dictionary in HOLES:
		var a: Vector2 = one["tee"]
		var b: Vector2 = one["cup"]
		if Geometry2D.get_closest_point_to_segment(at, a - (b - a).normalized() * 8.0, b).distance_to(at) < FAIRWAY + 1.5:
			return false
	return true


## What the ground is there.
static func ground_at(at: Vector3) -> String:
	var p := Vector2(at.x, at.z)
	for one: Dictionary in HOLES:
		for pit: Vector3 in one["sand"]:
			if p.distance_to(Vector2(pit.x, pit.y)) < pit.z * 0.94:
				return "sand"
		var cup: Vector2 = one["cup"]
		var tee: Vector2 = one["tee"]
		if p.distance_to(cup) < GREEN or p.distance_to(tee) < 1.9:
			return "green"
		if Geometry2D.get_closest_point_to_segment(p, tee, cup).distance_to(p) < FAIRWAY * 0.8:
			return "fairway"
	return "rough"


# --- Going round ----------------------------------------------------------------------------

func start() -> void:
	strokes = [0, 0]
	hole = 0
	_tee_off()


func clear() -> void:
	for ball in _balls:
		ball.visible = false
	_stick.visible = false


func _cup() -> Vector3:
	var at: Vector2 = HOLES[hole]["cup"]
	return Vector3(at.x, _level + 0.03, at.y)


func _tee_off() -> void:
	here = [0, 0]
	home = [false, false]
	var tee: Vector2 = HOLES[hole]["tee"]
	for k in 2:
		balls[k] = Vector3(tee.x, _level + 0.03, tee.y + (k * 2 - 1) * 0.35)
		_balls[k].position = balls[k]
		_balls[k].visible = true
	wind = Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(0.0, 3.0)
	board.say(Content.t("golf_hole", [hole + 1, roundi(tee.distance_to(HOLES[hole]["cup"]))]))
	_next(hole % 2 == 0)


func _next(you: bool) -> void:
	yours = you
	_moving = false
	_swing = -1.0
	_filling = 0.0
	_think = 1.6
	var at: Vector3 = balls[0 if you else 1]
	var to := _cup() - at
	facing = atan2(-to.x, -to.z)
	var far := Vector2(to.x, to.z).length()
	club = "iron"
	for name_: String in ["wedge", "chip"]:
		if far <= float(CLUBS[name_][2]):
			club = name_
	if ground_at(at) == "green" and far <= float(CLUBS["putter"][2]):
		club = "putter"
	_ideal = meter_for(club, ground_at(at), far)
	_stand()
	_stick.visible = true
	_show()


func _stand() -> void:
	var at: Vector3 = balls[0 if yours else 1]
	var way := Basis(Vector3.UP, facing)
	var feet := at + way * Vector3(-0.62, 0, 0.05)
	feet.y = _level
	# (Side on to where it is to go.)
	if yours:
		stand_at(feet, facing - PI * 0.5)
		place_rival(at + way * Vector3(2.4, 0, 2.6) * Vector3(1, 0, 1) + Vector3.UP * (_level - at.y), facing + 0.5)
	else:
		place_rival(feet, facing - PI * 0.5)
		stand_at(at + way * Vector3(2.4, 0, 2.6) + Vector3.UP * (_level - at.y), facing + 0.5)


## How far a ball goes, hit so hard with a club from such a lie, flat and without wind (m).
static func goes(with: String, lie: String, meter: float) -> float:
	var speed: float = float(CLUBS[with][0]) * meter * float(LIE[lie])
	var steep := float(CLUBS[with][1])
	var at := Vector2.ZERO
	var v := Vector2(cos(steep), sin(steep)) * speed
	const STEP := 1.0 / 60.0
	for k in 900:
		if v.y != 0.0 or at.y > 0.0:
			v.y -= GRAVITY * STEP
			v -= v * 0.05 * STEP
			at += v * STEP
			if at.y <= 0.0:
				at.y = 0.0
				v = _bounced(v, "green")
		else:
			v.x = move_toward(v.x, 0.0, float(ROLLS["green"]) * STEP)
			at.x += v.x * STEP
			if v.x <= 0.0:
				break
	return at.x


static func _bounced(v: Vector2, on: String) -> Vector2:
	var keeps: float = {"green": 0.55, "fairway": 0.6, "rough": 0.38, "sand": 0.05}[on]
	var up := -v.y * (0.28 if on != "sand" else 0.0)
	return Vector2(v.x * keeps, up if up > 1.0 else 0.0)


static func meter_for(with: String, lie: String, far: float) -> float:
	var low := 0.05
	var high := 1.0
	for k in 11:
		var mid := (low + high) * 0.5
		if goes(with, lie, mid) < far:
			low = mid
		else:
			high = mid
	return (low + high) * 0.5


func step(delta: float) -> void:
	var who := 0 if yours else 1
	var at: Vector3 = balls[who]
	if _moving:
		_roll(delta)
		return
	var way := Basis(Vector3.UP, facing)
	var low := 1.0 if club != "putter" else 0.62
	film(at + way * Vector3(0.5, 2.0 * low, 3.6 * low), at + way * Vector3(0, 0.4, -9.0 * low), 52.0, 1.0 if _think > 1.55 else minf(1.0, 9.0 * delta))
	if _swing >= 0.0:
		_swing += delta / 0.16
		if _swing >= 1.0:
			_hit()
		_place_stick(lerpf(1.9 * _hits, -0.1, minf(_swing, 1.0)))
		return
	_think -= delta
	if yours:
		facing -= look.x + move.x * 0.5 * delta
		_stand()
		board.sweet = Vector2(_ideal - 0.035, _ideal + 0.035)
		if holding:
			_filling += delta / FILLS
		var meter := pingpong(_filling, 1.0)
		board.meter = meter
		_place_stick(1.9 * meter)
		if released and meter > 0.03:
			_swing_at(meter)
	else:
		board.meter = -1.0
		_place_stick(1.9 * clampf(1.0 - _think, 0.0, 0.6))
		if _think <= 0.0:
			facing += dice.randfn(0.0, lerpf(0.09, 0.014, skill()))
			_swing_at(clampf(_ideal * (1.0 + dice.randfn(0.0, lerpf(0.17, 0.035, skill()))), 0.05, 1.0))


func _swing_at(meter: float) -> void:
	_hits = meter
	_swing = 0.0
	board.meter = -1.0


## The club beside the ball, so far back.
func _place_stick(back: float) -> void:
	var at: Vector3 = balls[0 if yours else 1]
	var way := Basis(Vector3.UP, facing)
	_stick.transform = Transform3D(way * Basis(Vector3.RIGHT, back) * Basis(Vector3.BACK, -0.35), at + way * Vector3(-0.38, 0.98, 0.04))


func _hit() -> void:
	var who := 0 if yours else 1
	var lie := ground_at(balls[who])
	var speed: float = float(CLUBS[club][0]) * _hits * float(LIE[lie])
	var steep := float(CLUBS[club][1])
	var way := Basis(Vector3.UP, facing) * Vector3.FORWARD
	_velocity = way * cos(steep) * speed + Vector3.UP * sin(steep) * speed
	_from = balls[who]
	_rolling = steep == 0.0
	_moving = true
	_moved = 0.0
	here[who] += 1
	strokes[who] += 1
	_swing = -1.0
	sound("sounds/club.wav", balls[who], 2.0 if club != "putter" else -8.0)
	_show()


func _roll(delta: float) -> void:
	var who := 0 if yours else 1
	var at: Vector3 = balls[who]
	var floor_y := _level + 0.03
	_moved += delta
	const STEPS := 3
	var over_it := false
	for k in STEPS:
		var step_by := delta / STEPS
		if not _rolling:
			_velocity.y -= GRAVITY * step_by
			_velocity -= _velocity * 0.05 * step_by
			_velocity += Vector3(wind.x, 0, wind.y) * 0.28 * step_by
			at += _velocity * step_by
			if at.y <= floor_y and _velocity.y < 0.0:
				at.y = floor_y
				var flat := Vector3(_velocity.x, 0, _velocity.z)
				var after := _bounced(Vector2(flat.length(), _velocity.y), ground_at(at))
				_velocity = flat.normalized() * after.x + Vector3.UP * after.y
				_rolling = after.y == 0.0
				sound("sounds/ball_bounce.wav", at, -14.0, 1.8)
		else:
			_velocity = _velocity.move_toward(Vector3.ZERO, float(ROLLS[ground_at(at)]) * step_by)
			at += _velocity * step_by
			var to := _cup() - at
			if Vector2(to.x, to.z).length() < CUP and _velocity.length() < DROPS:
				over_it = true
				break
	balls[who] = at
	_balls[who].position = at
	_stick.visible = _moved < 0.4
	var way := (at - _from) * Vector3(1, 0, 1)
	way = way.normalized() if way.length() > 0.5 else Basis(Vector3.UP, facing) * Vector3.FORWARD
	film(at - way * 5.5 + Vector3(0, 2.2, 0), at + way * 2.0, 50.0, minf(1.0, 5.0 * delta))
	if over_it:
		home[who] = true
		_balls[who].visible = false
		sound("sounds/dart.wav", at, 4.0, 0.7)
		board.say(Content.t("golf_in", [here[who]]), Style.WORK if yours else Style.TEXT)
		_done()
		return
	var half: Vector2 = Vector2(52, 36)
	if absf(at.x) > half.x or absf(at.z) > half.y:
		# Lost: a stroke more, and back to where it was hit from.
		here[who] += 1
		strokes[who] += 1
		balls[who] = _from
		_balls[who].position = _from
		board.say(Content.t("golf_out"), Style.LOSS)
		_done()
	elif _rolling and _velocity.length() < 0.02 or _moved > 25.0:
		_done()


func _done() -> void:
	_moving = false
	var who := 0 if yours else 1
	if here[who] >= MOST:
		home[who] = true
		_balls[who].visible = false
	_show()
	if home[0] and home[1]:
		hole += 1
		if hole >= HOLES.size():
			hole = HOLES.size() - 1
			_stick.visible = false
			over.emit(signi(strokes[1] - strokes[0]))
			return
		_tee_off()
		return
	var you: bool = not home[0]
	if not home[0] and not home[1]:
		you = balls[0].distance_to(_cup()) >= balls[1].distance_to(_cup())
	_next(you)


func _show() -> void:
	var at: Vector3 = balls[0 if yours else 1]
	board.lines = [
		[Content.t("golf_hole_now"), "%d/%d" % [hole + 1, HOLES.size()]],
		[Content.t("game_you"), str(strokes[0]), Style.WORK if yours else Style.TEXT],
		[rival.display_name() if rival else "", str(strokes[1]), Style.TEXT if yours else Style.WORK],
		[Content.t("golf_" + club), Content.t("golf_metres", [roundi(at.distance_to(_cup()))])],
		[Content.t("golf_wind"), Content.t("golf_blows", [roundi(wind.length()), _where_it_blows()])],
	]


## Which way the wind goes, as you stand: with you, to the right, against you, to the left.
func _where_it_blows() -> String:
	var turned := wrapf(atan2(wind.x, -wind.y) + facing, 0.0, TAU)
	return Content.t(["golf_with", "golf_right", "golf_against", "golf_left"][roundi(turned / (TAU / 4.0)) % 4])
