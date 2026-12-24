extends RefCounted
## Merges many primitive parts into one mesh with one surface per material.
## A whole city block (thousands of parts) becomes one node and a few draw calls.
##
## Parts are "unit" primitives (1 m box, 1 m diameter cylinder/sphere...) placed with a
## transform whose basis carries the size. Materials lay their textures on by position, so
## the merged mesh needs only positions and normals.
##
## A street is colorful, and a material for each color is a draw call for each: put() keeps
## the color in the vertices instead, so everything made of the same stuff is one surface
## however many colors it has. What it glows with at night (a window, a lamp, neon) is kept
## there too. And each part goes in the layers it is needed in:
##   MAIN   seen up to the range given to build_with_far()
##   FINE   small things, only drawn close by (FINE_RANGE)
##   FAR    what stands in for MAIN from further away
##   SHADE  the big masses, drawn only into the shadow map (nothing else casts a shadow), or
##          laid flat on the ground where there is none (core/sun_shade.gd)

const MAIN := 0
const FINE := 1
const FAR := 2
const SHADE := 3
## Measured to the middle of the batch, so a block's near side is about 20 m less.
const FINE_RANGE := 85.0

static var _unit: Dictionary = {}

var _surfaces: Dictionary = {}  # Material -> {"v": Array[PackedVector3Array], "n": [...]}, of MAIN
var _layers: Array[Dictionary] = [_surfaces, {}, {}, {}]
var part_count := 0
## Whether bars and bits that are slight go to FINE by themselves: for whoever builds that
## layer too.
var sorts := false


## Kinds that look alike in a street are one kind there, and one surface.
const STUFF := {
	"concrete": "paint", "sign": "paint", "wood": "paint", "cloth": "paint", "rubber": "paint",
	"dark": "paint", "skin": "paint", "metal": "plastic", "glass": "window",
}


## How core/built.gdshader and Materials.kind_material() want what a part shines with, in
## Mesh.ARRAY_CUSTOM0: one float with a byte for each of red, green and blue, 255 for twice
## what a color can say. (Four bytes would do too, but the Compatibility renderer reads only
## the first of them.)
const GLOW_FORMAT := Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
## Which of Materials.BUILT a point is, is in its UV.x, that far below this. (The windows of
## a face count up from zero there: see put_face().)
const MARKED := -1000.0


static func _glow_code(glow: Color) -> float:
	var code := 0
	for k in 3:
		code += clampi(roundi(glow[k] * 127.5), 0, 255) << (k * 8)
	return code


## A shape ([vertices, normals] or [vertices, normals, colors]) of a kind and a color in one
## of the layers. glow: what it shines with at night, for a "window" or a "light"; above 1
## for what is brighter than a sign.
func put(shape: Array, xform: Transform3D, color: Color, kind: String, layer := MAIN, glow := Color.BLACK) -> void:
	kind = STUFF.get(kind, kind)
	if sorts and layer == MAIN and _slight(xform.basis) and _ones.any(func(one: Array) -> bool: return is_same(one, shape)):
		layer = FINE
	if layer == SHADE:
		_part(Materials.shade_material(), shape, xform, color, layer)
	elif Materials.BUILT.has(kind):
		_coded(shape, xform, color, MARKED - Materials.BUILT[kind], _glow_code(glow), layer)
	else:
		_part(Materials.kind_material(kind), shape, xform, color, layer)


## A bar thinner than this (m), or a box no bigger than that any way: from where the small
## things stop being drawn it is a pixel or two.
const THIN := 0.13
const SMALL := 0.6

## The shapes that are 1 m across, so that how big a part is can be told from its transform.
static var _ones: Array[Array] = []


static func one_wide(shape: Array) -> Array:
	_ones.append(shape)
	return shape


static func _slight(size: Basis) -> bool:
	var x := size.x.length()
	var y := size.y.length()
	var z := size.z.length()
	var most := maxf(x, maxf(y, z))
	if y > 2.5 and y == most:
		return false  # (a post: what is on top of it would hang in the air)
	return most < SMALL or x + y + z - most - minf(x, minf(y, z)) < THIN


## The code a piece of facade.gdshaderinc's carries: the block it stands on (its number in the
## city, only for what stands in from afar), the look of its windows, and dice of its own.
static func face_code(style: int, own: int, block := 0) -> float:
	return block * 512 + style * 64 + posmod(own, 64)


## A wall with its windows drawn on it (core/facade.gdshaderinc): a shape of CityShapes.walls().
func put_face(shape: Array, xform: Transform3D, color: Color, style: int, own: int, layer := MAIN) -> void:
	_coded(shape, xform, color, 0.0, face_code(style, own), layer, shape[2] if shape.size() > 2 else null)


## A lamp of a traffic light: which of the six it is.
func put_signal(shape: Array, xform: Transform3D, color: Color, which: int) -> void:
	_coded(shape, xform, color, MARKED - Materials.SIGNAL, which, MAIN)


