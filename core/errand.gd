extends RefCounted
## What a car of the traffic drives for just now, when that is more than along the street: into a
## bay at the kerb and out of one again (core/into_bay.gd), or over to the kerb to let somebody in
## or out. What for, and who gets out, is the affair of core/trip.gd; a car without one of these
## has nothing to ask and costs what it did.
##
## Up to its place it drives as anyone in its lane does (core/driver_mind.gd) and only goes slower
## and signals. From there on it is off the lane and driven from here, until it is back on it.

const IntoBay := preload("res://core/into_bay.gd")
const VehicleContact := preload("res://core/vehicle_contact.gd")

enum {COMES, TURNS_IN, PULLS_UP, STANDS, WAITS, BACKS_UP, TURNS_OUT, DONE}

## As fast as it goes in, out, and back and forth between two bumpers (m/s), and how hard it pulls
## away and brakes at that (m/s²).
const IN := 1.7
const IN_FORWARDS := 2.6
const TURNS := 2.6
const NUDGES := 0.8
const EASES := 1.8
## How hard it brakes for its place (m/s²), and how early it signals (m).
const BRAKES := 2.2
const SIGNALS := 30.0
## Going over to the kerb as fast as this at most (m/s): it swings out further for each metre.
const OVER_AT := 3.0
## It has given up on its place after so long on the way (s), and so far past it (m).
const COMES_FOR := 60.0
const PAST := 1.5
## Something in its way: after so long (s) it goes back out, or, where nobody looks, is gone.
const HELD_FOR := 8.0
const GONE_AFTER := 45.0
const LOOKS := 0.1
const LOOKS_ON := 0.6  # m
## Standing: the brake lamps go out, the signal, the lamps and the engine, one after the other (s).
const BRAKE_OFF := 0.7
const LAMPS_OFF := 1.1
const STOOD := 1.6
## Before it pulls out: this long with the signal on (s), and nobody coming who would be there
## within so long, less particular the longer it has waited.
const SIGNALS_FOR := 1.3
const GAPS := {15.0: 3.2, 40.0: 2.2, INF: 1.3}
const COMING := 45.0
## Whoever comes up behind one that is about to back in leaves it so much more room (m).
const ROOM := 5.5

var car: Node3D
var step := COMES
## It stands: called in every step until it says that is dealt with (true).
var stood := Callable()
## Whether it has got where it was going, and whether it had to give that up.
var gave_up := false
var hazards := false
## The car standing in its place, once somebody has taken it or it has come off the road.
var became: Node3D
## Lamps and engine off while it stands.
var switches_off := false

var _lane := -1
var _halts_at := 0.0  # m along the lane, its middle
var _over := 0.0  # how far to its kerb's side of the lane it stands
var _begins := 0.0  # how long before that it begins to go over (m)
var _way: IntoBay
var _so_far := 0.0  # along that way, from the bay
var _back := 0.0
var _off := Transform3D.IDENTITY  # where it really was as it began, against where the way has it
var _off_yaw := 0.0
var _whole := 1.0
var _since := 0.0
var _held := 0.0
var _look_in := 0.0
var _barred := false
var _dealt := false


## Into the bay at the end of `way`, whose middle is `along` metres on along the lane.
static func to_bay(p_car: Node3D, lane: int, way: IntoBay, along: float) -> RefCounted:
	var out: RefCounted = new()
	out.car = p_car
	out._lane = lane
	out._way = way
	out._halts_at = along + way.meets
	out.switches_off = true
	return out


## Over to the kerb by `over` metres, to stand there `along` metres on.
static func to_kerb(p_car: Node3D, lane: int, along: float, over: float) -> RefCounted:
	var out: RefCounted = new()
	out.car = p_car
	out._lane = lane
	out._halts_at = along
	out._over = over
	out._begins = 4.4 + maxf(over - 1.9, 0.0) * 1.3
	return out


