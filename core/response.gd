extends Node3D
## What the police send, star by star (SENT), besides the officers on foot that the wanted
## level calls for itself (core/wanted.gd): more patrol cars, roadblocks on the way you are
## going (core/roadblock.gd), a helicopter (core/spotter.gd), vans with a tactical team, and
## with five stars their heaviest. And the patrols where the city's own do not come: a car
## on the roads between towns, an officer in the town you are in, a boat off the coast.
##
## Everything is sent from out of sight, and taken back once it is over and nobody sees it
## go. It hangs on `Wanted.backup_called`: with no backup called, nothing is sent.

const Around := preload("res://core/around.gd")
const Roadblock := preload("res://core/roadblock.gd")
const HelicopterScript := preload("res://core/helicopter.gd")
const Spotter := preload("res://core/spotter.gd")
const PatrolBoat := preload("res://core/patrol_boat.gd")
const TrafficCar := preload("res://core/traffic_car.gd")
const Lanes := preload("res://core/lanes.gd")
const Screen := preload("res://core/screen.gd")

## cars: patrol cars on top of the city's own. vans, heavy: with a tactical team in each.
## roadblocks: whether they put them up. helicopters: how many.
const SENT := [
	{"cars": 0, "vans": 0, "heavy": 0, "helicopters": 0, "roadblocks": false},
	{"cars": 0, "vans": 0, "heavy": 0, "helicopters": 0, "roadblocks": false},
	{"cars": 1, "vans": 0, "heavy": 0, "helicopters": 0, "roadblocks": false},
	{"cars": 2, "vans": 0, "heavy": 0, "helicopters": 1, "roadblocks": true},
	{"cars": 2, "vans": 1, "heavy": 0, "helicopters": 1, "roadblocks": true},
	{"cars": 2, "vans": 1, "heavy": 1, "helicopters": 2, "roadblocks": true},
]
## Seconds from the star that calls for it to setting out, and before another is sent.
const SETS_OUT := {"cars": 6.0, "vans": 10.0, "heavy": 14.0, "helicopters": 16.0, "roadblocks": 8.0}
const AGAIN := {"cars": 8.0, "vans": 25.0, "heavy": 30.0, "helicopters": 45.0, "roadblocks": 22.0}
## Where a car sets out, from where you were last seen (m), and how far off one is too far
## behind to be any use.
const CAR_FROM := Vector2(110, 240)
const TOO_FAR := 420.0
## How fast you have to be going to be headed off (m/s), and how far ahead of you (m).
const HEADED_OFF_FROM := 7.0
const BLOCK_AT := Vector2(100, 230)
## Nobody is driving this near to where cars are put across the road (m): who comes later
## sees them in time.
const ROOM_TO_STOP := 20.0
## The patrols of the country: how often they are looked at (s), and how near a town's
## middle you are for it to have its officer (m).
const PATROLS_EVERY := 2.0
const TOWN_NEAR := 150.0
const BEAT := 14.0

var world: Node
var wanted: Node
var region_police: Dictionary = {}
## What was sent and is out: [the car, its kind].
var cars: Array[Array] = []
var helicopters: Array[Node3D] = []
var roadblocks: Array[Node3D] = []
var boat: Node3D
var highway_car: Node3D
var town_officer: Node3D
var _rng := RandomNumberGenerator.new()
var _in := {}  # kind -> s until one may be sent
var _patrol_in := 0.0
var _called := false  # for backup
var _was_stars := 0


func setup(p_world: Node) -> void:
	world = p_world
	wanted = world.wanted
	region_police = world.region.get("police", {})
	_rng.seed = 911
	wanted.backup_called.connect(func() -> void: _called = true)
	wanted.stars_changed.connect(_on_stars)
	set_process(not region_police.is_empty())


func _on_stars(stars: int) -> void:
	for kind: String in SETS_OUT:
		# (The clock of a kind starts with the star that first asks for it.)
		if int(SENT[stars][kind]) > 0 and int(SENT[_was_stars][kind]) == 0:
			_in[kind] = SETS_OUT[kind]
	_was_stars = stars


func _process(delta: float) -> void:
	for kind: String in _in:
		_in[kind] -= delta
	if _called and Screen.my_turn():
		_called = false
		_send()
	_patrol_in -= delta
	if _patrol_in <= 0.0:
		_patrol_in = PATROLS_EVERY
		_take_back()
		if wanted.stars == 0:
			_patrol_the_country()