func _part(material: Material, shape: Array, xform: Transform3D, color: Color, layer: int) -> Dictionary:
	var surfaces := _layers[layer]
	if not surfaces.has(material):
		surfaces[material] = {"v": [], "n": [], "size": PackedFloat32Array(), "c": []}
	var surface: Dictionary = surfaces[material]
	surface["v"].append(xform * (shape[0] as PackedVector3Array))
	surface["n"].append(Transform3D(xform.basis.inverse().transposed(), Vector3.ZERO) * (shape[1] as PackedVector3Array))
	if shape.size() > 2 and shape[2] is PackedColorArray:
		surface["c"].append(shape[2])
	else:
		var colors := PackedColorArray()
		colors.resize(shape[0].size())
		colors.fill(color)
		surface["c"].append(colors)
	part_count += 1
	return surface


## A part of what is one material (Materials.BUILT). Its marks are the same for all of it, and
## for most of its neighbours too, so they are kept as runs and spelled out in _arrays().
func _coded(shape: Array, xform: Transform3D, color: Color, mark: float, code: float, layer: int, windows: Variant = null) -> void:
	var surface := _part(Materials.built_material(), shape, xform, color, layer)
	if not surface.has("runs"):
		surface["runs"] = []
	var runs: Array = surface["runs"]
	var count: int = shape[0].size()
	if windows == null and not runs.is_empty() and runs[-1][1] == mark and runs[-1][2] == code and runs[-1][3] == null:
		runs[-1][0] += count
	else:
		runs.append([count, mark, code, windows])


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
		_unit[type] = one_wide([ev, en]) if type == "box" else [ev, en]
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


func has_layer(layer: int) -> bool:
	return not _layers[layer].is_empty()


## One mesh holds at most MAX_SURFACES surfaces (a renderer limit); a batch with more
## materials than that gets extra child meshes for the rest.
const MAX_SURFACES := 256


func build(node_name := "Batch", layer := MAIN) -> MeshInstance3D:
	var instance: MeshInstance3D = null
	var mesh := ArrayMesh.new()
	for material in _layers[layer]:
		if mesh.get_surface_count() == MAX_SURFACES:
			instance = _attach(instance, mesh, node_name)
			mesh = ArrayMesh.new()
		var surface: Dictionary = _layers[layer][material]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays(surface), [], {}, GLOW_FORMAT if surface.has("runs") else 0)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return _attach(instance, mesh, node_name)


static func _arrays(surface: Dictionary) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	for chunk in surface["v"]:
		verts.append_array(chunk)
	for chunk in surface["n"]:
		normals.append_array(chunk)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	if surface.has("c"):
		var colors := PackedColorArray()
		for chunk in surface["c"]:
			colors.append_array(chunk)
		arrays[Mesh.ARRAY_COLOR] = colors
	if surface.has("runs"):
		var uv := PackedVector2Array()
		var codes := PackedFloat32Array()
		for run: Array in surface["runs"]:
			var windows: PackedVector2Array
			if run[3] != null:
				windows = run[3]
			else:
				windows = PackedVector2Array()
				windows.resize(run[0])
				windows.fill(Vector2(run[1], 0.0))
			uv.append_array(windows)
			var same := PackedFloat32Array()
			same.resize(run[0])
			same.fill(run[2])
			codes.append_array(same)
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_CUSTOM0] = codes
	return arrays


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
	if not _layers[FAR].is_empty():
		return build(node_name, FAR)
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


## A detailed mesh up close and the plain stand-in beyond `detail_range` meters; with the
## small things in FINE only close by, and shadows cast by SHADE alone when it has anything.
## How far a mesh is, is how far the middle of its box is: all of them get the same box, or
## there are places from where neither the detail nor the stand-in shows.
func build_with_far(node_name: String, detail_range: float) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	var near := build("Detail")
	var far := build_far("Far")
	far.visibility_range_begin = detail_range
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var parts: Array[MeshInstance3D] = [near]
	if not _layers[FINE].is_empty():
		var fine := build("Fine", FINE)
		fine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parts.append(fine)
	if not _layers[SHADE].is_empty():
		for part in [near] + near.get_children():
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shade := build("Shade", SHADE)
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		parts.append(shade)
	parts.append(far)
	var box := near.mesh.get_aabb()
	for part in parts:
		box = box.merge(part.mesh.get_aabb())
	for part in parts:
		for mesh in [part] + part.get_children():
			mesh.custom_aabb = box
			if part != far:
				mesh.visibility_range_end = FINE_RANGE if part.name == "Fine" else detail_range
		root.add_child(part)
	return root


static var _shared_far_material: StandardMaterial3D

static func _far_material() -> StandardMaterial3D:
	if _shared_far_material == null:
		_shared_far_material = StandardMaterial3D.new()
		_shared_far_material.vertex_color_use_as_albedo = true
		_shared_far_material.vertex_color_is_srgb = true  # (or the far city is paler than the near)
		_shared_far_material.roughness = 0.9
	return _shared_far_material
