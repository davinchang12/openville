extends Node3D
## The railway as it lies there (core/rail_line.gd): its bed of stones and the rails on it,
## and the viaducts that carry it over water, valleys and roads.
##
## Made in lengths as you come within sight of them, one a frame, and kept: a length is two
## draws, the bed and what is built. Sleepers and the rails' own shape are only there right
## beside you, made anew in shorter pieces and let go again; from further off a rail is a
## line on the bed.

const RailLine := preload("res://core/rail_line.gd")
const RailShapes := preload("res://core/rail_shapes.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const RoadNetwork := preload("res://core/road_network.gd")

const LENGTH := 32           # points of the line to a length
const PIECE := 4             # and to a piece with sleepers
const BED_SEEN := 1000.0
const VIADUCT_SEEN := 1500.0
const SLEEPERS_SEEN := 95.0
const LOOK_EVERY := 0.3
## And only once you have come this far since all there is to lay was laid (m).
const MOVED := 8.0
## What is built is so wide, from the middle, and its walls so high (m).
const HALF_DECK := RailLine.HALF_DECK
const WALL := 0.95
const PIER_EVERY := 3
## The last trains of a line change over to the other track between these from its end (m).
const CHANGE_FROM := 45.0
const CHANGE_TO := 105.0

const STONES := Color("8f8779")
const STONES_DARK := Color("7b7468")
const RAIL_LINE := Color("6b6560")
const RAIL := Color("a59a90")
const RAIL_SIDE := Color("6e5747")
const SLEEPER := Color("a39f97")
const SLEEPER_SIDE := Color("807c74")
const DECK := Color("b9b4a8")
const DECK_UNDER := Color("a19c91")

var line: RefCounted
var _gen: RefCounted
var _lengths: Dictionary = {}  # number -> its node
var _pieces: Dictionary = {}
var _look := 0.0
var _laid_from := Vector3.INF


func setup(p_line: RefCounted, gen: RefCounted, near: Vector3) -> void:
	line = p_line
	_gen = gen
	name = "Railway"
	for k in ceili((line.points.size() - 1) / float(LENGTH)):
		if _far_from(k * LENGTH, LENGTH, near) < BED_SEEN:
			_lay_length(k)


## Which side of the line's middle a train keeps to at s, going `way` along it (1: to
## growing s), where they drive on the right: +1 the right-hand track, seen along growing s.
## At its ends a train goes back out on the track it came in on, and then changes over.
static func side_at(p_line: RefCounted, s: float, way: float) -> float:
	var from: float = p_line.stations[0]["s"]
	var to: float = p_line.stations[-1]["s"]
	var out := s - from if way > 0.0 else to - s
	return way * lerpf(-1.0, 1.0, smoothstep(CHANGE_FROM, CHANGE_TO, out))


func _process(delta: float) -> void:
	_look -= delta
	if _look > 0.0:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var here := camera.global_position
	if here.distance_squared_to(_laid_from) < MOVED * MOVED:
		_look = LOOK_EVERY
		return
	# (What is beside you before what is far off: skip a ride and you are somewhere else at once.)
	if _lay_next_length(here, SLEEPERS_SEEN) or _lay_next_piece(here) or _lay_next_length(here, VIADUCT_SEEN):
		return  # (the next one in the next frame)
	for k: int in _pieces.keys():
		if _far_from(k * PIECE, PIECE, here) > SLEEPERS_SEEN * 2.0:
			_pieces[k].queue_free()
			_pieces.erase(k)
	_laid_from = here
	_look = LOOK_EVERY


## All that lies beside a place there at once, for a picture of it.
func settle(at: Vector3) -> void:
	while _lay_next_length(at, SLEEPERS_SEEN) or _lay_next_piece(at):
		pass


func _lay_next_length(here: Vector3, within: float) -> bool:
	for k in ceili((line.points.size() - 1) / float(LENGTH)):
		if not _lengths.has(k) and _far_from(k * LENGTH, LENGTH, here) < within:
			_lay_length(k)
			return true
	return false


func _lay_next_piece(here: Vector3) -> bool:
	for k in ceili((line.points.size() - 1) / float(PIECE)):
		if not _pieces.has(k) and _far_from(k * PIECE, PIECE, here) < SLEEPERS_SEEN + 25.0:
			_lay_piece(k)
			return true
	return false


## How far off the nearer end of a length is (m).
func _far_from(first: int, count: int, at: Vector3) -> float:
	var last := mini(first + count, line.points.size() - 1)
	return minf(at.distance_to(line.points[mini(first, last)]), minf(at.distance_to(line.points[last]), at.distance_to(line.points[(mini(first, last) + last) / 2])))


func _frames(from: int, to: int) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for k in range(from, to + 1):
		out.append(line.frame(line.s_of(k)))
	return out


# --- A length: bed, painted rails, viaduct ------------------------------------------------

func _lay_length(number: int) -> void:
	var from := number * LENGTH
	var to := mini(from + LENGTH, line.points.size() - 1)
	var node := Node3D.new()
	node.name = "Length_%d" % number
	add_child(node)
	_lengths[number] = node
	var bed := RailShapes.Band.new(RailShapes.Stuff.ROAD)
	var built := RailShapes.Band.new(RailShapes.Stuff.BUILT)
	var body := StaticBody3D.new()
	var k := from
	while k < to:
		var on_deck: bool = line.on_deck(k)
		var end := k + 1
		while end < to and line.on_deck(end) == on_deck:
			end += 1
		var frames := _frames(k, end)
		if on_deck:
			bed.along(PackedVector2Array([Vector2(-HALF_DECK + 0.25, 0.06), Vector2(HALF_DECK - 0.25, 0.06)]), [STONES], frames)
			_viaduct(built, body, frames, k)
		else:
			bed.along(PackedVector2Array([Vector2(-5.4, -0.3), Vector2(-4.1, 0.06), Vector2(4.1, 0.06), Vector2(5.4, -0.3)]), [STONES_DARK, STONES, STONES_DARK], frames)
		for x: float in [-RailLine.TRACK, RailLine.TRACK]:
			for rail: float in [-0.5, 0.5]:
				bed.along(_flat(x + rail * RailLine.GAUGE, 0.07, 0.08), [RAIL_LINE], frames)
		k = end
	for way: float in [1.0, -1.0]:
		var change := _changing(from, to, way)
		for rail: float in [-0.5, 0.5]:
			if change.size() > 1:
				bed.along(_flat(rail * RailLine.GAUGE, 0.07, 0.085), [RAIL_LINE], change)
	var ground := ArrayMesh.new()
	bed.onto(ground)
	_show(node, "Bed", ground, BED_SEEN)
	if not built.is_empty():
		var stone := ArrayMesh.new()
		built.onto(stone)
		_show(node, "Viaduct", stone, VIADUCT_SEEN).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		node.add_child(body)
	else:
		body.free()


static func _flat(x: float, half: float, y: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x - half, y), Vector2(x + half, y)])


