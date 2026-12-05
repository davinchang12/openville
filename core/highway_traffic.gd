extends Node3D
## Traffic on the roads between towns. A handful of cars live near the player: they appear
## out on the roads a little way off, drive the region's side of the road, pick a road at
## every town, and are dropped once far away. Near Bayport's edge, cars heading into the
## city turn back if the player could see them, and quietly leave otherwise.
##
## Region settings ("world.traffic"): count, speed [min, max] in m/s. Vehicle models come
## from the city's "traffic.vehicles".

const HighwayCar := preload("res://core/highway_car.gd")

const LANE_OFFSET := 2.25
const SPAWN_MIN := 150.0
const SPAWN_MAX := 350.0
const DESPAWN := 480.0
const SPAWN_EVERY := 1.0

var network: RefCounted
var gen: RefCounted
var count := 0
var speed := Vector2(13, 18)
var vehicle_ids: Array = []
var side := 1.0
var rng := RandomNumberGenerator.new()

var _lanes: Dictionary = {}  # Vector2i(edge, forward) -> PackedVector3Array
var _timer := 0.0
var _gate_count := 0


func setup(p_gen: RefCounted, region: Dictionary) -> void:
	gen = p_gen
	network = gen.roads
	var settings: Dictionary = region.get("world", {}).get("traffic", {})
	count = int(settings.get("count", 0))
	var s: Array = settings.get("speed", [13, 18])
	speed = Vector2(float(s[0]), float(s[1]))
	vehicle_ids = region.get("traffic", {}).get("vehicles", [])
	side = -1.0 if String(region.get("driving_side", "right")) == "left" else 1.0
	rng.seed = int(region.get("world", {}).get("seed", 1)) + 313
	_gate_count = network.nodes.size() - network.settlements.size()


func cars() -> Array[Node]:
	return get_tree().get_nodes_in_group("highway_traffic")


## Height under a car: the road surface (bridge decks included), else the ground.
func ground(x: float, z: float) -> float:
	var road: float = network.road_height(x, z)
	return road if road != INF else gen.height(x, z)


## Lane center points for driving a road in one direction, on the region's side.
func lane_points(edge: int, forward: bool) -> PackedVector3Array:
	var key := Vector2i(edge, 1 if forward else 0)
	if _lanes.has(key):
		return _lanes[key]
	var points: PackedVector3Array = network.edges[edge]["points"].duplicate()
	if not forward:
		points.reverse()
	var lane := PackedVector3Array()
	lane.resize(points.size())
	for k in points.size():
		var before := points[maxi(k - 1, 0)]
		var after := points[mini(k + 1, points.size() - 1)]
		var dir := Vector3(after.x - before.x, 0, after.z - before.z).normalized()
		lane[k] = points[k] + Vector3(-dir.z, 0, dir.x) * LANE_OFFSET * side
	_lanes[key] = lane
	return lane


## Where to go at the end of a road: another road out of the node it reached, or back the
## way it came at a dead end. {} means the car leaves (it drove into the city).
func next_road(edge: int, forward: bool, pos: Vector3) -> Dictionary:
	var e: Dictionary = network.edges[edge]
	var node: int = e["b"] if forward else e["a"]
	if node < _gate_count:
		var player := _player_position()
		if player.distance_to(pos) > 120.0:
			return {}
		return {"edge": edge, "forward": not forward}
	var options: Array[Dictionary] = []
	for i in network.edges.size():
		if i == edge:
			continue
		var other: Dictionary = network.edges[i]
		if other["a"] == node:
			options.append({"edge": i, "forward": true})
		elif other["b"] == node:
			options.append({"edge": i, "forward": false})
	if options.is_empty():
		return {"edge": edge, "forward": not forward}
	return options[rng.randi() % options.size()]


func retire(car: Node) -> void:
	car.remove_from_group("highway_traffic")
	car.queue_free()


func _process(delta: float) -> void:
	var player := _player_position()
	for car in cars():
		if car.global_position.distance_to(player) > DESPAWN:
			retire(car)
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = SPAWN_EVERY
	if cars().size() < count:
		spawn_near(player, SPAWN_MIN, SPAWN_MAX)


## Puts a car on a random lane point between min and max meters from a position.
func spawn_near(pos: Vector3, min_distance: float, max_distance: float) -> Node3D:
	if vehicle_ids.is_empty():
		return null
	var spots: Array[Vector3i] = []  # edge, forward, index
	for edge in network.edges.size():
		for forward in [true, false]:
			var lane := lane_points(edge, forward)
			for k in range(2, lane.size() - 2, 3):
				var d := lane[k].distance_to(pos)
				if d >= min_distance and d <= max_distance and _clear(lane[k]):
					spots.append(Vector3i(edge, 1 if forward else 0, k))
	if spots.is_empty():
		return null
	var spot: Vector3i = spots[rng.randi() % spots.size()]
	var vehicle_id := String(vehicle_ids[rng.randi() % vehicle_ids.size()])
	var def: Dictionary = Content.vehicles.get(vehicle_id, {})
	if def.is_empty():
		return null
	var lane := lane_points(spot.x, spot.y == 1)
	var car: Node3D = HighwayCar.new()
	car.setup_route(self, vehicle_id, def, spot.x, spot.y == 1, spot.z + 1, lane[spot.z], rng.randf_range(speed.x, speed.y))
	add_child(car)
	return car


func _clear(point: Vector3) -> bool:
	for car in cars():
		if car.global_position.distance_to(point) < 30.0:
			return false
	return true


func _player_position() -> Vector3:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return Vector3.ZERO
	return player.vehicle.global_position if player.get("vehicle") else player.global_position
