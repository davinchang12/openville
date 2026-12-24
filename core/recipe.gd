extends RefCounted
## What a model's parts come to: its meshes, wheels, lamps, panels and seats, as Model.setup()
## (core/model.gd) takes them, in `out`. A vehicle takes tens of milliseconds, longer than a
## picture has: so it is worked out in small pieces, a few at a time where there is time for
## it (core/made_ready.gd) and the rest at once when somebody needs it. See advance().
##
## A model with `carpaint` in it is one skin: every finish in it comes from one material
## (core/car_paint.gd), and from afar one simpler mesh stands in for all of it.

const ModelFaces := preload("res://core/model_faces.gd")
const CarPaint := preload("res://core/car_paint.gd")

## The dark lining of a cabin, seen through its windows, lies this far in (m).
const LINING := 0.035
## How far the wheels stand out of the body in the stand-in for afar (m).
const WHEELS_OUT := 0.01
## Faces that go into a mesh in one piece of the work.
const AT_ONCE := 150
## How far a cover (a lit signal, a broken window) stands off the faces it covers (m).
const COVER_OFF := 0.012

var out := {"drawn": [], "wheels": [], "roles": {}, "bounds": AABB(), "panels": {}, "seats": []}

var _model: Dictionary
var _parts: Array
var _skin: Material  # what the whole of it is finished with, null if each part has its own
var _todo: Array[Callable] = []
var _faces: Array = []  # of the part being worked on
var _simple := {}  # part -> its faces as seen from afar, where they were needed before
var _boxes := {}  # part -> the box round it, of those whose faces say it
var _near := {}  # material -> faces
var _lamps := []  # the faces of the tail lamps
var _glass := []
var _roles := {}  # [role, side] -> faces
var _wheel_kinds := {}
var _far := []
var _detail := 0.0


func _init(model: Dictionary) -> void:
	_model = model
	_parts = model.get("parts", [])
	if Content.bodywork(model) != "":
		_skin = Content.material("white", "carpaint")
	out["seats"] = model.get("seats", [])
	for i in _parts.size():
		_todo.append(_begin.bind(i, false, _sort))
	_todo.append_array([_line, _measure, _draw_near, _draw_far, _finish])


## Works until it is done (true) or, given one, until this time (Time.get_ticks_usec()).
func advance(until := 0) -> bool:
	while not _todo.is_empty():
		(_todo.pop_front() as Callable).call()
		if until > 0 and Time.get_ticks_usec() >= until:
			break
	return _todo.is_empty()


func _next(steps: Array[Callable]) -> void:
	steps.append_array(_todo)
	_todo = steps


## A part, a mark at a time, and then what is to be done with its faces.
func _begin(index: int, far: bool, then: Callable) -> void:
	var part: Dictionary = _parts[index]
	if part.get("type", "box") == "wheel":
		then.call(index)
		return
	if far and _simple.has(index):
		_faces = _simple[index]
		then.call(index)
		return
	var steps: Array[Callable] = []
	if part.get("type", "box") == "loft":
		var points := ModelFaces.loft_points(part, far)
		steps.append(func() -> void: _faces = ModelFaces.loft(part, points, far))
	else:
		_faces = ModelFaces.bare(part, far)
	for mark: Dictionary in ModelFaces.marks_of(part):
		steps.append(_mark.bind(mark, far))
	steps.append(then.bind(index))
	_next(steps)


func _mark(mark: Dictionary, far: bool) -> void:
	_faces = ModelFaces.paint(_faces, mark, far)


func _sort(index: int) -> void:
	var part: Dictionary = _parts[index]
	var type := String(part.get("type", "box"))
	if type == "wheel":
		_add_wheels(part)
		return
	var faces := ModelFaces.place(part, _faces)
	if type in ["loft", "rounded"]:
		_boxes[index] = ModelFaces.box_round(faces)
	for face in faces:
		var role: String = face[2][2]
		if role != "" and not Content.PANELS.has(role):
			var place := [role, -1 if _middle(face[0]).x < 0.0 else 1]
			if not _roles.has(place):
				_roles[place] = []
			_roles[place].append(face)
		if role == "tail_lamp":
			_lamps.append(face)
		elif _skin and face[2][1] == "glass":
			_glass.append(face)
		else:
			_sort_face(face)


