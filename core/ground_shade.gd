extends Node3D
## The soft dark patch where things meet the ground, for the steps of core/quality.gd that
## have no shadow map: without it people, cars, trees and houses seem to float. All of it
## is one flat square with one material, dark in the middle and soft at the edges, drawn
## many at a time:
## - what moves (people, vehicles, carts, bins) near the camera: one draw, laid every frame;
## - what stands (houses, lamp posts): one draw for the city and one for each settlement,
##   laid once, from the solid boxes they are made of;
## - what grows: one draw for each square of plants (terrain.gd).
##
## An instance's color says how it looks: red and green how much of it is fully dark across
## and along (the rest is the soft edge), blue how far off it is seen (in units of FAR), and
## alpha how dark it is.

const CityBuilder := preload("res://core/city_builder.gd")

const SHADES := &"ground_shade"
const FAR := 400.0

## What moves: seen up to here (m), and no more than so many.
const NEAR := 70.0
const MOST := 96
const MOVING: Array[StringName] = [&"player", &"npc", &"vehicle", &"on_wheels", &"world_item", &"prop"]
## What stands: seen up to here (m).
const STANDS_FAR := 70.0
## Seconds between two looks at what is near.
const LOOK := 0.4
## The camera has jumped this far (m): look again at once.
const JUMP := 8.0

const SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;

varying float off;

