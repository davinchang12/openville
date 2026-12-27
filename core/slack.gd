extends RefCounted
## What a body has in common that nobody holds up any more, whoever it was: points, each with the
## weight of what hangs on it, that fall in steps of STEP, stay on what is under them (a road and
## its kerb, a slope, steps, a wall, a bench, a car that stands there, water), slide no further
## than the ground lets them, and lie still in the end. It knows no arm, leg or wing: which points
## there are, what keeps them together and how the bones follow is said by core/limp.gd (people) and
## core/limp_animal.gd (animals), each in a `_step` of its own.
##
## So many fall at once, animals and people together, and people come first (`room_for`).

const Trunks := preload("res://core/trunks.gd")
const HitVolumes := preload("res://core/hit_volumes.gd")
const Screen := preload("res://core/screen.gd")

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
## Slower than this at every point (m/s) for so long (s), it lies still. Or: once the trunk is slower
## than the first of these and the limbs than the second, and it lies as such a body does, for LULL,
## all of it is held back more and more over EBBS, until it does. Or so long after it came down,
## whatever it was at.
const STILL := 0.09
const STILL_FOR := 0.2
const CALM := Vector2(0.5, 2.0)
const LULL := 0.15
const EBBS := 0.5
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
## Of those, so many animals.
const BEASTS := 3
const BEASTS_SPARING := 1

static var _all: Array = []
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
var _yours := false
var _beast := false
var _from_eye := 0.0
var _seen_in := 0  # picture
var _over := 0.0  # s of the next step gone by
## The points: where they are, where they were a step ago, and as `_p` was before the last step.
var _p := PackedVector3Array()
var _q := PackedVector3Array()
var _was := PackedVector3Array()
## How heavy (kg, or in any other measure) and how thick (m) it is there, how hard it holds on to the
## ground, and how far it was pressed into it in this step.
var _kilos: Array[float] = []
var _thick := PackedFloat32Array()
var _grips: Array[float] = []
var _pressed := PackedFloat32Array()
## The first so many are the trunk (and, of people, the head): what lands is one of these. And the
## point one asks for to know where the whole of it is.
var _trunk := 0
var _heart := 0
## The sticks between points: from which to which, how much of what is off each of the two moves, and
## how long they are.
var _ends := PackedInt32Array()
var _shares := PackedFloat32Array()
var _long := PackedFloat32Array()
var _quiet := 0.0
var _calm := 0.0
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
## Where whoever this was is now, on the ground.
var _at := Vector3.ZERO


## Is there room for one more, there? You always have it; of all others the nearest to the camera, and
## people before animals.
static func room_for(at: Vector3, eye: Vector3, yours: bool) -> bool:
	_forget_the_still()
	if yours:
		return true
	var gap := at.distance_to(eye)
	if gap > (NEAR_SPARING if Screen.sparing else NEAR):
		return false
	var others := _all.filter(func(one: RefCounted) -> bool: return not one._yours)
	if others.size() < (MANY_SPARING if Screen.sparing else MANY):
		return true
	var beasts := others.filter(func(one: RefCounted) -> bool: return one._beast)
	return _nearer_than(others if beasts.is_empty() else beasts, gap if beasts.is_empty() else -INF)


## The same for an animal, `gap` from the camera (m, as large as it is seen). It never takes the place
## of somebody.
static func room_for_a_beast(gap: float) -> bool:
	_forget_the_still()
	if gap > (NEAR_SPARING if Screen.sparing else NEAR):
		return false
	var others := _all.filter(func(one: RefCounted) -> bool: return not one._yours)
	var beasts := others.filter(func(one: RefCounted) -> bool: return one._beast)
	if others.size() < (MANY_SPARING if Screen.sparing else MANY) and beasts.size() < (BEASTS_SPARING if Screen.sparing else BEASTS):
		return true
	return not beasts.is_empty() and _nearer_than(beasts, gap)


