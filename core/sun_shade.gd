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
## What throws shade on a tile is gathered for so long in a picture (µs), and kept until the sun has gone on
## so far (a cosine): near you a tile is drawn some twenty times meanwhile.
const GATHER := 100.0
const KEEPS := 0.9962  # 5 degrees
## The middle tile is another one once you are so far into that (m, of the fine map's).
const INTO := 8.0
const LOOK := 0.5
## What wants drawing is asked for no more often than this (s), and so many of it at once.
const ASK := 0.05
const AT_ONCE := 5
## Narrower than this (m) and what is solid throws none: a pole is less than the maps can tell, and would
## stand in nobody's shade but its own.
const NARROW := 1.0

## Whether anybody needs it: whoever sets the world up says so, before there is a city.
static var wanted := false
static var _solid := {}  # chunk -> what each solid thing in it is like, one after the other
static var _thin := {}
static var _grown := {}  # the same of the trees of the country, which come and go
static var _pieces := {}
static var _tall := {}  # chunk -> how high the highest thing in it is (m)
static var _tallest := 0.0
static var _told := 0
static var _flat := QuadMesh.new()
static var _new_trees: Array[Rect2] = []  # where some have come or gone since

var _world: Node
var _maps: Array[Map] = []
var _shines := false
var _to_sun := Vector3.UP
var _since := 0
var _waited := 0
var _to_tell: Map  # has a tile the shaders do not know of yet
var _due: Array[Array] = []  # [how much it wants drawing, map, tile], the most last
var _gathering: Gathering
var _asked_in := 0.0
var _asked := 0
var _look_in := 0.0
var _ground := 0.0
var _seen := 0
var _now := Vector4(-1, 0, 0, 0)


class Map:
	var texel: float
	var side: float  # of a tile (m)
	var where: StringName
	var view := SubViewport.new()
	var shown: Array[MultiMeshInstance3D] = []  # what is solid, what is thin
	var looks: Array[ShaderMaterial] = []
	var middle := Vector2i.MAX
	var drawn := {}  # tile -> the way to the sun as it was
	var old := {}  # tile -> true: something else stands there now
	var kept := {}  # tile -> [what is solid that throws shade there, what is thin, the way to the sun when that was gathered]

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
		for what: Array in [[], ["THIN"]]:
			var look: ShaderMaterial = Materials._shaded("sun_shade", what, {"texel": texel})
			looks.append(look)
			var out := MultiMeshInstance3D.new()
			out.material_override = look
			out.custom_aabb = AABB(Vector3(-0.4, -0.4, -0.4), Vector3.ONE * 0.8)  # (always in the picture: the shader says where it is)
			view.add_child(out)
			shown.append(out)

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
	if dark <= 0.0 and maxf(size.x, size.z) < NARROW:
		return
	var high := low + size.y if dark > 0.0 else foot.origin.y + size.y
	_put(_thin if dark > 0.0 else _solid, foot.origin, high,
			_packed(BOX, foot.origin, foot.basis.x.normalized() * size.x * 0.5, foot.basis.z.normalized() * size.z * 0.5, low, high, dark))


## A tree: how wide its crown is (half, m), from where to where up it goes, and what it is like.
static func crown(at: Vector3, wide: float, low: float, high: float, palm := false) -> PackedFloat32Array:
	return _packed(PALM if palm else CROWN, at, Vector3(wide, 0, 0), Vector3(0, 0, wide), low, high, 0.95 if palm else 0.92)


## A tree of a street or a park: `room` is what its crown takes up over the place it stands on
## (core/street_trees.gd).
static func add_tree(at: Vector3, room: AABB, palm: bool) -> void:
	var middle := at + room.get_center().slide(Vector3.UP)
	var wide := (room.size.x + room.size.z) * 0.25
	if palm:
		# (Of a palm the map has the leaves with sky between them, and the wind that spreads them.)
		_put(_thin, middle, room.end.y, crown(middle, wide * 1.25, room.position.y + 0.5, room.end.y, true))
		add_box(Transform3D(Basis(), at), Vector3(0.45, room.end.y - 0.4, 0.45), 0.0, 0.6)
	else:
		_put(_thin, middle, room.end.y, crown(middle, wide, room.position.y, room.end.y))


