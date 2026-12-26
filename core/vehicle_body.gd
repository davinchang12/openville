extends RefCounted
## Bodywork that gives: a vehicle's skin bent where it was hit, and panels that come off.
##
## Vehicles of a kind share one mesh. The first blow gives this one a copy of its own, and
## from then on every blow pushes the points near it in, tilts their normals the same way
## and scrapes the paint. Big flat sides have few points to push, so the triangles around
## the blow are cut smaller first. What happened is a short list (`dents`, `off`), and the
## list is what is saved: the same list gives the same wreck.
##
## A crash is the worst moment for it to take long, and there are two in each: so what is hit
## is bent over the next pictures, one step of one body in each (_later()).
##
## A panel (a bumper, a door) is triangles of the skin that the model marks with a role.
## Taken off, they are handed out as a mesh to fall on the road, and what is left there is
## the dark behind it.

const CarPaint := preload("res://core/car_paint.gd")
const Recipe := preload("res://core/recipe.gd")
const Screen := preload("res://core/screen.gd")

## How deep one blow goes at most (m), what of the speed it takes to get there, and how
## many blows are worth keeping: after that the car is as crumpled as it gets.
const DEEPEST := 0.24
const DEPTH_PER_SPEED := 0.016
const MOST_DENTS := 10
## Around a blow no edge stays longer than this (m).
const FINE := 0.3
## How far the dark behind a missing panel lies in (m).
const BEHIND := 0.05

## Every blow: [where it landed, which way it pushed and how deep], in the model's space.
var dents: Array = []
## The panels that are gone: [role, side].
var off: Array = []

var _skin: MultiMeshInstance3D
var _whole: Mesh
var _pieces: Dictionary = {}  # [role, side] -> the triangles of the whole mesh it is
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _tints := PackedColorArray()
var _finishes := PackedVector2Array()
var _index := PackedInt32Array()
var _piece_of := PackedByteArray()  # for each triangle: 0, or which of _names, from 1
var _names: Array = []
var _to_show := false
var _near := PackedInt32Array()  # the triangles the blow being worked on may reach

## What is still to be done to all of them: [body, what].
static var _waiting: Array[Array] = []


## skin: the instance that draws the bodywork from close by. pieces: from the recipe.
func setup(skin: MultiMeshInstance3D, pieces: Dictionary) -> void:
	_skin = skin
	_whole = skin.multimesh.mesh if skin else null
	_pieces = pieces
	_names = pieces.keys()


func has_piece(piece: Array) -> bool:
	return _pieces.has(piece) and not off.has(piece)


## A blow of so many m/s at `at` along `way` (both in the model's space).
func hit(at: Vector3, way: Vector3, speed: float) -> void:
	if _skin == null or dents.size() >= MOST_DENTS or way.length_squared() < 0.0001:
		return
	var push := way.normalized() * minf(DEEPEST, speed * DEPTH_PER_SPEED)
	dents.append([at, push])
	_later(_find_near.bind(at, push))
	_later(_bend.bind(at, push))
	_later(_show)


## Takes a panel off, and once that is done tells `then` with it as a mesh, both its sides.
func tear_off(piece: Array, then: Callable) -> void:
	if _skin == null or not has_piece(piece):
		return
	off.append(piece)
	_later(func() -> void:
		var loose := _cut_out(piece)
		if loose:
			then.call(loose))
	_later(_show)


## Puts it off to one of the next pictures.
func _later(what: Callable) -> void:
	if _waiting.is_empty():
		_in_the_next_picture()
	_waiting.append([self, what])


static func _in_the_next_picture() -> void:
	(Engine.get_main_loop() as SceneTree).process_frame.connect(_do_one, CONNECT_ONE_SHOT)


static func _do_one() -> void:
	if _waiting.is_empty():
		return
	Screen.my_turn()  # (it is first in every picture)
	var next: Array = _waiting.pop_front()
	if not _waiting.is_empty():
		_in_the_next_picture()
	if is_instance_valid(next[0]._skin):
		(next[1] as Callable).call()


## Without what was still to be done to it.
func _forget() -> void:
	for i in range(_waiting.size() - 1, -1, -1):
		if _waiting[i][0] == self:
			_waiting.remove_at(i)


