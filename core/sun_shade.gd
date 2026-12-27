extends Node
## The shade that houses, trees and awnings throw by day, where the picture has no shadow map
## (phones and browsers). The city stands still and the sun goes slowly, so the shade is kept on
## maps of the ground as it is seen from above, and a surface that wants to know whether it lies in
## the sun reads one of them, once (core/sunlight.gdshaderinc says what is on them).
##
## There are two: a fine one of what is about you and a coarse one of the whole city. Each is
## TILES by TILES tiles round the camera, and wraps round: a tile that falls behind makes room for
## the one that comes up in front. One tile is drawn at a time, one draw or two into a small
## picture of its own (core/sun_shade.gdshader), when there is time for it: those that are missing
## first, then those from which the sun has gone on the furthest. It goes a quarter of a degree a second, and
## a tile is drawn anew before anyone could see that it has.
##
## What throws shade is told once: the city's houses and trees as core/city_far.gd goes through them,
## what stands in the villages as it is solid, the trees of the country with their ground.

const Screen := preload("res://core/screen.gd")
const Buildings := preload("res://core/city_buildings.gd")

const TILES := 5
const TILE_PIXELS := 128
## m to a texel (sunlight.gdshaderinc: how wide a map is).
const NEAR := 0.5
const FAR := 2.5

## What throws shade is kept by squares of the ground this wide (m), and sticks out of its own by
## no more than that.
const CHUNK := 64.0
const STICKS_OUT := 32.0
## No tree of the country is higher (m).
const TREES := 14.0
## So far in behind a wall the sun is on there is no shade of the house itself (m), and so far a ray
## that comes to that wall is followed on (sun_shade.gdshader, sunlight.gdshaderinc).
const OWN := 5.0
const FOLLOWED := 2.4
## So many numbers to each (see _packed).
const EACH := 12
enum { BOX, CROWN, PALM, GROUND }

## Never lower than this (its height over how far off it is): the shade of all there is would be
## endless, and nobody sees where it ends.
const LOWEST := 0.13
## Weaker than this the sun throws no shade to speak of.
const FAINT := 0.04
## A tile is old when the sun has gone on so far (cosines: near you, and further off), and between
## two that are only old there are so many pictures at least.
const TURNED := 0.99999  # 0.26 degrees
const TURNED_FAR := 0.99994
const PICTURES := 2
## A tile's draw is about so long (µs), for core/screen.gd.
const TAKES := 150.0
## The middle tile is another one once you are so far into that (m, of the fine map's).
const INTO := 8.0
const LOOK := 0.5
## What wants drawing is asked for no more often than this (s), and so many of it at once.
const ASK := 0.1
const AT_ONCE := 10

## Whether anybody needs it: whoever sets the world up says so, before there is a city.
static var wanted := false
static var _solid := {}  # chunk -> what each solid thing in it is like, one after the other
static var _thin := {}
static var _grown := {}  # the same of the trees of the country, which come and go
static var _pieces := {}
static var _tall := {}  # chunk -> how high the highest thing in it is (m)
static var _tallest := 0.0
static var _told := 0
static var _new_trees: Array[Rect2] = []  # where some have come or gone since

var _world: Node
var _maps: Array[Map] = []
var _shines := false
var _to_sun := Vector3.UP
var _since := 0
var _waited := 0
var _due: Array[Array] = []  # [how much it wants drawing, map, tile], the most last
var _asked_in := 0.0
var _look_in := 0.0
var _ground := 0.0
var _seen := 0
var _now := Vector4(-1, 0, 0, 0)


