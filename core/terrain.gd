extends Node3D
## Streams the island terrain around the player.
##
## - Far tiles (256 m, one vertex every 16 m, fewer the further off) cover the whole world
##   from the start, so mountains and coastlines are visible on the horizon. No collision,
##   no trees. They are drawn REGION by REGION, nine in one draw, but for a region that has
##   a near tile in it: there each of the rest is drawn by itself.
## - Near tiles (same 256 m, one vertex every 4 m) replace the far tiles in a 3x3 area
##   around the player, with collision and trees. They are worked out (terrain_tile.gd) on a
##   worker thread as the player moves, or a little each frame where there are no threads,
##   so crossing the island doesn't stutter.
## - Trees near you are drawn in full, kind by kind, and all of them further off as simple
##   shapes, whatever their kind in one draw for a quarter of a tile (plants.gd). Which of
##   the two a tree is, it knows by itself (swaps.gdshaderinc). What grows low is about you
##   only (undergrowth.gd).
## - What of the trees stops whoever runs into them is up about you only (trunks.gd).
## - However slow that is, there is ground to stand on: where a near tile is still missing
##   under whoever the terrain follows, or just ahead of them, a small patch of its
##   collision is laid at once.

const Tile := preload("res://core/terrain_tile.gd")
const FarLand := preload("res://core/far_land.gd")
const Plants := preload("res://core/plants.gd")
const Quality := preload("res://core/quality.gd")
const GroundShade := preload("res://core/ground_shade.gd")
const Screen := preload("res://core/screen.gd")
const SunShade := preload("res://core/sun_shade.gd")
const Undergrowth := preload("res://core/undergrowth.gd")
const Trunks := preload("res://core/trunks.gd")

const TILE := 256.0
const FAR_CELLS := 16
const NEAR_CELLS := 64
const REGION := 3  # far tiles to a side of what is drawn in one go
const NEAR_RADIUS := 1  # tiles around the player's tile (1 -> 3x3)

## Coarser versions of a far tile: how many cells go into one, and how far off that is at
## worst (m). The renderer takes the coarsest one that is wrong by less than a few pixels
## (Viewport.mesh_lod_threshold, see quality.gd). Near tiles have none: the roads lie on
## their every point.
const FAR_COARSER := {2: 5.0, 4: 16.0}
const FAR_SKIRT := 12.0
const NEAR_SKIRT := 2.0

## Trees are drawn in full about so far (m), and on a device with less to spare a little less
## far, but never nearer than LEAST: there you would see the simple shape for what it is.
const PLANTS_NEAR := 70.0
const PLANTS_NEAR_LEAST := 36.0
## And so far as simple shapes.
const PLANTS_FAR := 430.0
## Meta of what draws trees: true for those in full.
const IN_FULL := &"in_full"
## And of those which kind it draws, and which square of the tile.
const DRAWS := &"draws"
const FROM_AFAR := ""  # (of every kind)
## A sapling that is run down lies there in so long (s).
const FALLS := 0.4

## Where there are no threads: how much of the time between two pictures may go to working on a
## tile, and how much does on average where pictures are long as it is (Screen.share).
const SLICE := 0.12
const SLICE_LEAST := 0.03
## So many tiles that were worked out are kept, the nine that are there among them: whoever
## crosses a tile's edge and comes back (all over the city that is every few streets) finds
## the ground they left. (Some 0.6 MB each.)
const KEEPS := 15
## The faces you stand on are handed over this many points at a time (eight rows of cells).
const FACES_AT_ONCE := 8 * NEAR_CELLS * 6

## The ground laid at once is in patches of this size, as much of it as is within REACH of
## whoever the terrain follows now and within REACH of where they will be in LEAD seconds.
const PATCH := 64.0
const REACH := 6.0
const LEAD := 0.75
## For where they will be there is time: so many rows of its points (of 17) a step.
const ROWS_AHEAD := 4