func _cut_out(piece: Array) -> ArrayMesh:
	_own_copy()
	var mark := _names.find(piece) + 1
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()
	var finishes := PackedVector2Array()
	var behind := CarPaint.uv("dark", "dark")
	var dark := Content.color("dark")
	for t in _piece_of.size():
		if _piece_of[t] != mark:
			continue
		_piece_of[t] = 0
		var corners := [_index[t * 3], _index[t * 3 + 1], _index[t * 3 + 2]]
		for side in 2:
			for k: int in ([0, 1, 2] if side == 0 else [0, 2, 1]):
				var i: int = corners[k]
				points.append(_points[i])
				normals.append(_normals[i] if side == 0 else -_normals[i])
				tints.append(_tints[i] if side == 0 else dark)
				finishes.append(_finishes[i] if side == 0 else behind)
		for k in 3:
			var i: int = corners[k]
			_index[t * 3 + k] = _add(_points[i] - _normals[i] * BEHIND, _normals[i], dark, behind)
	if points.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = tints
	arrays[Mesh.ARRAY_TEX_UV] = finishes
	var loose := ArrayMesh.new()
	loose.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return loose


## As it left the factory.
func mend() -> void:
	_forget()
	dents.clear()
	off.clear()
	_points = PackedVector3Array()
	if _skin:
		_skin.multimesh.mesh = _whole


## What is wrong with it, as plain numbers for a save, and back from them.
func to_list() -> Array:
	var out := []
	for dent: Array in dents:
		var line := []
		for v: Vector3 in dent:
			line.append_array([snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)])
		out.append(line)
	return out


func from_list(blows: Array, gone: Array) -> void:
	mend()
	if _skin == null or (blows.is_empty() and gone.is_empty()):
		return
	_own_copy()
	for blow: Array in blows:
		if blow.size() != 6:
			continue
		var at := Vector3(float(blow[0]), float(blow[1]), float(blow[2]))
		var push := Vector3(float(blow[3]), float(blow[4]), float(blow[5]))
		dents.append([at, push])
		_find_near(at, push)
		_bend(at, push)
	for piece: Array in gone:
		var its := [String(piece[0]), int(piece[1])]
		if has_piece(its):
			off.append(its)
			_cut_out(its)
	_show_soon()


func _own_copy() -> void:
	if not _points.is_empty():
		return
	var arrays := Recipe.points_of(_whole)
	_points = arrays[Mesh.ARRAY_VERTEX].duplicate()
	_normals = arrays[Mesh.ARRAY_NORMAL].duplicate()
	_tints = arrays[Mesh.ARRAY_COLOR].duplicate()
	_finishes = arrays[Mesh.ARRAY_TEX_UV].duplicate()
	_index = arrays[Mesh.ARRAY_INDEX].duplicate()
	_piece_of = PackedByteArray()
	_piece_of.resize(_index.size() / 3)
	for k in _names.size():
		for t: int in _pieces[_names[k]]:
			_piece_of[t] = k + 1


## Once a picture, however many blows and panels it was given.
func _show_soon() -> void:
	if not _to_show:
		_to_show = true
		_show.call_deferred()


func _show() -> void:
	_to_show = false
	if _points.is_empty() or not is_instance_valid(_skin):
		return  # (mended since, or gone)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _tints
	arrays[Mesh.ARRAY_TEX_UV] = _finishes
	arrays[Mesh.ARRAY_INDEX] = _index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_skin.multimesh.mesh = mesh


func _add(point: Vector3, normal: Vector3, tint: Color, finish: Vector2) -> int:
	_points.append(point)
	_normals.append(normal)
	_tints.append(tint)
	_finishes.append(finish)
	return _points.size() - 1


static func _radius(deep: float) -> float:
	return 0.4 + deep * 2.6


## The triangles round `at` that a cut or a push along `push` may reach.
func _find_near(at: Vector3, push: Vector3) -> void:
	_own_copy()
	_near = PackedInt32Array()
	var reach := (_radius(push.length()) + 1.2) * (_radius(push.length()) + 1.2)
	for t in _piece_of.size():
		if _points[_index[t * 3]].distance_squared_to(at) < reach:
			_near.append(t)


