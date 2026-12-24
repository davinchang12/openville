extends Node3D
## Has the graphics card make the programs it will need, before it needs them.
##
## The Compatibility renderer makes a program the first time something is drawn in a new way:
## with this shader, one by one or many at once, with or without a lamp or a searchlight on
## it. The page waits for it, which on many a laptop takes longer than several pictures; the
## first searchlight of a night wants dozens. So each look there is in the world is shown
## once in each of those ways, on something too small to see in front of the camera.

## How far in front of the camera (m), how far apart the three ways, and how big a thing is.
const AHEAD := 12.0
const APART := 1.5
const SIZE := 0.002
enum { UNLIT, BY_BEAM, BY_LAMP }

## What of a plain material decides which shader the engine writes for it.
const WHAT_COUNTS := ["transparency", "blend_mode", "cull_mode", "depth_draw_mode", "no_depth_test", "shading_mode",
	"diffuse_mode", "specular_mode", "disable_ambient_light", "disable_fog", "vertex_color_use_as_albedo", "vertex_color_is_srgb",
	"emission_enabled", "emission_operator", "normal_enabled", "rim_enabled", "clearcoat_enabled", "uv1_triplanar",
	"uv1_world_triplanar", "texture_filter", "texture_repeat", "disable_receive_shadows", "billboard_mode",
	"billboard_keep_scale", "grow", "distance_fade_mode", "proximity_fade_enabled"]

var _todo: Array[Array] = []  # [material, whether many at once, way]
var _shown: GeometryInstance3D
var _speck := QuadMesh.new()
var _specks := MultiMesh.new()


## `world`: whose looks these are.
func setup(world: Node) -> void:
	name = "ShaderWarmth"
	_speck.size = Vector2.ONE * SIZE
	_specks.transform_format = MultiMesh.TRANSFORM_3D
	_specks.mesh = _speck
	_specks.instance_count = 1
	_specks.set_instance_transform(0, Transform3D())
	var looks := _looks(world)
	for way in [UNLIT, BY_BEAM, BY_LAMP]:
		for look: Array in looks:
			_todo.append(look + [way])
	var beam := SpotLight3D.new()
	beam.spot_range = APART * 0.3
	beam.position = _place(BY_BEAM) + Vector3(0, 0, APART * 0.15)
	add_child(beam)
	var lamp := OmniLight3D.new()
	lamp.omni_range = APART * 0.3
	lamp.position = _place(BY_LAMP)
	add_child(lamp)


## Shows the next one, for one picture. False when there is none left.
func next() -> bool:
	if _shown:
		_shown.queue_free()
		_shown = null
	if _todo.is_empty():
		return false
	var camera := get_viewport().get_camera_3d()
	if camera:
		global_transform = camera.global_transform.translated_local(Vector3(0, 0, -AHEAD))
		_show(_todo.pop_front())
	return true


func _show(what: Array) -> void:
	if what[1]:
		_shown = MultiMeshInstance3D.new()
		_shown.multimesh = _specks
	else:
		_shown = MeshInstance3D.new()
		_shown.mesh = _speck
	_shown.material_override = what[0]
	_shown.position = _place(what[2])
	add_child(_shown)


## In a row across the picture, out of each other's light.
static func _place(way: int) -> Vector3:
	return Vector3((way - 1) * APART, 0, 0)


## Every look something in the world has, once: [a material that has it, many at once].
static func _looks(world: Node) -> Array[Array]:
	var found := {}
	for one: GeometryInstance3D in world.find_children("*", "GeometryInstance3D", true, false):
		var used: Array[Material] = [one.material_override, one.material_overlay]
		var mesh: Mesh = null
		if one is MeshInstance3D:
			mesh = one.mesh
			for i in one.get_surface_override_material_count():
				used.append(one.get_surface_override_material(i))
		elif one is MultiMeshInstance3D and one.multimesh:
			mesh = one.multimesh.mesh
		elif one is CPUParticles3D:
			mesh = one.mesh
		if mesh:
			for i in mesh.get_surface_count():
				used.append(mesh.surface_get_material(i))
		for material in used:
			if material:
				found[[_look(material), not one is MeshInstance3D]] = [material, not one is MeshInstance3D]
	var out: Array[Array] = []
	out.assign(found.values())
	return out


## Alike for two materials that are drawn by the same shader.
static func _look(material: Material) -> Variant:
	if material is ShaderMaterial:
		return material.shader
	return WHAT_COUNTS.map(func(what: String) -> Variant: return material.get(what))