var gen: RefCounted
var tiles_per_side := 24
## False: tiles are worked out on the main thread, a little each frame.
var threaded := not OS.has_feature("web")
var _first_tile := Vector2i.ZERO
var _material: ShaderMaterial
var _far: Dictionary = {}    # Vector2i -> FarLand.FarTile
var _further := {}  # [version, how many points come before] -> the triangles of a far tile that shows everywhere, counted on from there
var _far_shown: Dictionary = {}  # Vector2i -> MeshInstance3D, of those drawn by themselves
var _regions: Dictionary = {}  # Vector2i (in regions) -> MeshInstance3D
var _near: Dictionary = {}   # Vector2i -> Node3D
var _patches: Dictionary = {}  # Vector2i (in patches) -> StaticBody3D
var _ahead := Vector2i(999999, 999999)  # the patch that is being worked out, and its points so far
var _ahead_points := PackedVector3Array()
var _queue: Array[Vector2i] = []
var _left: Array[Callable] = []  # what is left to do of putting a tile in the world
var _player_tile := Vector2i(999999, 999999)
var _tile: Tile  # the one being worked out
var _kept: Dictionary = {}  # Vector2i -> Tile, worked out before, the latest last
var _task_id := -1
var _ground: StaticBody3D  # of the tile that is being put in the world, until it is
var _waited := 0  # so many pictures there was no room for it
var _swap := PLANTS_NEAR
var _reach := PLANTS_FAR
var _undergrowth: Undergrowth
var _falling: Array[Array] = []  # [who draws it, which of them, how it stood, how it lies, how long (s)]


func setup(p_gen: RefCounted) -> void:
	gen = p_gen
	process_priority = 2  # (after the city: core/screen.gd)
	add_to_group("terrain")
	Trunks.clear()
	tiles_per_side = int(ceil(gen.size / TILE))
	var world_min: Vector2 = gen.origin - Vector2.ONE * gen.size * 0.5
	_first_tile = Vector2i(floori(world_min.x / TILE), floori(world_min.y / TILE))
	_material = Materials.land_material(gen.sea_level)
	_undergrowth = Undergrowth.new()
	_undergrowth.name = "Undergrowth"
	add_child(_undergrowth)
	_undergrowth.setup(gen, TILE, NEAR_CELLS)
	var land := FarLand.new(gen, _first_tile, tiles_per_side, TILE, FAR_CELLS, [1] + FAR_COARSER.keys(), FAR_SKIRT)
	for ix in tiles_per_side:
		for iz in tiles_per_side:
			var tile := land.tile(_first_tile + Vector2i(ix, iz))
			if tile:
				_far[_first_tile + Vector2i(ix, iz)] = tile
	for ix in ceili(float(tiles_per_side) / REGION):
		for iz in ceili(float(tiles_per_side) / REGION):
			var region := Vector2i(ix, iz)
			var tiles: Array = _tiles_of(region).map(func(t: Vector2i) -> FarLand.FarTile: return _far[t])
			if not tiles.is_empty():
				_regions[region] = _make_mesh(tiles, FAR_COARSER)
				add_child(_regions[region])


## The far tiles of a region that have anything to see.
func _tiles_of(region: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for k in REGION * REGION:
		var t := _first_tile + region * REGION + Vector2i(k / REGION, k % REGION)
		if _far.has(t):
			out.append(t)
	return out


## A near tile came or went: its region whole, or what is left of it tile by tile.
func _show_far_round(key: Vector2i) -> void:
	var region := Vector2i(((key - _first_tile) / float(REGION)).floor())
	if not _regions.has(region):
		return
	var tiles := _tiles_of(region)
	var whole := tiles.all(func(t: Vector2i) -> bool: return not _near.has(t))
	_regions[region].visible = whole
	for t in tiles:
		var alone := not whole and not _near.has(t)
		if alone and not _far_shown.has(t):
			_far_shown[t] = _make_mesh([_far[t]], FAR_COARSER)
			add_child(_far_shown[t])
		elif not alone and _far_shown.has(t):
			_far_shown[t].queue_free()
			_far_shown.erase(t)


func tile_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / TILE), floori(pos.z / TILE))


## Builds the detailed tiles around a position right away (used at start and after loading).
func build_near_now(pos: Vector3) -> void:
	_update_wanted(pos)
	while _tile or not _queue.is_empty() or not _left.is_empty():
		_work(0)
		if _task_id != -1:
			WorkerThreadPool.wait_for_task_completion(_task_id)
			_task_id = -1
			_finish_tile()


