extends "res://core/slack.gd"
## Somebody nobody holds up any more: thrown by a car, off a motorbike, knocked out, shot. It is
## fourteen points, the joints, each with the weight of what hangs on it, kept as far from each
## other as the bones are long, and falls from the pose it was in. A joint bends no other way than
## a real one does, slowly (`HOW`, "tone"). What the ground, walls, cars and water do to it, and how
## it comes to lie still, is the same for every body: core/slack.gd.
##
## Where somebody ends up is not decided here: core/injury.gd's throw says it, whoever was thrown
## goes there (core/person.gd, core/player.gd), and the body is drawn after them (`_pull`). So it
## makes no difference to the game who falls like this and who as one piece.
##
## Time goes in steps of STEP however far apart the pictures or the physics steps come, and there
## are no dice (`own`): the same throw is the same fall. One that has come to rest is given up
## (core/humanoid.gd keeps the bones as they lie) and costs nothing.

const Body := preload("res://core/body_mesh.gd")

enum { HIP_L, HIP_R, WAIST, SHOULDER_L, SHOULDER_R, HEAD, KNEE_L, KNEE_R, ANKLE_L, ANKLE_R, ELBOW_L, ELBOW_R, HAND_L, HAND_R, POINTS }
## The first so many are the trunk and the head: what lands is one of these.
const TRUNK := 6
## The bone each begins with, and how far from there it is (m).
const AT := [[Body.THIGH_L, Vector3.ZERO], [Body.THIGH_R, Vector3.ZERO], [Body.SPINE, Vector3.ZERO], [Body.ARM_L, Vector3.ZERO], [Body.ARM_R, Vector3.ZERO],
	[Body.HEAD, Vector3(0, 0.13, 0)], [Body.SHIN_L, Vector3.ZERO], [Body.SHIN_R, Vector3.ZERO], [Body.FOOT_L, Vector3.ZERO], [Body.FOOT_R, Vector3.ZERO],
	[Body.FORE_L, Vector3.ZERO], [Body.FORE_R, Vector3.ZERO], [Body.FORE_L, Vector3(0, -0.32, 0)], [Body.FORE_R, Vector3(0, -0.32, 0)]]
const KILOS := [10.0, 10.0, 12.0, 9.0, 9.0, 6.0, 5.0, 5.0, 3.0, 3.0, 2.2, 2.2, 1.4, 1.4]
## How thick it is there (m).
const THICK := [0.115, 0.115, 0.115, 0.095, 0.095, 0.10, 0.062, 0.062, 0.055, 0.055, 0.048, 0.048, 0.04, 0.04]
const BONES := [HIP_L, HIP_R, HIP_L, WAIST, HIP_R, WAIST, WAIST, SHOULDER_L, WAIST, SHOULDER_R, SHOULDER_L, SHOULDER_R, HIP_L, KNEE_L, HIP_R, KNEE_R,
	KNEE_L, ANKLE_L, KNEE_R, ANKLE_R, SHOULDER_L, ELBOW_L, SHOULDER_R, ELBOW_R, ELBOW_L, HAND_L, ELBOW_R, HAND_R]
## Two points are never nearer than the first of these (m) nor further apart than the second (of
## how far they are standing; 0: as far as the bones let them): how far the back bends and turns,
## the neck, knees and elbows folded, and nothing through anything else.
const ROOM := [
	[HIP_L, SHOULDER_L, 0.36, 1.10], [HIP_R, SHOULDER_R, 0.36, 1.10], [HIP_L, SHOULDER_R, 0.38, 1.08], [HIP_R, SHOULDER_L, 0.38, 1.08],
	[WAIST, HEAD, 0.525, 1.0], [SHOULDER_L, HEAD, 0.215, 1.13], [SHOULDER_R, HEAD, 0.215, 1.13],
	[HIP_L, ANKLE_L, 0.30, 0.0], [HIP_R, ANKLE_R, 0.30, 0.0], [SHOULDER_L, HAND_L, 0.20, 0.0], [SHOULDER_R, HAND_R, 0.20, 0.0],
	[KNEE_L, KNEE_R, 0.13, 0.0], [ANKLE_L, ANKLE_R, 0.11, 0.0], [KNEE_L, ANKLE_R, 0.12, 0.0], [KNEE_R, ANKLE_L, 0.12, 0.0],
	[WAIST, HAND_L, 0.17, 0.0], [WAIST, HAND_R, 0.17, 0.0], [WAIST, ELBOW_L, 0.18, 0.0], [WAIST, ELBOW_R, 0.18, 0.0],
	[HIP_L, HAND_L, 0.13, 0.0], [HIP_R, HAND_R, 0.13, 0.0], [HEAD, HAND_L, 0.13, 0.0], [HEAD, HAND_R, 0.13, 0.0],
	[HEAD, KNEE_L, 0.24, 0.0], [HEAD, KNEE_R, 0.24, 0.0], [HAND_L, HAND_R, 0.09, 0.0]]
