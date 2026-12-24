extends RefCounted
## How a body moves: poses, and a walk and a run worked out once and shared by everyone.
##
## A gait is made from the ground up. A planted foot goes back under the body exactly as
## fast as the body goes forward, rolling from the heel to the toes; the legs reach for
## the feet, the hips ride as high as the legs let them, sway over the foot that carries
## and turn with the stride, and the shoulders and arms go the other way. What comes out
## is a table: for each step of a cycle, how every bone is turned. Setting a person's bones
## is then looking them up.

const Body := preload("res://core/body_mesh.gd")

## Speeds (m/s) a gait is worked out for; between two of them a body does some of each.
const SPEEDS := [0.7, 1.4, 2.0, 2.8, 4.0, 6.0, 8.5]
## Steps of a cycle (two paces) worked out, and kept (the rest are filled in between).
const WORKED := 32
const KEPT := 128
## Standing, a cycle is this long (s): two breaths, and the weight from one leg to the other.
const STANDING_SECONDS := 9.0
## Ways to stand: arms hanging, hands held in front, behind the back, on a belt. Where the
## hands are then: [the left, the right] and where the elbows point, for a right arm.
enum { LOOSE, FRONT, BEHIND, BELT }
const HANDS := {
	FRONT: [Vector3(0.012, 0.915, -0.165), Vector3(0.020, 0.940, -0.190), Vector3(1.0, 0.0, 0.5)],
	BEHIND: [Vector3(0.018, 0.960, 0.195), Vector3(0.012, 0.935, 0.215), Vector3(1.0, 0.0, 0.3)],
	BELT: [Vector3(0.118, 1.000, -0.155), Vector3(0.118, 1.000, -0.155), Vector3(0.8, 0.0, 1.0)],
}
## How far down the forearm the palm is (m from the elbow).
const PALM := 0.34

const LEG := Body.THIGH + Body.SHIN
const HEEL := -0.06  # m from the ankle, along the foot
const TOES := 0.15


class Gait:
	## KEPT rows of a turn for each bone.
	var turns: Array[Quaternion] = []
	## How far the hips are from where they are at rest, for each row.
	var hips := PackedVector3Array()
	## The ground one cycle covers (m).
	var cycle := 0.0


static var _gaits: Array[Gait] = []
static var _standing: Dictionary = {}
static var _steady: Dictionary = {}
static var _poses: Dictionary = {}


## The weight from one leg to the other and back, in one of the ways to stand.
static func standing(way := LOOSE) -> Gait:
	if not _standing.has(way):
		_standing[way] = _worked_out(_stand_at.bind(way))
	return _standing[way]


## One for each of SPEEDS.
static func gaits() -> Array[Gait]:
	if _gaits.is_empty():
		for speed: float in SPEEDS:
			_gaits.append(_gait(speed))
	return _gaits


## The one for someone who keeps to a speed, 0.7 m/s or more: made of the two nearest once,
## so that what they do needs only looking up. (Good for a little faster or slower too:
## the ground a cycle covers goes with its strides.)
static func steady(speed: float) -> Gait:
	var key := roundi(clampf(speed, SPEEDS[0], SPEEDS[-1]) * 10.0)
	if not _steady.has(key):
		var i := 1
		while i < SPEEDS.size() - 1 and key * 0.1 > SPEEDS[i]:
			i += 1
		var slower := gaits()[i - 1]
		var faster := gaits()[i]
		var share := clampf((key * 0.1 - SPEEDS[i - 1]) / (SPEEDS[i] - SPEEDS[i - 1]), 0.0, 1.0)
		var out := Gait.new()
		for n in slower.turns.size():
			out.turns.append(slower.turns[n].slerp(faster.turns[n], share))
		for n in KEPT:
			out.hips.append(slower.hips[n].lerp(faster.hips[n], share))
		out.cycle = lerpf(slower.cycle, faster.cycle, share)
		_steady[key] = out
	return _steady[key]


