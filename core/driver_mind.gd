extends RefCounted
## What goes on in the head of whoever drives a car in traffic (core/traffic_car.gd): who is
## ahead and how close, when to wait and when to go round, whom to make room for, and what
## a fright or a dent does to their manners. The car asks it every step how fast to go
## (`drive`) and how far out of the middle of its lane (`aside`); where the lanes lead is
## the car's own business.
##
## Who is ahead is measured between the bodies, not between the middles, so a bus keeps the
## same distance as a scooter. A car standing with nobody in it is as much in the way as one
## in the traffic: nobody drives into it, and nobody waits behind it for ever.

const ON_WHEELS := &"on_wheels"
const IN_THE_WAY: Array[StringName] = [ON_WHEELS, &"vehicle", &"npc", &"animal"]
## What bars the way for a while, as a level crossing does that is shut (core/level_crossing.gd):
## there one waits as at a red light, however long it takes.
const BARRED := &"barred"
## Seconds between two looks at the road. In between, the gap is reckoned on.
const LOOK_EVERY := 0.05
## ...and for one that only drives for the picture (TrafficCar._waits).
const LOOK_EVERY_AFAR := 0.1
## How far ahead someone looks: this, and this many seconds of their speed (m, s).
const LOOK_LEAST := 7.0
const LOOK_SECONDS := 1.25
## What is left to whoever is ahead: standing (m), and following (s of speed).
const STANDS_OFF := 2.0
const FOLLOWS := 0.55
## Coming up to someone: how fast the rest of the gap is closed (1/s), and how hard they
## count on braking (m/s²).
const CLOSES := 0.9
const COUNTS_ON := 7.0
## Two cars with less than this between their sides (m) are in each other's way.
const BESIDE := 0.25
## Room for someone on foot, either side of the middle of the car, and round them (m).
const FOR_PEOPLE := 1.9
const BODY := 0.3
## A road that leaves the line ahead by this much bends (m): from there on they look along it.
const BENDS := 0.8
## Waiting behind a car with somebody at its wheel before going round it (s), a crawling one
## (under this share of the speed wanted), and one of the traffic's that has stopped.
const WAITS := 4.0
const WAITS_CRAWLING := 1.5
const CRAWLS := 0.6
const WAITS_TRAFFIC := 6.0
## Out of patience with someone on foot in the way: on at this (m/s), so they step aside.
const EASES_THROUGH := 3.0
## ...once they have stood there this long and there is no way round them (s).
const WAITS_ON_FOOT := 10.0
## Going round leaves this much between the sides (m), and needs this much free road past
## the one gone round (m).
const PASSES_BY := 0.55
const PASS_CLEAR := 7.0
## Seconds until they look again whether they can get past, when they could not.
const TRIES_EVERY := 0.25
const PASS_MOST := 4.4
## ...and after a while (WAITS_ON_FOOT) as wide as the whole other lane.
const PASS_WIDEST := 6.2
## Too close behind someone to swing out, or to turn round: back to this from them (m).
const BACKS_TO := 4.5
const BACKS_TO_TURN := 6.5
## Turning, one looks along the turn: how long after stopping for someone standing off to the
## side of it (s), and how much is left between the sides (m).
const SEES_ROUND := 1.5
const TURNS_BY := 0.2
## An empty car that has held this one up for so long within so many metres, whatever it
## tried, is shouldered out of the way, this fast (s, m, m/s) and for so long at most (s).
const SHOULDERS_AFTER := 30.0
const HELD_UP_WITHIN := 12.0
const SHOULDERS_AT := 1.5
const SHOULDERS_FOR := 25.0
## Stuck: honks every so often, turns round, and is gone when nobody is looking (s).
const HONKS_EVERY := 5.0
const TURNS_AFTER := 20.0
const GONE_AFTER := 40.0
const UNSEEN := 60.0
## A siren this close behind is made room for: over to the kerb by this much (m).
const HEARS_SIREN := 40.0
const MAKES_ROOM := 1.35
## A bus goes all the way over to its stop once it is so near (m): before that cars are parked.
const PULLS_UP := 11.0
## ...but not this near a junction, or in it: there one drives on, and stands in nobody's way.
const CLEARS_JUNCTION := 14.0
## Shots this near scare a driver, for this long; one this near in front of them may leave
## the car and run (m, s, m).
const HEARS_SHOTS := 35.0
const FRIGHT := 12.0
const BAILS_OUT := 14.0
## How long someone who hits back stays after whoever dented them (s), and how near they
## have to come to get out and settle it on foot (m).
const RAGE := 18.0
const SQUARES_UP := 9.0