## Which of ROOM are a whole leg and a whole arm. No limb at rest is quite straight: they draw up
## so far, some of it theirs alone, softly.
const LIMBS := [7, 8, 9, 10]
const EASY := [0.945, 0.985, 0.88, 0.965]
const THEIRS := [0.042, -0.06, 0.085, -0.10]
const SOFTLY := 0.12
## However they lie, no shin stands on its knee: with the foot so much higher than the knee, and the
## knee no higher than this over the hip (m), it topples away from them (m/s²; one that leans on a
## wall is pressed down it). It opens the leg to so much from hip to ankle (m), pushed there so
## softly, as both legs of somebody on their front are.
const FOOT_OVER := 0.15
const KNEE_OVER := 0.15
const TOPPLES := 30.0
const LEG_OPEN := 0.68
const FALLS_OPEN := 0.3

## How far a thigh goes back and out, in, and up (of its length, seen from the hips); an upper arm
## back, and across the chest and behind the back; the back backwards, and any other way (the cosine
## of it), and the shoulders turned against the hips (radians).
const THIGH_BACK := -0.30
const THIGH_OUT := 0.72
const THIGH_OUT_BENT := 0.95  # (drawn up, it falls open further)
const THIGH_IN := -0.26
const THIGH_UP := 0.35
const ARM_BACK := -0.75
const ARM_ACROSS := -0.5
const ARM_BEHIND := -0.05
const ARCHES := -0.33
const BENDS := 0.35
const TWISTS := 0.7
## As they are drawn: a thigh back (of its length), and how far a thigh and an upper arm turn round
## themselves (radians).
const THIGH_DRAWN_BACK := 0.5
const TURNS := Vector2(1.4, 1.8)
const TURNS_BY := 13.0  # rad/s

## "legs": how much faster than the middle what is as low as the feet goes, and what is high as
## much slower (a bumper takes the legs away; who comes off a motorbike goes over the handlebars;
## a fist finds the head). "turns", "rolls": how fast somebody turns to one side with it (rad/s).
## "tone": how long before the joints have nothing in them any more (s). "folds": the knees give;
## "flings": the arms fly out; "kicks": one leg goes ahead of the other (m/s). "pull": how much of
## the pull there is.
const HOW := {
	&"struck": {"legs": 0.45, "turns": 1.7, "rolls": 1.4, "tone": 0.2, "folds": 0.0, "flings": 3.4, "kicks": 4.0, "pull": 1.0},
	&"off": {"legs": -0.30, "turns": 1.6, "rolls": 2.0, "tone": 0.35, "folds": 0.0, "flings": 1.2, "kicks": 2.4, "pull": 1.0},
	&"blow": {"legs": -0.9, "turns": 1.3, "rolls": 0.5, "tone": 0.3, "folds": 1.0, "flings": 1.4, "kicks": 0.0, "pull": 0.12},
	&"shot": {"legs": -0.8, "turns": 0.9, "rolls": 0.4, "tone": 0.18, "folds": 1.3, "flings": 0.9, "kicks": 0.0, "pull": 0.12},
}
## Head over heels no faster than this (rad/s), and no further than this until they are down (radians).
const SPINS := 6.5
const SPINS_OVER := 1.7
## Knees that stand up fall open, each to its side (m/s², over this high, m): nobody balances them.
const FLOPS := 6.0
const FLOPS_OVER := 0.22

## After them who are thrown: so hard for each metre it is off, and for each m/s, and no harder
## than this (m/s²). They stop where they come down; the body, over so long (s).
const PULLS := 50.0
const KEEPS_UP := 12.0
const PULLS_MOST := 60.0
const STOPS_IN := 0.45
## And no knee stands up while they come to lie still. (A knee or a foot may stand up after all, once
## they have lain there for so long, s.)
const KNEE_UP := 0.3
const KNEE_FOR := 1.6

## BONES and ROOM as they are gone through many times a step (`_ends`, `_shares`).
static var _bone_ends := PackedInt32Array()
static var _bone_shares := PackedFloat32Array()
static var _room_ends := PackedInt32Array()
static var _room_shares := PackedFloat32Array()

