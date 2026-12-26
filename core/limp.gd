extends RefCounted
## A body nobody holds up any more: thrown by a car, off a motorbike, knocked out, shot. It is
## fourteen points, the joints, each with the weight of what hangs on it, kept as far from each
## other as the bones are long, and falls from the pose it was in. A joint bends no other way than
## a real one does, slowly (`HOW`, "tone"), and what comes down stays on what is under it: a road
## and its kerb, a slope, steps, a wall, a bench, a car that stands there, water.
##
## Where somebody ends up is not decided here: core/injury.gd's throw says it, whoever was thrown
## goes there (core/person.gd, core/player.gd), and the body is drawn after them (`_pull`). So it
## makes no difference to the game who falls like this and who as one piece.
##
## Time goes in steps of STEP however far apart the pictures or the physics steps come, and there
## are no dice (`own`): the same throw is the same fall. One that has come to rest is given up
## (core/humanoid.gd keeps the bones as they lie) and costs nothing.

const Body := preload("res://core/body_mesh.gd")
const Trunks := preload("res://core/trunks.gd")
const HitVolumes := preload("res://core/hit_volumes.gd")
const Screen := preload("res://core/screen.gd")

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

const STEP := 1.0 / 60.0
## Once they are down no limb goes further in a step than this (m), but for what all of them does.
const SNAPS := 0.15
## Steps in one picture at the most. (Slower than that, it falls slower.)
const CATCHES_UP := 4
## Times over that everything is put right in a step.
const ROUNDS := 3
const ROUNDS_SPARING := 2
const GRAVITY := 20.0  # as core/person.gd and core/player.gd have it
const GRIP := 0.5
const SHOES := 0.12  # (and a heel slides out from under a knee)
## After them who are thrown: so hard for each metre it is off, and for each m/s, and no harder
## than this (m/s²). They stop where they come down; the body, over so long (s).
const PULLS := 50.0
const KEEPS_UP := 12.0
const PULLS_MOST := 60.0
const STOPS_IN := 0.45
## Slower than this at every point (m/s) for so long (s), it lies still. Or: once the trunk is slower
## than the first of these and the limbs than the second, and no knee stands up, for LULL, all of it
## is held back more and more over EBBS, until it does. Or so long after it came down, whatever it
## was at. (A knee or a foot may stand up after all, once they have lain there for so long.)
const STILL := 0.09
const STILL_FOR := 0.2
const CALM := Vector2(0.5, 2.0)
const LULL := 0.15
const EBBS := 0.5
const KNEE_UP := 0.3
const KNEE_FOR := 1.6
## (But nobody lies still with a part of them further in the ground than this, m.)
const SINKS := 0.03
const DONE_AFTER := 3.0
const DONE_AFTER_SPARING := 2.0
## Ground is what is no steeper than this (the up of its normal).
const GROUND := 0.6
const WALL := 0.3
const NOWHERE := -1e9
## Points that feel for what is round them, in each step, by turns.
const FEELS := 5
const FEELS_SPARING := 3
const AHEAD := 4.0  # steps, until it is a point's turn again
## What a body meets: walls, the ground, what stands on the pavement, trunks. (Vehicles are felt
## for by their shape, core/hit_volumes.gd: their bodies are boxes.)
const SOLID := 1 | 8 | Trunks.LAYER
const CARS_WITHIN := 6.0
const LOOKS_ROUND := 15  # steps
## A vehicle faster than this has nobody lying on it (m/s).
const STANDS := 0.8

## So many at once, and besides them you; and none further from the camera than this (m).
const MANY := 5
const MANY_SPARING := 2
const NEAR := 38.0
const NEAR_SPARING := 24.0

static var _all: Array = []
## BONES and ROOM as they are gone through many times a step: from which point to which, and (KILOS)
## how much of what is off each of the two moves.
static var _ends := PackedInt32Array()
static var _shares := PackedFloat32Array()
static var _room_ends := PackedInt32Array()
static var _room_shares := PackedFloat32Array()
static var _ray: PhysicsRayQueryParameters3D

