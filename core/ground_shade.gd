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
const Screen := preload("res://core/screen.gd")
const Onward := preload("res://core/onward.gd")

const SHADES := &"ground_shade"
const FAR := 400.0

## What moves: seen up to here (m), and no more than so many.
const NEAR := 70.0
const MOST := 96
const SOFT := 0.4
const MOVING: Array[StringName] = [&"player", &"npc", &"animal", &"vehicle", &"on_wheels", &"world_item", &"prop"]
## What stands: seen up to here (m).
const STANDS_FAR := 70.0
## Seconds between two looks at what is near.
const LOOK := 0.4
## So many of a block's boxes in one step. Put down this far from where you were (m), or with
## nobody playing, it is as many as go into this much of a picture's time, until the blocks in
## reach have theirs.
const SOME := 8
const ELSEWHERE := 90.0
const IN_THE_DARK := 0.5
## The camera has jumped this far (m): look again at once.
const JUMP := 8.0
## The share of a picture's time that goes to it, and on average where there is little left of it.
const SLICE := 0.06
const SLICE_LEAST := 0.02
const HIDDEN := Transform3D(Basis.IDENTITY, Vector3(0, -1e6, 0))

const SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;

#include "res://core/mirrored.gdshaderinc"
#define NO_LIGHT
#include "res://core/sunlight.gdshaderinc"

varying float off;
varying float left;  // of it: in the shade of a house there is less to darken, and a tree has shade of its own

void vertex() {
	vec4 seen = VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0);
	off = length(seen.xyz);
	// (Drawn where it is, but a hand nearer, so uneven ground does not cut through it. Not in
	// the city: there the ground is level, and it would lie on the floors of the shops.)
	float level = step(abs((MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).y - 0.18), 0.006) * (1.0 - smoothstep(20.0, 60.0, off));
	// (What is wide and soft, as under a tree, lies over more of the ground's folds.)
	float nearer = 0.08 + 0.035 * length(MODEL_MATRIX[0].xyz) * (1.0 - COLOR.r);
	seen.xyz *= 1.0 - min(nearer / max(off, 0.1), 0.2) * (1.0 - level);
	POSITION = PROJECTION_MATRIX * seen;
	vec3 middle = MODEL_MATRIX[3].xyz;
	left = mix(0.75, 1.0, sun_at(middle.xz, middle.y, 0.0, vec2(0.0))) * (COLOR.a >= 2.0 && shade_now.x > 0.0 ? 0.5 : 1.0);
}