void vertex() {
	vec4 seen = VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0);
	off = length(seen.xyz);
	// (Drawn where it is, but a hand nearer, so uneven ground does not cut through it. Not in
	// the city: there the ground is level, and it would lie on the floors of the shops.)
	float level = step(abs((MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).y - 0.18), 0.006) * (1.0 - smoothstep(20.0, 60.0, off));
	seen.xyz *= 1.0 - min(0.08 / max(off, 0.1), 0.2) * (1.0 - level);
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	vec2 out_from = max(abs(UV * 2.0 - 1.0) - COLOR.rg, 0.0) / max(1.0 - COLOR.rg, 0.001);
	float edge = 1.0 - min(length(out_from), 1.0);
	float dark = COLOR.a * edge * edge * (3.0 - 2.0 * edge) * (1.0 - smoothstep(0.6, 1.0, off / (COLOR.b * 400.0)));
	// (Shade under the sky is blue, not black.)
	ALBEDO = vec3(0.03, 0.05, 0.1);
	ALPHA = dark;
}
"""

static var _shown := false
static var _square: QuadMesh

var _world: Node
var _moving: MultiMeshInstance3D
var _close: Dictionary = {}  # Node3D -> how the ground rises there, along x and z (m per m)
var _laid: Dictionary = {}  # Node3D -> [where it was and how the ground rose there, its patch]
## Blocks of the city whose houses have no shade yet.
var _unshaded: Array[Vector2i] = []
## What stands on those that have: block -> its patches, and the box they lie in. The ones
## near you are one draw, laid anew when others come near.
var _standing := {}
var _in_reach: Array = []
var _blocks: MultiMeshInstance3D
var _look_in := 0.0
var _looked_from := Vector3.INF


# --- One patch, and many in one draw ------------------------------------------------------

## A patch as a MultiMesh's buffer has it. `across`, `along`: half of the thing's size, as
## directions on the ground; `soft`: how far the edge goes beyond it (m).
static func patch(at: Vector3, across: Vector3, along: Vector3, soft: float, dark: float, reach: float) -> PackedFloat32Array:
	var wide := across.length()
	var long := along.length()
	var x := across / wide * (wide + soft) * 2.0
	var z := along / long * (long + soft) * 2.0
	return PackedFloat32Array([x.x, 0.0, z.x, at.x, x.y, 1.0, z.y, at.y, x.z, 0.0, z.z, at.z,
		wide / (wide + soft), long / (long + soft), reach / FAR, dark])


static func batch(buffer: PackedFloat32Array) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = _patch_mesh()
	many.instance_count = buffer.size() / 16
	if not buffer.is_empty():
		many.buffer = buffer
	var out := MultiMeshInstance3D.new()
	out.multimesh = many
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.visible = _shown
	out.add_to_group(SHADES)
	return out


static func _patch_mesh() -> QuadMesh:
	if _square == null:
		var material := ShaderMaterial.new()
		material.shader = Shader.new()
		material.shader.code = SHADER
		material.render_priority = -1  # under everything else that is see-through
		_square = QuadMesh.new()
		_square.orientation = PlaneMesh.FACE_Y
		_square.material = material
	return _square


## With a shadow map these would be a second shadow.
static func show_all(tree: SceneTree, on: bool) -> void:
	_shown = on
	for shade in tree.get_nodes_in_group(SHADES):
		shade.visible = on


# --- What stands --------------------------------------------------------------------------

## Once the world stands.
func setup(world: Node) -> void:
	_world = world
	_moving = batch(PackedFloat32Array())
	_moving.multimesh.instance_count = MOST
	_moving.multimesh.visible_instance_count = 0
	_moving.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	add_child(_moving)
	var comes_and_goes: bool = world.city != null and world.city.has_signal("block_solid")
	for body: StaticBody3D in world.find_children("*", "StaticBody3D", true, false):
		if world.terrain and world.terrain.is_ancestor_of(body) or comes_and_goes and world.city.is_ancestor_of(body):
			continue
		var patches := _feet(body)
		if patches.size() >= 16 * 4:  # (a door or a cart by itself is not worth a draw)
			var shade := batch(patches)
			shade.visibility_range_end = STANDS_FAR + shade.get_aabb().size.length() * 0.5
			add_child(shade)
	if comes_and_goes:
		# What stands on a block of the city has its shade once it is there, a block a frame.
		_blocks = batch(PackedFloat32Array())
		add_child(_blocks)
		world.city.block_solid.connect(func(block: Vector2i) -> void: _unshaded.append(block))
		_unshaded = world.city.plan.blocks.filter(func(block: Vector2i) -> bool: return world.city.solids_of(block) != null)


func _shade_block(block: Vector2i) -> void:
	var solids: StaticBody3D = _world.city.solids_of(block)
	if solids == null or _standing.has(block):
		return
	var patches := _feet(solids)
	if patches.is_empty():
		return
	var box := Rect2(patches[3], patches[11], 0.0, 0.0)
	for i in range(0, patches.size(), 16):
		box = box.expand(Vector2(patches[i + 3], patches[i + 11]))
	_standing[block] = {"patches": patches, "box": box}


## Puts the shade of the blocks in reach in the one draw they have.
func _lay_blocks(eye: Vector3) -> void:
	var near := _standing.keys().filter(func(block: Vector2i) -> bool:
		return (_standing[block]["box"] as Rect2).grow(STANDS_FAR).has_point(Vector2(eye.x, eye.z)))
	if near == _in_reach:
		return
	_in_reach = near
	var buffer := PackedFloat32Array()
	for block: Vector2i in near:
		buffer.append_array(_standing[block]["patches"])
	_blocks.multimesh.instance_count = buffer.size() / 16
	if not buffer.is_empty():
		_blocks.multimesh.buffer = buffer


## A patch under every solid box of a body that stands on the ground: not the ground
## itself, not what hangs over it, nor a thing you would step over.
func _feet(body: StaticBody3D) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	# (In front of a town's shops there is paving on the ground: above that too.)
	var shops: Variant = body.get_parent().get_meta("shops", 0)  # (a town's is a number, the city's a list)
	var above := 0.14 if shops is int and shops > 0 else 0.03
	for node in body.get_children():
		if not (node is CollisionShape3D and node.shape is BoxShape3D):
			continue
		var box: BoxShape3D = node.shape
		var at: Transform3D = node.global_transform
		var ground := _ground(at.origin)
		var foot := at.origin.y - box.size.y * 0.5
		if absf(foot - ground) > 0.6 or foot + box.size.y < ground + 0.7 or maxf(box.size.x, box.size.z) > 60.0:
			continue
		var post := maxf(box.size.x, box.size.z) < 0.6
		# (A thin wall is one of a room's: hardly any, or the room is dark all round.)
		var thin := minf(box.size.x, box.size.z) < 0.5
		var soft := 0.5 if post else (0.3 if thin else clampf(box.size.y * 0.5, 0.4, 1.8))
		out.append_array(patch(Vector3(at.origin.x, maxf(ground, foot) + above, at.origin.z),
				at.basis.x * box.size.x * 0.5, at.basis.z * box.size.z * 0.5, soft, 0.45 if post else (0.3 if thin else 0.5), STANDS_FAR))
	return out


func _in_town(at: Vector3) -> bool:
	return _world.world_gen == null or _world.world_gen.in_city(at.x, at.z)


func _ground(at: Vector3) -> float:
	if _in_town(at):
		return CityBuilder.ground_height(_world.city_cfg, at)
	return _world.world_gen.height(at.x, at.z)


## How the ground rises at a place. Level in the streets, and on a bridge.
func _rise(at: Vector3) -> Vector2:
	if _in_town(at):
		return Vector2.ZERO
	var h: float = _world.world_gen.height(at.x, at.z)
	if absf(h - at.y) > 1.0:
		return Vector2.ZERO
	return Vector2(_world.world_gen.height(at.x + 1.5, at.z) - h, _world.world_gen.height(at.x, at.z + 1.5) - h) / 1.5


# --- What moves ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _world == null:
		return
	if not _unshaded.is_empty():
		_shade_block(_unshaded.pop_back())
	if not _shown:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_look_in -= delta
	if _look_in <= 0.0 or camera.global_position.distance_to(_looked_from) > JUMP:
		_look_in = LOOK
		_looked_from = camera.global_position
		if _blocks:
			_lay_blocks(_looked_from)
		_close.clear()
		for group in MOVING:
			for thing in get_tree().get_nodes_in_group(group):
				if thing is Node3D and _close.size() < MOST and not _close.has(thing) and camera.global_position.distance_to(thing.global_position) < NEAR * 1.2:
					_close[thing] = _rise(thing.global_position)
	lay()


## The patches under what is near, where it is now. (Most of it stands still.)
func lay() -> void:
	var buffer := PackedFloat32Array()
	if _laid.size() > MOST * 2:
		_laid.clear()
	for thing: Variant in _close:
		# (Not under a boat, nor under whoever is at a wheel: their vehicle has its own.)
		if is_instance_valid(thing) and thing.is_inside_tree() and thing.is_visible_in_tree() and not thing.get("water") and not thing.get("vehicle"):
			var here := [thing.global_transform, _close[thing]]
			if not _laid.has(thing) or _laid[thing][0] != here:
				_laid[thing] = [here, _under(thing, _close[thing])]
			buffer.append_array(_laid[thing][1])
	var many := _moving.multimesh
	many.visible_instance_count = buffer.size() / 16
	buffer.resize(MOST * 16)
	many.buffer = buffer


func _under(thing: Node3D, rise: Vector2) -> PackedFloat32Array:
	var at := thing.global_position
	var across := thing.global_basis.x.normalized()
	var along := thing.global_basis.z.normalized()
	across.y = across.x * rise.x + across.z * rise.y
	along.y = along.x * rise.x + along.z * rise.y
	var dark := 0.55
	# In the air it stays on the ground below, fainter the higher.
	if thing.get("on_ground") == false or (thing.is_in_group("player") and not thing.is_on_floor()):
		var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 6.0, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(down)
		if hit.is_empty():
			return PackedFloat32Array()
		dark *= clampf(1.0 - (at.y - hit["position"].y) / 6.0, 0.0, 1.0)
		at.y = hit["position"].y
	var size := _size(thing)
	at += across * size.position.x + along * size.position.y + Vector3.UP * 0.02
	return patch(at, across * size.size.x, along * size.size.y, 0.4, dark, NEAR)


## Half of how wide and long a thing is on the ground, and where its middle is.
static func _size(thing: Node3D) -> Rect2:
	if not thing.has_meta(&"stands_on"):
		var out := Rect2(Vector2.ZERO, Vector2(0.18, 0.16))  # a person
		if not thing.is_in_group("player") and not thing.is_in_group("npc"):
			for solid: CollisionShape3D in thing.find_children("*", "CollisionShape3D", true, false):
				if solid.shape is BoxShape3D:
					out = Rect2(solid.position.x, solid.position.z, solid.shape.size.x * 0.46, solid.shape.size.z * 0.46)
					break
		thing.set_meta(&"stands_on", out)
	return thing.get_meta(&"stands_on")
