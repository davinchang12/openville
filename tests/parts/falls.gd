extends RefCounted
## core/limp.gd: whoever is hit, shot or thrown off something falls as a body does, comes to lie on
## what is there and gets up from there; and blows that do not fell anyone are seen to land.

const Humanoid := preload("res://core/humanoid.gd")
const Limp := preload("res://core/limp.gd")
const Body := preload("res://core/body_mesh.gd")
const HitVolumes := preload("res://core/hit_volumes.gd")
const Injury := preload("res://core/injury.gd")
const Screen := preload("res://core/screen.gd")
const STEP := 1.0 / 60.0
## A place of our own, high over whatever else there is.
const HERE := Vector3(0, 300, 0)
## At the hips a thigh goes back and out no further than this, a back bends no further (radians):
## what core/limp.gd holds them to, and a little for the trunk giving way with it.
const MOST_BACK := 0.7
const MOST_BENT := 1.75
const MOST_TURNED := 1.4
## An ankle no higher than this over the ground (m) lies on it, or on the other leg.
const FOOT_LIES := 0.3
## Deeper in a wall than this (m) is seen.
const GRAZES := 0.1

var _t: Node
var _built: Array[Node3D] = []


func run(t: Node) -> void:
	_t = t
	var camera := Camera3D.new()
	t.add_child(camera)
	camera.global_position = HERE + Vector3(0, 2, 6)
	camera.make_current()
	await _throws()
	await _same_again()
	await _on_a_slope()
	await _over_a_kerb()
	await _down_steps()
	await _by_a_wall()
	await _so_many()
	await _gets_up()
	_keep_their_feet()
	await _costs()
	await _on_a_car()
	camera.free()


# --- What they fall on, and who ---------------------------------------------------------------------

func _box(middle: Vector3, size: Vector3, tilt := 0.0) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = size
	shape.shape = solid
	body.add_child(shape)
	_t.add_child(body)
	body.global_transform = Transform3D(Basis(Vector3.BACK, tilt), HERE) * Transform3D(Basis.IDENTITY, middle)
	_built.append(body)


func _flat() -> void:
	await _clear()
	_box(Vector3(0, -1, 0), Vector3(60, 2, 60))
	await _t.frames(2)


func _clear() -> void:
	for one in _built:
		one.free()
	_built.clear()
	await _t.frames(2)


func _made(who := 1) -> Node3D:
	var body: Node3D = Humanoid.new()
	body.configure("red", "denim", "skin", false)
	body.who = who
	_t.add_child(body)
	body.global_position = HERE
	body._born = -1  # (from one pose to the next at once: that is for the picture it is made in)
	for i in 30:
		body.animate(0.0, STEP)
	return body


## Thrown as core/injury.gd and core/person.gd have it: through the air, down and still. `each` is
## asked after every picture. Seconds from coming down until it lay still.
func _thrown(body: Node3D, blow: Vector3, how := &"struck", step := STEP, each := Callable()) -> float:
	var fly := Injury.toss(blow) if how == &"struck" else Injury.pitch(blow)
	var lands := 2.0 * fly.y / 20.0
	body.fall(fly, how, lands)
	return _until_still(body, fly, lands, step, each)


func _until_still(body: Node3D, fly: Vector3, lands: float, step := STEP, each := Callable()) -> float:
	var from := body.global_position
	var gone := 0.0
	while body.is_limp() and gone < 8.0:
		gone += step
		var on := minf(gone, lands)
		body.lead(fly if gone < lands else Vector3.ZERO)
		body.global_position = from + Vector3(fly.x * on, maxf(0.0, fly.y * on - 10.0 * on * on), fly.z * on)
		body._process(step)
		if each.is_valid():
			each.call()
	return gone - lands


## Where every joint of the body is, as it is drawn, and how thick it is there.
func _joints(body: Node3D) -> Array:
	var out := []
	var bones: Skeleton3D = body._pelvis
	for i in Limp.POINTS:
		out.append(bones.global_transform * (bones.get_bone_global_pose(Limp.AT[i][0]) * (Limp.AT[i][1] as Vector3)))
	return out


