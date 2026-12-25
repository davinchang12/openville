extends RefCounted
## The way round what stands between two places that are not far from each other: through the
## gap between two sheds, out of a yard and in at the next one. core/ways.gd knows the
## streets; this looks for itself, a few places a frame (`look`), on a lattice of steps from
## where somebody stands towards where they want to be, and asks of each step whether it can
## be walked.

## A step of the lattice, never further from the start than this (m), and at most so many places
## looked at before it is given up.
const STEP := 1.6
const FAR := 45.0
const MOST := 700
## No higher up or down in one step than this (m).
const CLIMBS := 0.9
const AROUND: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(1, -1)]

var from: Vector3
var to: Vector3
var done := false
## From the first step to beside `to`. Empty: there is no way, or it has not been found yet.
var line: Array[Vector3] = []

var _clear: Callable
var _ground: Callable
var _at := {}  # cell -> the place there
var _before := {}  # cell -> the one it is reached from
var _cost := {}  # cell -> metres walked to it
var _next := {}  # metres in all, at least (whole ones) -> cells
var _seen := {}


## clear: can somebody walk from one place straight to another (two places -> bool)? ground:
## how high it is there (a place -> m), or NAN where nobody walks.
func _init(p_from: Vector3, p_to: Vector3, clear: Callable, ground: Callable) -> void:
	from = p_from
	to = p_to
	_clear = clear
	_ground = ground
	_at[Vector2i.ZERO] = from
	_cost[Vector2i.ZERO] = 0.0
	_put(Vector2i.ZERO)


## So many places more. True: it has an answer.
func look(places: int) -> bool:
	for n in places:
		if done:
			break
		if _next.is_empty() or _seen.size() >= MOST:
			done = true
			break
		_look_from(_first())
	return done


func _put(cell: Vector2i) -> void:
	var metres := floori(_cost[cell] + _at[cell].distance_to(to))
	if not _next.has(metres):
		_next[metres] = [] as Array[Vector2i]
	_next[metres].append(cell)


func _first() -> Vector2i:
	var least: int = _next.keys().min()
	var cell: Vector2i = _next[least].pop_back()
	if _next[least].is_empty():
		_next.erase(least)
	return cell


func _look_from(cell: Vector2i) -> void:
	if _seen.has(cell):
		return
	_seen[cell] = true
	var here: Vector3 = _at[cell]
	if _clear.call(here, to):
		_found(cell)
		return
	for way in AROUND:
		var other := cell + way
		if _seen.has(other):
			continue
		var cost: float = _cost[cell] + STEP * way.length()
		if cost >= float(_cost.get(other, INF)):
			continue
		var there := from + Vector3(other.x, 0.0, other.y) * STEP
		there.y = _ground.call(Vector3(there.x, here.y, there.z))
		if is_nan(there.y) or absf(there.y - here.y) > CLIMBS or from.distance_to(there) > FAR or not _clear.call(here, there):
			continue
		_at[other] = there
		_cost[other] = cost
		_before[other] = cell
		_put(other)


## Straight from one place to the furthest that can be walked to, rather than step by step.
func _found(cell: Vector2i) -> void:
	done = true
	var steps: Array[Vector3] = [to, _at[cell]]
	while _before.has(cell):
		cell = _before[cell]
		steps.append(_at[cell])
	steps.reverse()
	var k := 0
	while k < steps.size() - 1:
		var far := k + 1
		while far + 1 < steps.size() and _clear.call(steps[k], steps[far + 1]):
			far += 1
		line.append(steps[far])
		k = far