var _how: Dictionary
var _least := PackedFloat32Array()
var _most := PackedFloat32Array()
var _drawn_up := PackedFloat32Array()
var _mended := 0
## Is it a left, a right shin that stands up, and does it lean on a wall?
var _shin_up: Array[bool] = [false, false]
var _shin_leans: Array[bool] = [false, false]
var _tone := 1.0
## Whom it goes after (`_at`): where they were, the way they were sent and when they come down (s; 0: it
## goes where they go), and for how long they have stood still.
var _began := Vector3.ZERO
var _sent := Vector3.ZERO
var _lands := 0.0
var _stood := 0.0
## How the pelvis and the chest are turned standing, and the feet when it was let go.
var _hips_rest := Basis.IDENTITY
var _chest_rest := Basis.IDENTITY
var _neck := Vector3.ZERO
var _limb := PackedVector3Array()
var _foot: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _fronts := PackedVector3Array()
var _bent_at := 0.0


## Lets go of the body these bones hold, `size` times as tall as usual, going at `going` as a whole
## (m/s). `own`: which of all people it is (0 to 1). `lands_in`: when whoever is thrown is down (s).
func begin(bones: Skeleton3D, size: float, going: Vector3, how: StringName, own: float, eye: Vector3, yours := false, lands_in := 0.0) -> void:
	if _bone_ends.is_empty():
		for i in range(0, BONES.size(), 2):
			_link(BONES[i], BONES[i + 1], KILOS, _bone_ends, _bone_shares)
		for one: Array in ROOM:
			_link(one[0], one[1], KILOS, _room_ends, _room_shares)
	_ends = _bone_ends
	_shares = _bone_shares
	_trunk = TRUNK
	_heart = WAIST
	_size = size
	_how = HOW[how]
	_yours = yours
	_lands = lands_in
	var frame := bones.global_transform
	var stands := PackedVector3Array()
	stands.resize(Body.BONES)
	for bone in Body.BONES:
		var parent: int = Body.PARENTS[bone]
		stands[bone] = bones.get_bone_rest(bone).origin + (stands[parent] if parent >= 0 else Vector3.ZERO)
	var rest := PackedVector3Array()
	for i in POINTS:
		var bone: int = AT[i][0]
		_p.append(frame * (bones.get_bone_global_pose(bone) * (AT[i][1] as Vector3)))
		rest.append((stands[bone] + (AT[i][1] as Vector3)) * size)
		_thick.append(float(THICK[i]) * size)
		_kilos.append(KILOS[i])
		_grips.append(SHOES if i == ANKLE_L or i == ANKLE_R else GRIP)
	for i in range(0, BONES.size(), 2):
		_long.append(rest[BONES[i]].distance_to(rest[BONES[i + 1]]))
	for one: Array in ROOM:
		_least.append(float(one[2]) * size)
		_most.append(rest[one[0]].distance_to(rest[one[1]]) * float(one[3]) if one[3] > 0.0 else 100.0)
	for k in LIMBS.size():
		var one: Array = ROOM[LIMBS[k]]
		var whole := rest[one[0]].distance_to(rest[one[1]])
		_most[LIMBS[k]] = whole
		_drawn_up.append(whole * (float(EASY[k]) + float(THEIRS[k]) * own))
	_hips_rest = _frame(rest[HIP_L], rest[HIP_R], rest[WAIST]).transposed()
	_chest_rest = _frame(rest[SHOULDER_L], rest[SHOULDER_R], rest[SHOULDER_L] + rest[SHOULDER_R] - rest[WAIST]).transposed()
	_neck = (stands[Body.HEAD] - stands[Body.SPINE]) * size
	for k in 4:
		var first: int = [HIP_L, HIP_R, SHOULDER_L, SHOULDER_R][k]
		var second: int = [KNEE_L, KNEE_R, ELBOW_L, ELBOW_R][k]
		_limb.append((rest[second] - rest[first]).normalized())
	for i in 2:
		_foot[i] = bones.get_bone_pose_rotation(Body.FOOT_L + i)
	_send(going, own)
	_fronts.resize(4)
	_let_go(bones.get_world_3d().direct_space_state, eye)