func _process(delta: float) -> void:
	var subject := _subject()
	if subject:
		_update_wanted(subject.global_position)
		var slice := Screen.share(SLICE, SLICE_LEAST, _waited)
		if _tile == null and _queue.is_empty() and _left.is_empty():
			_waited = 0
		elif slice > 0.0 or _task_id != -1:  # (what a thread does takes nothing of the picture)
			_waited = 0
			var began := Time.get_ticks_usec()
			_work(began + int(slice))
			Screen.spend(Time.get_ticks_usec() - began)
		else:
			_waited += 1
	var camera := get_viewport().get_camera_3d()
	if camera:
		var eye := camera.global_position
		RenderingServer.global_shader_parameter_set("eye_now", Vector4(eye.x, eye.y, eye.z, camera.global_rotation.y))
		_undergrowth.look_from(eye, delta)


func _physics_process(_delta: float) -> void:
	var subject := _subject()
	if subject == null:
		return
	var here := subject.global_position
	Trunks.stand_about(self, here, subject.get("velocity") as Vector3)
	_lay_over()
	for key in _missing_ground(here):
		_lay_patch(key)
	var ahead := _missing_ground(here + (subject.get("velocity") as Vector3) * LEAD)
	if not ahead.is_empty():
		if ahead[0] != _ahead:
			_ahead = ahead[0]
			_ahead_points = PackedVector3Array()
		if _more_points(_ahead, _ahead_points, ROWS_AHEAD):
			_lay_patch(_ahead)


## Whoever the terrain follows: the player, or what they ride.
func _subject() -> Node3D:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return null
	return player.vehicle if player.get("vehicle") else player


## The next piece of work: hands the tile whose turn it is to a worker thread, or gets on
## with it until the time given (0: until it is done).
func _work(until: int) -> void:
	if not _left.is_empty():
		(_left.pop_front() as Callable).call()
		while not _left.is_empty() and Time.get_ticks_usec() < until:
			(_left.pop_front() as Callable).call()
		return
	if _task_id != -1:
		if WorkerThreadPool.is_task_completed(_task_id):
			WorkerThreadPool.wait_for_task_completion(_task_id)
			_task_id = -1
			_finish_tile()
		return
	if _tile == null:
		if _queue.is_empty():
			return
		var key: Vector2i = _queue.pop_front()
		if _kept.has(key) and _kept[key].is_as_it_would_be(gen):
			_tile = _kept[key]
			_finish_tile()
			return
		_tile = Tile.new(gen, key, TILE, NEAR_CELLS, [1], NEAR_SKIRT, true)
		if threaded:
			# High priority: the ground under the player can't wait behind background work (low
			# priority tasks share ~30% of the pool's threads, which is one on a two-core machine).
			_task_id = WorkerThreadPool.add_task(_tile.advance.bind(0), true, "terrain tile")
			return
	if _tile.advance(until):
		_finish_tile()


## A tile may still be building on a worker thread when the world goes away (quitting):
## wait for it, or it reads `gen` after that is gone and ends in a script error.
func _exit_tree() -> void:
	if _task_id != -1:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1
	if _ground:
		_ground.free()
	Trunks.clear()


func _finish_tile() -> void:
	_kept.erase(_tile.key)
	_kept[_tile.key] = _tile
	if _kept.size() > KEEPS:
		_kept.erase(_kept.keys()[0])
	# Putting it in the world takes longer than a picture has, so that goes a piece a frame
	# too: the faces you stand on first, then the ground you see, then what grows on it.
	_ground = StaticBody3D.new()
	for from in range(0, _tile.faces.size(), FACES_AT_ONCE):
		_left.append(_stand_on.bind(_ground, _tile.faces.slice(from, from + FACES_AT_ONCE)))
	_left.append(_install.bind(_tile))
	_left.append(_plant_from_afar.bind(_tile))
	for kind: String in _tile.plants:
		_left.append(Plants.mesh.bind(kind, true))  # (the first of its kind has to grow)
		_left.append(_plant.bind(_tile, kind))


static func _stand_on(body: StaticBody3D, faces: PackedVector3Array) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = ConcavePolygonShape3D.new()
	shape.shape.set_faces(faces)
	body.add_child(shape)


func _install(tile: Tile) -> void:
	# The player may have moved on while the tile was being computed.
	if _is_wanted(tile.key) and not _near.has(tile.key):
		_install_near(tile)
	else:
		_ground.free()
	_ground = null
	_tile = null


func _plant(tile: Tile, kind: String) -> void:
	if not _near.has(tile.key):
		return
	for k in tile.plants[kind].size():
		var square: PackedFloat32Array = tile.plants[kind][k]
		if not square.is_empty():
			_draw_plants(tile.key, square, Plants.mesh(kind, true), Plants.near_material(), true).set_meta(DRAWS, [kind, k])


