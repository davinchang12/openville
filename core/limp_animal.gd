extends "res://core/slack.gd"
## An animal nobody holds up any more: shot, run over, asleep of a dart. Its legs give one after the
## other, it goes over onto a side and lies there, legs, neck and tail slack on what is under it; a
## bird shot in the air turns over and drops. What the ground, walls, cars and water do to it is the
## same as for people: core/slack.gd.
##
## Which points it has and how far each joint goes comes out of what its kind says of its body
## ("body" in content/**/animals, core/animal_mesh.gd): this knows no animal by name. The trunk is
## a handful of points that keep their shape, and so are not held together one by one; the legs of
## what stands high are points too. Of small and of sprawling ones the legs, and of all the tail and
## the ears, are only drawn after the rest (`bend`).

const Shape := preload("res://core/animal_mesh.gd")

## The points of the trunk that all have. After these the left and right of the legs' roots (or of the
## shoulders of the wings), then the head (if there is a neck), the mouth, three for each leg, and
## one for each open wing.
enum { RUMP, BELLY, CHEST, NECK }
## Legs shorter than this are only drawn (m).
const LEGS_FROM := 0.2
## How far a joint goes from where it is standing, to and fro (radians, the leg seen from its side),
## and how far a leg goes in and out (of its length).
const FRONT := [Vector2(-1.0, 0.9), Vector2(-1.3, 0.4), Vector2(-0.12, 1.7)]
const HIND := [Vector2(-1.0, 1.1), Vector2(-1.0, 0.8), Vector2(-0.8, 0.8)]
const OUT := Vector2(-0.45, 0.30)
const OUT_BELOW := 0.12
## A knee never goes through straight (radians).
const STAYS_BENT := Vector2(0.15, -0.08)
## (A gallop goes further than a dead leg does: it is let in over so long, s.)
const EASES := 0.35
## How far the neck bends any way, and the head on it (radians).
const NECK_BENDS := 1.2
const HEAD_NODS := 0.6
## How much of what is off in the shape of the trunk is put right each time.
const STIFF := 0.35
## How long before there is nothing in the legs any more (s), how hard they hold until then, and how
## much sooner those of the side it falls to give.
const TONE := {&"shot": 0.2, &"struck": 0.2, &"air": 0.2, &"sleep": 0.55}
const HOLDS := 0.35
const UNEVEN := 0.6
## Nothing balances on its feet or its back: over it goes to one side (m/s²), and rolls (the more, the
## lower it is built, and the longer it has not) until it lies on that side.
const TOPPLES := 5.0
const ROLLS := 14.0
const ROLLS_LEAST := 0.3  # m
const ROLLS_ON := Vector2(4.0, 6.0)
## It goes to the side it leans to by this much (the up of its right).
const LEANS := 0.25
## Once it is as good as on its side, and down, its own weight holds it there: of the roll it came with
## it keeps so much less with each step.
const SETTLES := 0.6
const ROLL_KEPT := 0.5
## On its side by this much, it lies as it should; and so long after it came down, however it does (s).
const ON_ITS_SIDE := 0.75
const LIES_AFTER := 1.6
## Slack, a leg is as long as this of what it would be straight, and some a little more.
const OPEN := 0.66
const OPEN_MORE := 0.12
const OPENS := 0.12
## The air holds an open wing so much each step.
const WING_IN_AIR := 0.86
const WING_DOWN := 0.97
## Once down none stands up: steeper than this (of its length) it topples over, so fast (m/s²), and may
## then lie so far across the body (of its length).
const WING_UP := 0.4
const WING_TOPPLES := 14.0
const WING_OVER := -0.35
const WING_THICK := 0.02
## How a small one's legs hang (radians): front and hind, each joint.
const HANG := [[0.5, -0.7, -0.9], [-0.35, 0.7, -1.1]]


## What a kind falls as, of one sex, with its wings open or not.
class Plan:
	var shape: Shape
	## It goes on its belly as it is: it has no side to fall to.
	var low := false
	## Standing still: where each point is, how thick and heavy.
	var at := PackedVector3Array()
	var thick := PackedFloat32Array()
	var kilos: Array[float] = []
	var on := PackedInt32Array()  # the bone it goes with
	var trunk := 0
	var pairs: Array[Vector2i] = []
	var head := -1
	var mouth := -1
	var neck_bone := -1
	var head_bone := -1
	## {"ids": [4], "side", "front", "limits": [3], "out", "bones", "rests": [3], "long": of all of it}
	var legs: Array[Dictionary] = []
	## Those only drawn, as `Shape.legs` has them.
	var drawn: Array[Dictionary] = []
	## {"id", "root", "side", "bones", "rest"}
	var wings: Array[Dictionary] = []
	## [bone, to the next, how thick]
	var tail: Array[Array] = []
	var ends := PackedInt32Array()
	var shares := PackedFloat32Array()
	var long := PackedFloat32Array()
	## Two points that are never nearer than so (m).
	var apart_ends := PackedInt32Array()
	var apart_shares := PackedFloat32Array()
	var apart := PackedFloat32Array()
	var middle := Vector3.ZERO
	var weight := 0.0
	var rest := Basis.IDENTITY
	var chest_rest := Basis.IDENTITY

	## Seen from above it: to the right, up, and back.
	func frame(p: PackedVector3Array) -> Basis:
		var right := Vector3.ZERO
		for two in pairs:
			right += p[two.y] - p[two.x]
		return facing(right, p[RUMP] - p[CHEST])

	static func facing(right: Vector3, back: Vector3) -> Basis:
		var z := back.normalized()
		var x := (right - z * right.dot(z)).normalized()
		return Basis(x, z.cross(x), z)

	func chest_of(p: PackedVector3Array) -> Basis:
		return facing(p[pairs[0].y] - p[pairs[0].x], p[BELLY] - p[NECK])

	func add(where: Vector3, how_thick: float, how_heavy: float, bone: int) -> int:
		at.append(where)
		thick.append(how_thick)
		kilos.append(how_heavy)
		on.append(bone)
		return at.size() - 1

	func stick(a: int, b: int) -> void:
		ends.append(a)
		ends.append(b)
		long.append(at[a].distance_to(at[b]))

	func keep_apart(a: int, b: int, least: float) -> void:
		apart_ends.append(a)
		apart_ends.append(b)
		apart.append(least)