## How high the higher foot is over the ground there (m), of whoever lies on it with these joints.
func _foot_up(at: Array, ground: Callable) -> float:
	var up := -INF
	for i: int in [Limp.ANKLE_L, Limp.ANKLE_R]:
		var p: Vector3 = at[i] - HERE
		up = maxf(up, p.y - float(ground.call(p)))
	return up


func _middle(body: Node3D) -> Vector3:
	var at := _joints(body)
	return (at[Limp.HIP_L] + at[Limp.HIP_R] + at[Limp.SHOULDER_L] + at[Limp.SHOULDER_R]) * 0.25


## What a joint does that none can ("": nothing).
func _wrong(body: Node3D) -> String:
	var bones: Skeleton3D = body._pelvis
	for i in 2:
		var knee := bones.get_bone_pose_rotation(Body.SHIN_L + i) * Vector3.DOWN
		var elbow := bones.get_bone_pose_rotation(Body.FORE_L + i) * Vector3.DOWN
		if knee.z < -0.02 or absf(knee.x) > 0.05:
			return "knee %s" % knee
		if elbow.z > 0.02 or absf(elbow.x) > 0.05:
			return "elbow %s" % elbow
		var thigh := bones.get_bone_pose_rotation(Body.THIGH_L + i) * Vector3.DOWN
		if asin(clampf(thigh.z, -1.0, 1.0)) > MOST_BACK:
			return "hip back %.2f" % asin(thigh.z)
	var bent := (bones.get_bone_pose_rotation(Body.SPINE) * Vector3.UP).angle_to(Vector3.UP)
	if bent > MOST_BENT:
		return "back %.2f" % bent
	var hips := bones.get_bone_pose_rotation(Body.SPINE)
	var turned := absf((Quaternion(Vector3.UP, hips * Vector3.UP).inverse() * hips).get_euler().y)
	if turned > MOST_TURNED:
		return "shoulders turned %.2f against the hips" % turned
	if bones.get_bone_pose_rotation(Body.HEAD).get_angle() > 1.0:
		return "neck %.2f" % bones.get_bone_pose_rotation(Body.HEAD).get_angle()
	return ""


# --- Falling ------------------------------------------------------------------------------------------

## From all sides and at all speeds.
func _throws() -> void:
	await _flat()
	var wrong: Array[String] = []
	var longest := 0.0
	var lowest := INF
	var highest := 0.0
	var furthest := 0.0
	var feet := 0.0
	var jumps := -INF
	var jumper := ""
	var apart := 0.0
	var poses := {}
	for k in 24:
		var body := _made(k)
		body.rotation.y = k * 0.7
		var speed: float = [4.0, 8.3, 12.0, 16.7][k % 4]
		var last := [_joints(body)]
		var out: Array[String] = []
		var most := [0.0, ""]
		var long := _thrown(body, Vector3(speed, 0, 0), &"struck" if k % 3 else &"off", STEP, func() -> void:
			var now := _joints(body)
			for i in Limp.POINTS:
				var went: float = (now[i] as Vector3).distance_to(last[0][i]) / STEP - speed * 1.1
				if went > most[0]:
					most[0] = went
					most[1] = "%d: %d after %.2f s" % [k, i, body._limp.time if body._limp else -1.0]
			last[0] = now
			var what := _wrong(body)
			if what != "" and out.is_empty():
				out.append("%d: %s" % [k, what]))
		wrong.append_array(out)
		longest = maxf(longest, long)
		if most[0] > jumps:
			jumps = most[0]
			jumper = most[1]
		furthest = maxf(furthest, (_middle(body) - body.global_position).slide(Vector3.UP).length())
		var at := _joints(body)
		feet = maxf(feet, _foot_up(at, func(_p: Vector3) -> float: return 0.0))
		for i in Limp.POINTS:
			lowest = minf(lowest, (at[i] as Vector3).y - HERE.y - Limp.THICK[i] * body._size)
			if i < Limp.TRUNK:
				highest = maxf(highest, (at[i] as Vector3).y - HERE.y)
		var limp_now := Vector3(at[Limp.HAND_L].distance_to(at[Limp.HIP_L]), at[Limp.ANKLE_L].distance_to(at[Limp.ANKLE_R]), at[Limp.HAND_R].distance_to(at[Limp.HEAD]))
		poses[limp_now.snappedf(0.12)] = true
		apart = maxf(apart, absf((at[Limp.KNEE_L] as Vector3).distance_to(at[Limp.HIP_L]) - 0.43 * body._size))
		body.free()
	_t.check(wrong.is_empty(), "thrown from all sides and at all speeds no joint goes where none can (%s)" % [wrong])
	_t.check(longest < Limp.DONE_AFTER + 0.4, "and everybody lies still %.1f s after they came down at the latest" % longest)
	_t.check(lowest > -0.065 and highest < 0.5, "on the ground: nothing is sunk into it (%.3f m) and no trunk or head is up in the air (%.2f m)" % [lowest, highest])
	_t.check(feet < FOOT_LIES, "nor does a shin stand up from it (the highest foot %.2f m over it)" % feet)
	_t.check(furthest < 1.0, "where the throw has them, give or take a part of their length (%.2f m)" % furthest)
	_t.check(apart < 0.02, "no limb is longer for it (%.3f m)" % apart)
	_t.check(jumps < 16.0, "and none jumps: a hand that is flung goes %.1f m/s faster than they were thrown, no more (%s)" % [jumps, jumper])
	_t.check(poses.size() >= 16, "each lies in a way of their own (%d of 24)" % poses.size())


