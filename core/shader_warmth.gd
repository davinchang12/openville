extends Node3D
## Has the graphics card make the programs it will need, before it needs them.
##
## The Compatibility renderer makes a program the first time something is drawn in a new way:
## with this shader, one by one or many at once, with or without a lamp or a searchlight on
## it. The page waits for it, which on many a laptop takes longer than several pictures; the
## first searchlight of a night wants dozens. So each look there is in the world, or will be
## (_later), is shown once in each of those ways, on something too small to see in front of
## the camera.

const SkidMarks := preload("res://core/skid_marks.gd")
const FuelTrail := preload("res://core/fuel_trail.gd")
const VehicleDamage := preload("res://core/vehicle_damage.gd")
const GroundFire := preload("res://core/ground_fire.gd")
const Helicopter := preload("res://core/helicopter.gd")
const Spotter := preload("res://core/spotter.gd")
const AnimalBody := preload("res://core/animal_body.gd")
const Canopy := preload("res://core/canopy.gd")
const VehicleSecurity := preload("res://core/vehicle_security.gd")

## How far in front of the camera (m), how far apart the four ways, and how big a thing is.
const AHEAD := 12.0
const APART := 1.5
const SIZE := 0.002
## So many are shown in one picture: a weak device gives the title few pictures.
const AT_A_TIME := 2
enum { UNLIT, BY_BEAM, BY_LAMP, BY_BOTH }

## What of a plain material decides which shader the engine writes for it.
const WHAT_COUNTS := ["transparency", "blend_mode", "cull_mode", "depth_draw_mode", "no_depth_test", "shading_mode",
	"diffuse_mode", "specular_mode", "disable_ambient_light", "disable_fog", "vertex_color_use_as_albedo", "vertex_color_is_srgb",
	"emission_enabled", "emission_operator", "normal_enabled", "rim_enabled", "clearcoat_enabled", "uv1_triplanar",
	"uv1_world_triplanar", "texture_filter", "texture_repeat", "disable_receive_shadows", "billboard_mode",
	"billboard_keep_scale", "grow", "distance_fade_mode", "proximity_fade_enabled"]

## And of words in the world, whose materials are the engine's own.
const WHAT_COUNTS_OF_WORDS := ["font", "shaded", "double_sided", "no_depth_test", "fixed_size", "billboard", "alpha_cut", "texture_filter"]

## Of what comes later, for good: a program goes when the last material that needs it does.
static var _kept: Array[Material] = []

var _todo: Array[Array] = []  # [material or what counts of words, whether many at once, way]
var _for_later := 0  # so many of those are left when a street has been shown by day and by lamplight
var _shown: Array[GeometryInstance3D] = []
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
	var later := _later(world)
	_kept.assign(later.keys())
	var streets := _once(_of_a_city())
	var looks := _looks(world, streets, later)
	for some: Array in [streets.values(), looks.values()]:
		for way in [UNLIT, BY_LAMP, BY_BEAM, BY_BOTH]:  # (lamps are met sooner than searchlights)
			for look: Array in some:
				_todo.append(look + [way])
	_for_later = _todo.size() - streets.size() * 2
	_show_flat(world)
	for way in [BY_BEAM, BY_BOTH]:
		var beam := SpotLight3D.new()
		beam.spot_range = APART * 0.3
		beam.position = _place(way) + Vector3(0, 0, APART * 0.15)
		add_child(beam)
	for way in [BY_LAMP, BY_BOTH]:
		var lamp := OmniLight3D.new()
		lamp.omni_range = APART * 0.3
		lamp.position = _place(way)
		add_child(lamp)


## Is a street drawn from now on without a new program, by day and by lamplight? (What a searchlight
## wants, and what is in no street, would keep a phone in the dark for three seconds more.)
func has_shown_a_street() -> bool:
	return _todo.size() <= _for_later


## Shows the next ones, for one picture, `times` as many as usual. False when there is none left.
func next(times := 1) -> bool:
	for one in _shown:
		one.queue_free()
	_shown.clear()
	if _todo.is_empty():
		return false
	var camera := get_viewport().get_camera_3d()
	if camera:
		global_transform = camera.global_transform.translated_local(Vector3(0, 0, -AHEAD))
		for k in mini(AT_A_TIME * times, _todo.size()):
			_show(_todo.pop_front())
	return true


func _show(what: Array) -> void:
	var one: GeometryInstance3D
	if what[0] is Array:
		one = Label3D.new()
		for i in WHAT_COUNTS_OF_WORDS.size():
			one.set(WHAT_COUNTS_OF_WORDS[i], what[0][i])
		one.text = "o"
		one.pixel_size = SIZE / one.font_size
	elif what[1]:
		one = MultiMeshInstance3D.new()
		one.multimesh = _specks
	else:
		one = MeshInstance3D.new()
		one.mesh = _speck
	if what[0] is Material:
		one.material_override = what[0]
	one.position = _place(what[2])
	add_child(one)
	_shown.append(one)


