extends AnimatableBody3D
## One car in traffic, in the streets or between towns. It drives one lane at a time
## (core/lanes.gd), asks its traffic which lane comes next when that one ends, eases its
## speed toward a target (slower in turns, zero when something is in the way) and can be
## taken over. What the lane under its wheels is decides the rest: it stops for a red
## light where the lane ends at a corner of the streets, and on a road between towns it
## keeps to the road's surface as that climbs and dips.

const Humanoid := preload("res://core/humanoid.gd")
const VehicleLights := preload("res://core/vehicle_lights.gd")
const VehicleStrike := preload("res://core/vehicle_strike.gd")
const VehicleSecurity := preload("res://core/vehicle_security.gd")
const Injury := preload("res://core/injury.gd")
const Lanes := preload("res://core/lanes.gd")
const DriverMind := preload("res://core/driver_mind.gd")
const VehicleContact := preload("res://core/vehicle_contact.gd")
const VehicleWear := preload("res://core/vehicle_wear.gd")
const VehicleGears := preload("res://core/vehicle_gears.gd")
const LightBar := preload("res://core/light_bar.gd")
const Pursuit := preload("res://core/pursuit.gd")
const Screen := preload("res://core/screen.gd")
const Onward := preload("res://core/onward.gd")
const Trunks := preload("res://core/trunks.gd")
const CarCrew := preload("res://core/car_crew.gd")
const CarWindow := preload("res://core/car_window.gd")
const Plates := preload("res://core/plates.gd")

## Everyone who drives the lanes by themselves, whichever traffic they belong to: who a
## car asks about when it looks ahead. (Each traffic counts its own cars in its own group.)
const ON_WHEELS := &"on_wheels"

var traffic: Node
var vehicle_id := ""
var def: Dictionary = {}
var cruise := 9.0
var speed := 0.0
## Some drivers ignore red lights (region "traffic_light_compliance").
var runs_reds := false

var lanes: RefCounted
## The lane it has planned as far as: the one it is on, or one further on (the lane
## after the next junction, and coming in through a gate the one after that), and the
## first of that lane's points not planned yet.
var _lane := -1
var _index := 0
## The points planned ahead, and for each whether it is part of a turn and which lane it
## is on (a turn's points: the lane it turns onto).
var _waypoints: Array[Vector3] = []
var _turning: Array[bool] = []
var _lane_of: Array[int] = []
## The bends among them: x, z, and how wide each is (its radius, m). Found again with new points.
var _bends := PackedVector3Array()
var _bends_known := false
## The lane under its wheels: the lane of the point it is driving to.
var _under := -1
var _on_road := false
## Seconds it still drives on whoever is in the way (of two that wait for each other, one
## has to go first).
var _impatient := 0.0
## What its driver sees and has a mind to (core/driver_mind.gd).
var mind: RefCounted
## How far it is to the right of its lane now (m): round something standing there, or
## over at the kerb for a siren.
var _aside := 0.0
var _out := Vector3.ZERO
var _astray := false  # on its way back to the lanes from beside the road
var _way := 0.0  # which way its lane runs under it, eased round corners
var _model: Node3D
var _gears: RefCounted
var _blocked_by_player := 0.0
var _complain_cooldown := 0.0
var _stunned := 0.0
var _engine: AudioStreamPlayer3D
## Of its definition, what it asks for in every step.
var _flat_out := 20.0
var _pitch := 1.0
var _on_two := false
var lights: Node3D
var paint := ""  # (by where it set out from, as its driver is)
## What is on its number plates: it keeps them whoever drives it next.
var plate := "":
	set(value):
		plate = value
		if _model:
			_model.plate = value

## Patrol cars: drive with traffic; while the player is wanted they chase by the shortest
## way along the lanes, out of town if that is where it leads (lights flashing, siren on,
## through red lights), and turn round in the road when that is shorter. Close to the
## player, or where the lanes lead no nearer, they stop and two officers get out. A chase
## over, one that is out on the roads drives home.
var police := false
## Who drives it: their role and what is theirs alone (see core/person.gd `setup`). Every
## car on wheels has one; nobody is made of them until they get out (see `interact`).
var driver := {}
## Their clothes and skin when nothing else says (the rider of a scooter has always had
## one of these shirts).
const DRIVER_SHIRTS := ["red", "navy", "white", "green"]
const DRIVER_SKINS := ["skin", "skin_tan", "skin_dark"]
## Whoever rides on it in the open (a scooter's driver), and whoever rides along in it.
var rider: Humanoid
var crew: CarCrew
## Sent after you by people who want you, not by the police (core/hunters.gd): who that is,
## and whether they still know where you are.
var hunt: RefCounted
## You have stopped, or are on foot, this near (m): out they get.
const HUNTERS_OUT := 20.0
## Its doors are locked: a driver who locked them when you went for theirs, for good.
## Standing still (at a light, in a queue), there is the window.
var locked := false
const STANDING := 0.5  # m/s: as good as standing still
## The window broken to get at a driver locked in (see core/vehicle_security.gd), and
## this try's seconds for it (0: the door opens).
var _glass: Node3D
var _break_in := 0.0
## How long it takes to get in: opening a door (as any car's; a scooter has none), and
## pulling out whoever is in the seat.
const DOOR_SECONDS: float = preload("res://core/vehicle.gd").DOOR_SECONDS
const PULL_SECONDS := 1.0
var state := "walk"  # "walk" (patrol) or "chase"; read by the wanted level like an officer
var _wanted: Node
var _deploy_cool := 0.0
var _parked := 0.0
var _siren: AudioStreamPlayer3D
## Sent somewhere by whoever runs it (an ambulance, a fire truck, a taxi you are in), by the
## shortest way along the lanes; there, it stands still until it is sent on. INF: it drives
## about as any car does. One that is out on a call is no part of the traffic's numbers,
## and in a hurry it drives as a patrol car on a chase, siren and all.
var sent_to := Vector3.INF
var on_call := false
var hurry := false
var _bar: Node3D
## Sent for a chase, or to patrol out of town, and taken back after it (core/response.gd):
## not one of the city's own.
var sent := false
## How it drives while it has you in front of it.
var _pursuit: RefCounted
var _ran_reds_before := false
## What to do with someone who goes for its door, when it is a taxi that stopped for them.
var takes_aboard := Callable()
## A way of its own, round and round, instead of whatever lane comes next (core/buses.gd):
## its lanes, the points that turn into each of them, and which it is planning on.
var rounds := PackedInt32Array()
var round_turns: Array[PackedVector3Array] = []
var round_at := 0
## Where it was put on the streets: where it drives back to from out of town.
var _home := Vector3.ZERO
## Seconds until it next looks at the way to where it is heading, and how often it does.
var _rethink := 0.0
const RETHINK_EVERY := 0.25
## The lanes lead no nearer to where it is heading than where it is: less than ARRIVED
## metres of the way are left. (More than it drives between two looks.)
var _there := false
const ARRIVED := 8.0
## The way is shorter back the way it came: it turns round as soon as it can.
var _turn_due := false
## The car standing in its place, once it has left the traffic.
var became: Node3D
## What it is driving for just now (core/errand.gd): null, it goes about as any other.
var errand: RefCounted
## The body it had as a parked car (core/vehicle.gd `give_body`), set before `setup`: {} it gets one.
var given := {}
## Standing with its engine and its lamps off.
var _off_now := false
## On a chase with nobody seeing you: once it has come to where you were last seen it
## looks round there, taking any lane, until that has led it SEARCH_FAR away and it comes
## back. (Heading for the spot all the time, it would turn round on it.)
var _searching := false
const SEARCH_FAR := 110.0
const CHASE_CRUISE := 15.0
## Looking for you where they lost you they drive slowly, with the siren off.
const SEARCH_CRUISE := 8.0
## How fast a car takes a turn (m/s), and a patrol car on a chase; and how hard any car
## brakes (m/s²).
const TURN_SPEED := 4.5
const CHASE_TURN_SPEED := 6.0
## How hard a bend of an open road may push whoever is in the car aside, in a car, in a lorry
## (heavier than so many kg) and in a chase, and how early they slow down for it (m/s²).
const BEND_PUSH := 4.0
const LORRY_PUSH := 3.0
const LORRY := 5000.0
const CHASE_PUSH := 8.0
const EASES_OFF := 3.0
const WIDE := 100.0  # a bend wider than this is none (m)
const BRAKING := 10.0
## How many of a lane's points are planned at a time.
const AHEAD := 6
const DEPLOY_RANGE := 18.0
const DEPLOY_EVERY := 20.0
## Officers get out of a car only while there are fewer on foot than the wanted level
## calls for and this many more (two cars' worth: a car that stays by you would
## otherwise let two more out every DEPLOY_EVERY seconds for as long as it stood).
const OFFICERS_OVER := 4
## How well the one beside the driver shoots (0 to 1).
const OFFICERS_AIM := 0.2
## Officers fire out of a car at as many stars as they do on their feet (core/person.gd).
const FIRES_FROM_STARS := 3
## A car that is heading somewhere asks which lane comes next when it is this near the
## end of the one it is on (m), not a lane ahead as traffic does: where it is heading
## may have moved by then. (Further than a turn is slowed down for.)
const ASK_WITHIN := 12.0
const STOP_BEHIND := 12.0
## Stopped for you this step (parked, or held where the lanes lead no nearer): the next
## patrol car to come up stops behind it.
var _stopped := false
var _reach := AABB()
var _reach_radius := 0.0
var _rear := 0.0  # how far behind its middle its back end is (out at the door, round that)
var _front := 0.0
var _half_wide := 0.0
## Its bodywork as another vehicle meets it (core/vehicle_contact.gd), and its weight (kg).
var hull := AABB()
var mass := 1300.0
## Knocked aside, but not off its way: how it slides (m/s), until the tyres have it again.
var _slide := Vector3.ZERO
var _spin := 0.0
const TYRES_HOLD := 9.0      # m/s²
## Hit harder than this (as the speed of a crash into a wall, m/s) nobody keeps driving:
## the car is off its lane, a loose car like any other with its driver dazed at the wheel.
const COMES_OFF := 4.0
## Someone with a quarrel stops this close behind your car (m).
const UP_CLOSE := 3.0
## What is broken on it (null while nothing is), and the harm shots have done it so far.
var wear: RefCounted
var _harm := 0.0
var _harm_by: Variant = null  # (whoever meant it: core/vehicle.gd, hurt_by)
const GIVES_UP := 45.0
## Its driver is drawn while the camera is this near (m), and put away further off.
const DRIVER_SEEN := 45.0
const DRIVER_GONE := 60.0
var _look_at_driver := 0.0
## Times the player was close enough that it had to work out whether it ran into them.
var people_examined := 0
## Seconds it has not driven yet, whether it lets them add up until the next picture (and is
## not woken for the steps between), and the step of the game that the last one showed.
var _owed := 0.0
var _waits := false
var _shown_at := 0
## This near you (m) it drives in every step: you may run into it.
const CLOSE := 22.0
const MEET := 60.0  # m/s
const FAR_FOR := 0.3  # s
## One that is not looks only so often (s) whether it can go on, once it stands; otherwise it
## drives at least so much at a time (s), every second picture or so, and less often still
## behind the camera. In the pictures between, one that is seen rolls on as it was going.
const LOOKS_UP := 0.15
const TOGETHER := 0.06
const UNSEEN := 0.1
var _rolling := Vector3.ZERO  # m/s, over what it drove last
var _rolled := Vector3.ZERO  # how far it is on from where it drove to
var _far_for := 0.0  # s it cannot be CLOSE before
## How far from where it is it is seen just now (m, in the world: core/onward.gd).
var moved_on := Vector3.ZERO