static func _forget_the_still() -> void:
	var now := Engine.get_process_frames()
	_all = _all.filter(func(one: RefCounted) -> bool: return not one.rests and not one.gives_way and now - one._seen_in < 30)


## Is that nearer than the furthest of these? Then that one gives way.
static func _nearer_than(others: Array, gap: float) -> bool:
	var furthest: RefCounted = others[0]
	for one: RefCounted in others:
		if one._from_eye > furthest._from_eye:
			furthest = one
	if furthest._from_eye < gap + 1.0:
		return false
	furthest.gives_way = true
	return true


## The points are where they are and as heavy and thick as they are: it is let go.
func _let_go(space: PhysicsDirectSpaceState3D, eye: Vector3) -> void:
	_space = space
	_seen_in = Engine.get_process_frames()
	_was = _p.duplicate()
	_clear = _p.duplicate()
	var points := _p.size()
	_up.resize(points)
	_wall.resize(points)
	_level.resize(points)
	_wall_at.resize(points)
	_walled.resize(points)
	_pressed.resize(points)
	_from_eye = _p[_heart].distance_to(eye)
	_all.append(self)
	_look_round()
	for i in points:
		_up[i] = Vector3.UP
		_level[i] = NOWHERE
		_feel(i)


## A stick (or any two points that mind each other): what each of its ends moves of what is off.
static func _link(a: int, b: int, kilos: Variant, ends: PackedInt32Array, shares: PackedFloat32Array) -> void:
	ends.append(a)
	ends.append(b)
	var both := 1.0 / float(kilos[a]) + 1.0 / float(kilos[b])
	shares.append(1.0 / float(kilos[a]) / both)
	shares.append(1.0 / float(kilos[b]) / both)


## On by so much time (s). `at`: where whoever is thrown is now, `going`: how fast they go.
func go_on(delta: float, at: Vector3, going: Vector3, eye: Vector3) -> void:
	_seen_in = Engine.get_process_frames()
	_from_eye = _p[_heart].distance_to(eye)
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


## Where the whole of it is.
func _middle(p: PackedVector3Array) -> Vector3:
	return p[_heart]


## Seen from two joints beside each other and one over them: to the right, up and backwards.
static func _frame(left: Vector3, right: Vector3, over: Vector3) -> Basis:
	var x := (right - left).normalized()
	var y := over - (left + right) * 0.5
	y = (y - x * y.dot(x)).normalized()
	return Basis(x, y, x.cross(y))


# --- A step ---------------------------------------------------------------------------------

## Everything on by STEP. (`going`: how fast whoever this was goes.)
func _step(_going: Vector3) -> void:
	pass


## In the water: it slows down, and what is under is borne up. (All of a body floats, deep in it.)
func _borne(v: Vector3, at: Vector3) -> Vector3:
	if down_for < 0.0 and _p[_heart].y < _water + _thick[_heart]:
		down_for = 0.0  # (and there it comes to lie, whether or not there is ground)
	return v * 0.93 + Vector3(0.0, GRAVITY * STEP * STEP * 1.3 * minf((_water - at.y) / 0.15, 1.0), 0.0)


## Putting it right gives it no speed it had not: joints that were pushed too far do not spring.
func _let_no_more_out(p: PackedVector3Array, q: PackedVector3Array, had: float) -> void:
	var has := 0.0
	for i in p.size():
		has += p[i].distance_squared_to(q[i]) * _kilos[i]
	if has > had:
		var less := 1.0 - sqrt(had / has)
		for i in p.size():
			q[i] += (p[i] - q[i]) * less


