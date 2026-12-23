extends RefCounted
## Merges many primitive parts into one mesh with one surface per material.
## A whole city block (thousands of parts) becomes one node and a few draw calls.
##
## Parts are "unit" primitives (1 m box, 1 m diameter cylinder/sphere...) placed with a
## transform whose basis carries the size. Materials use world-space triplanar mapping,
## so the merged mesh needs only positions and normals.
##
## A street is colorful, and a material for each color is a draw call for each: put() keeps
## the color in the vertices instead, so everything made of the same stuff is one surface
## however many colors it has. What it glows with at night (a window, a lamp, neon) is kept
## there too. And each part goes in the layers it is needed in:
##   MAIN   seen up to the range given to build_with_far()
##   FINE   small things, only drawn close by (FINE_RANGE)
##   FAR    what stands in for MAIN from further away
##   SHADE  the big masses, drawn only into the shadow map (nothing else casts a shadow)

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


## What a part is made of, as far as drawing it goes. Kinds that look alike share one.
const STUFF := {
	"concrete": "paint", "sign": "paint", "wood": "paint", "cloth": "paint", "rubber": "paint",
	"dark": "paint", "skin": "paint", "metal": "plastic", "glass": "window",
}
static var _stuff: Dictionary = {}

## The one material of a kind, colored by its vertices. It is a material of Materials' own
## (so windows and lamps come on at night with all the others), asked for by a color nobody
## else asks for.
static func stuff(kind: String) -> StandardMaterial3D:
	kind = STUFF.get(kind, kind)
	if not _stuff.has(kind):
		var m := Materials.get_material(Color("fdfeff"), kind)
		m.albedo_color = Color.WHITE
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		if kind == "paint":
			# Broad, faint weathering: the shared grime is made for small models, and on a
			# wall it reads as camouflage.
			m.albedo_texture = _weathering()
			m.uv1_scale = Vector3.ONE * 0.11
			m.normal_scale = 0.15
		if kind == "foliage":
			m.cull_mode = BaseMaterial3D.CULL_DISABLED  # (a frond is one leaf thick)
		if kind in ["window", "light"]:
			m.emission = Color.WHITE
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			m.emission_texture = _glow_chart()
			m.emission_on_uv2 = true
		_stuff[kind] = m
	return _stuff[kind]


static func _weathering() -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.012
	noise.fractal_octaves = 6
	noise.fractal_gain = 0.6
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.86, 0.85, 0.83))
	ramp.set_color(1, Color(1, 1, 1))
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.generate_mipmaps = true
	texture.noise = noise
	texture.color_ramp = ramp
	return texture


## Every color a part can glow with, 16 steps of each of red, green and blue: a part's
## second UV says which (glow_at()).
static func _glow_chart() -> ImageTexture:
	var image := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for i in 4096:
		image.set_pixel(i % 64, i / 64, Color((i % 16) / 15.0, (i / 16 % 16) / 15.0, (i / 256) / 15.0))
	return ImageTexture.create_from_image(image)


static func glow_at(color: Color) -> Vector2:
	var i := roundi(color.r * 15.0) + roundi(color.g * 15.0) * 16 + roundi(color.b * 15.0) * 256
	return Vector2((i % 64 + 0.5) / 64.0, (i / 64 + 0.5) / 64.0)


## A shape ([vertices, normals] or [vertices, normals, colors]) of a kind and a color in one
## of the layers. glow: what it shines with at night, for a "window" or a "light".
func put(shape: Array, xform: Transform3D, color: Color, kind: String, layer := MAIN, glow := Color.BLACK) -> void:
	var material: Material = stuff(kind)
	var surfaces := _layers[layer]
	if not surfaces.has(material):
		surfaces[material] = {"v": [], "n": [], "size": PackedFloat32Array(), "c": [], "glow": PackedVector2Array()}
	var surface: Dictionary = surfaces[material]
	surface["v"].append(xform * (shape[0] as PackedVector3Array))
	surface["n"].append(Transform3D(xform.basis.inverse().transposed(), Vector3.ZERO) * (shape[1] as PackedVector3Array))
	if shape.size() > 2:
		surface["c"].append(shape[2])
	else:
		var colors := PackedColorArray()
		colors.resize(shape[0].size())
		colors.fill(color)
		surface["c"].append(colors)
	surface["glow"].append(glow_at(glow))
	part_count += 1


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


func build(node_name := "Batch", layer := MAIN) -> MeshInstance3D:
	var instance: MeshInstance3D = null
	var mesh := ArrayMesh.new()
	for material in _layers[layer]:
		if mesh.get_surface_count() == MAX_SURFACES:
			instance = _attach(instance, mesh, node_name)
			mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays(_layers[layer][material], material))
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return _attach(instance, mesh, node_name)


static func _arrays(surface: Dictionary, material: Material) -> Array:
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
		if material is StandardMaterial3D and material.emission_on_uv2:
			var glows := PackedVector2Array()
			for i in surface["c"].size():
				var one := PackedVector2Array()
				one.resize(surface["c"][i].size())
				one.fill(surface["glow"][i])
				glows.append_array(one)
			arrays[Mesh.ARRAY_TEX_UV2] = glows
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
		var color := Color.WHITE
		if material is StandardMaterial3D:
			color = (material as StandardMaterial3D).albedo_color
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
		_shared_far_material.roughness = 0.9
	return _shared_far_material