class Map:
	var texel: float
	var side: float  # of a tile (m)
	var where: StringName
	var view := SubViewport.new()
	var solid := MultiMesh.new()
	var thin := MultiMesh.new()
	var looks: Array[ShaderMaterial] = []
	var middle := Vector2i.MAX
	var drawn := {}  # tile -> the way to the sun as it was
	var old := {}  # tile -> true: something else stands there now

	func _init(p_texel: float, called: String) -> void:
		texel = p_texel
		side = texel * TILE_PIXELS
		where = called + "_in"
		view.name = called.to_pascal_case()
		view.size = Vector2i.ONE * TILES * TILE_PIXELS
		view.own_world_3d = true
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		view.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		view.positional_shadow_atlas_size = 0
		view.msaa_3d = Viewport.MSAA_DISABLED
		view.mesh_lod_threshold = 0.0
		view.gui_disable_input = true
		var keeps := Environment.new()
		keeps.background_mode = Environment.BG_KEEP
		var eye := Camera3D.new()
		eye.projection = Camera3D.PROJECTION_ORTHOGONAL
		eye.environment = keeps
		eye.position = Vector3(0, 10, 0)
		eye.rotation.x = -PI * 0.5
		view.add_child(eye)
		var flat := QuadMesh.new()
		for many: MultiMesh in [solid, thin]:
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.mesh = flat
			var look: ShaderMaterial = Materials._shaded("sun_shade", ["THIN"] if many == thin else [], {"texel": texel})
			looks.append(look)
			var out := MultiMeshInstance3D.new()
			out.multimesh = many
			out.material_override = look
			out.custom_aabb = AABB(Vector3(-0.4, -0.4, -0.4), Vector3.ONE * 0.8)  # (always in the picture: the shader says where it is)
			view.add_child(out)

	## (Without a screen nothing is ever drawn.)
	func is_free() -> bool:
		return DisplayServer.get_name() == "headless" or RenderingServer.viewport_get_update_mode(view.get_viewport_rid()) == RenderingServer.VIEWPORT_UPDATE_DISABLED


# --- What throws shade ----------------------------------------------------------------------

## Before a city is built.
static func begin(p_wanted: bool) -> void:
	wanted = p_wanted
	_solid = {}
	_thin = {}
	_grown = {}
	_pieces = {}
	_tall = {}
	_tallest = 0.0
	_new_trees = []
	_told += 1


## A box that stands or hangs somewhere: `foot` is the middle of its underside, `low` how high that is
## over the ground (m). dark: 0 for a house of the city, whose shade is known at every height; for
## anything else how much of the sun it takes from the ground and whoever is on it.
static func add_box(foot: Transform3D, size: Vector3, low := 0.0, dark := 0.0) -> void:
	var high := low + size.y if dark > 0.0 else foot.origin.y + size.y
	_put(_thin if dark > 0.0 else _solid, foot.origin, high,
			_packed(BOX, foot.origin, foot.basis.x.normalized() * size.x * 0.5, foot.basis.z.normalized() * size.z * 0.5, low, high, dark))


## A tree: how wide its crown is (half, m), from where to where up it goes, and what it is like.
static func crown(at: Vector3, wide: float, low: float, high: float, palm := false) -> PackedFloat32Array:
	return _packed(PALM if palm else CROWN, at, Vector3(wide, 0, 0), Vector3(0, 0, wide), low, high, 0.95 if palm else 0.92)


static func add_tree(at: Vector3, palm: bool) -> void:
	if palm:
		_put(_thin, at, 7.6, crown(at, 3.4, 6.4, 7.6, true))
		add_box(Transform3D(Basis(), at), Vector3(0.45, 7.2, 0.45), 0.0, 0.6)
	else:
		_put(_thin, at, 7.2, crown(at, 2.8, 2.9, 7.2))


## One of a building's big boxes (core/city_buildings.gd, masses).
static func add_mass(lot_at: Transform3D, m: Dictionary) -> void:
	if int(m["look"]) == Buildings.SHINES or m.has("shape"):
		return
	var foot := lot_at * Transform3D(Basis(), m["at"])
	var size: Vector3 = m["size"]
	if not m["solid"] and foot.origin.y > 3.0:
		add_box(foot, size, foot.origin.y, 0.9)
	else:
		add_box(foot, size)


## The trees of a piece of the country (core/terrain_tile.gd): chunk -> as crown() has each.
static func grow(piece: Vector2i, crowns: Dictionary) -> void:
	if crowns.is_empty():
		return
	_pieces[piece] = crowns
	_grown.merge(crowns, true)
	_trees_changed(crowns)


static func fell(piece: Vector2i) -> void:
	var crowns: Dictionary = _pieces.get(piece, {})
	for chunk: Vector2i in crowns:
		_grown.erase(chunk)
	_pieces.erase(piece)
	_trees_changed(crowns)


static func _trees_changed(crowns: Dictionary) -> void:
	if crowns.is_empty():
		return
	var where := Rect2(Vector2(crowns.keys()[0]) * CHUNK, Vector2.ONE * CHUNK)
	for chunk: Vector2i in crowns:
		where = where.merge(Rect2(Vector2(chunk) * CHUNK, Vector2.ONE * CHUNK))
	_new_trees.append(where)


static func chunk_of(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CHUNK), floori(at.z / CHUNK))