## Call before adding the car to the tree. lane: the lane it starts on. index: the point
## of that lane to drive toward first. pos: where on the lane it starts.
func setup(p_traffic: Node, p_vehicle_id: String, p_def: Dictionary, lane: int, index: int, pos: Vector3, p_cruise: float) -> void:
	traffic = p_traffic
	lanes = traffic.lanes
	vehicle_id = p_vehicle_id
	def = p_def
	cruise = p_cruise
	speed = cruise * 0.6
	_lane = lane
	_index = index
	_now_on(lane)
	add_to_group(ON_WHEELS)
	add_to_group(traffic.CARS)
	add_to_group("interactable")
	collision_layer = 4
	collision_mask = 0
	# We place the car ourselves every frame; don't let physics sync overwrite it.
	sync_to_physics = false
	paint = given["paint"] if given.has("paint") else Content.paint_for(def, str(pos))
	var model: Node3D = given["model"] if given.has("model") else Content.build_model(def.get("model", {}), paint)
	add_child(model)
	_model = model
	plate = plate if plate != "" else Plates.next()
	mass = float(def.get("mass", mass))
	_flat_out = float(def.get("max_speed", _flat_out))
	_pitch = float(def.get("engine_pitch", _pitch))
	_on_two = def.has("two_wheels")
	if given.has("lights"):
		lights = given["lights"]
	else:
		lights = VehicleLights.new()
		lights.setup(model)
		lights.lit = true
		model.add_child(lights)
	_off_now = not lights.lit
	given = {}
	var bounds: AABB = model.get_meta("aabb")
	_reach = VehicleStrike.reach(bounds)
	_reach_radius = VehicleStrike.radius(_reach)
	hull = bounds
	_rear = bounds.end.z
	_front = -bounds.position.z
	_half_wide = bounds.size.x * 0.5
	var shape := BoxShape3D.new()
	shape.size = bounds.size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = bounds.get_center()
	add_child(collider)
	# (Whoever drives a closed car is chosen by where it set out from, not by the dice: a
	# car more or less must not change what anything else in the game draws.
	# One in four hits back, as anyone on foot; one in five of the rest locks the doors
	# when you go for theirs.)
	var chosen := hash(str(pos) + p_vehicle_id)
	driver = {"role": &"officer" if def.get("police", false) else &"pedestrian",
			"look": {"shirt": DRIVER_SHIRTS[chosen % DRIVER_SHIRTS.size()], "skin": DRIVER_SKINS[(chosen / 4) % DRIVER_SKINS.size()]},
			"fighter": (chosen / 12) % 4 == 0, "locks": (chosen / 48) % 5 == 0}
	if driver["role"] == &"officer":
		driver["look"] = {}  # (in uniform, and the rest as any officer sent for a chase)
	if def.get("rider_visible", false):
		rider = Humanoid.new()
		driver["look"] = {"shirt": DRIVER_SHIRTS[randi() % 4], "pants": "denim", "skin": "skin_tan"}
		rider.configure(driver["look"]["shirt"], "denim", "skin_tan")
		rider.ride(def)
		rider.position = Content.vec3(def.get("seat", [0, 0, 0]))
		model.add_child(rider)
	if def.has("engine_sound"):
		_engine = Audio.loop_player(String(def["engine_sound"]), -10.0, AUDIBLE)
		add_child(_engine)
		_gears = VehicleGears.new()
		_gears.setup(def)
	position = pos
	mind = DriverMind.new(self)
	crew = CarCrew.new(self)
	_look_at_driver = fposmod(pos.x + pos.z, 0.5)
	look_at_direction(lanes.lines[lane][index] - pos)
	_plan_lane()
	if def.get("police", false):
		_make_patrol()


func _make_patrol() -> void:
	police = true
	_home = position
	_make_siren()
	_pursuit = Pursuit.new()
	_pursuit.car = self
	_rethink = fposmod(_home.x + _home.z, RETHINK_EVERY)  # (not every patrol car in the same step)
	_ran_reds_before = runs_reds
	add_to_group("police")
	_wanted = get_tree().get_first_node_in_group("wanted") if is_inside_tree() else null


## Engine and lamps off, for one that is parked with somebody still in it, and on again.
func switch_off(off: bool) -> void:
	if off != _off_now:
		_off_now = off
		lights.lit = not off
		_listen_in = 0.0