func _show(node: Node3D, called: String, mesh: ArrayMesh, seen: float) -> MeshInstance3D:
	var drawn := MeshInstance3D.new()
	drawn.name = called
	drawn.mesh = mesh
	drawn.visibility_range_end = seen
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drawn.extra_cull_margin = 3.0  # (what lies on the ground is lifted from afar: road.gdshader)
	node.add_child(drawn)
	return drawn


## The way over from one track to the other at an end of the line, as much of it as is
## between two points: frames on its middle.
func _changing(from: int, to: int, way: float) -> Array[Transform3D]:
	var end: float = line.stations[0]["s"] if way > 0.0 else line.stations[-1]["s"]
	var a := end + way * CHANGE_FROM
	var b := end + way * CHANGE_TO
	var out: Array[Transform3D] = []
	var s := maxf(minf(a, b), line.s_of(from))
	var last := minf(maxf(a, b), line.s_of(to))
	while s <= last + 0.01:
		var here: Transform3D = line.frame(s)
		out.append(here.translated_local(Vector3(side_at(line, s, way) * RailLine.TRACK, 0, 0)))
		s += 4.0
	return out


## A girder as wide as both tracks with a wall along either edge, its belly narrower and
## round at the corners, on tall slabs with round ends.
func _viaduct(built: RailShapes.Band, body: StaticBody3D, frames: Array[Transform3D], first: int) -> void:
	var w := HALF_DECK
	built.along(PackedVector2Array([
		Vector2(-w, -0.3), Vector2(-w, WALL - 0.06), Vector2(-w + 0.06, WALL), Vector2(-w + 0.24, WALL), Vector2(-w + 0.3, WALL - 0.06), Vector2(-w + 0.3, 0.0),
		Vector2(w - 0.3, 0.0), Vector2(w - 0.3, WALL - 0.06), Vector2(w - 0.24, WALL), Vector2(w - 0.06, WALL), Vector2(w, WALL - 0.06), Vector2(w, -0.3)]), [DECK], frames)
	built.along(PackedVector2Array([
		Vector2(w, -0.3), Vector2(w - 0.25, -0.5), Vector2(2.75, -0.85), Vector2(2.5, -1.75), Vector2(2.3, -2.0), Vector2(2.0, -2.1),
		Vector2(-2.0, -2.1), Vector2(-2.3, -2.0), Vector2(-2.5, -1.75), Vector2(-2.75, -0.85), Vector2(-w + 0.25, -0.5), Vector2(-w, -0.3)]), [DECK_UNDER], frames)
	for k in frames.size() - 1:
		var a := frames[k].origin
		var b := frames[k + 1].origin
		var on := Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP), (a + b) * 0.5)
		var long := a.distance_to(b) + 0.2
		_solid(body, Vector3(w * 2.0, 0.8, long), on * Vector3(0, -0.4, 0), on.basis)
		for side: float in [-1.0, 1.0]:
			_solid(body, Vector3(0.3, WALL, long), on * Vector3(side * (w - 0.15), WALL * 0.5, 0), on.basis)
	for k in frames.size():
		if (first + k) % PIER_EVERY == 0:
			_pier(built, body, frames[k])