## Seconds since it was let go, and since it came down (less than 0: not yet).
var time := 0.0
var down_for := -1.0
## How fast it came down (m/s), for whoever makes the sound of it: theirs to put back to 0.
var thud := 0.0
## It lies still.
var rests := false
## It has to go for one that is nearer.
var gives_way := false
## A vehicle it lies on, and where that stood.
var on_car: Node3D
var _car_at := Vector3.ZERO

var _size := 1.0
var _how: Dictionary
var _yours := false
var _from_eye := 0.0
var _seen_in := 0  # picture
var _over := 0.0  # s of the next step gone by
var _p := PackedVector3Array()
var _q := PackedVector3Array()  # a step ago
var _was := PackedVector3Array()  # as `_p` was before the last step
var _thick := PackedFloat32Array()
var _long := PackedFloat32Array()
var _least := PackedFloat32Array()
var _most := PackedFloat32Array()
var _drawn_up := PackedFloat32Array()
var _pressed := PackedFloat32Array()
var _quiet := 0.0
var _calm := 0.0
var _mended := 0
## Is it a left, a right shin that stands up, and does it lean on a wall?
var _shin_up: Array[bool] = [false, false]
var _shin_leans: Array[bool] = [false, false]
var _tone := 1.0
## What is under each point, and the wall by it, as a plane; and where it last was clear.
var _up := PackedVector3Array()
var _level := PackedFloat32Array()
var _wall := PackedVector3Array()
var _wall_at := PackedFloat32Array()
var _walled := PackedInt32Array()
var _clear := PackedVector3Array()
var _turn := 0
var _look := 0
var _cars: Array = []
var _under: Node3D
var _water := NOWHERE
var _sea: Node3D
var _space: PhysicsDirectSpaceState3D
## Whom it goes after: where they were, the way they were sent and when they come down (s; 0: it
## goes where they go), and for how long they have stood still.
var _at := Vector3.ZERO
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


## Is there room for one more, there? You always have it; of all others the nearest to the camera.
static func room_for(at: Vector3, eye: Vector3, yours: bool) -> bool:
	var now := Engine.get_process_frames()
	_all = _all.filter(func(one: RefCounted) -> bool: return not one.rests and not one.gives_way and now - one._seen_in < 30)
	if yours:
		return true
	var gap := at.distance_to(eye)
	if gap > (NEAR_SPARING if Screen.sparing else NEAR):
		return false
	var others := _all.filter(func(one: RefCounted) -> bool: return not one._yours)
	if others.size() < (MANY_SPARING if Screen.sparing else MANY):
		return true
	var furthest: RefCounted = others[0]
	for one: RefCounted in others:
		if one._from_eye > furthest._from_eye:
			furthest = one
	if furthest._from_eye < gap + 1.0:
		return false
	furthest.gives_way = true
	return true


## Lets go of the body these bones hold, `size` times as tall as usual, going at `going` as a whole
## (m/s). `own`: which of all people it is (0 to 1). `lands_in`: when whoever is thrown is down (s).
func begin(bones: Skeleton3D, size: float, going: Vector3, how: StringName, own: float, eye: Vector3, yours := false, lands_in := 0.0) -> void:
	if _ends.is_empty():
		for i in range(0, BONES.size(), 2):
			_link(BONES[i], BONES[i + 1], _ends, _shares)
		for one: Array in ROOM:
			_link(one[0], one[1], _room_ends, _room_shares)
	_size = size
	_how = HOW[how]
	_yours = yours
	_lands = lands_in
	_seen_in = Engine.get_process_frames()
	_space = bones.get_world_3d().direct_space_state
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
	_was = _p.duplicate()
	_clear = _p.duplicate()
	_up.resize(POINTS)
	_wall.resize(POINTS)
	_level.resize(POINTS)
	_wall_at.resize(POINTS)
	_walled.resize(POINTS)
	_pressed.resize(POINTS)
	_fronts.resize(4)
	_from_eye = _p[WAIST].distance_to(eye)
	_all.append(self)
	_look_round()
	for i in POINTS:
		_up[i] = Vector3.UP
		_level[i] = NOWHERE
		_feel(i)