## What there is to see of it, for the car that stands there from now on (core/parked.gd): the same
## body with all that has happened to it, and nobody in it. This one is out of the world by then.
func give_body() -> Dictionary:
	crew.leave()
	if not _model.seats.is_empty():
		_model.sit(0, null, lanes._side)
	lights.reversing = false
	lights.hazards = false
	lights.signal_dir = 0
	lights.braking = false
	_model.transform = Transform3D.IDENTITY
	var out := {"model": _model, "lights": lights, "paint": paint, "plate": plate}
	if wear:
		out["wear"] = wear
	remove_from_group(ON_WHEELS)
	remove_from_group(traffic.CARS)
	remove_from_group("interactable")
	get_parent().remove_child(self)
	remove_child(_model)
	queue_free()
	return out


## Its siren and its light bar.
func _make_siren() -> void:
	if def.has("siren_sound"):
		_siren = Audio.loop_player(String(def["siren_sound"]), -4.0, 90.0)
		add_child(_siren)
	_bar = LightBar.new()
	_bar.setup(def)
	add_child(_bar)


## In a hurry from now on, or not any more.
func set_hurry(now: bool) -> void:
	hurry = now
	runs_reds = now
	if _bar == null:
		_make_siren()
	if _siren:
		_siren.playing = now
	_bar.on = now


## Where it was sent, or as near as the lanes go to it?
func is_there() -> bool:
	return sent_to != Vector3.INF and _there


func _ready() -> void:
	process_priority = -1  # (its patch of shade and the like are put where it is by then)
	GameState.crime.connect(_on_crime)


func look_at_direction(dir: Vector3) -> void:
	if dir.length() > 0.01:
		rotation.y = atan2(-dir.x, -dir.z)


func display_name() -> String:
	return Content.display_name(def)


func can_interact(_player: Node) -> bool:
	return not locked or absf(speed) < STANDING


## Going for the car: at its door (see player.gd `get_in`), or into the back of a taxi that
## stopped for you.
func interact(player: Node) -> void:
	if takes_aboard.is_valid():
		takes_aboard.call()
	else:
		player.get_in(self)


## Put down further along the way, by the point of a lane nearest `near`.
func put_on_lane(lane: int, near: Vector3) -> void:
	global_position = lanes.point_at(lane, lanes.along(lane, near))
	_aside = 0.0
	_out = Vector3.ZERO
	_rolled = Vector3.ZERO
	speed = 0.0
	_waypoints.clear()
	_turning.clear()
	_lane_of.clear()
	_lane = lane
	_index = mini(lanes.next_point(lane, global_position), lanes.lines[lane].size() - 1)
	look_at_direction(lanes.lines[lane][_index] - global_position)
	_plan_lane()
	_now_on(lane)


## Where you stand to get in, facing the car: beside its driver's door (on the side away
## from the kerb they drive by; any side of a scooter).
func door() -> Transform3D:
	var side: float = get_tree().get_first_node_in_group("world_root")._driving_side()
	var to_car := global_transform.basis.x * side
	return Transform3D(Basis(Vector3.UP, atan2(-to_car.x, -to_car.z)), global_transform * Vector3(-side * maxf(1.9, _half_wide + 0.9), 0.0, _model.seats[0][2] if not _model.seats.is_empty() else 0.0))


## You go for the door, and whoever is in the seat sees you: it is a carjack from here
## on (each time you try). A driver who locks up locks the doors, shouts, and drives on;
## you cannot get in. Otherwise the car stops. An officer, or a driver who hits back, gets out to deal with you (the
## officer first, who sees it), and leaves the car standing there: a car like any
## other, to get into once you can. Anyone else is pulled out (`got_in`). False: not
## this way in.
func door_tried(player: Node) -> bool:
	var world := get_tree().get_first_node_in_group("world_root")
	_break_in = 0.0
	if driver.get("out", false):
		GameState.report_crime("car_theft", global_position, player)
		return true
	if locked:
		# Locked in, and standing still: the window, then they are pulled out as anyone.
		GameState.report_crime("carjack_cop" if police else "carjack", global_position, player)
		if _glass == null:
			_glass = VehicleSecurity.new()
			_glass.setup(self, def, "")
			add_child(_glass)
		_glass.smash()
		locked = false  # (the lock reached through the window: a door like any other now)
		_break_in = _glass.break_in_seconds()
		speed = 0.0
		_stunned = maxf(_stunned, DOOR_SECONDS + PULL_SECONDS + _break_in + 0.5)
		return true
	var gets_out: bool = driver["role"] == &"officer" or driver["fighter"]
	var locks: bool = driver["locks"] and not gets_out and not (_glass and _glass.window_broken)  # (no locking a broken window)
	if driver["role"] == &"officer":
		world.put_out(driver, global_transform, player, _rear, _half_wide)
	GameState.say(Content.t("driver"), Content.t("locked_up" if locks else "carjacked"))
	GameState.report_crime("carjack_cop" if police else "carjack", global_position, player)
	if locks:
		locked = true
		Audio.play_at("sounds/thud.wav", global_position)
		return false
	speed = 0.0
	_stunned = maxf(_stunned, DOOR_SECONDS + PULL_SECONDS + 0.5)
	if gets_out:
		if driver["role"] != &"officer":
			world.put_out(driver, global_transform, player, _rear, _half_wide)
		_leave_standing(world)
		return false
	return true


func entry_seconds() -> float:
	return (0.0 if def.get("rider_visible", false) else DOOR_SECONDS) + PULL_SECONDS + _break_in


## In: whoever was in the seat is pulled out onto the road at their door, and the car
## becomes a normal drivable vehicle. (Anyone pulled out is out of their car before
## they could tell anyone what happened: what they saw was reported already.)
func got_in(player: Node) -> void:
	var world := get_tree().get_first_node_in_group("world_root")
	if not driver.get("out", false):
		world.put_out(driver, global_transform, player, _rear, _half_wide)
	var taken := _leave_standing(world)
	if taken:
		player.enter_vehicle(taken)


## Nobody at the wheel: no longer traffic, a car standing where it is. Whoever rode along
## gets out too.
func _leave_standing(world: Node) -> Node3D:
	var spot := global_transform
	var others := crew.leave()
	# Leave the world before the replacement appears: for one physics step the two would
	# overlap, and the drivable car could be pushed down through the road.
	remove_from_group(ON_WHEELS)
	remove_from_group(traffic.CARS)
	remove_from_group("interactable")
	get_parent().remove_child(self)
	queue_free()
	var taken: Node3D = world.spawn_taken_vehicle(vehicle_id, spot.origin, spot.basis.get_euler().y, paint, plate)
	became = taken
	if errand:
		errand.became = taken
	if taken and wear:
		taken.state_from_dict(wear.to_dict())
	if taken and _harm > 0.0:
		taken.take_damage(_harm, _harm_by if is_instance_valid(_harm_by) else null)
	if taken and _glass and _glass.window_broken:
		taken.security.set_window(true)  # (the window you broke to get at them)
	for at: int in others:
		CarCrew.put_out(world, others[at], at, spot, world.player, _rear, _half_wide)
	return taken


# --- Knocks, dents and shots --------------------------------------------------------------

## How it moves along the ground, and how it turns (see core/vehicle_contact.gd).
func moving() -> Vector3:
	var forward := -get_global_basis().z
	return Vector3(forward.x, 0.0, forward.z) * speed + _slide


func spinning() -> float:
	return _spin


func nudge(offset: Vector3) -> void:
	global_position += offset


## A blow: along its way it goes faster or slower for it, and the rest is a slide.
func shove(change: Vector3, turn: float, _by: Node3D = null) -> void:
	var forward := -global_basis.z
	var along := change.dot(forward)
	var kept := maxf(0.0, speed + along)
	_slide += change - forward * (kept - speed)
	_slide.y = 0.0
	speed = kept
	_spin += turn