func _plant_from_afar(tile: Tile) -> void:
	if not _near.has(tile.key):
		return
	for k in tile.stand_ins.size():
		if not tile.stand_ins[k].is_empty():
			var many := _draw_plants(tile.key, tile.stand_ins[k], Plants.stand_in(), Plants.stand_in_material(), false)
			many.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			many.set_meta(DRAWS, [FROM_AFAR, k])


func _is_wanted(key: Vector2i) -> bool:
	var d := key - _player_tile
	return absi(d.x) <= NEAR_RADIUS and absi(d.y) <= NEAR_RADIUS


func _update_wanted(pos: Vector3) -> void:
	var t := tile_of(pos)
	if t == _player_tile:
		return
	_player_tile = t
	_undergrowth.stand_on(t)
	for key: Vector2i in _near.keys():
		if not _is_wanted(key):
			_near[key].queue_free()
			_near.erase(key)
			Trunks.take_up(key)
			SunShade.fell(key)
			_undergrowth.take_up(key)
			_show_far_round(key)
	for key: Vector2i in _patches.keys():
		if not _is_wanted(_tile_of_patch(key)):
			_take_up_patch(key)
	if _tile and _task_id == -1 and not _is_wanted(_tile.key):
		_tile = null
	_queue.clear()
	for dx in range(-NEAR_RADIUS, NEAR_RADIUS + 1):
		for dz in range(-NEAR_RADIUS, NEAR_RADIUS + 1):
			var key := t + Vector2i(dx, dz)
			if not _near.has(key) and not (_tile and _tile.key == key):
				_queue.append(key)
	# Nearest tiles first.
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - t).length_squared() < (b - t).length_squared())


func _install_near(tile: Tile) -> void:
	var node := Node3D.new()
	node.name = "Near_%d_%d" % [tile.key.x, tile.key.y]
	if not tile.indices[0].is_empty():  # (or all of it is under the sea or the city's floor)
		node.add_child(_make_mesh([tile], {}))
	node.add_child(_ground)
	for square in tile.shades:
		if not square.is_empty():
			var shade := GroundShade.batch(square)
			shade.visibility_range_end = Tile.SHADES_FAR + 90.0
			node.add_child(shade)
	add_child(node)
	_near[tile.key] = node
	Trunks.lay(tile)
	SunShade.grow(tile.key, tile.crowns)
	_undergrowth.lay(tile.key, tile.card, tile.has)
	_show_far_round(tile.key)
	for key: Vector2i in _patches.keys():
		if _tile_of_patch(key) == tile.key:
			_take_up_patch(key)


## Tiles, near or far ones, in one draw. `coarser`: how far off each version of them after the first is (m).
func _make_mesh(tiles: Array, coarser: Dictionary) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices: Array[PackedInt32Array] = []
	for tile: RefCounted in tiles:
		var first := verts.size()
		verts.append_array(tile.verts)
		normals.append_array(tile.normals)
		colors.append_array(tile.colors)
		var whole := tile is FarLand.FarTile and (tile as FarLand.FarTile).is_whole
		for k: int in tile.indices.size():
			var theirs: PackedInt32Array = tile.indices[k]
			if first > 0 and not (whole and _further.has(Vector2i(k, first))):
				theirs = theirs.duplicate()
				for i in theirs.size():
					theirs[i] += first
				if whole:
					_further[Vector2i(k, first)] = theirs
			elif first > 0:
				theirs = _further[Vector2i(k, first)]
			if k == indices.size():
				indices.append(theirs.duplicate())
			else:
				var all := indices[k]
				all.append_array(theirs)
				indices[k] = all
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices[0]
	var versions := {}
	for k in range(1, indices.size()):
		if indices[k].size() < indices[k - 1].size():  # (a scrap of shore has nothing to leave out)
			versions[coarser.values()[k - 1]] = indices[k]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], versions)
	mesh.surface_set_material(0, _material)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	# (Hills are lit by which way they face; what stands on them casts the shadows you see.)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


# --- Ground that cannot wait --------------------------------------------------------------

static func _tile_of_patch(key: Vector2i) -> Vector2i:
	return Vector2i(floori(key.x * PATCH / TILE), floori(key.y * PATCH / TILE))