## How fast each point goes as it is let go.
func _send(going: Vector3, own: float) -> void:
	var middle := _middle(_p)
	var low := INF
	for at in _p:
		low = minf(low, at.y)
	var half := maxf(0.5, middle.y - low)
	_at = Vector3(middle.x, low, middle.z)
	_began = _at
	_sent = Vector3(going.x, 0.0, going.z)
	var fast := _sent.length()
	var legs: float = _how["legs"]
	if fast > 0.1:
		legs = signf(legs) * minf(absf(legs), minf(SPINS, SPINS_OVER / maxf(0.1, 2.0 * going.y / GRAVITY)) * half / fast)
	var hips := _frame(_p[HIP_L], _p[HIP_R], _p[WAIST])
	var chest := _frame(_p[SHOULDER_L], _p[SHOULDER_R], _p[SHOULDER_L] + _p[SHOULDER_R] - _p[WAIST])
	var to_side := own * 2.0 - 1.0
	var spin := Vector3.UP * to_side * float(_how["turns"]) + _sent.normalized() * (0.3 + absf(to_side)) * signf(to_side) * float(_how["rolls"])
	var folds: float = _how["folds"]
	var flings: float = _how["flings"]
	var kicks: float = _how["kicks"]
	for i in POINTS:
		var way := _sent * (1.0 + legs * clampf((middle.y - _p[i].y) / half, -1.0, 1.0)) + spin.cross(_p[i] - middle)
		way.y += going.y
		if folds > 0.0:
			if i == KNEE_L or i == KNEE_R:
				way -= hips.z * folds * (0.9 + 0.7 * own if i == KNEE_L else 1.6 - 0.7 * own)
			elif i == HIP_L or i == HIP_R:
				way += hips.z * folds * 0.35
		if i >= KNEE_L:
			var left := i % 2 == 0
			var out := -1.0 if left else 1.0
			var theirs := own if left else 1.0 - own
			if i >= ELBOW_L:
				way += (chest.x * out * 0.8 - chest.z * 0.6) * flings * (0.6 + 0.8 * theirs) * (1.0 if i >= HAND_L else 0.6)
			else:
				way += chest.x * out * kicks * 0.25 - chest.z * kicks * (own * 1.3 - 0.3 if left else 1.0 - own * 1.3) * (1.0 if i <= KNEE_R else -0.6)
		_q.append(_p[i] - way * STEP)


func _middle(p: PackedVector3Array) -> Vector3:
	return (p[HIP_L] + p[HIP_R] + p[SHOULDER_L] + p[SHOULDER_R]) * 0.25


# --- A step ---------------------------------------------------------------------------------

func _step(going: Vector3) -> void:
	time += STEP
	var p := _p
	var q := _q
	_was = p.duplicate()
	var falls := (Vector3(0.0, -GRAVITY, 0.0) + _pull(going)) * STEP * STEP
	_give_slowly(p, q)
	if down_for >= 0.0:
		down_for += STEP
	var had := 0.0
	var side := (p[HIP_R] - p[HIP_L]).normalized() * (FLOPS * STEP * STEP)
	side.y = 0.0
	for i in POINTS:
		var at := p[i]
		var v := (at - q[i]) * 0.998 + falls
		if down_for >= 0.0 and (i == KNEE_L or i == KNEE_R) and at.dot(_up[i]) - _level[i] > FLOPS_OVER:
			v += side if i == KNEE_R else -side
		if at.y < _water:
			v = _borne(v, at)
		q[i] = at
		p[i] = at + v
		had += v.length_squared() * float(KILOS[i])
	for i in 2:
		_shin_up[i] = down_for >= 0.0 and _stands_on_its_knee(q, i)
		_shin_leans[i] = _shin_up[i] and _leans(q, ANKLE_L + i)
		if _shin_leans[i]:
			p[ANKLE_L + i].y -= TOPPLES * STEP * STEP
		elif _shin_up[i]:
			var away := p[KNEE_L + i] - p[HIP_L + i]
			away.y = 0.0
			p[ANKLE_L + i] += away.normalized() * (TOPPLES * STEP * STEP)
	_pressed.fill(0.0)
	var eased := minf(time / 0.4, 1.0)
	var ends := _ends
	var shares := _shares
	var long := _long
	var bones := long.size()
	var up := _up
	var level := _level
	var thick := _thick
	var walled := _walled
	var rounds := ROUNDS_SPARING if Screen.sparing else ROUNDS
	for turn in rounds:
		for k in bones:
			var a := ends[k * 2]
			var b := ends[k * 2 + 1]
			var way := p[b] - p[a]
			var far := way.length()
			way *= (far - long[k]) / maxf(far, 0.0001)
			p[a] += way * shares[k * 2]
			p[b] -= way * shares[k * 2 + 1]
		if turn % 2 == 0:
			_keep_room(p, eased)
		# (Not the last time: lengths and ground have the last word.)
		if turn < rounds - 1:
			_bend_as_joints_do(p)
		for i in POINTS:
			var inside := thick[i] - p[i].dot(up[i]) + level[i]
			if inside > 0.0:
				p[i] += up[i] * inside
				_pressed[i] += inside
			if walled[i] > 0:
				inside = thick[i] - p[i].dot(_wall[i]) + _wall_at[i]
				if inside > 0.0:
					p[i] += _wall[i] * inside
	_let_no_more_out(p, q, had)
	_grip(p, q)
	if down_for > 0.0:
		_no_snap(p)
	var highest := maxf(maxf(_height(p, KNEE_L), _height(p, KNEE_R)), maxf(_height(p, ANKLE_L), _height(p, ANKLE_R)))
	_come_to_rest(p, highest < KNEE_UP or down_for > KNEE_FOR)
	_mend(p, q, _mended)
	_mend(p, q, _mended + 2)
	_mended = 1 - _mended
	_feel_some()


