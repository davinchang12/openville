extends "res://core/npc.gd"
## A police officer on foot. Walks a beat like any pedestrian; while the player is wanted,
## chases: straight at them across open ground, or along the streets when a building is in
## the way. Close enough for long enough, they make the arrest; from three stars they get
## rough first. Backup officers (spawned out of sight) go home once the chase is over.

const CHASE_SPEED := 6.0  # slower than a running player, faster than a walking one
const GRAB_RANGE := 1.4
const GRAB_SECONDS := 1.2
const ROUGH_FROM_STARS := 3
## How far an officer can tell that the way straight ahead is ground all the way (m),
## which is also the furthest point of a way they will say they can walk straight to;
## and how often along a line they look.
const SIGHT := 60.0
const WALK_CHECK := 5.0
## How long a plan is kept (s): straight at them, and one that asked the ways. The second
## is given up sooner when they have moved this far from where it was heading (m).
const STRAIGHT_FOR := 0.5
const WAY_FOR := 2.0
const GOAL_MOVED := 6.0
## Officers who may make a plan in the same frame. The rest ask again in the next, and
## get their turn because a plan, once made, is kept for at least STRAIGHT_FOR.
const PLANS_A_FRAME := 1

static var _plans_frame := -1
static var _plans := 0

var backup := false
var _grab := 0.0
var _route: Array[Vector3] = []
var _route_timer := 0.0
var _route_age := 0.0
var _route_goal := Vector3.ZERO
var _asked_the_ways := false
## The frame of their last step of a chase.
var _chased_frame := -1
var _wanted: Node
## The city's edge, asked for once (and whether there is country beyond it at all).
var _town_known := false
var _has_country := false
var _town := Rect2()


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
		# (Left out of town by a chase, an officer walks home over the ground that is
		# there, not at the height of the city's streets.)
		if visible and state == "walk" and _out_of_town():
			var ground := _footing(position)
			if not is_nan(ground):
				position.y = ground
		return
	state = "chase"
	visible = true
	_chase(delta)


## Is this officer outside the city? (Where its edge is, is asked for once: in the
## streets this costs a look at a rectangle.)
func _out_of_town() -> bool:
	if not _town_known:
		_town_known = true
		if _world_node == null:
			_world_node = get_tree().get_first_node_in_group("world_root")
		var gen: RefCounted = _world_node.get("world_gen") if _world_node else null
		_has_country = gen != null
		if gen:
			_town = gen.city_rect
	return _has_country and not _town.has_point(Vector2(position.x, position.z))


func _chase(delta: float) -> void:
	var player: Node3D = _wanted.world.player
	var goal: Vector3 = _wanted.target()
	# A new plan when there is none, when this one is old, or when they have moved on
	# from where it was heading. A way round takes thought, so it is kept longer than
	# "straight at them", and only so many officers think in one frame.
	# (Back on a chase after anything else, a beat or the ground: the old plan is from
	# another place.)
	if Engine.get_process_frames() != _chased_frame + 1:
		_route.clear()
	_chased_frame = Engine.get_process_frames()
	_route_timer -= delta
	_route_age += delta
	if (_route.is_empty() or _route_timer <= 0.0 or (_route_age > STRAIGHT_FOR and _flat(goal, _route_goal) > GOAL_MOVED)) and _may_plan():
		_route = _plan_route(goal)
		_route_goal = goal
		_route_age = 0.0
		_route_timer = WAY_FOR if _asked_the_ways else STRAIGHT_FOR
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
		_body.animate(0.0, delta)  # no plan yet: their turn to make one comes
		return
	var to_next := _route[0] - global_position
	to_next.y = 0.0
	if to_next.length() < 0.5:
		if _route.size() > 1:
			_route.pop_front()
		else:
			# At the last place they were seen: look around. (The plan is kept, so
			# standing here does not ask for a new one every frame.)
			_body.animate(0.0, delta)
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