static var _plans: Dictionary = {}

var _plan: Plan
var _how := &"shot"
var _own := 0.5
## The side it goes to: -1 its left, 1 its right.
var _side := 1.0
## How each point was held as it was let go, seen from the trunk, and for how long it still is.
var _held := PackedVector3Array()
var _keeps := PackedFloat32Array()
var _came_down := false
## What answers how high the land is where nothing solid is yet (core/wildlife.gd).
var _land: Node
## As it is drawn, in its own node: how each bone is turned, and where it is; and how far what is only
## drawn has let go (0 to 1).
var _turned: Array[Quaternion] = []
var _place := PackedVector3Array()
var _let := 1.0
## What is under the end of each joint of the tail, as a plane, and where that end was drawn last. One
## of them asks for it every so many steps.
var _tail_up := PackedVector3Array()
var _tail_level := PackedFloat32Array()
var _tail_ends := PackedVector3Array()
var _tail_turn := 0
const TAIL_FEELS := 3


# --- What it is made of ----------------------------------------------------------------------------

static func plan_of(shape: Shape, def: Dictionary, male: bool, open: bool) -> Plan:
	var key := "%s %s %s" % [def["id"], male, open]
	if not _plans.has(key):
		_plans[key] = _planned(shape, def["body"], "male" if male else "female", open)
	return _plans[key]


## A row of a part where it is at `where` along `axis`: [x, y, z, half across, half up].
static func _row_at(rows: Array, axis: int, where: float) -> Array:
	var best: Array = rows[0]
	for i in rows.size() - 1:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		if minf(a[axis], b[axis]) <= where and where <= maxf(a[axis], b[axis]) and a[axis] != b[axis]:
			var share := (where - float(a[axis])) / (float(b[axis]) - float(a[axis]))
			var out := []
			for n in 5:
				out.append(lerpf(a[n], b[n], share))
			return out
		if absf(float(b[axis]) - where) < absf(float(best[axis]) - where):
			best = b
	return best


static func _rows_of(parts: Array, on: String) -> Array:
	for part: Dictionary in parts:
		if part["on"] == on:
			return part["rows"]
	return []