func _due(kind: String, out: int) -> bool:
	if out >= int(SENT[wanted.stars][kind]) or _in.get(kind, 0.0) > 0.0:
		return false
	_in[kind] = AGAIN[kind]
	return true


## Once a second while they are after you.
func _send() -> void:
	if region_police.is_empty():
		return
	for kind in ["cars", "vans", "heavy"]:
		var out := cars.filter(func(sent: Array) -> bool: return is_instance_valid(sent[0]) and sent[1] == kind).size()
		if _due(kind, out):
			send_car(kind)
			return  # (one vehicle at a time: the next when they call again)
	helicopters = helicopters.filter(func(one: Node3D) -> bool: return is_instance_valid(one))
	if _due("helicopters", helicopters.size()):
		send_helicopter()
	if _due("roadblocks", 0 if roadblocks.is_empty() else 1) and not block_the_road():
		_in["roadblocks"] = 2.0  # (nowhere good just now)
	_send_boat()


func _vehicle_for(kind: String) -> String:
	return String(region_police.get({"cars": "car", "vans": "van", "heavy": "heavy"}[kind], region_police.get("car", "base.police_car")))


## A police vehicle on its way to you by the lanes, from out of sight.
func send_car(kind: String) -> Node3D:
	return _car_near(_vehicle_for(kind), wanted.last_seen, CAR_FROM, kind)


func _car_near(id: String, near: Vector3, from: Vector2, kind: String, only := -1) -> Node3D:
	var car := put_car(id, near, from, only)
	if car:
		cars.append([car, kind])
	return car


## Any car, on a lane between `from.x` and `from.y` metres from `near` and out of sight; on a
## kind of lane (core/lanes.gd) if `only` says so. Null: nowhere just now.
func put_car(id: String, near: Vector3, from: Vector2, only := -1) -> Node3D:
	var lanes: RefCounted = world.lanes
	for attempt in 40:
		# (Anywhere in that ring, and from there to the lane that is nearest.)
		var some := near + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf_range(0.0, TAU)) * _rng.randf_range(from.x, from.y)
		var lane: int = lanes.nearest_lane(some)
		if (only >= 0 and lanes.kinds[lane] != only) or lanes.leads_out(lane) or lanes.lengths[lane] < 12.0:
			continue
		var at: Vector3 = lanes.point_at(lane, clampf(lanes.along(lane, some), 4.0, lanes.lengths[lane] - 6.0))
		var gap := Vector2(at.x - near.x, at.z - near.z).length()
		if gap < from.x or gap > from.y or Around.in_view(world, at + Vector3.UP, 160.0) or _taken(at):
			continue
		var traffic: Node = world.traffic if lanes.kinds[lane] == Lanes.STREET else world.highway
		var car: Node3D = TrafficCar.new()
		car.sent = true
		car.setup(traffic, id, Content.vehicles[id], lane, lanes.next_point(lane, at), at, _rng.randf_range(9.0, 13.0))
		traffic.add_child(car)
		return car
	return null


func _taken(at: Vector3, metres := 10.0) -> bool:
	for car: Node3D in Nearby.around(TrafficCar.ON_WHEELS, at, metres):
		if car.global_position.distance_to(at) < metres:
			return true
	return false


func send_helicopter() -> Node3D:
	var id := String(region_police.get("helicopter", ""))
	if id == "":
		return null
	var camera := get_viewport().get_camera_3d()
	var behind := camera.global_basis.z if camera else Vector3.BACK
	behind.y = 0.0
	# (The second comes from the other side.)
	behind = behind.normalized().rotated(Vector3.UP, 0.9 * (1 if helicopters.is_empty() else -1))
	var from: Vector3 = wanted.last_seen + behind * 260.0
	from.y = maxf(world.surface_at(from.x, from.z).y + 80.0, maxf(Spotter.roof_over(world, from), Spotter.roof_over(world, from - behind * 50.0)))
	var helicopter: Node3D = HelicopterScript.new()
	helicopter.paint = "navy"
	helicopter.setup(id, Content.vehicles[id], "taken:police")
	helicopter.position = from
	helicopter.rotation.y = atan2(behind.x, behind.z)
	helicopter.velocity = -behind * 25.0
	add_child(helicopter)
	Spotter.new().setup(helicopter, wanted)
	helicopters.append(helicopter)
	return helicopter


