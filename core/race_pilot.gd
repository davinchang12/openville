extends RefCounted
## Whoever flies a rival's craft in a race through the air (core/race_plane.gd,
## core/race_helicopter.gd). They have the same three controls as you and nothing else: what the
## craft does with them is core/plane.gd's and core/helicopter.gd's business, near you and far from
## you. They know the line (core/race_course.gd), keep to a lane of their own beside it, and come to
## each bend as fast as their nerve lets them. Now and then they go wide, and sometimes that costs
## them a ring, which costs them the same as you.
##
## The same hands hold your own craft in its place until the start (core/races.gd).

const Course := preload("res://core/race_course.gd")
const Hand := preload("res://core/race_hand.gd")
const Aeroplane := preload("res://core/plane.gd")
const Helicopter := preload("res://core/helicopter.gd")

## How far from the middle of a ring somebody still goes through it (m).
const REACH := {"plane": 16.0, "helicopter": 12.0}
## Pulled round a bend by so much (m/s²) at most, and slower for one by so much.
const HOLDS := {"plane": 28.0, "helicopter": 9.0}
const BRAKES := 2.5
## They fly at a point of the line so far ahead of them (m): at least, at most.
const LOOKS := {"plane": Vector2(30.0, 80.0), "helicopter": Vector2(10.0, 50.0)}
## In formation until the start, so many times as fast as the slowest it flies level.
const FORMATION := 1.65
## How far off the line they keep, to the side and up or down (m).
const LANE := Vector2(2.0, 5.0)
const HIGH := 2.5
const DRIFTS := 14.0  # m/s, over to where they want to be
## Going wide: how far (m), for how long (s), and how often (Hand.SLIPS).
const WIDE := {"plane": Vector2(11.0, 25.0), "helicopter": Vector2(8.0, 16.0)}
const WIDE_FOR := Vector2(1.0, 2.0)
## This near to someone beside them they give way (m): each half of it, and all of it for you.
const BESIDE := 14.0
const ALONGSIDE := 24.0
## Well ahead of you they ease off: from so far on, all of it at so far (m).
const EASES_FROM := 60.0
const EASES_AT := 320.0
## So far off the line, or down, for so long (s), and they are put back on it.
const LOST := 150.0
const LOST_FOR := 2.5
const CRAWLS := 6.0

var craft: Node3D
var course: RefCounted
var called := ""
var nerve := 0.9
## The start has been given.
var going := false
var along := 0.0
## How far ahead of you they are (m).
var lead := 0.0
## Seconds it took them, once they are home.
var time := -1.0
## How many rings of the whole race they are past, and what those they missed cost (s).
var passed := 0
var owes := 0.0
## Everyone in the race, to keep out of the way of.
var others: Array = []

var _kind := "plane"
var _paces := PackedFloat32Array()
var _dice := RandomNumberGenerator.new()
var _lane := 0.0
var _high := 0.0
var _aside := 0.0
var _up := 0.0
var _gives := 0.0
var _height := 0.0
var _slip_in := 5.0
var _slip_for := 0.0
var _slip_to := 0.0
var _was := Vector3.ZERO
var _lost_for := 0.0


## rival: {name, look, nerve}. The craft is put in the air, so far along and so far to the side.
func take(p_craft: Node3D, p_course: RefCounted, rival: Dictionary, dice: int, p_along: float, p_aside: float) -> void:
	called = String(rival["name"])
	nerve = float(rival.get("nerve", 0.9))
	_dice.seed = dice
	_lane = (signf(p_aside) if p_aside != 0.0 else 1.0) * _dice.randf_range(LANE.x, LANE.y)
	_high = _dice.randf_range(-HIGH, HIGH)
	_slip_in = _dice.randf_range(4.0, Hand.SLIPS.y)
	hold(p_craft, p_course, p_along, p_aside)
	craft.crewed = true
	craft.remove_from_group("interactable")
	Hand.sit(craft, rival.get("look", {}))
	_paces = paces_of(craft, course, nerve)