static func _gait(speed: float) -> Gait:
	var g := {}
	var run := smoothstep(2.0, 2.8, speed)
	g["run"] = run
	# How long a cycle takes, and how much of it each foot is on the ground.
	var seconds := lerpf(1.036 * pow(1.4 / speed, 0.55), 0.785 - 0.031 * speed, run)
	g["stance"] = lerpf(0.62, 0.36 - 0.02 * speed, run)
	g["back"] = speed * seconds * g["stance"]
	g["strike"] = deg_to_rad(lerpf(minf(20.0, 13.0 * speed), 6.0, run))
	g["push"] = deg_to_rad(lerpf(minf(62.0, 28.0 + 24.0 * speed), 52.0, run))
	g["rise"] = lerpf(0.35, 0.45, run)
	g["lift"] = lerpf(0.035, 0.07 + 0.032 * speed, run)
	g["lean"] = deg_to_rad(lerpf(2.0, 5.0 + 1.3 * speed, run))
	g["share"] = clampf(speed / 1.4, 0.4, 1.0)
	g["speed"] = speed
	# Where the foot comes down, so that the ankle goes as far behind the hips as before.
	g["front"] = (g["back"] - 0.127) * lerpf(0.42, 0.42 - 0.22 * exp((2.8 - speed) / 1.6), run)
	# As high as the legs reach at every moment a foot is down.
	var high := 0.94
	while high > 0.6:
		var fits := true
		for n in WORKED:
			var at := float(n) / WORKED
			if at < g["stance"]:
				var foot := _foot(at, g)
				var hip := high + _bob(at, g)
				if Vector2(foot.x, foot.y - hip).length() > LEG - 0.002:
					fits = false
					break
		if fits:
			break
		high -= 0.004
	g["high"] = high
	var out := _worked_out(_go_at.bind(g))
	out.cycle = speed * seconds
	return out


## The height of the hips above their mean: walking they are lowest with both feet down,
## running while a foot is.
static func _bob(at: float, g: Dictionary) -> float:
	return lerpf(0.022 * g["share"] * cos(2.0 * TAU * (at - 0.31)), -0.032 * cos(2.0 * TAU * (at - g["stance"] * 0.5)), g["run"])


## Where a foot is at a moment of its own cycle, which begins as it comes down: how far the
## ankle is ahead of the hips, how high it is, and how far the toes are up (radians).
static func _foot(at: float, g: Dictionary) -> Vector3:
	var stance: float = g["stance"]
	if at < stance:
		return _planted(at / stance, g)
	var w := (at - stance) / (1.0 - stance)
	var from := _planted(1.0, g)
	var to := _planted(0.0, g)
	var slope: float = -g["back"] * (1.0 - stance) / stance * 0.45
	var w2 := w * w
	var w3 := w2 * w
	var ahead := (2.0 * w3 - 3.0 * w2 + 1.0) * from.x + (w3 - 2.0 * w2 + w) * slope + (3.0 * w2 - 2.0 * w3) * to.x + (w3 - w2) * slope
	var up: float = lerpf(from.y, to.y, smoothstep(0.0, 1.0, w)) + g["lift"] * sin(PI * pow(w, 0.8))
	return Vector3(ahead, up, lerpf(from.z, to.z, smoothstep(0.05, 0.85, w)))


## The same with the foot on the ground, `u` of the way from coming down to going up.
static func _planted(u: float, g: Dictionary) -> Vector3:
	var flat: float = g["front"] - g["back"] * u
	var pitch: float = g["strike"] * (1.0 - smoothstep(0.0, 0.2, u)) - g["push"] * pow(smoothstep(g["rise"], 1.0, u), 1.3)
	# Over the heel while the toes are up, over the toes while the heel is.
	var pivot := HEEL if pitch > 0.0 else TOES
	var arm := Vector2(-pivot, Body.ANKLE).rotated(pitch)
	return Vector3(flat + pivot + arm.x, arm.y, pitch)


static func _go_at(at: float, g: Dictionary) -> Array:
	var run: float = g["run"]
	var share: float = g["share"]
	var turn := cos(TAU * at)  # 1: the left foot is ahead
	var carry := cos(TAU * (at - g["stance"] * 0.5))  # 1: the left foot carries
	var hips_yaw := -deg_to_rad(lerpf(7.0, 8.0, run)) * share * turn
	var hips_roll := -deg_to_rad(lerpf(4.0, 3.0, run)) * share * carry
	var chest_yaw := deg_to_rad(lerpf(6.0, 11.0, run)) * share * turn
	var hips := Quaternion.from_euler(Vector3(-g["lean"] * 0.3, hips_yaw, hips_roll))
	var middle := Vector3(-lerpf(0.022, 0.008, run) * carry, g["high"] + _bob(at, g), 0.0)
	var out := _rest()
	out[Body.HIPS] = hips
	out[Body.SPINE] = Quaternion.from_euler(Vector3(-g["lean"] * 0.7, chest_yaw - hips_yaw, -hips_roll * 1.2))
	out[Body.HEAD] = Quaternion.from_euler(Vector3(g["lean"] * 0.8, -chest_yaw * 0.85, hips_roll * 0.2))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var foot := _foot(fposmod(at + 0.5 * i, 1.0), g)
		_reach(out, i, middle, hips, Vector3(side * lerpf(0.082, 0.06, run), foot.y, -foot.x), foot.z, deg_to_rad(6.0))
		var ahead: float = turn * side  # 1: this arm is ahead, the other side's leg being
		var swing := deg_to_rad(lerpf(-3.0 + 18.0 * share * ahead, -13.0 + (24.0 + 1.5 * g["speed"]) * ahead, run))
		out[Body.ARM_L + i] = Quaternion.from_euler(Vector3(swing + g["lean"], 0.0, side * deg_to_rad(lerpf(5.0, 9.0, run))))
		out[Body.FORE_L + i] = Quaternion(Vector3.RIGHT, deg_to_rad(lerpf(12.0 + 4.0 * share * (ahead + 1.0), 90.0 + 5.0 * ahead, run)))
	return [out, middle - Vector3(0, Body.HIP_HEIGHT, 0)]


