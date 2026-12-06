extends Node3D
## Streams the island terrain around the player.
##
## - Far tiles (256 m, one vertex every 16 m) cover the whole world from the start, so
##   mountains and coastlines are visible on the horizon. No collision, no trees.
## - Near tiles (same 256 m, one vertex every 4 m) replace the far tiles in a 3x3 area
##   around the player, with collision and trees. Their data is computed on a worker thread
##   as the player moves, so crossing the island doesn't stutter.

const TILE := 256.0
const FAR_CELLS := 16
const NEAR_CELLS := 64
const NEAR_RADIUS := 1  # tiles around the player's tile (1 -> 3x3)

var gen: RefCounted
var tiles_per_side := 24
var _first_tile := Vector2i.ZERO
var _material: StandardMaterial3D
var _far: Dictionary = {}    # Vector2i -> MeshInstance3D
var _near: Dictionary = {}   # Vector2i -> Node3D
var _queue: Array[Vector2i] = []
var _tree_meshes: Dictionary = {}
var _player_tile := Vector2i(999999, 999999)
var _task_id := -1
var _task_key := Vector2i.ZERO
var _task_result: Dictionary = {}


func setup(p_gen: RefCounted) -> void:
	gen = p_gen
	tiles_per_side = int(ceil(gen.size / TILE))
	var world_min: Vector2 = gen.origin - Vector2.ONE * gen.size * 0.5
	_first_tile = Vector2i(floori(world_min.x / TILE), floori(world_min.y / TILE))
	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.roughness = 0.95
	_material.uv1_triplanar = true
	_material.uv1_world_triplanar = true
	_material.uv1_scale = Vector3.ONE * 0.15
	_material.albedo_texture = Materials.noise_texture("grime", 512, 0.012, false)
	if Materials.high_quality:
		_material.normal_enabled = true
		_material.normal_texture = Materials.noise_texture("plaster_n", 512, 0.05, true)
		_material.normal_scale = 0.6
	for ix in tiles_per_side:
		for iz in tiles_per_side:
			var t := _first_tile + Vector2i(ix, iz)
			var data := _tile_data(t, FAR_CELLS, false)
			if not data.is_empty():
				var mesh := _make_mesh(data, false)
				_far[t] = mesh
				add_child(mesh)


func tile_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / TILE), floori(pos.z / TILE))


## Builds the detailed tiles around a position right away (used at start and after loading).
func build_near_now(pos: Vector3) -> void:
	_update_wanted(pos)
	if _task_id != -1:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_finish_task()
	while not _queue.is_empty():
		var key: Vector2i = _queue.pop_front()
		_install_near(key, _tile_data(key, NEAR_CELLS, true))


func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var subject: Node3D = player.vehicle if player.get("vehicle") else player
	_update_wanted(subject.global_position)
	if _task_id != -1:
		if WorkerThreadPool.is_task_completed(_task_id):
			WorkerThreadPool.wait_for_task_completion(_task_id)
			_finish_task()
	elif not _queue.is_empty():
		_task_key = _queue.pop_front()
		# High priority: the ground under the player can't wait behind background work (low
		# priority tasks share ~30% of the pool's threads, which is one on a two-core machine).
		_task_id = WorkerThreadPool.add_task(_threaded_build.bind(_task_key), true, "terrain tile")


func _threaded_build(key: Vector2i) -> void:
	_task_result = _tile_data(key, NEAR_CELLS, true)


## A tile may still be building on a worker thread when the world goes away (quitting):
## wait for it, or it reads `gen` after that is gone and ends in a script error.
func _exit_tree() -> void:
	if _task_id != -1:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1


func _finish_task() -> void:
	_task_id = -1
	# The player may have moved on while the tile was being computed.
	var d := _task_key - _player_tile
	var still_wanted := absi(d.x) <= NEAR_RADIUS and absi(d.y) <= NEAR_RADIUS
	if still_wanted and not _near.has(_task_key):
		_install_near(_task_key, _task_result)
	_task_result = {}