## The same throw is the same fall, and at 30 pictures a second much the same as at 60.
func _same_again() -> void:
	await _flat()
	var ends: Array = []
	for step: float in [STEP, STEP, STEP * 2.0]:
		var body := _made(3)
		_thrown(body, Vector3(9, 0, 0), &"struck", step)
		ends.append(_joints(body))
		body.free()
	var off := [0.0, 0.0]
	for k in 2:
		for i in Limp.POINTS:
			off[k] = maxf(off[k], (ends[0][i] as Vector3).distance_to(ends[k + 1][i]))
	_t.check(off[0] < 0.0001, "the same throw is the same fall (%.5f m)" % off[0])
	_t.check(off[1] < 0.35, "at 30 pictures a second they fall as at 60 (%.2f m at the most)" % off[1])


func _on_a_slope() -> void:
	await _clear()
	var tilt := -deg_to_rad(18.0)
	_box(Vector3(0, -1, 0), Vector3(60, 2, 60), tilt)
	await _t.frames(2)
	var up := Basis(Vector3.BACK, tilt) * Vector3.UP
	var sunk := INF
	var over := 0.0
	for k in 6:
		var body := _made(k)
		body.rotation.y = k * 1.1
		body.fall(Vector3(3.0, 1.5, 0), &"blow")
		_until_still(body, Vector3.ZERO, 0.0)
		var at := _joints(body)
		for i in Limp.POINTS:
			var high := ((at[i] as Vector3) - HERE).dot(up)
			sunk = minf(sunk, high - Limp.THICK[i])
			if i < Limp.TRUNK:
				over = maxf(over, high)
		body.free()
	_t.check(sunk > -0.05 and over < 0.45, "on a slope they lie along it (%.2f m over it at the most, %.3f into it)" % [over, maxf(0.0, -sunk)])