## Another vehicle ran into it, as hard as a wall at `hard` m/s. A nudge gets an answer and
## maybe a temper; harder than COMES_OFF the car is out of the traffic.
func knocked(hard: float, where: Vector3, way: Vector3, by: Node3D) -> void:
	if hard >= COMES_OFF:
		_come_off(by).knocked(hard, where, way, by)
		return
	_broken().blow(where, way, hard)
	if hard < 0.8:
		return
	Audio.play_at("sounds/crash.wav", global_position, -12.0 + hard, randf_range(0.95, 1.1))
	if by.get("driver") is Node and _complain_cooldown == 0.0:
		_complain_cooldown = 5.0
		honk()
		GameState.say(Content.t("driver"), Content.t("driver_rage" if _hits_back() else "driver_watch"))
		if _hits_back():
			mind.anger()
		else:
			_stunned = maxf(_stunned, 2.5)
			speed = 0.0
			if traffic.has_signal(&"dented"):
				traffic.emit_signal(&"dented", self)


## Whoever drives it gets out (somebody else makes a person of them: core/random_events.gd), or
## is back at the wheel. Meanwhile its seat is empty: anyone may get in.
func let_out(out := true) -> void:
	driver["out"] = out
	locked = locked and not out
	if rider:
		rider.visible = not out
	elif out and not _model.seats.is_empty():
		_model.sit(0, null, lanes._side)


func _hits_back() -> bool:
	return bool(driver.get("fighter", false)) and driver["role"] != &"officer"


func _broken() -> RefCounted:
	if wear == null:
		wear = VehicleWear.new()
		wear.setup(self, _model)
	return wear


## Out of the traffic by force: a loose car from here on, going as this one went, with its
## driver dazed at the wheel (they get out once it stands), or off a scooter altogether.
func _come_off(by: Node3D) -> Node3D:
	if became:
		return became
	var world := get_tree().get_first_node_in_group("world_root")
	var going := moving()
	var turning := _spin
	var player := get_tree().get_first_node_in_group("player") as Node3D
	# (Only you are ever to blame, at the wheel or with a gun: nobody goes for a car.)
	if by == null or (by != player and (by.is_in_group(ON_WHEELS) or by.get("driver") != player)):
		driver["fighter"] = false
	var stay: bool = not def.get("rider_visible", false)
	var others := crew.leave(stay)
	var car := _leave_standing(world)
	car.left_behind = true
	if driver.get("out", false):
		car.thrown_in(going, turning)
		return car
	if not stay:
		car.fallen = not car.two_wheels.is_empty()
		var thrown: Node3D = world.put_out(driver, car.global_transform, player)
		if driver.get("down", false):
			thrown.health = 1.0
		if thrown.has_method("off_the_saddle"):
			thrown.off_the_saddle(def, car.saddle(), going)
		if driver.get("down", false):
			thrown.take_hit(1000.0, null)  # (off it at a standstill, and down all the same)
	else:
		for at: int in ([] if driver.get("down", false) else [0]) + others.keys():
			_model.hand_over(at, car._model)
		car.seat_dazed(driver, others)
	car.thrown_in(going, turning)
	return car


## See core/vehicle.gd: the same, on a car somebody drives. A burst tyre or a holed tank is
## the end of the drive.
func burst_tyre(wheel: int) -> void:
	_come_off(null).burst_tyre(wheel)


func hole_tank() -> void:
	_come_off(null).hole_tank()


func break_glass() -> void:
	if _broken().break_glass():
		_frighten(global_position)


func struck_by_shot(part: StringName, harm: float, from: Node3D, point: Vector3) -> void:
	if part == &"tyre" or part == &"tank":
		_come_off(from).struck_by_shot(part, harm, from, point)
		return
	if part == &"glass":
		break_glass()
	take_hit(harm * (0.3 if part == &"body" else 0.1), from)


func take_hit(harm: float, from: Node3D) -> void:
	_harm += harm * 0.6 / float(def.get("toughness", 1.0))
	_harm_by = from
	if _harm > GIVES_UP:
		_come_off(from)
	else:
		_frighten(global_position)


## An explosion near by.
func take_damage(amount: float, by: Node3D = null) -> void:
	_harm += amount
	_harm_by = by
	_come_off(null)


func _on_crime(kind: String, where: Vector3, _by: Node) -> void:
	if (kind == "gunfire" or kind == "shooting") and is_inside_tree() and is_in_group(ON_WHEELS):
		_frighten(where)


## Shots: they drive for it, or, boxed in with the shots right in front, run for it.
func _frighten(where: Vector3) -> void:
	if on_call:
		return  # (they have seen worse)
	if mind.scare(where) and not def.get("rider_visible", false):
		var world := get_tree().get_first_node_in_group("world_root")
		driver["fighter"] = false
		var player := get_tree().get_first_node_in_group("player") as Node3D
		var who := driver
		var rear := _rear
		var car := _leave_standing(world)
		car.left_behind = true
		world.put_out(who, car.global_transform, player, rear, car.hull.size.x * 0.5)


# --- Who sits in it -----------------------------------------------------------------------

## The seats with someone in them who can be hit through the glass.
func seats_taken() -> Array:
	return [0] + crew.seats()


## Where the one who drives has their chest.
func driver_spot() -> Vector3:
	return _model.global_transform * CarWindow.seen_of(self, 0, lanes._side)


## Hit where they sit. The driver hurt drives for it; when it was the last they could take,
## there is nobody at the wheel. True: they are out of it.
func occupant_hit(at: int, _part: StringName, harm: float, by: Node3D) -> bool:
	if became:
		return false
	if at > 0:
		return crew.hit(at, harm)
	driver["health"] = float(driver.get("health", 100.0)) - harm
	if driver["health"] > 0.0:
		_frighten(global_position)
		return false
	driver["down"] = true
	_come_off(by)
	return true


## Whom those who ride along fire at now.
func _crew_foe() -> Node3D:
	if hunt:
		return hunt.world.player if hunt.seen and not hunt.over else null
	return _wanted.world.player if _chasing() and _wanted.seen and _wanted.stars >= FIRES_FROM_STARS else null


## After you, for whoever sent it: round you while you drive (core/pursuit.gd), and out of it
## with everything they have once you have stopped. True: it has done its driving, or is no
## longer a car of the traffic.
func _hunt_on(delta: float) -> bool:
	if hunt.over:
		if _pursuit:
			_pursuit.give_up()
		return false
	if _pursuit == null:
		_pursuit = Pursuit.new()
		_pursuit.car = self
	if _pursuit.drive(delta, hunt):
		return true
	var you: Node3D = hunt.world.player
	var slow: bool = you.vehicle == null or (absf(you.vehicle.speed) < Pursuit.STOPPED and not you.vehicle.def.get("air", false))
	if not hunt.seen or not slow or hunt.target().distance_to(global_position) > HUNTERS_OUT:
		return false
	speed = move_toward(speed, 0.0, BRAKING * delta)
	if speed < STANDING:
		var world: Node = hunt.world
		var one := driver
		var at := global_transform
		var car := _leave_standing(world)
		car.left_behind = true
		CarCrew.put_out(world, one, 0, at, you, 0.0, _half_wide)
	return true


## Angry enough to get out: whoever dented the car is standing right there.
func _square_up(delta: float) -> bool:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or def.get("rider_visible", false):
		return false
	var you: Node3D = player.vehicle if player.vehicle else player
	if you.global_position.distance_to(global_position) > mind.SQUARES_UP or (player.vehicle and absf(player.vehicle.speed) > 1.5) or speed > 4.0:
		return false
	if player.vehicle:
		if mind.who != player.vehicle or mind.gap > UP_CLOSE:
			return false
		# (You stay in your car: they lean on the horn, and wait for you to get out.)
		speed = move_toward(speed, 0.0, BRAKING * delta)
		mind.rage -= delta
		_complain_cooldown = maxf(0.0, _complain_cooldown - delta)
		if _complain_cooldown == 0.0:
			_complain_cooldown = 3.0
			honk()
		return true
	var world := get_tree().get_first_node_in_group("world_root")
	var who := driver
	var rear := _rear
	var car := _leave_standing(world)
	car.left_behind = true
	world.put_out(who, car.global_transform, player, rear, car.hull.size.x * 0.5)
	return true