## The free road to whoever is ahead (m, INF: nobody), how fast they go our way, and who.
var gap := INF
var pace := 0.0
var who: Node3D
## A car standing with nobody in it that this one is touching.
var touching: Node3D
## How far to the right of its lane it wants to drive (m).
var aside := 0.0
## Whom it is going round.
var passing: Node3D
## The empty car it is shouldering out of its way.
var shoulders: Node3D
## Seconds it has been standing behind someone, away from a red light.
var waited := 0.0
var at_red := false
var fright := 0.0
var rage := 0.0
## Someone at the roadside waving for a taxi (core/taxi_ride.gd), and told to stand where
## it is, whatever the lights say.
var called_by: Node3D
var holds := false
## How far on it halts at the kerb (m), and how far short of that it may: it goes round nobody
## whom it would still be beside there, if it can halt behind them (a bus and its stop).
var halts_in := INF
var may_halt_short := 0.0
## What kind of driver it is (content/**/drivers, see `take_after`): shares of the usual pace, gap,
## patience and time between two honks; how much of the braking distance they still go through an
## amber light at; how long after the lights change they notice (s); and how often, for how long and
## to what share of their pace they slow down to look for the way.
var kind := ""
var pace_share := 1.0
var gap_share := 1.0
var patience := 1.0
var horn := 1.0
var amber := 1.0
var late := 0.0
var looks := {}
var _dozes := 0.0  # s until they notice that they may go
var _looks_in := 0.0
var _looks_for := 0.0
var _room_for := 0.0  # seconds it still makes room for a siren
var _siren_near := false
var _car: Node3D
var _look_in := 0.0
var _listen_in := 0.0
var _honk_in := HONKS_EVERY
var _passed_for := 0.0
var _tries_in := 0.0  # seconds until they look again for a way past
var _crawled := 0.0  # seconds behind someone much slower
var _backing := false
var _beside: Node3D  # standing in front of it, but not on the turn it is making
var _held_up := 0.0  # seconds it could not get away from an empty car
var _held_at := Vector3.INF
var _shouldered_for := 0.0
var _own := 0  # (a number of its own: not everyone loses patience in the same step)

# The line it looks along, as the last look had it.
var _at := Vector3.ZERO
var _fx := 0.0
var _fz := -1.0
var _far := 0.0
# The road from where it leaves that line, how far on that is (m), and whether `who` is there.
var _bend := PackedVector2Array()
var _bend_from := 0.0
var _in_the_bend := false


func _init(car: Node3D) -> void:
	_car = car
	# (Not every car on the road in the same step.)
	_own = hash(car.position)
	_look_in = _own % 3 / 60.0
	_listen_in = (_own % 10) * 0.03


## Drives as this kind does (one of content/**/drivers).
func take_after(one: Dictionary) -> void:
	kind = String(one.get("id", ""))
	pace_share = float(one.get("speed", 1.0))
	gap_share = float(one.get("gap", 1.0))
	patience = float(one.get("patience", 1.0))
	horn = float(one.get("horn", 1.0))
	amber = float(one.get("amber", 1.0))
	late = float(one.get("late", 0.0))
	looks = one.get("looks", {})
	_looks_in = float(looks.get("every", 0.0)) * (0.3 + _own % 7 * 0.1)


# --- Who is ahead -------------------------------------------------------------------------

