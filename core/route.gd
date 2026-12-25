extends Node
## The way to where you are going, as the maps draw it: one goal, the line still ahead of
## you, and how many metres of it are left.
##
## In a race it is the next gate, by the course (core/races.gd), and nothing else. Otherwise
## the goal is a place you marked on the phone's map (`mark`, kept in the save), or where
## the mission, job or fare you took on goes next (their `goal()`). The one that came last leads;
## when it is done the other is back. At the wheel the way is asked of the lanes, so it
## keeps to the side of the road and to one-way lanes; on foot, of the ways on foot, which
## know the bridges and the pier. In a boat, or where the roads are further off than the
## place itself, it is a straight line (`direct`).
##
## On foot, where a train or a bus is faster than walking there, it is offered (`ride`,
## core/ride_plan.gd). Taken, the line goes to where it stops, and once you are aboard from
## where you get off.
##
## What you have passed goes. Off the line for `ASTRAY_SECONDS`, the way is asked again
## from where you are.

## Another goal, another line, or none any more.
signal changed

const RidePlan := preload("res://core/ride_plan.gd")

enum Kind { NONE, WAYPOINT, JOB, FARE, MISSION, RACE }
enum By { FOOT, WHEELS, BOAT }

## How often where you are is looked at (s).
const EVERY := 0.1
## Further from the line than this is off it (m), and how long until the way is asked anew.
const ASTRAY := {By.FOOT: 26.0, By.WHEELS: 16.0, By.BOAT: 60.0}
const ASTRAY_SECONDS := 1.2
## This near a waypoint you are there (m).
const ARRIVE := {By.FOOT: 8.0, By.WHEELS: 16.0, By.BOAT: 25.0}
## A waypoint no further than this from the road's side is reached at the end of the line
## (the middle of a block of houses, say).
const BESIDE := 45.0
## How much of the line is looked at for where you are on it (m).
const AHEAD := 120.0
## What is offered is looked at again this often (s): the next one is another one.
const LOOKS_AGAIN := 5.0
## Corners of a way on foot are drawn round from this far before them (m).
const CORNER := 6.0

var kind := Kind.NONE
var goal := Vector3.INF
## The points still ahead: the first is where you are on the line, the last where it ends
## (beside the goal, where the goal is off the road).
var ahead := PackedVector3Array()
## Metres left: along the line, and from its end to the goal.
var metres := 0.0
## A straight line, not a way along the roads.
var direct := false
## The place you marked, or Vector3.INF.
var waypoint := Vector3.INF
## The train or bus that is faster than walking (core/ride_plan.gd: `best`). Empty: none.
var ride := {}
## That is how you go.
var by_ride := false
var world: Node

var _by := By.FOOT
var _on_errand := false
var _mark_leads := true
var _off_road := 0.0
var _astray := 0.0
var _wait := 0.0
var _looks_in := 0.0
var _walk := 0.0  # all the way on foot (m)
var _aboard := false
var _told := false


func setup(p_world: Node) -> void:
	world = p_world


## Marks a place to go to, or with Vector3.INF none.
func mark(at: Vector3) -> void:
	waypoint = at
	_mark_leads = true
	follow(0.0)
	changed.emit()


## By the train or bus that is offered, or on foot after all.
func take_ride(on: bool) -> void:
	by_ride = on and not ride.is_empty()
	if kind != Kind.NONE:
		plan(world.player.global_position)


func _process(delta: float) -> void:
	_wait += delta
	if _wait >= EVERY:
		follow(_wait)
		_wait = 0.0


## Looks at where you are and where you are going, `seconds` after the last time.
func follow(seconds: float) -> void:
	var led_to := goal
	_choose()
	if kind == Kind.NONE:
		if led_to != Vector3.INF:
			_drop_line()
		return
	var player: Node3D = world.player
	var by := By.FOOT
	if player.vehicle:
		by = By.BOAT if player.vehicle.get("water") or player.vehicle.def.get("air", false) else By.WHEELS
	var at: Vector3 = player.vehicle.global_position if player.vehicle else player.global_position
	if by != _by or ahead.is_empty() or led_to.distance_to(goal) > 1.0:
		_by = by
		if not _aboard or led_to.distance_to(goal) > 1.0:
			by_ride = false
		plan(at)
		return
	if by_ride and _ridden():
		return
	_looks_in -= seconds
	if _looks_in <= 0.0 and not by_ride and by == By.FOOT:
		_offer(at)
	var off := _pass(at)
	_astray = _astray + seconds if off > ASTRAY[by] else 0.0
	if kind == Kind.WAYPOINT and _is_there(at):
		waypoint = Vector3.INF
		GameState.notify(Content.t("route_arrived"))
		follow(0.0)
	elif _astray >= ASTRAY_SECONDS:
		plan(at)


## Where the ride you took has you: before it, on it (the line is what is left after it, and at
## your stop you are told), or off it again. True: the line stays as it is.
func _ridden() -> bool:
	var transit: Node = world.systems["transit"]
	if transit.riding != _aboard:
		_aboard = transit.riding
		_told = false
		if not _aboard or transit.service != ride["service"]:
			by_ride = false
		plan(world.player.global_position)
		return true
	if not _aboard:
		return false
	if not _told and ride["service"].open_at(transit.unit) == ride["to"]:
		_told = true
		GameState.notify(Content.t("ride_off_here", [ride["service"].stop_name(ride["to"])]))
	return true


## Is there anything faster than walking?
func _offer(from: Vector3) -> void:
	_looks_in = LOOKS_AGAIN
	var had := ride
	ride = {}
	if _by == By.FOOT and kind != Kind.RACE and kind != Kind.NONE and not world.systems["transit"].riding:
		ride = RidePlan.best(world, from, goal, _walk, world.player.WALK_SPEED)
	if had != ride:
		changed.emit()


