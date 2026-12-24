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
## The lane under its wheels: the lane of the point it is driving to.
var _under := -1
var _on_road := false
var _stuck := 0.0
var _impatient := 0.0
var _blocked_by_player := 0.0
var _complain_cooldown := 0.0
var _stunned := 0.0
var _engine: AudioStreamPlayer3D
var lights: Node3D
var paint := ""  # (by where it set out from, as its driver is)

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
var _flashers: Array[MeshInstance3D] = []
var _flash_time := 0.0
## Sent somewhere by whoever runs it (core/emergency.gd: an ambulance, a fire truck), by the
## shortest way along the lanes; there, it stands still until it is sent on. INF: it drives
## about as any car does. One that is out on a call is no part of the traffic's numbers,
## and in a hurry it drives as a patrol car on a chase, siren and all.
var sent_to := Vector3.INF
var on_call := false
var hurry := false
var _ran_reds_before := false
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
## On a chase with nobody seeing you: once it has come to where you were last seen it
## looks round there, taking any lane, until that has led it SEARCH_FAR away and it comes
## back. (Heading for the spot all the time, it would turn round on it.)
var _searching := false
const SEARCH_FAR := 110.0
const CHASE_CRUISE := 15.0
## How fast a car takes a turn (m/s), and a patrol car on a chase; and how hard any car
## brakes (m/s²).
const TURN_SPEED := 4.5
const CHASE_TURN_SPEED := 6.0
const BRAKING := 10.0
## How many of a lane's points are planned at a time.
const AHEAD := 6
const DEPLOY_RANGE := 18.0
const DEPLOY_EVERY := 20.0
## Officers get out of a car only while there are fewer on foot than the wanted level
## calls for and this many more (two cars' worth: a car that stays by you would
## otherwise let two more out every DEPLOY_EVERY seconds for as long as it stood).
const OFFICERS_OVER := 4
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
## Times the player was close enough that it had to work out whether it ran into them.
var people_examined := 0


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
	paint = Content.paint_for(def, str(pos))
	var model := Content.build_model(def.get("model", {}), paint)
	add_child(model)
	lights = VehicleLights.new()
	lights.setup(model)
	model.add_child(lights)
	var bounds: AABB = model.get_meta("aabb")
	_reach = VehicleStrike.reach(bounds)
	_reach_radius = VehicleStrike.radius(_reach)
	_rear = bounds.end.z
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
		var rider := Humanoid.new()
		driver["look"] = {"shirt": DRIVER_SHIRTS[randi() % 4], "pants": "denim", "skin": "skin_tan"}
		rider.configure(driver["look"]["shirt"], "denim", "skin_tan")
		rider.pose = "ride"
		rider.position = Content.vec3(def.get("seat", [0, 0, 0]))
		add_child(rider)
	if def.has("engine_sound"):
		_engine = Audio.loop_player(String(def["engine_sound"]), -10.0, 35.0)
		_engine.autoplay = true
		add_child(_engine)
	position = pos
	look_at_direction(lanes.lines[lane][index] - pos)
	_plan_lane()
	if def.get("police", false):
		_make_patrol()


func _make_patrol() -> void:
	police = true
	_home = position
	_make_siren()
	_rethink = fposmod(_home.x + _home.z, RETHINK_EVERY)  # (not every patrol car in the same step)
	_ran_reds_before = runs_reds
	add_to_group("police")
	_wanted = get_tree().get_first_node_in_group("wanted") if is_inside_tree() else null


## Its siren, and bright copies of its light bar ("flashers": where each is), flashed in
## turn while it is on.
func _make_siren() -> void:
	if def.has("siren_sound"):
		_siren = Audio.loop_player(String(def["siren_sound"]), -4.0, 90.0)
		add_child(_siren)
	for at: Array in def.get("flashers", [[-0.28, 1.6, 0.15], [0.28, 1.6, 0.15]]):
		var x: float = at[0]
		var flash := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.52, 0.16, 0.28)
		flash.mesh = box
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.15, 0.1) if x < 0 or def.has("service") else Color(0.2, 0.4, 1.0)
		flash.material_override = mat
		flash.position = Content.vec3(at)
		flash.visible = false
		add_child(flash)
		_flashers.append(flash)


func siren_on() -> bool:
	return _siren != null and _siren.playing


## In a hurry from now on, or not any more.
func set_hurry(now: bool) -> void:
	hurry = now
	runs_reds = now
	if _flashers.is_empty():
		_make_siren()
	if _siren:
		_siren.playing = now
	for flash in _flashers:
		flash.visible = false