## Is there a siren going on it?
func siren_on() -> bool:
	return (police and state == "chase" and not _searching) or (hurry and _siren != null)


## Nobody and nothing right behind it for so many metres.
func free_behind(metres: float) -> bool:
	var back := global_basis.z
	var end := global_position + back * (_rear + metres)
	for group: StringName in [ON_WHEELS, &"vehicle"]:
		for other: Node3D in Nearby.along(group, global_position, end, 3.0):
			if other == self:
				continue
			var off := other.global_position - global_position
			if off.dot(back) > 0.0 and off.dot(back) - other.hull.size.z * 0.5 < _rear + metres and absf(off.dot(global_basis.x)) < _half_wide + other.hull.size.x * 0.5:
				return false
	return true


## How far the stretch it is on still runs straight (m).
func straight_on() -> float:
	for k in _turning.size():
		if _turning[k]:
			return _waypoints[k].distance_to(global_position)
	return INF


func _push(point: Vector3, turning: bool, lane: int) -> void:
	_waypoints.append(point)
	_turning.append(turning)
	_lane_of.append(lane)
	_bends_known = false


## The lane under its wheels is another one. Through a gate of the city that is another
## kind of lane, and the traffic on that side takes the car over.
func _now_on(lane: int) -> void:
	_under = lane
	_on_road = lanes.kinds[lane] == Lanes.ROAD
	if lanes.kinds[lane] != traffic.DRIVES and traffic.beyond != null:
		traffic.beyond.take_over(self)


## Plans further ahead: the next stretch of its lane, or, where the lane ends, the way
## through the junction and onto the lane picked by the traffic that drives that kind of
## lane. (Planning runs ahead of the wheels: a car coming in at a gate is still the roads'
## when it asks where to go from the street in, and that is the streets' to say.) A car
## with no lane to go on to (a road into a city with no room for it, a street that ends)
## is taken off the road.
func _plan_next() -> void:
	if _index >= lanes.lines[_lane].size() and not rounds.is_empty():
		round_at = (round_at + 1) % rounds.size()
		_lane = rounds[round_at]
		for p in round_turns[round_at]:
			_push(p, true, _lane)
		_index = 1
	elif _index >= lanes.lines[_lane].size():
		var line: PackedVector3Array = lanes.lines[_lane]
		if _heading_for() != Vector3.INF and global_position.distance_to(line[line.size() - 1]) > ASK_WITHIN:
			return
		var whose: Node = traffic if lanes.kinds[_lane] == traffic.DRIVES or traffic.beyond == null else traffic.beyond
		var next: int = whose.next_lane(_lane, global_position, _heading_for(), police or on_call)
		if next < 0:
			traffic.retire(self)
			return
		for p in lanes.turn(_lane, next):
			_push(p, true, next)
		_lane = next
		_index = 1
	_plan_lane()


## The next few points of its lane.
func _plan_lane() -> void:
	var line: PackedVector3Array = lanes.lines[_lane]
	var stop := mini(_index + AHEAD, line.size())
	for k in range(_index, stop):
		_push(line[k], false, _lane)
	_index = stop


func _chasing() -> bool:
	return (hunt != null and not hunt.over) or (police and _wanted != null and _wanted.stars > 0)


## Do they get by an empty car in their way sooner than most?
func _presses_on() -> bool:
	return _chasing() or hurry


## Where it is trying to get to: you on a chase, home when a chase has left it out on the
## roads, and otherwise nowhere in particular (Vector3.INF).
func _heading_for() -> Vector3:
	if sent_to != Vector3.INF:
		return sent_to
	if _chasing():
		return hunt.target() if hunt else Vector3.INF if _searching else _wanted.target()
	if mind.rage > 0.0:
		var you := get_tree().get_first_node_in_group("player") as Node3D
		return you.global_position if you else Vector3.INF
	return _home if police and _on_road and not sent else Vector3.INF


## Off its lanes (it has been driving after you): onto the nearest that goes its way.
func rejoin() -> void:
	_astray = true
	_waypoints.clear()
	_turning.clear()
	_lane_of.clear()
	_aside = 0.0
	_out = Vector3.ZERO
	mind.aside = 0.0
	mind.passing = null
	_lane = lanes.lane_for(global_position, -global_basis.z)
	_index = lanes.next_point(_lane, global_position)
	_now_on(_lane)
	if not _on_road:
		global_position.y = lanes.lines[_lane][0].y
		rotation.x = 0.0
	_plan_lane()


## Every so often a car that is trying to get somewhere looks at the way there: how far
## it is driving on, and how far back the way it came. With next to nothing left either
## way it is there. Otherwise, where back is the shorter by more than turning round
## costs, it is due to turn round.
func _look_at_the_way(delta: float) -> void:
	_rethink -= delta
	if _rethink > 0.0:
		return
	var where := _heading_for()
	var other: int = lanes.back(_under)
	# (A long way is found over several pictures, and it drives on as it was until then.)
	if where != Vector3.INF and not (lanes.seek(_under, where) and lanes.seek(other, where)):
		return
	_rethink = RETHINK_EVERY
	_there = false
	_turn_due = false
	if where == Vector3.INF:
		return
	var on: float = lanes.metres_to(_under, global_position, where)
	var back: float = lanes.metres_to(other, global_position, where) if other >= 0 else INF
	_there = minf(on, back) < ARRIVED
	_turn_due = not _there and back + Lanes.TURN_BACK < on


func _turn_speed() -> float:
	return CHASE_TURN_SPEED if _chasing() or hurry else TURN_SPEED


## As fast as the bends ahead let it go here, on an open road.
func _bend_speed() -> float:
	if not _bends_known:
		_find_bends()
	var push := CHASE_PUSH if hurry or _chasing() else LORRY_PUSH if mass > LORRY else BEND_PUSH
	var least := INF
	for bend in _bends:
		var off := Vector2(bend.x - global_position.x, bend.y - global_position.z).length()
		least = minf(least, push * bend.z + 2.0 * EASES_OFF * off)
	return sqrt(least)


func _find_bends() -> void:
	_bends_known = true
	_bends.clear()
	var before := Vector2(global_position.x - _out.x, global_position.z - _out.z)
	for k in _waypoints.size() - 1:
		var at := Vector2(_waypoints[k].x, _waypoints[k].z)
		var next := Vector2(_waypoints[k + 1].x, _waypoints[k + 1].z)
		var turn := absf((at - before).angle_to(next - at))
		var along := maxf(at.distance_to(before), next.distance_to(at))
		if along < turn * WIDE:
			_bends.append(Vector3(at.x, at.y, along / turn))
		before = at


## In a turn: does the rest of it lead past `other` where that stands, with `room` between?
func turns_past(other: Node3D, room: float) -> bool:
	if _turning.is_empty() or not _turning[0]:
		return false
	var box := hull.grow(room)
	var at := global_position
	for k in _waypoints.size():
		# (Out of the turn, and a car's length down the lane.)
		var to := _waypoints[k]
		var way := Vector3(to.x - at.x, 0.0, to.z - at.z)
		var far := way.length()
		if far < 0.05:
			continue
		way /= far
		var last := not _turning[k]
		if last:
			far = minf(far, _front + _rear)
		var basis := Basis(Vector3.UP, atan2(-way.x, -way.z))
		var on := minf(1.0, far)
		while on <= far:
			if not VehicleContact.touch(Transform3D(basis, at + way * on), box, other.global_transform, other.hull).is_empty():
				return false
			on += 1.0
		if last:
			break
		at = Vector3(to.x, at.y, to.z)
	return true


## Has it a turn in the road before it that it has not driven yet?
func turning_round() -> bool:
	return not _turning.is_empty() and _turning[0] and _lane_of[0] == _under and lanes.back(_under) == _lane