## Standing: both feet stay where they are, the weight goes from one leg to the other and
## back (the hip over the free leg drops and its knee gives), and the chest rises and falls.
static func _stand_at(at: float, way: int) -> Array:
	var over := clampf(1.5 * sin(TAU * at), -1.0, 1.0)
	over = over * (1.5 - 0.5 * over * over)
	var breath := sin(2.0 * TAU * at)
	var hips := Quaternion.from_euler(Vector3(0.0, deg_to_rad(4.0) * over, deg_to_rad(4.2) * over))
	var middle := Vector3(0.036 * over, Body.HIP_HEIGHT - 0.003 - 0.006 * absf(over), 0.0)
	var out := _rest()
	out[Body.HIPS] = hips
	out[Body.SPINE] = Quaternion.from_euler(Vector3(deg_to_rad(-1.0 + 0.9 * breath), deg_to_rad(-3.0) * over, deg_to_rad(-6.2) * over))
	out[Body.HEAD] = Quaternion.from_euler(Vector3(deg_to_rad(0.6 - 0.8 * breath), deg_to_rad(6.0) * sin(TAU * at + 0.8), deg_to_rad(2.0) * over))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_reach(out, i, middle, hips, Vector3(side * 0.112, Body.ANKLE, side * 0.008), 0.0, deg_to_rad(7.0 + 5.0 * i))
		if HANDS.has(way):
			_hold_at(out, i, HANDS[way][i], HANDS[way][2])
			continue
		# (The arm on the side that drops hangs a little further out and more bent.)
		var free := 0.5 - 0.5 * side * over
		out[Body.ARM_L + i] = Quaternion.from_euler(Vector3(deg_to_rad(-5.0 + 4.0 * free), side * deg_to_rad(12.0), side * deg_to_rad(5.0 + 3.0 * free + 0.7 * breath)))
		out[Body.FORE_L + i] = Quaternion(Vector3.RIGHT, deg_to_rad(14.0 + 8.0 * free + 1.5 * breath))
	return [out, middle - Vector3(0, Body.HIP_HEIGHT, 0)]


## Bends arm `i` so that its palm is at `palm` on the resting body (x towards its own side)
## and its elbow points to `elbow`.
static func _hold_at(out: Array[Quaternion], i: int, palm: Vector3, elbow: Vector3) -> void:
	var own := Vector3(-1.0 if i == 0 else 1.0, 1.0, 1.0)
	var upper := Body.SHOULDER.y - Body.ELBOW.y
	var way := (palm - Body.SHOULDER) * own
	var far := minf(way.length(), upper + PALM - 0.001)
	var bend := PI - acos((upper * upper + PALM * PALM - far * far) / (2.0 * upper * PALM))
	# The same three directions on the arm hanging down and on the arm as it should be:
	# to the palm, to the elbow, and across both.
	var hanging := Vector3(0.0, -upper - PALM * cos(bend), -PALM * sin(bend)).normalized()
	var aim := way.normalized()
	out[Body.ARM_L + i] = Quaternion(_facing(aim, elbow * own) * _facing(hanging, Vector3.BACK).transposed())
	out[Body.FORE_L + i] = Quaternion(Vector3.RIGHT, bend)


## The right arm with its palm at the ear, the elbow down in front: [the arm, the forearm].
static func at_the_ear() -> Array[Quaternion]:
	if not _poses.has("ear"):
		var out := _rest()
		_hold_at(out, 1, Vector3(0.118, 1.615, -0.02), Vector3(0.5, 0.0, -1.0))
		var arm: Array[Quaternion] = [out[Body.ARM_R], out[Body.FORE_R]]
		_poses["ear"] = arm
	return _poses["ear"]


static func _facing(aim: Vector3, aside: Vector3) -> Basis:
	var out := (aside - aim * aim.dot(aside)).normalized()
	return Basis(aim, out, aim.cross(out))


