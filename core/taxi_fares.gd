extends Node
## Taxi fares, GTA style, with no menus: while the player drives a vehicle whose definition
## says "fares": true, now and then someone on the sidewalk waves and calls "Taxi!". Pull up
## beside them and they get in and say where to; stop at the place and they pay by
## distance. The caller and the destination show on the minimap (group "objective").
##
## One fare at a time: idle -> hailing -> riding -> idle. Leaving the taxi ends the fare.

const Objective := preload("res://core/objective.gd")

## A fare was brought to the door and paid.
signal paid(amount: int)

enum State { IDLE, HAILING, RIDING }

const CityPlan := preload("res://core/city_plan.gd")
const HAIL_RANGE := Vector2(20.0, 90.0)
const BOARD_DISTANCE := 7.0
const ARRIVE_DISTANCE := 10.0
const STOPPED := 1.5
const GIVE_UP_SECONDS := 70.0
const COOLDOWN := 8.0

var world: Node
## What the fare is at: the step its objective is on.
var state: State:
	get:
		return (_objective.at + 1) as State
	set(value):
		_objective.steps = _steps
		_objective.at = value - 1
var caller: Node3D          # the pedestrian who hailed or is riding
var _cab: Node3D            # the taxi they ride in (only while they ride)
var destination: Node3D     # marker at the drop-off
var place_name := ""
var fare := 0
var cooldown := 3.0

var _tick := 0.0
var _rng := RandomNumberGenerator.new()
var _objective := Objective.new()
var _steps: Array = [Hail.new(self), Ride.new(self)]


## Someone waves from the curb: done when you have stopped beside them and they are in.
class Hail extends Objective.Step:
	var fares: Node
	var waited := 0.0

	func _init(p_fares: Node) -> void:
		fares = p_fares

	func begin() -> void:
		waited = 0.0
		GameState.say(Content.t("taxi_passenger"), Content.t("taxi_hail"))

	func failed(delta: float) -> String:
		waited += delta
		var taxi: Node3D = fares._taxi()
		if taxi == null:
			return "taxi_gave_up"
		if fares.caller.get("state") != "walk":
			# Punched or run into while they waved: no fare, and they are let go to
			# run or to lie there (waiting, they stand still and nothing else).
			return "gone"
		if waited > GIVE_UP_SECONDS or fares._flat(taxi.global_position, fares.caller.global_position) > HAIL_RANGE.y * 1.8:
			return "taxi_gave_up"
		return ""

	func tick(_delta: float) -> bool:
		var taxi: Node3D = fares._taxi()
		return fares._flat(taxi.global_position, fares.caller.global_position) < BOARD_DISTANCE and absf(taxi.speed) < STOPPED and fares._board(taxi)


## They are in the back: done when you have stopped at the place they asked for.
class Ride extends Objective.Step:
	var fares: Node

	func _init(p_fares: Node) -> void:
		fares = p_fares

	func begin() -> void:
		GameState.say(Content.t("taxi_passenger"), Content.t("taxi_destination", [fares.place_name]))

	## Out of that taxi, or out of it and into another: the fare stayed in the first.
	func failed(_delta: float) -> String:
		return "" if fares._taxi() == fares._cab and fares._cab != null else "gone"

	func tick(_delta: float) -> bool:
		var taxi: Node3D = fares._cab
		return fares._flat(taxi.global_position, fares.destination.global_position) < ARRIVE_DISTANCE and absf(taxi.speed) < STOPPED

	func goal() -> Vector3:
		return fares.destination.global_position if is_instance_valid(fares.destination) else Vector3.INF


func setup(p_world: Node) -> void:
	world = p_world
	_rng.seed = randi()
	_objective.ended.connect(_over)


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.25
	if state != State.IDLE:
		_objective.tick(0.25)
		return
	var taxi := _taxi()
	if taxi and not _on_a_mission():
		cooldown -= 0.25
		if cooldown <= 0.0:
			_hail(taxi)


## With work of another kind in hand (core/missions.gd) the light on the roof is off.
func _on_a_mission() -> bool:
	var missions: Node = world.systems.get("missions")
	return missions != null and missions.run != null


## How the fare ended: at the door they asked for, or before it.
func _over(why: String) -> void:
	if why == "":
		GameState.earn(fare)
		paid.emit(fare)
		_end(Content.t("taxi_thanks"))
	else:
		_end(Content.t(why) if why == "taxi_gave_up" else "")


## Where the passenger on board wants to go (INF: nobody is). The route on the map
## follows it (core/route.gd).
func goal() -> Vector3:
	return _objective.goal()


## The vehicle the player drives, if it takes fares.
func _taxi() -> Node3D:
	var player: Node = world.player
	if player == null or player.vehicle == null or not player.vehicle.def.get("fares", false):
		return null
	return player.vehicle