## One of a building's big boxes (core/city_buildings.gd, masses).
static func add_mass(lot_at: Transform3D, m: Dictionary) -> void:
	var foot := lot_at * Transform3D(Basis(), m["at"])
	var size: Vector3 = m["size"]
	if m.has("tall") and m["solid"]:  # (the lowest of a stack of containers, for all of it: core/yards.gd)
		add_box(foot, Vector3(size.x, m["tall"], size.z))
		return
	if int(m["look"]) == Buildings.SHINES or m.has("shape"):
		return
	if not m["solid"] and foot.origin.y > 3.0:
		add_box(foot, size, foot.origin.y, 0.9)
		return
	# (Boxes for the most of a house whose corners are round: over all of its width, of its depth, and
	# between the two as far out as the middle of a corner is.)
	var r: Array = m.get("corners", [0.0, 0.0, 0.0, 0.0]).map(func(one: float) -> float: return minf(one, minf(size.x, size.z) * 0.5))
	var left := maxf(r[0], r[3])
	var right := maxf(r[1], r[2])
	var front := maxf(r[0], r[1])
	var back := maxf(r[2], r[3])
	var most := 0.5 if m.get("cut", false) else 0.3
	var ways: Array[Vector2] = [Vector2(1.0, 0.0), Vector2(0.0, 1.0), Vector2(most, most)]
	if maxf(front, back) <= 0.0:
		ways = [Vector2.ZERO]
	for way in ways:  # (how much of a corner is missing across and along)
		var wide := Vector3(size.x - (left + right) * way.x, size.y, size.z - (front + back) * way.y)
		if minf(wide.x, wide.z) > 0.5:
			add_box(foot * Transform3D(Basis(), Vector3((left - right) * way.x, 0, (front - back) * way.y) * 0.5), wide)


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
		_tell_where(map)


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
	if not Screen.has_room(_waited):
		_waited += 1
		return
	_waited = 0
	var began := Time.get_ticks_usec()
	var takes := _step()
	if takes >= 0.0:
		Screen.spend(Time.get_ticks_usec() - began + takes)


## One thing in a picture: to look what wants drawing, to go on gathering what throws shade on a
## tile, or to draw one. Says how long that takes besides (µs), -1: there was nothing to do.
func _step() -> float:
	if _to_tell:
		_tell_where(_to_tell)
		_to_tell = null
		return 0.0
	if _gathering:
		# (Of what is found the one mesh in one picture and the other in the next.)
		if not _gathering.found:
			_gathering.found = _gather(_gathering, GATHER)
		elif _gathering.solid_mesh == null:
			_gathering.solid_mesh = _mesh_of(_gathering.solid)
		else:
			_gathering.map.kept[_gathering.tile] = [_gathering.solid_mesh, _mesh_of(_gathering.thin), _gathering.to_sun]
			_gathering = null
		return 0.0
	if _due.is_empty():
		if _asked_in > 0.0:
			return -1.0
		_asked_in = ASK
		_due = _wanting()
		return 0.0
	var map: Map = _due[-1][1]
	var tile: Vector2i = _due[-1][2]
	if not map.kept.has(tile) or _to_sun.dot(map.kept[tile][2]) < KEEPS:
		_gathering = _begin_gathering(map, Rect2i(tile, Vector2i.ONE), _to_sun, true)
		return 0.0
	if _since < PICTURES or not _maps.all(func(one: Map) -> bool: return one.is_free()):
		return -1.0  # (nothing was drawn since)
	_since = 0
	_due.pop_back()
	var is_new := not map.drawn.has(tile)
	_draw(map, Rect2i(tile, Vector2i.ONE), map.kept[tile])
	if is_new:
		_to_tell = map  # (in the next picture)
	return TAKES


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
				map.kept.clear()
			_due.clear()
			_gathering = null
	elif not _new_trees.is_empty():
		_gathering = null
		var where: Rect2 = _new_trees.pop_back()
		var reach := where.grow(STICKS_OUT + TREES / steepness(_to_sun))
		for tile: Vector2i in _maps[0].drawn:
			if reach.intersects(Rect2(Vector2(tile) * _maps[0].side, Vector2.ONE * _maps[0].side)):
				_maps[0].old[tile] = true
				_maps[0].kept.erase(tile)
	var steep := steepness(_to_sun)
	var way := Vector2(_to_sun.x, _to_sun.z).normalized() / steep
	var now := Vector4(FOLLOWED * steep if _shines else 0.0, _ground, way.x, way.y)
	if not now.is_equal_approx(_now):
		_now = now
		RenderingServer.global_shader_parameter_set("shade_now", now)
	for map in _maps:
		if _follow(map, Vector2(eye.x, eye.z)):
			_due.clear()
			_gathering = null
			_asked_in = 0.0
			_tell_where(map)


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
			map.kept.erase(tile)
	return true


## The tiles that want drawing, of the one map and then of the other.
func _wanting() -> Array[Array]:
	_asked += 1
	var map := _maps[_asked % 2]
	var fine := map.texel == NEAR
	var out: Array[Array] = []
	for z in range(-TILES / 2, TILES / 2 + 1):
		for x in range(-TILES / 2, TILES / 2 + 1):
			var tile := map.middle + Vector2i(x, z)
			var ring := maxi(absi(x), absi(z))
			var need := 100.0 - ring * 10.0
			if map.drawn.has(tile):
				need = (1.0 - _to_sun.dot(map.drawn[tile])) / (1.0 - (TURNED if fine and ring < 2 else TURNED_FAR)) / (1.0 if fine else 4.0)
				need = minf(need, 20.0 - ring)
				if map.old.has(tile):
					need = maxf(need, 30.0 - ring)
			if need > 1.0:
				out.append([need, map, tile])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out.slice(maxi(out.size() - AT_ONCE, 0))


