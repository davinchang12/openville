extends Node3D
## Police cars parked across the road ahead of you, officers behind them, and spikes in
## front of them. On one side there is a gap a car goes through, with no spikes before it:
## which side, you see as you come up to it.
##
## Where it stands is asked of the lanes (`ahead_of`): the way you are really going, straight
## on where a road leads on. Once you are past it, or it is over, it is cleared away as soon
## as nobody can see that happen (core/response.gd asks `over`).

const VehicleScript := preload("res://core/vehicle.gd")
const LightBar := preload("res://core/light_bar.gd")
const SpikeStrip := preload("res://core/spike_strip.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Lanes := preload("res://core/lanes.gd")
const Around := preload("res://core/around.gd")
const RoadMesh := preload("res://core/road_mesh.gd")

## Who a driver has to stop for (core/traffic_car.gd): the cars that stand here.
const GROUP := &"roadblock"
## The gap, from the edge of the road (m): a car is 1.8 m wide, and there is a kerb or a
## shoulder beside it to use as well.
const GAP := 3.1
## The spikes lie this far before the cars.
const SPIKES_BEFORE := 11.0
## A roadblock keeps this clear of the crossings at either end of its road (m).
const FROM_CROSSING := 15.0
## Officers here stay behind their cars until you are this near on foot (m).
const COMES_OUT := 20.0
const LASTS := 80.0  # s
## Nobody's middle may be nearer than this to the line the cars will stand on (m): half of
## how deep they stand and half a car.
const DEEP := 5.5
## The most a car that comes that way needs to stop before it (m).
const STOPS_IN := 18.0

var world: Node
var cars: Array[Node3D] = []
var officers: Array[Node3D] = []
var spikes: Node3D
## The middle of the gap (world), and the width of the road's half.
var gap := Vector3.ZERO
var age := 0.0
var _look := 0.0


## The place on the road `metres` ahead of someone at `at` who is going along `heading`:
## {"at": the middle of the road, "along": the way they will come, "half": half the road's
## width}, or {} where there is none (the road ends, or it is too near a crossing).
static func ahead_of(world: Node, at: Vector3, heading: Vector3, metres: float) -> Dictionary:
	var lanes: RefCounted = world.lanes
	var lane: int = lanes.lane_for(at, heading)
	if lane < 0:
		return {}
	var here: float = lanes.along(lane, at)
	var left := metres
	for turn in 12:
		var room: float = lanes.lengths[lane] - here
		if left <= room:
			var there: float = clampf(here + left, FROM_CROSSING, lanes.lengths[lane] - FROM_CROSSING)
			if lanes.lengths[lane] < FROM_CROSSING * 2.0 or (turn == 0 and there < here + 40.0):
				return {}
			return _across(world, lane, there)
		left -= room
		var next := _straight_on(lanes, lane)
		if next < 0:
			return {}
		lane = next
		here = 0.0
	return {}


## The lane that goes on most nearly the way this one ends.
static func _straight_on(lanes: RefCounted, lane: int) -> int:
	var out: Vector3 = lanes.point_at(lane, lanes.lengths[lane]) - lanes.point_at(lane, lanes.lengths[lane] - 2.0)
	var best := -1
	var most := 0.2  # (not round a corner sharper than that)
	for next: int in lanes.after(lane):
		var on: Vector3 = lanes.point_at(next, 4.0) - lanes.point_at(next, 0.0)
		var same := Vector2(out.x, out.z).normalized().dot(Vector2(on.x, on.z).normalized())
		if same > most:
			most = same
			best = next
	return best


static func _across(world: Node, lane: int, metres: float) -> Dictionary:
	var lanes: RefCounted = world.lanes
	var on: Vector3 = lanes.point_at(lane, metres)
	var along: Vector3 = lanes.point_at(lane, metres + 2.0) - lanes.point_at(lane, metres - 2.0)
	along.y = 0.0
	var other: int = lanes.back(lane)
	var middle := on
	if other >= 0:
		middle = (on + lanes.point_at(other, lanes.along(other, on))) * 0.5
	var street: bool = lanes.kinds[lane] == Lanes.STREET
	if street and world.city.has_method("between_palms"):
		middle = world.city.between_palms(middle)
	return {"at": middle, "along": along.normalized(), "half": lanes.street_width(lane) * 0.5 if street else 4.5, "lane": lane}


## Is there room to stand it up there? Not on top of a car, nor so near before one that comes
## that it could not stop: it would run into them and push them out of their places.
static func room(place: Dictionary) -> bool:
	var at: Vector3 = place["at"]
	var along: Vector3 = place["along"]
	var across := along.cross(Vector3.UP)
	for group: StringName in [&"vehicle", &"on_wheels"]:
		for car: Node3D in Nearby.around(group, at, DEEP + STOPS_IN + float(place["half"])):
			var off := car.global_position - at
			if absf(off.dot(across)) > float(place["half"]) + 1.0:
				continue
			var from := off.dot(along)
			var closing := maxf(0.0, -car.moving().dot(along) * signf(from))
			if absf(from) < DEEP + minf(STOPS_IN, closing * closing / 10.0 + closing * 0.3):
				return false
	return true


## Stood up at a place from `ahead_of`: as many of `vehicles` as the road is wide for.
func setup(p_world: Node, place: Dictionary, vehicles: Array[String], officer_role := &"officer") -> void:
	name = "Roadblock"
	world = p_world
	var along: Vector3 = place["along"]
	# Local +Z is where you come from, +X to your right.
	transform = Transform3D(Basis.looking_at(along, Vector3.UP), place["at"])
	var half: float = place["half"]
	var side := 1.0 if hash(place["at"].snapped(Vector3.ONE)) % 2 == 0 else -1.0  # (the gap's)
	gap = to_global(Vector3(side * (half - GAP * 0.5), 0.0, 0.0))
	var room := half * 2.0 - GAP
	var x := -side * half
	for id in vehicles:
		var def: Dictionary = Content.vehicles[id]
		var box: Array = def["model"]["box"]
		var long: float = float(box[1][2]) - float(box[0][2])
		if room < long * 0.8 and not cars.is_empty():
			break
		# (Across the road, one of them a little askew: they were pulled up in a hurry.)
		var askew := deg_to_rad(8.0 if cars.is_empty() else -13.0)
		_add_car(id, def, Vector3(x + side * (long * 0.5 + 0.1), 0.0, 0.0 if cars.is_empty() else 0.9), PI * 0.5 * side + askew)
		x += side * (long + 0.2)
		room -= long + 0.2
	if cars.size() == 1:
		# On a road one car is all there is room for: the one it came with stands behind.
		_add_car(vehicles[-1], Content.vehicles[vehicles[-1]], Vector3(-side * (half - 1.1), 0.0, -7.6), deg_to_rad(6.0) * side)
	spikes = SpikeStrip.new()
	spikes.setup(half * 2.0 - GAP)
	spikes.position = Vector3(-side * GAP * 0.5, 0.0, SPIKES_BEFORE)
	add_child(spikes)
	_lay_on_the_road(spikes)
	_add_cones(side, half)
	for k in 2:
		var cop: Node3D = world.spawn_cop_at(to_global(Vector3(-side * (half - 2.0 - k * 3.4), 0.0, -2.1)), officer_role)
		cop.look_at(cop.global_position - along, Vector3.UP)
		cop.set_process(false)
		officers.append(cop)


func _add_car(id: String, def: Dictionary, at: Vector3, yaw: float) -> void:
	var car: Node3D = VehicleScript.new()
	car.setup(id, def, "taken:roadblock")
	car.position = at
	car.rotation.y = yaw
	car.add_to_group(GROUP)
	add_child(car)
	car.set_physics_process(false)  # (far off nothing under it is solid: see _process)
	_put_on_the_ground(car)
	var bar := LightBar.new()
	bar.setup(def)
	bar.on = true
	car.add_child(bar)
	cars.append(car)


func _put_on_the_ground(thing: Node3D) -> void:
	thing.global_position.y = Around.ground(world, thing.global_position)


## What lies flat on it would be under the asphalt, which out of town is drawn above the
## ground that is driven on.
func _lay_on_the_road(thing: Node3D) -> void:
	_put_on_the_ground(thing)
	if not Around.in_city(world, thing.global_position):
		thing.global_position.y += RoadMesh.LIFT


## Cones from the spikes to the cars, along the edge of the gap.
func _add_cones(side: float, half: float) -> void:
	var batch := MeshBatcher.new()
	var orange := Color("e8641e")
	var white := Color("f4f4f0")
	for k in 4:
		var at := Vector3(side * (half - GAP - 0.1), 0.0, 2.6 + k * 2.5)
		batch.put(MeshBatcher.unit_arrays("box"), Transform3D(Basis.from_scale(Vector3(0.36, 0.04, 0.36)), at + Vector3(0, 0.02, 0)), orange, "plastic")
		batch.put(MeshBatcher.unit_arrays("cone"), Transform3D(Basis.from_scale(Vector3(0.28, 0.66, 0.28)), at + Vector3(0, 0.36, 0)), orange, "plastic")
		batch.put(MeshBatcher.unit_arrays("cylinder"), Transform3D(Basis.from_scale(Vector3(0.165, 0.1, 0.165)), at + Vector3(0, 0.37, 0)), white, "plastic")
	var cones := batch.build("Cones")
	cones.visibility_range_end = 90.0
	add_child(cones)
	_lay_on_the_road(cones)


func _process(delta: float) -> void:
	age += delta
	_look -= delta
	if _look > 0.0:
		return
	_look = 0.25
	var player: Node3D = world.player
	for i in range(cars.size() - 1, -1, -1):
		var car := cars[i]
		if not is_instance_valid(car):
			cars.remove_at(i)
		elif car.driver != null:
			cars.remove_at(i)  # (taken: it is a car like any other now)
			car.remove_from_group(GROUP)
			world.adopt_vehicle(car)
		elif not car.is_physics_processing() and car.global_position.distance_to(player.global_position) < 80.0:
			car.set_physics_process(true)
	for i in range(officers.size() - 1, -1, -1):
		var cop := officers[i]
		if not is_instance_valid(cop) or cop.is_processing():
			officers.remove_at(i)
		elif world.wanted.stars == 0 or cop.global_position.distance_to(world.wanted.player_position()) < COMES_OUT and (player.vehicle == null or absf(player.vehicle.speed) < 2.0):
			cop.set_process(true)


## Is it done with? You are past it or far away, the chase is over, or it has stood there
## long enough; and nobody is looking.
func over() -> bool:
	var at: Vector3 = world.wanted.player_position()
	var far := Vector2(at.x - global_position.x, at.z - global_position.z).length()
	var past := to_local(at).z < -12.0 and far > 60.0
	if not (past or far > 260.0 or age > LASTS or world.wanted.stars < 3):
		return false
	return far > 40.0 and not Around.in_view(world, global_position + Vector3.UP, 130.0)


## Everything goes but the officers who have gone after you.
func clear_away() -> void:
	for cop in officers:
		if is_instance_valid(cop):
			cop.queue_free()
	queue_free()
