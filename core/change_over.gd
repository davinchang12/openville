extends RefCounted
## A block of the city takes the place of what stood in for it from afar (core/city_stream.gd),
## or gives it back: not at once, but a speck of it here and a speck there, until all of it is.
## What stands in for it waits behind it meanwhile, a little drawn in (core/facade.gdshader).

## Long enough not to catch the eye, and no longer: until then both are drawn.
const SECONDS := 0.5
const ON := &"change_over"


## `then`: called when it is over.
static func begin(block: Node3D, comes: bool, then: Callable) -> void:
	if is_on(block):
		(block.get_meta(ON) as Tween).kill()
	var looks := {}  # what it is made of -> the same, coming or going
	for part in _parts(block):
		for i in part.mesh.get_surface_count():
			var look := part.mesh.surface_get_material(i)
			if not looks.has(look):
				looks[look] = Materials.dissolving(look)
			part.set_surface_override_material(i, looks[look])
	var tween := block.create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_interval(SECONDS)
	for look: ShaderMaterial in looks.values():
		if look:
			tween.tween_property(look, "shader_parameter/there", 1.0 if comes else 0.0, SECONDS).from(0.0 if comes else 1.0)
	tween.chain().tween_callback(func() -> void:
		block.remove_meta(ON)
		for part in _parts(block):
			for i in part.get_surface_override_material_count():
				part.set_surface_override_material(i, null)
		then.call())
	block.set_meta(ON, tween)


static func is_on(block: Node3D) -> bool:
	return block.has_meta(ON)


## All the rest of it now.
static func finish(block: Node3D) -> void:
	if is_on(block):
		(block.get_meta(ON) as Tween).custom_step(SECONDS * 2.0)


static func _parts(block: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for part: MeshInstance3D in block.find_children("*", "MeshInstance3D", true, false):
		if part.mesh and part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			out.append(part)
	return out