## Out of the bay it stands in.
static func from_bay(p_car: Node3D, lane: int, way: IntoBay, along: float) -> RefCounted:
	var out: RefCounted = to_bay(p_car, lane, way, along)
	out.step = WAITS
	return out


# --- What the car and its driver ask ----------------------------------------------------------

## A step of it. False: it drives along its lane as any other.
func drive(delta: float) -> bool:
	_since += delta
	if step != COMES and step != DONE:
		if car._stunned > 0.0:  # (somebody is at the door)
			car._stunned -= delta
			car.speed = 0.0
			return true
		if car._slide != Vector3.ZERO and step != STANDS:  # (knocked off its way)
			give_up()
			car.rejoin()
			return false
	match step:
		COMES:
			return _come(delta)
		TURNS_IN:
			_turn_in(delta)
		PULLS_UP:
			_shuffle(delta, 0.0)
			if _back <= 0.0 and car.speed == 0.0:
				_on_to(STANDS)
		STANDS:
			_stand(delta)
		WAITS:
			_wait_for_a_gap()
		BACKS_UP:
			_shuffle(delta, _way.back)
			if _back >= _way.back and car.speed == 0.0:
				_so_far = 0.0
				_on_to(TURNS_OUT)
		TURNS_OUT:
			_turn_out(delta)
		DONE:
			return false
	return true


func left() -> float:
	return _halts_at - car.lanes.along(_lane, car.global_position)


## As fast as it may go for its place.
func allows() -> float:
	if step != COMES:
		return INF
	var far := left()
	var most := sqrt(2.0 * BRAKES * maxf(far - 0.12, 0.0))
	return minf(most, OVER_AT) if _over > 0.0 and far < _begins + 2.0 else most


## Which way it signals (-1 left, 1 right), 0 where it is no more than any other.
func signals() -> int:
	return int(car.lanes._side) if step == COMES and left() < SIGNALS else 0


## How far to the right of its lane it wants to be.
func aside() -> float:
	return _over * car.lanes._side if step == COMES and left() < _begins else 0.0


## How much more than usual whoever comes up behind it leaves (m).
func room_behind() -> float:
	return ROOM if _way and _way.ahead > 0.0 and (step == TURNS_IN or step == COMES and left() < SIGNALS * 0.6) else 0.0


## It is not going to drive on in a moment: one goes round it, and need not wait to see.
func stands() -> bool:
	return step == STANDS


# --- There ------------------------------------------------------------------------------------

func _on_to(next: int) -> void:
	step = next
	_since = 0.0
	_held = 0.0
	_look_in = 0.0
	_barred = false


func give_up() -> void:
	gave_up = true
	_finish()


func _finish() -> void:
	step = DONE
	car.lights.hazards = false
	if car.errand == self:
		car.errand = null


## Is anything the matter that comes before errands?
func _upset() -> bool:
	return car._stunned > 0.0 or car.mind.fright > 0.0 or car.mind.rage > 0.0 or car.mind.holds or car.sent_to != Vector3.INF


func _come(delta: float) -> bool:
	var far := left()
	if car._under != _lane or far < -PAST or _since > COMES_FOR or _upset() or is_instance_valid(car.mind.shoulders):
		give_up()
		return false
	if far > 0.4 or car.speed > 0.4 or is_instance_valid(car.mind.passing):
		return false
	car.speed = 0.0
	car.lights.braking = true
	car.lights.signal_dir = int(car.lanes._side)
	if _way == null:
		_leave_the_lane()
		_on_to(STANDS)
		return true
	if absf(car._aside) > 0.4:
		give_up()
		return false
	if _in_the_way(_way.pose(_way.long - LOOKS_ON)):
		_held += delta
		if _held > HELD_FOR:
			give_up()
		return step != DONE
	_leave_the_lane()
	_so_far = _way.long
	_off_from(_way.pose(_so_far))
	_on_to(TURNS_IN)
	return true