## The inside of a part with windows in it, as its simpler stand-in has it: what is not
## window, dark (or in the part's "lining", and lit at night), a little further in and turned
## to look inward.
func _line() -> void:
	if _glass.is_empty():
		return
	var steps: Array[Callable] = []
	for i in _parts.size():
		if _parts[i].get("marks", []).any(func(mark: Dictionary) -> bool: return mark.get("color", "") == "glass"):
			steps.append(_begin.bind(i, true, _add_lining))
	_next(steps)


func _add_lining(index: int) -> void:
	_simple[index] = _faces
	var looks := [_parts[index]["lining"], "cabin", ""] if _parts[index].has("lining") else ["dark", "cloth", ""]
	for face in ModelFaces.place(_parts[index], _faces, 0.01):
		if face[2][1] == "glass" or face[2][1] == "light":
			continue
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		for i in range(face[0].size() - 1, -1, -1):
			points.append(face[0][i] - face[1][i] * LINING)
			normals.append(-face[1][i])
		_sort_face([points, normals, looks])


func _measure() -> void:
	var bounds := _bounds()
	out["bounds"] = bounds
	_detail = Content.vehicle_detail() if _skin else clampf(bounds.size.length() * Content.ITEM_VISIBLE_SIZES, 40.0, Content.MODEL_VISIBLE_UP_TO)


func _draw_near() -> void:
	var steps: Array[Callable] = []
	for material_used: Material in _near:
		steps.append(_draw.bind(_near[material_used], material_used, _skin != null, _detail, "skin" if _skin else ""))
		if _skin:
			steps.append(_name_panels.bind(_near[material_used]))
	if not _glass.is_empty():
		steps.append(_draw.bind(_glass, Materials.car_glass(), false, _detail, "glass"))
	if not _lamps.is_empty():
		var lamp: Array = _lamps[0][2]
		steps.append(_draw.bind(_lamps, Content.material(lamp[0], lamp[1]), false, Content.BRAKES_SEEN_UP_TO, "brakes"))
	_next(steps)


func _draw(faces: Array, material_used: Material, finished: bool, to: float, what: String) -> void:
	_draw_in_pieces(faces, {"material": material_used, "from": 0.0, "to": to, "what": what}, finished)


## `drawn` is what goes into out["drawn"], but for its mesh.
func _draw_in_pieces(faces: Array, drawn: Dictionary, finished: bool) -> void:
	var points := _no_points()
	var steps: Array[Callable] = []
	for from in range(0, faces.size(), AT_ONCE):
		steps.append(_gather.bind(points, faces.slice(from, from + AT_ONCE), finished))
	steps.append(func() -> void:
		drawn["mesh"] = _joined(points, finished)
		out["drawn"].append(drawn))
	if finished:
		steps.append(func() -> void: drawn["bodywork"] = _bodywork(drawn["mesh"]))
	_next(steps)


## Which points of a mesh are bodywork in the color the model is drawn in: what another
## paint changes (Content.build_model()).
func _bodywork(mesh: ArrayMesh) -> PackedInt32Array:
	var found := PackedInt32Array()
	var arrays := points_of(mesh)
	var tints: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var finishes: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var finish := CarPaint.uv("carpaint", "")
	var was: Color = Content.color(Content.bodywork(_model))
	for i in tints.size():
		if finishes[i].is_equal_approx(finish) and absf(tints[i].r - was.r) + absf(tints[i].g - was.g) + absf(tints[i].b - was.b) < 0.02:
			found.append(i)
	return found


func _name_panels(faces: Array) -> void:
	out["panels"] = _panels(faces)


