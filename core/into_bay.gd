extends RefCounted
## The way between a lane and a bay at its kerb, as a car is driven along it: one lock of the wheel,
## straight on, the other lock. What follows that line is the middle of the rear axle, as it does on
## any car that steers with its front wheels, so nothing slides sideways. It is one way whichever
## end it is driven from: out forwards, in backwards (`ahead` = 1: it comes to the lane further on
## than the bay), or in forwards, where the bay behind is free too (`ahead` = -1).
##
## Between two parked cars there is less room than the way out needs, so whoever gets out backs up
## to the one behind first, and whoever has backed in ends by pulling forward to the middle: `back`.

## How far the rear axle is behind the middle, of a car's length.
const AXLE := 0.28
## The tightest a car turns there (m, its rear axle), and no wider than it has to be.
const TIGHTEST := 4.2
const WIDEST := 7.5
## The furthest it stands across the road on its way (rad).
const ACROSS := 0.72
## A bay's middle to the bumper of a car in the next one (m), what is left between two bumpers and
## what is left of the turn past them.
const NEXT_CAR := 3.7
const BUMPERS := 0.4
const MARGIN := 0.3
## How far a bay may be from its lane, middle to middle (m).
const OUT := Vector2(1.8, 6.5)

var at: Transform3D  # the car as it stands in the bay
var back := 0.0
var ahead := 1.0
## How long the way is without the bit back and forth in the bay (m).
var long := 0.0
## How far on along the lane it meets it, from the bay's middle (m; less than 0: before it).
var meets := 0.0

var _way := Vector3.FORWARD  # the lane's
var _to_road := Vector3.RIGHT
var _across := 0.0
var _tight := TIGHTEST
var _turn := 0.0
var _straight := 0.0
var _axle := 1.2
var _askew := 0.0  # the bay's own yaw against the lane's


## `bay`: how the car stands (or is to stand) there. `beside`: the point of the lane beside it, `way`
## the lane's direction. `hull`: the car's. `crowded`: a car stands in the next bay on, and
## `p_ahead` as above. Null: there is no getting in or out there.
static func between(bay: Transform3D, beside: Vector3, way: Vector3, hull: AABB, crowded: bool, p_ahead := 1.0) -> RefCounted:
	var out: RefCounted = new()
	return out if out._lay(bay, beside, way, hull, crowded, p_ahead) else null


func _lay(bay: Transform3D, beside: Vector3, way: Vector3, hull: AABB, crowded: bool, p_ahead: float) -> bool:
	at = bay
	ahead = p_ahead
	_way = Vector3(way.x, 0.0, way.z).normalized()
	var over := Vector3(beside.x - bay.origin.x, 0.0, beside.z - bay.origin.z)
	over -= _way * over.dot(_way)
	_across = over.length()
	if _across < OUT.x or _across > OUT.y:
		return false
	_to_road = over / _across
	var half := hull.size.z * 0.5
	var wide := hull.size.x * 0.5
	_axle = hull.size.z * AXLE
	_tight = WIDEST
	if crowded and ahead > 0.0:
		back = clampf(NEXT_CAR - half - BUMPERS, 0.0, 1.1)
		# (The corner of its nose goes round the middle of the turn inside the corner of the one ahead.)
		var nose := _axle + half
		var theirs := NEXT_CAR + back + _axle
		_tight = minf(WIDEST, (theirs * theirs - nose * nose) / (4.0 * maxf(wide, 0.9)) - MARGIN)
		if _tight < TIGHTEST:
			return false
	_turn = acos(clampf(1.0 - _across / (2.0 * _tight), -1.0, 1.0))
	if _turn > ACROSS:
		_turn = ACROSS
		_straight = (_across - 2.0 * _tight * (1.0 - cos(_turn))) / sin(_turn)
	long = 2.0 * _tight * _turn + _straight
	meets = ahead * (2.0 * _tight * sin(_turn) + _straight * cos(_turn)) - back
	_askew = angle_difference(atan2(-_way.x, -_way.z), bay.basis.get_euler().y)
	return true


## Where the car is `so_far` along the way from the bay to the lane (0 to `long`).
func pose(so_far: float) -> Transform3D:
	var arc := _tight * _turn
	var x := 0.0
	var y := 0.0
	var turned := 0.0
	if so_far <= arc:
		turned = maxf(so_far, 0.0) / _tight
		x = _tight * sin(turned)
		y = _tight * (1.0 - cos(turned))
	elif so_far < arc + _straight:
		turned = _turn
		x = _tight * sin(_turn) + (so_far - arc) * cos(_turn)
		y = _tight * (1.0 - cos(_turn)) + (so_far - arc) * sin(_turn)
	else:
		turned = maxf(long - so_far, 0.0) / _tight
		x = absf(meets + back) - _tight * sin(turned)
		y = _across - _tight * (1.0 - cos(turned))
	var nose := _way * cos(turned) + _to_road * sin(turned) * ahead
	var askew := _askew * (1.0 - clampf(so_far / long, 0.0, 1.0))
	var axle := at.origin - _way * (_axle + back) + _way * x * ahead + _to_road * y
	return Transform3D(Basis(Vector3.UP, atan2(-nose.x, -nose.z) + askew), axle + nose * _axle)


## Where it is in the bay, so far back from the middle of it.
func shuffled(by: float) -> Transform3D:
	return Transform3D(at.basis, at.origin - _way * by)