## Its driver has other things to look at now than who is ahead.
func _leave_the_lane() -> void:
	car.speed = 0.0
	car.mind.who = null
	car.mind.gap = INF
	car.mind.waited = 0.0
	car.mind.touching = null


func _off_from(planned: Transform3D) -> void:
	_whole = maxf(_way.long, 0.1)
	_off.origin = car.global_position - planned.origin
	_off.origin.y = 0.0
	_off_yaw = angle_difference(planned.basis.get_euler().y, car.global_rotation.y)


## Put where the way has it. (What it was off by as it began is gone by the end.)
func _put(planned: Transform3D, share: float) -> void:
	var yaw := planned.basis.get_euler().y + _off_yaw * share
	var to := planned.origin + _off.origin * share
	to.y = car.global_position.y
	car.global_transform = Transform3D(Basis(Vector3.UP, yaw), to)


## How fast it goes on, with `far` metres left of this. 0 with something in its way at `next`.
func _pace(delta: float, most: float, far: float, next: Transform3D) -> float:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOKS
		_barred = _in_the_way(next)
	if _barred:
		_held += delta
		if _held > GONE_AFTER and car.mind._unseen():
			car.traffic.retire(car)
		return 0.0
	_held = 0.0
	return minf(move_toward(absf(car.speed), most, EASES * delta), sqrt(2.0 * EASES * maxf(far, 0.0)) + 0.1)


func _turn_in(delta: float) -> void:
	var forwards := _way.ahead < 0.0
	var pace := _pace(delta, IN_FORWARDS if forwards else IN, _so_far, _way.pose(_so_far - LOOKS_ON))
	if car.is_queued_for_deletion():
		return
	if _barred and _held > HELD_FOR and not forwards:
		gave_up = true  # (out again, and on)
		_on_to(TURNS_OUT)
		return
	car.speed = pace if forwards else -pace
	car.lights.reversing = not forwards
	car.lights.braking = pace < 0.3
	_so_far -= pace * delta
	if _so_far > 0.0:
		_put(_way.pose(_so_far), _so_far / _whole)
		return
	_put(_way.pose(0.0), 0.0)
	car.speed = 0.0
	_back = _way.back
	_on_to(PULLS_UP if _back > 0.05 else STANDS)


## Back and forth between the two cars it stands between.
func _shuffle(delta: float, to: float) -> void:
	var far := absf(to - _back)
	var forwards := to < _back
	var pace := 0.0
	if far > 0.01 and _since > 0.4:
		pace = _pace(delta, NUDGES, far, _way.shuffled(move_toward(_back, to, 0.3)))
		if _barred and _held > HELD_FOR:
			to = _back  # (that will do, then)
			far = 0.0
	if car.is_queued_for_deletion():
		return
	if far <= 0.01:
		pace = 0.0
		_back = 0.0 if step == PULLS_UP else _way.back
	else:
		_back = move_toward(_back, to, pace * delta)
	car.speed = pace if forwards else -pace
	car.lights.reversing = not forwards
	car.lights.braking = pace == 0.0
	if pace > 0.0:
		_put(_way.shuffled(_back), 0.0)


func _stand(delta: float) -> void:
	car.speed = 0.0
	car.lights.reversing = false
	car.lights.hazards = hazards
	car.lights.braking = _since < BRAKE_OFF
	car.lights.signal_dir = int(car.lanes._side) if _since < BRAKE_OFF else 0
	if switches_off and _since > LAMPS_OFF:
		car.switch_off(true)
	if _since > STOOD and not _dealt and stood.is_valid():
		_dealt = stood.call()
		if _dealt:
			return  # (the car may be another by now)
	if _upset() and _way == null and not car.driver.get("out", false) and delta > 0.0:
		give_up()


## Whatever it stood there for is done: back into the traffic.
func go_on() -> void:
	_on_to(WAITS)


