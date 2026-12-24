extends Node3D
## The shade things throw on the ground in the sun, for the steps of core/quality.gd that
## have no shadow map: without it a street at noon is as flat as a drawing. Whatever throws
## one is drawn once more, laid flat on the ground the way the light comes, and tints what
## is there:
## - a block of the city: the big masses it has for the shadow map (MeshBatcher.SHADE), one
##   draw a block, near ones only;
## - people and vehicles close by: a plain figure and a plain car, many in one draw.
##
## Where two of them overlap it is no darker (the stencil says who was there first), nothing
## is read back or blurred, and at night, under cloud and in rain there is none: how long and
## how strong it is, core/day_night.gd says in the shader global `sun_slant`.

const CityShapes := preload("res://core/city_shapes.gd")

const SHADES := &"sun_shade"
## How far off a block's shade is drawn (m, to its middle); it has faded by FADED in the
## shader before that.
const FAR := 150.0
const NEAR := 60.0
const MOST := 64

static var _shown := false
static var _material: ShaderMaterial
static var _moving_material: ShaderMaterial

## Whether each thing has the sun on it, looked at a few a frame: nobody throws a shade in a
## shop, nor in the shade of a house.
var _sunny := {}
var _ask := 0
var _people: MultiMeshInstance3D
var _cars: MultiMeshInstance3D


static func shown() -> bool:
	return _shown


## With a shadow map these would be a second shadow, and the plainest steps go without.
static func show_all(tree: SceneTree, on: bool) -> void:
	_shown = on
	for shade in tree.get_nodes_in_group(SHADES):
		shade.visible = on


## The shade of what stands on the city's ground, from its mesh for the shadow map.
static func thrown(mesh: Mesh) -> MeshInstance3D:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://core/sun_shade.gdshader")
		_material.render_priority = -3  # under the soft patches where things touch the ground
	var out := MeshInstance3D.new()
	out.name = "SunShade"
	out.mesh = mesh
	out.material_override = _material
	# (It reaches as far beyond what throws it as the shader lets it.)
	out.custom_aabb = mesh.get_aabb().grow(40.0)
	out.visibility_range_end = FAR
	_make_shade(out)
	return out


static func _make_shade(node: GeometryInstance3D) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = _shown
	node.add_to_group(SHADES)


func _ready() -> void:
	_people = _many(_figure())
	_cars = _many(_car())


func _many(shape: Array) -> MultiMeshInstance3D:
	if _moving_material == null:
		_moving_material = ShaderMaterial.new()
		_moving_material.shader = load("res://core/sun_shade.gdshader")
		_moving_material.set_shader_parameter("lift", 0.03)
		_moving_material.set_shader_parameter("foot", 0.0)
		_moving_material.render_priority = -2
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = shape[0]
	arrays[Mesh.ARRAY_NORMAL] = shape[1]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _moving_material)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = MOST
	many.visible_instance_count = 0
	var out := MultiMeshInstance3D.new()
	out.multimesh = many
	out.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	_make_shade(out)
	add_child(out)
	return out


## Someone standing: legs, a body with its arms, a head, by their outline alone.
static func _figure() -> Array:
	return CityShapes.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 0.45, 0), Vector3(0, 0.9, 0), Vector3(0, 1.35, 0), Vector3(0, 1.47, 0), Vector3(0, 1.55, 0), Vector3(0, 1.72, 0), Vector3(0, 1.83, 0)]),
			PackedFloat32Array([0.1, 0.12, 0.2, 0.24, 0.1, 0.07, 0.12, 0.05]), 6)


## A car of 1 m each way with its cabin over the middle.
static func _car() -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	for part: Array in [[CityShapes.plan(1.0, 1.0, [0.12, 0.12, 0.12, 0.12], 3), 0.0, 0.58], [CityShapes.plan(0.84, 0.5, [0.1, 0.1, 0.1, 0.1], 3), 0.5, 1.0]]:
		var shape := CityShapes.extrude(part[0], part[1], part[2])
		v.append_array(shape[0])
		n.append_array(shape[1])
	return [v, n]


## Under what is near: `things` as core/ground_shade.gd found them, each with how the ground
## rises there (m per m along x and z).
func lay(things: Dictionary, to_sun: Vector3) -> void:
	_look(things, to_sun)
	var people := PackedFloat32Array()
	var cars := PackedFloat32Array()
	for thing: Variant in things:
		if not is_instance_valid(thing) or not thing.is_inside_tree() or not thing.is_visible_in_tree() or thing.get("water") or thing.get("vehicle") or not _on_the_ground(thing) or not _sunny.get(thing, false):
			continue
		var rise: Vector2 = things[thing]
		var at: Transform3D = thing.global_transform
		var car: bool = thing.is_in_group("vehicle")
		if car:
			var size := _size(thing)
			at = at * Transform3D(Basis.from_scale(size.size), Vector3(size.get_center().x, 0, size.get_center().z))
		elif not thing.is_in_group("player") and not thing.is_in_group("npc"):
			continue
		# (Leaning with the ground, so that what the shader lays flat lies on a slope too.)
		var x := at.basis.x + Vector3.UP * (at.basis.x.x * rise.x + at.basis.x.z * rise.y)
		var z := at.basis.z + Vector3.UP * (at.basis.z.x * rise.x + at.basis.z.z * rise.y)
		var one := PackedFloat32Array([x.x, at.basis.y.x, z.x, at.origin.x, x.y, at.basis.y.y, z.y, at.origin.y, x.z, at.basis.y.z, z.z, at.origin.z])
		if car:
			cars.append_array(one)
		else:
			people.append_array(one)
	_put(_people, people)
	_put(_cars, cars)


const LOOKS := 2

func _look(things: Dictionary, to_sun: Vector3) -> void:
	var all := things.keys()
	if all.is_empty():
		_sunny.clear()
		return
	if _sunny.size() > MOST * 4:
		_sunny.clear()
	var space := get_world_3d().direct_space_state
	for k in mini(LOOKS, all.size()):
		_ask = (_ask + 1) % all.size()
		var thing: Variant = all[_ask]
		if is_instance_valid(thing) and thing.is_inside_tree():
			var from: Vector3 = thing.global_position + Vector3.UP * 2.3
			_sunny[thing] = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + to_sun * 60.0, 1)).is_empty()


static func _put(shade: MultiMeshInstance3D, buffer: PackedFloat32Array) -> void:
	var count := mini(buffer.size() / 12, MOST)
	buffer.resize(MOST * 12)
	shade.multimesh.buffer = buffer
	shade.multimesh.visible_instance_count = count


static func _on_the_ground(thing: Node3D) -> bool:
	return thing.get("on_ground") != false and (not thing.is_in_group("player") or thing.is_on_floor())


## The box a vehicle fills, in its own space.
static func _size(thing: Node3D) -> AABB:
	if not thing.has_meta(&"throws"):
		var out := AABB(Vector3(-0.9, 0, -2.1), Vector3(1.8, 1.45, 4.2))
		var model: Variant = thing.get("_model")
		if model is Node3D and model.has_meta("aabb"):
			out = model.get_meta("aabb")
		thing.set_meta(&"throws", out)
	return thing.get_meta(&"throws")