## Bends leg `i` so that its ankle is at `ankle`, the toes `pitch` up and `aside` outward.
static func _reach(out: Array[Quaternion], i: int, middle: Vector3, hips: Quaternion, ankle: Vector3, pitch: float, aside: float) -> void:
	var side := -1.0 if i == 0 else 1.0
	var way := ankle - (middle + hips * Vector3(side * 0.092, 0.0, 0.0))
	var far := clampf(way.length(), 0.3, LEG - 0.0005)
	var knee := PI - acos(clampf((Body.THIGH * Body.THIGH + Body.SHIN * Body.SHIN - far * far) / (2.0 * Body.THIGH * Body.SHIN), -1.0, 1.0))
	var ahead := acos(clampf((Body.THIGH * Body.THIGH + far * far - Body.SHIN * Body.SHIN) / (2.0 * Body.THIGH * far), -1.0, 1.0))
	var thigh := Quaternion(Vector3.BACK, atan2(way.x, -way.y)) * Quaternion(Vector3.RIGHT, atan2(-way.z, Vector2(way.x, way.y).length()) + ahead)
	var shin := Quaternion(Vector3.RIGHT, -knee)
	out[Body.THIGH_L + i] = hips.inverse() * thigh
	out[Body.SHIN_L + i] = shin
	out[Body.FOOT_L + i] = (thigh * shin).inverse() * Quaternion.from_euler(Vector3(pitch, -side * aside, 0.0))


static func _rest() -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	out.resize(Body.BONES)
	out.fill(Quaternion.IDENTITY)
	return out


## A table out of what `at_moment` says for the moments of a cycle (0 to 1).
static func _worked_out(at_moment: Callable) -> Gait:
	var rows: Array = []
	for n in WORKED:
		rows.append(at_moment.call(float(n) / WORKED))
	var out := Gait.new()
	var between := KEPT / WORKED
	for n in KEPT:
		var one: Array = rows[n / between]
		var two: Array = rows[(n / between + 1) % WORKED]
		var share := float(n % between) / between
		for bone in Body.BONES:
			out.turns.append((one[0][bone] as Quaternion).slerp(two[0][bone], share))
		out.hips.append((one[1] as Vector3).lerp(two[1], share))
	return out


## The poses that are held: how each limb is turned, in degrees as [forward, out to its own
## side], the left one and the right one (the same, where there is one).
const HELD := {
	"sit": {"thigh": [[88, 5]], "shin": [[-88, 0]], "arm": [[17, 6]], "fore": [[44, 0]], "spine": 2},
	"ride": {"thigh": [[75, 12]], "shin": [[-80, 0]], "foot": [[5, 0]], "arm": [[44, 4]], "fore": [[26, 0]], "spine": -12, "head": 8},
	"down": {"thigh": [[4, 9], [14, 6]], "shin": [[-9, 0], [-34, 0]], "foot": [[-20, 0]], "arm": [[-9, 64], [-7, 38]], "fore": [[6, 0], [12, 0]], "head": 4},
	"prone": {"thigh": [[1, 9], [5, 7]], "shin": [[-4, 0], [-10, 0]], "foot": [[-58, 0]], "arm": [[165, 34], [150, 52]], "fore": [[28, 0], [48, 0]], "head": 12},
	"thrown": {"thigh": [[34, 12], [-18, 9]], "shin": [[-42, 0], [-26, 0]], "foot": [[-24, 0]], "arm": [[30, 98], [18, 84]], "fore": [[26, 0], [44, 0]], "spine": -6},
}


## How flat a skirt lies over the thighs, sitting (1: as it hangs).
const LAP := {"sit": 0.58, "ride": 0.64}


## How the bones are turned in one of the HELD poses.
static func held(pose: String) -> Array[Quaternion]:
	if not _poses.has(pose):
		var how: Dictionary = HELD[pose]
		var out := _rest()
		out[Body.SPINE] = Quaternion(Vector3.RIGHT, deg_to_rad(how.get("spine", 0)))
		out[Body.HEAD] = Quaternion(Vector3.RIGHT, deg_to_rad(how.get("head", 0)))
		for limb: Array in [["thigh", Body.THIGH_L], ["shin", Body.SHIN_L], ["foot", Body.FOOT_L], ["arm", Body.ARM_L], ["fore", Body.FORE_L]]:
			var two: Array = how.get(limb[0], [[0, 0]])
			for i in 2:
				var turn: Array = two[mini(i, two.size() - 1)]
				out[limb[1] + i] = Quaternion.from_euler(Vector3(deg_to_rad(turn[0]), 0.0, deg_to_rad(turn[1]) * (-1.0 if i == 0 else 1.0)))
		_poses[pose] = out
	return _poses[pose]
