extends RefCounted
## core/limp_animal.gd: an animal that is shot, run into or put to sleep falls as its body does and
## lies as a slack one lies, a bird out of the air too; one that lives gets its legs under it again.
## Judged by the bones as they are drawn, on ground of our own.

const Animal := preload("res://core/animal.gd")
const AnimalBody := preload("res://core/animal_body.gd")
const Humanoid := preload("res://core/humanoid.gd")
const Limp := preload("res://core/limp_animal.gd")
const Screen := preload("res://core/screen.gd")
const STEP := 1.0 / 60.0
const HERE := Vector3(0, 300, 0)
const EDGE := 0.15
## So many of each kind, each let go differently.
const EACH := 4
## No drawn joint is deeper in the ground than this (m, and of its height).
const SUNK := 0.05
const SUNK_SHARE := 0.05


## The country, as far as an animal asks after it.
class Land extends Node:
	var world: Node = null
	var may_think := false
	var noises: Array = []
	var hunters: Array = []
	var died_of: Array = []
	var height := func(_x: float, _z: float) -> float: return HERE.y

	func ground(x: float, z: float) -> float:
		return height.call(x, z)

	func stands_at(_one: Node3D, x: float, z: float) -> float:
		return height.call(x, z)

	func died(one: Node3D, _by: Node3D) -> void:
		died_of.append(one)

	func may_call(_path: String, _at: Vector3) -> bool:
		return false

	func openness(_at: Vector3, _from: float, _swims: bool) -> float:
		return 0.0

	func clear(_from: Vector3, _way: Vector3, _far: float) -> bool:
		return true

	func landing_for(_one: Node3D, to: Vector3) -> Vector3:
		return Vector3(to.x, HERE.y, to.z)


## A world that is all sea, `top` high.
class Sea extends Node3D:
	var top := HERE.y

	func depth(at: Vector3) -> float:
		return top - at.y


class Wet extends Node:
	var water: Node3D


var _t: Node
var _land: Land
var _was: Node
var _built: Array[Node3D] = []


func run(t: Node) -> void:
	_t = t
	var camera := Camera3D.new()
	t.add_child(camera)
	camera.global_position = HERE + Vector3(0, 2, 6)
	camera.make_current()
	AnimalBody.at_once = true
	_was = Animal.land
	_land = Land.new()
	t.add_child(_land)
	Animal.land = _land
	await _all_kinds()
	await _out_of_the_air()
	await _on_a_slope()
	await _over_a_kerb()
	await _no_acrobats()
	await _slackens()
	await _so_many()
	await _in_the_water()
	await _gets_up()
	await _asleep()
	await _far_off()
	await _costs()
	await _clear()
	Animal.land = _was if is_instance_valid(_was) else null
	_land.free()
	camera.free()
	AnimalBody.at_once = false


# --- What there is ---------------------------------------------------------------------------------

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


func _clear() -> void:
	for one in _built:
		one.free()
	_built.clear()
	await _t.frames(2)


func _flat() -> void:
	await _clear()
	_box(Vector3(0, -1, 0), Vector3(80, 2, 80))
	await _t.frames(2)


## One of a kind standing here, the `k`-th of them.
func _one(id: String, k: int, at := HERE) -> Animal:
	var one := Animal.new()
	one.be(Content.kinds("animals")[id], k, k % 2 == 0)
	one._dice.seed = hash(id) + k * 977
	_t.add_child(one)
	one.put(at)
	one._heading = k * 1.7
	one.rotation.y = one._heading
	for i in 24:
		one.body.act(&"stand", 0.0, STEP, false)
	return one


## Goes on until it lies still (s; 9: it never does). `each`: asked after every picture.
func _until_still(one: Animal, step := STEP, each := Callable()) -> float:
	var gone := 0.0
	while gone < 9.0 and (one.body.falls() or one.state != &"down"):
		one.step(step, true)
		gone += step
		if each.is_valid():
			each.call()
	return gone


func _shoot(one: Animal) -> void:
	one.struck_by_shot(&"torso", 9999.0, null, one.global_position)