## Off a pavement or a low wall (`EDGE` high): what is over the edge lies lower than what is not.
func _over_a_kerb() -> void:
	await _clear()
	_box(Vector3(-10, -1, 0), Vector3(20, 2, 40))
	_box(Vector3(10, -1.15, 0), Vector3(20, 2, 40))
	await _t.frames(2)
	var across := 0
	var sunk := INF
	var over := 0.0
	var deepest := ""
	var feet := 0.0
	var last := -1
	for k in 8:
		var body := _made(k)
		body.global_position = HERE + Vector3(-0.35 - 0.04 * k, 0, 0)
		body.rotation.y = PI * 0.5 if k % 2 else -PI * 0.5
		body.fall(Vector3(2.0, 0.5, 0), &"blow")
		_until_still(body, Vector3.ZERO, 0.0)
		var at := _joints(body)
		var sides := [0, 0]
		feet = maxf(feet, _foot_up(at, func(p: Vector3) -> float: return 0.0 if p.x < 0.0 else -0.15))
		for i in Limp.POINTS:
			var p: Vector3 = at[i] - HERE
			var here := 0.0 if p.x < 0.0 else -0.15
			sides[0 if p.x < 0.0 else 1] += 1
			if absf(p.x) > 0.08 and p.y - here - Limp.THICK[i] < sunk:
				sunk = p.y - here - Limp.THICK[i]
				deepest = "%d: %d at %.2f" % [k, i, p.x]
			if i < Limp.TRUNK:
				over = maxf(over, p.y - here)
		across += 1 if sides[0] > 0 and sides[1] > 0 else 0
		body.free()
	# (And run into just before it, by something slow.)
	for k in 12:
		var body := _made(k)
		body.global_position = HERE + Vector3(-0.75, 0, 0)
		body.rotation.y = PI * 0.5 if k % 2 else -PI * 0.5
		_thrown(body, Vector3(4.0 + 0.3 * k, 0, 0))
		var up := _foot_up(_joints(body), func(p: Vector3) -> float: return 0.0 if p.x < 0.0 else -0.15)
		if up > feet:
			feet = up
			last = k
		body.free()
	_t.check(across >= 5 and sunk > -0.06 and over < 0.45, "over a kerb they lie on both sides of it, each part on what is under it (%d of 8; %.3f m into it, %s; %.2f over it)" % [across, maxf(0.0, -sunk), deepest, over])
	_t.check(feet < FOOT_LIES, "their feet down too (%.2f m over it at the most, %d)" % [feet, last])


func _down_steps() -> void:
	await _clear()
	_box(Vector3(-9.85, -1, 0), Vector3(20, 2, 20))
	for k in 8:
		var wide := 0.3 if k < 7 else 12.0
		_box(Vector3(0.15 + 0.3 * k + wide * 0.5, -1.0 - 0.17 * (k + 1), 0), Vector3(wide, 2, 20))
	await _t.frames(2)
	var sunk := INF
	var over := 0.0
	var still := 0.0
	for k in 6:
		var body := _made(k)
		body.global_position = HERE + Vector3(-0.2, 0, 0)
		body.rotation.y = k * 1.05
		body.fall(Vector3(3.2, 1.2, 0), &"off")
		still = maxf(still, _until_still(body, Vector3.ZERO, 0.0))
		for at: Vector3 in _joints(body):
			var p := at - HERE
			var under := 0.0
			for j in 8:
				if p.x > 0.15 + 0.3 * j - 0.06:  # (by the riser of a step it is as good as past it)
					under = -0.17 * (j + 1)
			sunk = minf(sunk, p.y - under)
			over = maxf(over, p.y - under)
		body.free()
	_t.check(sunk > -0.03 and over < 0.75 and still < 5.0, "down steps they come to lie on the steps, not in them (%.2f to %.2f m over them, still after %.1f s)" % [sunk, over, still])