func _wait_for_a_gap() -> void:
	car.speed = 0.0
	car.switch_off(false)
	car.lights.hazards = false
	car.lights.braking = _since < SIGNALS_FOR
	car.lights.signal_dir = -int(car.lanes._side)
	var wants := 0.0
	for waited: float in GAPS:
		if _since < waited:
			wants = GAPS[waited]
			break
	if _since < SIGNALS_FOR or not _is_free_for(wants):
		return
	if _way == null:
		_finish()
	else:
		_off = Transform3D.IDENTITY
		_off_yaw = 0.0
		_back = 0.0
		_on_to(BACKS_UP if _way.back > 0.05 else TURNS_OUT)


func _turn_out(delta: float) -> void:
	var far := _way.long - _so_far
	var pace := _pace(delta, TURNS, far + 2.0, _way.pose(minf(_so_far + LOOKS_ON, _way.long)))
	if car.is_queued_for_deletion():
		return
	car.speed = pace
	car.lights.reversing = false
	car.lights.braking = pace == 0.0
	car.lights.signal_dir = -int(car.lanes._side)
	_so_far += pace * delta
	_put(_way.pose(minf(_so_far, _way.long)), _so_far / _whole if gave_up else 0.0)
	if _so_far >= _way.long:
		_finish()
		car.rejoin()


# --- Who is there -----------------------------------------------------------------------------

## Nobody beside it in the lane, and nobody who would be there within so many seconds.
func _is_free_for(seconds: float) -> bool:
	var here: float = car.lanes.along(_lane, car.global_position)
	var spot: Vector3 = car.lanes.point_at(_lane, here)
	var way := lane_way(car.lanes, _lane)
	var side := way.cross(Vector3.UP)
	var reach: float = maxf(_halts_at - here, 0.0) + car._front + 1.5
	for group: StringName in [car.ON_WHEELS, &"vehicle"]:
		for other: Node3D in Nearby.around(group, spot, COMING):
			if other == car or not other.is_inside_tree():
				continue
			var off := other.global_position - spot
			if absf(off.dot(side)) > 1.9 or absf(off.y) > 3.0:
				continue
			var along := off.dot(way)
			var going: float = other.moving().dot(way)
			var half: float = other.hull.size.z * 0.5
			if along > 0.0:
				if along - half < reach and going < 3.0:
					return false
				continue
			var far: float = -along - half - car._rear
			if far < 0.5 or (going > 0.5 and far / going < seconds):
				return false
	return true


## The same, for somebody about to open the door on that side.
func door_is_clear() -> bool:
	return _is_free_for(2.0) or _since > 12.0


static func lane_way(lanes: RefCounted, lane: int) -> Vector3:
	var line: PackedVector3Array = lanes.lines[lane]
	var way := line[line.size() - 1] - line[0]
	return Vector3(way.x, 0.0, way.z).normalized()


## Would it touch anybody there, or come nearer to whom it touches already?
func _in_the_way(next: Transform3D) -> bool:
	next.origin.y = car.global_position.y
	var hull: AABB = car.hull.grow(0.05)
	for group: StringName in [car.ON_WHEELS, &"vehicle"]:
		for other: Node3D in Nearby.around(group, next.origin, 9.0):
			if other == car or not other.is_inside_tree() or other.global_position.distance_squared_to(next.origin) > 150.0:
				continue
			var then := VehicleContact.touch(next, hull, other.global_transform, other.hull)
			if then.is_empty():
				continue
			var now := VehicleContact.touch(car.global_transform, hull, other.global_transform, other.hull)
			if now.is_empty() or then["depth"] > now["depth"] + 0.02:
				return true
	var round_it: AABB = car.hull.grow(0.35)
	var into := next.affine_inverse()
	var people := Nearby.around(&"npc", next.origin, 5.0)
	var player := car.get_tree().get_first_node_in_group("player") as Node3D
	if player and not player.in_a_seat():
		people.append(player)
	for person: Node3D in people:
		if round_it.has_point(into * (person.global_position + Vector3.UP * 0.5)):
			return true
	return false