## Turns round in the road: what it had planned is dropped for a stretch of its lane to
## slow down in (part of the turn: it is driven at a turn's speed), the way round onto
## the lane back (lanes.turn_round), and that lane from there. Not where its lane ends
## before it has slowed: the junction is where it turns.
func _turn_round() -> void:
	_turn_due = false
	if not rounds.is_empty():
		return  # (it has nowhere else to go)
	var other: int = lanes.back(_under)
	var slowed: float = lanes.along(_under, global_position) + 2.0 + maxf(0.0, speed * speed - _turn_speed() * _turn_speed()) / (2.0 * BRAKING)
	if _lane == other or slowed > lanes.lengths[_under] - 4.0:
		return
	var from: Vector3 = lanes.point_at(_under, slowed)
	var round: PackedVector3Array = lanes.turn_round(_under, from)
	if round.is_empty():
		return
	_waypoints.clear()
	_turning.clear()
	_lane_of.clear()
	_push(from, true, _under)
	for point in round:
		_push(point, true, other)
	_lane = other
	_index = lanes.next_point(other, round[round.size() - 1])


## Patrol car duties before driving. Returns true while parked (officers out).
func _patrol(delta: float) -> bool:
	if _wanted == null:
		_wanted = get_tree().get_first_node_in_group("wanted")
	var chasing := _chasing()
	var was := state
	state = "chase" if chasing else "walk"
	if state != was:
		# What is already planned stays; the next look at the way may turn it round.
		_bar.on = chasing
		runs_reds = chasing or _ran_reds_before
		if not chasing:
			_pursuit.give_up()
			# Each chase starts fresh. The wait between deployments only counts down during a
			# chase, so what was left of it (and of sitting parked) used to carry over into the
			# next one, however much later that was.
			_deploy_cool = 0.0
			_parked = 0.0
	_stopped = false
	if not chasing or _wanted.seen:
		_searching = false
	elif _there:
		_searching = true
	elif _searching and global_position.distance_to(_wanted.last_seen) >= SEARCH_FAR:
		_searching = false
	if _siren and _siren.playing != (chasing and not _searching):
		_siren.playing = chasing and not _searching
	if not chasing:
		return false
	_deploy_cool -= delta
	if _wanted.stars >= FIRES_FROM_STARS and crew.people.is_empty() and _deploy_cool <= 0.0 and _model.seats.size() > 1:
		crew.seat(1, {"role": &"officer", "look": {}, "gun": "base.pistol", "skill": OFFICERS_AIM})
	if _parked > 0.0:
		_parked -= delta
		speed = move_toward(speed, 0.0, 14.0 * delta)
		_stopped = true
		return true
	if _pursuit.drive(delta, _wanted):
		return true
	var to_you: Vector3 = _wanted.player_position() - global_position
	var gap := to_you.length()
	# The lanes do not go everywhere you can. Where they have brought the car as near to
	# you as they get (it is there, and you are no longer ahead of it), it stops for as
	# long as that is so, and the officers go on on foot. So does a car that comes up
	# behind one that has stopped for you: it does not push through to the same spot.
	var no_nearer: bool = _wanted.seen and ((_there and to_you.dot(global_transform.basis.z) >= 0.0) or _behind_one_that_stopped())
	if no_nearer and _deploy_cool > 0.0:
		speed = move_toward(speed, 0.0, 14.0 * delta)
		_stopped = true
		return true
	if (gap < DEPLOY_RANGE or no_nearer) and _deploy_cool <= 0.0 and _wanted.seen:
		_deploy_cool = DEPLOY_EVERY
		_parked = 6.0
		_stopped = true
		if _wanted.on_foot() < _wanted.RESPONDERS[_wanted.stars] + OFFICERS_OVER:
			var world := get_tree().get_first_node_in_group("world_root")
			var brings: Dictionary = def.get("crew", {})
			crew.leave()  # (whoever sat beside the driver is one of them)
			var beside := global_transform.basis.x * (_reach.size.x * 0.5 + 0.25)
			for k in int(brings.get("count", 2)):
				world.spawn_cop_at(global_position + beside * (1 if k % 2 == 0 else -1) + global_transform.basis.z * (0.8 - k * 1.6 if k < 2 else 2.4), StringName(brings.get("role", "officer")))
		return true
	return false


## Is a patrol car that has stopped for you standing in this one's way?
func _behind_one_that_stopped() -> bool:
	var forward := -global_transform.basis.z
	for car in Nearby.along(ON_WHEELS, global_position, _strip_end(global_position, forward, STOP_BEHIND), 1.9):
		if car != self and car.police and car._stopped and _ahead(global_position, forward, car.global_position, STOP_BEHIND):
			return true
	return false


## A slow device takes two or three steps of the game for each picture, and nobody sees where
## a car was in between. One that is not CLOSE to you then drives several of them at one go
## (TOGETHER), and one that is stands through a picture's steps at one go.
func _physics_process(delta: float) -> void:
	_owed += delta
	if Screen.sparing and speed == 0.0 and _slide == Vector3.ZERO and _spin == 0.0 and not _chasing():
		return  # (standing: once a picture will do)
	_go_on(_owed)


func _process(delta: float) -> void:
	_catch_up(delta)
	if Onward.ahead != 0.0 or moved_on != Vector3.ZERO:
		_move_on()


## What is seen of it goes by the picture where the game goes by steps too long for that.
func _move_on() -> void:
	if not is_inside_tree() or (moved_on == Vector3.ZERO and Screen.misses(self)):
		return
	moved_on = _rolling * Onward.ahead
	var on := get_global_basis().inverse() * moved_on
	_model.position = on
	if _bar:
		_bar.position = on


func _catch_up(delta: float) -> void:
	var step := Engine.get_physics_frames()
	var since := 0.0
	if _waits:
		# (They are counted while the game is paused too: no picture has more than so many.)
		since = mini(step - _shown_at, Engine.max_physics_steps_per_frame) * get_physics_process_delta_time()
		_owed += since
	_shown_at = step
	var waits := Screen.sparing and not _is_close(delta)
	if waits != _waits:
		_waits = waits
		set_physics_process(not waits)
	if _owed == 0.0:
		return
	if not _waits:
		_go_on(_owed)
		return
	var unseen := Screen.misses(self)
	if _owed >= _patience(unseen):
		_go_on(_owed)
	elif not unseen and _rolling != Vector3.ZERO:
		_rolled += _rolling * since
		global_position += _rolling * since


## How long (s) it may be left where it is, being none of the close ones.
func _patience(unseen: bool) -> float:
	if _slide != Vector3.ZERO or _chasing():
		return 0.0
	if speed == 0.0:
		return LOOKS_UP
	return UNSEEN if unseen else TOGETHER


## Near you, or with a place round you to keep. (Not asked again before the two of you, coming
## at each other at MEET, could be near.)
func _is_close(delta: float) -> bool:
	if _pursuit and _pursuit.place >= 0:
		return true
	_far_for -= delta
	if _far_for > 0.0:
		return false
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or player.away:
		return false
	var off := player.get_global_position().distance_to(get_global_position())
	_far_for = minf((off - CLOSE) / MEET, FAR_FOR)
	return off < CLOSE


func _go_on(delta: float) -> void:
	_owed = 0.0
	if _rolled != Vector3.ZERO:
		global_position -= _rolled
		_rolled = Vector3.ZERO
	var from := get_global_position()
	if _slide != Vector3.ZERO or _spin != 0.0:
		_slip_back(delta)
	_drive(delta)
	if not is_inside_tree():
		return  # (it has left the traffic)
	if _on_road:
		_keep_to_the_road()
	_rolling = (get_global_position() - from) / delta if speed != 0.0 else Vector3.ZERO
	if is_instance_valid(mind.shoulders):
		_shoulder(mind.shoulders, delta)
		if mind.as_well():
			_shoulder(mind.as_well(), delta)
	elif is_instance_valid(mind.touching) or is_instance_valid(mind.passing):
		_keep_off(delta)
	if Screen.sparing:
		lights.nap()  # (its lamps are looked at when it has driven, and in every picture only while they blink)
	elif not lights.is_processing():
		lights.set_process(lights.visible)
	if not crew.people.is_empty():
		crew.step(delta, _crew_foe())
	if _engine:
		_be_heard(delta)
	_look_at_driver -= delta
	if _look_at_driver <= 0.0:
		_look_at_driver = 0.5
		_show_driver()


