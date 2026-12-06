extends "res://core/npc.gd"
## A police officer on foot. Walks a beat like any pedestrian; while the player is wanted,
## chases: straight at them across open ground, or along the streets when a building is in
## the way. Close enough for long enough, they make the arrest; from three stars they get
## rough first. Backup officers (spawned out of sight) go home once the chase is over.

const CHASE_SPEED := 6.0  # slower than a running player, faster than a walking one
const GRAB_RANGE := 1.4
const GRAB_SECONDS := 1.2
const ROUGH_FROM_STARS := 3

var backup := false
var _grab := 0.0
var _route: Array[Vector3] = []
var _route_timer := 0.0
var _wanted: Node


func setup_cop(cfg: Dictionary, p_block: Vector2i, start_index: int, p_direction: int, skin: String, p_backup := false) -> void:
	setup(cfg, p_block, 1.8, start_index, 1.3, "navy", p_direction, skin)
	_body.cap = "navy"
	_body.pants = "dark"
	fighter = true
	health = 150.0
	backup = p_backup
	add_to_group("police")
	name = "Cop"


func _ready() -> void:
	_wanted = get_tree().get_first_node_in_group("wanted")


func _on_crime(_kind: String, _where: Vector3, _by: Node) -> void:
	pass  # Officers don't run from trouble; the wanted level sends them towards it.


func take_hit(damage: float, from: Node3D) -> void:
	if state == "down" or state == "thrown":
		return
	health -= damage
	Audio.play_at("sounds/punch.wav", global_position + Vector3.UP)
	if health <= 0.0:
		state = "down"
		_state_time = DOWN_SECONDS
		_body.set_pose("down")
	elif from.is_in_group("player"):
		state = "chase"


## An officer doesn't step aside for a car, and once up again goes back to the chase or
## the beat: whichever _process finds.
func _nudged() -> void:
	pass


func _get_up() -> void:
	_back_to_walking()


func _process(delta: float) -> void:
	var wanted: bool = _wanted != null and _wanted.stars > 0
	if state == "down" or state == "thrown":
		visible = true
		if _brawl(delta):
			return
	if not wanted:
		if state == "chase":
			_back_to_walking()
		if backup and not _near_camera(SLEEP_DISTANCE):
			queue_free()
			return
		super._process(delta)
		return
	state = "chase"
	visible = true
	_chase(delta)


func _chase(delta: float) -> void:
	var player: Node3D = _wanted.world.player
	var goal: Vector3 = _wanted.target()
	_route_timer -= delta
	if _route_timer <= 0.0 or _route.is_empty():
		_route_timer = 0.5
		_route = _plan_route(goal)
	var to_player: Vector3 = _wanted.player_position() - global_position
	to_player.y = 0.0
	var close: bool = to_player.length() < (2.6 if player.vehicle else GRAB_RANGE)
	# (Nobody is arrested while they swim: an officer can't get a hold from the bank.)
	if close and _wanted.seen and not player.swimming:
		_face(to_player)
		_body.animate(0.0, delta)
		_arrest(delta, player)
		return
	_grab = maxf(0.0, _grab - delta)
	if _route.is_empty():
		_body.animate(0.0, delta)  # at the last place they were seen: look around
		return
	var to_next := _route[0] - global_position
	to_next.y = 0.0
	if to_next.length() < 0.5:
		_route.pop_front()
		return
	var step := minf(CHASE_SPEED * delta, to_next.length())
	var next := position + to_next.normalized() * step
	var y := _footing(next)
	_face(to_next)
	if is_nan(y):
		_body.animate(0.0, delta)  # the water's edge: as far as an officer goes
		return
	position = Vector3(next.x, y, next.z)
	_body.animate(CHASE_SPEED, delta)


## Close to the player: hold on until the arrest; from three stars, throw punches too.
func _arrest(delta: float, player: Node3D) -> void:
	if player.vehicle and absf(player.vehicle.speed) > 1.0:
		_grab = 0.0
		return
	_grab += delta
	_punch_cool -= delta
	if _wanted.stars >= ROUGH_FROM_STARS and _punch_cool <= 0.0 and not player.vehicle:
		_punch_cool = 1.2
		_body.punch()
		Audio.play_at("sounds/punch.wav", global_position + Vector3.UP)
		GameState.hurt(8.0)
	if _grab >= GRAB_SECONDS:
		_grab = 0.0
		_wanted.world.busted()


## Straight there when nothing is in the way; otherwise along the streets via the
## intersections (a city grid: along x, then along z).
func _plan_route(goal: Vector3) -> Array[Vector3]:
	if _wanted._clear_line(global_position, goal):
		return [goal]
	var start := _nearest_node(global_position)
	var finish := _nearest_node(goal)
	var route: Array[Vector3] = [_node_position(start)]
	if start.x != finish.x and start.y != finish.y:
		route.append(_node_position(Vector2i(finish.x, start.y)))
	if finish != start:
		route.append(_node_position(finish))
	route.append(goal)
	return route


func _cell() -> float:
	return float(_cfg.get("block_size", 40.0)) + float(_cfg.get("road_width", 12.0))


func _nearest_node(p: Vector3) -> Vector2i:
	var n := Vector2i(roundi(p.x / _cell()), roundi(p.z / _cell()))
	return n.clamp(Vector2i.ZERO, Vector2i(int(_cfg.get("blocks_x", 3)), int(_cfg.get("blocks_z", 3))))


func _node_position(n: Vector2i) -> Vector3:
	return Vector3(n.x * _cell(), 0, n.y * _cell())


## On a block's sidewalk the ground is the curb; on the road it's zero.
func _ground_y(p: Vector3) -> float:
	var b := Vector2i(floori(p.x / _cell()), floori(p.z / _cell()))
	return CityBuilder.CURB_HEIGHT if _bounds(b).has_point(Vector2(p.x, p.z)) else 0.0


func _face(dir: Vector3) -> void:
	if dir.length() > 0.01:
		look_at(global_position + dir.normalized(), Vector3.UP)


func _near_camera(distance: float) -> bool:
	var camera := get_viewport().get_camera_3d()
	return camera != null and camera.global_position.distance_to(global_position) < distance