## They were thrown there and stop where they come down, at once; what is seen of them slows
## down round about then. (Once they have stood for a moment the body is left to itself.)
func _pull(going: Vector3) -> Vector3:
	var to := _at
	var goes := Vector3(going.x, 0.0, going.z)
	if _lands > 0.0:
		# (Where they are to be now, unless something has stopped them: the picture they come down in
		# is not the same one on every device.)
		var meant := _began + _sent * minf(time, _lands)
		if Vector2(to.x - meant.x, to.z - meant.z).length_squared() < 0.04:
			to = meant
		var over := minf(STOPS_IN, _lands * 2.0)
		var from := _lands - over * 0.5
		var on := clampf(time - from, 0.0, over)
		goes = _sent * (1.0 - on / over)
		to += _sent * (minf(time, from) + on - on * on / (2.0 * over) - minf(time, _lands))
	_stood = _stood + STEP if goes.length_squared() < 0.09 else 0.0
	var left := clampf(1.0 - (_stood - 0.35) / 0.5, 0.0, 1.0) * float(_how["pull"])
	if left <= 0.0:
		return Vector3.ZERO
	var middle := _middle(_p)
	var gap := to - middle
	var slower := goes - (middle - _middle(_q)) / STEP
	gap.y = 0.0
	slower.y = 0.0
	return (gap * PULLS + slower * KEEPS_UP).limit_length(PULLS_MOST) * left


## Each limb has a little of how the one it hangs on goes, and more while there is life in it.
func _give_slowly(p: PackedVector3Array, q: PackedVector3Array) -> void:
	_tone = exp(-time / float(_how["tone"]))
	var share := 0.03 + 0.17 * _tone
	for k in range(6, _long.size()):
		var a := _ends[k * 2]
		var b := _ends[k * 2 + 1]
		var both := ((p[a] - q[a]) - (p[b] - q[b])) * share
		q[a] += both * _shares[k * 2]
		q[b] -= both * _shares[k * 2 + 1]


func _keep_room(p: PackedVector3Array, eased: float) -> void:
	# (On their front the legs lie straight.)
	var prone := (p[HIP_R] - p[HIP_L]).cross(p[WAIST] - p[HIP_L]).y > 0.3 * 0.184 * 0.14 * _size * _size
	var ends := _room_ends
	var leasts := _least
	var mosts := _most
	for k in leasts.size():
		var a := ends[k * 2]
		var b := ends[k * 2 + 1]
		var way := p[b] - p[a]
		var far := way.length_squared()
		var least := leasts[k]
		var most := mosts[k]
		var limb := k - 7
		var is_limb := limb >= 0 and limb < 4
		var falls_open := (limb == 0 or limb == 1) and down_for >= 0.0 and (prone or _shin_up[limb] and not _shin_leans[limb])
		if falls_open:
			least = LEG_OPEN * _size
		if is_limb:
			most = lerpf(most, _drawn_up[limb], eased if limb > 1 or not prone else 0.0)
		if far >= least * least and far <= most * most:
			continue
		far = sqrt(far)
		var off := far - least if far < least else far - most
		if is_limb and off > 0.0:
			off *= SOFTLY
		elif falls_open:
			off *= FALLS_OPEN
		way *= off / maxf(far, 0.0001)
		p[a] += way * _room_shares[k * 2]
		p[b] -= way * _room_shares[k * 2 + 1]