void fragment() {
	vec2 out_from = max(abs(UV * 2.0 - 1.0) - COLOR.rg, 0.0) / max(1.0 - COLOR.rg, 0.001);
	float edge = 1.0 - min(length(out_from), 1.0);
	// (It runs up to a trunk's foot and fades out under it: whole, it would lie over the bark, with an edge.)
	float twos = floor(COLOR.a * 0.5);
	float hollow = twos * 0.01;
	float round_it = hollow > 0.0 ? smoothstep(hollow * 0.66, hollow, length(UV * 2.0 - 1.0)) : 1.0;
	float dark = (COLOR.a - twos * 2.0) * left * round_it * edge * edge * (3.0 - 2.0 * edge) * (1.0 - smoothstep(0.6, 1.0, off / (COLOR.b * 400.0)));
	// (Shade under the sky is blue, not black.)
	ALBEDO = vec3(0.03, 0.05, 0.1);
	ALPHA = dark;
}
"""

static var _shown := false
static var _square: QuadMesh

var _world: Node
var _moving: MultiMeshInstance3D
# What is near, and of each: how the ground rises there, along x and z (m per m), where it was
# when its patch was laid (HIDDEN: it has none), and that patch, as the buffer has it.
var _close: Array = []
var _rises := PackedVector2Array()
var _at: Array[Transform3D] = []
var _buffer := PackedFloat32Array()
## Of each: it stood where it was when it was last looked at. Where the device has little to
## spare (Screen.sparing) those are looked at in turn, one in IN_TURN of them a picture.
const IN_TURN := 4
var _stood := PackedByteArray()
var _turn := 0
## Blocks of the city whose houses have no shade yet.
var _unshaded: Array[Vector2i] = []
var _shading := {}  # the one that is being seen to: its block, body, the next of its boxes, the patches so far
var _waited := 0  # pictures, for one with time left in it
var _eye := Vector3.INF
var _put_at := Vector3.INF  # you were put down here, and not all in reach had its shade yet
## What stands on those that have: block -> its patches, and the box they lie in. The ones
## near you are one draw, laid anew when others come near.
var _standing := {}
var _in_reach: Array = []
var _blocks: MultiMeshInstance3D
var _look_in := 0.0
var _looked_from := Vector3.INF


# --- One patch, and many in one draw ------------------------------------------------------

## A patch as a MultiMesh's buffer has it. `across`, `along`: half of the thing's size, as
## directions on the ground; `soft`: how far the edge goes beyond it (m); `dark`: 1 at most;
## `hollow`: how much of its middle is left out, of all its width (0 to 1).
static func patch(at: Vector3, across: Vector3, along: Vector3, soft: float, dark: float, reach: float, hollow := 0.0) -> PackedFloat32Array:
	var wide := across.length()
	var long := along.length()
	var x := across / wide * (wide + soft) * 2.0
	var z := along / long * (long + soft) * 2.0
	return PackedFloat32Array([x.x, 0.0, z.x, at.x, x.y, 1.0, z.y, at.y, x.z, 0.0, z.z, at.z,
		wide / (wide + soft), long / (long + soft), reach / FAR, dark + 2.0 * roundf(hollow * 100.0)])  # (two in one number: `dark` is 1 at most)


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
	process_priority = 3  # (after the city and its rooms: core/screen.gd)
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


## Is any block in reach still without?
func _wanting() -> bool:
	return _unshaded.any(func(block: Vector2i) -> bool: return _world.city.metres_to(block, _eye) < STANDS_FAR)


func _shade_on(eye: Vector3) -> void:
	if eye.distance_to(_eye) > ELSEWHERE:
		_put_at = eye
		_shading = {}
	_eye = eye
	var began := Time.get_ticks_usec()
	if eye.distance_to(_put_at) < JUMP or _world.city.unhurried:
		while _wanting() and Time.get_ticks_usec() - began < Screen.between * 1e6 * IN_THE_DARK:
			_shade_next()
		if not _wanting() and not _world.city.wanting():
			_put_at = Vector3.INF
	elif _unshaded.is_empty():
		return
	else:
		var slice := Screen.share(SLICE, SLICE_LEAST, _waited)
		_waited = 0 if slice > 0.0 else _waited + 1
		while Time.get_ticks_usec() - began < slice and not _unshaded.is_empty():
			_shade_next()
	Screen.spend(Time.get_ticks_usec() - began)


## The next few boxes of the nearest block, or all of them; its shade is there with the last.
func _shade_next(count := SOME) -> void:
	if _shading.is_empty():
		var next := _unshaded[0]
		for block in _unshaded:
			if _world.city.metres_to(block, _eye) < _world.city.metres_to(next, _eye):
				next = block
		var body: StaticBody3D = _world.city.solids_of(next)
		if body == null or _standing.has(next):
			_unshaded.erase(next)
			return
		_shading = {"block": next, "body": body, "from": 0, "patches": PackedFloat32Array()}
	var block: Vector2i = _shading["block"]
	var solids: Variant = _shading["body"]
	if not is_instance_valid(solids):  # (gone again meanwhile)
		_unshaded.erase(block)
		_shading = {}
		return
	var patches: PackedFloat32Array = _shading["patches"]
	patches.append_array(_feet(solids, _shading["from"], count))
	_shading["patches"] = patches
	_shading["from"] += count
	if _shading["from"] < solids.get_child_count():
		return
	_unshaded.erase(block)
	_shading = {}
	if patches.is_empty():
		return
	var box := Rect2(patches[3], patches[11], 0.0, 0.0)
	for i in range(0, patches.size(), 16):
		box = box.expand(Vector2(patches[i + 3], patches[i + 11]))
	_standing[block] = {"patches": patches, "box": box}
	if _world.city.metres_to(block, _eye) < STANDS_FAR:
		_lay_blocks(_eye)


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
## itself, not what hangs over it, nor a thing you would step over. (Of so many of its boxes.)
func _feet(body: StaticBody3D, from := 0, count := 1 << 20) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	# (In front of a town's shops there is paving on the ground: above that too.)
	var shops: Variant = body.get_parent().get_meta("shops", 0)  # (a town's is a number, the city's a list)
	var above := 0.14 if shops is int and shops > 0 else 0.03
	var rooms: Array = body.get_meta(&"rooms", [])
	for k in range(from, mini(from + count, body.get_child_count())):
		var node := body.get_child(k)
		if not (node is CollisionShape3D and node.shape is BoxShape3D):
			continue
		var box: BoxShape3D = node.shape
		var at: Transform3D = node.global_transform
		var ground := _ground(at.origin)
		var foot := at.origin.y - box.size.y * 0.5
		if absf(foot - ground) > 0.6 or foot + box.size.y < ground + 0.7 or maxf(box.size.x, box.size.z) > 60.0:
			continue
		var post := maxf(box.size.x, box.size.z) < 0.6
		var soft := 0.5 if post else clampf(box.size.y * 0.5, 0.4, 1.8)
		var dark := 0.45 if post else 0.5
		var half := Vector2(box.size.x, box.size.z) * 0.5
		var middle := Vector2.ZERO
		if not rooms.is_empty():
			var clear := _clear_of(rooms, at, half, soft)
			if clear.is_empty():
				continue
			middle = clear["middle"]
			half = clear["half"]
			soft = clear["soft"]
			dark *= clear["dark"]
		out.append_array(patch(Vector3(at.origin.x, maxf(ground, foot) + above, at.origin.z) + at.basis.x * middle.x + at.basis.z * middle.y,
				at.basis.x * half.x, at.basis.z * half.y, soft, dark, STANDS_FAR))
	return out


## A room one can walk into is lit from inside, and the shade the walls round it throw is the
## street's: it ends at the room. Without this the soft edges of four walls, the shelves and
## the house next door lie on top of each other over its floor, and that is black. The patch
## under a box (its half size, and how soft) with each side that would reach into a room drawn
## back; what stands in a room has a small one of its own, a wall between rooms none ({}).
func _clear_of(rooms: Array, at: Transform3D, half: Vector2, soft: float) -> Dictionary:
	var low := -half - Vector2.ONE * soft
	var high := half + Vector2.ONE * soft
	var back := at.affine_inverse()
	for room: Array in rooms:
		var frame: Transform3D = back * (room[0] as Transform3D)
		var size: Vector2 = room[1]
		var from := Vector2(INF, INF)
		var to := -from
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var p := frame * Vector3(corner.x * size.x, 0, corner.y * size.y)
			from = from.min(Vector2(p.x, p.z))
			to = to.max(Vector2(p.x, p.z))
		if from.x >= high.x or to.x <= low.x or from.y >= high.y or to.y <= low.y:
			continue
		# How far the box itself goes into the room, from each side: past the smallest is where
		# the shade has to stop.
		var into := [half.x - from.x, to.x + half.x, half.y - from.y, to.y + half.y]
		var least := 0
		for k in 4:
			if into[k] < into[least]:
				least = k
		if into[least] > 0.35:
			var inside := maxf(half.x, half.y) < 2.6
			return {"middle": Vector2.ZERO, "half": half, "soft": 0.3, "dark": 0.45} if inside else {}
		# (What is left of the shade of a thin wall lies close to its foot.)
		var axis := least / 2
		var reach := 0.9 if half[axis] < 0.3 else 1e6
		if least % 2 == 0:
			high[axis] = minf(high[axis], from[axis] + 0.05)
			low[axis] = maxf(low[axis], high[axis] - reach)
		else:
			low[axis] = maxf(low[axis], to[axis] - 0.05)
			high[axis] = minf(high[axis], low[axis] + reach)
	var whole := high - low
	if whole.x < 0.25 or whole.y < 0.25:
		return {}
	soft = minf(soft, minf(whole.x, whole.y) * 0.48)
	return {"middle": (low + high) * 0.5, "half": whole * 0.5 - Vector2.ONE * soft, "soft": soft, "dark": 1.0 if soft > 0.6 else 0.75}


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
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if _blocks:
		_shade_on(camera.get_global_position())
	if not _shown:
		return
	_look_in -= delta
	if _look_in <= 0.0 or camera.get_global_position().distance_to(_looked_from) > JUMP:
		_look_in = LOOK
		_looked_from = camera.get_global_position()
		if _blocks:
			_lay_blocks(_looked_from)
		_look()
	lay()


## What is near now. Whatever was near already and stands where it stood keeps its patch.
func _look() -> void:
	var before := {}
	for i in _close.size():
		if is_instance_valid(_close[i]):
			before[_close[i]] = i
	var close := []
	var rises := PackedVector2Array()
	var places: Array[Transform3D] = []
	var buffer := PackedFloat32Array()
	var none := PackedFloat32Array()
	none.resize(16)
	none.fill(0.0)
	var seen := {}
	for group in MOVING:
		for thing: Node in get_tree().get_nodes_in_group(group):
			if close.size() == MOST:
				break
			if not thing is Node3D or seen.has(thing) or _looked_from.distance_to(thing.global_position) > NEAR * 1.2:
				continue
			seen[thing] = true
			# (Not under a boat, nor under whoever is at a wheel: their vehicle has its own.)
			if thing.get("water") or thing.get("vehicle"):
				continue
			close.append(thing)
			var i: int = before.get(thing, -1)
			if i >= 0 and _at[i].origin.distance_squared_to(thing.global_position) < 0.01:
				rises.append(_rises[i])
				places.append(_at[i])
				buffer.append_array(_buffer.slice(i * 16, i * 16 + 16))
			else:
				rises.append(_rise(thing.global_position))
				places.append(HIDDEN)
				buffer.append_array(none)
	_close = close
	_rises = rises
	_at = places
	_buffer = buffer
	_stood.resize(close.size())
	_stood.fill(0)
	_buffer.resize(MOST * 16)
	_moving.multimesh.buffer = _buffer
	_moving.multimesh.visible_instance_count = _close.size()


## The patches under what is near, where it is now. (Most of it stands still.)
func lay() -> void:
	var moved := false
	_turn += 1
	for i in _close.size():
		if _stood[i] and i > 0 and Screen.sparing and (i + _turn) % IN_TURN != 0:  # (the first is you)
			continue
		var thing: Variant = _close[i]
		var here := HIDDEN
		if is_instance_valid(thing):
			var body: Node3D = thing
			if body.is_visible_in_tree():
				here = body.get_global_transform()
				here.origin += Onward.of(body)
		_stood[i] = int(here == _at[i])
		if _stood[i]:
			continue
		if i > 0 and here != HIDDEN and Screen.misses(thing):
			continue  # (out of the picture: laid when it comes into it)
		_at[i] = here
		moved = true
		_under(i, here)
	if moved:
		_moving.multimesh.buffer = _buffer


## The patch under one of them, where it is now: put into the buffer as patch() has it.
func _under(i: int, here: Transform3D) -> void:
	var thing: Node3D = null if here == HIDDEN else _close[i]
	var at := here.origin
	var dark := 0.0
	if thing:
		dark = 0.36 if thing.has_meta(&"room") else 0.55  # (indoors the light comes from all over)
		# In the air it stays on the ground below, fainter the higher.
		if thing.get("on_ground") == false or (i == 0 and thing.is_in_group("player") and not thing.is_on_floor()):
			var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 6.0, 1)
			var hit := get_world_3d().direct_space_state.intersect_ray(down)
			if hit.is_empty():
				thing = null
			else:
				dark *= clampf(1.0 - (at.y - hit["position"].y) / 6.0, 0.0, 1.0)
				at.y = hit["position"].y
	var to := i * 16
	if thing == null:
		for k in 16:
			_buffer[to + k] = 0.0
		return
	var rise := _rises[i]
	var across := here.basis.x.normalized()
	var along := here.basis.z.normalized()
	across.y = across.x * rise.x + across.z * rise.y
	along.y = along.x * rise.x + along.z * rise.y
	var size := _size(thing)
	at += across * size.position.x + along * size.position.y
	var wide := across.length() * size.size.x
	var long := along.length() * size.size.y
	var x := across * (size.size.x / wide * (wide + SOFT) * 2.0)
	var z := along * (size.size.y / long * (long + SOFT) * 2.0)
	_buffer[to] = x.x
	_buffer[to + 1] = 0.0
	_buffer[to + 2] = z.x
	_buffer[to + 3] = at.x
	_buffer[to + 4] = x.y
	_buffer[to + 5] = 1.0
	_buffer[to + 6] = z.y
	_buffer[to + 7] = at.y + 0.02
	_buffer[to + 8] = x.z
	_buffer[to + 9] = 0.0
	_buffer[to + 10] = z.z
	_buffer[to + 11] = at.z
	_buffer[to + 12] = wide / (wide + SOFT)
	_buffer[to + 13] = long / (long + SOFT)
	_buffer[to + 14] = NEAR / FAR
	_buffer[to + 15] = dark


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