func _update_wanted(pos: Vector3) -> void:
	var t := tile_of(pos)
	if t == _player_tile:
		return
	_player_tile = t
	var wanted: Array[Vector2i] = []
	for dx in range(-NEAR_RADIUS, NEAR_RADIUS + 1):
		for dz in range(-NEAR_RADIUS, NEAR_RADIUS + 1):
			wanted.append(t + Vector2i(dx, dz))
	for key in _near.keys():
		if not key in wanted:
			_near[key].queue_free()
			_near.erase(key)
			if _far.has(key):
				_far[key].visible = true
	_queue.clear()
	# Nearest tiles first.
	wanted.sort_custom(func(a, b): return (a - t).length_squared() < (b - t).length_squared())
	for key in wanted:
		if not _near.has(key):
			_queue.append(key)


func _install_near(key: Vector2i, data: Dictionary) -> void:
	var node := Node3D.new()
	node.name = "Near_%d_%d" % [key.x, key.y]
	node.add_child(_make_mesh(data, true))
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.set_faces(data["faces"])
	shape.shape = concave
	body.add_child(shape)
	node.add_child(body)
	_add_vegetation(node, data["trees"])
	add_child(node)
	_near[key] = node
	if _far.has(key):
		_far[key].visible = false


## Everything needed for one tile, computed without touching the scene (thread-safe).
## Returns {} for far tiles that are entirely deep sea.
func _tile_data(key: Vector2i, cells: int, detailed: bool) -> Dictionary:
	var step := TILE / cells
	var x0 := key.x * TILE
	var z0 := key.y * TILE
	var n := cells + 3  # one extra sample on every side for normals
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	var highest := -INF
	for j in n:
		for i in n:
			var h: float = gen.height(x0 + (i - 1) * step, z0 + (j - 1) * step)
			heights[j * n + i] = h
			highest = maxf(highest, h)
	if highest < gen.sea_level - 6.0 and not detailed:
		return {}
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var size := cells + 1
	verts.resize(size * size)
	normals.resize(size * size)
	colors.resize(size * size)
	for j in size:
		for i in size:
			var h := heights[(j + 1) * n + (i + 1)]
			var hl := heights[(j + 1) * n + i]
			var hr := heights[(j + 1) * n + i + 2]
			var hd := heights[j * n + i + 1]
			var hu := heights[(j + 2) * n + i + 1]
			var x := x0 + i * step
			var z := z0 + j * step
			var normal := Vector3(hl - hr, 2.0 * step, hd - hu).normalized()
			verts[j * size + i] = Vector3(x, h, z)
			normals[j * size + i] = normal
			colors[j * size + i] = gen.ground_color(x, z, h, (1.0 - normal.y) * 4.0)
	var indices := PackedInt32Array()
	indices.resize(cells * cells * 6)
	var k := 0
	for j in cells:
		for i in cells:
			var a := j * size + i
			indices[k] = a
			indices[k + 1] = a + 1
			indices[k + 2] = a + size
			indices[k + 3] = a + 1
			indices[k + 4] = a + size + 1
			indices[k + 5] = a + size
			k += 6
	var data := {"verts": verts, "normals": normals, "colors": colors, "indices": indices}
	if detailed:
		var faces := PackedVector3Array()
		faces.resize(indices.size())
		for f in indices.size():
			faces[f] = verts[indices[f]]
		data["faces"] = faces
		data["trees"] = _vegetation_spots(key)
	return data


func _make_mesh(data: Dictionary, detailed: bool) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data["verts"]
	arrays[Mesh.ARRAY_NORMAL] = data["normals"]
	arrays[Mesh.ARRAY_COLOR] = data["colors"]
	arrays[Mesh.ARRAY_INDEX] = data["indices"]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	if not detailed:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


# --- Vegetation ---------------------------------------------------------------------------