## Its engine is heard from AUDIBLE (m), and runs for the ear only a little further than that:
## one that plays has the engine and the browser work out how loud in every step, though it is
## not at all.
const AUDIBLE := 35.0
var _listen_in := 0.0


func _be_heard(delta: float) -> void:
	_listen_in -= delta
	if _listen_in > 0.0:
		return
	_listen_in = 0.25
	var ear := get_viewport().get_camera_3d()
	var near := not _off_now and (ear == null or ear.get_global_position().distance_to(get_global_position()) < AUDIBLE + 12.0)
	if near and not _engine.playing:
		_engine.play(randf() * 0.5)
	elif not near and _engine.playing:
		_engine.stop()


## Knocked aside it slides until the tyres hold again.
func _slip_back(delta: float) -> void:
	global_position += _slide * delta
	rotation.y += _spin * delta
	_slide = _slide.move_toward(Vector3.ZERO, TYRES_HOLD * delta)
	_spin = move_toward(_spin, 0.0, 4.0 * delta)


## A car standing in the way is not pushed along: this one stops against it. (Come upon too
## fast to stop, it is a crash like any other, by both their weights.)
func _keep_off(delta: float) -> void:
	var other: Node3D = mind.touching if is_instance_valid(mind.touching) else mind.passing
	if not other.is_inside_tree() or not other.get("_resting"):
		return
	var hit := VehicleContact.touch(global_transform, hull, other.global_transform, other.hull)
	if hit.is_empty():
		return
	var normal: Vector3 = hit["normal"]
	if -moving().dot(normal) < 2.5:
		global_position += normal * minf(hit["depth"], VehicleContact.PART_AT * delta)
		if normal.dot(-global_basis.z) < -0.5:
			speed = 0.0
		return
	hit = VehicleContact.meet(self, other, delta)
	other.knocked(hit["other"], hit["at"], -normal, self)
	knocked(hit["one"], hit["at"], normal, other)


## An empty car that has kept it standing for good: leaned on and moved over, away to the side
## it is on already (dead ahead: to the kerb), as far as nothing solid is behind it.
func _shoulder(other: Node3D, delta: float) -> void:
	var hit := VehicleContact.touch(global_transform, hull, other.global_transform, other.hull)
	if hit.is_empty():
		return
	var over := (other.global_position - global_position).dot(global_basis.x)
	var side: float = signf(over) if absf(over) > 0.4 else lanes._side
	var way: Vector3 = (-hit["normal"] + global_basis.x * side * 0.6).normalized()
	var most: float = VehicleContact.PART_AT * 0.5 * delta
	other.move_and_collide(way * minf(hit["depth"] * 1.5, most))
	other._resting = false
	hit = VehicleContact.touch(global_transform, hull, other.global_transform, other.hull)
	if not hit.is_empty() and hit["depth"] > 0.1:
		global_position += hit["normal"] * minf(hit["depth"] - 0.1, most)


func clear_of(other: Node3D) -> bool:
	return VehicleContact.touch(global_transform, hull, other.global_transform, other.hull).is_empty()


## Somebody sits in it, drawn while anyone could see them.
func _show_driver() -> void:
	if _model.seats.is_empty() or driver.get("out", false):
		return
	var camera := get_viewport().get_camera_3d()
	var far := camera.get_global_position().distance_to(get_global_position()) if camera else INF
	if far < DRIVER_SEEN and _model.who_sits(0) == null:
		_model.sit(0, driver["look"], lanes._side)
		crew.show(true)
	elif far > DRIVER_GONE and _model.who_sits(0):
		_model.sit(0, null, lanes._side)
		crew.show(false)


## On a road between towns: up and down with its surface, nose tilted with the slope.
func _keep_to_the_road() -> void:
	var forward := -get_global_transform().basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var p := get_global_position()
	var ahead: float = traffic.ground(p.x + forward.x * 1.8, p.z + forward.z * 1.8)
	var behind: float = traffic.ground(p.x - forward.x * 1.8, p.z - forward.z * 1.8)
	global_position.y = (ahead + behind) * 0.5
	rotation.x = atan2(ahead - behind, 3.6)


func _drive(delta: float) -> void:
	if errand and errand.drive(delta):
		return
	if hunt:
		_look_at_the_way(delta)
		if _hunt_on(delta):
			return
	elif police:
		_look_at_the_way(delta)
		if _patrol(delta):
			return
	elif on_call or mind.rage > 0.0 or sent_to != Vector3.INF:
		_look_at_the_way(delta)
		if on_call and is_there():
			speed = move_toward(speed, 0.0, BRAKING * delta)
			global_position -= global_transform.basis.z * speed * delta
			return
		if mind.rage > 0.0 and _square_up(delta):
			return
	_along(delta)


## On to the next of the points ahead.
func _along(delta: float) -> void:
	if _waypoints.size() < 3:
		_plan_next()
		if _waypoints.is_empty():
			return  # (taken off the road)
	if _turn_due and not _turning[0] and mind.shoulders == null:
		_turn_round()
	if _lane_of[0] != _under:
		_now_on(_lane_of[0])
	# (Where it would be in its lane: how far it is out of that is put on again below.)
	var target := _waypoints[0]
	var to_target := target - (get_global_position() - _out)
	to_target.y = 0.0
	if to_target.length() < 0.6:
		_waypoints.pop_front()
		_turning.pop_front()
		_lane_of.pop_front()
		_bends_known = false
		_astray = false
		_along(delta)
		return

	var target_speed: float = mind.cruise(cruise)
	if hurry or _chasing():
		target_speed = SEARCH_CRUISE if _searching else CHASE_CRUISE
	if _turning[0] or (_turning.size() > 1 and _turning[1] and to_target.length() < 10.0):
		target_speed = minf(target_speed, _turn_speed())
	if _on_road:
		target_speed = minf(target_speed, _bend_speed())
	var stop_at := INF
	var red: bool = mind.fright <= 0.0 and _red_light_ahead(to_target.length())
	if red:
		# Roll up to the stop line and wait there.
		stop_at = to_target.length() - stops_short() + 1.0
		target_speed = minf(target_speed, sqrt(2.0 * 3.0 * maxf(0.0, stop_at - 1.0)))
	if errand:
		target_speed = minf(target_speed, errand.allows())
	target_speed = mind.drive(target_speed, red, delta)
	if is_queued_for_deletion():
		return  # (stuck for good, and nobody was looking)
	if not _chasing() and not _waits:
		_react_to_player(delta)
	if _stunned > 0.0:
		_stunned -= delta
		target_speed = 0.0
	_impatient = maxf(0.0, _impatient - delta)

	var rate := BRAKING if target_speed < speed - 1.0 else 3.5
	lights.braking = target_speed < speed - 0.5 or (speed < 0.3 and target_speed < 0.3)
	lights.signal_dir = _upcoming_turn() if mind.passing == null else -int(lanes._side)
	if errand and errand.signals() != 0:
		lights.signal_dir = errand.signals()
	lights.reversing = mind.backing()
	speed = move_toward(speed, target_speed, rate * delta)
	if stop_at != INF:
		speed = minf(speed, target_speed + 0.3)
	var step := minf(speed * delta, to_target.length())
	if stop_at != INF:
		step = minf(step, maxf(0.0, stop_at - 0.9))
	if _engine and _engine.playing:
		_gears.step(speed / _flat_out, 0.7 if target_speed >= speed else 0.0, delta)
		# (A browser is told of every change, and it takes a hundredth to hear one.)
		var note: float = _pitch * _gears.note()
		if absf(note - _engine.pitch_scale) > 0.005:
			_engine.pitch_scale = note
	var dir := to_target.normalized()
	var was_at := get_global_transform()
	if mind.backing() and _stunned <= 0.0:  # (not with someone at their door)
		step = -BACKS * delta
	var heading := atan2(-dir.x, -dir.z)
	var before := _aside
	if _aside != mind.aside:
		_aside = move_toward(_aside, mind.aside, speed * lerpf(SWINGS_SLOW, SWINGS, clampf((speed - 2.0) / 3.0, 0.0, 1.0)) * delta)
		# (The nose points where it is really going: out, and back in.)
		if speed > 0.5:
			heading -= clampf((_aside - before) / (speed * delta), -0.7, 0.7)
	# (To put a car where it is already costs as much as to move it: all that is on it is told.)
	if _aside == 0.0 and before == 0.0:
		_way = heading
		if step != 0.0 and _astray:
			# (Back to the road from where it was after you: round the trunks there.)
			var bent := Trunks.past(global_position, dir * step, Pursuit.HALF, to_target.length(), get_instance_id())
			global_position += bent
			if bent != Vector3.ZERO:
				heading = atan2(-bent.x, -bent.z)
		elif step != 0.0:
			global_position += dir * step
	else:
		if step != 0.0:  # (standing, it stays where it is: turning this takes it sideways)
			_way = lerp_angle(_way, atan2(-dir.x, -dir.z), minf(1.0, 8.0 * delta))
		var out := Basis(Vector3.UP, _way).x * _aside
		if step != 0.0 or out != _out:
			global_position += dir * step - _out + out
			_out = out
	var turned := get_rotation().y
	# (Its wheels turn it, not the spot it stands on: stopped halfway through a turn it stays so.)
	if step != 0.0 and absf(angle_difference(turned, heading)) > 0.0002:
		rotation.y = lerp_angle(turned, heading, minf(1.0, 8.0 * delta))
	if _on_two:
		_model.rotation.z = clampf(atan2(speed * wrapf(get_rotation().y - turned, -PI, PI) / delta, 9.8), -0.7, 0.7)
	if not _waits:
		_run_into(was_at, delta)
	# (Several steps at once may go past the point it drives to: on it goes from there.)
	var left := delta - to_target.length() / speed if speed > 0.5 and not red and not mind.backing() else 0.0
	if left > 0.001:
		_along(left)