static func _packed(what: int, at: Vector3, across: Vector3, along: Vector3, low: float, high: float, dark: float) -> PackedFloat32Array:
	return PackedFloat32Array([across.x, low, along.x, at.x, float(what), high, 0.0, fposmod(at.x * 0.731 + at.z * 0.379, 1.0), across.z, dark, along.z, at.z])


static func _put(store: Dictionary, at: Vector3, high: float, one: PackedFloat32Array) -> void:
	var chunk := chunk_of(at)
	if not store.has(chunk):
		store[chunk] = PackedFloat32Array()
	store[chunk].append_array(one)
	_tall[chunk] = maxf(_tall.get(chunk, 0.0), high)
	_tallest = maxf(_tallest, high)
	_told += 1


## How high up the shade of the city's houses reaches at a place (m over the sea), the sun being that
## way: what the map says there, worked out for one place. Less than nothing: none.
static func reaches(at: Vector2, to_sun: Vector3) -> float:
	var way := Vector2(to_sun.x, to_sun.z).normalized()
	var steep := steepness(to_sun)
	var out := -4.0
	for all: PackedFloat32Array in _solid.values():
		for i in range(0, all.size(), EACH):
			var off := at - Vector2(all[i + 3], all[i + 11])
			var from := -INF
			var to := INF
			for half: Vector2 in [Vector2(all[i], all[i + 8]), Vector2(all[i + 2], all[i + 10])]:
				var place := off.dot(half) / half.length_squared()
				var goes := way.dot(half) / half.length_squared()
				if absf(goes) < 1e-6:
					goes = 1e-6
				from = maxf(from, minf((-1.0 - place) / goes, (1.0 - place) / goes))
				to = minf(to, maxf((-1.0 - place) / goes, (1.0 - place) / goes))
			if from < to and to > 0.0 and (from >= 0.0 or to >= minf(OWN, (to - from) * 0.5)):
				out = maxf(out, all[i + 5] - maxf(from, 0.0) * steep)
	return out


## How steeply the sun comes down: m to a metre along the ground.
static func steepness(to_sun: Vector3) -> float:
	return maxf(to_sun.y / maxf(Vector2(to_sun.x, to_sun.z).length(), 0.001), LOWEST)


# --- The maps ---------------------------------------------------------------------------------

## Once the world stands.
func setup(world: Node) -> void:
	name = "SunShade"
	process_priority = 4  # (after all who build: core/screen.gd)
	_world = world
	_solids_of_villages()
	for one: Array in [[NEAR, "shade_near"], [FAR, "shade_far"]]:
		var map := Map.new(one[0], one[1])
		add_child(map.view)
		_maps.append(map)
		RenderingServer.global_shader_parameter_set(one[1], map.view.get_texture().get_rid())
	_tell_where()


## The houses of the villages and of a city that is there all at once, as they are solid.
func _solids_of_villages() -> void:
	var comes_and_goes: bool = _world.city != null and _world.city.has_signal("block_solid")
	for body: StaticBody3D in _world.find_children("*", "StaticBody3D", true, false):
		if _world.terrain and _world.terrain.is_ancestor_of(body) or comes_and_goes and _world.city.is_ancestor_of(body):
			continue
		for node in body.get_children():
			if not (node is CollisionShape3D and node.shape is BoxShape3D):
				continue
			var size: Vector3 = node.shape.size
			var foot: Transform3D = node.global_transform
			foot.origin -= foot.basis.y * size.y * 0.5
			var in_town := _in_town(foot.origin)
			var low := foot.origin.y - (0.0 if in_town else float(_world.world_gen.height(foot.origin.x, foot.origin.z)))
			if low + size.y < 1.0 or low < -20.0 or foot.basis.y.normalized().y < 0.9 or maxf(size.x, size.z) > 90.0:
				continue
			if in_town and (low < 1.0 or size.y > 2.0):
				add_box(foot, size)
			else:
				add_box(foot, size, maxf(low, 0.0), 0.95)


func _in_town(at: Vector3) -> bool:
	return _world.world_gen == null or _world.world_gen.in_city(at.x, at.z)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if _world == null or camera == null:
		return
	_look(delta, camera.get_global_position())
	if _maps[0].drawn.is_empty() and _maps[0].is_free():
		# (At once and at any hour, or the graphics card would make the programs for it as the sun comes up.)
		_draw(_maps[0], Rect2i(_maps[0].middle, Vector2i.ONE))
		return
	if not _shines:
		return
	_since += 1
	_asked_in -= delta
	if _since < PICTURES and _maps[1].drawn.size() == TILES * TILES:
		return
	for map in _maps:
		if not map.is_free():
			return  # (nothing was drawn since)
	if _due.is_empty() and _asked_in <= 0.0:
		_asked_in = ASK
		_due = _wanting()
	if _due.is_empty():
		return
	if not Screen.has_room(_waited):
		_waited += 1
		return
	_waited = 0
	_since = 0
	var began := Time.get_ticks_usec()
	var next: Array = _due.pop_back()
	_draw(next[1], Rect2i(next[2], Vector2i.ONE))
	_tell_where()
	Screen.spend(Time.get_ticks_usec() - began + TAKES)


