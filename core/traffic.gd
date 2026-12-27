extends Node3D
## City traffic: cars follow the lanes of the streets (core/lanes.gd) and pick a random
## way at every intersection. They keep to the region's driving side, slow down for turns
## and brake for anything in front of them. Walk up to one and press E to take it over.
##
## The streets hold as many cars as the region asks for, and never more. Where a road
## leads out through a gate, cars change places with the roads': with the streets full,
## the next car to reach a way out takes it and becomes the other traffic's, and once it
## is through the gate there is room for one car from the roads to come in and become
## one of the streets'. So one for one, and the streets and the roads together hold what
## they held. A car too few is left for the gate to make up; two too few (the player has
## taken one) and a new car is put down. `staying_cars()` and `leaving_cars()` are the
## counts all three rules go by.
##
## In a city that comes and goes around you (core/city_stream.gd) so do its cars: how many
## there are and which is said by core/population.gd, which puts them on the lanes near you
## where you cannot see it (`spawn_near`) and takes them off again.
##
## Region settings ("traffic"): count, vehicles (vehicle ids), variants (what
## one of a kind may turn out to be), speed [min, max] in m/s.
## Every intersection has traffic lights; region "traffic_light_compliance" (0..1) is the
## share of drivers who actually stop on red.

## You ran into this car, not so hard that it stops being one of the traffic
## (core/random_events.gd).
signal dented(car: Node3D)

## Signal cycle in seconds: roads along Z go first, then roads along X.
const CYCLE := [["z", "green", 10.0], ["z", "yellow", 2.0], ["", "red", 1.0], ["x", "green", 10.0], ["x", "yellow", 2.0], ["", "red", 1.0]]