## In its place among the others until the start.
func hold(p_craft: Node3D, p_course: RefCounted, p_along: float, p_aside: float) -> void:
	craft = p_craft
	course = p_course
	along = p_along
	_aside = p_aside
	_kind = "plane" if craft.def.has("plane") else "helicopter"
	craft.pilot = self
	launch(craft, course.place(along, _aside), formation(craft))
	_height = craft.global_position.y
	_was = craft.global_position


## How fast it goes while it waits for the start: a helicopter hangs there.
static func formation(what: Node3D) -> float:
	return float(what.def["plane"]["stall"]) * FORMATION if what.def.has("plane") else 0.0


## In the air there, going so fast the way it is turned.
static func launch(what: Node3D, spot: Transform3D, pace: float) -> void:
	what.global_transform = spot
	if what.def.has("plane"):
		what._launch(pace, 0.7)
	else:
		what.velocity = -spot.basis.z * pace
		what.spin = 1.0
		what.lean = Vector2.ZERO
		what.turning = 0.0
		what.landed = false
	what.speed = pace


## How fast each point of a course can be flown by somebody with so much nerve. (Whoever flies.)
static func paces_of(what: Node3D, way: RefCounted, nerves: float) -> PackedFloat32Array:
	var kind := "plane" if what.def.has("plane") else "helicopter"
	return way.paces(float(HOLDS[kind]) * nerves, 9.0, BRAKES, float(what.def["max_speed"]) * lerpf(0.8, 1.0, nerves))


## The three controls to fly along a line, so far to the side of it and so far over it, as fast as
## `wish`. For a plane the stick aside, the stick back and the lever, for a helicopter its turn,
## ahead and up. (Whoever flies.)
static func steer(what: Node3D, way: RefCounted, metres: float, to_side: float, to_high: float, wish: float) -> Vector3:
	var winged: bool = what.def.has("plane")
	var going_: Vector3 = what.velocity
	var flat := Vector2(going_.x, going_.z).length()
	var pace := maxf(going_.length() if winged else flat, 0.1)
	var looks: Vector2 = LOOKS["plane" if winged else "helicopter"]
	var reach := clampf(pace * 1.25 if winged else 4.0 + pace, looks.x, looks.y)
	var to: Vector3 = way.beside(metres + reach, to_side) + Vector3.UP * to_high - what.global_position
	var level := maxf(Vector2(to.x, to.z).length(), 1.0)
	var faces: float = atan2(-going_.x, -going_.z) if winged else what.rotation.y
	var wrong := wrapf(atan2(-to.x, -to.z) - faces, -PI, PI)
	var behind := absf(wrong) > 1.4
	if winged:
		# (The bank that bends its way through that point, and the nose to where it lies.)
		var bank := signf(wrong) * Aeroplane.MOST_BANK if behind else atan(2.0 * pace * pace * sin(wrong) / (level * Aeroplane.GRAVITY))
		var climbs := asin(clampf(going_.y / pace, -1.0, 1.0))
		var back := clampf((clampf(atan2(to.y, level), -0.5, 0.42) - climbs) * 2.2, -0.5, 0.75)
		if pace < what.stall * 1.15:
			back = minf(back, 0.1)
		return Vector3(clampf(-bank / Aeroplane.MOST_BANK, -1.0, 1.0), back, 1.0 if pace < wish else -1.0)
	var turns := minf(Helicopter.TURN, Helicopter.GRAVITY * tan(Helicopter.MOST_ASIDE) / pace)
	var turn := signf(wrong) if behind else clampf(2.0 * maxf(pace, 6.0) * sin(wrong) / (level * turns), -1.0, 1.0)
	var ahead := 0.0 if behind else clampf((wish - pace) * 0.25, -1.0, 1.0)
	if not behind and ahead >= 0.0:
		ahead = maxf(ahead, 0.06)  # (letting go of it altogether it would lean back)
	var climb := to.y / level * maxf(pace, 8.0)
	return Vector3(turn, ahead, clampf(climb / (Helicopter.CLIMB if climb > 0.0 else Helicopter.SINK), -1.0, 1.0))