func look() -> void:
	_look_in = LOOK_EVERY_AFAR if _car._waits else LOOK_EVERY
	_face_ahead()
	gap = INF
	pace = 0.0
	who = null
	touching = null
	if not is_instance_valid(_beside) or pace_of(_beside) > 0.5 or _car._turning.is_empty() or not _car._turning[0]:
		_beside = null
	var tree := _car.get_tree()
	var end: Vector3 = _at + Vector3(_fx, 0.0, _fz) * (_far + _car._front)
	var there := Nearby.along_each(IN_THE_WAY, _at, end, FOR_PEOPLE)
	for k in 2:
		for other: Node3D in there[k]:
			if other != _car and other != passing and other != shoulders and other != _beside:
				_mind(other, gap_to(other))
	for bar: Node3D in tree.get_nodes_in_group(BARRED):
		var free := gap_to(bar)
		if free > -0.6:  # (past it already: on, and off the track)
			_mind(bar, free)
	var player := tree.get_first_node_in_group("player") as Node3D
	if player and not player.in_a_seat():
		_mind(player, gap_to_person(player))
	for person: Node3D in there[2]:
		# (People on the road: crossing in the streets, where the sidewalk is a step up, and
		# anyone at all on a road between towns, which has no sidewalk.)
		if _car._on_road or person.get_global_position().y < 0.1:
			_mind(person, gap_to_person(person))
	for animal: Node3D in there[3]:
		if animal.on_road():
			_mind(animal, gap_to_person(animal))
	_look_round_the_bend(player)


func _mind(other: Node3D, free: float) -> void:
	if free >= gap:
		return
	gap = free
	who = other
	pace = 0.0
	if other.has_method("moving"):
		var going: Vector3 = other.moving()
		pace = going.x * _fx + going.z * _fz
		if free < 0.3 and other.get("_resting"):
			touching = other


func _is_you(other: Node3D) -> bool:
	return other.is_in_group("player") or (other.get("driver") is Node and other.driver.is_in_group("player"))


func _face_ahead() -> void:
	_at = _car.global_position
	var ahead: Vector3 = -_car.global_basis.z
	var level := Vector2(ahead.x, ahead.z).normalized()
	_fx = level.x
	_fz = level.y
	_far = LOOK_LEAST + _car.speed * LOOK_SECONDS


## The free road between this car's nose and another vehicle (m), INF if it is not in the
## way, or would not be with this car `over` further to the right.
func gap_to(other: Node3D, over := 0.0, far := _far) -> float:
	var there := other.get_global_position()
	var x := there.x - _at.x
	var z := there.z - _at.z
	var along := x * _fx + z * _fz
	if along < 0.5 or along > far + 12.0:
		return INF
	var across := absf(x * -_fz + z * _fx - over)
	if across > 9.0 or absf(there.y - _at.y) > 3.5:
		return INF
	var long: float = other.hull.size.z * 0.5
	var wide: float = other.hull.size.x * 0.5
	var basis := other.get_global_basis()
	var end_on := absf(basis.z.x * _fx + basis.z.z * _fz)
	var side_on := absf(basis.x.x * _fx + basis.x.z * _fz)
	if across > wide * end_on + long * side_on + _car._half_wide + BESIDE:
		return INF
	var free: float = along - long * end_on - wide * side_on - _car._front
	return free if free < far else INF


## The same for someone on foot: where they are, and where they are about to be.
func gap_to_person(person: Node3D, over := 0.0, far := _far) -> float:
	var there := person.get_global_position()
	var x := there.x - _at.x
	var z := there.z - _at.z
	var along := x * _fx + z * _fz
	if along < 0.5 or along > far + _car._front + BODY:
		return INF
	var across := x * -_fz + z * _fx - over
	if absf(across) >= FOR_PEOPLE:
		return INF
	return along - _car._front - BODY


## On a road between towns, which is driven at speed, whoever is in the lane further on is seen
## where the road bends as well. (In the streets a corner is taken at a crawl.)
func _look_round_the_bend(player: Node3D) -> void:
	_in_the_bend = false
	_face_the_bend()
	if _bend.is_empty():
		return
	var low := _bend[0]
	var high := _bend[0]
	for point in _bend:
		low = low.min(point)
		high = high.max(point)
	var there: Array = []
	for group: StringName in [ON_WHEELS, &"vehicle", &"npc", &"animal"]:
		there.append_array(Nearby.along(group, Vector3(low.x, 0.0, low.y), Vector3(high.x, 0.0, high.y), FOR_PEOPLE))
	if player and not player.in_a_seat():
		there.append(player)
	for other: Node3D in there:
		if other == _car or other == who or other == passing or other == shoulders or other == _beside or (other.is_in_group("animal") and not other.on_road()):
			continue
		var seen := round_the_bend(other)
		if seen.x < gap:
			gap = seen.x
			pace = seen.y
			who = other
			_in_the_bend = true


