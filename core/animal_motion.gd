extends RefCounted
## How a kind of animal holds and moves itself: for each gait a cycle of moments, each with
## a turn for every bone and a place for the body. Worked out once, a moment when it is
## first wanted, and only looked up after that; a gait knows how far a cycle carries, so
## feet do not slide.
##
## Legs are not swung but placed: the gait says where a foot is and when it is off the
## ground, and the leg bends to it. What the numbers of a kind do not suit is in its "body"
## ("gaits"). tools/draw_animals.py does the same sums.

const Bones := preload("res://core/animal_mesh.gd")

const MOMENTS := 48
## How long a foot stands (of a cycle), how far it steps and lifts (in legs), when each comes
## down (front left, hind left, front right, hind right), how much the back rocks and arches
## (degrees), how far it rises, how low it is carried (in legs), and how much a foot turns.
const GAITS := {
	&"walk": {"stance": 0.62, "step": 0.90, "lift": 0.09, "feet": [0.25, 0.0, 0.75, 0.5], "rock": 0.6, "arch": 0.8, "rise": 0.008, "low": 0.0, "fold": 0.6},
	&"stalk": {"stance": 0.70, "step": 0.85, "lift": 0.09, "feet": [0.25, 0.0, 0.75, 0.5], "rock": 0.4, "arch": 0.6, "rise": 0.004, "low": 0.20, "fold": 0.9},
	&"trot": {"stance": 0.38, "step": 0.90, "lift": 0.17, "feet": [0.0, 0.5, 0.5, 0.0], "rock": 0.5, "arch": 1.0, "rise": 0.035, "low": 0.0, "fold": 1.0},
	&"gallop": {"stance": 0.20, "step": 1.05, "lift": 0.30, "feet": [0.42, 0.0, 0.54, 0.10], "rock": 6.0, "arch": 11.0, "rise": 0.09, "low": 0.0, "fold": 1.0},
	&"hop": {"stance": 0.26, "step": 1.15, "lift": 0.34, "feet": [0.46, 0.0, 0.54, 0.0], "rock": 13.0, "arch": 17.0, "rise": 0.20, "low": 0.0, "fold": 1.0},
}
## Held, not gone through: one moment each.
const HELD := [&"stand", &"graze", &"lie", &"sit", &"glide", &"down"]

static var _made: Dictionary = {}

var rig: Bones
## How high the longest leg is hung.
var leg := 0.0
## How often the wings beat in a second.
var beats := 3.0

var _body: Dictionary
var _gaits: Dictionary = {}
## Gait -> an Array of MOMENTS, each null or [place of the body, Array[Quaternion]].
var _rows: Dictionary = {}
var _turn: Array[Basis] = []
var _place := PackedVector3Array()


static func of(id: String, body: Dictionary, bones: Bones) -> RefCounted:
	if not _made.has(id):
		var made: RefCounted = new()
		made._body = body
		made.rig = bones
		made._turn.resize(bones.names.size())
		made._place = bones.at.duplicate()
		for one in bones.legs:
			made.leg = maxf(made.leg, one["points"][0].y)
		made.beats = float(body.get("fly", {}).get("rate", 3.0))
		_made[id] = made
	return _made[id]


## What the body does at `share` (0 to 1) of a cycle: [where the body is, each bone's turn].
func moment(what: StringName, share: float) -> Array:
	var rows: Array = _rows.get(what, [])
	if rows.is_empty():
		rows.resize(1 if HELD.has(what) and (what != &"down" or rig.spine.is_empty()) else MOMENTS)
		_rows[what] = rows
	var i := int(share * rows.size()) % rows.size()
	if rows[i] == null:
		rows[i] = _work_out(what, float(i) / rows.size())
	return rows[i]


## How far a cycle of a gait carries (m, on a grown one).
func stride(what: StringName) -> float:
	if what == &"slither":
		return 1.1
	if not GAITS.has(what) or leg <= 0.0:
		return 1.0
	var gait := _gait(what)
	return gait["step"] * leg / gait["stance"]


func _work_out(what: StringName, share: float) -> Array:
	for b in rig.names.size():
		_turn[b] = Basis.IDENTITY
	_place[0] = rig.at[0]
	match what:
		&"slither":
			_slither(share, 0.42)
		&"fly", &"glide":
			_flap(share, what == &"glide")
		_:
			if not rig.spine.is_empty():
				_slither(0.2, 0.62)
			elif rig.legs.is_empty():
				_flap(0.75, true)
			elif GAITS.has(what):
				_go(what, share)
			else:
				_hold(what)
			if what == &"down":
				if rig.spine.is_empty():
					_fall()
				else:
					_slacken(share)
	var turns: Array[Quaternion] = []
	for b in rig.names.size():
		var parent := rig.parents[b]
		turns.append(((_turn[parent].inverse() if parent >= 0 else Basis.IDENTITY) * _turn[b]).get_rotation_quaternion())
	return [_place[0], turns]


