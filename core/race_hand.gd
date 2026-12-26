extends RefCounted
## Whoever is at the wheel, on the saddle or at the helm of a rival's vehicle (core/racer.gd,
## core/race_boat.gd). They know the line (core/race_course.gd), take each bend as fast as
## their nerve lets them, brake for it in time, mostly; now and then they do not and run wide.
## They pass whoever is slower on the side there is room, and sit in the wind shadow of
## whoever is not. Put out of the way they find the line again.
##
## Out of sight, where the ground may not even be solid, they glide along the line as fast
## as they would have driven it.

const Humanoid := preload("res://core/humanoid.gd")

## Further than this from the camera (m) nobody can tell gliding from driving. (What stands
## in a city's streets is solid up to 130 m from you.)
const UNSEEN := 85.0
## How much of what the tyres hold they use at most, and of what a keel does: as much as
## somebody does who plays well, not what the figures allow.
const HOLDS := 0.5
const KEEL_HOLDS := 0.8
const TURNS := 0.8
## Seconds between two mistakes, from the least sure to the surest hand.
const SLIPS := Vector2(9.0, 26.0)
const LOOKS := 0.12
## They mind how wide the way is so far ahead of them (m), and further the faster they go.
const AHEAD := 10.0
const CRAWLS := 7.0
## This much room (m) between two cars side by side, from middle to middle.
const BESIDE := 2.9
## Someone within so far of them, ahead or behind (m), is beside them: they do not move over.
const ALONGSIDE := 4.6
## Well ahead of you they ease off: from so far on, all of it at so far (m), by so much.
const EASES_FROM := 20.0
const EASES_AT := 120.0
const EASES := 0.12
## Not moving for so long (s) they back out of it. Not getting on for so long, however much they
## go back and forth behind whoever stands there, they are put back on the line further along,
## where there is so much room (m).
const STUCK := 1.5
const LOST := 9.0
const GETS_ON := 1.0
const ROOM := 5.5

var car: Node3D
var course: RefCounted
var called := ""
## How much of what can be had out of car and road they get (0 to 1).
var nerve := 0.9
## The lights are out: they may go.
var going := false
var along := 0.0
var aside := 0.0
## How far ahead of you they are (m).
var lead := 0.0
## Seconds it took them, once they are home.
var time := -1.0

var _paces := PackedFloat32Array()
var _dice := RandomNumberGenerator.new()
var _look := 0.0
var _keeps := 0.0  # to which side of the line they want to be
var _free := Vector2(-INF, INF)  # as far to either side as nobody is beside them
var _held_to := INF  # as fast as whoever is in front of them and cannot be passed
var _slip_in := 5.0
var _slip_for := 0.0
var _slip_side := 1.0
var _stuck := 0.0
var _backing := 0.0
var _furthest := -INF  # as far along as they have been
var _no_further := 0.0  # for so long (s)


## rival: {name, look, nerve}. Its place on the grid is where the vehicle has been put.
func take(p_car: Node3D, p_course: RefCounted, rival: Dictionary, dice: int, p_along: float, p_aside: float) -> void:
	car = p_car
	course = p_course
	called = String(rival["name"])
	nerve = float(rival.get("nerve", 0.9))
	along = p_along
	aside = p_aside
	_keeps = p_aside
	_dice.seed = dice
	_slip_in = _dice.randf_range(4.0, SLIPS.y)
	car.crewed = true
	car.remove_from_group("interactable")
	_paces = paces_of(car, course, nerve, lerpf(0.8, 1.0, nerve))
	sit(car, rival.get("look", {}))


## Somebody in the driver's seat of it, who looks like that. (Whoever drives.)
static func sit(what: Node3D, look: Dictionary) -> void:
	if not what._model.seats.is_empty():
		what._model.sit(0, look, what.get_tree().get_first_node_in_group("world_root")._driving_side())
		return
	var rider := Humanoid.new()
	rider.configure(String(look.get("shirt", "navy")), String(look.get("pants", "denim")), String(look.get("skin", "skin_tan")))
	rider.drive(what)
	rider.position = Content.vec3(what.def.get("seat", [0, 0, 0]))
	what._model.add_child(rider)