## Draws so many tiles of a map, side by side on it. `kept`: what throws shade there, if that is known.
func _draw(map: Map, tiles: Rect2i, kept: Array = []) -> void:
	if kept.is_empty():
		var all := _begin_gathering(map, tiles, _to_sun, false)
		_gather(all, INF)
		kept = [_mesh_of(all.solid), _mesh_of(all.thin)]
	var way := Vector2(_to_sun.x, _to_sun.z).normalized()
	var on := Vector2(posmod(tiles.position.x, TILES), posmod(tiles.position.y, TILES)) / TILES
	var size := Vector2(tiles.size) / TILES
	for k in 2:
		map.shown[k].multimesh = kept[k]
		var look := map.looks[k]
		look.set_shader_parameter("piece", Vector4(tiles.position.x, tiles.position.y, tiles.size.x, tiles.size.y) * map.side)
		look.set_shader_parameter("on_map", Vector4(on.x, on.y, size.x, size.y))
		look.set_shader_parameter("sun", Vector3(way.x, way.y, steepness(_to_sun)))
	RenderingServer.viewport_set_update_mode(map.view.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_ONCE)
	for x in tiles.size.x:
		for z in tiles.size.y:
			var tile := tiles.position + Vector2i(x, z)
			map.drawn[tile] = _to_sun
			map.old.erase(tile)


## What throws its shade on a piece of the ground, as far as that is found.
class Gathering:
	var map: Map
	var tile: Vector2i
	var to_sun: Vector3
	var piece: Rect2
	var way: Vector2
	var steep: float
	var wider := 0.0  # m to a metre of how long the shade is
	var chunks: Rect2i
	var next := 0
	var solid: PackedFloat32Array
	var thin: PackedFloat32Array
	var found := false
	var solid_mesh: MultiMesh


## `for_long`: and what will while the sun goes on as far as KEEPS.
static func _begin_gathering(map: Map, tiles: Rect2i, to_sun: Vector3, for_long: bool) -> Gathering:
	var g := Gathering.new()
	g.map = map
	g.tile = tiles.position
	g.to_sun = to_sun
	g.piece = Rect2(Vector2(tiles.position) * map.side, Vector2(tiles.size) * map.side)
	g.way = Vector2(to_sun.x, to_sun.z).normalized()
	g.steep = steepness(to_sun)
	if for_long:
		g.steep = maxf(tan(atan(g.steep) - acos(KEEPS)), LOWEST)
		g.wider = tan(acos(KEEPS)) / maxf(Vector2(to_sun.x, to_sun.z).length(), 0.1)  # (seen from above it turns the faster the higher it is)
	g.solid = _packed(GROUND, Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, 0.0, 0.0, 0.0)
	g.thin = crown(Vector3(g.piece.position.x - 1000.0, 0, 0), 1.0, 0.0, 1.0)  # (never none, for _process; this one is not on it)
	var furthest := (_tallest + 4.0) / g.steep
	var all := g.piece.merge(Rect2(g.piece.position + g.way * furthest, g.piece.size)).grow(STICKS_OUT + furthest * g.wider)
	var from := Vector2i((all.position / CHUNK).floor())
	g.chunks = Rect2i(from, Vector2i((all.end / CHUNK).floor()) - from + Vector2i.ONE)
	return g


## For so long (µs). True when that was all.
static func _gather(g: Gathering, so_long: float) -> bool:
	var began := Time.get_ticks_usec()
	var fine := g.map.texel == NEAR
	while g.next < g.chunks.get_area():
		var chunk := g.chunks.position + Vector2i(g.next % g.chunks.size.x, g.next / g.chunks.size.x)
		g.next += 1
		var is_grown: bool = fine and _grown.has(chunk)
		if not is_grown and not _tall.has(chunk):
			continue
		var tall: float = maxf(_tall.get(chunk, 0.0), TREES if is_grown else 0.0)
		var far := (tall + 4.0) / g.steep
		var box := Rect2(Vector2(chunk) * CHUNK, Vector2.ONE * CHUNK).grow(STICKS_OUT)
		if box.merge(Rect2(box.position - g.way * far, box.size)).grow(far * g.wider).intersects(g.piece):
			if _solid.has(chunk):
				g.solid.append_array(_solid[chunk])
			if _thin.has(chunk):
				g.thin.append_array(_thin[chunk])
			if is_grown:
				g.thin.append_array(_grown[chunk])
		if Time.get_ticks_usec() - began > so_long:
			return false
	return true


static func _mesh_of(all: PackedFloat32Array) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.custom_aabb = AABB(Vector3.ZERO, Vector3.ONE)  # (or the engine asks each of them where it is)
	many.mesh = _flat
	many.instance_count = all.size() / EACH
	many.buffer = all
	return many


## Tells the shaders which part of a map is there: the widest square of tiles round the camera
## that has none missing.
static func _tell_where(map: Map) -> void:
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
	for map in _maps:
		_tell_where(map)