## What is drawn on the screen itself with a shader of its own (the map, the way on it), all
## at once: a corner of it and a shape, too faint to see.
func _show_flat(world: Node) -> void:
	var found := {}
	for one: CanvasItem in world.find_children("*", "CanvasItem", true, false):
		if one.material is ShaderMaterial:
			found[one.material.shader] = one.material
	for material: ShaderMaterial in found.values():
		var spot := Node2D.new()
		spot.material = material
		spot.modulate.a = 0.02
		spot.draw.connect(func() -> void:
			spot.draw_rect(Rect2(0, 0, 1, 1), Color.WHITE)
			spot.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(1, 0), Vector2(0, 1)]), Color.WHITE))
		add_child(spot)


## In a row across the picture, out of each other's light.
static func _place(way: int) -> Vector3:
	return Vector3((way - 1.5) * APART, 0, 0)


## What some materials look like, each look once: what tells it from others -> [a material that has
## it, many at once (none of these)].
static func _once(materials: Array[Material]) -> Dictionary:
	var out := {}
	for material in materials:
		out[[_look(material), false]] = [material, false]
	return out


## Every look something in the world has or will have (`later`), once, but for `known`: likewise (for
## words, what counts of them instead of a material).
static func _looks(world: Node, known: Dictionary, later: Dictionary) -> Dictionary:
	var found := {}
	for one: GeometryInstance3D in world.find_children("*", "GeometryInstance3D", true, false):
		if one.get_viewport() != world.get_viewport():
			continue  # (core/sun_shade.gd draws its own as soon as it is there)
		if one is Label3D:
			var words := WHAT_COUNTS_OF_WORDS.map(func(what: String) -> Variant: return one.get(what))
			found[words] = [words, false]
			continue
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
	for material: Material in later:
		found.merge({[_look(material), later[material]]: [material, later[material]]})
	for look: Array in known:
		found.erase(look)
	return found


## What the blocks of a city are drawn with, and the rooms in them (core/city_block.gd,
## core/city_far.gd): hardly any of them stands yet when the title opens. These come first, for whoever is quick to leave the
## title goes out into a street: with the houses afar near the end of the list, one time in two they
## stopped the game at the first lamp and searchlight that reached one of them.
static func _of_a_city() -> Array[Material]:
	# (Rooms are built as you come near them, on foot or in a chase, and each has a material of its own.)
	var out: Array[Material] = [Materials.built_material(), Materials.far_material(), Materials.street_material(), Materials.shade_material(), Materials.room_material()]
	for kind: String in Materials.SURFACES.keys() + Materials.GLOWING + ["lacquer", "metal", "asphalt"]:
		out.append(Materials.kind_material(kind))
	for look: Material in [Materials.built_material(), Materials.kind_material("foliage")]:
		_kept.append(Materials.dissolving(look))
		out.append(_kept[-1])
	return out


## What nothing in the world looks like until something happens: a skid, spilt fuel, a car
## that smokes, burns and burns out, its window in crumbs, a helicopter and its beam, a parachute, an animal
## and its tracks, all there is under water. Each with whether it is drawn many at once: in the way it is
## not, it would keep the title for nothing.
static func _later(world: Node) -> Dictionary:
	var tree := world.get_tree()
	var trail := FuelTrail.of(tree)
	var damage := VehicleDamage.new()
	var fire := GroundFire.new()
	var canopy := Canopy.new()
	Spotter._cone_of_light()
	var out := {
		SkidMarks.of(tree).multimesh.mesh.material: true,
		trail._puddles.multimesh.mesh.material: true,
		trail._fire.multimesh.mesh.material: true,
		VehicleDamage._charred(): false,
		damage._particles(Color.WHITE, 1, 1.0, 1.0, 1.0).mesh.material: true,
		fire._cloud(1, 1.0, Vector2.ONE, 1.0, true).mesh.material: true,
		Helicopter._blur(): false,
		Spotter._beam_material: false,
		canopy.material_override: false,
		VehicleSecurity._crumbs().surface_get_material(0): false,
		AnimalBody.material(Content.kinds("animals")["base.dog"], 0): false,
		world.systems["hunting"].signs.look(): true,
	}
	damage.free()
	fire.free()
	canopy.free()
	# (The country, where the title is in town.)
	if world.terrain:
		for plants: Material in world.terrain.looks() + world.terrain.undergrowth().looks():
			out[plants] = true
		out[Materials.track_material()] = false
	# (And what is seen only at sea and under it.)
	for name: String in ["diving", "sea_life", "wakes"]:
		out.merge(world.systems[name].looks())
	return out


## Alike for two materials that are drawn by the same shader.
static func _look(material: Material) -> Variant:
	if material is ShaderMaterial:
		return material.shader
	return WHAT_COUNTS.map(func(what: String) -> Variant: return material.get(what))