## How fast each point of a course can be taken in a vehicle by somebody with so much nerve,
## who wants no more than a share of its top speed. (Whoever drives.)
static func paces_of(what: Node3D, way: RefCounted, nerves: float, most: float) -> PackedFloat32Array:
	var holds := float(what.def["hull"]["holds"]) * KEEL_HOLDS if what.water else float(what.def.get("handling", {}).get("grip_front", 3.0)) * 9.8 * HOLDS
	return way.paces(holds * nerves, float(what.def.get("steering", 2.0)) * TURNS, what.fittings.braking * 0.7 * nerves, what.fittings.top_speed * most)


## What a pair of hands does to keep a vehicle on a line: the pedals, the wheel, and no
## handbrake, for wanting to go so fast so far to the side of it. (Whoever drives.)
static func hands(what: Node3D, way: RefCounted, metres: float, to_side: float, wish: float) -> Vector3:
	var pace := absf(what.speed)
	var reach := clampf(4.0 + pace * 0.6, 6.0, 26.0)
	var to: Vector3 = way.beside(metres + reach, to_side) - what.global_position
	var wrong := wrapf(atan2(-to.x, -to.z) - what.rotation.y, -PI, PI)
	var turns := float(what.def.get("steering", 2.0))
	if what.water:
		turns = minf(turns, float(what.def["hull"]["holds"]) / maxf(pace, 0.1))
	var turn := signf(wrong)
	if absf(wrong) < PI * 0.4:
		turn = clampf(2.0 * maxf(pace, 4.0) * sin(wrong) / (reach * turns), -1.0, 1.0)
	else:
		wish = minf(wish, 6.0)
	var gas := clampf(wish / what.fittings.top_speed, 0.0, 1.0)
	if what.speed > wish + 1.0:
		gas = -1.0
	return Vector3(gas, turn, 0.0)


## How far to either side there is room for somebody going so fast: with a bend coming up
## only what there is in the bend, unless they are crawling past a queue.
static func room_for(way: RefCounted, metres: float, pace: float) -> Vector2:
	var out: Vector2 = way.room(metres, AHEAD + absf(pace) * 1.6)
	if absf(pace) > CRAWLS:
		var soon: Vector2 = way.room(metres + absf(pace) * 1.6)
		out = Vector2(maxf(out.x, soon.x), minf(out.y, soon.y))
	return out


## The pedals, the wheel and the handbrake, now.
func controls() -> Vector3:
	if not going or (time >= 0.0 and not course.closed):
		return Vector3(-1.0 if car.speed > 0.6 else 0.0, 0.0, 1.0 if car.speed <= 0.6 else 0.0)
	if _backing > 0.0:
		return Vector3(-1.0, 0.6 * _slip_side, 0.0)
	return hands(car, course, along, aside, want())


## How fast they want to go now.
func want() -> float:
	var most: float = course.pace_at(_paces, along + absf(car.speed) * 0.12) * car.draft
	if _slip_for > 0.0:
		most *= 0.8 if car.water else 1.12  # (into the bend too fast, or off the throttle)
	most *= 1.0 - EASES * clampf(inverse_lerp(EASES_FROM, EASES_AT, lead), 0.0, 1.0)
	return minf(most, _held_to)


## Before the vehicle moves. True: nobody sees it, and it has gone along the line already.
func glides(delta: float) -> bool:
	_mind(delta)
	if unseen():
		_glide(delta)
		return true
	return false


## After it has moved.
func moved(delta: float) -> void:
	along = course.along(car.global_position, along, 25.0)
	if car.lights:
		car.lights.beam = true
		car.lights.braking = going and _held_to < absf(car.speed)
	if going and time < 0.0:
		_get_out_of_it(delta)


## Whoever is in the way, and what else is on their mind.
func _mind(delta: float) -> void:
	_slip_in -= delta
	_slip_for -= delta
	if _slip_in <= 0.0:
		_slip_in = lerpf(SLIPS.x, SLIPS.y, clampf((nerve - 0.75) * 4.0, 0.0, 1.0)) * _dice.randf_range(0.6, 1.4)
		_slip_for = _dice.randf_range(0.7, 1.7)
		_slip_side = -1.0 if _dice.randf() < 0.5 else 1.0
	_look -= delta
	if _look <= 0.0:
		_look = LOOKS
		_look_out()
	var room := room_for(course, along, car.speed)
	var to := clampf(_keeps + (_slip_side * 2.2 if _slip_for > 0.0 else 0.0), room.x, room.y)
	# (Towards there as far as nobody is in between. Where the way gets too narrow for two,
	# whoever cannot move over falls back.)
	var may := clampf(to, minf(_free.x, aside), maxf(_free.y, aside))
	if may != to and (aside < room.x - 0.3 or aside > room.y + 0.3):
		_held_to = minf(_held_to, maxf(absf(car.speed) * 0.85, 4.0))
	aside = move_toward(aside, may, (1.5 + absf(car.speed) * 0.16) * delta)