static func _link(a: int, b: int, ends: PackedInt32Array, shares: PackedFloat32Array) -> void:
	ends.append(a)
	ends.append(b)
	var both := 1.0 / float(KILOS[a]) + 1.0 / float(KILOS[b])
	shares.append(1.0 / float(KILOS[a]) / both)
	shares.append(1.0 / float(KILOS[b]) / both)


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


## On by so much time (s). `at`: where whoever is thrown is now, `going`: how fast they go.
func go_on(delta: float, at: Vector3, going: Vector3, eye: Vector3) -> void:
	_seen_in = Engine.get_process_frames()
	_from_eye = _p[WAIST].distance_to(eye)
	_over += delta
	var steps := mini(int(_over / STEP + 0.001), CATCHES_UP)
	var from := _at
	for k in steps:
		_at = from.lerp(at, float(k + 1) / steps)
		_step(going)
	_over = clampf(_over - steps * STEP, 0.0, STEP)


## Still lying on what it lay on? (Asked for one that rests on a vehicle.)
func holds() -> bool:
	return is_instance_valid(on_car) and on_car.is_inside_tree() and on_car.global_position.distance_squared_to(_car_at) < 0.0004


func wake() -> void:
	rests = false
	on_car = null
	_under = null
	down_for = minf(down_for, 0.0)
	_quiet = 0.0
	_calm = 0.0
	_all.append(self)


static func _middle(p: PackedVector3Array) -> Vector3:
	return (p[HIP_L] + p[HIP_R] + p[SHOULDER_L] + p[SHOULDER_R]) * 0.25


## Seen from two joints beside each other and one over them: to the right, up and backwards.
static func _frame(left: Vector3, right: Vector3, over: Vector3) -> Basis:
	var x := (right - left).normalized()
	var y := over - (left + right) * 0.5
	y = (y - x * y.dot(x)).normalized()
	return Basis(x, y, x.cross(y))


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
			v = v * 0.93 + Vector3(0.0, GRAVITY * STEP * STEP * 1.3 * minf((_water - at.y) / 0.15, 1.0), 0.0)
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
	_come_to_rest(p)
	_mend(p, q, _mended)
	_mend(p, q, _mended + 2)
	_mended = 1 - _mended
	for k in (FEELS_SPARING if Screen.sparing else FEELS):
		_feel(_turn)
		_turn = (_turn + 1) % POINTS
	_look += 1
	if _look >= LOOKS_ROUND:
		_look_round()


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


## Putting it right gives it no speed it had not: joints that were pushed too far do not spring.
func _let_no_more_out(p: PackedVector3Array, q: PackedVector3Array, had: float) -> void:
	var has := 0.0
	for i in POINTS:
		has += p[i].distance_squared_to(q[i]) * float(KILOS[i])
	if has > had:
		var less := 1.0 - sqrt(had / has)
		for i in POINTS:
			q[i] += (p[i] - q[i]) * less


## What the ground does to what lies on it.
func _grip(p: PackedVector3Array, q: PackedVector3Array) -> void:
	for i in POINTS:
		if _pressed[i] > 0.0:
			var way := p[i] - q[i]
			var out := way.dot(_up[i])
			if out > 0.0:
				q[i] += _up[i] * out
			way -= _up[i] * out
			var slides := way.length()
			if slides > 0.0000001:
				p[i] -= way * minf(1.0, (SHOES if i == ANKLE_L or i == ANKLE_R else GRIP) * (_pressed[i] + 0.001) / slides)
			if down_for < 0.0 and i < TRUNK:
				down_for = 0.0
				thud = p[i].distance_to(_was[i]) / STEP + _pressed[i] / STEP
		if _walled[i] > 0 and _thick[i] - p[i].dot(_wall[i]) + _wall_at[i] > -0.002:
			var out := (p[i] - q[i]).dot(_wall[i])
			if out > 0.0:
				q[i] += _wall[i] * out