## The patches within reach of a position that are in no tile yet and not laid either.
func _missing_ground(pos: Vector3) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for corner: Vector2 in [Vector2(-REACH, -REACH), Vector2(REACH, -REACH), Vector2(-REACH, REACH), Vector2(REACH, REACH)]:
		var x := pos.x + corner.x
		var z := pos.z + corner.y
		if _near.has(Vector2i(floori(x / TILE), floori(z / TILE))):
			continue
		var key := Vector2i(floori(x / PATCH), floori(z / PATCH))
		if not _patches.has(key) and not out.has(key):
			out.append(key)
	return out


## Adds so many rows to a patch's points. True when it has them all.
func _more_points(key: Vector2i, points: PackedVector3Array, rows: int) -> bool:
	var step := TILE / NEAR_CELLS
	var across := int(PATCH / step) + 1
	var done := points.size() / across
	for j in range(done, mini(done + rows, across)):
		for i in across:
			var x := key.x * PATCH + i * step
			var z := key.y * PATCH + j * step
			points.append(Vector3(x, gen.height(x, z), z))
	return points.size() == across * across


## The same faces the tile will have there, so nothing moves when it takes over.
func _lay_patch(key: Vector2i) -> void:
	var cells := int(PATCH / (TILE / NEAR_CELLS))
	var points := _ahead_points if key == _ahead else PackedVector3Array()
	_more_points(key, points, cells + 1)
	var faces := PackedVector3Array()
	for j in cells:
		for i in cells:
			var a := j * (cells + 1) + i
			var c := a + cells + 1
			faces.append_array([points[a], points[a + 1], points[c], points[a + 1], points[c + 1], points[c]])
	var body := StaticBody3D.new()
	_stand_on(body, faces)
	add_child(body)
	_patches[key] = body


func _take_up_patch(key: Vector2i) -> void:
	_patches[key].queue_free()
	_patches.erase(key)


# --- Plants -------------------------------------------------------------------------------

func _draw_plants(key: Vector2i, square: PackedFloat32Array, mesh: Mesh, look: Material, in_full: bool) -> MultiMeshInstance3D:
	var many := MultiMeshInstance3D.new()
	many.multimesh = MultiMesh.new()
	many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	many.multimesh.use_colors = true
	many.multimesh.mesh = mesh
	many.multimesh.instance_count = square.size() / 16
	many.multimesh.buffer = square
	many.material_override = look
	many.layers = 1 << (Plants.LAYER - 1)
	many.set_meta(IN_FULL, in_full)
	_set_how_far(many)
	_near[key].add_child(many)
	return many


## Beyond this nothing of a square is left to draw: each plant in it is gone for good reason
## (its stand-in's turn, or too far), from the furthest corner on.
func _set_how_far(many: MultiMeshInstance3D) -> void:
	var in_full: bool = many.get_meta(IN_FULL)
	var end := _swap * 1.12 + TILE / Tile.PLANT_SQUARES * 0.75 if in_full else _reach + TILE / Tile.FAR_SQUARES * 0.75
	many.visibility_range_end = end
	end = many.visibility_range_end  # (as it is kept there, to the last digit: quality.gd compares them)
	many.set_meta(Quality.SWAPS_AT, end)
	if many.has_meta(Quality.RANGED):
		many.set_meta(Quality.RANGED, [0.0, 0.0, end, 0.0])


## How much there is room for (core/quality.gd, "detail").
func fit(detail: float) -> void:
	_swap = maxf(PLANTS_NEAR * detail, PLANTS_NEAR_LEAST)
	_reach = PLANTS_FAR * detail
	for look in looks():
		look.set_shader_parameter("swap_at", _swap)
	Plants.stand_in_material().set_shader_parameter("reach", _reach)
	_undergrowth.fit(detail)
	for tile: Node3D in _near.values():
		for many in tile.get_children():
			if many.has_meta(IN_FULL):
				_set_how_far(many)


## What trees are drawn with, near and far (core/shader_warmth.gd: at the title there may be
## none about).
static func looks() -> Array[ShaderMaterial]:
	return [Plants.near_material(), Plants.stand_in_material()]


## Does a tree stand within so many metres of a place? (Only of tiles that were near: no further
## off is any of them there.)
func has_tree(at: Vector3, within: float) -> bool:
	var spot := Vector2(at.x, at.z)
	var first := Vector2i(((spot - Vector2.ONE * within) / TILE).floor())
	var last := Vector2i(((spot + Vector2.ONE * within) / TILE).floor())
	for i in range(first.x, last.x + 1):
		for j in range(first.y, last.y + 1):
			var tile: Tile = _kept.get(Vector2i(i, j))
			if tile and tile.has_tree(spot, within):
				return true
	return false