func _face_the_bend() -> void:
	_bend.clear()
	if not _car._on_road:
		return
	var from := Vector2(_at.x, _at.z)
	var passed := 0.0
	for point: Vector3 in _car._waypoints:
		var to := Vector2(point.x + _car._out.x, point.z + _car._out.z)
		if _bend.is_empty() and absf((to.x - _at.x) * -_fz + (to.y - _at.z) * _fx) > BENDS:
			_bend.append(from)
			_bend_from = passed
		if not _bend.is_empty():
			_bend.append(to)
		passed += from.distance_to(to)
		if passed > _far + _car._front:
			return
		from = to


## The free road to them along the bend (INF: not in the way there, or coming towards us in
## the other lane), and how fast they go our way.
func round_the_bend(other: Node3D) -> Vector2:
	if absf(other.global_position.y - _at.y) > 3.5:
		return Vector2(INF, 0.0)
	var on_foot := not other.has_method("moving")
	var long: float = BODY if on_foot else other.hull.size.z * 0.5
	var wide: float = FOR_PEOPLE if on_foot else other.hull.size.x * 0.5 + _car._half_wide + BESIDE
	var at := Vector2(other.global_position.x, other.global_position.z)
	var passed := _bend_from
	for k in range(1, _bend.size()):
		var nearest := Geometry2D.get_closest_point_to_segment(at, _bend[k - 1], _bend[k])
		if nearest.distance_to(at) < wide:
			var along := passed + _bend[k - 1].distance_to(nearest)
			var free: float = along - long - _car._front
			if along < 0.5 or free >= _far:
				return Vector2(INF, 0.0)
			var going: Vector3 = Vector3.ZERO if on_foot else other.moving()
			var theirs := Vector2(going.x, going.z).dot(_bend[k - 1].direction_to(_bend[k]))
			return Vector2(free if theirs > -0.5 else INF, theirs)
		passed += _bend[k - 1].distance_to(_bend[k])
	return Vector2(INF, 0.0)


## Something close in front: less road than it takes to stop with room to spare.
func blocked() -> bool:
	look()
	return gap < STANDS_OFF + 2.0 + _car.speed * 0.9


# --- How fast -----------------------------------------------------------------------------

## How fast they would go with the road to themselves.
func cruise(usual: float) -> float:
	usual *= 1.0 - Materials.wet * 0.12 - Materials.gloom * 0.13  # (on a wet road, and where they see less)
	if fright > 0.0:
		return usual * 1.7
	if rage > 0.0:
		return usual * 1.45
	return usual * pace_share * (float(looks["share"]) if _looks_for > 0.0 else 1.0)


## `wish`: as fast as the lane and the lights let it. Returns how fast to go with everyone
## else on the road. `red`: it is coming up to a red light, or waits at one.
func drive(wish: float, red: bool, delta: float) -> float:
	if at_red and not red:
		_dozes = late
	at_red = red
	fright = maxf(0.0, fright - delta)
	rage = maxf(0.0, rage - delta)
	_look_in -= delta
	if _look_in < 0.001:
		look()
	else:
		gap -= (_car.speed - pace) * delta
	if not is_instance_valid(who) or not who.is_inside_tree():
		who = null
		gap = INF
	_listen(delta)
	if not looks.is_empty():
		_look_for_the_way(delta)
	var out := wish
	if _dozes > 0.0:
		_dozes -= delta
		out = 0.0 if fright <= 0.0 else out
	if who and _car._impatient <= 0.0 and as_well() == null:
		out = minf(out, _behind(gap - _room_for_who(), pace, gap_share))
	elif who and not who.has_method("moving"):
		out = minf(out, EASES_THROUGH)
	out = _shoulder_aside(_go_round(out, wish, delta), delta)
	if holds:
		return 0.0
	if is_instance_valid(called_by):
		out = minf(out, _to_the_kerb())
	if _room_for > 0.0:
		_room_for -= delta
		out = minf(out, 0.0 if _siren_near else 3.0)
	_wait(out, delta)
	return out


## How far aside that is: as far as what is parked there leaves room, or all the way (at a
## bus stop, where nobody parks).
func over_to_kerb(all_the_way := false) -> float:
	var over: float = MAKES_ROOM + _car.lanes.in_by if all_the_way else minf(MAKES_ROOM, _car.lanes.room_beside(_car._under, _car._half_wide))
	return over * _car.lanes._side


