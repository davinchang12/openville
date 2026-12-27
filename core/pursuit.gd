extends RefCounted
## How a patrol car drives once it has you in front of it, at the wheel of something with
## wheels. It leaves its lane and takes a place round you: one behind, one at each shoulder,
## and from three stars one in front that brakes, so that you are boxed in and brought to a
## stop. It never drives into you: it closes up, and the way out is the place nobody has
## taken yet. Where people stand about it stays behind, further off.
##
## Trunks beside the road it drives round, and where there is no way between them it stops. It goes
## no further from the lanes than their verge (OFF_THE_ROAD). Drive off across
## country and it stops at the edge of the road: what follows you there is on foot, or in
## the air. Out of its sight or its reach, it goes back to the lanes and searches as the
## others do (core/traffic_car.gd).

const Around := preload("res://core/around.gd")
const Trunks := preload("res://core/trunks.gd")

## Nearer than this (m) it leaves its lane, and further than LOST it goes back to one.
const FROM := 38.0
const LOST := 62.0
const OFF_THE_ROAD := 13.0
## Slower than this (m/s) you have been stopped, and officers get out.
const STOPPED := 1.6
## The places round you: how far to your right and how far ahead of your middle (m).
enum {BEHIND, LEFT, RIGHT, AHEAD}
const PLACES := {BEHIND: Vector2(0.0, -7.5), LEFT: Vector2(-2.5, 0.8), RIGHT: Vector2(2.5, 0.8), AHEAD: Vector2(0.0, 7.5)}
## Coming up to a place beside you it keeps this much further out, until it is level.
const OUT := 0.9
const HANGS_BACK := 13.0
## How much faster than you it goes to catch up at most, and how hard it can pull (m/s²).
const GAINS := 9.0
const PULLS := 6.5
const TURNS := 1.9
## In front of you, it takes off this much speed (m/s) for as long as it is there.
const SLOWS_YOU := 3.5
## How near its place anyone on foot may stand (m) before it keeps off.
const CLEAR_OF_PEOPLE := 5.0

## Among trees it looks for a way between the trunks so often (s): straight there, or so far to a
## side of that (radians), with room for half its width, and its nose so far ahead of it (m).
const FEELS := 0.12
const BENDS := [0.0, 0.2, -0.2, 0.45, -0.45, 0.8, -0.8, 1.2, -1.2]
const HALF := 1.1
## Whether anything is in front of it, it looks so often (s): that goes through all who are about.
const LOOKS_AHEAD := 0.08
const NOSE := 2.6

## Who has which place round you now.
static var _taken := {}

var car: Node3D
var place := -1
var _world: Node
var _look := 0.0
var _people := false
var _in_the_way := 0.0
var _feel := 0.0
var _bend := 0.0
var _free := INF
var _look_ahead := 0.0
var _blocked := false


## One step of it, for whoever is after you: the police (core/wanted.gd) or others
## (core/hunters.gd). False: it is not that near, and the lanes are its business.
func drive(delta: float, wanted: Object) -> bool:
	_world = wanted.world
	var you: Node3D = _world.player.vehicle
	if you == null or you.handling == null or not wanted.seen or absf(you.speed) < STOPPED:
		give_up()
		return false
	var gap := _flat(you.global_position - car.global_position).length()
	if gap > (LOST if place >= 0 else FROM):
		give_up()
		return false
	_look -= delta
	if _look <= 0.0:
		_look = 0.25
		if not _on_the_verge() or _in_the_way > 0.8:
			_in_the_way = 0.0
			give_up()
			return false
		_take_a_place(you, wanted.stars)
		_people = _anyone_near(you)
	if place < 0:
		return false
	_go(delta, you)
	return true


func give_up() -> void:
	if place < 0:
		return
	place = -1
	_let_go()
	car.rejoin()


func _let_go() -> void:
	for spot: int in _taken.keys():
		if not is_instance_valid(_taken[spot]) or _taken[spot] == car:
			_taken.erase(spot)


## The nearest place still free, and once it has one it keeps it: but if nobody is behind
## you, that comes first.
func _take_a_place(you: Node3D, stars: int) -> void:
	for spot: int in _taken.keys():
		var who: Variant = _taken[spot]
		if not is_instance_valid(who) or not who.is_inside_tree() or not who.is_in_group("on_wheels"):
			_taken.erase(spot)
	if place >= 0 and _taken.get(place) == car:
		return
	place = -1
	var from: Vector3 = you.global_transform.affine_inverse() * car.global_position
	var nearest := INF
	for spot: int in ([BEHIND, LEFT, RIGHT, AHEAD] if stars >= 3 else [BEHIND, LEFT, RIGHT]):
		if _taken.has(spot):
			continue
		var at: Vector2 = PLACES[spot]
		var far := Vector2(from.x - at.x, -from.z - at.y).length() - (100.0 if spot == BEHIND else 0.0)
		if far < nearest:
			nearest = far
			place = spot
	if place >= 0:
		_taken[place] = car