func _by_a_wall() -> void:
	await _flat()
	_box(Vector3(1.2 + 0.5, 1.5, 0), Vector3(1.0, 3.0, 20))
	await _t.frames(2)
	var through := -INF
	var at_rest := -INF
	var nearest := ""  # who that is, and with what of them
	var feet := 0.0
	var whose := ""
	var high := 0
	var which := ""
	var longest := 0
	for k in 16:
		var body := _made(k)
		body.rotation.y = k * 0.8
		body.global_position = HERE + Vector3(0.45, 0, 0)
		var fly := Vector3(5.0 + k * 0.5, 1.0, 0)
		body.fall(fly, &"struck" if k % 2 else &"blow", 0.1)
		var most := [-INF, "", 0]
		_until_still(body, fly * Vector3(0, 1, 0), 0.1, STEP, func() -> void:
			var now := _joints(body)
			most[2] += 1 if now.any(func(at: Vector3) -> bool: return at.x - HERE.x - 1.2 > GRAZES) else 0
			for i in Limp.POINTS:
				var x: float = (now[i] as Vector3).x - HERE.x - 1.2
				if x > most[0]:
					most[0] = x
					most[1] = "%d: %d after %.2f s, its own at %.2f" % [k, i, body._limp.time if body._limp else -1.0, body._limp._p[i].x - HERE.x - 1.2 if body._limp else 0.0])
		var lying := _joints(body)
		for i in lying.size():
			if (lying[i] as Vector3).x - HERE.x - 1.2 > at_rest:
				at_rest = (lying[i] as Vector3).x - HERE.x - 1.2
				nearest = "%d: %d" % [k, i]
		var up := _foot_up(_joints(body), func(_p: Vector3) -> float: return 0.0)
		high += 1 if up > FOOT_LIES else 0
		if up > feet:
			feet = up
			var lies := _joints(body)
			whose = "%d: hips, knees and feet at %s" % [k, [Limp.HIP_L, Limp.HIP_R, Limp.KNEE_L, Limp.KNEE_R, Limp.ANKLE_L, Limp.ANKLE_R].map(func(i: int) -> Vector3: return ((lies[i] as Vector3) - HERE).snappedf(0.01))]
		longest = maxi(longest, most[2])
		if most[0] > through:
			through = most[0]
			which = most[1]
		body.free()
	_t.check(at_rest < 0.0 and through < 0.3 and longest <= 6, "nobody lies in the wall they are thrown at (%.3f m, %s), nor is a foot in it on the way for more than a moment (%.3f m, %s; more than %.2f m for %d pictures at the longest)" % [at_rest, nearest, through, which, GRAZES, longest])
	_t.check(feet < FOOT_LIES, "and their feet come down it before they lie still (%.2f m at the most, %d of 16 up; %s)" % [feet, high, whose])


## A car that stands there bears them as it is drawn; it drives off, and they are on the road.
func _on_a_car() -> void:
	await _clear()
	var main: Node = await _t.world()
	var camera := Camera3D.new()
	main.add_child(camera)
	camera.global_position = HERE + Vector3(0, 2, 6)
	camera.make_current()
	_box(Vector3(0, -1, 0), Vector3(60, 2, 60))
	await _t.frames(2)
	var car: Node3D = main.spawn_vehicle("base.hatchback", HERE + Vector3(0, 0.05, 0), 0.0, "test:lain_on")
	await _t.frames(60)
	var stood := car.global_position
	var hull: AABB = car.hull
	var lay := 0
	var inside := 0.0
	var wrong: Array[String] = []
	var low := INF
	var after := 0.0
	for k in 4:
		car.global_position = stood
		await _t.frames(2)
		var body := _made(k)
		body.global_position = stood + Vector3(0.1 * k - 0.15, hull.end.y + 0.05, hull.get_center().z)
		body.rotation.y = k * 1.3
		body.fall(Vector3(0.6, 0.4, 0), &"blow")
		body.set_process(false)
		_until_rests(body)
		var at := _joints(body)
		lay += 1 if _middle(body).y > stood.y + 0.6 else 0
		for i in Limp.TRUNK:
			var top := HitVolumes.vehicle(car, (at[i] as Vector3) + Vector3.UP * 1.5, Vector3.DOWN, 3.0)
			if not top.is_empty():
				inside = maxf(inside, float((top["at"] as Vector3).y) - (at[i] as Vector3).y)
		var what := _wrong(body)
		if what != "":
			wrong.append("%d: %s" % [k, what])
		car.global_position = stood + Vector3(0, 0, 20)
		await _t.frames(2)
		body.global_position.y = HERE.y
		for i in 300:
			if not body.is_limp():
				break
			body._process(STEP)
		at = _joints(body)
		for i in Limp.TRUNK:
			after = maxf(after, (at[i] as Vector3).y - HERE.y)
			low = minf(low, (at[i] as Vector3).y - HERE.y)
		body.free()
	_t.check(lay == 4 and inside < 0.12 and wrong.is_empty(), "on the roof of a car that stands there they lie on it (%d of 4), not in it (%.2f m), joints as they should be (%s)" % [lay, inside, wrong])
	_t.check(after < 0.5 and low > 0.0, "and once it drives off they are on the road (%.2f to %.2f m over it)" % [low, after])
	await _off_a_car_that_goes(car, stood)
	camera.free()
	await _clear()