## What is out of the way a joint goes is put back, most of it by the end that hangs free.
func _bend_as_joints_do(p: PackedVector3Array) -> void:
	var hips := _frame(p[HIP_L], p[HIP_R], p[WAIST])
	var chest := _frame(p[SHOULDER_L], p[SHOULDER_R], p[SHOULDER_L] + p[SHOULDER_R] - p[WAIST])
	var ahead := -hips.z
	var turned := hips.x.dot(chest.x) < 0.8
	var bent := hips.y.dot(chest.y)
	if bent < BENDS:
		var up := hips.y * ((BENDS - bent) * 0.17 * _size)
		var down := chest.y * ((bent - BENDS) * 0.17 * _size)
		p[SHOULDER_L] += up
		p[SHOULDER_R] += up
		p[HIP_L] += down * 0.6
		p[HIP_R] += down * 0.6
		p[WAIST] -= (up + down) * 0.7
		hips = _frame(p[HIP_L], p[HIP_R], p[WAIST])
		chest = _frame(p[SHOULDER_L], p[SHOULDER_R], p[SHOULDER_L] + p[SHOULDER_R] - p[WAIST])
		ahead = -hips.z
	var arched := chest.y.dot(ahead)
	if arched < ARCHES:
		var back := ahead * (ARCHES - arched) * 0.17 * _size
		p[SHOULDER_L] += back
		p[SHOULDER_R] += back
		p[WAIST] -= back * 0.7
		p[HIP_L] += back * 0.15
		p[HIP_R] += back * 0.15
	for i in 2:
		var out := -1.0 if i == 0 else 1.0
		var thigh := _long[6 + i]
		var way := (p[KNEE_L + i] - p[HIP_L + i]) / thigh
		var off := Vector3.ZERO
		var x := way.dot(ahead)
		if x < THIGH_BACK:
			off = ahead * (THIGH_BACK - x)
		var widest := lerpf(THIGH_OUT, THIGH_OUT_BENT, clampf((x - 0.1) / 0.4, 0.0, 1.0))
		x = way.dot(hips.x) * out
		x = clampf(x, THIGH_IN, widest) - x
		if x != 0.0:
			off += hips.x * out * x
			# (A leg they lie on does not come: the hips turn after it.)
			var turns := way * (out * x * 0.092 * _size)
			p[HIP_R] += turns
			p[HIP_L] -= turns
		x = way.dot(hips.y)
		if x > THIGH_UP:
			off += hips.y * (THIGH_UP - x)
		if off != Vector3.ZERO:
			off *= thigh
			p[KNEE_L + i] += off * 0.7
			p[HIP_L] -= off * 0.15
			p[HIP_R] -= off * 0.15
		_hinge(p, HIP_L + i, KNEE_L + i, ANKLE_L + i, hips, -1.0, 0.38)
		var arm := _long[10 + i]
		way = (p[ELBOW_L + i] - p[SHOULDER_L + i]) / arm
		off = Vector3.ZERO
		var front := -way.dot(chest.z)
		if front < ARM_BACK:
			off = chest.z * (front - ARM_BACK)
		x = way.dot(chest.x) * out
		var across := ARM_ACROSS if front > 0.0 else ARM_BEHIND
		if x < across:
			off += chest.x * out * (across - x)
		if off != Vector3.ZERO:
			off *= arm
			p[ELBOW_L + i] += off * 0.7
			p[SHOULDER_L + i] -= off * 0.3
		_hinge(p, SHOULDER_L + i, ELBOW_L + i, HAND_L + i, chest, 1.0, 0.25)
	if turned:
		_turn_back(p)


## Shoulders turned too far against the hips are brought back, and the hips a little after them.
func _turn_back(p: PackedVector3Array) -> void:
	var hips := _frame(p[HIP_L], p[HIP_R], p[WAIST])
	var chest := _frame(p[SHOULDER_L], p[SHOULDER_R], p[SHOULDER_L] + p[SHOULDER_R] - p[WAIST])
	if hips.y.dot(chest.y) < -0.95:
		return
	var from := Quaternion(hips.y, chest.y) * hips.x
	var by := atan2(from.cross(chest.x).dot(chest.y), from.dot(chest.x))
	var off := clampf(clampf(by, -TWISTS, TWISTS) - by, -0.6, 0.6) * 0.8 * _size
	if off == 0.0:
		return
	var shoulders := chest.y.cross(chest.x) * (off * 0.18)
	var thighs := hips.y.cross(hips.x) * (off * 0.092)
	p[SHOULDER_L] -= shoulders
	p[SHOULDER_R] += shoulders
	p[HIP_L] += thighs
	p[HIP_R] -= thighs


## A knee (`to` -1) or an elbow (1) bends to one side only, which is where the limb above it has
## its back or its front, give or take a turn of it (`aside`).
func _hinge(p: PackedVector3Array, top: int, joint: int, end: int, trunk: Basis, to: float, aside: float) -> void:
	var along := (p[joint] - p[top]).normalized()
	var front := -trunk.z
	front -= (along - trunk.y) * (front.dot(along) / maxf(0.15, 1.0 - trunk.y.dot(along)))
	var bent := p[end] - p[joint]
	var wrong := aside * absf(bent.dot(along.cross(front))) - bent.dot(front) * to
	if wrong > 0.0:
		p[end] += front * to * wrong * 0.7
		p[joint] -= front * to * wrong * 0.3


func _stands_on_its_knee(p: PackedVector3Array, i: int) -> bool:
	var knee := p[KNEE_L + i].y
	return p[ANKLE_L + i].y - knee > FOOT_OVER * _size and knee - p[HIP_L + i].y < KNEE_OVER * _size


