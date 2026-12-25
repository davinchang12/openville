extends RefCounted
## The pictures of the land out of town (tests/look.gd): the thick of a wood, a road up in the
## hills, a marsh, the shore, and the same stretch of road as you drive along it.

const Places := preload("res://core/places.gd")
const RoadNetwork := preload("res://core/road_network.gd")

## Down the road: how fast (m/s), and how far apart the pictures are (steps of 1/60 s).
const FAST := 20.0
const APART := 45
const PICTURES := 4

var _look: Node
var _main: Node
var _gen: RefCounted


func run(look: Node) -> void:
	_look = look
	_main = look._main
	_gen = _main.world_gen
	if _gen == null or _gen.roads == null:
		return
	_main.day_night.set_time(15.0)
	look._sky_now("clear", 0.0)
	var wood := _best(func(at: Vector2, over: float) -> float: return _gen.wood(at.x, at.y, over) if over > 3.0 and over < 60.0 else 0.0, 45.0)
	await look._go(wood)
	wood = _out_of_the_trees(wood)
	await look._shot("country_wood", _over(wood, 1.7), _over(wood + Vector3(20, 0, 12), 1.5), 70)
	await look._shot("country_ground", _over(wood + Vector3(3, 0, 3), 1.6), _over(wood + Vector3(8, 0, 6), 0.0), 65)
	var marsh := _best(func(at: Vector2, over: float) -> float: return _gen.marsh_was if over < 1.0 else 0.0, 45.0)
	await look._go(marsh)
	marsh = _out_of_the_trees(marsh)
	await look._shot("country_marsh", _over(marsh, 2.0).max(Vector3(-INF, _gen.sea_level + 1.4, -INF)), _over(marsh + Vector3(30, 0, 18), 1.5), 65)
	var hill := _on_the_road(func(points: PackedVector3Array, k: int) -> float: return points[k].y if points[k].y - _gen.sea_level < 160.0 else 0.0)
	await look._go(hill[0])
	await look._shot("country_hill_road", hill[0] + Vector3(0, 2.4, 0), hill[1] + Vector3(0, 1.6, 0), 70)
	await look._shot("country_hill_road_from_above", hill[0] + (hill[0] - hill[1]).normalized() * 25.0 + Vector3(0, 32, 0), hill[1], 60)
	var shore: Vector3 = Places.find(_main, {"coast": 144, "inland": 9}).origin
	await look._go(shore)
	var along: Vector3 = Places.find(_main, {"coast": 141, "inland": 5}).origin - shore
	await look._shot("country_shore", _over(shore, 2.0), _over(shore + along.normalized() * 25.0, 1.0), 70)
	# A sharp bend as you come up to it, with room for a rail outside it; and a field with a fence.
	var bend := _on_the_road(func(points: PackedVector3Array, k: int) -> float:
		var to := points[k + 5] - points[k + 3]
		var from := points[k + 3] - points[k + 1]
		var turn := Vector2(from.x, from.z).angle_to(Vector2(to.x, to.z))
		var out := Vector3(from.z, 0, -from.x).normalized() * signf(turn) * (RoadNetwork.HALF_WIDTH + 1.5)
		return absf(turn) if _main.roadside.is_free(points[k + 3] + out) else 0.0)
	await look._go(bend[0])
	await look._shot("country_bend", bend[0] + Vector3(0, 2.2, 0), bend[1] + Vector3(0, 1.0, 0), 70)
	for piece: Dictionary in _main.roadside._pieces:
		_main.roadside.settle(piece["middle"])
		var fences: Array = _main.roadside.standing().filter(func(one: Node) -> bool: return one.get("kind") == "rail_fence")
		if not fences.is_empty():
			var fence: Vector3 = fences[fences.size() / 2].global_position
			var road: Vector3 = piece["middle"]
			await look._go(road)
			await look._shot("country_fence", road + (road - fence).normalized() * 3.0 + Vector3(0, 2.2, 0), fence + Vector3(0, 0.5, 0), 70)
			break
	await _down_the_road()


## The best place there is for something that is as good all round it: `how_good` is asked with a
## place and how high it is over the sea.
func _best(how_good: Callable, room: float) -> Vector3:
	var best := Vector2(-600, 0)
	var most := 0.0
	for ring in range(12, 70):
		for k in 32:
			var at := Vector2.from_angle(k * TAU / 32.0) * ring * 40.0
			var least := INF
			var high := Vector2(INF, -INF)
			for way: Vector2 in [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				var there := at + way * room
				if least > most:
					var over: float = _gen.height(there.x, there.y) - _gen.sea_level
					high = Vector2(minf(high.x, over), maxf(high.y, over))
					least = minf(least, how_good.call(there, over)) - (0.0 if high.y - high.x < 12.0 else 1.0)
			if least > most:
				most = least
				best = at
	return Vector3(best.x, _gen.height(best.x, best.y), best.y)


## A few steps from there, where no crown hangs before the camera.
func _out_of_the_trees(at: Vector3) -> Vector3:
	var tile: RefCounted = _main.terrain._kept[_main.terrain.tile_of(at)]
	var trees := PackedVector2Array()
	for kind: String in tile.plants:
		for square: PackedFloat32Array in tile.plants[kind]:
			for i in range(0, square.size(), 16):
				trees.append(Vector2(square[i + 3], square[i + 11]))
	for ring in 12:
		for k in 8:
			var spot := at + Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 8.0) * ring * 2.0
			if Array(trees).all(func(tree: Vector2) -> bool: return tree.distance_to(Vector2(spot.x, spot.z)) > 6.5):
				return spot
	return at


## Of all the roads the place that is best, and one 30 m on.
func _on_the_road(how_good: Callable) -> Array[Vector3]:
	var out: Array[Vector3] = [Vector3.ZERO, Vector3.FORWARD]
	var most := -INF
	for edge: Dictionary in _gen.roads.edges:
		var points: PackedVector3Array = edge["points"]
		for k in range(8, points.size() - 12, 4):
			var good: float = how_good.call(points, k)
			if good > most:
				most = good
				var on := k
				while on < points.size() - 1 and points[on].distance_to(points[k]) < 30.0:
					on += 1
				out = [points[k], points[on]]
	return out


func _over(at: Vector3, high: float) -> Vector3:
	return Vector3(at.x, _gen.height(at.x, at.z) + high, at.z)


## As it comes past: the land is laid out on the way, as for whoever drives there.
func _down_the_road() -> void:
	var road: PackedVector3Array = _gen.roads.edges[0]["points"]
	var line := Curve3D.new()
	line.bake_interval = 1.0
	for point in road.slice(road.size() / 4):
		line.add_point(point)
	await _look._go(line.sample_baked(0.0))
	var camera: Camera3D = _look._camera
	camera.fov = 70.0
	camera.make_current()
	for step in APART * PICTURES + 1:
		var on := FAST * step / 60.0
		_main.player.global_position = line.sample_baked(on) + Vector3(0, 0.5, 0)
		_main.player.velocity = Vector3.ZERO
		camera.global_position = line.sample_baked(on) + Vector3(0, 2.0, 0)
		camera.look_at(line.sample_baked(on + 18.0) + Vector3(0, 1.7, 0))
		if step > 0 and step % APART == 0:
			await _look._drawn("country_drive_%d" % (step / APART), 1)
		else:
			await _look._wait(1)