## A limb that comes free from under them does so over a few steps.
func _no_snap(p: PackedVector3Array) -> void:
	var all := _middle(p) - _middle(_was)
	for i in range(KNEE_L, POINTS):
		var went := p[i] - _was[i] - all
		if went.length_squared() > SNAPS * SNAPS:
			p[i] = _was[i] + all + went.limit_length(SNAPS)


func _stands_on_its_knee(p: PackedVector3Array, i: int) -> bool:
	var knee := p[KNEE_L + i].y
	return p[ANKLE_L + i].y - knee > FOOT_OVER * _size and knee - p[HIP_L + i].y < KNEE_OVER * _size


func _leans(p: PackedVector3Array, i: int) -> bool:
	return _walled[i] > 0 and p[i].dot(_wall[i]) - _wall_at[i] < _thick[i] + 0.03


## Is any of it in the ground? (It was asked for by turns: a foot may have gone over a kerb since.)
func _sunk() -> bool:
	var is_sunk := false
	for i in POINTS:
		_feel(i)
		is_sunk = is_sunk or _height(_p, i) < _thick[i] - SINKS
	return is_sunk


## How high a point is over what is under it.
func _height(p: PackedVector3Array, i: int) -> float:
	return p[i].dot(_up[i]) - _level[i]


func _come_to_rest(p: PackedVector3Array) -> void:
	if down_for < 0.0:
		return
	var trunk := 0.0
	var limbs := 0.0
	for i in POINTS:
		var went := p[i].distance_squared_to(_was[i])
		if i < TRUNK:
			trunk = maxf(trunk, went)
		else:
			limbs = maxf(limbs, went)
	trunk = sqrt(trunk) / STEP
	limbs = sqrt(limbs) / STEP
	var highest := maxf(maxf(_height(p, KNEE_L), _height(p, KNEE_R)), maxf(_height(p, ANKLE_L), _height(p, ANKLE_R)))
	if trunk < CALM.x and limbs < CALM.y and (highest < KNEE_UP or down_for > KNEE_FOR):
		_calm += STEP
	else:
		_calm = maxf(0.0, _calm - 2.0 * STEP)
	var goes := 1.0 - clampf((_calm - LULL) / EBBS, 0.0, 1.0)
	if goes < 1.0:
		for i in POINTS:
			p[i] = _was[i].lerp(p[i], goes)
	_quiet = _quiet + STEP if maxf(trunk, limbs) * goes < STILL else 0.0
	var done := down_for > (DONE_AFTER_SPARING if Screen.sparing else DONE_AFTER)
	if done or _quiet > STILL_FOR or goes < 0.1:
		if not done and _sunk():
			_calm = 0.0
			_quiet = 0.0
			return
		rests = true
		if is_instance_valid(_under):
			on_car = _under
			_car_at = on_car.global_position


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


# --- What is round it -------------------------------------------------------------------------

