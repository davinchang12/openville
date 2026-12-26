extends Node3D
## What lamps do beyond themselves, by night and on a dark wet day: a haze round each street lamp,
## sign and shop window near you, its long broken image in a wet street, a cone of light in damp
## air, and before and behind every car with somebody at its wheel the light of its lamps on the
## road. None of it is a light to the engine, and all of it is two draws: one for what stands
## (Materials.shines), laid anew as you go from one cell to the next, one for the cars nearest you,
## whose places follow them. Where each quad lies is core/night_lights.gdshader's work.

## What stands is laid by cells of so many metres, those round yours as far as so many each way.
const CELL := 40.0
const ROUND := 2
## So many cars at once, up to so far off (m), and looked for so often (s).
const CARS := 14
const CARS_UP_TO := 85.0
const LOOKS := 0.3
## So many lights are sorted into their cells in a picture's time.
const SORTS := 150
## What a house hides of a light has no image before that house: so many are asked for in a
## picture, up to so far off (m), and it comes and goes in so many seconds.
const ASKS := 4
const ASKS_UP_TO := 100.0
const COMES_IN := 0.4
## As much darkness or bad sight as lamps are lit for.
const FROM := 0.04
## From so wet a road on wheels throw it up, and how fast that is packed into an instance (a metre a
## second is so much of its height).
const SPRAYS_FROM := 0.35
const PACKED_SPEED := 0.01
## How far before your own car the ground is felt for, so that what its lamps lay on it goes up a
## hill with it (m), and how a metre up or down there is packed (so much of the instance's depth).
const FEELS := 20.0
const PACKED_RISE := 0.01
## And from so wet a street on the awnings drip.
const DRIPS_FROM := 0.5
enum { HALO, IMAGE, KERB, SHAFT, POOL, SPRAY, DRIP }

var _standing: MultiMeshInstance3D
var _moving: MultiMeshInstance3D
var _lights: Array[Array] = []  # Materials.shines, of the city these were made for
var _sorted := 0  # so many of them are in their cells
var _cells := {}  # Vector2i -> what stands there, as a MultiMesh's buffer has it
var _buffer := PackedFloat32Array()  # what is laid now
var _next := 0  # which of it is asked for next
var _coming := {}  # which of it -> whether it comes (1) or goes (0)
var _cell := Vector2i.MAX
var _cars: Array[Node3D] = []  # those with somebody at the wheel
var _look_in := 0.0
## The headlamps nearest you, for the rain to be seen in (core/in_the_air.gdshader): where they are and
## how strong, and which way they look.
var beam_at := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
var beam_to := PackedVector3Array([Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD])


func _init() -> void:
	name = "NightLights"
	top_level = true
	_standing = _drawn([[HALO, 0], [IMAGE, 0], [KERB, 0], [SHAFT, 0], [DRIP, 0]], false)
	_moving = _drawn([[HALO, 0], [IMAGE, 0], [SHAFT, 0], [POOL, 0], [HALO, 1], [IMAGE, 1], [POOL, 1], [SPRAY, 1], [SPRAY, 0]], true)
	_moving.multimesh.instance_count = CARS
	_moving.multimesh.visible_instance_count = 0