## What the craft asks its pilot for, every step.
func hands(_craft: Node3D) -> Vector3:
	if not going and time < 0.0:
		if _kind == "plane":
			return steer(craft, course, along, _aside, 0.0, formation(craft))
		var wrong := wrapf(course.place(along).basis.get_euler().y - craft.rotation.y, -PI, PI)
		return Vector3(clampf(wrong, -1.0, 1.0), 0.0, clampf((_height - craft.global_position.y) * 0.4, -1.0, 1.0))
	if time >= 0.0 or home():  # (on and away, a little higher all the time)
		return Vector3(0.0, 0.1, 0.0) if _kind == "plane" else Vector3(0.0, 0.6, 0.25)
	return steer(craft, course, along, _aside + _gives, _up, want())


## How fast they want to go now.
func want() -> float:
	var most: float = course.pace_at(_paces, along + craft.speed * 0.3)
	return most * (1.0 - Hand.EASES * clampf(inverse_lerp(EASES_FROM, EASES_AT, lead), 0.0, 1.0))


## Through the last ring, or past it.
func home() -> bool:
	return passed >= course.gates.size() * course.laps


## Before the craft moves.
func mind(delta: float) -> void:
	if not going or home():
		return
	_slip_in -= delta
	_slip_for -= delta
	if _slip_in <= 0.0:
		_slip_in = lerpf(Hand.SLIPS.x, Hand.SLIPS.y, clampf((nerve - 0.75) * 4.0, 0.0, 1.0)) * _dice.randf_range(0.6, 1.4)
		_slip_for = _dice.randf_range(WIDE_FOR.x, WIDE_FOR.y)
		var wide: Vector2 = WIDE[_kind]
		_slip_to = _dice.randf_range(wide.x, wide.y) * (-1.0 if _dice.randf() < 0.5 else 1.0)
	_aside = move_toward(_aside, _lane + (_slip_to if _slip_for > 0.0 else 0.0), DRIFTS * delta)
	_up = move_toward(_up, _high, 2.0 * delta)
	_gives = move_toward(_gives, _room_to_give(), DRIFTS * delta)


## How far they move over for whoever is beside them.
func _room_to_give() -> float:
	var way: Vector3 = course.ahead(along)
	var right := Vector3(-way.z, 0.0, way.x)
	var out := 0.0
	for other: Variant in others:
		if not is_instance_valid(other) or other == craft:
			continue
		var to: Vector3 = other.global_position - craft.global_position
		if absf(way.dot(to)) > ALONGSIDE or absf(to.y) > BESIDE:
			continue
		var side := right.dot(to)
		if absf(side) < BESIDE:
			var yours: bool = other.driver != null
			out -= (signf(side) if side != 0.0 else 1.0) * (BESIDE - absf(side)) * (1.0 if yours else 0.5)
	return clampf(out, -BESIDE, BESIDE)


## After it has moved.
func moved(delta: float) -> void:
	var here := craft.global_position
	along = course.along(here, along, 80.0)
	if going and not home():
		var gate: float = course.gate_at(passed)
		if course.crossed(gate, _was, here) <= REACH[_kind]:
			passed += 1
		elif course.missed(gate, here, along):
			passed += 1
			owes += Course.MISSED
		_find_the_way(delta)
	_was = craft.global_position


## Down, stopped by something or far off: back on the line, as fast as they would be there.
func _find_the_way(delta: float) -> void:
	var there: Vector3 = course.at(along)
	var lost: bool = craft.landed or craft.fallen or craft.velocity.length() < CRAWLS or there.distance_to(craft.global_position) > LOST
	_lost_for = _lost_for + delta if lost else 0.0
	if _lost_for < LOST_FOR:
		return
	_lost_for = 0.0
	craft.fallen = false
	_aside = _lane
	launch(craft, course.place(along, _lane).translated(Vector3.UP * _high), maxf(formation(craft), 12.0))


## They look after what they fly: dented, never out of the race.
func dented(health: float, amount: float) -> float:
	return maxf(minf(health, 45.0), health - amount * 0.5)