## Every joint of the legs, the head, the mouth and the end of the tail as they are drawn.
func _joints(one: Animal) -> PackedVector3Array:
	var shape := one.body.shape
	var out := PackedVector3Array()
	for leg in shape.legs:
		for k in 3:
			out.append(one.body.place(leg["bones"][k], leg["points"][k]))
		out.append(one.body.place(leg["bones"][2], leg["points"][3]))
	out.append(one.body.place(0, shape.at[0]))
	out.append(one.body.place(shape.bone(&"head"), shape.at[shape.bone(&"head")]))
	out.append(one.body.place(shape.bone(&"head"), shape.mouth))
	if not shape.tail.is_empty():
		out.append(one.body.place(shape.tail[-1], shape.at[shape.tail[-1]]))
	return out


## How far on its side it lies: 1 all the way, 0 on its feet or its back.
func _on_side(one: Animal) -> float:
	return absf((one.body.global_basis.orthonormalized() * one.body.get_bone_global_pose(0).basis.orthonormalized()).x.y)


## What a leg does that none can ("": nothing), by the plan the body fell as.
func _wrong(one: Animal) -> String:
	var plan := Limp.plan_of(one.body.shape, one.def, one.male, false)
	for leg in plan.legs:
		var above := 0.0
		for k in 3:
			var b: int = leg["bones"][k]
			var from: Vector3 = one.body.place(b, one.body.shape.at[b])
			var to: Vector3 = one.body.place(leg["bones"][k + 1], one.body.shape.at[leg["bones"][k + 1]]) if k < 2 else one.body.place(b, one.body.shape.at[b] + (leg["rests"][2] as Vector3))
			var way := (one.body.global_basis.orthonormalized() * one.body.get_bone_global_pose(0).basis.orthonormalized()).transposed() * (to - from)
			var angle := atan2(way.z, -way.y)
			var may: Vector2 = leg["limits"][k]
			if k > 0 and way.slide(Vector3.RIGHT).length() > way.length() * 0.6:
				var bent := wrapf(angle - above, -PI, PI)
				# (A knee of a front leg folds until the shin is by the upper leg, on whoever lies on it.)
				var least := minf(may.x - 0.45, -2.75) if k == 1 and leg["front"] else may.x - 0.45
				if bent < least or bent > may.y + 0.45:
					return "%s joint %d bent %.2f (%.2f to %.2f)" % ["front" if leg["front"] else "hind", k, bent, may.x, may.y]
			above = angle
	return ""


# --- Falling ---------------------------------------------------------------------------------------

func _all_kinds() -> void:
	await _flat()
	var never: Array[String] = []
	var sunk: Array[String] = []
	var stands: Array[String] = []
	var wrong: Array[String] = []
	var apart: Array[String] = []
	var longest := 0.0
	var on_side := 0
	var with_legs := 0
	var deepest := 0.0
	var whose := ""
	var ways := {}
	for id: String in Content.kinds("animals"):
		for k in EACH:
			var one := _one(id, k)
			var high := one.body.shape.height * one.size
			if k % 2 == 0:
				_shoot(one)
			else:
				one.health = 0.1
				one.struck(Vector3(9.0, 0.0, 2.0 * k - 4.0), null)
			var fell: bool = one.body.falls()
			var took := _until_still(one)
			for i in 0 if fell else 60:  # (one that only goes slack)
				one.step(STEP, true)
			longest = maxf(longest, took)
			if one.state != &"down" or one.body.falls():
				never.append("%s %d" % [id, k])
			for at in _joints(one):
				if at.y - HERE.y < -SUNK - SUNK_SHARE * high:
					sunk.append("%s %d by %.2f" % [id, k, HERE.y - at.y])
					break
			if not fell:
				one.free()
				continue
			var plan := Limp.plan_of(one.body.shape, one.def, one.male, false)
			var drawn := _joints(one)
			for i in plan.legs.size() * 4:
				if i % 4 > 0 and HERE.y - drawn[i].y > deepest:
					deepest = HERE.y - drawn[i].y
					whose = "%s %d, joint %d" % [id, k, i]
			if not plan.legs.is_empty():
				with_legs += 1
				on_side += 1 if _on_side(one) > 0.6 else 0
				var what := _wrong(one)
				if what != "":
					wrong.append("%s %d: %s" % [id, k, what])
				var hip := one.body.place(0, one.body.shape.at[0]).y - HERE.y
				if hip > one.body.shape.at[0].y * one.size * 0.62:
					stands.append("%s %d, %.2f of %.2f" % [id, k, hip, one.body.shape.at[0].y * one.size])
				ways["%s %s" % [id, (one.body.get_bone_pose_rotation(plan.legs[0]["bones"][0]).get_euler() * 6.0).round()]] = true
			if (one.body.place(0, one.body.shape.at[0]) - one.global_position).slide(Vector3.UP).length() > one.body.shape.length * one.size * 0.6:
				apart.append("%s %d" % [id, k])
			one.free()
	_t.check(never.is_empty(), "whatever is shot or run over is down and lies still, %.1f s later at the latest %s" % [longest, never])
	_t.check(sunk.is_empty(), "with no leg, head or tail in the ground %s" % [sunk])
	_t.check(deepest < 0.01, "and every leg on it to its hoof, not through it (%.3f m: %s)" % [deepest, whose])
	_t.check(stands.is_empty(), "nor held up over it by anything %s" % [stands])
	_t.check(on_side >= with_legs * 3 / 4 and with_legs > 20, "those that stand on legs mostly come to lie on a side (%d of %d)" % [on_side, with_legs])
	_t.check(wrong.size() <= 1, "no leg bends the way none can %s" % [wrong])
	_t.check(ways.size() >= with_legs * 3 / 4, "and no two of a kind lie the same (%d of %d)" % [ways.size(), with_legs])
	_t.check(apart.is_empty(), "the animal is where its body is, for whoever goes up to it %s" % [apart])