# --- One pose --------------------------------------------------------------------------------

## A bone turned within the one it hangs from.
func _set_turn(b: int, turn: Basis) -> void:
	_turn[b] = _turn[rig.parents[b]] * turn
	_put(b)


func _put(b: int) -> void:
	var parent := rig.parents[b]
	_place[b] = _place[parent] + _turn[parent] * (rig.at[b] - rig.at[parent])


static func _tip(angle: float) -> Basis:
	return Basis(Vector3.RIGHT, angle)


## The back bent, the neck and the head kept as level as they were.
func _set_trunk(arch: float, yaw: float, rock: float) -> void:
	if rig.bone(&"chest") >= 0:
		_set_turn(rig.chest, Basis(Vector3.UP, yaw) * _tip(arch))
	var shares := {&"neck": 0.6, &"throat": 0.0, &"head": 0.4}
	for part: StringName in shares:
		var b := rig.bone(part)
		if b >= 0:
			_set_turn(b, _tip(-(rock + arch) * shares[part]) * Basis(Vector3.UP, -yaw * 0.5 * shares[part]))


## What only goes along: ears, folded wings.
func _set_rest() -> void:
	for b in rig.ears:
		_set_turn(b, Basis.IDENTITY)
	for wing in rig.wings:
		_set_turn(wing["bones"][0], Basis.IDENTITY)
		_set_turn(wing["bones"][1], Basis.IDENTITY)
		_set_turn(wing["folded"], Basis.IDENTITY)


## A leg bent so that its toe is at `toe`, the foot turned by `tip` (more: toes forward). It
## folds no further than an animal's own does while it goes (`going`).
func _set_leg(one: Dictionary, toe: Vector3, tip: float, going := false) -> void:
	var points: Array[Vector3] = one["points"]
	var bones: Array[int] = one["bones"]
	var on: int = one["on"]
	var root := _place[on] + _turn[on] * (points[0] - rig.at[on])
	var foot := _tip(tip)
	var to := toe - foot * (points[3] - points[2]) - root
	var upper := points[0].distance_to(points[1])
	var lower := points[1].distance_to(points[2])
	var standing := points[0].distance_to(points[2])
	var least := absf(upper - lower) + 0.001
	if going:
		least = maxf(least, minf(0.66 * (upper + lower), 0.92 * standing) if one["front"] else 0.86 * standing)
	var reach := clampf(to.length(), least, (upper + lower) * 0.999)
	var way := to.normalized()
	var rest := (points[2] - points[0]).normalized()
	var bend := (points[1] - points[0]) - rest * (points[1] - points[0]).dot(rest)
	if bend.length() < 0.004:
		bend = Vector3.BACK if one["front"] else Vector3.FORWARD
	bend = (bend - way * bend.dot(way)).normalized()
	var along := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var knee := root + way * along + bend * sqrt(maxf(upper * upper - along * along, 0.0))
	_turn[bones[0]] = Basis(Quaternion((points[1] - points[0]).normalized(), (knee - root).normalized()))
	_place[bones[0]] = root
	_turn[bones[1]] = Basis(Quaternion((points[2] - points[1]).normalized(), (root + way * reach - knee).normalized()))
	_place[bones[1]] = knee
	_turn[bones[2]] = foot
	_place[bones[2]] = root + way * reach


# --- Gaits -----------------------------------------------------------------------------------

func _gait(what: StringName) -> Dictionary:
	if not _gaits.has(what):
		var gait: Dictionary = GAITS[what].duplicate()
		gait.merge(_body.get("gaits", {}).get(String(what), {}), true)
		_gaits[what] = gait
		gait["down"] = _settle(gait)
	return _gaits[what]


## Where a foot is in its own cycle: [how far behind where it stands, how high, how it is turned].
func _foot(front: bool, gait: Dictionary, share: float) -> Vector3:
	var step: float = gait["step"] * leg
	var stance: float = gait["stance"]
	var fold: float = gait["fold"]
	if share < stance:
		var s := share / stance
		return Vector3(step * (s - 0.5), 0.0, (lerpf(0.16, 0.0, smoothstep(0.0, 0.25, s)) - 0.5 * smoothstep(0.55, 1.0, s)) * fold)
	var s := (share - stance) / (1.0 - stance)
	var tip := lerpf(-0.5, 0.16, smoothstep(0.25, 1.0, s)) + (-1.35 if front else -0.95) * pow(sin(PI * minf(1.0, s * 1.15)), 2.0)
	return Vector3(lerpf(step * 0.5, -step * 0.5, s * s * (3.0 - 2.0 * s)), gait["lift"] * leg * pow(sin(PI * s), 0.8), tip * fold)