## What a point has come up against since it was last asked, and what is under it.
func _feel(i: int) -> void:
	if _ray == null:
		_ray = PhysicsRayQueryParameters3D.new()
		_ray.collision_mask = SOLID
	var at := _p[i]
	var from := _clear[i]
	# (And as far on as it gets before it is asked again, or a hand would be seen in the wall.)
	var way := at - from + ((at - _q[i]) * AHEAD).limit_length(0.8)
	var far := way.length()
	_walled[i] = maxi(0, _walled[i] - 1)
	if far > 0.03:
		_ray.from = from
		_ray.to = from + way * (1.0 + _thick[i] / far)
		var hit := _space.intersect_ray(_ray)
		if not hit.is_empty() and hit["normal"] != Vector3.ZERO:
			var normal: Vector3 = hit["normal"]
			var where: Vector3 = hit["position"]
			if (at - where).dot(normal) > _thick[i]:
				_clear[i] = at
				if absf(normal.y) < GROUND:
					_wall[i] = normal
					_wall_at[i] = normal.dot(where)
					_walled[i] = 1  # (not there yet)
				_feel_below(i, at)
				return
			_clear[i] = where + normal * _thick[i]
			if normal.y > GROUND:
				_up[i] = normal
				_level[i] = normal.dot(where)
				return
			if normal.y > -GROUND:
				_wall[i] = normal
				_wall_at[i] = normal.dot(where)
				_walled[i] = 4
				at = _clear[i]
		else:
			_clear[i] = at
	_feel_below(i, at)


func _feel_below(i: int, at: Vector3) -> void:
	_ray.from = at + Vector3(0.0, 0.22, 0.0)
	_ray.to = at - Vector3(0.0, 2.6, 0.0)
	var below := _space.intersect_ray(_ray)
	if below.is_empty() or (below["normal"] as Vector3).y < WALL:
		_up[i] = Vector3.UP
		# (Nothing there that is solid yet, far from you: then as low as they stand themselves.)
		_level[i] = _at.y if i < TRUNK and at.y < _at.y + 0.3 and below.is_empty() else NOWHERE
	else:
		_up[i] = below["normal"]
		_level[i] = _up[i].dot(below["position"])
	for car: Variant in _cars:
		if is_instance_valid(car):
			_feel_car(i, car)


## A vehicle that stands there, as it is drawn: on its bonnet, or against its side.
func _feel_car(i: int, car: Node3D) -> void:
	var box: AABB = car.hull
	var at := car.global_transform.affine_inverse() * _p[i]
	if not box.grow(_thick[i] + 0.05).has_point(at):
		return
	var over := box.end.y - at.y + 0.1
	var top := HitVolumes.vehicle(car, _p[i] + Vector3.UP * 0.3, Vector3.DOWN, 1.2)
	if top.is_empty():
		return
	if float(top["far"]) > 0.02:
		var where: Vector3 = top["at"]
		if where.y > _level[i] or _up[i].y < 0.99:
			_up[i] = Vector3.UP
			_level[i] = where.y
			_under = car
		return
	# (Inside it: out at the nearest side, or on top where that is nearer.)
	var middle := box.get_center()
	var off := at - middle
	var side := Vector2(box.size.x * 0.5 - absf(off.x), box.size.z * 0.5 - absf(off.z))
	if over < minf(side.x, side.y):
		_up[i] = Vector3.UP
		_level[i] = (car.global_transform * Vector3(at.x, box.end.y, at.z)).y
		return
	var out := Vector3(signf(off.x), 0.0, 0.0) if side.x < side.y else Vector3(0.0, 0.0, signf(off.z))
	_wall[i] = (car.global_basis * out).normalized()
	_wall_at[i] = _wall[i].dot(car.global_transform * (middle + out * (box.size * 0.5)))
	_walled[i] = 4


func _look_round() -> void:
	_look = 0
	_cars.clear()
	var middle := _middle(_p)
	for group: StringName in [&"vehicle", &"on_wheels"]:
		for car: Node3D in Nearby.around(group, middle, CARS_WITHIN):
			if car.get("hull") is AABB and car.get("def") is Dictionary and absf(float(car.get("speed"))) < STANDS and not _cars.has(car):
				_cars.append(car)
	if _sea == null:
		var tree := Engine.get_main_loop() as SceneTree
		var world := tree.get_first_node_in_group(&"world_root")
		_sea = world.get("water") if world else null
	var deep: float = _sea.depth(middle - Vector3.UP * 0.3) if _sea else 0.0
	_water = middle.y - 0.3 + deep if deep > 0.15 else NOWHERE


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
