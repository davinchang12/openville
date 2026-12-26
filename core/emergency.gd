extends Node3D
## Who comes when somebody is down or a car is on fire. A passer-by phones for them; then an
## ambulance or a fire truck sets out from a street you cannot see and comes by the lanes,
## siren on (core/traffic_car.gd `sent_to`), and two get out and do what they came for: kneel
## by whoever is hurt, bring them round or carry them off on a stretcher; put a fire out.
## Two officers come to a till that is being emptied by somebody else (core/random_events.gd):
## whoever did it, down or with their hands up, is led to the car; gone, they look about and
## drive off again.
## A dangerous animal in town brings the rangers' truck: a dart, a stretcher, and off with it.
## Then they get in again and drive away. Everyone in it is a person (core/person.gd) of the
## "crew" role with something to do; get in their way and it goes as it would.
##
## One of each is out at a time. Whoever else is down waits for the next.

const TrafficCar := preload("res://core/traffic_car.gd")
const Strangers := preload("res://core/strangers.gd")
const PersonScript := preload("res://core/person.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const StreetKit := preload("res://core/street_kit.gd")

## What each comes in, wears and carries.
const SERVICES := {
	"ambulance": {"car": "base.ambulance", "look": {"shirt": "wall_white", "pants": "navy", "cap": "blue"}, "carry": "case"},
	"fire": {"car": "base.fire_truck", "look": {"shirt": "mustard", "pants": "dark", "cap": "red"}, "carry": ""},
	"police": {"car": "base.police_car", "look": {"shirt": "navy", "pants": "dark", "cap": "navy"}, "carry": ""},
	"warden": {"car": "base.pickup", "look": {"shirt": "olive", "pants": "dark", "cap": "olive"}, "carry": "tool"},
}
const EVERY := 0.25
## How near you anything has to be for someone to come for it (m).
const FROM_YOU := 160.0
## Seconds before someone who is down is noticed by someone with a phone, how long that
## call takes, and after how long somebody at a window has rung without one.
const NOTICED_AFTER := 1.5
const CALL_SECONDS := 4.0
const RUNG_ANYWAY := 14.0
const CALLER_WITHIN := 26.0
## People come and look again this often (s).
const LOOK_AGAIN := 14.0
## Where they set out: this far from you (m), unseen.
const SETS_OUT := Vector2(70.0, 190.0)
const TREATING := 6.0
const HOSING := 6.0
const HOSE_FROM := 4.2
## How near a ranger goes to an animal, from how far off the dart is shot (m), and how long
## that takes them (s).
const DART_FROM := 8.0
const DART_WITHIN := 20.0
const DARTING := 1.2
## How near where they were called to somebody has to be for the officers to go up to them (m), and
## how long they take there (s).
const ON_THE_SPOT := 30.0
const ASKING := 3.5
const LOOKING_ABOUT := 9.0
const CREW_PACE := 3.2
const CARRY_PACE := 1.3
## Given up when the way there takes longer than this (s).
const TOO_LONG := 80.0
const GONE_AT := 75.0

class Trip:
	var kind := ""
	var target: Node3D
	var place := Vector3.ZERO  # (where it was called to)
	## Just outside the door, looking away from the house, where that is indoors (else null).
	var door: Variant
	var car: Node3D
	var crew: Array[Node3D] = []
	## "driving", "walking", "working", "lifting", "loading", "returning", "leaving".
	var stage := "driving"
	var time := 0.0
	var stretcher: Node3D
	## How far up it is held (m).
	var up := 0.0

var world: Node
var trips: Array[Trip] = []
## Whoever or whatever needs one: instance id -> {"what", "kind", "since", "seen", "caller", "called"}.
var waiting: Dictionary = {}
var rng := RandomNumberGenerator.new()
var _tick := 0.0
var _now := 0.0

static var _stretcher_mesh: Mesh


func setup(p_world: Node) -> void:
	world = p_world
	rng.seed = hash("emergency")


func _process(delta: float) -> void:
	for trip in trips:
		if trip.stretcher:
			_carry(trip, delta)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = EVERY
	_now += EVERY
	_look_for_trouble()
	_answer_the_phone()
	for trip: Trip in trips.duplicate():
		trip.time += EVERY
		_go_on(trip)


# --- Being told ----------------------------------------------------------------------------

func _look_for_trouble() -> void:
	var here: Vector3 = world.wanted.player_position()
	for person: Node3D in Nearby.around(&"npc", here, FROM_YOU):
		if person.state == "down" and not waiting.has(person.get_instance_id()) and not _on_it(person):
			waiting[person.get_instance_id()] = {"what": person, "kind": "ambulance", "since": _now, "seen": -INF, "caller": null, "called": false}
	for vehicle: Node3D in get_tree().get_nodes_in_group("vehicle"):
		var damage: Node = vehicle.get("damage")
		if damage and damage._fire and not vehicle.sunk and not waiting.has(vehicle.get_instance_id()) and not _on_it(vehicle) and _flat(vehicle.global_position, here) < FROM_YOU:
			waiting[vehicle.get_instance_id()] = {"what": vehicle, "kind": "fire", "since": _now, "seen": -INF, "caller": null, "called": false}


func _on_it(what: Node3D) -> bool:
	return trips.any(func(trip: Trip) -> bool: return is_same(trip.target, what))


## Is it still as bad as it was?
static func needs_help(what: Variant, kind: String) -> bool:
	if not is_instance_valid(what):
		return false
	if kind == "warden":
		return what.asleep or what.alive()
	return what.state == "down" if kind == "ambulance" else what.damage._fire != null


func _answer_the_phone() -> void:
	for id: int in waiting.keys():
		var case: Dictionary = waiting[id]
		var what: Variant = case["what"]
		if not needs_help(what, case["kind"]) or _flat(what.global_position, world.wanted.player_position()) > FROM_YOU * 1.3:
			waiting.erase(id)
			continue
		if _now - case["seen"] > LOOK_AGAIN:
			case["seen"] = _now
			var reactions: Node = world.systems.get("reactions")
			if reactions and reactions.can_process():
				reactions.happened("down" if case["kind"] == "ambulance" else "fire", what.global_position, what)
		if case["called"]:
			if not trips.any(func(trip: Trip) -> bool: return trip.kind == case["kind"]):
				if send(case["kind"], what):
					waiting.erase(id)
			continue
		var waited: float = _now - case["since"]
		if waited > (RUNG_ANYWAY if case["kind"] == "ambulance" else RUNG_ANYWAY * 0.4) and (case["kind"] == "fire" or what.hurt_badly):
			case["called"] = true
		elif case["caller"] == null and waited > NOTICED_AFTER:
			_find_a_caller(case)


## Whoever is nearest and can: they stop, and ring.
func _find_a_caller(case: Dictionary) -> void:
	var where: Vector3 = case["what"].global_position
	var best: Node3D = null
	var least := CALLER_WITHIN
	for person: Node3D in Nearby.around(&"npc", where, CALLER_WITHIN):
		var gap := _flat(person.global_position, where)
		if person.role == &"pedestrian" and person != case["what"] and not person.needed and gap < least and gap > 1.0 and person.visible \
				and (person.state == "walk" or person.state == "busy") and not person.is_crossing() and person.reports.is_empty():
			best = person
			least = gap
	if best == null:
		return
	var rung := func(_who: Node3D) -> void: case["called"] = true
	if best.do({"pose": "phone", "face": case["what"], "seconds": CALL_SECONDS, "then": rung}):
		case["caller"] = best
		var reactions: Node = world.systems.get("reactions")
		if reactions:
			reactions.say(best, "react_ambulance" if case["kind"] == "ambulance" else "react_fire_truck", true)


# --- On the way ----------------------------------------------------------------------------

## Sends one to `target`, in at `door` if that is indoors. False: no street to set out from just now.
func send(kind: String, target: Node3D, door: Variant = null) -> bool:
	var service: Dictionary = SERVICES[kind]
	var def: Dictionary = Content.vehicles.get(service["car"], {})
	var start := _where_from(target.global_position)
	if def.is_empty() or start.is_empty():
		return false
	var car: Node3D = TrafficCar.new()
	car.on_call = true
	var lane: int = start["lane"]
	car.setup(world.traffic, service["car"], def, lane, world.lanes.next_point(lane, start["at"]), start["at"], 10.0)
	car.driver = {"role": &"crew", "look": service["look"], "fighter": false, "locks": false}
	if kind == "police":  # (on this call it drives as an ambulance does, not after you)
		car.police = false
		car.remove_from_group("police")
	world.traffic.add_child(car)
	car.sent_to = target.global_position
	car.set_hurry(true)
	var trip := Trip.new()
	trip.kind = kind
	trip.target = target
	trip.place = target.global_position if door == null else (door as Transform3D).origin
	trip.door = door
	trip.car = car
	trips.append(trip)
	if kind == "ambulance":
		target.hurt_badly = true  # (they lie still for it)
		target.needed = true
	elif kind == "warden":
		target.kept = true
	elif kind == "fire":
		target._wrecked_for = 0.0
	return true


## A street out of your sight with a way to `where`, and not a long one.
func _where_from(where: Vector3) -> Dictionary:
	var lanes: RefCounted = world.lanes
	var camera := get_viewport().get_camera_3d()
	var eye: Vector3 = camera.global_position if camera else world.wanted.player_position()
	var best := {}
	var least := INF
	var near: PackedInt32Array = lanes.streets_near(eye, SETS_OUT.y)
	for attempt in 40 if not near.is_empty() else 0:
		var lane := near[rng.randi() % near.size()]
		var at: Vector3 = lanes.point_at(lane, lanes.lengths[lane] * rng.randf_range(0.2, 0.7))
		var gap := _flat(at, eye)
		if gap < SETS_OUT.x or gap > SETS_OUT.y or world.traffic._occupied(at):
			continue
		if camera and gap < 110.0 and camera.is_position_in_frustum(at) and world.wanted._clear_line(eye, at, false):
			continue
		var way: float = lanes.metres_to(lane, at, where)
		if way < least:
			least = way
			best = {"lane": lane, "at": at}
	return best


# --- There ---------------------------------------------------------------------------------

func _go_on(trip: Trip) -> void:
	if not is_instance_valid(trip.car) or not trip.car.is_inside_tree() or trip.car.is_queued_for_deletion():
		_call_off(trip)
		return
	if trip.stage == "leaving":
		_drive_off(trip)
		return
	if trip.stage == "returning":  # (whatever has become of whoever they came for)
		trip.crew = trip.crew.filter(func(who: Variant) -> bool: return is_instance_valid(who) and who.state in ["busy", "walk"])
		if trip.crew.all(func(who: Node3D) -> bool: return who._arrived) or trip.time > 15.0:
			for who in trip.crew:
				who.queue_free()
			trip.crew.clear()
			if trip.kind == "police" and is_instance_valid(trip.target) and trip.target.has_meta(&"led_away"):
				trip.target.queue_free()
			_leave(trip)
		return
	if trip.kind == "police":
		_on_patrol(trip)
		return
	if not is_instance_valid(trip.target) or (trip.stage in ["driving", "walking"] and not needs_help(trip.target, trip.kind)):
		_back_to_the_car(trip)
		return
	if trip.stage != "driving" and trip.crew.any(func(who: Variant) -> bool: return not is_instance_valid(who) or not (who.state == "busy" or who.state == "walk")):
		_back_to_the_car(trip)  # (one of them is hurt, or has run)
		return
	match trip.stage:
		"driving":
			# (Or as near as whoever stands about in the road lets it.)
			var near: bool = trip.car.is_there() or (trip.time > 6.0 and _flat(trip.car.global_position, trip.target.global_position) < 22.0)
			if near and absf(trip.car.speed) < 0.5:
				trip.car.speed = 0.0
				trip.car.sent_to = trip.car.global_position
				_get_out(trip)
			elif trip.time > TOO_LONG:
				_back_to_the_car(trip)
		"walking":
			var in_range: bool = trip.kind == "warden" and _flat(trip.crew[0].global_position, trip.target.global_position) < DART_WITHIN
			if in_range or trip.crew.all(func(who: Node3D) -> bool: return who._arrived) or trip.time > 25.0:
				_next(trip, "working")
				if trip.kind == "fire":
					for who in trip.crew:
						_water(who, trip.target.global_position)
		"working":
			if trip.kind == "ambulance" and trip.time > TREATING:
				_bring_round_or_carry(trip)
			elif trip.kind == "fire" and trip.time > HOSING:
				_put_out(trip)
			elif trip.kind == "warden" and trip.time > DARTING:
				_dart(trip)
		"lifting":
			if trip.crew.all(func(who: Node3D) -> bool: return who._arrived) or trip.time > 6.0:
				_lift(trip)
		"loading":
			if trip.crew.all(func(who: Node3D) -> bool: return who._arrived) or trip.time > 40.0:
				trip.target.taken_away()
				_back_to_the_car(trip)


## The officers' way of it. After you are wanted they have you to see to, and are officers like
## any other.
func _on_patrol(trip: Trip) -> void:
	if world.wanted.stars > 0 and trip.stage != "driving":
		for who: Variant in trip.crew:
			if is_instance_valid(who) and not who.state in ["down", "thrown"]:
				world.spawn_cop_at(who.global_position)
				who.queue_free()
		trip.crew.clear()
		_leave(trip)
		return
	if trip.stage != "driving" and trip.crew.any(func(who: Variant) -> bool: return not is_instance_valid(who) or not (who.state == "busy" or who.state == "walk")):
		_back_to_the_car(trip)
		return
	match trip.stage:
		"driving":
			var near: bool = trip.car.is_there() or (trip.time > 6.0 and _flat(trip.car.global_position, trip.place) < 22.0)
			if near and absf(trip.car.speed) < 0.5:
				trip.car.speed = 0.0
				trip.car.sent_to = trip.car.global_position
				_get_out(trip)
			elif trip.time > TOO_LONG:
				_back_to_the_car(trip)
		"walking":
			if trip.crew.all(func(who: Node3D) -> bool: return who._arrived) or trip.time > 25.0:
				_next(trip, "working")
		"working":
			var whom := _on_the_spot(trip)
			var gives_up: bool = whom != null and (whom.state == "down" or whom._body.pose == "hands_up")
			if gives_up and trip.time > ASKING:
				_lead_away(trip, whom)
			elif trip.time > LOOKING_ABOUT:
				_back_to_the_car(trip)


## Whoever they came for, where they are still there to be had (null: gone).
func _on_the_spot(trip: Trip) -> Node3D:
	return trip.target if is_instance_valid(trip.target) and _flat(trip.target.global_position, trip.place) < ON_THE_SPOT else null


func _lead_away(trip: Trip, whom: Node3D) -> void:
	whom.set_meta(&"led_away", true)
	whom.remove_from_group("fair_game")
	if whom.state == "down":
		if whom.hurt_badly:  # (that is for an ambulance)
			whom.needed = false
			_back_to_the_car(trip)
			return
		whom.treated()
		whom._back_to_walking()
	whom.health = maxf(whom.health, 60.0)
	_back_to_the_car(trip)
	whom.needed = true
	if not trip.crew.is_empty():
		whom.do({"after": trip.crew[0], "near": 0.9, "pace": 2.2, "seconds": 60.0})


func _next(trip: Trip, stage: String) -> void:
	trip.stage = stage
	trip.time = 0.0


## The back doors: where they get out, and in again.
func _behind(car: Node3D, side: float) -> Vector3:
	var at: Vector3 = car.global_transform * Vector3(0.55 * side, 0.0, car._rear + 0.7)
	return at


func _get_out(trip: Trip) -> void:
	_next(trip, "walking")
	var service: Dictionary = SERVICES[trip.kind]
	var whom := _on_the_spot(trip) if trip.kind == "police" else trip.target
	var down: Vector3 = whom.global_position if whom else trip.place
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var who := Strangers.make(world, self, rng, _behind(trip.car, side), &"crew", service["look"])
		who.needed = true
		trip.crew.append(who)
		var spot: Vector3
		if trip.kind == "ambulance":
			# (One at each side of the chest: they lie along their own Z.)
			spot = trip.target.global_transform * Vector3(0.72 * side, 0.0, 0.35)
		else:
			var off := (who.global_position - down) * Vector3(1, 0, 1)
			if trip.kind == "police":
				who.add_to_group("police")  # (what you do before their eyes they have seen)
				spot = down + off.normalized().rotated(Vector3.UP, 0.7 * side) * 1.4
			else:
				spot = down + off.normalized().rotated(Vector3.UP, 0.3 * side) * (HOSE_FROM if trip.kind == "fire" else DART_FROM)
		var way := _way_round(trip.car, who.global_position, spot, side)
		if _indoors(trip, down):
			way = _way_round(trip.car, who.global_position, trip.door.origin, side) + [spot]
		who.do({"way": way, "pace": CREW_PACE, "face": down, "carry": service["carry"] if i == 0 else "",
				"prop": "hose" if trip.kind == "fire" else "", "pose": "kneel" if trip.kind == "ambulance" else "stand", "seconds": 600.0})
	if trip.kind == "ambulance":
		var reactions: Node = world.systems.get("reactions")
		if reactions:
			reactions.say(trip.crew[0], "medic_here", true)


func _indoors(trip: Trip, at: Vector3) -> bool:
	return trip.door != null and ((trip.door as Transform3D).affine_inverse() * at).z > 0.5


## Past the side of the car and not through it, when that is where they have to go.
func _way_round(car: Node3D, from: Vector3, to: Vector3, side: float) -> Array:
	var there: Vector3 = car.global_transform.affine_inverse() * to
	if there.z > car._rear:
		return [to]
	var by := signf(there.x) if absf(there.x) > 0.3 else side
	var corner: Vector3 = car.global_transform * Vector3(by * 1.9, 0.0, car._rear + 0.6)
	return [corner, to] if _flat(corner, from) > 0.3 else [to]


## Knocked out, they get up again; worse, and they go to hospital.
func _bring_round_or_carry(trip: Trip) -> void:
	var hurt := trip.target
	if hurt.health > -25.0 and rng.randf() < 0.5:
		hurt.needed = false
		hurt.treated()
		var reactions: Node = world.systems.get("reactions")
		if reactions:
			reactions.say(hurt, "medic_thanks", true)
		_back_to_the_car(trip)
		return
	_go_to_its_ends(trip)


## Asleep at once, and gone from where it was a danger; one that got away is let be.
func _dart(trip: Trip) -> void:
	if _flat(trip.crew[0].global_position, trip.target.global_position) > DART_WITHIN * 1.5:
		_back_to_the_car(trip)
		return
	Audio.play_at("sounds/swing.wav", trip.crew[0].global_position + Vector3.UP * 1.3, 0.0, 1.5)
	trip.target.put_to_sleep()
	_go_to_its_ends(trip)


## One to the head, one to the feet.
func _go_to_its_ends(trip: Trip) -> void:
	var hurt := trip.target
	_next(trip, "lifting")
	for i in 2:
		var end := 1.3 if i == 0 else -1.3
		var side := -0.72 if i == 0 else 0.72
		trip.crew[i].do({"way": [hurt.global_transform * Vector3(side, 0.0, end), hurt.global_transform * Vector3(0.0, 0.0, end)], "face": hurt, "pose": "crouch", "seconds": 600.0})


## Up, and to the back of the car: as far as the one goes, so does the other.
func _lift(trip: Trip) -> void:
	_next(trip, "loading")
	trip.stretcher = MeshInstance3D.new()
	trip.stretcher.mesh = _stretcher()
	add_child(trip.stretcher)
	trip.stretcher.global_transform = trip.target.global_transform
	var goal := _behind(trip.car, 0.0)
	var ahead := trip.crew[0]
	if _flat(trip.crew[1].global_position, goal) < _flat(ahead.global_position, goal):
		ahead = trip.crew[1]
	var way := goal - ahead.global_position
	for who in trip.crew:
		who.do({"way": [who.global_position + way], "pace": CARRY_PACE, "face": who.global_position + way * 2.0, "seconds": 600.0})
		who._body.carrying = true


## The stretcher hangs between the two of them, and whoever is on it goes with it.
func _carry(trip: Trip, delta: float) -> void:
	if not is_instance_valid(trip.target) or trip.crew.size() < 2 or not trip.crew.all(func(who: Variant) -> bool: return is_instance_valid(who)):
		return
	var middle := (trip.crew[0].global_position + trip.crew[1].global_position) * 0.5
	trip.up = move_toward(trip.up, 0.72, 0.9 * delta)
	trip.stretcher.global_position = middle + Vector3.UP * trip.up
	trip.target.global_position = middle + Vector3.UP * (trip.up + 0.02)


func _put_out(trip: Trip) -> void:
	var vehicle := trip.target
	vehicle.damage.douse()
	if not vehicle.wrecked:
		vehicle.health = maxf(vehicle.health, 20.0)  # (out, and not to catch again by itself)
	_back_to_the_car(trip)


func _water(who: Node3D, at: Vector3) -> void:
	var jet := CPUParticles3D.new()
	jet.name = "Water"
	jet.amount = 90 if Materials.high_quality else 50
	jet.lifetime = 0.55
	jet.direction = Vector3(0.0, 0.12, -1.0)
	jet.spread = 5.0
	jet.initial_velocity_min = 8.0
	jet.initial_velocity_max = 9.5
	jet.gravity = Vector3(0.0, -9.8, 0.0)
	var drop := SphereMesh.new()
	drop.radius = 0.045
	drop.height = 0.14
	drop.radial_segments = 6
	drop.rings = 2
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(0.86, 0.94, 1.0, 0.5)
	drop.material = look
	jet.mesh = drop
	jet.position = Vector3(0.0, 1.15, -0.75)
	who.add_child(jet)
	Audio.play_at("sounds/splash.wav", at, -8.0, 0.7)


# --- And away ------------------------------------------------------------------------------

func _back_to_the_car(trip: Trip) -> void:
	_let_go(trip)
	if trip.stage == "driving" or trip.crew.is_empty():
		_leave(trip)
		return
	_next(trip, "returning")
	for i in range(trip.crew.size() - 1, -1, -1):
		var who: Variant = trip.crew[i]
		if not is_instance_valid(who):
			trip.crew.remove_at(i)
			continue
		if who.has_node("Water"):
			who.get_node("Water").queue_free()
		who._body.carrying = false
		var side := -1.0 if i == 0 else 1.0
		var out: Array = [trip.door.origin] if _indoors(trip, who.global_position) else []
		if not who.do({"way": out + [_behind(trip.car, side)], "pace": 2.2, "face": trip.car, "seconds": 600.0}):
			who.needed = false  # (down, or running: they look after themselves)
			trip.crew.remove_at(i)
	if trip.crew.is_empty():
		_leave(trip)


func _let_go(trip: Trip) -> void:
	if trip.stretcher:
		trip.stretcher.queue_free()
		trip.stretcher = null
	if is_instance_valid(trip.target) and trip.kind == "ambulance":
		trip.target.needed = false
		var ground: float = trip.target._footing(trip.target.global_position) if trip.target.visible else NAN
		if not is_nan(ground):
			trip.target.global_position.y = ground
	elif is_instance_valid(trip.target) and trip.kind == "warden":
		trip.target.kept = false
		trip.target.lie_down()


func _leave(trip: Trip) -> void:
	_next(trip, "leaving")
	var hospital: Dictionary = world.landmark("hospital")
	trip.car.set_hurry(false)
	trip.car.sent_to = hospital["pos"] if trip.kind == "ambulance" and not hospital.is_empty() else Vector3.INF


## Off, and off the road once nobody can see it.
func _drive_off(trip: Trip) -> void:
	if trip.car.is_there():
		trip.car.sent_to = Vector3.INF
	var camera := get_viewport().get_camera_3d()
	var gap := camera.global_position.distance_to(trip.car.global_position) if camera else INF
	if gap > GONE_AT and (gap > 120.0 or not camera.is_position_in_frustum(trip.car.global_position)):
		world.traffic.retire(trip.car)
		trips.erase(trip)


## The car is gone (somebody took it): whoever came in it is on foot from here.
func _call_off(trip: Trip) -> void:
	_let_go(trip)
	for who: Variant in trip.crew:
		if is_instance_valid(who):
			who.needed = false
			if who.state == "busy":
				who._back_to_walking()
	trips.erase(trip)


static func _stretcher() -> Mesh:
	if _stretcher_mesh == null:
		var batch := MeshBatcher.new()
		batch.put(StreetKit.unit("box"), StreetKit.sized(Vector3(0.52, 0.05, 1.9), Vector3(0, 0.0, 0)), Color("e58a3a"), "cloth")
		batch.put(StreetKit.unit("box"), StreetKit.sized(Vector3(0.40, 0.06, 0.34), Vector3(0, 0.03, 0.74)), Color("f4f4f0"), "cloth")
		for side: float in [-1.0, 1.0]:
			batch.put(CityShapes.tube(PackedVector3Array([Vector3(0.28 * side, 0, -1.25), Vector3(0.28 * side, 0, 1.25)]), PackedFloat32Array([0.018]), 5), Transform3D.IDENTITY, Color("c9ccd1"), "plastic")
		_stretcher_mesh = batch.build().mesh
	return _stretcher_mesh


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