## Where the sun and the camera are now.
func _look(delta: float, eye: Vector3) -> void:
	var clock: Node = _world.day_night
	var hour: float = clock.time_of_day
	_shines = hour > clock.MOON_UNTIL and hour < clock.MOON_FROM and clock.sun.light_energy > FAINT
	_to_sun = clock.sun.global_basis.z
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK
		_ground = 0.0 if _in_town(eye) else float(_world.world_gen.height(eye.x, eye.z))
		if _seen != _told:
			_seen = _told
			for map in _maps:
				for tile: Vector2i in map.drawn:
					map.old[tile] = true
			_due.clear()
		for where in _new_trees:
			var reach := where.grow(STICKS_OUT + TREES / steepness(_to_sun))
			for tile: Vector2i in _maps[0].drawn:
				if reach.intersects(Rect2(Vector2(tile) * _maps[0].side, Vector2.ONE * _maps[0].side)):
					_maps[0].old[tile] = true
		_new_trees.clear()
	var steep := steepness(_to_sun)
	var way := Vector2(_to_sun.x, _to_sun.z).normalized() / steep
	var now := Vector4(FOLLOWED * steep if _shines else 0.0, _ground, way.x, way.y)
	if not now.is_equal_approx(_now):
		_now = now
		RenderingServer.global_shader_parameter_set("shade_now", now)
	for map in _maps:
		if _follow(map, Vector2(eye.x, eye.z)):
			_due.clear()
			_asked_in = 0.0
			_tell_where()


## Has the map lie round the eye. True if it has moved.
func _follow(map: Map, eye: Vector2) -> bool:
	if map.middle != Vector2i.MAX:
		var there := Rect2(Vector2(map.middle) * map.side, Vector2.ONE * map.side)
		if there.grow(INTO).has_point(eye):
			return false
	map.middle = Vector2i((eye / map.side).floor())
	for tile: Vector2i in map.drawn.keys():
		var off := (tile - map.middle).abs()
		if maxi(off.x, off.y) > TILES / 2:
			map.drawn.erase(tile)
			map.old.erase(tile)
	return true


## The tiles that want drawing.
func _wanting() -> Array[Array]:
	var out: Array[Array] = []
	for map in _maps:
		var fine := map.texel == NEAR
		for z in range(-TILES / 2, TILES / 2 + 1):
			for x in range(-TILES / 2, TILES / 2 + 1):
				var tile := map.middle + Vector2i(x, z)
				var ring := maxi(absi(x), absi(z))
				var need := 100.0 - ring * 10.0 - (0.0 if fine else 5.0)
				if map.drawn.has(tile):
					var turned := 1.0 - _to_sun.dot(map.drawn[tile])
					need = turned / (1.0 - (TURNED if fine and ring < 2 else TURNED_FAR)) / (1.0 if fine else 4.0)
					need = minf(need, 20.0 - ring)
					if map.old.has(tile):
						need = maxf(need, 30.0 - ring)
				if need > 1.0:
					out.append([need, map, tile])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out.slice(maxi(out.size() - AT_ONCE, 0))


## Draws so many tiles of a map, side by side on it.
func _draw(map: Map, tiles: Rect2i) -> void:
	var piece := Rect2(Vector2(tiles.position) * map.side, Vector2(tiles.size) * map.side)
	var on := Vector2(posmod(tiles.position.x, TILES), posmod(tiles.position.y, TILES)) / TILES
	var size := Vector2(tiles.size) / TILES
	var way := Vector2(_to_sun.x, _to_sun.z).normalized()
	var steep := steepness(_to_sun)
	var solid := _packed(GROUND, Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, 0.0, 0.0, 0.0)
	var thin := PackedFloat32Array()
	_gather(piece, way, steep, map.texel == NEAR, solid, thin)
	if thin.is_empty():
		thin = crown(Vector3(piece.position.x - 1000.0, 0, 0), 1.0, 0.0, 1.0)  # (none is on it: see _process)
	_fill(map.solid, solid)
	_fill(map.thin, thin)
	for look in map.looks:
		look.set_shader_parameter("piece", Vector4(piece.position.x, piece.position.y, piece.size.x, piece.size.y))
		look.set_shader_parameter("on_map", Vector4(on.x, on.y, size.x, size.y))
		look.set_shader_parameter("sun", Vector3(way.x, way.y, steep))
	RenderingServer.viewport_set_update_mode(map.view.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ONCE)
	for x in tiles.size.x:
		for z in tiles.size.y:
			var tile := tiles.position + Vector2i(x, z)
			map.drawn[tile] = _to_sun
			map.old.erase(tile)