func _go(delta: float, you: Node3D) -> void:
	var frame := you.global_transform
	var here: Vector3 = frame.affine_inverse() * car.global_position
	var at: Vector2 = PLACES[place]
	var beside := place == LEFT or place == RIGHT
	var side := signf(at.x) if beside else (signf(here.x) if here.x != 0.0 else 1.0)
	var goal := at
	if _people:
		goal = Vector2(0.0, -HANGS_BACK)
	elif beside and -here.z < at.y - 2.0:
		goal.x += side * OUT
		if absf(here.x - goal.x) > 1.0:
			goal.y = minf(goal.y, -6.5)  # (out from behind you first)
	elif place == AHEAD and -here.z < 6.0:
		# Past you, not through you.
		goal.x = side * (absf(PLACES[RIGHT].x) + OUT)
		if absf(here.x - goal.x) > 1.0:
			goal.y = -6.5
	var pace := absf(you.speed)
	var behind := goal.y + here.z  # how far its place is ahead of it (m, along the way you go)
	var want := pace + clampf(behind * 1.1, -GAINS, GAINS)
	if place == AHEAD and not _people and -here.z > 6.0 and absf(here.x) < 1.2:
		want = maxf(0.0, pace - SLOWS_YOU)
	want = clampf(want, 0.0, float(car.def["max_speed"]))
	# It steers for a point ahead of its place, so that it comes into line with you.
	var lead := maxf(5.0, car.speed * 0.55)
	var ahead := maxf(goal.y, -here.z) + lead
	var toward := _round_trunks(_flat(frame * Vector3(goal.x, 0.0, -ahead) - car.global_position), delta)
	var wrong := wrapf(atan2(-toward.x, -toward.z) - car.rotation.y, -PI, PI)
	if absf(wrong) > 1.2:
		want = minf(want, 5.0)
	want = minf(want, sqrt(2.0 * car.BRAKING * maxf(_free - NOSE, 0.0)) + 1.0)
	_look_ahead -= delta
	if _look_ahead <= 0.0:
		_look_ahead = LOOKS_AHEAD
		_blocked = _something_ahead(you)
	if _blocked:
		want = minf(want, maxf(0.0, car.speed - 14.0 * delta))
		_in_the_way += delta
	else:
		_in_the_way = maxf(0.0, _in_the_way - delta)
	car.lights.braking = want < car.speed - 0.5
	car.speed = move_toward(car.speed, want, (car.BRAKING if want < car.speed else PULLS) * delta)
	var turns := minf(TURNS, 11.0 / maxf(car.speed, 1.0)) * clampf(car.speed / 3.0, 0.0, 1.0)
	# (Turned and moved in one go: all that is on it is told each time.)
	var now: Transform3D = car.global_transform
	now.basis = now.basis.rotated(Vector3.UP, clampf(wrong * 4.0, -turns, turns) * delta).orthonormalized()
	var nose := _flat(-now.basis.z)
	var step: Vector3 = nose.normalized() * car.speed * delta
	step += _keep_clear(here, frame) * delta
	if Trunks.taken(now.origin + step + nose * NOSE * 0.5, HALF - 0.25) or Trunks.taken(now.origin + step, HALF - 0.25):
		step = Vector3.ZERO
		car.speed = 0.0
		_in_the_way += delta * 2.0
	now.origin += step
	now.origin.y = Around.ground(_world, now.origin)
	car.global_transform = now
	if car._engine:
		car._engine.pitch_scale = float(car.def.get("engine_pitch", 1.0)) * (0.7 + car.speed / 14.0)


## Side by side and too close, it moves off sideways: it boxes in, it does not ram.
func _keep_clear(here: Vector3, frame: Transform3D) -> Vector3:
	if absf(here.z) > 4.8 or absf(here.x) > 2.2:
		return Vector3.ZERO
	return frame.basis.x * (signf(here.x) if here.x != 0.0 else 1.0) * (2.2 - absf(here.x)) * 4.0


## Which way to steer so as to pass between the trunks: there where that is free, or the least to a
## side of it that is, or where it is free the furthest.
func _round_trunks(toward: Vector3, delta: float) -> Vector3:
	_feel -= delta
	if _feel <= 0.0:
		_feel = FEELS
		_bend = 0.0
		var from := car.global_position
		var look: float = 6.0 + car.speed * 1.1
		var most := -1.0
		for turn: float in BENDS:
			var free := Trunks.first(from, from + toward.normalized().rotated(Vector3.UP, turn) * look, HALF)
			if free > most:
				most = free
				_bend = turn
			if free == INF:
				break
		_free = Trunks.first(from, from + _flat(-car.global_basis.z).normalized() * look, HALF)
	return toward.rotated(Vector3.UP, _bend)


## A wall, a car or anyone on foot in front of it (not you: that is what the place is for).
func _something_ahead(you: Node3D) -> bool:
	var forward := _flat(-car.global_basis.z).normalized()
	var from := car.global_position
	var look: float = 3.5 + car.speed * (0.55 + LOOKS_AHEAD)
	var far := from + forward * look
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.8, far + Vector3.UP * 0.8, 1)
	if not car.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return true
	for group: StringName in [&"on_wheels", &"vehicle", &"roadblock"]:
		for other: Node3D in Nearby.along(group, from, far, 1.8):
			if other != car and other != you and car._ahead(from, forward, other.global_position, look + 1.5) and other.speed < car.speed:
				return true
	for one: Node3D in Nearby.along(&"npc", from, far, 1.9):
		if car._ahead(from, forward, one.global_position, look + 1.0) and absf(one.global_position.y - from.y) < 1.5:
			return true
	return false


func _anyone_near(you: Node3D) -> bool:
	if place != LEFT and place != RIGHT:
		return false
	var at: Vector3 = you.global_transform * Vector3(PLACES[place].x, 0.0, -PLACES[place].y)
	for one: Node3D in Nearby.around(&"npc", at, CLEAR_OF_PEOPLE):
		if one.state != "down" and one.global_position.distance_to(at) < CLEAR_OF_PEOPLE and not one.is_in_group("police"):
			return true
	return false


func _on_the_verge() -> bool:
	var lanes: RefCounted = car.lanes
	var lane: int = lanes.nearest_lane(car.global_position)
	return _flat(lanes.point_at(lane, lanes.along(lane, car.global_position)) - car.global_position).length() < OFF_THE_ROAD


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