## Straight at them while nothing is in the way and there is ground ahead; otherwise along
## the ways on foot (core/ways.gd): the streets, the roads between towns, their bridges,
## the pier. So an officer goes round a building, and round water by the bridge.
func _plan_route(goal: Vector3) -> Array[Vector3]:
	_asked_the_ways = false
	var clear: bool = _wanted._clear_line(global_position, goal)
	var ahead := _as_far_as(global_position, goal) if clear else global_position
	var ways: RefCounted = _wanted.world.get("ways_on_foot")
	if ways == null or (clear and (ahead == goal or _flat(global_position, ahead) > SIGHT - WALK_CHECK)):
		return [goal]
	_asked_the_ways = true
	# (Someone in the water is in reach of no point: the ways then end at the nearest
	# one, without a look from each of the nearest few.)
	var afloat := is_nan(_footing(goal))
	var reach := func(from: Vector3, to: Vector3) -> bool: return (afloat and to == goal) or _can_go(from, to)
	# Already on a way: the new one goes on from the point they are heading for.
	var on_way := _route.size() > 1
	var route: Array[Vector3] = []
	for point in ways.route(_route[0] if on_way else global_position, goal, reach, on_way):
		route.append(point)
	# Not to the first point and back. On a way already, they are on the link to it:
	# when the new way comes straight back along that link, they turn where they are.
	# Otherwise, when they are past it and the one after can be had as well. And not on
	# to the last point when the goal is short of it and can be had from the one before.
	# (Each "can be had" is a whole line to look along: asked only when the distances
	# say it could matter.)
	if route.size() > 1:
		if on_way:
			if _beside_line(global_position, route[0], route[1]):
				route.pop_front()
		elif _flat(global_position, route[1]) < _flat(route[0], route[1]) and _can_go(global_position, route[1]):
			route.pop_front()
	if route.size() > 1 and _flat(route[-2], goal) < _flat(route[-2], route[-1]) and _can_go(route[-2], goal):
		route.pop_back()
	# For someone in the water the ways may end further from them than the ground
	# straight ahead does: off a beach they are nearer from the beach than from the pier
	# down the coast. Then the bank is where the chase ends.
	if afloat and clear and not route.is_empty() and _flat(ahead, goal) < _flat(route[-1], goal):
		route.clear()
	route.append(goal)
	return route


## Can someone on foot go straight from one place to the other: nothing solid between
## them at head height, and something to stand on at every step. Further than SIGHT the
## answer is no, unlooked: the points of a way are closer together than that.
func _can_go(from: Vector3, to: Vector3) -> bool:
	return _flat(from, to) <= SIGHT and _wanted._clear_line(from, to) and _as_far_as(from, to) == to


## How far along the straight line from one place to another there is something to
## stand on (ground, a deck, planks, water to the knees): `to` itself when all the way.
## Nobody can tell further than SIGHT, and the answer stops there.
func _as_far_as(from: Vector3, to: Vector3) -> Vector3:
	var gen: RefCounted = _wanted.world.get("world_gen")
	if gen == null or (gen.city_rect.has_point(Vector2(from.x, from.z)) and gen.city_rect.has_point(Vector2(to.x, to.z))):
		return to
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var far := flat.length()
	var steps := ceili(minf(far, SIGHT) / WALK_CHECK)
	var along := flat / maxf(far, 0.001)
	var reached := from
	for k in range(1, steps + 1):
		var spot := from + along * minf(k * WALK_CHECK, far)
		if is_nan(_footing(spot)):
			return reached
		reached = spot
	return to if far <= SIGHT else reached


static func _may_plan() -> bool:
	var frame := Engine.get_process_frames()
	if frame != _plans_frame:
		_plans_frame = frame
		_plans = 0
	_plans += 1
	return _plans <= PLANS_A_FRAME


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Is a place within a couple of steps of the straight line between two others (flat)?
static func _beside_line(place: Vector3, from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var along := Vector2(to.x, to.z) - a
	var p := Vector2(place.x, place.z)
	var t := clampf((p - a).dot(along) / maxf(along.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + along * t) < 1.5


func _cell() -> float:
	return float(_cfg.get("block_size", 40.0)) + float(_cfg.get("road_width", 12.0))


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
