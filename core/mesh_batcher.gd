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
	add_shape(unit_arrays(type), xform, material, (xform.basis.x + xform.basis.y + xform.basis.z).length())


## Any shape of core/shapes.gd ([vertices, normals], three to a triangle), at its own size.
## `across`: how big it is (m); from afar only parts of FAR_MIN_SIZE and up are drawn.
func add_shape(unit: Array, xform: Transform3D, material: Material, across: float) -> void:
	if not _surfaces.has(material):
		_surfaces[material] = {"v": [], "n": [], "size": PackedFloat32Array()}
	var surface: Dictionary = _surfaces[material]
	surface["v"].append(xform * (unit[0] as PackedVector3Array))
	surface["size"].append(across)
	var normal_xform := Transform3D(xform.basis.inverse().transposed(), Vector3.ZERO)
	surface["n"].append(normal_xform * (unit[1] as PackedVector3Array))
	part_count += 1


func is_empty() -> bool:
	return _surfaces.is_empty()


## One mesh holds at most MAX_SURFACES surfaces (a renderer limit); a batch with more
## materials than that gets extra child meshes for the rest.
const MAX_SURFACES := 256


func build(node_name := "Batch") -> MeshInstance3D:
	var instance: MeshInstance3D = null
	var mesh := ArrayMesh.new()
	for material in _surfaces:
		if mesh.get_surface_count() == MAX_SURFACES:
			instance = _attach(instance, mesh, node_name)
			mesh = ArrayMesh.new()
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
	return _attach(instance, mesh, node_name)


## The first mesh becomes the batch's node; any further mesh is a child of it.
static func _attach(instance: MeshInstance3D, mesh: ArrayMesh, node_name: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	if instance == null:
		node.name = node_name
		return node
	node.name = "%s_%d" % [node_name, instance.get_child_count() + 1]
	instance.add_child(node)
	return instance


## The big parts merged into one surface, colored per vertex with each material's base
## color: a single draw call standing in for the whole batch when it is far away. Parts
## smaller than FAR_MIN_SIZE (trims, cables, letters) are left out.
const FAR_MIN_SIZE := 2.0

func build_far(node_name := "BatchFar") -> MeshInstance3D:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for material in _surfaces:
		var color: Color = Materials.color_of(material)
		var start := verts.size()
		var sizes: PackedFloat32Array = _surfaces[material]["size"]
		for k in sizes.size():
			if sizes[k] >= FAR_MIN_SIZE:
				verts.append_array(_surfaces[material]["v"][k])
				normals.append_array(_surfaces[material]["n"][k])
		colors.resize(verts.size())
		for i in range(start, verts.size()):
			colors[i] = color
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	if not verts.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, _far_material())
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	return instance


## A detailed mesh up close and the one-surface stand-in beyond `detail_range` meters.
func build_with_far(node_name: String, detail_range: float) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	var near := build("Detail")
	for part in [near] + near.get_children():
		part.visibility_range_end = detail_range
		part.visibility_range_end_margin = 20.0
	root.add_child(near)
	var far := build_far("Far")
	far.visibility_range_begin = detail_range
	far.visibility_range_begin_margin = 20.0
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(far)
	return root


static var _shared_far_material: StandardMaterial3D

static func _far_material() -> StandardMaterial3D:
	if _shared_far_material == null:
		_shared_far_material = StandardMaterial3D.new()
		_shared_far_material.vertex_color_use_as_albedo = true
		_shared_far_material.vertex_color_is_srgb = true  # (or the far city is paler than the near)
		_shared_far_material.roughness = 0.9
	return _shared_far_material