## Shot on the wing: it drops as things do, turning over, and lies on the ground.
func _out_of_the_air() -> void:
	await _flat()
	var wrong: Array[String] = []
	var said: Array[String] = []
	for id: String in ["bayport.gull", "bayport.pelican", "base.duck", "base.pigeon"]:
		var one := _one(id, 1, HERE + Vector3(0, 12, 0))
		one.state = &"fly"
		one.velocity = Vector3(0, 0, -8)
		for i in 30:
			one.body.act(&"fly", 0.0, STEP, false)
		var wings: Vector3 = one.body.get_bone_pose_scale(one.body.shape.wings[0]["bones"][0])
		_shoot(one)
		var at_once := one.body.place(0, one.body.shape.at[0]).y - HERE.y
		var halfway := [0.0, 0.0, 0.0]
		var gone := [0.0]
		var up_was := [one.body.get_bone_global_pose(0).basis.y]
		var took := _until_still(one, STEP, func() -> void:
			gone[0] += STEP
			var high := one.body.place(0, one.body.shape.at[0]).y - HERE.y
			if high > 1.0:
				halfway[0] = gone[0]
			var up: Vector3 = one.body.get_bone_global_pose(0).basis.y
			halfway[1] += up.angle_to(up_was[0]) if high > 1.0 else 0.0
			up_was[0] = up)
		var lies := one.body.place(0, one.body.shape.at[0]).y - HERE.y
		said.append("%s %.1f s, turned %.1f" % [id, halfway[0], halfway[1]])
		if at_once < 9.0 or halfway[0] < 0.6 or halfway[0] > 2.2 or halfway[1] < 1.0 or lies > 0.4 or lies < -0.02 or took > 6.0 or wings.x < 0.5 or one.global_position.z > -3.0:
			wrong.append("%s: %.1f m up when hit, %.1f s in the air, turned %.1f, lies %.2f m up after %.1f s, %.1f m on" % [id, at_once, halfway[0], halfway[1], lies, took, -one.global_position.z])
		for at in _joints(one):
			if at.y - HERE.y < -SUNK - 0.03:
				wrong.append("%s in the ground by %.2f" % [id, HERE.y - at.y])
				break
		for wing: Dictionary in Limp.plan_of(one.body.shape, one.def, one.male, true).wings:
			var bones: Array = wing["bones"]
			for at: Vector3 in [one.body.place(bones[1], one.body.shape.at[bones[1]]), one.body.place(bones[1], one.body.shape.at[bones[0]] + (wing["rest"] as Vector3))]:
				if at.y < HERE.y:
					wrong.append("%s with a wing in the ground by %.3f" % [id, HERE.y - at.y])
			var out: Vector3 = one.body.place(bones[1], one.body.shape.at[bones[1]]) - one.body.place(bones[0], one.body.shape.at[bones[0]])
			if out.normalized().y > 0.6:
				wrong.append("%s with a wing standing up (%.2f)" % [id, out.normalized().y])
		one.free()
	_t.check(wrong.is_empty(), "a bird shot on the wing goes over and drops, on the way it was going, and lies there (%s) %s" % [said, wrong])