func _pier(built: RailShapes.Band, body: StaticBody3D, at: Transform3D) -> void:
	var foot := at.origin
	if _gen.roads.distance(foot.x, foot.z) < RoadNetwork.HALF_WIDTH + 3.0:
		return
	var high: float = foot.y - 2.0 - _gen.height(foot.x, foot.z) + 1.5
	if high < 2.4:
		return
	foot.y -= 2.0
	var slab: Array = CityShapes.keep(["pier"], func() -> Array: return CityShapes.extrude(CityShapes.plan(3.2, 1.5, [0.75, 0.75, 0.75, 0.75], 3), -1.0, 0.0, false))
	var head: Array = CityShapes.keep(["pier_head"], func() -> Array:
		var plan := CityShapes.plan(4.4, 1.9, [0.9, 0.9, 0.9, 0.9], 3)
		return CityShapes.extrude(plan, -0.8, 0.0, false, true))
	built.add(slab, Transform3D(at.basis * Basis.from_scale(Vector3(1, high, 1)), foot), DECK_UNDER)
	built.add(head, Transform3D(at.basis, foot), DECK)
	_solid(body, Vector3(3.2, high, 1.5), foot - Vector3(0, high * 0.5, 0), at.basis)


static func _solid(body: StaticBody3D, size: Vector3, at: Vector3, basis: Basis) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var owner_id := body.create_shape_owner(body)
	body.shape_owner_add_shape(owner_id, shape)
	body.shape_owner_set_transform(owner_id, Transform3D(basis, at))


# --- A piece: sleepers and rails ----------------------------------------------------------

func _lay_piece(number: int) -> void:
	var from := number * PIECE
	var to := mini(from + PIECE, line.points.size() - 1)
	var frames := _frames(from, to)
	var band := RailShapes.Band.new(RailShapes.Stuff.ROAD)
	for x: float in [-RailLine.TRACK, RailLine.TRACK]:
		_rails(band, x, frames)
	for way: float in [1.0, -1.0]:
		var change := _changing(from, to, way)
		if change.size() > 1:
			_rails(band, 0.0, change)
	var start: float = line.s_of(from)
	var long: float = line.s_of(to) - start
	var count := roundi(long / 0.65)
	for k in count:
		var here: Transform3D = line.frame(start + (k + 0.5) * long / count)
		var turned := Basis(here.basis.z, here.basis.y, -here.basis.x)
		for x: float in [-RailLine.TRACK, RailLine.TRACK]:
			var across: Array[Transform3D] = [Transform3D(turned, here * Vector3(x - 1.2, 0, 0)), Transform3D(turned, here * Vector3(x + 1.2, 0, 0))]
			band.along(PackedVector2Array([Vector2(-0.12, 0.04), Vector2(-0.1, 0.1), Vector2(0.1, 0.1), Vector2(0.12, 0.04)]), [SLEEPER_SIDE, SLEEPER, SLEEPER_SIDE], across)
	var mesh := ArrayMesh.new()
	band.onto(mesh)
	_pieces[number] = _show(self, "Sleepers_%d" % number, mesh, SLEEPERS_SEEN)


func _rails(band: RailShapes.Band, x: float, frames: Array[Transform3D]) -> void:
	for rail: float in [-0.5, 0.5]:
		var at := x + rail * RailLine.GAUGE
		band.along(PackedVector2Array([Vector2(at - 0.07, 0.09), Vector2(at - 0.036, 0.15), Vector2(at + 0.036, 0.15), Vector2(at + 0.07, 0.09)]), [RAIL_SIDE, RAIL, RAIL_SIDE], frames)
