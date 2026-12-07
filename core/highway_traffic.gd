extends Node3D
## Traffic on the roads between towns. A handful of cars live near the player: they appear
## out on the roads a little way off, drive the lanes of those roads (core/lanes.gd), pick
## a road at every town, and are dropped once far away. Near Bayport's edge, cars heading into the
## city turn back if the player could see them, and quietly leave otherwise.
##
## Region settings ("world.traffic"): count, speed [min, max] in m/s. Vehicle models come
## from the city's "traffic.vehicles".

const TrafficCar := preload("res://core/traffic_car.gd")
const Lanes := preload("res://core/lanes.gd")

const SPAWN_MIN := 150.0
const SPAWN_MAX := 350.0
const DESPAWN := 480.0
const SPAWN_EVERY := 1.0
## The group this traffic's own cars are in.
const CARS := &"highway_traffic"

var network: RefCounted
var gen: RefCounted
var count := 0
var speed := Vector2(13, 18)
var vehicle_ids: Array = []
var rng := RandomNumberGenerator.new()
## Where wheels go (core/lanes.gd): this traffic drives the roads between towns.
var lanes: RefCounted

var _timer := 0.0


func setup(p_gen: RefCounted, region: Dictionary, p_lanes: RefCounted) -> void:
	lanes = p_lanes
	gen = p_gen
	network = gen.roads
	var settings: Dictionary = region.get("world", {}).get("traffic", {})
	count = int(settings.get("count", 0))
	var s: Array = settings.get("speed", [13, 18])
	speed = Vector2(float(s[0]), float(s[1]))
	vehicle_ids = region.get("traffic", {}).get("vehicles", [])
	rng.seed = int(region.get("world", {}).get("seed", 1)) + 313


func cars() -> Array[Node]:
	return get_tree().get_nodes_in_group(CARS)


## Height under a car: the road surface (bridge decks included), else the ground.
func ground(x: float, z: float) -> float:
	var road: float = network.road_height(x, z)
	return road if road != INF else gen.height(x, z)


## The lane a car takes when the one it is on ends: another road out of the town it has
## reached, or back the way it came at a dead end. At a gate of the city it turns back if
## the player could see it, and otherwise leaves (-1).
func next_lane(lane: int, from: Vector3, _toward := Vector3.INF) -> int:
	if lanes.places[lanes.to[lane]] == Lanes.GATE:
		return lanes.back(lane) if _player_position().distance_to(from) <= 120.0 else -1
	var options: PackedInt32Array = lanes.after(lane)
	if options.is_empty():
		return lanes.back(lane)
	return options[rng.randi() % options.size()]


func retire(car: Node) -> void:
	car.remove_from_group(CARS)
	car.remove_from_group(TrafficCar.ON_WHEELS)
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
	var spots: Array[Vector2i] = []  # lane, the point of it
	for lane in lanes.from.size():
		if lanes.kinds[lane] != Lanes.ROAD:
			continue
		var line: PackedVector3Array = lanes.lines[lane]
		for k in range(2, line.size() - 2, 3):
			var d := line[k].distance_to(pos)
			if d >= min_distance and d <= max_distance and _clear(line[k]):
				spots.append(Vector2i(lane, k))
	if spots.is_empty():
		return null
	var spot: Vector2i = spots[rng.randi() % spots.size()]
	var vehicle_id := String(vehicle_ids[rng.randi() % vehicle_ids.size()])
	var def: Dictionary = Content.vehicles.get(vehicle_id, {})
	if def.is_empty():
		return null
	var car: Node3D = TrafficCar.new()
	car.setup(self, vehicle_id, def, spot.x, spot.y + 1, lanes.lines[spot.x][spot.y], rng.randf_range(speed.x, speed.y))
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