func _flash(delta: float) -> void:
	if _flashers.is_empty():
		return  # (in a hurry, and no light bar: someone racing)
	_flash_time += delta
	var lit := int(_flash_time * 4.0) % 2
	_flashers[0].visible = lit == 0
	_flashers[1].visible = lit == 1


## Where it was sent, or as near as the lanes go to it?
func is_there() -> bool:
	return sent_to != Vector3.INF and _there


func look_at_direction(dir: Vector3) -> void:
	if dir.length() > 0.01:
		rotation.y = atan2(-dir.x, -dir.z)


func display_name() -> String:
	return Content.display_name(def)


func can_interact(_player: Node) -> bool:
	return not locked or absf(speed) < STANDING


## Going for the car: at its door (see player.gd `get_in`).
func interact(player: Node) -> void:
	player.get_in(self)


## Where you stand to get in, facing the car: beside its driver's door (on the side away
## from the kerb they drive by; any side of a scooter).
func door() -> Transform3D:
	var side: float = get_tree().get_first_node_in_group("world_root")._driving_side()
	var to_car := global_transform.basis.x * side
	return Transform3D(Basis(Vector3.UP, atan2(-to_car.x, -to_car.z)), global_position - to_car * 1.9)


## You go for the door, and whoever is in the seat sees you: it is a carjack from here
## on (each time you try). A driver who locks up locks the doors, shouts, and drives on;
## you cannot get in. Otherwise the car stops. An officer, or a driver who hits back, gets out to deal with you (the
## officer first, who sees it), and leaves the car standing there: a car like any
## other, to get into once you can. Anyone else is pulled out (`got_in`). False: not
## this way in.
func door_tried(player: Node) -> bool:
	var world := get_tree().get_first_node_in_group("world_root")
	_break_in = 0.0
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
		world.put_out(driver, global_transform, player, _rear)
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
			world.put_out(driver, global_transform, player, _rear)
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
	world.put_out(driver, global_transform, player, _rear)
	var taken := _leave_standing(world)
	if taken:
		player.enter_vehicle(taken)


## Nobody at the wheel: no longer traffic, a car standing where it is.
func _leave_standing(world: Node) -> Node3D:
	var spot := global_transform
	# Leave the world before the replacement appears: for one physics step the two would
	# overlap, and the drivable car could be pushed down through the road.
	remove_from_group(ON_WHEELS)
	remove_from_group(traffic.CARS)
	remove_from_group("interactable")
	get_parent().remove_child(self)
	queue_free()
	var taken: Node3D = world.spawn_taken_vehicle(vehicle_id, spot.origin, spot.basis.get_euler().y, paint)
	if taken and _glass and _glass.window_broken:
		taken.security.set_window(true)  # (the window you broke to get at them)
	return taken


func _push(point: Vector3, turning: bool, lane: int) -> void:
	_waypoints.append(point)
	_turning.append(turning)
	_lane_of.append(lane)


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
	if _index >= lanes.lines[_lane].size():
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
	return police and _wanted != null and _wanted.stars > 0


## Where it is trying to get to: you on a chase, home when a chase has left it out on the
## roads, and otherwise nowhere in particular (Vector3.INF).
func _heading_for() -> Vector3:
	if sent_to != Vector3.INF:
		return sent_to
	if _chasing():
		return Vector3.INF if _searching else _wanted.target()
	return _home if police and _on_road else Vector3.INF


## Every so often a car that is trying to get somewhere looks at the way there: how far
## it is driving on, and how far back the way it came. With next to nothing left either
## way it is there. Otherwise, where back is the shorter by more than turning round
## costs, it is due to turn round.
func _look_at_the_way(delta: float) -> void:
	_rethink -= delta
	if _rethink > 0.0:
		return
	_rethink = RETHINK_EVERY
	_there = false
	_turn_due = false
	var where := _heading_for()
	if where == Vector3.INF:
		return
	var on: float = lanes.metres_to(_under, global_position, where)
	var other: int = lanes.back(_under)
	var back: float = lanes.metres_to(other, global_position, where) if other >= 0 else INF
	_there = minf(on, back) < ARRIVED
	_turn_due = not _there and back + Lanes.TURN_BACK < on


func _turn_speed() -> float:
	return CHASE_TURN_SPEED if _chasing() or hurry else TURN_SPEED