static func _planned(shape: Shape, body: Dictionary, sex: String, open: bool) -> Plan:
	var plan := Plan.new()
	plan.shape = shape
	plan.low = body.has("sprawl")
	var parts: Array = body["parts"].filter(func(part: Dictionary) -> bool: return part.get("only", sex) == sex)
	var rows := _rows_of(parts, "trunk")
	plan.head_bone = shape.bone(&"head")
	plan.neck_bone = shape.bone(&"neck") if shape.bone(&"neck") >= 0 else plan.head_bone
	# The roots of the legs, left and right, the front ones first; a bird has its wings for them.
	var roots: Array[Array] = [[], []]
	var stands := 0.0
	for leg in shape.legs:
		var points: Array[Vector3] = leg["points"]
		roots[0 if leg["front"] else 1].append(points[0])
		stands = maxf(stands, points[0].y)
	var winged := roots[0].is_empty() and not shape.wings.is_empty()
	if winged:
		for wing in shape.wings:
			roots[0].append(shape.at[wing["bones"][0]])
	var ahead: float = roots[0][0].z if not roots[0].is_empty() else shape.at[plan.neck_bone].z
	var behind: float = roots[1][0].z if not roots[1].is_empty() else shape.at[0].z + 0.03
	for k in 3:
		var row := _row_at(rows, 2, [behind, (ahead + behind) * 0.5, ahead][k])
		plan.add(Vector3(0.0, row[1], row[2]), row[4] if plan.low else row[3], [3.0, 4.0, 4.0][k], shape.chest if k == CHEST else 0)
	plan.add(shape.at[plan.neck_bone], _row_at(rows, 2, shape.at[plan.neck_bone].z)[3], 1.5, plan.neck_bone)
	for k in 2:
		if roots[k].size() == 2:
			var bone := shape.chest if k == 0 and not winged else 0
			plan.pairs.append(Vector2i(plan.add(roots[k][0], 0.0, 1.0, bone), plan.add(roots[k][1], 0.0, 1.0, bone)))
	plan.trunk = plan.at.size()
	_plan_the_head(plan, parts, rows)
	for leg in shape.legs:
		if stands < LEGS_FROM or plan.low:
			plan.drawn.append(leg)
		else:
			_plan_a_leg(plan, leg, _rows_of(parts, leg["kind"]))
	_keep_legs_apart(plan)
	if open:
		var tips := _rows_of(parts, "wing")
		var tip: Array = tips[-2]
		for i in shape.wings.size():
			var wing := shape.wings[i]
			var side: float = wing["side"]
			var root := plan.pairs[0].x if side < 0.0 else plan.pairs[0].y
			var id := plan.add(Vector3(float(tip[0]) * side, tip[1], tip[2]), 0.01, 0.15, wing["bones"][1])
			plan.stick(root, id)
			plan.wings.append({"id": id, "root": root, "side": side, "bones": wing["bones"], "rest": plan.at[id] - shape.at[wing["bones"][0]]})
	var tail := _rows_of(parts, "tail")
	for k in shape.tail.size():
		var bone := shape.tail[k]
		var next := shape.at[shape.tail[k + 1]] - shape.at[bone] if k + 1 < shape.tail.size() else (shape.at[bone] - shape.at[shape.parents[bone]]) * 0.9
		plan.tail.append([bone, next, float(_row_at(tail, 2, shape.at[bone].z + next.z * 0.5)[4]) if not tail.is_empty() else 0.02])
	for k in plan.long.size():
		_split(plan.ends, k, plan.kilos, plan.shares)
	for k in plan.apart.size():
		_split(plan.apart_ends, k, plan.kilos, plan.apart_shares)
	for i in plan.trunk:
		plan.middle += plan.at[i] * plan.kilos[i]
		plan.weight += plan.kilos[i]
	plan.middle /= plan.weight
	plan.rest = plan.frame(plan.at).transposed()
	plan.chest_rest = plan.chest_of(plan.at).transposed()
	return plan


static func _split(ends: PackedInt32Array, k: int, kilos: Array[float], shares: PackedFloat32Array) -> void:
	var a := 1.0 / kilos[ends[k * 2]]
	var b := 1.0 / kilos[ends[k * 2 + 1]]
	shares.append(a / (a + b))
	shares.append(b / (a + b))


static func _plan_the_head(plan: Plan, parts: Array, rows: Array) -> void:
	var shape := plan.shape
	var last: int = NECK
	if plan.head_bone != plan.neck_bone:
		# (Antlers keep it off the ground.)
		var horns := 0.0
		for part: Dictionary in parts:
			if part["on"] == "head" and part.get("pair", false):
				for row: Array in part["rows"]:
					horns = maxf(horns, absf(row[0]))
		last = plan.add(shape.at[plan.head_bone], maxf(_row_at(rows, 2, shape.at[plan.head_bone].z)[3], horns * 0.75), 1.2, plan.head_bone)
		plan.head = last
		plan.stick(NECK, last)
	plan.mouth = plan.add(shape.mouth, rows[-2][3], 0.5, plan.head_bone)
	plan.stick(last, plan.mouth)


static func _plan_a_leg(plan: Plan, leg: Dictionary, rows: Array) -> void:
	var points: Array[Vector3] = leg["points"]
	var side: float = leg["side"]
	var front: bool = leg["front"]
	var pair := plan.pairs[0 if front else -1]
	var ids := PackedInt32Array([pair.x if side < 0.0 else pair.y])
	var bends := PackedFloat32Array()
	var rests := PackedVector3Array()
	var long := 0.0
	for k in 3:
		ids.append(plan.add(points[k + 1], maxf(0.012, float(_row_at(rows, 1, points[k + 1].y)[3]) * 0.9), [0.9, 0.5, 0.35][k], leg["bones"][mini(k + 1, 2)]))
		plan.stick(ids[k], ids[k + 1])
		rests.append(points[k + 1] - points[k])
		long += rests[k].length()
		bends.append(atan2(rests[k].z, -rests[k].y))
	var stands := [bends[0], bends[1] - bends[0], bends[2] - bends[1]]
	var limits := PackedVector2Array()
	for k in 3:
		limits.append((FRONT[k] if front else HIND[k]) + Vector2.ONE * float(stands[k]))
	if front:
		limits[1].y = minf(0.0, limits[1].y)
	else:
		limits[1].x = maxf(STAYS_BENT.x, limits[1].x)
		limits[2].y = minf(STAYS_BENT.y, limits[2].y)
	var out := rests[0].x * side / rests[0].length()
	plan.legs.append({"ids": ids, "side": side, "front": front, "limits": limits, "out": OUT + Vector2.ONE * out, "bones": leg["bones"], "rests": rests, "long": long})