## Over to the kerb beside whoever waved, and there it stands.
func _to_the_kerb() -> float:
	_face_ahead()
	var off := called_by.global_position - _at
	var along := off.x * _fx + off.z * _fz
	var far := Vector2(off.x, off.z).length()
	if passing == null and not _car._turning.is_empty() and not _car._turning[0]:
		aside = over_to_kerb(not _car.rounds.is_empty() and along < PULLS_UP)
	if along > 0.0:
		return _behind(along + STANDS_OFF, 0.0)
	return 0.0 if far < 14.0 else INF


## Whoever is about to back into a bay needs the road behind them.
func _room_for_who() -> float:
	return who.errand.room_behind() if who.is_in_group(ON_WHEELS) and who.errand else 0.0


## Every so often they slow down: was it here?
func _look_for_the_way(delta: float) -> void:
	_looks_in -= delta
	_looks_for -= delta
	if _looks_in <= 0.0:
		_looks_in = float(looks["every"])
		_looks_for = float(looks["seconds"])


## Honked at, by whoever waits behind them: they look up.
func wake() -> void:
	if _dozes > 0.0:
		_dozes = minf(_dozes, 0.35)


func dozing() -> bool:
	return _dozes > 0.0


## The speed that keeps the right distance to someone `free` metres ahead going `their` way.
static func _behind(free: float, their: float, share := 1.0) -> float:
	var going := maxf(their, 0.0)
	var left := free - STANDS_OFF * minf(share, 1.0) - FOLLOWS * share * going
	if left <= 0.0:
		return maxf(0.0, going + left * CLOSES)
	var out := going + minf(left * CLOSES, sqrt(2.0 * COUNTS_ON * left))
	return out if out > 0.25 else 0.0


## Standing behind someone: patience, and what comes after it.
func _wait(out: float, delta: float) -> void:
	if out > 0.3 or _car.speed > 0.5 or who == null or at_red or _car._stunned > 0.0 or _room_for > 0.0 or _mate_ahead():
		if _car.speed > 1.0:
			waited = 0.0
		return
	var first := _first_in_line()
	if first and first.is_in_group(BARRED):
		waited = 0.0
		return
	var before := waited
	waited += delta * (3.0 if _car._chasing() or _car.hurry else 1.0)
	_honk_in -= delta
	if floorf(waited / SEES_ROUND) > floorf(before / SEES_ROUND) and who.has_method("moving") and _car.turns_past(who, TURNS_BY):
		_beside = who
		return
	if waited > WAITS_ON_FOOT and not who.has_method("moving") and not (rage > 0.0 and _is_you(who)):
		_car._impatient = 2.0
		waited = WAITS_TRAFFIC
		return
	if (_car._chasing() or _car.hurry) and waited > WAITS and not who.has_method("moving"):
		# (A patrol car in a hurry pushes through, past its own officers getting out as well.)
		_car._impatient = 2.0
		waited = 0.0
		return
	if first == null or first == _car:
		# Everyone here waits for someone who waits for them: the one who has had enough goes.
		if waited > 1.5 + float(_own % 5) * 0.4:
			_car._impatient = 2.0
			waited = 0.0
		return
	if _honk_in <= 0.0 and waited > 1.5 and first.is_in_group("vehicle"):
		_honk_in = HONKS_EVERY * horn + float(_own % 4)
		_car.honk()
	if waited > 1.2 * patience and first.is_in_group(ON_WHEELS) and first.mind.dozing():
		_honk_in = HONKS_EVERY * horn
		_car.honk()
		first.mind.wake()
	if first.is_in_group(ON_WHEELS) and first.mind.at_red:
		waited = minf(waited, 1.0)
		return
	if waited > TURNS_AFTER:
		if _car.free_behind(1.5):
			_backing = true  # (and turns once it has the room: _go_round)
		else:
			_turn_back()
	if waited > GONE_AFTER and not _car.police and _car.is_in_group(_car.traffic.CARS) and _unseen():
		_car.traffic.retire(_car)


## Round and back the way it came, unless it is in a turn already.
func _turn_back() -> void:
	if not _car._turning.is_empty() and not _car._turning[0]:
		_car._turn_due = true