const TrafficCar := preload("res://core/traffic_car.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const CityBlock := preload("res://core/city_block.gd")
const Lanes := preload("res://core/lanes.gd")
const CityPlan := preload("res://core/city_plan.gd")

const RESPAWN_SECONDS := 8.0
## The group this traffic's own cars are in, and the kind of lane it drives.
const CARS := &"traffic"
const DRIVES := Lanes.STREET

var cfg: Dictionary = {}
var settings: Dictionary = {}
var blocks_x := 3
var blocks_z := 3
var cell := 52.0
var road := 12.0
var plan: CityPlan
var side := 1.0  # +1 drive on the right, -1 on the left
var rng := RandomNumberGenerator.new()
## Where wheels go (core/lanes.gd): this traffic drives the streets.
var lanes: RefCounted
## The traffic on the other side of the city's gates (null where there is no country).
var beyond: Node

var _respawn_timer := 0.0
var compliance := 1.0
var signal_time := 0.0
var _lamps: Dictionary = {}  # "z_red" -> StandardMaterial3D
var _lit := PackedFloat32Array()  # which of the lamps of core/built.gdshader are on


func setup(region: Dictionary, p_lanes: RefCounted) -> void:
	lanes = p_lanes
	cfg = region.get("city", {})
	settings = region.get("traffic", {})
	blocks_x = int(cfg.get("blocks_x", 3))
	blocks_z = int(cfg.get("blocks_z", 3))
	road = float(cfg.get("road_width", 12.0))
	cell = float(cfg.get("block_size", 40.0)) + road
	side = -1.0 if String(region.get("driving_side", "right")) == "left" else 1.0
	rng.seed = int(cfg.get("seed", 1)) + 99
	compliance = float(region.get("traffic_light_compliance", 1.0))
	plan = CityPlan.of(cfg)
	var police: Dictionary = region.get("police", {})
	_red_light_fine = int(police.get("red_light_fine", 0))
	if plan.streamed:
		settings = settings.duplicate()  # (its count goes with the place and the hour)
		return
	_build_traffic_lights()
	for i in int(settings.get("count", 0)):
		spawn_car(Vector3.INF)
	for i in int(police.get("patrol_cars", 0)):
		spawn_car(Vector3.INF, String(police.get("car", "base.police_car")))


func cars() -> Array[Node]:
	return get_tree().get_nodes_in_group(CARS)


## The city's own patrol cars, wherever they are: a chase can take one out of town. (Not
## those sent for a chase: core/response.gd.)
func patrol_cars() -> Array[Node]:
	return get_tree().get_nodes_in_group(TrafficCar.ON_WHEELS).filter(func(c: Node) -> bool: return c.police and not c.sent)


func _process(delta: float) -> void:
	signal_time += delta
	_update_lamps()
	_check_red_light(delta)
	if plan.streamed:
		return
	# Keep the street busy: replace cars the player has taken. (By the same counts the
	# gates go by: a car on its way in needs no replacing, nor does the one car that has
	# left through a gate, whose place is for the next car in.)
	var held := _held()
	if held.x + held.y >= int(settings.get("count", 0)) - spare():
		_respawn_timer = RESPAWN_SECONDS
		return
	_respawn_timer -= delta
	if _respawn_timer <= 0.0:
		_respawn_timer = RESPAWN_SECONDS
		var player := get_tree().get_first_node_in_group("player") as Node3D
		spawn_car(player.global_position if player else Vector3.INF)


# --- Traffic lights ---------------------------------------------------------------------

## "green", "yellow" or "red" for cars driving along an axis ("x" or "z").
func signal_for(axis: String) -> String:
	var total := 0.0
	for phase in CYCLE:
		total += phase[2]
	var t := fposmod(signal_time, total)
	for phase in CYCLE:
		if t < phase[2]:
			return phase[1] if phase[0] == axis else "red"
		t -= phase[2]
	return "red"


func _lamp(axis: String, color: String) -> StandardMaterial3D:
	var key := axis + "_" + color
	if not _lamps.has(key):
		var m := StandardMaterial3D.new()
		var tint := {"red": Color("ff3b2f"), "yellow": Color("ffc21a"), "green": Color("2ee86a")}[color] as Color
		m.albedo_color = tint.darkened(0.6)
		m.emission_enabled = true
		m.emission = tint
		_lamps[key] = m
	return _lamps[key]


func _update_lamps() -> void:
	if plan.streamed:
		var lit := PackedFloat32Array()
		for axis in ["z", "x"]:
			var state := signal_for(axis)
			for color in ["red", "yellow", "green"]:
				lit.append(1.0 if state == color else 0.0)
		if lit != _lit:
			_lit = lit
			Materials.built_material().set_shader_parameter("lit", lit)
			Materials.show_signals(CityBlock.LAMPS[lit.find(1.0)], CityBlock.LAMPS[lit.find(1.0, 3) - 3])
		return
	for axis in ["x", "z"]:
		var state := signal_for(axis)
		for color in ["red", "yellow", "green"]:
			_lamp(axis, color).emission_energy_multiplier = 3.0 if state == color else 0.0


## A signal pole at the near-right corner of every approach, facing the waiting cars.
func _build_traffic_lights() -> void:
	var batch := MeshBatcher.new()
	var body := StaticBody3D.new()
	add_child(body)
	var pole_mat := Materials.get_material(Color("3a3d42"), "metal")
	var housing_mat := Materials.get_material(Color("1c1d20"), "plastic")
	for lane in lanes.from.size():
		if lanes.kinds[lane] != Lanes.STREET or lanes.places[lanes.from[lane]] != Lanes.CORNER:
			continue
		# The lane that arrives here is the other way along the one that leaves.
		var here: Vector3 = lanes.junctions[lanes.from[lane]]
		var d: Vector3 = (here - lanes.junctions[lanes.to[lane]]).normalized()  # direction of travel
		var axis := "x" if absf(d.x) > 0.5 else "z"
		var right := Vector3(-d.z, 0, d.x) * side
		var corner := here - d * (road * 0.5 + 0.8) + right * (road * 0.5 + 0.8)
		corner.y = 0.15
		var basis := Basis(Vector3.UP, atan2(d.x, d.z))  # local -Z faces the cars
		var at := func(local: Vector3) -> Vector3: return corner + basis * local
		batch.add("cylinder", Transform3D(basis.scaled(Vector3(0.14, 3.2, 0.14)), at.call(Vector3(0, 1.6, 0))), pole_mat)
		batch.add("box", Transform3D(basis.scaled(Vector3(0.36, 1.0, 0.3)), at.call(Vector3(0, 3.5, 0))), housing_mat)
		var colors := ["red", "yellow", "green"]
		for k in 3:
			batch.add("sphere", Transform3D(basis.scaled(Vector3(0.22, 0.22, 0.1)), at.call(Vector3(0, 3.82 - k * 0.31, -0.16))), _lamp(axis, colors[k]))
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.2, 3.2, 0.2)
		shape.shape = box
		shape.position = corner + Vector3(0, 1.6, 0)
		body.add_child(shape)
	add_child(batch.build("TrafficLights"))


# --- Which way at a junction ------------------------------------------------------------

## The lane a car takes when the one it is on ends. toward: where it is trying to get to
## (a patrol car on a chase, or on its way home from one), or Vector3.INF for anywhere:
## it takes the shortest way there, out of town if that is where it leads. staying: with
## nowhere to get to, it does not leave town (a patrol car). -1: no lane for it, and it is
## taken off the road.
func next_lane(lane: int, _from: Vector3, toward := Vector3.INF, staying := false) -> int:
	return pick_next(lane, staying) if toward == Vector3.INF else lanes.toward(lane, toward)