func _on_a_slope() -> void:
	await _clear()
	var tilt := -deg_to_rad(18.0)
	_box(Vector3(0, -1, 0), Vector3(80, 2, 80), tilt)
	_land.height = func(x: float, _z: float) -> float: return HERE.y + x * tan(tilt)
	await _t.frames(2)
	var up := Basis(Vector3.BACK, tilt) * Vector3.UP
	var sunk := INF
	var over := 0.0
	for k in 8:
		var one := _one(["base.deer", "base.cow", "base.fox", "base.boar"][k % 4], k)
		_shoot(one)
		_until_still(one)
		for at in _joints(one):
			sunk = minf(sunk, (at - HERE).dot(up) / one.size)
		over = maxf(over, (one.body.place(0, one.body.shape.at[0]) - HERE).dot(up) / (one.body.shape.at[0].y * one.size))
		one.free()
	_land.height = func(_x: float, _z: float) -> float: return HERE.y
	_t.check(sunk > -0.12 and over < 0.62, "on a slope they lie along it (%.2f of how high they stood, %.3f m into it)" % [over, maxf(0.0, -sunk)])


## Half on the pavement and half on the road.
func _over_a_kerb() -> void:
	await _clear()
	_box(Vector3(-20, -1, 0), Vector3(40, 2, 80))
	_box(Vector3(20, -1.0 - EDGE, 0), Vector3(40, 2, 80))
	await _t.frames(2)
	var sunk := INF
	var both := 0
	var over := 0.0
	var which := ""
	for k in 8:
		var one := _one(["base.dog", "base.deer", "bayport.cougar", "base.boar"][k % 4], k, HERE + Vector3(0.12, 0, 0))
		_shoot(one)
		_until_still(one)
		var sides := [0, 0]
		var joints := _joints(one)
		for i in joints.size():
			var p := joints[i] - HERE
			sides[0 if p.x < 0.0 else 1] += 1
			if absf(p.x) > 0.1:
				var up := p.y + (0.0 if p.x < 0.0 else EDGE)
				if up < sunk:
					sunk = up
					which = "%s, joint %d of %d" % [one.kind, i, joints.size()]
		over = maxf(over, (one.body.place(0, one.body.shape.at[0]) - HERE).y / (one.body.shape.at[0].y * one.size))
		both += 1 if sides[0] > 0 and sides[1] > 0 else 0
		one.free()
	_t.check(both >= 5 and sunk > -0.09 and over < 0.66, "over a kerb each part of them lies on what is under it (%d of 8 on both sides, %.3f m into it: %s, %.2f of how high they stood)" % [both, maxf(0.0, -sunk), which, over])


## Shot where it stands, it goes over onto a side and stays there: not over its back, legs in the air.
func _no_acrobats() -> void:
	await _flat()
	var over: Array[String] = []
	var all := 0
	for id: String in ["base.dog", "base.deer", "bayport.cougar", "base.horse", "base.fox"]:
		for k in 6:
			for body: RefCounted in Limp._all:
				body.gives_way = true
			var one := _one(id, k)
			_shoot(one)
			var most := [1.0]
			_until_still(one, STEP, func() -> void:
				most[0] = minf(most[0], (one.body.global_basis.orthonormalized() * one.body.get_bone_global_pose(0).basis.orthonormalized()).y.y))
			all += 1
			if most[0] < -0.75:
				over.append("%s %d %.2f" % [id, k, most[0]])
			one.free()
	_t.check(over.size() <= all / 10, "shot where it stands an animal goes onto its side, not over its back (%d of %d do) %s" % [over.size(), all, over])


## A snake lets go where it lies: none of it goes into the ground or up from it on the way.
func _slackens() -> void:
	await _flat()
	var one := _one("base.snake", 2)
	for i in 40:
		one.body.act(&"slither", 1.0, STEP, true)
	_shoot(one)
	var shape := one.body.shape
	var low := INF
	var high := -INF
	var long := INF
	for i in 80:
		one.step(STEP, true)
		for b in shape.spine:
			var y := one.body.place(b, shape.at[b]).y - HERE.y
			low = minf(low, y)
			high = maxf(high, y)
		long = minf(long, one.body.mouth().distance_to(one.body.place(0, shape.at[0])))
	_t.check(low > 0.0 and high < shape.girth * one.size * 3.0 and long > shape.length * one.size * 0.35, "a snake goes slack along the ground, all of it (%.3f to %.3f m up, at least %.2f m from end to end)" % [low, high, long])
	one.free()