## `parts`: [which, whether it is of the lamps behind] for each quad an instance has.
func _drawn(parts: Array, cars: bool) -> MultiMeshInstance3D:
	var corners := PackedVector3Array()
	var uv := PackedVector2Array()
	var which := PackedVector2Array()
	var white := PackedColorArray()
	var indices := PackedInt32Array()
	for part: Array in parts:
		var first := corners.size()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			corners.append(Vector3(corner.x, corner.y, 0.0))
			uv.append(corner)
			white.append(Color.WHITE)
			which.append(Vector2(part[0], part[1]))
		indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = white
	arrays[Mesh.ARRAY_TEX_UV2] = which
	arrays[Mesh.ARRAY_INDEX] = indices
	var quads := ArrayMesh.new()
	quads.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	quads.surface_set_material(0, Materials.night_lights_material(cars))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = cars
	many.mesh = quads
	many.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)  # (it is round the camera)
	var out := MultiMeshInstance3D.new()
	out.multimesh = many
	out.custom_aabb = many.custom_aabb
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.ignore_occlusion_culling = true
	out.visible = false
	add_child(out)
	return out


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var by_night := camera != null and Materials.night > FROM
	var lit := camera != null and (maxf(Materials.night, Materials.gloom * 0.7) > FROM or Materials.wet > SPRAYS_FROM)
	# (By day in the rain what stands there is asked for only because its awnings drip.)
	var stands := by_night or (camera != null and Materials.wet > DRIPS_FROM)
	if stands:
		_lay(camera.global_position)
	if by_night:
		_ask(camera, ASKS)
		_come(delta / COMES_IN)
	if _standing.visible != (stands and _standing.multimesh.instance_count > 0):
		_standing.visible = not _standing.visible
	if lit:
		_look_in -= delta
		if _look_in <= 0.0:
			_look_in = LOOKS
			_look_round(camera)
		_follow()
	elif not _cars.is_empty():
		_cars.clear()
	if _moving.visible != (lit and not _cars.is_empty()):
		_moving.visible = not _moving.visible


## All there now, wherever the camera has been put (for a picture).
func settle() -> void:
	_look_in = 0.0
	_process(0.0)
	while _sorted < _lights.size():
		_process(0.0)
	var camera := get_viewport().get_camera_3d()
	if camera and not _buffer.is_empty():
		_next = 0
		_ask(camera, _buffer.size() / 16)
		_come(1.0)


# --- What stands ------------------------------------------------------------------------------

## A light as an instance has it, in the numbers of its transform: how wide and high it is (half),
## how much pavement there is before it; the way it faces (none: all round) and how high it is
## over the road; where it is; and its color, as light, with how strong it is in it, and
## whether it is seen from where you are.
static func packed(light: Array) -> PackedFloat32Array:
	var at: Vector3 = light[0]
	var color: Color = (light[1] as Color).srgb_to_linear() * (light[1] as Color).a
	var size: Vector2 = light[2]
	var way: Vector3 = light[3]
	return PackedFloat32Array([size.x, way.x, light[6], at.x, size.y, light[4], 0.0, at.y, light[5], way.z, 1.0, at.z, color.r, color.g, color.b, 1.0])


static func _cell_of(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CELL), floori(at.z / CELL))


func _lay(eye: Vector3) -> void:
	if not is_same(_lights, Materials.shines):
		_lights = Materials.shines
		_sorted = 0
		_cells.clear()
	if _sorted < _lights.size():
		var until := mini(_sorted + SORTS, _lights.size())
		for i in range(_sorted, until):
			var cell := _cell_of(_lights[i][0])
			var held: PackedFloat32Array = _cells.get(cell, PackedFloat32Array())
			held.append_array(packed(_lights[i]))
			_cells[cell] = held
		_sorted = until
		if _sorted < _lights.size():
			return
		_cell = Vector2i.MAX
	var here := _cell_of(eye)
	if here == _cell:
		return
	_cell = here
	var seen := {}  # (what is there now is seen, or not, as it was)
	for k in range(0, _buffer.size(), 16):
		seen[Vector3(_buffer[k + 3], _buffer[k + 7], _buffer[k + 11])] = _buffer[k + 15]
	_buffer = PackedFloat32Array()
	for x in range(here.x - ROUND, here.x + ROUND + 1):
		for z in range(here.y - ROUND, here.y + ROUND + 1):
			_buffer.append_array(_cells.get(Vector2i(x, z), PackedFloat32Array()))
	for k in range(0, _buffer.size(), 16):
		_buffer[k + 15] = seen.get(Vector3(_buffer[k + 3], _buffer[k + 7], _buffer[k + 11]), 0.0)
	_coming.clear()
	_next = 0
	_standing.multimesh.instance_count = _buffer.size() / 16
	if not _buffer.is_empty():
		_standing.multimesh.buffer = _buffer