## The lanes a car may take on from the end of this one. The way out through a gate is
## not one of them, unless the streets are full: then it is the only one.
func ways_on(lane: int, staying := false) -> PackedInt32Array:
	var ways := PackedInt32Array()
	var out := -1
	for next in lanes.after(lane):
		if lanes.leads_out(next):
			out = next
		else:
			ways.append(next)
	if out >= 0 and not staying and staying_cars() >= int(settings.get("count", 0)):
		return PackedInt32Array([out])
	return ways


## The cars that are staying in the streets: their own (patrol cars and ambulances apart: they come on
## top of what the region asks for) that have not taken a way out, and the ones still on
## the roads that have planned their way in.
func staying_cars() -> int:
	return _held().x


## The streets' cars that have taken a way out and are not through the gate yet.
func leaving_cars() -> int:
	return _held().y


## True while a car from the roads may come in through a gate: fewer cars in the streets
## than the region asks for, the ones still on their way out among them.
func room() -> bool:
	var held := _held()
	return held.x + held.y < int(settings.get("count", 0))


## How many cars short of what the region asks for the streets are left: the one place
## that is for the next car in through a gate, where there is a gate with a road to it.
func spare() -> int:
	return 1 if lanes.ways_out > 0 else 0


## (x: staying, y: leaving. See staying_cars and leaving_cars.)
func _held() -> Vector2i:
	var held := Vector2i.ZERO
	for car in cars():
		if car.police or car.on_call:
			continue
		if lanes.kinds[car._lane] == Lanes.STREET and not lanes.leads_out(car._lane):
			held.x += 1
		else:
			held.y += 1
	if beyond:
		for car in beyond.cars():
			if not car.police and not car.on_call and lanes.kinds[car._lane] == Lanes.STREET:
				held.x += 1
	return held


func pick_next(lane: int, staying := false) -> int:
	var options := ways_on(lane, staying)
	if options.is_empty():
		options.append(lanes.back(lane))  # a dead end: back the way it came
	return options[rng.randi() % options.size()]


# --- Cars -------------------------------------------------------------------------------

func spawn_car(avoid: Vector3, only_id := "") -> Node3D:
	var vehicle_ids: Array = [only_id] if only_id != "" else settings.get("vehicles", [])
	if vehicle_ids.is_empty():
		return null
	var vehicle_id := String(vehicle_ids[rng.randi() % vehicle_ids.size()])
	var def: Dictionary = Content.vehicles.get(vehicle_id, {})
	if def.is_empty():
		return null
	for attempt in 20:
		var across := rng.randi_range(0, blocks_x)
		var down := rng.randi_range(0, blocks_z)
		var out := starts(lanes.corner(across, down))
		var lane := out[rng.randi() % out.size()]
		var line: PackedVector3Array = lanes.lines[lane]
		var t := rng.randf_range(0.1, 0.8)
		var pos: Vector3 = line[0].lerp(line[1], t)
		if avoid != Vector3.INF and pos.distance_to(avoid) < 35.0:
			continue
		if _occupied(pos):
			continue
		return _put(vehicle_id, lane, pos)
	return null


func _put(vehicle_id: String, lane: int, pos: Vector3) -> Node3D:
	vehicle_id = Content.variant(settings, vehicle_id, pos)
	var car: Node3D = TrafficCar.new()
	car.setup(self, vehicle_id, Content.vehicles[vehicle_id], lane, 1, pos, _a_speed())
	car.runs_reds = not car.police and rng.randf() > compliance
	if not car.police:
		car.mind.take_after(_kind_of_driver(pos))
	add_child(car)
	return car


## Which kind of driver somebody who sets out there is, of those about at that place and hour
## (content/**/drivers). By where that is and not by the dice, as their looks are.
func _kind_of_driver(pos: Vector3) -> Dictionary:
	var world := get_tree().get_first_node_in_group("world_root") if is_inside_tree() else null
	var clock: Node = world.get("day_night") if world else null
	var district := plan.district_at(pos) if plan.streamed else ""
	var could: Array[Dictionary] = []
	var all := 0.0
	for one: Dictionary in Content.kinds("drivers").values():
		if one.has("districts") and not district in one["districts"] or one.has("hours") and (clock == null or not within(one["hours"], clock.time_of_day)):
			continue
		could.append(one)
		all += float(one.get("weight", 1.0))
	var luck := absi(int(rand_from_seed(hash(str(pos) + "/driver"))[0])) % 1000 / 1000.0 * all
	for one in could:
		luck -= float(one.get("weight", 1.0))
		if luck < 0.0:
			return one
	return {}


## Is it that late? ([from, to], past midnight where that is less.)
static func within(hours: Array, hour: float) -> bool:
	var from := float(hours[0])
	var to := float(hours[1])
	return hour >= from and hour < to if from < to else hour >= from or hour < to