## Taken off the street while they fall on it, a car is nowhere, though it is not gone yet.
func _off_a_car_that_goes(car: Node3D, stood: Vector3) -> void:
	car.global_position = stood
	await _t.frames(2)
	var hull: AABB = car.hull
	var body := _made()
	body.global_position = stood + Vector3(0, hull.end.y + 0.05, hull.get_center().z)
	body.fall(Vector3(0.6, 0.4, 0), &"blow")
	body.set_process(false)
	for i in 480:
		if not body.is_limp() or body._limp._under == car:
			break
		body._process(STEP)
	var met: bool = body.is_limp() and body._limp._under == car
	var asked: int = _t._script_errors.out_of_the_world
	car.get_parent().remove_child(car)
	body.global_position.y = HERE.y
	for i in 480:
		if not body.is_limp():
			break
		body._process(STEP)
	var high := 0.0
	var at := _joints(body)
	for i in Limp.TRUNK:
		high = maxf(high, (at[i] as Vector3).y - HERE.y)
	asked = _t._script_errors.out_of_the_world - asked
	_t.check(met and high < 0.5 and asked == 0, "nor does one hold them that is off the street and not gone yet (on it: %s, %.2f m over the road, asked %d times where it is)" % [met, high, asked])
	body.free()
	car.free()


## (Whoever lies on a car is kept for as long as they lie there: it may drive off.)
func _until_rests(body: Node3D) -> void:
	for i in 480:
		if not body.is_limp() or body._limp.rests:
			return
		body._process(STEP)


# --- Not all of them ----------------------------------------------------------------------------------

## A crowd run over: those nearest to the camera fall like this, the others as one piece; and lying
## there costs nothing.
func _so_many() -> void:
	await _flat()
	await _t.frames(40)  # (until nobody of a part before this one counts any more)
	for spares: bool in [false, true]:
		var was: bool = Screen.sparing
		Screen.sparing = spares
		var crowd: Array[Node3D] = []
		for k in 10:
			var body := _made(k)
			body.global_position = HERE + Vector3(0, 0, -k * 1.5)
			crowd.append(body)
		var fell := 0
		for k in 10:
			crowd[9 - k].fall(Vector3(5, 2, 0), &"struck", 0.2)
			crowd[9 - k].set_pose("thrown")
		for body in crowd:
			body._process(STEP)
			fell += 1 if body.is_limp() else 0
		var near := range(3 if not spares else 2).all(func(k: int) -> bool: return crowd[k].is_limp())
		var most := Limp.MANY_SPARING if spares else Limp.MANY
		_t.check(fell == most and near, "of ten run over at once the %d nearest are worked out, no more (%d)" % [most, fell])
		for i in 420:
			for body in crowd:
				if body.is_processing():
					body._process(STEP)
		_t.check(crowd.all(func(body: Node3D) -> bool: return not body.is_processing() and not body.is_limp()), "and nobody who lies there costs anything")
		for body in crowd:
			body.free()
		Screen.sparing = was


# --- Up again -----------------------------------------------------------------------------------------

