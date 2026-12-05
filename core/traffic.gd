extends Node3D
## City traffic: cars follow lanes along the road grid and pick a random way at every
## intersection. They keep to the region's driving side, slow down for turns and brake for
## anything in front of them. Walk up to one and press E to take it over.
##
## Region settings ("traffic"): count, vehicles (vehicle ids), speed [min, max] in m/s.

const TrafficCar := preload("res://core/traffic_car.gd")

const LANE_OFFSET := 2.8
const RESPAWN_SECONDS := 8.0

var cfg: Dictionary = {}
var settings: Dictionary = {}
var blocks_x := 3
var blocks_z := 3
var cell := 52.0
var road := 12.0
var side := 1.0  # +1 drive on the right, -1 on the left
var rng := RandomNumberGenerator.new()

var _respawn_timer := 0.0


func setup(region: Dictionary) -> void:
	cfg = region.get("city", {})
	settings = region.get("traffic", {})
	blocks_x = int(cfg.get("blocks_x", 3))
	blocks_z = int(cfg.get("blocks_z", 3))
	road = float(cfg.get("road_width", 12.0))
	cell = float(cfg.get("block_size", 40.0)) + road
	side = -1.0 if String(region.get("driving_side", "right")) == "left" else 1.0
	rng.seed = int(cfg.get("seed", 1)) + 99
	for i in int(settings.get("count", 0)):
		spawn_car(Vector3.INF)


func cars() -> Array[Node]:
	return get_tree().get_nodes_in_group("traffic")


func _process(delta: float) -> void:
	# Keep the street busy: replace cars the player has taken.
	if cars().size() >= int(settings.get("count", 0)):
		_respawn_timer = RESPAWN_SECONDS
		return
	_respawn_timer -= delta
	if _respawn_timer <= 0.0:
		_respawn_timer = RESPAWN_SECONDS
		var player := get_tree().get_first_node_in_group("player") as Node3D
		spawn_car(player.global_position if player else Vector3.INF)


# --- Road grid --------------------------------------------------------------------------

func node_position(n: Vector2i) -> Vector3:
	return Vector3(n.x * cell, 0, n.y * cell)


func neighbors(n: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var m: Vector2i = n + d
		if m.x >= 0 and m.y >= 0 and m.x <= blocks_x and m.y <= blocks_z:
			out.append(m)
	return out


func lane_offset(dir: Vector3) -> Vector3:
	return Vector3(-dir.z, 0, dir.x) * LANE_OFFSET * side


## Start and end of the lane from intersection a to b (stopping short of both junctions).
func lane(a: Vector2i, b: Vector2i) -> Array[Vector3]:
	var pa := node_position(a)
	var pb := node_position(b)
	var dir := (pb - pa).normalized()
	var off := lane_offset(dir)
	var margin := road * 0.5 + 1.0
	return [pa + dir * margin + off, pb - dir * margin + off]


## Points that take a car through intersection b, from road a->b onto road b->c.
func turn_points(a: Vector2i, b: Vector2i, c: Vector2i) -> Array[Vector3]:
	var p0: Vector3 = lane(a, b)[1]
	var p2: Vector3 = lane(b, c)[0]
	var d1 := (node_position(b) - node_position(a)).normalized()
	var d2 := (node_position(c) - node_position(b)).normalized()
	var control: Vector3
	if d1.dot(d2) > 0.9:
		control = (p0 + p2) * 0.5
	elif d1.dot(d2) < -0.9:
		control = node_position(b) + d1 * road * 0.4  # U-turn at a dead end
	else:
		control = node_position(b) + lane_offset(d1) + lane_offset(d2)
	var points: Array[Vector3] = []
	for k in range(1, 7):
		var t := k / 6.0
		points.append(p0.lerp(control, t).lerp(control.lerp(p2, t), t))
	return points


func pick_next(previous: Vector2i, current: Vector2i) -> Vector2i:
	var options := neighbors(current)
	if options.size() > 1:
		options.erase(previous)
	return options[rng.randi() % options.size()]


# --- Cars -------------------------------------------------------------------------------

func spawn_car(avoid: Vector3) -> Node3D:
	var vehicle_ids: Array = settings.get("vehicles", [])
	if vehicle_ids.is_empty():
		return null
	var vehicle_id := String(vehicle_ids[rng.randi() % vehicle_ids.size()])
	var def: Dictionary = Content.vehicles.get(vehicle_id, {})
	if def.is_empty():
		return null
	for attempt in 20:
		var a := Vector2i(rng.randi_range(0, blocks_x), rng.randi_range(0, blocks_z))
		var b: Vector2i = neighbors(a)[rng.randi() % neighbors(a).size()]
		var ends := lane(a, b)
		var t := rng.randf_range(0.1, 0.8)
		var pos: Vector3 = ends[0].lerp(ends[1], t)
		if avoid != Vector3.INF and pos.distance_to(avoid) < 35.0:
			continue
		if _occupied(pos):
			continue
		var speeds: Array = settings.get("speed", [7, 11])
		var car: Node3D = TrafficCar.new()
		car.setup(self, vehicle_id, def, a, b, pos, rng.randf_range(float(speeds[0]), float(speeds[1])))
		add_child(car)
		return car
	return null


func _occupied(pos: Vector3) -> bool:
	for car in cars():
		if car.global_position.distance_to(pos) < 10.0:
			return true
	return false