func _draw_far() -> void:
	if not _skin:
		return
	var steps: Array[Callable] = []
	for i in _parts.size():
		steps.append(_begin.bind(i, true, _add_far))
	steps.append(_draw_stand_in)
	_next(steps)


func _add_far(index: int) -> void:
	var part: Dictionary = _parts[index]
	if part.get("type", "box") != "wheel":
		for face in ModelFaces.place(part, _faces, out["bounds"].size.z):
			if part.has("lining") and face[2][1] == "glass":
				face = [face[0], face[1], [face[2][0], "lit_glass", ""]]
			_far.append(face)
		return
	for center in _wheel_centers(part):
		# (A body seen from afar has no arches cut in it: the wheels are just outside it.)
		var out_by := maxf(0.0, _half_wide() + WHEELS_OUT - absf(center.x) - float(part["size"][0]) * 0.5) if absf(center.x) > 0.01 else 0.0
		var turn := Transform3D(Basis(Vector3.UP, PI if center.x < 0.0 else 0.0), center + Vector3(signf(center.x) * out_by, 0, 0))
		for face in ModelFaces.wheel(part, absf(center.x) < 0.01, true):
			_far.append([turn * (face[0] as PackedVector3Array), Transform3D(turn.basis, Vector3.ZERO) * (face[1] as PackedVector3Array), face[2]])


func _draw_stand_in() -> void:
	_draw_in_pieces(_far, {"material": _skin, "from": _detail, "to": Content.MODEL_VISIBLE_UP_TO, "what": ""}, true)


func _finish() -> void:
	var steps: Array[Callable] = []
	for place: Array in _roles:
		steps.append(_cover.bind(place))
	for kind: Dictionary in _wheel_kinds.values():
		steps.append(_draw_wheels.bind(kind))
	_next(steps)


func _cover(place: Array) -> void:
	out["roles"][place] = _mesh(_roles[place], false, COVER_OFF)
	if place[0] == "tail_lamp":  # (over a signal lit there too)
		out["roles"][["reverse_lamp", place[1]]] = _mesh(ModelFaces.inner_half(_roles[place]), false, COVER_OFF * 1.4)


func _draw_wheels(kind: Dictionary) -> void:
	var radius: float = Content.vec3(kind["part"].get("size")).y * 0.5
	var box := AABB(kind["centers"][0], Vector3.ZERO)
	for center in kind["centers"]:
		box = box.expand(center)
	out["wheels"].append({"mesh": _mesh(ModelFaces.wheel(kind["part"], kind["both"]), true), "material": Content.material("white", "carpaint"), "centers": kind["centers"],
			"radius": radius, "box": box.grow(radius * 1.5), "to": _detail})


## Which triangles of a mesh made of these faces are which panel: [role, side] -> their
## numbers. (side: 0 for one that goes right across, else -1 left, 1 right.)
static func _panels(faces: Array) -> Dictionary:
	var found := {}
	var triangle := 0
	for face in faces:
		var role: String = face[2][2]
		var count: int = face[0].size() - 2
		if Content.PANELS.has(role):
			var panel := [role, 0 if not Content.PANELS[role] else (-1 if _middle(face[0]).x < 0.0 else 1)]
			if not found.has(panel):
				found[panel] = PackedInt32Array()
			for k in count:
				found[panel].append(triangle + k)
		triangle += count
	return found


## Wheels alike are drawn together, whatever parts they come from.
func _add_wheels(part: Dictionary) -> void:
	var centers := _wheel_centers(part)
	var both := absf(centers[0].x) < 0.01
	var kind := [part.get("size"), part.get("spokes"), part.get("color"), part.get("material"), part.get("open", false), both]
	if not _wheel_kinds.has(kind):
		_wheel_kinds[kind] = {"part": part, "both": both, "centers": []}
	_wheel_kinds[kind]["centers"].append_array(centers)


## Half the width of a vehicle's body, its mirrors aside.
func _half_wide() -> float:
	var most := 0.0
	for part: Dictionary in _parts:
		if not part.has("offset"):
			for section: Array in part.get("sections", []):
				most = maxf(most, section[1])
	return most