# --- How many, and for how long --------------------------------------------------------------------

## Some fall at once and no more; people come before them; and it is over when they lie still.
func _so_many() -> void:
	await _flat()
	for body: RefCounted in Limp._all:
		body.gives_way = true
	var herd: Array[Animal] = []
	for k in 7:
		herd.append(_one("base.deer", k, HERE + Vector3(k * 2.5 - 8.0, 0, -4)))
	for one in herd:
		_shoot(one)
	for one in herd:
		one.step(STEP, true)  # (one that has to go for a nearer one does so in its next step)
	var falling := herd.filter(func(one: Animal) -> bool: return one.body.falls()).size()
	var people: Array[Node3D] = []
	for k in Limp.MANY:
		var body: Node3D = Humanoid.new()
		body.configure("red", "denim", "skin", false)
		_t.add_child(body)
		body.global_position = HERE + Vector3(k * 1.5 - 3.0, 0, 1)
		body.animate(0.0, STEP)
		people.append(body)
	var fell := people.filter(func(body: Node3D) -> bool: return body.fall(Vector3(1, 0.4, 0), &"shot")).size()
	for i in 420:
		for one in herd:
			one.step(STEP, true)
	var lie := herd.filter(func(one: Animal) -> bool: return one.state == &"down" and one.body.limp == null and one.body.place(0, one.body.shape.at[0]).y - HERE.y < 0.6).size()
	_t.check(falling == Limp.BEASTS and fell == Limp.MANY, "%d of a herd fall at once, and people come before them (%d of %d)" % [falling, fell, Limp.MANY])
	_t.check(lie == 7, "all of them are down in the end, and nothing is left to be worked out (%d of 7)" % lie)
	for one in herd:
		one.free()
	for body in people:
		body.free()


## In the water it floats, lower than it swims, and lies still there. So does somebody.
func _in_the_water() -> void:
	await _clear()
	for body: RefCounted in Limp._all:
		body.gives_way = true
	var there := _t.get_tree().get_first_node_in_group(&"world_root")
	if there:
		there.remove_from_group(&"world_root")
	var wet := Wet.new()
	var sea := Sea.new()
	wet.water = sea
	wet.add_child(sea)
	_t.add_child(wet)
	wet.add_to_group(&"world_root")
	_land.height = func(_x: float, _z: float) -> float: return HERE.y - 6.0
	var wrong: Array[String] = []
	for id: String in ["base.deer", "bayport.alligator", "base.duck", "bayport.pelican"]:
		var one := _one(id, 2, HERE + Vector3(0, -0.4 if id != "base.duck" else 0.0, 0))
		_shoot(one)
		var took := _until_still(one)
		var high := one.body.place(0, one.body.shape.at[0]).y - HERE.y
		if took > 6.0 or high > 0.35 or high < -0.7:
			wrong.append("%s %.2f m after %.1f s" % [id, high, took])
		one.free()
	var body: Node3D = Humanoid.new()
	body.configure("red", "denim", "skin", false)
	_t.add_child(body)
	body.global_position = HERE + Vector3(0, -0.9, 0)
	body.animate(0.0, STEP)
	body.fall(Vector3(0.5, 0, 0), &"shot", 0.0, true)
	var gone := 0.0
	while body.is_limp() and gone < 9.0:
		body.lead(Vector3.ZERO)
		body._process(STEP)
		gone += STEP
	var hips: float = body._pelvis.global_position.y - HERE.y
	if gone > 6.0 or hips > 0.2 or hips < -0.7:
		wrong.append("somebody %.2f m after %.1f s" % [hips, gone])
	body.free()
	wet.free()
	_land.height = func(_x: float, _z: float) -> float: return HERE.y
	if there:
		there.add_to_group(&"world_root")
	_t.check(wrong.is_empty(), "in deep water animals and people float, and lie still there %s" % [wrong])