## Traffic brakes for whoever is ahead (see core/driver_mind.gd). If you are on foot and it reaches
## you all the same (you stepped out too close, or it has lost patience), you are hit like
## anyone a car runs into (see core/vehicle_strike.gd), and the driver stops in shock.
## Pedestrians it does not hit: they cross on its red, and it waits for them.
func _run_into(was_at: Transform3D, delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or player.in_a_seat():
		return
	var at := player.get_global_position()
	if Vector2(at.x - get_global_position().x, at.z - get_global_position().z).length_squared() > _reach_radius * _reach_radius:
		return
	people_examined += 1
	var to_now := get_global_transform().affine_inverse()
	if not VehicleStrike.moved_onto(_reach, was_at.affine_inverse(), to_now, at):
		return
	var blow := VehicleStrike.velocity_at(was_at, to_now, at, delta)
	player.struck(blow, null)
	if Injury.hit(Vector2(blow.x, blow.z).length()) <= 0.0:
		return  # a nudge at walking pace: a push, and the driver carries on
	speed = 0.0
	_stunned = 2.5


## Which way the next turn goes (-1 left, +1 right) once it is near, for the signals.
func _upcoming_turn() -> int:
	var first := -1
	for k in mini(3, _turning.size()):
		if _turning[k]:
			first = k
			break
	if first < 0 or _waypoints[first].distance_to(get_global_position()) > 25.0:
		return 0
	var after := first
	while after < _turning.size() - 1 and _turning[after]:
		after += 1
	if after == 0:
		return 0
	var out := _waypoints[after] - _waypoints[after - 1]
	var heading := -get_global_transform().basis.z
	var cross := heading.x * out.z - heading.z * out.x
	if absf(cross) < 0.3 * out.length():
		return 0
	return 1 if cross > 0.0 else -1


## How far short of its lane's end its middle is, with its nose at the line painted before the
## crossing (core/road.gdshader).
const LINE_SHORT := 4.0


func stops_short() -> float:
	return LINE_SHORT + _reach.size.z * 0.5 - VehicleStrike.PERSON_RADIUS


## True while we are on a straight lane approaching an intersection whose light is not ours.
## (The lights are at the corners of the streets: none at a gate or in a town.)
func _red_light_ahead(distance_to_end: float) -> bool:
	if runs_reds or _turning[0] or _turning.size() < 2 or not _turning[1]:
		return false
	if lanes.places[lanes.to[_under]] != Lanes.CORNER:
		return false
	var distance_to_stop_line := distance_to_end - stops_short()
	if distance_to_stop_line < -0.6:
		return false  # Over the line already: on, and out of the way.
	# The light that counts is the one for the way we are driving now. (_lane is already
	# the lane after this junction.)
	var to_line := _waypoints[0] - get_global_position()
	var axis := "x" if absf(to_line.x) > absf(to_line.z) else "z"
	var state: String = traffic.signal_for(axis)
	if state == "green":
		return false
	var braking_distance := speed * speed / (2.0 * 8.0) + 1.0
	if state == "yellow" and distance_to_stop_line < braking_distance * mind.amber:
		return false  # Too close to stop: go through.
	return distance_to_stop_line < maxf(braking_distance + 6.0, 12.0)


## How fast it backs off, and how far it swings out sideways for each metre it drives.
const BACKS := 1.4
const SWINGS := 0.55
## ...and at a crawl, on full lock.
const SWINGS_SLOW := 1.0


## Honk at a player standing in the way, and complain when the player nearly rams us.
func _react_to_player(delta: float) -> void:
	_complain_cooldown = maxf(0.0, _complain_cooldown - delta)
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or (player.vehicle == null and player.in_a_seat()):
		return
	var forward := -get_global_transform().basis.z
	var p: Vector3 = player.vehicle.global_position if player.vehicle else player.get_global_position()
	if _ahead(get_global_position(), forward, p, 7.0):
		_blocked_by_player += delta
	else:
		_blocked_by_player = 0.0
	if _blocked_by_player > 1.5 and _complain_cooldown == 0.0:
		honk()
		GameState.say(Content.t("driver"), Content.t("driver_move"))
		_complain_cooldown = 5.0
	if player.vehicle and _complain_cooldown == 0.0:
		var gap := Vector2(p.x - get_global_position().x, p.z - get_global_position().z).length()
		if gap < 3.4 and absf(player.vehicle.speed) > 4.0:
			honk()
			GameState.say(Content.t("driver"), Content.t("driver_watch"))
			_complain_cooldown = 5.0
			_stunned = 2.5
			speed = 0.0


func honk() -> void:
	if def.has("horn_sound"):
		Audio.play_at(String(def["horn_sound"]), global_position, 0.0, randf_range(0.95, 1.05))


## Something close in front of it that it would stop for, unless it has run out of patience.
func _blocked() -> bool:
	return _impatient <= 0.0 and mind.blocked()


## Where the strip that `_ahead` accepts ends, along the ground: everyone it accepts is
## within 1.9 m of the line from `origin` to here. (`distance` is measured along the car,
## which on a hill is longer along the ground.)
static func _strip_end(origin: Vector3, forward: Vector3, distance: float) -> Vector3:
	var level := Vector3(forward.x, 0.0, forward.z)
	return origin + level * (distance / maxf(level.length_squared(), 0.25))


static func _ahead(origin: Vector3, forward: Vector3, point: Vector3, distance: float) -> bool:
	var offset := point - origin
	offset.y = 0.0
	var along := offset.dot(forward)
	if along < 0.5 or along > distance:
		return false
	var lateral := (offset - forward * along).length()
	return lateral < 1.9