## Cars across the road on the way you are going, as near as they can be put up unseen.
func block_the_road() -> Node3D:
	var car: Node3D = world.player.vehicle
	if car == null or car.water or car.def.get("air", false) or not wanted.seen or absf(car.speed) < HEADED_OFF_FROM:
		return null
	var going: Vector3 = -car.global_basis.z * signf(car.speed)
	var metres := BLOCK_AT.x + absf(car.speed) * 1.5
	while metres < BLOCK_AT.y:
		var place := Roadblock.ahead_of(world, car.global_position, going, metres)
		metres += 18.0
		if place.is_empty() or Around.in_view(world, place["at"] + Vector3.UP, 170.0) or _taken(place["at"], ROOM_TO_STOP):
			continue
		var ids: Array[String] = [_vehicle_for("cars"), _vehicle_for("vans" if wanted.stars >= 4 else "cars"), _vehicle_for("cars")]
		var block := Roadblock.new()
		add_child(block)
		block.setup(world, place, ids, &"officer", false)
		roadblocks.append(block)
		return block
	return null


## What is over, or of no more use, goes when nobody sees it.
func _take_back() -> void:
	for i in range(roadblocks.size() - 1, -1, -1):
		if roadblocks[i].over():
			roadblocks[i].clear_away()
			roadblocks.remove_at(i)
	for i in range(helicopters.size() - 1, -1, -1):
		var one := helicopters[i]
		if not is_instance_valid(one):
			helicopters.remove_at(i)
		elif one.pilot.gone():
			one.queue_free()
			helicopters.remove_at(i)
			_in["helicopters"] = AGAIN["helicopters"]
	var called: Dictionary = SENT[wanted.stars]
	var kept := {}
	for i in range(cars.size() - 1, -1, -1):
		var car: Variant = cars[i][0]
		var kind: String = cars[i][1]
		if not is_instance_valid(car) or not car.is_in_group(TrafficCar.ON_WHEELS):
			cars.remove_at(i)  # (someone got into it: it is theirs)
			continue
		kept[kind] = kept.get(kind, 0) + 1
		var away: float = car.global_position.distance_to(wanted.player_position())
		var idle: bool = kept[kind] > int(called.get(kind, 1)) or away > TOO_FAR
		if idle and away > 60.0 and not Around.in_view(world, car.global_position + Vector3.UP, 200.0):
			car.traffic.retire(car)
			cars.remove_at(i)
	if boat and is_instance_valid(boat) and boat.done():
		boat.queue_free()
		boat = null


# --- Out of town --------------------------------------------------------------------------

func _patrol_the_country() -> void:
	var at: Vector3 = wanted.player_position()
	if Around.in_city(world, at) or world.highway == null:
		return
	if not is_instance_valid(highway_car) or not highway_car.is_in_group(TrafficCar.ON_WHEELS):
		highway_car = _car_near(_vehicle_for("cars"), at, Vector2(170, 380), "patrol", Lanes.ROAD)
	for town: Dictionary in world.world_gen.roads.settlements:
		var middle := Vector3(town["center"].x, town["height"], town["center"].y)
		if Vector2(at.x - middle.x, at.z - middle.z).length() < TOWN_NEAR:
			_keep_a_beat(middle)
			return
	if is_instance_valid(town_officer):
		town_officer.queue_free()
		town_officer = null


## An officer who walks round a town's middle, for as long as you are about.
func _keep_a_beat(middle: Vector3) -> void:
	if is_instance_valid(town_officer) and town_officer.global_position.distance_to(middle) < BEAT * 3.0:
		town_officer._abroad = true  # (the ground there, not the city's streets)
		return
	if is_instance_valid(town_officer):
		town_officer.queue_free()
	var ring: Array[Vector3] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var spot := middle + Vector3(corner.x, 0.0, corner.y) * BEAT
		ring.append(Vector3(spot.x, Around.ground(world, spot), spot.z))
	if ring.any(func(spot: Vector3) -> bool: return Around.in_view(world, spot + Vector3.UP, 90.0)):
		return
	town_officer = world.spawn_cop_at(ring[0])
	town_officer.go("walk")
	town_officer.backup = false
	town_officer.cross_chance = 0.0
	town_officer._ring = ring
	town_officer._index = 1
	town_officer.direction = 1
	town_officer._path.clear()
	town_officer._abroad = true


## The boat that comes for whoever runs by sea, and lies off the coast otherwise.
func _send_boat() -> void:
	if boat != null or world.world_gen == null or not region_police.has("boat"):
		return
	var car: Node3D = world.player.vehicle
	if not (car and car.water) and not world.player.swimming:
		return
	boat = PatrolBoat.launch(self, world, String(region_police["boat"]), wanted.player_position())