## Bowled over and alive: its legs under it, and off.
func _gets_up() -> void:
	await _flat()
	for body: RefCounted in Limp._all:
		body.gives_way = true
	var one := _one("base.dog", 1)
	one.health = 500.0
	one.struck(Vector3(8, 0, 0), null)
	var fell: bool = one.body.falls()
	var lowest := INF
	var stood := 0.0
	var highest_step := 0.0
	var last := one.body.place(0, one.body.shape.at[0]).y
	for i in 240:
		one.step(STEP, true)
		var hip := one.body.place(0, one.body.shape.at[0]).y
		if one.state != &"thrown" or one._rising > 0.0:
			highest_step = maxf(highest_step, absf(hip - last))
		last = hip
		lowest = minf(lowest, (hip - HERE.y) / (one.body.shape.at[0].y * one.size))
		if one.state == &"flee" and stood == 0.0:
			stood = i * STEP
	var up := _on_side(one)
	_t.check(fell and lowest < 0.62 and stood > 0.8 and stood < 3.5 and up < 0.3, "one that lives goes down with it, gets up and is off (%.2f of its height, %.1f s, %s)" % [lowest, stood, one.state])
	_t.check(highest_step < 0.05, "and does not jump on its way up (%.3f m in a picture)" % highest_step)
	one.free()


func _asleep() -> void:
	await _flat()
	for body: RefCounted in Limp._all:
		body.gives_way = true
	var one := _one("bayport.cougar", 3)
	one.put_to_sleep()
	var fell: bool = one.body.falls()
	_until_still(one)
	var lies := one.body.place(0, one.body.shape.at[0]) - one.global_position
	# Picked up, on a stretcher: the body goes along as it lies.
	one.global_position += Vector3(3, 0.6, 1)
	one.step(STEP, true)
	var carried := one.body.place(0, one.body.shape.at[0]) - one.global_position
	one.global_position -= Vector3(3, 0.6, 1)
	one.lie_down()
	_t.check(fell and one.alive() == false and one.asleep and lies.y < 0.5, "a dart puts it down, asleep (%.2f m up)" % lies.y)
	_t.check(carried.distance_to(lies) < 0.01, "and it can be carried as it lies")
	one.free()


func _far_off() -> void:
	await _flat()
	for body: RefCounted in Limp._all:
		body.gives_way = true
	var camera := _t.get_viewport().get_camera_3d()
	var stood := camera.global_position
	camera.global_position = HERE + Vector3(0, 3, 90)
	var one := _one("base.deer", 1)
	_shoot(one)
	var plain: bool = one.body.falls()
	one.free()
	camera.fov = 14.0
	one = _one("base.deer", 1)
	_shoot(one)
	var close: bool = one.body.falls()
	one.free()
	camera.fov = 75.0
	camera.global_position = stood
	camera.global_position = HERE + Vector3(0, 3, 90)
	_land.died_of.clear()
	var gull := _one("bayport.gull", 1, HERE + Vector3(0, 12, 0))
	gull.state = &"fly"
	gull.velocity = Vector3(0, 0, -6)
	_shoot(gull)
	for i in 30:
		gull.step(STEP, true)
	var falling := gull.position.y - HERE.y
	for i in 120:
		gull.step(STEP, true)
	_t.check(falling > 4.0 and falling < 11.5 and gull.state == &"down" and absf(gull.position.y - HERE.y) < 0.05 and _land.died_of == [gull], "a bird shot far off drops out of the air as well (%.1f m up after half a second, then %s)" % [falling, gull.state])
	gull.free()
	camera.global_position = stood
	_t.check(not plain and close, "far off it goes down in one piece, and through a rifle's glass as it is")


func _costs() -> void:
	await _flat()
	var said: Array[String] = []
	for id: String in ["base.deer", "bayport.alligator", "bayport.gull"]:
		for body: RefCounted in Limp._all:
			body.gives_way = true
		var one := _one(id, 1)
		_shoot(one)
		var steps := 0
		var took := 0
		while one.body.falls() and steps < 600:
			var from := Time.get_ticks_usec()
			one.step(STEP, true)
			took += Time.get_ticks_usec() - from
			steps += 1
		said.append("%s %.0f" % [id, float(took) / maxi(steps, 1)])
		one.free()
	print("FALLS_WILD_COST us per animal and step: %s" % ", ".join(said))