func _look_out() -> void:
	_held_to = INF
	_free = Vector2(-INF, INF)
	var way: Vector3 = course.ahead(along)
	var pace := absf(car.speed)
	var reach := 9.0 + pace * 1.1
	var from := car.global_position
	var room := room_for(course, along, pace)
	var nearest := reach
	for group: StringName in [&"vehicle", &"on_wheels"]:
		for other: Node3D in Nearby.around(group, from, ALONGSIDE):
			if other == car or absf(way.dot(other.global_position - from)) > ALONGSIDE:
				continue
			var there: float = course.off(other.global_position, along)
			if there > aside:
				_free.y = minf(_free.y, there - BESIDE)
			else:
				_free.x = maxf(_free.x, there + BESIDE)
		for other: Node3D in Nearby.along(group, from, from + way * reach, 6.0):
			if other == car:
				continue
			var to := other.global_position - from
			var far := way.dot(to)
			if far < 1.0 or far > nearest or absf(to.y) > 3.0:
				continue
			var side: float = course.off(other.global_position, along + far)
			var theirs := way.dot(other.moving())
			if absf(side - aside) > BESIDE * 0.8 or theirs > pace + 1.0:
				continue
			nearest = far
			var left := side - BESIDE
			var right := side + BESIDE
			var by_left := left >= room.x and (absf(left - aside) <= absf(right - aside) or right > room.y)
			if by_left or right <= room.y:
				_keeps = left if by_left else right
				if far < 7.0 and absf(side - aside) < BESIDE * 0.5:
					_held_to = maxf(theirs, 3.0)
			else:
				_held_to = maxf(theirs + (far - 7.0) * 0.8, 0.0)
	if nearest == reach:
		_keeps = clampf(_keeps, room.x * 0.5, room.y * 0.5)  # (nobody there: back to the line)


func unseen() -> bool:
	var camera := car.get_viewport().get_camera_3d()
	return camera != null and camera.global_position.distance_squared_to(car.global_position) > UNSEEN * UNSEEN


func _glide(delta: float) -> void:
	var most := want() if going and (time < 0.0 or course.closed) else 0.0
	car.speed = move_toward(car.speed, most, (car.fittings.pull * 0.8 if car.speed < most else car.fittings.braking) * delta)
	along += car.speed * delta
	var spot: Transform3D = course.place(along, aside)
	spot.origin.y += float(car.def.get("float_height", 0.0))
	car.global_transform = spot
	_stuck = 0.0
	_no_further = 0.0


func _get_out_of_it(delta: float) -> void:
	_backing -= delta
	_stuck = _stuck + delta if absf(car.speed) < 1.2 else maxf(0.0, _stuck - delta * 2.0)
	_no_further += delta
	if along > _furthest + GETS_ON:
		_furthest = along
		_no_further = 0.0
	var lost: bool = absf(course.off(car.global_position, along)) > 30.0 or car.fallen
	if _no_further > LOST or lost:
		_stuck = 0.0
		_no_further = 0.0
		_back_on_the_line()
	elif _stuck > STUCK and _backing < -1.5:
		_backing = 1.1


func _back_on_the_line() -> void:
	for tries in 8:
		along += 8.0
		if _nobody_at(course.at(along)):
			break
	aside = 0.0
	_keeps = 0.0
	car.global_transform = course.place(along).translated(Vector3.UP * 0.3)
	car.speed = 4.0
	car.velocity = Vector3.ZERO
	car._lift = 0.0
	car.fallen = false


func _nobody_at(spot: Vector3) -> bool:
	for group: StringName in [&"vehicle", &"on_wheels"]:
		for other: Node3D in Nearby.around(group, spot, ROOM):
			if other != car and Vector2(other.global_position.x - spot.x, other.global_position.z - spot.z).length() < ROOM:
				return false
	return true


## They look after what they drive: dented, never out of the race.
func dented(health: float, amount: float) -> float:
	return maxf(minf(health, 45.0), health - amount * 0.5)