## How far the body comes down for its feet to stay on the ground as long as they should.
func _settle(gait: Dictionary) -> float:
	var down: float = gait["low"] * leg
	for one in rig.legs:
		var points: Array[Vector3] = one["points"]
		var most := (points[0].distance_to(points[1]) + points[1].distance_to(points[2])) * 0.985
		for share: float in [0.0, 0.5, 0.999]:
			var foot := _foot(one["front"], gait, share * gait["stance"])
			var ankle := points[3] + Vector3(0.0, foot.y, foot.x) - _tip(foot.z) * (points[3] - points[2])
			for i in 40:
				if ankle.distance_to(points[0] - Vector3(0.0, down, 0.0)) <= most:
					break
				down += 0.01 * leg
	return down


func _go(what: StringName, share: float) -> void:
	var gait := _gait(what)
	var sprawl := deg_to_rad(_body.get("sprawl", 0.0))
	var turn := TAU * share
	var rock := deg_to_rad(gait["rock"]) * cos(turn - 0.6)
	var arch := deg_to_rad(gait["arch"]) * cos(turn + 0.5)
	var once := what == &"gallop" or what == &"hop"
	var rise: float = gait["rise"] * leg * cos(turn * (1.0 if once else 2.0) - 1.2)
	var sway := sprawl * sin(turn)
	_place[0] = rig.at[0] + Vector3(0.0, rise - gait["down"], 0.0)
	_turn[0] = Basis(Vector3.UP, sway) * _tip(rock)
	_set_trunk(arch, -2.0 * sway, rock)
	if what == &"stalk":
		_bow(0.35)
	var feet: Array = gait["feet"]
	for i in rig.legs.size():
		var one := rig.legs[i]
		# (A bird's two legs are the hind ones: half a cycle apart.)
		var when: float = feet[i] if rig.legs.size() == 4 else 0.5 * i
		var foot := _foot(one["front"], gait, fposmod(share - when, 1.0))
		_set_leg(one, one["points"][3] + Vector3(0.0, foot.y, foot.x), foot.z, true)
	for k in rig.tail.size():
		_set_turn(rig.tail[k], Basis(Vector3.UP, sway * 1.6 * cos(turn - 0.9 * k)))
	_set_rest()


# --- Standing, eating, resting ---------------------------------------------------------------

func _hold(what: StringName) -> void:
	match what:
		&"graze":
			_reach_down()
			for one in rig.legs:
				_set_leg(one, one["points"][3], 0.0)
		&"lie", &"sit":
			_set_down(what)
		_:
			_set_trunk(0.0, 0.0, 0.0)
			for one in rig.legs:
				_set_leg(one, one["points"][3], 0.0)
	var droop := deg_to_rad(_body.get("rest", {}).get("tail", 0.0)) if what == &"lie" or what == &"sit" else 0.0
	for b in rig.tail:
		_set_turn(b, _tip(droop))
	_set_rest()


## The mouth to the ground: the neck as far as it goes, then the shoulders too.
func _reach_down() -> void:
	var head := rig.bone(&"head")
	for i in 21:
		var tilt := i * 0.02
		_turn[0] = _tip(-tilt)
		_place[0] = rig.at[0] - Vector3(0.0, tilt * 0.10 * leg, 0.0)
		for k in range(0, 60, 5):  # (in strides, and then back to where it first touched)
			if not _bowed(k, head):
				continue
			while k > 0 and _bowed(k - 1, head):
				k -= 1
			_bowed(k, head)
			return


## Is the mouth on the ground with the head so far down?
func _bowed(k: int, head: int) -> bool:
	_bow(k * 0.04)
	return (_place[head] + _turn[head] * (rig.mouth - rig.at[head])).y < 0.02


## The head down by `angle`, shared between back, neck and head.
func _bow(angle: float) -> void:
	var throat := rig.bone(&"throat")
	if rig.bone(&"chest") >= 0:
		_set_turn(rig.chest, _tip(-0.06 * angle))
	if rig.bone(&"neck") >= 0:
		_set_turn(rig.bone(&"neck"), _tip(-angle * (0.75 if throat >= 0 else 0.95)))
	if throat >= 0:
		_set_turn(throat, _tip(-angle * 0.25))
	_set_turn(rig.bone(&"head"), _tip(angle * 0.30))