## Counts how long an empty car has held it up, waiting, backing off and trying again, and
## in the end drives on against it at a walk (TrafficCar._shoulder moves it over). At a red light
## as well, for that car will not drive at the green either: but only then is it moved.
func _shoulder_aside(out: float, delta: float) -> float:
	if shoulders == null:
		if _held_at.distance_to(_car.global_position) > HELD_UP_WITHIN:
			_held_at = _car.global_position
			_held_up = 0.0
		elif _bars() and _car.speed < 1.0 and _car._stunned <= 0.0 and not holds:
			_held_up += delta * (3.0 if _car._presses_on() else 1.0)
		if _held_up < SHOULDERS_AFTER or at_red or _bars() == null:
			return out
		if _car.turning_round():
			_car.rejoin()  # (on ahead, then)
			look()
			if _bars() == null:
				_held_up = 0.0
				return 0.0
		shoulders = _bars()
		_shouldered_for = 0.0
		passing = null
		aside = 0.0
		_backing = false
		look()
		return out
	_shouldered_for += 0.0 if at_red else delta
	var done := _shouldered_for > SHOULDERS_FOR or not is_instance_valid(shoulders) or not shoulders.is_inside_tree() or not _left_empty(shoulders)
	if not done and _shouldered_for > 1.0:
		_face_ahead()
		done = gap_to(shoulders) == INF and _car.clear_of(shoulders)
		if done and as_well():
			# (Past the one it had caught on, and the other one is what bars the way: that next.)
			shoulders = who
			_shouldered_for = 0.0
			look()
			return 0.0
	if done:
		shoulders = null
		_held_up = 0.0
		waited = 0.0
		return out
	return minf(out, SHOULDERS_AT * clampf(_car.mass / shoulders.mass, 0.4, 1.0))


## The empty car that keeps it where it is: ahead, or the one it caught on while going round it.
func _bars() -> Node3D:
	if who and _left_empty(who):
		return who
	return passing if is_instance_valid(passing) and _left_empty(passing) else null


## Another empty car close beside the one it shoulders, which bars the way as much: that goes over
## with it. (Two side by side, it leaned on the one and stopped for the other, by turns.)
func as_well() -> Node3D:
	return who if is_instance_valid(shoulders) and is_instance_valid(who) and gap < STANDS_OFF + 0.5 and _left_empty(who) else null


## A car, a van, a bus with nobody in it.
static func _left_empty(other: Node3D) -> bool:
	return other.is_in_group("vehicle") and other.driver == null and not other.water and not other.def.get("air", false) and other.dazed.is_empty()


## Two patrol cars after the same one: the second stays behind the first where that stopped.
func _mate_ahead() -> bool:
	return _car.police and who.is_in_group(ON_WHEELS) and who.police and who._stopped


## Whoever everyone in this queue waits for: the first who waits for nobody. Null when it
## goes round in a circle.
func _first_in_line() -> Node3D:
	var first := who
	for i in 8:
		if not first.is_in_group(ON_WHEELS) or first.mind.who == null or not is_instance_valid(first.mind.who):
			return first
		first = first.mind.who
		if first == _car:
			return null
	return first


func _unseen() -> bool:
	var camera := _car.get_viewport().get_camera_3d()
	return camera == null or camera.global_position.distance_to(_car.global_position) > UNSEEN


# --- Going round --------------------------------------------------------------------------