func _leans(p: PackedVector3Array, i: int) -> bool:
	return _walled[i] > 0 and p[i].dot(_wall[i]) - _wall_at[i] < _thick[i] + 0.03


## A hand or a foot that has come to be where its joints do not let it be drawn is brought there, or it
## would be seen in the wall it lies against. (`k`: the left and the right leg, the left and the right
## arm; two of them in each step, by turns.)
func _mend(p: PackedVector3Array, q: PackedVector3Array, k: int) -> void:
	var i := k % 2
	var leg := k < 2
	var top := HIP_L + i if leg else SHOULDER_L + i
	var joint := KNEE_L + i if leg else ELBOW_L + i
	var end := ANKLE_L + i if leg else HAND_L + i
	var trunk := _frame(p[HIP_L], p[HIP_R], p[WAIST]) * _hips_rest if leg else _frame(p[SHOULDER_L], p[SHOULDER_R], p[SHOULDER_L] + p[SHOULDER_R] - p[WAIST]) * _chest_rest
	var seen_from := trunk.transposed()
	var way := _reach(k, seen_from * (p[joint] - p[top]))
	var goes := (seen_from * (p[end] - p[joint])).normalized()
	var turned := Quaternion(way, _twisted(k, way, goes)) * _swung(k, way)
	var bent := turned * (Quaternion(Vector3.RIGHT, _folded(k, turned, goes)) * Vector3.DOWN)
	var off := p[top] + trunk * (way * _long[6 + k if leg else 8 + k] + bent * _long[8 + k if leg else 10 + k]) - p[end]
	if off.length_squared() > 0.0002:
		p[end] += off * 0.5
		q[end] += off * 0.5
		# (In the ground, as it is drawn: what it hangs on comes up for it.)
		var deep := minf(_thick[end] - _height(p, end) - off.dot(_up[end]) * 0.5, 0.05)
		if deep > 0.0 and down_for >= 0.0:
			p[joint] += _up[end] * deep * 0.5
			q[joint] += _up[end] * deep * 0.5
		# (And out of a wall in the same way.)
		if _walled[end] > 0 and down_for >= 0.0:
			var within := minf(_thick[end] - p[end].dot(_wall[end]) + _wall_at[end] - off.dot(_wall[end]) * 0.5, 0.05)
			if within > 0.0:
				p[joint] += _wall[end] * within * 0.5
				q[joint] += _wall[end] * within * 0.5


# --- As it is seen -----------------------------------------------------------------------------

## Puts the bones as the points are, between the last step and the one before it as the picture is.
## A bone is as long as it is and a joint goes as far as it goes, whatever the points are at.
func bend(bones: Skeleton3D) -> void:
	var share := 1.0 if rests else _over / STEP
	var p := PackedVector3Array()
	p.resize(POINTS)
	for i in POINTS:
		p[i] = _was[i].lerp(_p[i], share)
	var hips := _frame(p[HIP_L], p[HIP_R], p[WAIST]) * _hips_rest
	var chest := _frame(p[SHOULDER_L], p[SHOULDER_R], p[SHOULDER_L] + p[SHOULDER_R] - p[WAIST]) * _chest_rest
	bones.global_transform = Transform3D(hips * Basis.from_scale(Vector3.ONE * _size), (p[HIP_L] + p[HIP_R]) * 0.5)
	bones.set_bone_pose_position(Body.HIPS, Vector3.ZERO)
	bones.set_bone_pose_rotation(Body.HIPS, Quaternion.IDENTITY)
	var from_hips := hips.transposed()
	var from_chest := chest.transposed()
	var turns := maxf(STEP, time + _over - _bent_at) * TURNS_BY
	_bent_at = time + _over
	bones.set_bone_pose_rotation(Body.SPINE, (from_hips * chest).get_rotation_quaternion())
	var nod := Quaternion(Vector3.UP, (from_chest * (p[HEAD] - p[WAIST] - chest * _neck)).normalized())
	bones.set_bone_pose_rotation(Body.HEAD, Quaternion.IDENTITY.slerp(nod, minf(1.0, 0.95 / maxf(nod.get_angle(), 0.01))))
	for i in 2:
		var thigh := _limb_turn(i, from_hips, p[HIP_L + i], p[KNEE_L + i], p[ANKLE_L + i], turns)
		var shin := Quaternion(Vector3.RIGHT, _folded(i, thigh, (from_hips * (p[ANKLE_L + i] - p[KNEE_L + i])).normalized()))
		bones.set_bone_pose_rotation(Body.THIGH_L + i, thigh)
		bones.set_bone_pose_rotation(Body.SHIN_L + i, shin)
		bones.set_bone_pose_rotation(Body.FOOT_L + i, _foot_turn(i, hips * Basis(thigh * shin), p[ANKLE_L + i]))
		var arm := _limb_turn(2 + i, from_chest, p[SHOULDER_L + i], p[ELBOW_L + i], p[HAND_L + i], turns)
		bones.set_bone_pose_rotation(Body.ARM_L + i, arm)
		bones.set_bone_pose_rotation(Body.FORE_L + i, Quaternion(Vector3.RIGHT, _folded(2 + i, arm, (from_chest * (p[HAND_L + i] - p[ELBOW_L + i])).normalized())))