## Pushes everything round `at` along `push`: all of it in the middle, less and less out
## to the edge, unevenly, as sheet metal crumples.
func _bend(at: Vector3, push: Vector3) -> void:
	var deep := push.length()
	var radius := _radius(deep)
	var near := _finer(_near, at, radius)
	var bare := Color(0.42, 0.42, 0.43)
	var paint := CarPaint.uv("carpaint", "")
	var done := {}
	for t in near:
		for k in 3:
			var i := _index[t * 3 + k]
			if done.has(i):
				continue
			done[i] = true
			var p := _points[i]
			var away := p - at
			var inside := 1.0 - away.length_squared() / (radius * radius)
			if inside <= 0.0:
				continue
			var uneven := 0.8 + 0.4 * sin(p.x * 23.0 + p.y * 31.0 + p.z * 17.0)
			_points[i] = p + push * inside * inside * uneven
			# (The slope of what it was pushed by tilts the normal: the dent catches the light
			# even where only its edge has points.)
			var slope := away * (-4.0 * inside / (radius * radius)) * uneven
			_normals[i] = (_normals[i] - slope * push.dot(_normals[i])).normalized()
			if inside > 0.55 and _finishes[i].is_equal_approx(paint):
				_tints[i] = _tints[i].lerp(bare, minf(0.7, deep * 4.0) * (inside - 0.55) / 0.45)


## Cuts the triangles round a blow until no edge there is longer than FINE. An edge is cut
## by where its middle is and by nothing else, so both of its triangles agree and no gap opens.
func _finer(near: PackedInt32Array, at: Vector3, radius: float) -> PackedInt32Array:
	for round in 2:
		var fine := FINE * (2.0 if round == 0 else 1.0)
		var before := near.size()
		for n in before:
			var t := near[n]
			# (Most have nothing to cut: that is seen first, with as little as it takes.)
			var a0 := _points[_index[t * 3]]
			var a1 := _points[_index[t * 3 + 1]]
			var a2 := _points[_index[t * 3 + 2]]
			if maxf(a0.distance_squared_to(a1), maxf(a1.distance_squared_to(a2), a2.distance_squared_to(a0))) <= fine * fine:
				continue
			var i := [_index[t * 3], _index[t * 3 + 1], _index[t * 3 + 2]]
			var cut: Array[int] = [-1, -1, -1]
			var cuts := 0
			for k in 3:
				var a := _points[i[k]]
				var b := _points[i[(k + 1) % 3]]
				if a.distance_squared_to(b) > fine * fine and ((a + b) * 0.5).distance_squared_to(at) < radius * radius:
					cut[k] = _between(i[k], i[(k + 1) % 3])
					cuts += 1
			if cuts == 0:
				continue
			var into: Array = []
			match cuts:
				3:
					into = [[i[0], cut[0], cut[2]], [cut[0], i[1], cut[1]], [cut[2], cut[1], i[2]], [cut[0], cut[1], cut[2]]]
				2:
					# (`k`: the corner between the two edges that are cut.)
					var k := 1 if cut[2] < 0 else (2 if cut[0] < 0 else 0)
					var into_k: int = cut[(k + 2) % 3]
					var from_k: int = cut[k]
					into = [[into_k, i[k], from_k], [into_k, from_k, i[(k + 1) % 3]], [into_k, i[(k + 1) % 3], i[(k + 2) % 3]]]
				1:
					var k := 0 if cut[0] >= 0 else (1 if cut[1] >= 0 else 2)
					into = [[i[k], cut[k], i[(k + 2) % 3]], [cut[k], i[(k + 1) % 3], i[(k + 2) % 3]]]
			for part in into.size():
				if part == 0:
					for k in 3:
						_index[t * 3 + k] = into[0][k]
				else:
					near.append(_piece_of.size())
					_piece_of.append(_piece_of[t])
					for k in 3:
						_index.append(into[part][k])
	return near


func _between(a: int, b: int) -> int:
	return _add((_points[a] + _points[b]) * 0.5, (_normals[a] + _normals[b]).normalized(), _tints[a].lerp(_tints[b], 0.5), _finishes[a])