static func _wheel_centers(part: Dictionary) -> Array[Vector3]:
	var center: Vector3 = Content.vec3(part.get("offset", [0, 0, 0]))
	if not part.get("mirror", false):
		return [center]
	return [Vector3(-absf(center.x), center.y, center.z), Vector3(absf(center.x), center.y, center.z)]


func _sort_face(face: Array) -> void:
	var used: Material = _skin if _skin else Content.material(face[2][0], face[2][1])
	if not _near.has(used):
		_near[used] = []
	_near[used].append(face)


static func _middle(points: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for p in points:
		sum += p
	return sum / points.size()


## One mesh of faces. finished: with each point's color and finish in it (for the skin's
## material). off: moved this far the way it looks, all of it together.
static func _mesh(faces: Array, finished: bool, off := 0.0) -> ArrayMesh:
	var out_by := Vector3.ZERO
	if off > 0.0:
		for face in faces:
			for normal: Vector3 in face[1]:
				out_by += normal
		out_by = out_by.normalized() * off
	var points := _no_points()
	_gather(points, faces, finished, out_by)
	return _joined(points, finished)


## [points, normals, colors, finishes], to be filled by _gather and made a mesh by _joined.
static func _no_points() -> Array:
	return [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array()]


static func _gather(into: Array, faces: Array, finished: bool, out_by := Vector3.ZERO) -> void:
	var points: PackedVector3Array = into[0]
	var normals: PackedVector3Array = into[1]
	var tints: PackedColorArray = into[2]
	var finishes: PackedVector2Array = into[3]
	for face in faces:
		var tint: Color = Content.color(face[2][0])
		var finish := CarPaint.uv(face[2][1], face[2][0]) if finished else Vector2.ZERO
		for k in range(1, face[0].size() - 1):
			for i in [0, k, k + 1]:
				points.append(face[0][i] + out_by)
				normals.append(face[1][i])
				if finished:
					tints.append(tint)
					finishes.append(finish)


static func _joined(points: Array, finished: bool) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points[0]
	arrays[Mesh.ARRAY_NORMAL] = points[1]
	if finished:
		arrays[Mesh.ARRAY_COLOR] = points[2]
		arrays[Mesh.ARRAY_TEX_UV] = points[3]
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.index()
	return made_of(tool.commit_to_arrays()) if finished else tool.commit()


## A mesh of these points that also remembers them (`points_of`).
static func made_of(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.set_meta(&"points", arrays)
	return mesh


## The points of a mesh, to make another of. (To ask the graphics card for them is to wait
## until it has done all it was given, which in a browser takes longer than a picture has.)
static func points_of(mesh: Mesh) -> Array:
	return mesh.get_meta(&"points") if mesh.has_meta(&"points") else mesh.surface_get_arrays(0)


## The model's own "box" if it gives one, else the box round its parts.
func _bounds() -> AABB:
	if _model.has("box"):
		var from: Vector3 = Content.vec3(_model["box"][0])
		return AABB(from, Content.vec3(_model["box"][1]) - from)
	var all := AABB()
	for i in _parts.size():
		var part: Dictionary = _parts[i]
		var type := String(part.get("type", "box"))
		var at := ModelFaces.placement(part)
		var box: AABB
		if _boxes.has(i):
			box = _boxes[i]
		else:
			var size: Vector3 = Content.vec3(part.get("size", [1, 1, 1]))
			if type != "wheel":
				at = at * Transform3D(Basis.from_scale(ModelFaces.unit_scale(type, size)), Vector3.ZERO)
			box = at * (AABB(-size * 0.5, size) if type == "wheel" else Content.unit_mesh(type).get_aabb())
			if part.get("mirror", false):
				box = box.merge(AABB(Vector3(-box.end.x, box.position.y, box.position.z), box.size))
		all = box if i == 0 else all.merge(box)
	return all