## Decides to go round whoever is ahead, and drives it. Returns how fast.
func _go_round(out: float, wish: float, delta: float) -> float:
	if _backing and (gap >= (BACKS_TO if waited < TURNS_AFTER else BACKS_TO_TURN) or not _car.free_behind(1.5)):
		_backing = false
		if waited > TURNS_AFTER:
			_turn_back()
	if passing == null:
		if _room_for <= 0.0 and called_by == null:
			aside = _car.errand.aside() if _car.errand else 0.0
		_tries_in -= delta
		if who and shoulders == null and _car._impatient <= 0.0 and _tries_in <= 0.0 and _fed_up(wish, delta):
			if _start_round():
				_passed_for = 0.0
			else:
				_tries_in = TRIES_EVERY
		return minf(out, 0.0) if _backing and passing == null else out
	_passed_for += delta
	if not is_instance_valid(passing) or not passing.is_inside_tree() or _passed_for > 14.0:
		passing = null
		return out
	_face_ahead()
	var off := passing.global_position - _at
	var along := off.x * _fx + off.z * _fz
	var long: float = passing.hull.size.z * 0.5 if passing.is_in_group(ON_WHEELS) or passing.is_in_group("vehicle") else BODY
	if along + long < -_car._rear - 0.8:
		passing = null
		# (Back in, unless the next one is standing right there: then on past that one.)
		var next := _first_ahead(-_car._aside, 9.0)
		if next and _start_round(next):
			_passed_for = 0.0
		return out
	# (A halt comes up before it can be past somebody who drives on beside it, and back in:
	# behind them again.)
	var theirs := pace_of(passing)
	if halts_in < along + long + _car._rear + PASS_CLEAR and theirs > 0.5:
		if along - long > _car._front + STANDS_OFF:
			passing = null
			aside = 0.0
		return minf(out, maxf(theirs - 2.0, 0.0))
	var free := gap_to(passing) if long > BODY else gap_to_person(passing)
	if free == INF:
		return minf(out, maxf(pace_of(passing) + 5.0, 5.0))
	# Not clear of it yet: no faster than it can swing out, and never into it.
	if free < 0.4:
		if _car.speed < 0.5 and _passed_for > 3.0:
			_backing = true
			passing = null
		return 0.0
	return minf(out, maxf(1.6, free * 0.8))


## Is it time to go round whoever is ahead?
func _fed_up(wish: float, delta: float) -> bool:
	if _backing or at_red or _in_the_bend or _car._turning.is_empty() or wish < 1.0 or _mate_ahead():
		return false  # (nor in a bend: one sees nobody coming there)
	if _car._turning[0] and waited < WAITS_TRAFFIC:
		return false  # (in a junction whoever is ahead is mostly gone in a moment)
	if rage > 0.0 and _is_you(who):
		return false  # (it is you they want)
	var theirs := pace
	if who.is_in_group(ON_WHEELS):
		if who.mind.at_red or who.mind.who != null and who.mind.waited < WAITS_TRAFFIC:
			return false  # (it waits its turn as we do)
		if who.errand and who.errand.stands():
			return waited > WAITS_CRAWLING
		if theirs < 0.5:
			return waited > WAITS_TRAFFIC * patience or _in_a_hurry()
	elif not who.is_in_group("vehicle"):
		return waited > WAITS_TRAFFIC  # (someone on foot who stands there and stands there)
	elif theirs < 0.5 and who.driver == null:
		return true
	elif theirs < 0.5:
		return waited > WAITS * patience or _in_a_hurry()
	if theirs < wish * CRAWLS and not (who.is_in_group(ON_WHEELS) and who.errand):
		_crawled += delta
		if _crawled > WAITS_CRAWLING * patience or _in_a_hurry():
			_crawled = 0.0
			return true
	return false


func _in_a_hurry() -> bool:
	return fright > 0.0 or rage > 0.0 or _car.siren_on()


static func pace_of(other: Node3D) -> float:
	return other.moving().length() if other.has_method("moving") else 0.0


## Swings out round `other`, on the side of the middle of the road, if that is free.
func _start_round(other := who) -> bool:
	if other == null:
		return false
	var off := other.global_position - _at
	var across := off.x * -_fz + off.z * _fx
	var on_foot := not other.has_method("moving")
	var long: float = BODY if on_foot else other.hull.size.z * 0.5
	var wide: float = 0.9 if on_foot else other.hull.size.x * 0.5
	if not on_foot:
		var basis := other.global_basis
		var end_on := absf(basis.z.x * _fx + basis.z.z * _fz)
		var side_on := absf(basis.x.x * _fx + basis.x.z * _fz)
		var turned := Vector2(long * end_on + wide * side_on, wide * end_on + long * side_on)
		long = turned.x
		wide = turned.y
	var side: float = -_car.lanes._side
	var over: float = across + side * (wide + _car._half_wide + PASSES_BY)
	if absf(_car._aside + over) > (PASS_MOST if waited < WAITS_ON_FOOT else PASS_WIDEST):
		return false
	var past := off.x * _fx + off.z * _fz + long
	var needs: float = past + _car._rear + PASS_CLEAR + pace_of(other) * 5.0
	if _car.straight_on() < past + 1.0 and waited < WAITS_TRAFFIC:
		return false
	# (Past them is not yet back in at the kerb; and whoever is on the move gets there as well,
	# or is out of the way by then.)
	var short: float = halts_in - (past - long * 2.0 - _car._front - STANDS_OFF)
	if needs > halts_in and (short < may_halt_short or pace_of(other) > 0.5):
		return false
	if not _free(over, needs, other):
		return false
	if gap < 3.0 and _car.speed < 0.5 and _car.free_behind(1.5) and not on_foot:
		_backing = true  # (too close to swing out: back a little first)
		return false
	passing = other
	aside = _car._aside + over
	return true