func _set_down(what: StringName) -> void:
	var rest: Dictionary = _body.get("rest", {})
	var sits := what == &"sit" and rest.has("sit")
	var drop: float = rest["sit"][0] if sits else rest.get("lie", 0.3 * leg)
	var tilt := deg_to_rad(rest["sit"][1]) if sits else 0.0
	_turn[0] = _tip(tilt)
	_place[0] = rig.at[0] - Vector3(0.0, drop, 0.0)
	_set_trunk(0.0, 0.0, tilt)
	for one in rig.legs:
		var points: Array[Vector3] = one["points"]
		if sits and one["front"]:
			_set_leg(one, points[3], 0.0)
			continue
		# The foot flat along the ground, ahead of where it stood.
		var tip := atan2(points[2].y - points[3].y, points[2].z - points[3].z)
		var toe := points[3] * Vector3(1.25, 0.0, 1.0) + Vector3(0.0, 0.055, -0.16 if one["front"] else -0.30) * leg
		_set_leg(one, toe, tip * 0.94)


## On its side, the legs limp.
func _fall() -> void:
	var over := Basis(Vector3.BACK, deg_to_rad(84.0))
	for b in rig.names.size():
		_turn[b] = over * _turn[b]
	_place[0] = Vector3(rig.at[0].y * 0.5, rig.girth * 0.9, rig.at[0].z)
	for one in rig.legs:
		var bones: Array[int] = one["bones"]
		var limp := 0.25 if one["front"] else -0.18
		for k in 3:
			_turn[bones[k]] = over * _tip(limp * [1.0, -0.6, -1.8][k])


# --- Without legs ----------------------------------------------------------------------------

func _flap(share: float, still: bool) -> void:
	var fly: Dictionary = _body.get("fly", {})
	var tilt := deg_to_rad(fly.get("tilt", 0.0))
	var beat := deg_to_rad(fly.get("beat", 42.0))
	var turn := TAU * share
	_turn[0] = _tip(tilt)
	if not still:
		_place[0] = rig.at[0] - Vector3(0.0, 0.05 * absf(rig.at[0].y) * sin(turn), 0.0)
	_set_trunk(0.0, 0.0, tilt)
	var tuck: Array = fly.get("neck", [])
	for i in tuck.size():
		_set_turn(rig.bone([&"neck", &"throat", &"head"][i]), _tip(deg_to_rad(tuck[i])))
	for one in rig.legs:
		var bones: Array[int] = one["bones"]
		_set_turn(bones[0], _tip(-1.15))
		_set_turn(bones[1], _tip(-0.2))
		_set_turn(bones[2], _tip(-0.9))
	for b in rig.tail:
		_set_turn(b, Basis.IDENTITY)
	for b in rig.ears:
		_set_turn(b, Basis.IDENTITY)
	for wing in rig.wings:
		var side: float = wing["side"]
		var up := deg_to_rad(7.0) if still else beat * sin(turn) + 0.12
		var bend := deg_to_rad(-9.0) if still else 0.55 * beat * sin(turn - 1.1) - 0.12
		var twist := 0.05 if still else 0.18 * maxf(0.0, cos(turn))
		_set_turn(wing["bones"][0], Basis(Vector3.BACK, side * up) * Basis(Vector3.UP, -side * twist))
		_set_turn(wing["bones"][1], Basis(Vector3.BACK, side * bend))
		_set_turn(wing["folded"], Basis.IDENTITY)


## The wave gone out of it, and further over on its back the further from the head.
func _slacken(share: float) -> void:
	_slither(0.35, 0.34)
	var all: Array[int] = [0]
	all.append_array(rig.spine)
	all.append(rig.bone(&"head"))
	for i in all.size():
		# (Round the line from this joint to the next, or it would roll the rest of it into the ground.)
		var along := (rig.at[all[i + 1]] - rig.at[all[i]]).normalized() if i + 1 < all.size() else Vector3.FORWARD
		_turn[all[i]] = _turn[all[i]] * Basis(along, -share * (0.5 + 2.1 * smoothstep(0.0, 1.0, 1.0 - float(i) / (all.size() - 1))))


## A wave that runs back along the body, the head kept steadier than the rest.
func _slither(share: float, wide: float) -> void:
	var all: Array[int] = [0]
	for b in rig.spine:
		all.append(b)
	all.append(rig.bone(&"head"))
	var middle := 0.0
	for i in all.size():
		var yaw := wide * sin(TAU * (share - 1.25 * i / all.size())) * (0.5 if i == all.size() - 1 else 1.0)
		_turn[all[i]] = Basis(Vector3.UP, yaw)
		if i > 0:
			_put(all[i])
		middle += _place[all[i]].x / all.size()
	_place[0].x -= middle