## How a thigh or an upper arm (k: the left and the right one, of each) is turned: along the way it
## goes, and round itself to where the knee or the elbow bends, no more than `most` at once: its front
## (seen from the trunk) goes on from where it was, for an arm over the head may be turned any way.
func _limb_turn(k: int, trunk: Basis, top: Vector3, joint: Vector3, end: Vector3, most: float) -> Quaternion:
	var way := _reach(k, trunk * (joint - top))
	var goes := (trunk * (end - joint)).normalized()
	var turn := _twisted(k, way, goes)
	most /= maxf(0.15, goes.cross(way).length())  # (nearly straight, nobody sees it turn)
	var swung := _swung(k, way)
	var front := swung * Vector3.FORWARD
	front = (front - way * front.dot(way)).normalized()
	var last := _fronts[k] - way * _fronts[k].dot(way)
	if last.length_squared() > 0.01:
		var was := atan2(front.cross(last).dot(way), front.dot(last))
		turn = was + clampf(wrapf(turn - was, -PI, PI), -most, most)
	_fronts[k] = front.rotated(way, turn)
	return Quaternion(way, turn) * swung


## The way a limb goes, seen from the trunk: no thigh goes further back than it can.
func _reach(k: int, way: Vector3) -> Vector3:
	way = way.normalized()
	if k < 2 and way.z > THIGH_DRAWN_BACK:
		way.z = THIGH_DRAWN_BACK
		return way.normalized()
	return way


func _swung(k: int, way: Vector3) -> Quaternion:
	return Quaternion(_limb[k], way) if _limb[k].dot(way) > -0.999 else Quaternion(Vector3.RIGHT, PI)


## How far it is turned round itself for the knee or the elbow to bend the way `goes`. (Straight,
## nobody sees that it is.)
func _twisted(k: int, way: Vector3, goes: Vector3) -> float:
	var bent := goes - way * goes.dot(way)
	var side := bent.length()
	if k < 2:
		bent = -bent
	var front := _swung(k, way) * Vector3.FORWARD
	front = (front - way * front.dot(way)).normalized()
	# (The further up a limb goes, the less there is of a front to count that from.)
	var up := -way.dot(_limb[k])
	var most := lerpf(TURNS.x, 2.6, smoothstep(-0.5, 0.3, up)) if k < 2 else lerpf(TURNS.y, PI, smoothstep(0.4, 0.9, up))
	return clampf(atan2(front.cross(bent).dot(way), front.dot(bent)), -most, most) * smoothstep(0.08, 0.35, side)


## How far a knee (backwards) or an elbow (forwards) is bent.
func _folded(k: int, turned: Quaternion, goes: Vector3) -> float:
	return minf(goes.angle_to(turned * _limb[k]), 2.45) * (-1.0 if k < 2 else 1.0)


## The feet hang from their ankles, the toes out, and lie on what is there.
func _foot_turn(i: int, shin: Basis, ankle: Vector3) -> Quaternion:
	var hangs := Quaternion.from_euler(Vector3(-0.5, 0.35 if i == 0 else -0.35, 0.0))
	var foot := _foot[i].slerp(hangs, smoothstep(0.0, 0.5, time))
	var across := shin * (foot * Vector3.RIGHT)
	var toes := shin * (foot * Vector3(0.0, -0.055, -0.165)) * _size
	var sunk := _level[ANKLE_L + i] + 0.012 - (ankle + toes).dot(_up[ANKLE_L + i])
	var lifts := across.cross(toes).dot(_up[ANKLE_L + i])
	if sunk > 0.0 and absf(lifts) > 0.03:
		foot = foot * Quaternion(Vector3.RIGHT, clampf(sunk / lifts, -1.1, 0.9))
	return foot


## The way from the feet to the head, along the ground (ZERO: neither here nor there).
func lies_along() -> Vector3:
	var way := _p[HEAD] - (_p[KNEE_L] + _p[KNEE_R]) * 0.5
	way.y = 0.0
	return way.normalized() if way.length() > 0.2 else Vector3.ZERO