## Asks for the way from here.
func plan(from: Vector3) -> void:
	_astray = 0.0
	if by_ride:
		if _aboard:
			from = ride["off"]
			_line_to(from, goal)
		else:
			_line_to(from, ride["at"])
		return
	_line_to(from, goal)
	_walk = metres
	_offer(from)


func _line_to(from: Vector3, to: Vector3) -> void:
	var line := PackedVector3Array()
	if kind == Kind.RACE:
		line = world.systems["races"].way_ahead()
	elif _by == By.WHEELS:
		line = world.lanes.route(world.lanes.lane_for(from, -world.player.vehicle.global_transform.basis.z), from, to)
	elif _by == By.FOOT:
		line = _by_the_street(from, world.ways_on_foot.route(from, to), to)
	direct = line.is_empty() or _flat(from, to) <= _flat(from, line[0]) + _flat(line[line.size() - 1], to)
	if direct:
		line = PackedVector3Array([to])
	line.insert(0, from)
	ahead = line if direct or _by == By.WHEELS else _round(line)
	_off_road = _flat(ahead[ahead.size() - 1], to)
	metres = _off_road
	for k in range(1, ahead.size()):
		metres += ahead[k - 1].distance_to(ahead[k])
	changed.emit()


## Which goal leads: a job or fare just taken on, or the place marked since.
func _choose() -> void:
	var races: Node = world.systems.get("races")
	if races and races.goal() != Vector3.INF:
		kind = Kind.RACE
		goal = races.goal()
		return
	var fare: Vector3 = world.taxi_fares.goal()
	var job: Vector3 = world.jobs.goal()
	var missions: Node = world.systems.get("missions")
	var to_do: Node = (missions.run if missions.run else missions.guest) if missions else null
	var mission: Vector3 = to_do.goal() if to_do else Vector3.INF
	var errand := mission if mission != Vector3.INF else fare if fare != Vector3.INF else job
	if errand == Vector3.INF:
		_mark_leads = true
	elif not _on_errand:
		_mark_leads = false
	_on_errand = errand != Vector3.INF
	if waypoint != Vector3.INF and _mark_leads:
		kind = Kind.WAYPOINT
		goal = waypoint
	elif _on_errand:
		kind = Kind.MISSION if mission != Vector3.INF else Kind.FARE if fare != Vector3.INF else Kind.JOB
		goal = errand
	else:
		kind = Kind.NONE
		goal = Vector3.INF


func _drop_line() -> void:
	ride = {}
	by_ride = false
	_aboard = false
	ahead = PackedVector3Array()
	metres = 0.0
	direct = false
	_astray = 0.0
	changed.emit()


## Takes what you have passed off the line. Returns how far from it you are (m).
func _pass(at: Vector3) -> float:
	var least := INF
	var on := 0
	var here := ahead[0]
	var looked := 0.0
	for k in range(1, ahead.size()):
		var near := _nearest(at, ahead[k - 1], ahead[k])
		var gap := _flat(at, near)
		if gap < least:
			least = gap
			on = k
			here = near
		looked += ahead[k - 1].distance_to(ahead[k])
		if looked > AHEAD:
			break
	if on == 0:
		return _flat(at, here)
	for k in range(1, on):
		metres -= ahead[k - 1].distance_to(ahead[k])
	metres -= ahead[on - 1].distance_to(here)
	if on > 1:
		ahead = ahead.slice(on - 1)
	ahead[0] = here
	return least


func _is_there(at: Vector3) -> bool:
	if by_ride:
		return false
	return _flat(at, goal) < ARRIVE[_by] or (_off_road < BESIDE and metres - _off_road < ARRIVE[_by] and _flat(at, ahead[ahead.size() - 1]) < ARRIVE[_by])


## A way on foot goes from crossing to crossing: here from beside where you stand in the
## street, not from the crossing behind you, and to beside the goal: not past it, nor only to
## the corner of its street.
func _by_the_street(from: Vector3, line: PackedVector3Array, to: Vector3) -> PackedVector3Array:
	var last := line.size() - 1
	if last > 0:
		var start := _nearest(from, line[0], line[1])
		var corner := line[last]
		var beside := _nearest(to, corner, line[last - 1])
		var round_it := false
		for next in world.ways_on_foot.next_to(corner):
			var there := _nearest(to, corner, next)
			if _flat(there, to) < _flat(beside, to) - 0.5:
				beside = there
				round_it = true
		if round_it:
			line.append(beside)
		else:
			line[last] = beside
		line[0] = start
	return line


## The line with its corners rounded.
static func _round(line: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array([line[0]])
	for k in range(1, line.size() - 1):
		var corner := line[k]
		var before := line[k - 1] - corner
		var after := line[k + 1] - corner
		if before.normalized().dot(after.normalized()) < -0.95:  # (nearly straight on)
			out.append(corner)
			continue
		var a := corner + before.normalized() * minf(CORNER, before.length() * 0.5)
		var b := corner + after.normalized() * minf(CORNER, after.length() * 0.5)
		for step in 5:
			var t := step / 4.0
			out.append(a.lerp(corner, t).lerp(corner.lerp(b, t), t))
	out.append(line[line.size() - 1])
	return out


## The point of a stretch nearest a place, across the ground.
static func _nearest(place: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var along := Vector2(b.x - a.x, b.z - a.z)
	if along.length_squared() < 0.0001:
		return a
	return a.lerp(b, clampf(Vector2(place.x - a.x, place.z - a.z).dot(along) / along.length_squared(), 0.0, 1.0))


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
