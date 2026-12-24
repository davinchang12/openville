extends RefCounted
## A chain-link fence with wire along its top, round a yard, open where the gate is. You
## see through it, and so does everyone; it stops who walks or drives into it. (It is on
## the props' layer: only what is on the world's own stops a look, or the camera.)

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const LAYER := 8
const POST_EVERY := 3.2

static var _link: StandardMaterial3D


## Along these points, one after another (local to `yard`, a core/yard.gd).
static func along(yard: Node3D, line: Array[Vector3], high: float) -> void:
	var stop := StaticBody3D.new()
	stop.collision_layer = LAYER
	stop.collision_mask = 0
	yard.add_child(stop)
	var steel := Color("8f969b")
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for k in line.size() - 1:
		var from := line[k]
		var to := line[k + 1]
		var long := from.distance_to(to)
		var way := (to - from) / long
		var posts := ceili(long / POST_EVERY)
		for i in posts + 1:
			var foot := from.lerp(to, float(i) / posts)
			yard.pole(foot, foot + Vector3(0, high, 0), 0.07, steel)
			var out := Vector3(way.z, 0, -way.x)
			yard.pole(foot + Vector3(0, high, 0), foot + out * 0.32 + Vector3(0, high + 0.36, 0), 0.05, steel)
		var over := Vector3(way.z, 0, -way.x)
		yard.pole(from + Vector3(0, high, 0), to + Vector3(0, high, 0), 0.05, steel)
		for wire: float in [0.4, 0.7, 1.0]:
			yard.pole(from + over * 0.32 * wire + Vector3(0, high + 0.36 * wire, 0), to + over * 0.32 * wire + Vector3(0, high + 0.36 * wire, 0), 0.022, Color("6d7479"))
		var up := Vector3(0, high, 0)
		points.append_array([from, from + up, to + up, from, to + up, to])
		for corner: Vector2 in [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)]:
			uvs.append(Vector2(corner.x * long, corner.y * high))
			normals.append(over)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.16, high + 0.4, long)
		shape.shape = box
		shape.transform = Transform3D(Basis.looking_at(way, Vector3.UP), (from + to) * 0.5 + Vector3(0, high * 0.5 + 0.2, 0))
		stop.add_child(shape)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var drawn := MeshInstance3D.new()
	drawn.name = "Links"
	drawn.mesh = mesh
	drawn.material_override = _links()
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drawn.visibility_range_end = 220.0
	yard.add_child(drawn)


## Wire in diamonds, four to the metre: a small picture made once, that fades to a haze
## with the distance as its smaller copies do.
static func _links() -> StandardMaterial3D:
	if _link:
		return _link
	const SIZE := 64
	var picture := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var a := absf(fposmod(x + y, SIZE / 2.0) - SIZE / 4.0)
			var b := absf(fposmod(x - y, SIZE / 2.0) - SIZE / 4.0)
			var cover := clampf(2.4 - minf(a, b), 0.0, 1.0)
			picture.set_pixel(x, y, Color(0.62, 0.65, 0.67, cover))
	picture.generate_mipmaps()
	_link = StandardMaterial3D.new()
	_link.albedo_texture = ImageTexture.create_from_image(picture)
	_link.uv1_scale = Vector3(2.0, 2.0, 1.0)
	_link.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_link.cull_mode = BaseMaterial3D.CULL_DISABLED
	_link.metallic = 0.3
	_link.roughness = 0.6
	_link.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _link
