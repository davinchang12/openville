extends RefCounted
## What is drawn along a railway: an outline seen end on, drawn along the line through as
## many frames as it takes. The track's bed, a viaduct, a platform and the roof over it are
## all one of these. The outline goes from left to right over the top, so that its outside
## is up; `closed` ones go on round the bottom to where they began.
##
## Made with as little work for each metre as there can be (the points of a frame are the
## outline moved as one, and the order they are joined in is the same for all of a length),
## for these are made while you play.

const MeshBatcher := preload("res://core/mesh_batcher.gd")

## Which stuff a mesh is of: the railway's own bed and rails lie on the ground as a road
## does (Materials.road_material), what is built is what the city is built of.
enum Stuff { ROAD, BUILT }


class Band:
	static var _joined: Dictionary = {}  # Vector2i(edges, steps) -> the order of the triangles

	var stuff: Stuff
	var _v := PackedVector3Array()
	var _n := PackedVector3Array()
	var _c := PackedColorArray()
	var _i := PackedInt32Array()

	func _init(p_stuff: Stuff) -> void:
		stuff = p_stuff

	## colors: one for each edge of the outline, or one for all.
	func along(outline: PackedVector2Array, colors: Array, frames: Array[Transform3D], ends := false) -> void:
		var points := PackedVector3Array()
		var facing := PackedVector3Array()
		var tints := PackedColorArray()
		for k in outline.size() - 1:
			var d := (outline[k + 1] - outline[k]).normalized()
			var out := Vector3(-d.y, d.x, 0.0)
			points.append_array([Vector3(outline[k].x, outline[k].y, 0.0), Vector3(outline[k + 1].x, outline[k + 1].y, 0.0)])
			facing.append_array([out, out])
			var color: Color = colors[k % colors.size()]
			tints.append_array([color, color])
		var first := _v.size()
		for frame in frames:
			_v.append_array(frame * points)
			_n.append_array(Transform3D(frame.basis, Vector3.ZERO) * facing)
			_c.append_array(tints)
		for id in _order_of(outline.size() - 1, frames.size() - 1):
			_i.append(first + id)
		if ends:
			_close(outline, colors[0], frames[0], Vector3.BACK)
			_close(outline, colors[0], frames[-1], Vector3.FORWARD)

	static func _order_of(edges: int, steps: int) -> PackedInt32Array:
		var key := Vector2i(edges, steps)
		if not _joined.has(key):
			var out := PackedInt32Array()
			for s in steps:
				for e in edges:
					var a := (s * edges + e) * 2
					var b := a + edges * 2
					out.append_array([a, b + 1, a + 1, a, b, b + 1])
			_joined[key] = out
		return _joined[key]

	func _close(outline: PackedVector2Array, color: Color, at: Transform3D, facing: Vector3) -> void:
		var corners := outline.slice(0, -1) if outline[0].is_equal_approx(outline[-1]) else outline
		var cap := Geometry2D.triangulate_polygon(corners)
		for k in range(0, cap.size(), 3):
			var p: Array[Vector3] = []
			for j in 3:
				p.append(Vector3(corners[cap[k + j]].x, corners[cap[k + j]].y, 0.0))
			var turned := (p[2] - p[0]).cross(p[1] - p[0]).dot(facing) < 0.0
			for j: int in ([0, 2, 1] if turned else [0, 1, 2]):
				_i.append(_v.size())
				_v.append(at * p[j])
				_n.append(at.basis * facing)
				_c.append(color)

	## Any shape of core/city_shapes.gd besides.
	func add(shape: Array, at: Transform3D, color: Color) -> void:
		var first := _v.size()
		var count: int = shape[0].size()
		_v.append_array(at * (shape[0] as PackedVector3Array))
		var facing := Transform3D(at.basis.inverse().transposed(), Vector3.ZERO) * (shape[1] as PackedVector3Array)
		for k in count:
			_n.append(facing[k].normalized())
			_c.append(color)
			_i.append(first + k)

	func is_empty() -> bool:
		return _v.is_empty()

	func onto(mesh: ArrayMesh) -> void:
		if _v.is_empty():
			return
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _v
		arrays[Mesh.ARRAY_NORMAL] = _n
		arrays[Mesh.ARRAY_COLOR] = _c
		arrays[Mesh.ARRAY_INDEX] = _i
		var marks := PackedVector2Array()
		marks.resize(_v.size())
		if stuff == Stuff.ROAD:
			marks.fill(Vector2(0.0, -1.0))  # (plain color, no lanes worn into it)
			arrays[Mesh.ARRAY_TEX_UV] = marks
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, Materials.road_material(Color.WHITE))
			return
		marks.fill(Vector2(MeshBatcher.MARKED - Materials.BUILT["paint"], 0.0))
		arrays[Mesh.ARRAY_TEX_UV] = marks
		var glow := PackedFloat32Array()
		glow.resize(_v.size())
		arrays[Mesh.ARRAY_CUSTOM0] = glow
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, MeshBatcher.GLOW_FORMAT)
		mesh.surface_set_material(mesh.get_surface_count() - 1, Materials.built_material())


static func frames(line: RefCounted, from: float, to: float, every := 8.0) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var steps := maxi(1, roundi((to - from) / every))
	for k in steps + 1:
		out.append(line.frame(lerpf(from, to, float(k) / steps)))
	return out