## Somebody has got into a car that stood in a bay beside `lane` (core/parked.gd `let_out`) and is
## about to drive it: one of the traffic from here on, in its place to the millimetre.
func out_of_a_bay(was: Dictionary, lane: int, p_driver: Dictionary, cruise: float) -> Node3D:
	var at: Transform3D = was["at"]
	var car: Node3D = TrafficCar.new()
	car.given = was
	car.plate = was["plate"]
	car.setup(self, was["id"], Content.vehicles[was["id"]], lane, lanes.next_point(lane, at.origin), at.origin, cruise)
	car.driver = p_driver
	car.speed = 0.0
	car.mind.take_after(_kind_of_driver(at.origin))
	add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, at.basis.get_euler().y), at.origin)
	return car


## A car somewhere on one of these lanes, where `may` (Vector3 -> bool) says one can come out.
## Null: there is no such spot just now.
func spawn_near(vehicle_id: String, there: PackedInt32Array, may: Callable, tries := 6) -> Node3D:
	if not Content.vehicles.has(vehicle_id):
		return null
	for attempt in tries if not there.is_empty() else 0:
		var lane: int = there[rng.randi() % there.size()]
		var line: PackedVector3Array = lanes.lines[lane]
		var pos: Vector3 = line[0].lerp(line[1], rng.randf_range(0.1, 0.8))
		if may.call(pos) and not _occupied(pos):
			return _put(vehicle_id, lane, pos)
	return null


## The lanes a new car can be put on at a corner: any that leaves it but the way out of
## town.
func starts(junction: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for way in lanes.leaving(junction):
		if not lanes.leads_out(way):
			out.append(way)
	return out


func _a_speed() -> float:
	var speeds: Array = settings.get("speed", [7, 11])
	return rng.randf_range(float(speeds[0]), float(speeds[1]))


## A car that has driven in through a gate is one of the streets' cars from here on: it
## drives at a speed of theirs, on their level ground, and may or may not stop for reds
## (a patrol car's own business: on a chase it does not).
func take_over(car: Node3D) -> void:
	car.remove_from_group(car.traffic.CARS)
	car.add_to_group(CARS)
	car.traffic = self
	car.cruise = _a_speed()
	var runs := rng.randf() > compliance
	if not car.police and not car.on_call:
		car.runs_reds = runs
	car.global_position.y = lanes.lines[car._under][0].y
	car.rotation.x = 0.0


## Takes a car off the road (one with no lane to go on to).
func retire(car: Node) -> void:
	car.remove_from_group(CARS)
	car.remove_from_group(TrafficCar.ON_WHEELS)
	car.queue_free()


# --- Red-light tickets --------------------------------------------------------------------

## Driving into an intersection on red with a patrol car watching (and not already wanted)
## costs a ticket: region police "red_light_fine".
const TICKET_WATCH := 40.0
var _red_light_fine := 0
var _in_junction := Vector2i(-1, -1)
var _ticket_cool := 0.0
## The last ticket's intersection (for tests and the notice).
var last_ticket := Vector2i(-1, -1)


func _check_red_light(delta: float) -> void:
	_ticket_cool -= delta
	if _red_light_fine <= 0:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var car: Node3D = player.vehicle if player else null
	if car == null or car.def.get("air", false):
		_in_junction = Vector2i(-1, -1)
		return
	var p := car.global_position
	var n := plan.junction_at(Vector2(p.x, p.z))
	if n == Vector2i.MAX:
		_in_junction = Vector2i(-1, -1)
		return
	if n == _in_junction:
		return
	_in_junction = n
	var forward: Vector3 = -car.global_transform.basis.z * signf(car.speed if absf(car.speed) > 0.1 else 1.0)
	var axis := "x" if absf(forward.x) > absf(forward.z) else "z"
	if signal_for(axis) != "red" or absf(car.speed) < 2.0 or _ticket_cool > 0.0:
		return
	var wanted := get_tree().get_first_node_in_group("wanted")
	if wanted and wanted.stars > 0:
		return
	for cop in patrol_cars():
		if cop.global_position.distance_to(p) < TICKET_WATCH and wanted._clear_line(cop.global_position, p):
			_ticket_cool = 10.0
			last_ticket = n
			var fine := mini(GameState.money, _red_light_fine)
			GameState.try_spend(fine)
			GameState.notify(Content.t("ticket_red_light", [GameState.format_money(fine)]))
			GameState.report_crime("red_light", p, player)
			return


## No room for a new car at `pos`: traffic is close, or a parked vehicle stands there. (A
## car spawned into the taxi parked in its lane, the taxi was pushed up onto its roof, and
## stayed 1.4 m in the air after the car drove off.)
func _occupied(pos: Vector3) -> bool:
	for car in cars():
		if car.global_position.distance_to(pos) < 10.0:
			return true
	for parked in get_tree().get_nodes_in_group("vehicle"):
		if parked.global_position.distance_to(pos) < 10.0:
			return true
	return false