## What the ground does to what lies on it.
func _grip(p: PackedVector3Array, q: PackedVector3Array) -> void:
	for i in p.size():
		if _pressed[i] > 0.0:
			var way := p[i] - q[i]
			var out := way.dot(_up[i])
			if out > 0.0:
				q[i] += _up[i] * out
			way -= _up[i] * out
			var slides := way.length()
			if slides > 0.0000001:
				p[i] -= way * minf(1.0, _grips[i] * (_pressed[i] + 0.001) / slides)
			if down_for < 0.0 and i < _trunk:
				down_for = 0.0
				thud = p[i].distance_to(_was[i]) / STEP + _pressed[i] / STEP
		if _walled[i] > 0 and _thick[i] - p[i].dot(_wall[i]) + _wall_at[i] > -0.002:
			var out := (p[i] - q[i]).dot(_wall[i])
			if out > 0.0:
				q[i] += _wall[i] * out


## A limb that comes free from under them does so over a few steps.
func _no_snap(p: PackedVector3Array) -> void:
	var all := _middle(p) - _middle(_was)
	for i in range(_trunk, p.size()):
		var went := p[i] - _was[i] - all
		if went.length_squared() > SNAPS * SNAPS:
			p[i] = _was[i] + all + went.limit_length(SNAPS)


## Is any of it in the ground? (It was asked for by turns: a foot may have gone over a kerb since.)
func _sunk() -> bool:
	var is_sunk := false
	for i in _p.size():
		_feel(i)
		is_sunk = is_sunk or _height(_p, i) < _thick[i] - SINKS
	return is_sunk


## How high a point is over what is under it.
func _height(p: PackedVector3Array, i: int) -> float:
	return p[i].dot(_up[i]) - _level[i]


## `lies`: as such a body lies, once it does.
func _come_to_rest(p: PackedVector3Array, lies: bool) -> void:
	if down_for < 0.0:
		return
	var trunk := 0.0
	var limbs := 0.0
	for i in p.size():
		var went := p[i].distance_squared_to(_was[i])
		if i < _trunk:
			trunk = maxf(trunk, went)
		else:
			limbs = maxf(limbs, went)
	trunk = sqrt(trunk) / STEP
	limbs = sqrt(limbs) / STEP
	if trunk < CALM.x and limbs < CALM.y and lies:
		_calm += STEP
	else:
		_calm = maxf(0.0, _calm - 2.0 * STEP)
	var goes := 1.0 - clampf((_calm - LULL) / EBBS, 0.0, 1.0)
	if goes < 1.0:
		for i in p.size():
			p[i] = _was[i].lerp(p[i], goes)
	_quiet = _quiet + STEP if maxf(trunk, limbs) * goes < STILL else 0.0
	var done := down_for > (DONE_AFTER_SPARING if Screen.sparing else DONE_AFTER)
	if done or _quiet > STILL_FOR or goes < 0.1:
		if not done and _sunk():
			_calm = 0.0
			_quiet = 0.0
			return
		rests = true
		if is_instance_valid(_under) and _under.is_inside_tree():
			on_car = _under
			_car_at = on_car.global_position


# --- What is round it -------------------------------------------------------------------------

## So many points of it feel for that, by turns, and now and then it looks round for more.
func _feel_some() -> void:
	for k in (FEELS_SPARING if Screen.sparing else FEELS):
		_feel(_turn)
		_turn = (_turn + 1) % _p.size()
		while _thick[_turn] <= 0.0:  # (those of an animal's trunk that the rest of it carries)
			_turn = (_turn + 1) % _p.size()
	_look += 1
	if _look >= LOOKS_ROUND:
		_look_round()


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
		_level[i] = _unseen_ground(i, at) if below.is_empty() else NOWHERE
	else:
		_up[i] = below["normal"]
		_level[i] = _up[i].dot(below["position"])
	for car: Variant in _cars:
		if is_instance_valid(car) and car.is_inside_tree():
			_feel_car(i, car)


## Nothing there that is solid yet, far from you: then as low as they stand themselves.
func _unseen_ground(i: int, at: Vector3) -> float:
	return _at.y if i < _trunk and at.y < _at.y + 0.3 else NOWHERE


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
