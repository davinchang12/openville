extends RefCounted
## Merges many primitive parts into one mesh with one surface per material.
## A whole city block (thousands of parts) becomes one node and a few dozen draw calls.
##
## Parts are "unit" primitives (1 m box, 1 m diameter cylinder/sphere...) placed with a
## transform whose basis carries the size. Materials use world-space triplanar mapping,
## so the merged mesh needs only positions and normals.

static var _unit: Dictionary = {}

var _surfaces: Dictionary = {}  # Material -> {"v": Array[PackedVector3Array], "n": [...]}
var part_count := 0


static func unit_arrays(type: String) -> Array:
	if not _unit.has(type):
		var mesh: PrimitiveMesh
		match type:
			"cylinder", "cone":
				var c := CylinderMesh.new()
				c.top_radius = 0.0 if type == "cone" else 0.5
				c.bottom_radius = 0.5
				c.height = 1.0
				c.radial_segments = 12
				c.rings = 1
				mesh = c
			"sphere":
				var s := SphereMesh.new()
				s.radius = 0.5
				s.height = 1.0
				s.radial_segments = 14
				s.rings = 7
				mesh = s
			"prism":
				var prism := PrismMesh.new()
				prism.size = Vector3.ONE
				mesh = prism
			"capsule":
				var cap := CapsuleMesh.new()
				cap.radius = 0.5
				cap.height = 2.0
				cap.radial_segments = 12
				cap.rings = 4
				mesh = cap
			_:
				mesh = BoxMesh.new()
		var arrays := mesh.get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		# Expand to a non-indexed triangle list once, so appending later is a single
		# native array operation instead of a per-index GDScript loop.
		var ev := PackedVector3Array()
		var en := PackedVector3Array()
		ev.resize(indices.size())
		en.resize(indices.size())
		for i in indices.size():
			ev[i] = verts[indices[i]]
			en[i] = normals[indices[i]]
		_unit[type] = [ev, en]
	return _unit[type]


func add(type: String, xform: Transform3D, material: Material) -> void:
	var unit := unit_arrays(type)
	if not _surfaces.has(material):
		_surfaces[material] = {"v": [], "n": []}
	var surface: Dictionary = _surfaces[material]
	surface["v"].append(xform * (unit[0] as PackedVector3Array))
	var normal_xform := Transform3D(xform.basis.inverse().transposed(), Vector3.ZERO)
	surface["n"].append(normal_xform * (unit[1] as PackedVector3Array))
	part_count += 1


func is_empty() -> bool:
	return _surfaces.is_empty()


func build(node_name := "Batch") -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for material in _surfaces:
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		for chunk in _surfaces[material]["v"]:
			verts.append_array(chunk)
		for chunk in _surfaces[material]["n"]:
			normals.append_array(chunk)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	return instance