## A left leg does not go through the right one, nor either into the belly.
static func _keep_legs_apart(plan: Plan) -> void:
	for front: bool in [true, false]:
		var two := plan.legs.filter(func(leg: Dictionary) -> bool: return leg["front"] == front)
		if two.size() == 2:
			var a: PackedInt32Array = two[0]["ids"]
			var b: PackedInt32Array = two[1]["ids"]
			var gap := plan.at[a[0]].distance_to(plan.at[b[0]])
			plan.keep_apart(a[1], b[1], gap * 0.7)
			plan.keep_apart(a[3], b[3], maxf(plan.thick[a[3]] + plan.thick[b[3]], gap * 0.35))
			plan.keep_apart(a[2], b[2], gap * 0.45)
	for leg in plan.legs:
		plan.keep_apart(leg["ids"][2], BELLY, plan.thick[BELLY])


# --- Let go ----------------------------------------------------------------------------------------

## Lets go of what these bones hold, going at `going` (m/s). `how`: one of TONE. `own`: which of all
## animals it is (0 to 1). `gap`: how far off it is, as large as it is seen (m).
func begin(bones: Skeleton3D, plan: Plan, going: Vector3, how: StringName, own: float, gap: float, land: Node) -> void:
	_plan = plan
	_beast = true
	_how = how
	_own = own
	_land = land
	_size = bones.scale.x
	_ends = plan.ends
	_shares = plan.shares
	_trunk = plan.trunk
	_heart = BELLY
	_kilos = plan.kilos
	var frame := bones.global_transform
	for i in plan.at.size():
		var bone := plan.on[i]
		_p.append(frame * (bones.get_bone_global_pose(bone) * (plan.at[i] - plan.shape.at[bone])))
		_thick.append(plan.thick[i] * _size)
		_grips.append(GRIP)
		_keeps.append(0.8)
	for one in plan.long:
		_long.append(one * _size)
	for one in plan.tail:
		_tail_up.append(Vector3.UP)
		_tail_level.append(NOWHERE)
	var middle := _middle(_p)
	var trunk := plan.frame(_p)
	_side = 1.0 if own > 0.5 else -1.0
	if Vector2(going.x, going.z).length() > 1.0 and absf(trunk.x.dot(going)) > 0.1:
		_side = signf(trunk.x.dot(going))
	for leg in plan.legs:
		var first := 1.0 if leg["side"] == _side else -1.0
		if leg["front"] != (own * 10.0 - floorf(own * 10.0) < 0.6):
			first *= 0.7
		for k in [1, 2, 3]:
			_keeps[leg["ids"][k]] = 1.0 - UNEVEN * first
			_grips[leg["ids"][k]] = GRIP if k < 3 else GRIP * 0.5
	var spin := Vector3.UP * (own * 2.0 - 1.0) * (1.6 if how == &"struck" else 0.6)
	if how == &"air":
		spin = trunk.z * _side * (5.0 + 4.0 * own) - trunk.x * 3.0
	elif how == &"struck":
		spin -= trunk.z * _side * 2.2
	var seen_from := trunk.transposed()
	for at in _p:
		_held.append(seen_from * (at - middle))
		_q.append(at - (going + spin.cross(at - middle)) * STEP)
	var low := INF
	for at in _p:
		low = minf(low, at.y)
	_at = Vector3(middle.x, low, middle.z)
	_let_go(bones.get_world_3d().direct_space_state, middle)
	_from_eye = gap