func _hail(taxi: Node3D) -> void:
	var options: Array[Node3D] = []
	for npc in get_tree().get_nodes_in_group("npc"):
		var d := _flat(npc.global_position, taxi.global_position)
		# Calm passers-by only: not officers, nobody fleeing, fighting or knocked down,
		# nor anyone on the way back to a place of their own.
		if npc.is_in_group("police") or npc.get("state") != "walk" or npc.posted():
			continue
		if npc.visible and not npc.is_crossing() and d > HAIL_RANGE.x and d < HAIL_RANGE.y:
			options.append(npc)
	while not options.is_empty() and caller == null:
		var one: Node3D = options.pop_at(_rng.randi() % options.size())
		if can_stop_beside(one.global_position):
			caller = one
	if caller == null:
		cooldown = 2.0
		return
	caller.set_process(false)  # stops walking and waves from the curb
	caller.add_to_group("objective")
	_objective.start(_steps)


## Is there a road near enough for them to get in? (Not in the middle of a park or a yard:
## you would stand at the kerb, and they would wave at you until they gave up.)
func can_stop_beside(at: Vector3) -> bool:
	return _flat(_curbside(at), at) < BOARD_DISTANCE - 1.0


## They get in, if there is anywhere to go.
func _board(taxi: Node3D) -> bool:
	var place := _pick_destination(caller.global_position)
	if place.is_empty():
		_end("")
		return false
	caller.remove_from_group("objective")
	caller.visible = false
	_cab = taxi
	destination = Marker3D.new()
	destination.name = "TaxiDestination"
	destination.add_to_group("objective")
	world.add_child(destination)
	destination.global_position = _curbside(place["pos"])
	var distance := _flat(taxi.global_position, place["pos"])
	fare = 5 + int(round(distance / (15.0 if distance < 600.0 else 25.0)))
	place_name = String(place["name"])
	return true


## A city shop at least 120 m away, or now and then a town or village.
func _pick_destination(from: Vector3) -> Dictionary:
	var shops: Array = world.jobs.shops
	var towns: Array = world.jobs.destinations
	if not towns.is_empty() and _rng.randf() < 0.35:
		var t: Dictionary = towns[_rng.randi() % towns.size()]
		var label := String(t["place"]) if String(t["name"]) == "" else "%s, %s" % [t["name"], t["place"]]
		return {"name": label, "pos": t["pos"]}
	# Chosen among the shops that are far enough, not by drawing until one is: from the
	# middle of town only a few are, and after thirty unlucky draws the passenger had
	# nowhere to go and the fare ended without a word.
	var far: Array = shops.filter(func(s: Dictionary) -> bool: return _flat(from, s["pos"]) > 120.0)
	if far.is_empty():
		# A small town: the furthest shop there is.
		for s in shops:
			if far.is_empty() or _flat(from, s["pos"]) > _flat(from, far[0]["pos"]):
				far = [s]
	if far.is_empty():
		return {}
	var shop: Dictionary = far[_rng.randi() % far.size()]
	return {"name": shop["name"], "pos": shop["pos"]}


## The spot on the nearest road beside a place: where the driver stops. In the city the
## side of its street; out of town, the nearest point of the road network.
func _curbside(pos: Vector3) -> Vector3:
	var gen: RefCounted = world.world_gen
	if gen == null or gen.city_gap(pos.x, pos.z) <= 0.0:
		var spot: Vector2 = CityPlan.of(world.city_cfg).curbside(Vector2(pos.x, pos.z))
		return Vector3(spot.x, 0.0, spot.y)
	var best := pos
	var best_d := INF
	for edge in gen.roads.edges:
		for p in edge["points"]:
			var d := _flat(p, pos)
			if d < best_d:
				best_d = d
				best = p
	return best


## Ends the fare. Someone who was waving walks on from the curb; a passenger gets out
## where the taxi is, at the back door on the kerb side (wherever the ride ended: at
## the door they asked for, or where you got out), and walks on from there. Where there
## is nothing to stand on there (the taxi went into the water) or no taxi any more,
## they are back on the curb they waved from, as before there was anywhere else.
func _end(line: String) -> void:
	if is_instance_valid(caller):
		caller.remove_from_group("objective")
		if is_instance_valid(_cab) and _cab.is_inside_tree():  # (a taxi only while riding)
			var cab: Transform3D = _cab.global_transform
			var at: Vector3 = cab.origin + cab.basis.x * 1.4 * world._driving_side() + cab.basis.z * 1.2
			var ground: float = caller._footing(at)
			if not is_nan(ground):
				caller.global_position = Vector3(at.x, ground, at.z)
				caller._back_to_walking()
		caller.visible = true
		caller.set_process(true)
		if line != "":
			GameState.say(Content.t("taxi_passenger"), line)
	if is_instance_valid(destination):
		destination.queue_free()
	caller = null
	_cab = null
	destination = null
	fare = 0
	_objective.stop()
	cooldown = COOLDOWN


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