func _gets_up() -> void:
	await _flat()
	var ways := {}
	var jump := 0.0
	var which := ""
	var upright := true
	var low := INF
	var off := 0.0
	for k in 10:
		var body := _made(k)
		body.rotation.y = k * 0.63
		_thrown(body, Vector3(6.0 + k % 3, 0, 0))
		var lay := _middle(body)
		body.rise(1.1)
		ways[body.pose] = true
		var last := _joints(body)
		for i in 66:
			body._process(STEP)
			var now := _joints(body)
			for j in Limp.POINTS:
				var went := (now[j] as Vector3).distance_to(last[j])
				var high := (now[j] as Vector3).y - HERE.y
				if went > jump:
					which += " %d.%d.%d:%.2f" % [k, i, j, went]
				if high < minf(low, -0.05):
					which += " %d.%d.%d:%.2f" % [k, i, j, high]
				jump = maxf(jump, went)
				low = minf(low, high)
			last = now
		body.set_pose("stand")
		for i in 30:
			body.animate(0.0, STEP)
			body._process(STEP)
		var at := _joints(body)
		upright = upright and at[Limp.HEAD].y - HERE.y > 1.45 * body._size and absf(at[Limp.ANKLE_L].y - at[Limp.ANKLE_R].y) < 0.03 and body._pelvis.rotation.is_equal_approx(Vector3.ZERO)
		off = maxf(off, (_middle(body) - lay).slide(Vector3.UP).length())
		body.free()
	_t.check(ways.size() == 2, "they get up off the back and off the front (%s)" % [ways.keys()])
	_t.check(jump < 0.16 and low > -0.12, "with no jump out of how they lay (%.2f m in a picture at the most), nor through the ground (%.2f m; body, picture and joint: %s)" % [jump, low, which.right(200)])
	_t.check(upright and off < 1.0, "and stand upright where they lay (%.2f m from it)" % off)


# --- Blows that do not fell ------------------------------------------------------------------------------

## The shoulder that is hit goes with the blow, and comes back; come down hard, the knees give with the
## feet where they were.
func _keep_their_feet() -> void:
	var body := _made(1)
	for i in 40:
		body.animate(0.0, STEP)
	var stood := _joints(body)
	body.jolt(Vector3(0, 0, 1), 1.0, 1.0)  # (they face the other way)
	var most := 0.0
	var other := 0.0
	var foot := 0.0
	for i in 60:
		body._process(STEP)
		var now := _joints(body)
		most = maxf(most, now[Limp.SHOULDER_R].z - stood[Limp.SHOULDER_R].z)
		other = maxf(other, now[Limp.SHOULDER_L].z - stood[Limp.SHOULDER_L].z)
		foot = maxf(foot, now[Limp.ANKLE_L].distance_to(stood[Limp.ANKLE_L]))
	var back := 0.0
	var after := _joints(body)
	for i in Limp.POINTS:
		back = maxf(back, after[i].distance_to(stood[i]))
	_t.check(most > 0.12 and most > other + 0.05 and foot < 0.01 and back < 0.005 and not body.is_processing(), "hit, the shoulder on that side is thrown back (%.2f m, the other %.2f) and comes back, the feet where they were" % [most, other])
	body.buckle(1.0)
	var low := INF
	foot = 0.0
	for i in 60:
		body._process(STEP)
		var now := _joints(body)
		low = minf(low, now[Limp.HIP_L].y - stood[Limp.HIP_L].y)
		foot = maxf(foot, now[Limp.ANKLE_L].distance_to(stood[Limp.ANKLE_L]))
	after = _joints(body)
	back = after[Limp.HEAD].distance_to(stood[Limp.HEAD])
	_t.check(low < -0.2 and foot < 0.05 and back < 0.005, "come down hard the knees give, %.2f m, over the feet (%.2f m)" % [-low, foot])
	body.free()


# --- What it takes ------------------------------------------------------------------------------------

## (Told, not held against anything: CI's machines differ. How it goes in a browser is Pace's.)
func _costs() -> void:
	await _flat()
	var took := 0
	var pictures := 0
	for k in 12:
		var body := _made(k)
		body.fall(Vector3(8, 2.4, 0), &"struck", 0.24)
		while body.is_limp() and pictures < 12 * 400:
			var from := Time.get_ticks_usec()
			body._process(STEP)
			took += Time.get_ticks_usec() - from
			pictures += 1
		body.free()
	print("FALLS_COST %.0f us a body and picture of 1/60 s, %d pictures of 12 falls" % [float(took) / pictures, pictures])
	_t.check(pictures > 12 * 30, "twelve falls take %.1f s of play each" % (pictures / 12.0 / 60.0))