## Turns round in the road: what it had planned is dropped for a stretch of its lane to
## slow down in (part of the turn: it is driven at a turn's speed), the way round onto
## the lane back (lanes.turn_round), and that lane from there. Not where its lane ends
## before it has slowed: the junction is where it turns.
func _turn_round() -> void:
	_turn_due = false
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
		if _siren:
			_siren.playing = chasing
		runs_reds = chasing or _ran_reds_before
		for f in _flashers:
			f.visible = false
		if not chasing:
			# Each chase starts fresh. The wait between deployments only counts down during a
			# chase, so what was left of it (and of sitting parked) used to carry over into the
			# next one, however much later that was.
			_deploy_cool = 0.0
			_parked = 0.0
	_stopped = false
	if not chasing:
		_searching = false
		return false
	if _wanted.seen:
		_searching = false
	elif _there:
		_searching = true
	elif _searching and global_position.distance_to(_wanted.last_seen) >= SEARCH_FAR:
		_searching = false
	_flash(delta)
	_deploy_cool -= delta
	if _parked > 0.0:
		_parked -= delta
		speed = move_toward(speed, 0.0, 14.0 * delta)
		_stopped = true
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
			var right := global_transform.basis.x
			for k in 2:
				world.spawn_cop_at(global_position + right * (1.6 if k == 0 else -1.6) + global_transform.basis.z * (0.8 - k * 1.6))
		return true
	return false


## Is a patrol car that has stopped for you standing in this one's way?
func _behind_one_that_stopped() -> bool:
	var forward := -global_transform.basis.z
	for car in Nearby.along(ON_WHEELS, global_position, _strip_end(global_position, forward, STOP_BEHIND), 1.9):
		if car != self and car.police and car._stopped and _ahead(global_position, forward, car.global_position, STOP_BEHIND):
			return true
	return false


func _physics_process(delta: float) -> void:
	_drive(delta)
	if _on_road:
		_keep_to_the_road()


## On a road between towns: up and down with its surface, nose tilted with the slope.
func _keep_to_the_road() -> void:
	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var p := global_position
	var ahead: float = traffic.ground(p.x + forward.x * 1.8, p.z + forward.z * 1.8)
	var behind: float = traffic.ground(p.x - forward.x * 1.8, p.z - forward.z * 1.8)
	global_position.y = (ahead + behind) * 0.5
	rotation.x = atan2(ahead - behind, 3.6)


func _drive(delta: float) -> void:
	if police:
		_look_at_the_way(delta)
		if _patrol(delta):
			return
	elif on_call:
		if hurry:
			_flash(delta)
		_look_at_the_way(delta)
		if is_there():
			speed = move_toward(speed, 0.0, BRAKING * delta)
			global_position -= global_transform.basis.z * speed * delta
			return
	if _waypoints.size() < 3:
		_plan_next()
		if _waypoints.is_empty():
			return  # (taken off the road)
	if _turn_due and not _turning[0]:
		_turn_round()
	if _lane_of[0] != _under:
		_now_on(_lane_of[0])
	var target := _waypoints[0]
	var to_target := target - global_position
	to_target.y = 0.0
	if to_target.length() < 0.6:
		_waypoints.pop_front()
		_turning.pop_front()
		_lane_of.pop_front()
		return

	var target_speed := CHASE_CRUISE if _chasing() or hurry else cruise
	if _turning[0] or (_turning.size() > 1 and _turning[1] and to_target.length() < 10.0):
		target_speed = minf(target_speed, _turn_speed())
	var stop_at := INF
	if _red_light_ahead(to_target.length()):
		# Roll up to the stop line and wait there.
		target_speed = minf(target_speed, sqrt(2.0 * 3.0 * maxf(0.0, to_target.length() - 1.0)))
		stop_at = to_target.length()
	if _blocked():
		target_speed = 0.0
		if _chasing() or hurry:
			_stuck += delta * 2.0  # a patrol car in a hurry pushes through sooner
	if not _chasing():
		_react_to_player(delta)
	if _stunned > 0.0:
		_stunned -= delta
		target_speed = 0.0
	if target_speed == 0.0 and speed < 0.3:
		_stuck += delta
		if _stuck > 4.0:
			_impatient = 2.0  # Two cars waiting for each other: one goes.
			_stuck = 0.0
	else:
		_stuck = 0.0
	_impatient = maxf(0.0, _impatient - delta)

	var rate := BRAKING if target_speed < speed - 1.0 else 3.5
	lights.braking = target_speed < speed - 0.5 or (speed < 0.3 and target_speed < 0.3)
	lights.signal_dir = _upcoming_turn()
	speed = move_toward(speed, target_speed, rate * delta)
	if stop_at != INF:
		speed = minf(speed, target_speed + 0.3)
	var step := minf(speed * delta, to_target.length())
	if stop_at != INF:
		step = minf(step, maxf(0.0, stop_at - 0.9))
	if _engine:
		_engine.pitch_scale = float(def.get("engine_pitch", 1.0)) * (0.7 + speed / 14.0)
	var dir := to_target.normalized()
	var was_at := global_transform
	global_position += dir * step
	var heading := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, heading, minf(1.0, 8.0 * delta))
	_run_into(was_at, delta)