## Is the road `over` to the right free for `needs` metres, of all but the one gone round?
## Whoever comes the other way needs more, by how fast they come.
func _free(over: float, needs: float, but: Node3D) -> bool:
	var reach := needs + 26.0
	var end := _at + Vector3(_fx, 0.0, _fz) * reach
	for group: StringName in [ON_WHEELS, &"vehicle"]:
		for other: Node3D in Nearby.along(group, _at, end, 5.0):
			if other == _car or other == but:
				continue
			var free := gap_to(other, over, reach)
			if free == INF:
				continue
			var going: Vector3 = other.moving()
			var theirs := going.x * _fx + going.z * _fz
			if free < needs + maxf(0.0, -theirs) * 3.0:
				return false
	var player := _car.get_tree().get_first_node_in_group("player") as Node3D
	if player and not player.in_a_seat() and player != but and gap_to_person(player, over, needs) < INF:
		return false
	for person: Node3D in Nearby.along(&"npc", _at, end, 4.0):
		if person.global_position.y < 0.1 and gap_to_person(person, over, needs) < INF:
			return false
	return true


## The first vehicle within `reach` on the line `over` to the right.
func _first_ahead(over: float, reach: float) -> Node3D:
	var end := _at + Vector3(_fx, 0.0, _fz) * reach
	var first: Node3D = null
	var least := INF
	for group: StringName in [ON_WHEELS, &"vehicle"]:
		for other: Node3D in Nearby.along(group, _at, end, 5.0):
			var free := INF if other == _car else gap_to(other, over, reach)
			if free < least:
				least = free
				first = other
	return first


## True while it backs away from a car it stopped too close behind to go round.
func backing() -> bool:
	return _backing and passing == null


# --- Moods --------------------------------------------------------------------------------

## Three times a second: is there a siren to make room for?
func _listen(delta: float) -> void:
	_listen_in -= delta
	if _listen_in > 0.0:
		return
	_listen_in = 0.33
	if _car.siren_on():
		return
	for group: StringName in [ON_WHEELS, &"siren"]:
		for other: Node3D in Nearby.around(group, _car.global_position, HEARS_SIREN):
			if other == _car or not other.siren_on():
				continue
			_make_room(other if other.has_method("moving") else other.get_parent())


func _make_room(whose: Node3D) -> void:
	var off := whose.global_position - _car.global_position
	var far := Vector2(off.x, off.z).length()
	if far > HEARS_SIREN:
		return
	var forward: Vector3 = -_car.global_basis.z
	var going: Vector3 = whose.moving()
	var along := off.dot(forward)
	# From behind, our way: over to the kerb, and stop as it goes by. Coming the other way
	# or across: slow down, no more.
	if along < 2.0 and -whose.global_basis.z.dot(forward) > 0.5 and going.dot(forward) > 1.0 and absf(off.dot(_car.global_basis.x)) < 5.0:
		if _car.straight_on() < CLEARS_JUNCTION:
			return
		_room_for = 1.2
		_siren_near = far < 16.0
		if not _car._turning.is_empty() and not _car._turning[0]:
			passing = null
			aside = over_to_kerb()
	elif far < 20.0 and going.length() > 2.0 and along > 0.0:
		_room_for = 0.6
		_siren_near = false


## Shots near by, or into the car. True: they leave the car and run for it.
func scare(where: Vector3) -> bool:
	if _car.police:
		return false
	var off := where - _car.global_position
	var far := Vector2(off.x, off.z).length()
	if far > HEARS_SHOTS:
		return false
	fright = FRIGHT
	rage = 0.0
	var in_front := off.dot(-_car.global_basis.z) > 0.0
	if in_front and _car.lanes.lengths[_car._under] > 30.0:
		_car._turn_due = true
	return in_front and far < BAILS_OUT and _car.speed < 3.0 and gap < 8.0


## Somebody dented their car.
func anger() -> void:
	rage = RAGE
	waited = 0.0