## What throws its shade on a piece of the ground.
func _gather(piece: Rect2, way: Vector2, steep: float, fine: bool, solid: PackedFloat32Array, thin: PackedFloat32Array) -> void:
	var furthest := (_tallest + 4.0) / steep
	var all := piece.merge(Rect2(piece.position + way * furthest, piece.size)).grow(STICKS_OUT)
	var from := Vector2i((all.position / CHUNK).floor())
	var to := Vector2i((all.end / CHUNK).floor())
	for x in range(from.x, to.x + 1):
		for z in range(from.y, to.y + 1):
			var chunk := Vector2i(x, z)
			var is_grown := fine and _grown.has(chunk)
			if not _tall.has(chunk) and not is_grown:
				continue
			var far := (maxf(_tall.get(chunk, 0.0), TREES if is_grown else 0.0) + 4.0) / steep
			var box := Rect2(Vector2(chunk) * CHUNK, Vector2.ONE * CHUNK).grow(STICKS_OUT)
			if not box.merge(Rect2(box.position - way * far, box.size)).intersects(piece):
				continue
			if _solid.has(chunk):
				solid.append_array(_solid[chunk])
			if _thin.has(chunk):
				thin.append_array(_thin[chunk])
			if is_grown:
				thin.append_array(_grown[chunk])


static func _fill(many: MultiMesh, with: PackedFloat32Array) -> void:
	var count := with.size() / EACH
	if many.instance_count < count:
		many.instance_count = ceili(count / 128.0) * 128
	many.visible_instance_count = count
	if count == 0:
		return
	with.resize(many.instance_count * EACH)
	many.buffer = with


## Tells the shaders which part of each map is there: the widest square of tiles round the camera
## that has none missing.
func _tell_where() -> void:
	for map in _maps:
		var from := map.middle
		var to := map.middle
		var there := map.middle != Vector2i.MAX and map.drawn.has(map.middle)
		if there:
			for ring in TILES / 2:
				for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var row := Rect2i(from, to - from + Vector2i.ONE)
					if side.x != 0:
						row = Rect2i(from.x - 1 if side.x < 0 else to.x + 1, from.y, 1, row.size.y)
					else:
						row = Rect2i(from.x, from.y - 1 if side.y < 0 else to.y + 1, row.size.x, 1)
					if _has_all(map, row):
						from = from.min(row.position)
						to = to.max(row.end - Vector2i.ONE)
		var area := Vector4(from.x, from.y, to.x + 1, to.y + 1) * map.side if there else Vector4.ZERO
		RenderingServer.global_shader_parameter_set(map.where, area)


static func _has_all(map: Map, tiles: Rect2i) -> bool:
	for x in tiles.size.x:
		for z in tiles.size.y:
			var tile := tiles.position + Vector2i(x, z)
			var off := (tile - map.middle).abs()
			if maxi(off.x, off.y) > TILES / 2 or not map.drawn.has(tile):
				return false
	return true


## All of both maps, now: for pictures. (While you play that is many times what there is time for.)
func settle() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_look(LOOK, camera.global_position)
	if not _shines:
		return
	var view := get_viewport()
	var was := view.disable_3d
	view.disable_3d = true
	for right in 2:
		for below in 2:
			for map in _maps:
				var first := map.middle - Vector2i.ONE * (TILES / 2)
				var before := Vector2i(TILES - posmod(first.x, TILES), TILES - posmod(first.y, TILES))  # (it wraps round there)
				var tiles := Rect2i(first, before)
				if right:
					tiles.position.x += before.x
					tiles.size.x = TILES - before.x
				if below:
					tiles.position.y += before.y
					tiles.size.y = TILES - before.y
				if tiles.has_area():
					_draw(map, tiles)
			RenderingServer.force_draw(false)
	view.disable_3d = was
	_tell_where()