func _tree_mesh(kind: String) -> Mesh:
	if _tree_meshes.has(kind):
		return _tree_meshes[kind]
	var Batcher := preload("res://core/mesh_batcher.gd")
	var b := Batcher.new()
	var trunk := Materials.get_material(Color("6b4a2f"), "wood")
	var leaves := Materials.get_material(Color("3f7a35"), "foliage")
	match kind:
		"palm":
			var palm_leaf := Materials.get_material(Color("5a8f3a"), "foliage")
			var top := Vector3(0.6, 7.0, 0.0)
			for s in 6:
				var a := Vector3(0.6 * pow(s / 6.0, 2.0), s * 7.0 / 6.0, 0)
				var c := Vector3(0.6 * pow((s + 1) / 6.0, 2.0), (s + 1) * 7.0 / 6.0, 0)
				_segment(b, a, c, 0.32 - s * 0.025, trunk)
			for f in 7:
				var ang := f * TAU / 7.0
				var tip := top + Vector3(cos(ang) * 3.2, -1.3, sin(ang) * 3.2)
				_segment(b, top, top.lerp(tip, 0.5) + Vector3(0, 0.5, 0), 0.35, palm_leaf, Vector3(1.0, 1.0, 0.25))
				_segment(b, top.lerp(tip, 0.5) + Vector3(0, 0.5, 0), tip, 0.3, palm_leaf, Vector3(1.0, 1.0, 0.25))
		"mangrove":
			var dark := Materials.get_material(Color("355e2c"), "foliage")
			for r in 5:
				var ang := r * TAU / 5.0
				_segment(b, Vector3(cos(ang) * 1.1, 0, sin(ang) * 1.1), Vector3(0, 1.4, 0), 0.1, trunk)
			_segment(b, Vector3(0, 1.4, 0), Vector3(0, 3.2, 0), 0.25, trunk)
			for k in 4:
				var off := Vector3(randf_range(-1.2, 1.2), 3.6 + randf_range(0, 0.8), randf_range(-1.2, 1.2))
				b.add("sphere", Transform3D(Basis.from_scale(Vector3(3.0, 1.8, 3.0)), off), dark)
		_:
			_segment(b, Vector3.ZERO, Vector3(0, 4.0, 0), 0.4, trunk)
			for k in 5:
				var off := Vector3(randf_range(-1.4, 1.4), 4.5 + randf_range(0, 1.6), randf_range(-1.4, 1.4))
				var s := randf_range(2.6, 3.6)
				b.add("sphere", Transform3D(Basis.from_scale(Vector3(s, s * 0.85, s)), off), leaves)
	var mesh: Mesh = b.build().mesh
	_tree_meshes[kind] = mesh
	return mesh


static func _segment(b: RefCounted, a: Vector3, c: Vector3, diameter: float, material: Material, squash := Vector3.ONE) -> void:
	var dir := c - a
	var basis := Basis(Quaternion(Vector3.UP, dir.normalized())) * Basis.from_scale(Vector3(diameter * squash.x, dir.length(), diameter * squash.z))
	b.add("cylinder", Transform3D(basis, (a + c) * 0.5), material)


func _vegetation_spots(key: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var spots := {"palm": [], "tree": [], "mangrove": []}
	var spacing := 9.0
	var steps := int(TILE / spacing)
	for j in steps:
		for i in steps:
			var x := key.x * TILE + (i + rng.randf()) * spacing
			var z := key.y * TILE + (j + rng.randf()) * spacing
			var h: float = gen.height(x, z)
			var slope := absf(gen.height(x + 2.0, z) - h) * 0.5 + absf(gen.height(x, z + 2.0) - h) * 0.5
			var kind: String = gen.vegetation(x, z, h, slope)
			if kind == "" or (kind == "palm" and rng.randf() > 0.25) or (kind == "mangrove" and rng.randf() > 0.45):
				continue
			spots[kind].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.25)), Vector3(x, h - 0.2, z)))
	return spots


func _add_vegetation(node: Node3D, spots: Dictionary) -> void:
	for kind in spots:
		var list: Array = spots[kind]
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _tree_mesh(kind)
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = mm
		node.add_child(instance)
