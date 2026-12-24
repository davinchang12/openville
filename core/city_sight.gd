extends RefCounted
## Which blocks of the city the houses round you hide. Those need not be there in full: what
## stands in for them from afar does (core/city_stream.gd), so where this is wrong for a
## moment there is a plain house and never a hole. A desktop's engine finds out by itself what
## lies behind what, a browser's does not: down a street every block as far as they are built
## was drawn behind the first.
##
## Round the eye lie RAYS wedges. Of each is kept how steeply you must look up in it to see
## over the walls nearer than NEAR. A block farther off than that whose highest point is lower
## in every wedge it lies in cannot be seen. One pass takes a few pictures, a few blocks at
## each.

const CityLots := preload("res://core/city_lots.gd")
const Buildings := preload("res://core/city_buildings.gd")

const RAYS := 120
const WEDGE := TAU / RAYS
## What is nearer than this (m) hides, and is itself always there in full; what is farther can
## be hidden. (So no wall is ever taken to hide what stands before it, and round the next
## corner the houses are there as you pass it.)
const NEAR := 40.0
const BLOCKS_AT_ONCE := 3
## A new pass once the eye has moved this far (m); farther than JUMP it is made in one go.
const MOVED := 1.5
const JUMP := 12.0
## Above the roofs nothing hides anything (m).
const HIGH_UP := 45.0
## What stands on a roof (m).
const ON_TOP := 3.0

var _lots: CityLots
var _walls := {}  # block's number -> PackedVector3Array, two points for each wall: x, how high, z
var _tops := PackedFloat32Array()
var _ways := PackedVector2Array()  # along the edge of each wedge
var _over := PackedFloat32Array()
var _eye := Vector3.INF
var _todo: Array[int] = []
var _asked := false  # a pass is under way


func _init(lots: CityLots) -> void:
	_lots = lots
	_over.resize(RAYS)
	for k in RAYS + 1:
		_ways.append(Vector2.from_angle(k * WEDGE))
	for b in lots.by_number:
		var top := 9.0  # (a palm)
		for lot: Dictionary in b["lots"]:
			top = maxf(top, float(lot["tall"]) + ON_TOP)
		_tops.append(top)


## A few blocks more of the pass there is, or of a new one if the eye has moved. True when one
## is done, and hides() has something new to say. off: how far a block is, func(number, at).
func look(eye: Vector3, off: Callable) -> bool:
	var moved := eye.distance_to(_eye) if _eye != Vector3.INF else INF
	if not _asked or moved > JUMP:
		if moved < MOVED:
			return false
		_begin(eye, off)
	for k in _todo.size() if moved > JUMP else mini(BLOCKS_AT_ONCE, _todo.size()):
		_pass(_walls_of(_todo.pop_back()))
	_asked = not _todo.is_empty()
	return not _asked


## Looks anew however little the eye moves.
func forget() -> void:
	_eye = Vector3.INF
	_asked = false


## Cannot be seen from where the last pass was made.
func hides(number: int, off: float) -> bool:
	if off < NEAR or _eye.y > HIGH_UP:
		return false
	var at := Vector2(_eye.x, _eye.z)
	var steep := (_tops[number] - _eye.y) / off
	var quad: PackedVector2Array = _lots.by_number[number]["quad"]
	var toward := (quad[0] + quad[2]) * 0.5 - at
	var least := 0.0
	var most := 0.0
	for corner in quad:
		var turn := toward.angle_to(corner - at)
		least = minf(least, turn)
		most = maxf(most, turn)
	# (A wedge more on each side: the eye has moved on since.)
	var middle := toward.angle()
	for k in range(floori((middle + least) / WEDGE) - 1, floori((middle + most) / WEDGE) + 2):
		if _over[posmod(k, RAYS)] < steep:
			return false
	return true


func _begin(eye: Vector3, off: Callable) -> void:
	_eye = eye
	_over.fill(-INF)
	_todo.clear()
	if eye.y > HIGH_UP:
		return
	for number in _tops.size():
		if off.call(number, eye) < NEAR:
			_todo.append(number)


func _pass(walls: PackedVector3Array) -> void:
	var at := Vector2(_eye.x, _eye.z)
	for i in range(0, walls.size(), 2):
		var up := walls[i].y - _eye.y
		if up <= 0.0:
			continue
		var a := Vector2(walls[i].x, walls[i].z) - at
		var b := Vector2(walls[i + 1].x, walls[i + 1].z) - at
		if a.cross(b) < 0.0:
			var swap := a
			a = b
			b = swap
		var begins := a.angle()
		var along := b - a
		var off_line := a.cross(along)
		# Only the wedges it fills from edge to edge, each as far off as it is at its farther one.
		var first := ceili(begins / WEDGE)
		var last := floori((begins + a.angle_to(b)) / WEDGE)
		if last <= first:
			continue
		var before := off_line / _ways[posmod(first, RAYS)].cross(along)
		for k in range(first, last):
			var after := off_line / _ways[posmod(k + 1, RAYS)].cross(along)
			var far := maxf(before, after)
			if far < NEAR:
				var ray := posmod(k, RAYS)
				_over[ray] = maxf(_over[ray], up / far)
			before = after


## The walls of a block that nothing is seen through: of each building that stands on the
## ground, a line through its middle from side to side and one from front to back. (Not of
## those you can go into.)
func _walls_of(number: int) -> PackedVector3Array:
	if _walls.has(number):
		return _walls[number]
	var out := PackedVector3Array()
	for lot: Dictionary in _lots.by_number[number]["lots"]:
		if lot.get("walk_in", false) or lot.get("lived_in", "") != "" or lot["kind"] == "hall":
			continue
		for m: Dictionary in Buildings.masses(lot):
			var size: Vector3 = m["size"]
			var at: Vector3 = m["at"]
			if not m["solid"] or at.y > 0.5 or minf(size.x, size.z) <= 4.0:
				continue
			var top := size.y - 0.6
			for line: Array in [[Vector3(-size.x * 0.5, 0, 0), Vector3(size.x * 0.5, 0, 0)], [Vector3(0, 0, 0.8 - size.z * 0.5), Vector3(0, 0, size.z * 0.5 - 0.8)]]:
				for end: Vector3 in line:
					var p: Vector3 = (lot["at"] as Transform3D) * (at + end)
					out.append(Vector3(p.x, top, p.z))
	_walls[number] = out
	return out