func _middle(p: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for i in _trunk:
		sum += p[i] * _kilos[i]
	return sum / _plan.weight


## Where the middle of it is, and what it goes at (m/s).
func whereabouts() -> Vector3:
	return _middle(_p)


func speed() -> Vector3:
	return (_middle(_p) - _middle(_q)) / STEP


## On by so much time (s).
func fall_on(delta: float, gap: float) -> void:
	go_on(delta, _at, Vector3.ZERO, Vector3.ZERO)
	_from_eye = gap


## The land goes on where nothing solid is yet: far from you, seen through a rifle's glass.
func _unseen_ground(_i: int, at: Vector3) -> float:
	var ground: float = _land.ground(at.x, at.z) if _land else _at.y
	return ground if at.y > ground - 1.5 else NOWHERE


# --- A step ----------------------------------------------------------------------------------------

func _step(_going: Vector3) -> void:
	time += STEP
	var p := _p
	var q := _q
	_was = p.duplicate()
	if down_for >= 0.0:
		down_for += STEP
	var plan := _plan
	var trunk := _trunk
	var points := p.size()
	var frame := plan.frame(p)
	var tips := frame.x.y
	var over := 1.0 - absf(tips)  # 1: on its feet or on its back, 0: on its side
	var middle := _middle(p)
	var aside := Vector3.ZERO
	var rolls := Vector3.ZERO
	if absf(tips) > LEANS:
		_side = -signf(tips)
	if plan.low:
		rolls = frame.z * (-tips * signf(frame.y.y) * ROLLS / ROLLS_LEAST * STEP * STEP)
	elif _how != &"air" or down_for >= 0.0:
		if frame.y.y > 0.0:
			aside = Vector3(frame.x.x, 0.0, frame.x.z) * (_side * TOPPLES * minf(over * 2.0, 1.0) * STEP * STEP)
		var more := minf(1.0 + maxf(down_for, 0.0) * ROLLS_ON.x, ROLLS_ON.y) * minf(over * 2.5, 1.0)
		rolls = frame.z * (-_side * signf(frame.y.y) * ROLLS / maxf(ROLLS_LEAST, plan.at[BELLY].y * _size) * more * STEP * STEP)
	var had := 0.0
	var first_wing := points - plan.wings.size()
	for i in points:
		var at := p[i]
		var v := (at - q[i]) * 0.998
		v.y -= GRAVITY * STEP * STEP
		if i < trunk:
			v += aside + rolls.cross(at - middle)
		elif i >= first_wing:
			v *= WING_IN_AIR if down_for < 0.0 else WING_DOWN
			if down_for >= 0.0:
				v += _topples(p, plan.wings[i - first_wing], frame) * (WING_TOPPLES * STEP * STEP)
		if at.y < _water:
			v = _borne(v, at)
		q[i] = at
		p[i] = at + v
		had += v.length_squared() * _kilos[i]
	if down_for >= 0.0 and over < SETTLES and not plan.low:
		_settle(p, q, frame.z, middle)
	_pressed.fill(0.0)
	_hold_on(p)
	_put_right(p, over)
	_let_no_more_out(p, q, had)
	_grip(p, q)
	if down_for >= 0.0 and not _came_down:
		_came_down = true
		for i in range(trunk, points):
			_grips[i] = SHOES
	_no_snap(p)
	_come_to_rest(p, plan.low or down_for > LIES_AFTER or absf(plan.frame(p).x.y) > ON_ITS_SIDE and not plan.wings.any(func(wing: Dictionary) -> bool: return _topples(p, wing, frame) != Vector3.ZERO))
	_feel_some()
	if not _tail_ends.is_empty() and _look % TAIL_FEELS == 0:
		_tail_turn = (_tail_turn + 1) % _tail_ends.size()
		_feel_tail(_tail_turn, p[RUMP].y)


## The way a wing that stands up goes over (ZERO: it does not stand).
func _topples(p: PackedVector3Array, wing: Dictionary, frame: Basis) -> Vector3:
	var way := p[wing["id"]] - p[wing["root"]]
	var long := way.length()
	if way.y < WING_UP * long:
		return Vector3.ZERO
	var flat := Vector3(way.x, 0.0, way.z)
	if flat.length() < 0.2 * long:
		flat = Vector3(frame.y.x, 0.0, frame.y.z)  # (over its back)
	return flat.normalized()


## It does not go on over its back with all four in the air.
func _settle(p: PackedVector3Array, q: PackedVector3Array, along: Vector3, middle: Vector3) -> void:
	var goes := Vector3.ZERO
	for i in _trunk:
		goes += (p[i] - q[i]) * _kilos[i]
	goes /= _plan.weight
	var turns := 0.0
	var holds := 0.0001
	for i in p.size():
		var off := q[i] - middle
		off -= along * off.dot(along)
		turns += off.cross(p[i] - q[i] - goes).dot(along) * _kilos[i]
		holds += off.length_squared() * _kilos[i]
	turns *= ROLL_KEPT / holds
	for i in p.size():
		p[i] -= along.cross(q[i] - middle) * turns


## For a moment there is still something in its legs and its neck, in some longer than in others.
func _hold_on(p: PackedVector3Array) -> void:
	var tone: float = TONE[_how]
	if _how == &"air" or time > tone * 4.0:
		return
	var frame := _plan.frame(p)
	var middle := _middle(p)
	for i in range(_trunk, p.size()):
		p[i] += (middle + frame * _held[i] - p[i]) * (HOLDS * exp(-time / (tone * _keeps[i])))


func _put_right(p: PackedVector3Array, over: float) -> void:
	var plan := _plan
	var ends := _ends
	var shares := _shares
	var long := _long
	var up := _up
	var level := _level
	var thick := _thick
	var walled := _walled
	var points := p.size()
	var rounds := ROUNDS_SPARING if Screen.sparing else ROUNDS
	for turn in rounds:
		for k in long.size():
			var a := ends[k * 2]
			var b := ends[k * 2 + 1]
			var way := p[b] - p[a]
			var far := way.length()
			way *= (far - long[k]) / maxf(far, 0.0001)
			p[a] += way * shares[k * 2]
			p[b] -= way * shares[k * 2 + 1]
		if turn % 2 == 0:
			_keep_room(p)
		_keep_its_shape(p)
		if down_for >= 0.0 and over < 0.5:
			_fall_open(p)
		# (Not the last time: lengths and ground have the last word.)
		if turn < rounds - 1:
			_bend_as_joints_do(p)
		for i in points:
			if thick[i] <= 0.0:
				continue
			var inside := thick[i] - p[i].dot(up[i]) + level[i]
			if inside > 0.0:
				p[i] += up[i] * inside
				_pressed[i] += inside
			if walled[i] > 0:
				inside = thick[i] - p[i].dot(_wall[i]) + _wall_at[i]
				if inside > 0.0:
					p[i] += _wall[i] * inside


func _keep_room(p: PackedVector3Array) -> void:
	var ends := _plan.apart_ends
	var shares := _plan.apart_shares
	var apart := _plan.apart
	for k in apart.size():
		var a := ends[k * 2]
		var b := ends[k * 2 + 1]
		var way := p[b] - p[a]
		var least := apart[k] * _size
		var far := way.length_squared()
		if far < least * least:
			far = sqrt(far)
			way *= (far - least) / maxf(far, 0.0001) * 0.6
			p[a] += way * shares[k * 2]
			p[b] -= way * shares[k * 2 + 1]


## The trunk as a whole is where its points are, and each of them goes back to its place in it.
func _keep_its_shape(p: PackedVector3Array) -> void:
	var plan := _plan
	var middle := _middle(p)
	var turned := (plan.frame(p) * plan.rest).scaled(Vector3.ONE * _size)
	for i in _trunk:
		p[i] += (middle + turned * (plan.at[i] - plan.middle) - p[i]) * STIFF


## Nobody folds a slack leg: softly it goes as far as it hangs by itself.
func _fall_open(p: PackedVector3Array) -> void:
	for leg in _plan.legs:
		var ids: PackedInt32Array = leg["ids"]
		var end := ids[3]
		var way := p[end] - p[ids[0]]
		var far := way.length()
		var least: float = float(leg["long"]) * _size * (OPEN + OPEN_MORE * fposmod(_own * 13.0 + end * 0.37, 1.0))
		if far < least:
			p[end] += way * ((least - far) / maxf(far, 0.0001) * OPENS)


## What is out of the way a joint goes is put back, most of it by the end that hangs free.
func _bend_as_joints_do(p: PackedVector3Array) -> void:
	var plan := _plan
	var trunk := plan.frame(p) * plan.rest
	var seen_from := trunk.transposed()
	var eased := minf(time / EASES, 1.0)
	for leg in plan.legs:
		_bend_a_leg(p, leg, trunk, seen_from, eased)
	_bend_the_neck(p, trunk)
	for wing in plan.wings:
		var tip: int = wing["id"]
		var root: int = wing["root"]
		var side: float = wing["side"]
		var way := seen_from * (p[tip] - p[root])
		var long := maxf(way.length(), 0.0001)
		way /= long
		# (In the air they are up and out. On the ground either lies as it comes, but not through the body.)
		var may := Vector3(side * maxf(way.x * side, 0.25 if down_for < 0.0 else WING_OVER), way.y, clampf(way.z, -0.35, 0.6)).normalized()
		if may.distance_squared_to(way) > 0.00001:
			p[tip] += (p[root] + trunk * may * long - p[tip]) * 0.5


## A leg goes to and fro in its joints, hardly sideways, and none of them the wrong way round.
func _bend_a_leg(p: PackedVector3Array, leg: Dictionary, trunk: Basis, seen_from: Basis, eased: float) -> void:
	var ids: PackedInt32Array = leg["ids"]
	var limits: PackedVector2Array = leg["limits"]
	var side: float = leg["side"]
	var out: Vector2 = leg["out"]
	var above := 0.0
	var beside := 0.0
	for k in 3:
		var from := ids[k]
		var to := ids[k + 1]
		var way := seen_from * (p[to] - p[from])
		var long := maxf(way.length(), 0.0001)
		var angle := atan2(way.z, -way.y)
		var bent := angle if k == 0 else wrapf(angle - above, -PI, PI)
		var x := way.x / long
		var may := clampf(bent, limits[k].x, limits[k].y)
		var may_x := clampf(x * side, out.x, out.y) * side if k == 0 else clampf(x, beside - OUT_BELOW, beside + OUT_BELOW)
		if k == 0:
			beside = x
		if may != bent or may_x != x:
			angle = may if k == 0 else above + may
			var down := sqrt(maxf(0.0, 1.0 - may_x * may_x))
			var off := p[from] + trunk * (Vector3(may_x, -cos(angle) * down, sin(angle) * down) * long) - p[to]
			p[to] += off * (0.7 if k == 0 else 0.6) * eased
			p[from] -= off * (0.1 if k == 0 else 0.2) * eased
		above = angle


## Neck and head within a cone about how they are held.
func _bend_the_neck(p: PackedVector3Array, trunk: Basis) -> void:
	var plan := _plan
	var turned := Quaternion.IDENTITY
	var last: int = NECK
	for k in 2:
		var end := plan.head if k == 0 else plan.mouth
		if end < 0:
			continue
		var rest := turned * (trunk * (plan.at[end] - plan.at[last]).normalized())
		var way := p[end] - p[last]
		var long := way.length()
		way = way.normalized()
		var most := HEAD_NODS if last != NECK else NECK_BENDS
		var by := rest.angle_to(way)
		if by > most:
			var axis := rest.cross(way)
			if axis.length_squared() > 0.000001:
				way = rest.rotated(axis.normalized(), most)
				var off := p[last] + way * long - p[end]
				p[end] += off * 0.7
				p[last] -= off * 0.12
		turned = Quaternion(rest.normalized(), way) * turned
		last = end


# --- As it is seen ---------------------------------------------------------------------------------

## The turn of every bone within the one it hangs on goes into `turns`, for bones that stand at
## `stands` (their node, upright); where the first of them is comes back.
func bend(stands: Transform3D, turns: Array[Quaternion]) -> Vector3:
	var plan := _plan
	var shape := plan.shape
	var into := stands.affine_inverse()
	var to_now := 1.0 if rests else _over / STEP
	var p := PackedVector3Array()
	for i in _p.size():
		p.append(into * _was[i].lerp(_p[i], to_now))
	var bones := shape.names.size()
	_turned.resize(bones)
	_place.resize(bones)
	var trunk := (plan.frame(p) * plan.rest).orthonormalized()
	_turned[0] = trunk.get_rotation_quaternion()
	_place[0] = _middle(p) + trunk * (shape.at[0] - plan.middle)
	for b in range(1, bones):  # (parents come first)
		var on: int = shape.parents[b]
		_turned[b] = _turned[on]
		if b == shape.chest:
			_turned[b] = (plan.chest_of(p) * plan.chest_rest).orthonormalized().get_rotation_quaternion()
		elif b == plan.neck_bone and plan.head >= 0:
			_aim(b, shape.at[plan.head_bone] - shape.at[b], p[plan.head] - p[NECK])
		elif b == plan.head_bone:
			_aim(b, shape.mouth - shape.at[b], p[plan.mouth] - p[plan.head if plan.head >= 0 else NECK])
		_put(b)
	for leg in plan.legs:
		var ids: PackedInt32Array = leg["ids"]
		for k in 3:
			var b: int = leg["bones"][k]
			var i := ids[k + 1]
			var way := (p[i] - p[ids[k]]).normalized()
			_put(b)
			# (It is drawn from the hip of the body, which is not to a hair where the point is.)
			_aim(b, leg["rests"][k], _over_ground(_place[b], way, (leg["rests"][k] as Vector3).length(), i, plan.thick[i] * 0.8, stands))
	_let = 1.0 - exp(-time / 0.15)
	for leg in plan.drawn:
		_hang(leg, trunk, stands)
	for wing in plan.wings:
		_drape(wing, p[wing["id"]] - p[wing["root"]], stands)
	for k in plan.tail.size():
		_trail(k, stands)
	turns.resize(bones)
	turns[0] = _turned[0]
	for b in range(1, bones):
		turns[b] = (_turned[shape.parents[b]].inverse() * _turned[b]).normalized()
	return _place[0]


## A bone turned the shortest way from how it hangs on the one above it, so that `rest` goes `to`.
func _aim(b: int, rest: Vector3, to: Vector3) -> void:
	var above := _turned[_plan.shape.parents[b]]
	if to.length_squared() < 0.0000001 or rest.length_squared() < 0.0000001:
		_turned[b] = above
	else:
		_turned[b] = Quaternion((above * rest).normalized(), to.normalized()) * above


func _put(b: int) -> void:
	var on: int = _plan.shape.parents[b]
	_place[b] = _place[on] + _turned[on] * (_plan.shape.at[b] - _plan.shape.at[on])


func _feel_tail(k: int, rump: float) -> void:
	var at := _tail_ends[k]
	_ray.from = Vector3(at.x, maxf(rump, at.y) + 0.22, at.z)
	_ray.to = Vector3(at.x, rump - 2.6, at.z)
	var below := _space.intersect_ray(_ray)
	_tail_level[k] = NOWHERE
	if not below.is_empty() and (below["normal"] as Vector3).y > GROUND:
		_tail_up[k] = below["normal"]
		_tail_level[k] = _tail_up[k].dot(below["position"])


## How high the ground is there, as the bones have it (`at`), by a plane that was felt.
func _ground_at(at: Vector3, up: Vector3, level: float, stands: Transform3D) -> float:
	var here := stands * at
	return ((level - up.x * here.x - up.z * here.z) / maxf(up.y, 0.1) - stands.origin.y) / _size


## `way` from there, so far, or as much higher that its end is no deeper than so thick over the ground
## the point `i` has felt.
func _over_ground(from: Vector3, way: Vector3, long: float, i: int, thick: float, stands: Transform3D) -> Vector3:
	var ground := _ground_at(from + way * long, _up[i], _level[i], stands) + thick
	var flat := Vector3(way.x, 0.0, way.z)
	if from.y + way.y * long >= ground or flat.length() < 0.05:
		return way
	var up := clampf((ground - from.y) / maxf(long, 0.001), -1.0, 1.0)
	return flat.normalized() * sqrt(maxf(0.0, 1.0 - up * up)) + Vector3.UP * up


## A leg with no points of its own: it hangs as slack ones do, and lies flat on the ground.
func _hang(leg: Dictionary, trunk: Basis, stands: Transform3D) -> void:
	var bones: Array[int] = leg["bones"]
	var points: Array[Vector3] = leg["points"]
	var side: float = leg["side"]
	var hang: Array = HANG[0 if leg["front"] else 1]
	var over := trunk.x.y * side
	var droops := Quaternion(trunk.z, -side * 0.75 * _let * over) if over > 0.2 and not _plan.low else Quaternion.IDENTITY
	for k in 3:
		var b := bones[k]
		var above := _turned[_plan.shape.parents[b]]
		if _plan.low:
			var rest := points[k + 1] - points[k]
			_aim(b, rest, trunk * Vector3(rest.x + side * 0.5 * _let * rest.length(), rest.y * (1.0 - 0.85 * _let), rest.z))
		else:
			var own := fposmod(_own * 7.0 + k + (1.0 if side > 0.0 else 0.0), 1.0)
			_turned[b] = above * Quaternion(Vector3.RIGHT, float(hang[k]) * _let * (0.7 + 0.5 * own))
			if k == 0:
				_turned[b] = droops * _turned[b]
		_put(b)
	var root := _place[bones[0]]
	for k: int in [3, 1, 2]:
		var at := _place[bones[k]] if k < 3 else _place[bones[2]] + _turned[bones[2]] * (points[3] - points[2])
		var ground := _ground_at(at, _up[BELLY], _level[BELLY], stands) + 0.012
		if at.y >= ground:
			continue
		var way := at - root
		var long := maxf(way.length(), 0.001)
		var up := clampf((ground - root.y) / long, -1.0, 1.0)
		var flat := Vector3(way.x, 0.0, way.z).normalized() * sqrt(maxf(0.0, 1.0 - up * up))
		var lifts := Quaternion(way.normalized(), (flat + Vector3.UP * up).normalized())
		for b in bones:
			_turned[b] = lifts * _turned[b]
			if b != bones[0]:
				_put(b)


## An open wing after its tip, and flat on what it lies on once it is down.
func _drape(wing: Dictionary, to: Vector3, stands: Transform3D) -> void:
	var b: int = wing["bones"][0]
	_aim(b, wing["rest"], to)
	if down_for > 0.0:
		var along := to.normalized()
		var face := _turned[b] * Vector3.UP
		face = (face - along * face.dot(along)).normalized()
		var up := Vector3.UP - along * along.y
		if up.length() > 0.3:
			up = up.normalized() * (1.0 if face.dot(up) >= 0.0 else -1.0)
			_turned[b] = Quaternion(along, atan2(face.cross(up).dot(along), face.dot(up)) * minf(down_for / 0.25, 1.0)) * _turned[b]
	_put(b)
	var outer: int = wing["bones"][1]
	_put(outer)
	_turned[outer] = _turned[b]
	if down_for <= 0.0:
		return
	# (It is not straight: what lies the other way up would have its elbow in the ground.)
	var elbow: Vector3 = _place[outer] - _place[b]
	var long := elbow.length()
	var id: int = wing["id"]
	_turned[b] = Quaternion(elbow / long, _over_ground(_place[b], elbow / long, long, id, WING_THICK, stands)) * _turned[b]
	_put(outer)
	var rest: Vector3 = (wing["rest"] as Vector3) - (_plan.shape.at[outer] - _plan.shape.at[b])
	var way := (_place[b] + to - _place[outer]).normalized()
	_aim(outer, rest, _over_ground(_place[outer], way, rest.length(), id, WING_THICK, stands))


## A joint of the tail hangs from the one before it, and lies along the ground.
func _trail(k: int, stands: Transform3D) -> void:
	var one: Array = _plan.tail[k]
	var b: int = one[0]
	_put(b)
	var above := _turned[_plan.shape.parents[b]]
	var rest: Vector3 = one[1]
	var long := maxf(rest.length(), 0.001)
	var way := (above * rest / long + Vector3.DOWN * 1.3 * _let).normalized()
	var its_own := _tail_level[k] > NOWHERE
	var ground := _ground_at(_place[b] + way * long, _tail_up[k] if its_own else _up[RUMP], _tail_level[k] if its_own else _level[RUMP], stands) + float(one[2])
	if _place[b].y + way.y * long < ground:
		var up := clampf((ground - _place[b].y) / long, -1.0, 1.0)
		var flat := Vector3(way.x, 0.0, way.z)
		if flat.length() < 0.05:
			flat = above * Vector3.BACK * Vector3(1, 0, 1)
		way = flat.normalized() * sqrt(maxf(0.0, 1.0 - up * up)) + Vector3.UP * up
	_aim(b, rest, way)
	if _tail_ends.size() < _plan.tail.size():
		_tail_ends.resize(_plan.tail.size())
	_tail_ends[k] = stands * (_place[b] + way * long)


## Which way it lies, from its tail to its head along the ground, for whoever kneels beside it.
func lies_along() -> Vector3:
	var way := _p[CHEST] - _p[RUMP]
	way.y = 0.0
	return way.normalized() if way.length() > 0.02 else Vector3.ZERO


## How high the ground is under the middle of it (m, in the world; NOWHERE and less: there is none).
func ground_there() -> float:
	var up := _up[BELLY]
	var at := _p[BELLY]
	return (_level[BELLY] - up.x * at.x - up.z * at.z) / maxf(up.y, 0.1)