## Traffic brakes for whoever is ahead (see _blocked). If you are on foot and it reaches
## you all the same (you stepped out too close, or it has lost patience), you are hit like
## anyone a car runs into (see core/vehicle_strike.gd), and the driver stops in shock.
## Pedestrians it does not hit: they cross on its red, and it waits for them.
func _run_into(was_at: Transform3D, delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or player.vehicle != null:
		return
	var at := player.global_position
	if Vector2(at.x - global_position.x, at.z - global_position.z).length_squared() > _reach_radius * _reach_radius:
		return
	people_examined += 1
	var to_now := global_transform.affine_inverse()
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
	if first < 0 or _waypoints[first].distance_to(global_position) > 25.0:
		return 0
	var after := first
	while after < _turning.size() - 1 and _turning[after]:
		after += 1
	if after == 0:
		return 0
	var out := _waypoints[after] - _waypoints[after - 1]
	var heading := -global_transform.basis.z
	var cross := heading.x * out.z - heading.z * out.x
	if absf(cross) < 0.3 * out.length():
		return 0
	return 1 if cross > 0.0 else -1


## True while we are on a straight lane approaching an intersection whose light is not ours.
## (The lights are at the corners of the streets: none at a gate or in a town.)
func _red_light_ahead(distance_to_stop_line: float) -> bool:
	if runs_reds or _turning[0] or _turning.size() < 2 or not _turning[1]:
		return false
	if lanes.places[lanes.to[_under]] != Lanes.CORNER:
		return false
	# The light that counts is the one for the way we are driving now. (_lane is already
	# the lane after this junction.)
	var to_line := _waypoints[0] - global_position
	var axis := "x" if absf(to_line.x) > absf(to_line.z) else "z"
	var state: String = traffic.signal_for(axis)
	if state == "green":
		return false
	var braking_distance := speed * speed / (2.0 * 8.0) + 1.0
	if state == "yellow" and distance_to_stop_line < braking_distance:
		return false  # Too close to stop: go through.
	return distance_to_stop_line < maxf(braking_distance + 6.0, 12.0)


## Honk at a player standing in the way, and complain when the player rams us.
func _react_to_player(delta: float) -> void:
	_complain_cooldown = maxf(0.0, _complain_cooldown - delta)
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var forward := -global_transform.basis.z
	var p: Vector3 = player.vehicle.global_position if player.vehicle else player.global_position
	if _ahead(global_position, forward, p, 7.0):
		_blocked_by_player += delta
	else:
		_blocked_by_player = 0.0
	if _blocked_by_player > 1.5 and _complain_cooldown == 0.0:
		honk()
		GameState.say(Content.t("driver"), Content.t("driver_move"))
		_complain_cooldown = 5.0
	if player.vehicle and _complain_cooldown == 0.0:
		var gap := Vector2(p.x - global_position.x, p.z - global_position.z).length()
		if gap < 3.4 and absf(player.vehicle.speed) > 4.0:
			honk()
			GameState.say(Content.t("driver"), Content.t("driver_watch"))
			_complain_cooldown = 5.0
			_stunned = 2.5
			speed = 0.0


func honk() -> void:
	if def.has("horn_sound"):
		Audio.play_at(String(def["horn_sound"]), global_position, 0.0, randf_range(0.95, 1.05))


## Something close in front of us: another car, the player, or the player's vehicle.
func _blocked() -> bool:
	if _impatient > 0.0:
		return false
	var forward := -global_transform.basis.z
	var origin := global_position
	var look := 6.0 + speed * 0.9
	var far := _strip_end(origin, forward, look)
	for car in Nearby.along(ON_WHEELS, origin, far, 1.9):
		if car != self and _ahead(origin, forward, car.global_position, look):
			return true
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		var p: Vector3 = player.vehicle.global_position if player.vehicle else player.global_position
		if _ahead(origin, forward, p, look):
			return true
	# People on the road: crossing at a zebra in the streets (the sidewalk is a step up:
	# nobody on it is in the way), and anyone at all on a road between towns, which has
	# no sidewalk and is at whatever height the land is.
	for npc in Nearby.along(&"npc", origin, far, 1.9):
		if (_on_road or npc.global_position.y < 0.1) and _ahead(origin, forward, npc.global_position, look):
			return true
	return false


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