## A sapling or a bush goes down under whoever drives over it, the way they go, and stays down.
## `i`: where it is in what Trunks.cells() gave.
func run_down(tile: Tile, cell: Vector2i, i: int, way: Vector3) -> void:
	var of: PackedFloat32Array = tile.standing[cell]
	var kind: Plants.Grower = tile.kind_of(int(of[i + 6]))
	var stood := Transform3D(Basis(Vector3.UP, of[i + 5]).scaled(Vector3(of[i + 3], of[i + 3] * of[i + 4], of[i + 3])), Vector3(of[i], of[i + 2], of[i + 1]))
	var over := Vector3.UP.cross(Vector3(way.x, 0.0, way.z)).normalized()
	# (A bush is as wide as it is high: it is pressed flat more than laid over.)
	var flat := Vector3(1.1, 0.36, 1.1) if kind.under.x > 1.2 else Vector3.ONE
	var lies := Transform3D(Basis(over, 0.3 if kind.under.x > 1.2 else 1.36) * stood.basis.scaled(flat), stood.origin)
	var nth := int(of[i + 8])
	var square := int(of[i + 7])
	var stands_in := tile.laid_over(cell, i, lies)
	var from_afar := _draws(tile, FROM_AFAR, stands_in.x)
	if from_afar:
		from_afar.multimesh.set_instance_transform(stands_in.y, lies)
	var many := _draws(tile, kind.id, square)
	if many:
		_falling.append([many, nth, stood, lies, 0.0])


## What draws the plants of a kind in one square of a tile, or null.
func _draws(tile: Tile, id: String, square: int) -> MultiMeshInstance3D:
	for many: Node in _near[tile.key].get_children() if _near.has(tile.key) else []:
		if many.has_meta(DRAWS) and many.get_meta(DRAWS)[0] == id and many.get_meta(DRAWS)[1] == square:
			return many
	return null


## A bush the camera would stand in: so much of it (0 to 1) is not drawn.
func draw_in(tile: Tile, cell: Vector2i, i: int, much: float) -> void:
	var of: PackedFloat32Array = tile.standing[cell]
	if of[i + 3] <= 0.0:
		return  # (run down meanwhile)
	var many := _draws(tile, tile.kind_of(int(of[i + 6])).id, int(of[i + 7]))
	if many:
		var size := Vector3(of[i + 3], of[i + 3] * of[i + 4], of[i + 3]) * maxf(1.0 - much, 0.02)
		many.multimesh.set_instance_transform(int(of[i + 8]), Transform3D(Basis(Vector3.UP, of[i + 5]).scaled(size), Vector3(of[i], of[i + 2], of[i + 1])))


func _lay_over() -> void:
	if _falling.is_empty():
		return
	for one: Array in _falling.duplicate():
		one[4] += get_physics_process_delta_time()
		var share := clampf(one[4] / FALLS, 0.0, 1.0)
		var many: Variant = one[0]
		if is_instance_valid(many):
			var stood: Transform3D = one[2]
			var lies: Transform3D = one[3]
			var basis_now := Basis(stood.basis.x.lerp(lies.basis.x, share), stood.basis.y.lerp(lies.basis.y, share), stood.basis.z.lerp(lies.basis.z, share))
			(many as MultiMeshInstance3D).multimesh.set_instance_transform(one[1], Transform3D(basis_now, stood.origin))
		if share >= 1.0:
			_falling.erase(one)


## No tree grows on these strips from now on (WorldGen.cut): a race goes there. The tiles they
## cross are worked out anew the next time they are wanted.
func cut(strips: Array) -> void:
	while _tile or not _left.is_empty():
		if _task_id != -1:
			WorkerThreadPool.wait_for_task_completion(_task_id)
			_task_id = -1
			_finish_tile()
		_work(0)
	gen.cut.append_array(strips)
	for key: Vector2i in _near.keys():
		var tile: Tile = _kept.get(key)
		if tile == null or not tile.is_as_it_would_be(gen):
			_near[key].queue_free()
			_near.erase(key)
			Trunks.take_up(key)
			SunShade.fell(key)
			_undergrowth.take_up(key)
			_show_far_round(key)
	_player_tile = Vector2i(999999, 999999)


## What grows low, for whoever checks where.
func undergrowth() -> Undergrowth:
	return _undergrowth