## Looks from the camera to the next `many` of those that lie before it and face it, whether a
## house stands between.
func _ask(camera: Camera3D, many: int) -> void:
	var count := _buffer.size() / 16
	if count == 0:
		return
	var eye := camera.global_position
	var ahead := -camera.global_basis.z
	var space := get_world_3d().direct_space_state
	for skipped in mini(count, many * 12):
		var k := _next
		_next = (_next + 1) % count
		var at := Vector3(_buffer[k * 16 + 3], _buffer[k * 16 + 7], _buffer[k * 16 + 11])
		var faces := Vector3(_buffer[k * 16 + 1], 0.0, _buffer[k * 16 + 9])
		var to := at - eye
		if to.dot(ahead) < 0.0 or to.length_squared() > ASKS_UP_TO * ASKS_UP_TO or (faces != Vector3.ZERO and faces.dot(to) > 0.0):
			continue
		var ends := at + faces * 0.8 - to.normalized() * 0.4
		var open := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, ends, 1)).is_empty()
		if (_buffer[k * 16 + 15] > 0.5) != open or _coming.has(k):
			_coming[k] = 1.0 if open else 0.0
		many -= 1
		if many <= 0:
			return


func _come(by: float) -> void:
	for k: int in _coming.keys():
		var now := move_toward(_buffer[k * 16 + 15], _coming[k], by)
		_buffer[k * 16 + 15] = now
		_standing.multimesh.set_instance_color(k, Color(_buffer[k * 16 + 12], _buffer[k * 16 + 13], _buffer[k * 16 + 14], now))
		if now == _coming[k]:
			_coming.erase(k)


# --- Cars -------------------------------------------------------------------------------------

## Those with their lamps on, the nearest first: whoever is behind you counts as further off.
func _look_round(camera: Camera3D) -> void:
	var eye := camera.global_position
	var ahead := -camera.global_basis.z
	var found: Array[Array] = []
	for group: StringName in [&"vehicle", &"on_wheels"]:
		for car: Node3D in Nearby.around(group, eye, CARS_UP_TO):
			var lights: Variant = car.get("lights")
			if not is_instance_valid(lights) or not lights.is_lit():
				continue
			var to := car.global_position - eye
			var far := to.length()
			if far < CARS_UP_TO:
				found.append([far * (1.0 if to.dot(ahead) > -4.0 else 4.0), car])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_cars.clear()
	for one in found.slice(0, CARS):
		_cars.append(one[1])


func _follow() -> void:
	var many := _moving.multimesh
	var shown := 0
	var bright := maxf(Materials.night, Materials.gloom * 0.7)
	for i in _cars.size():
		var one: Variant = _cars[i]
		if not is_instance_valid(one) or not (one as Node3D).is_inside_tree() or not one.lights.is_lit():
			continue
		var lamps: Node3D = one.lights
		var at := lamps.global_transform
		var ahead: Color = lamps.ahead()
		if shown < beam_at.size():
			var from := at * Vector3(0.0, ahead.g, ahead.b)
			beam_at[shown] = Vector4(from.x, from.y, from.z, absf(ahead.a) * bright)
			beam_to[shown] = -at.basis.z
		if ahead.a < 0.0:
			at.basis.z *= 1.0 + _rise_before(at, one) * PACKED_RISE
		at.basis.y *= 1.0 + clampf(float(one.speed), 0.0, 60.0) * PACKED_SPEED
		many.set_instance_transform(shown, at)
		many.set_instance_custom_data(shown, ahead)
		many.set_instance_color(shown, lamps.behind())
		shown += 1
	for i in range(shown, beam_at.size()):
		beam_at[i] = Vector4.ZERO
	if many.visible_instance_count != shown:
		many.visible_instance_count = shown


## How much higher the ground is FEELS before a car than the plane it stands on (m).
func _rise_before(at: Transform3D, car: Node3D) -> float:
	var up := at.basis.y.normalized()
	var there := at.origin - at.basis.z.normalized() * FEELS
	var ray := PhysicsRayQueryParameters3D.create(there + up * 6.0, there - up * 8.0, 1)
	if car is CollisionObject3D:
		ray.exclude = [(car as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return 0.0 if hit.is_empty() else ((hit["position"] as Vector3) - there).dot(up)
