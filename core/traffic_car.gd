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

## Patrol cars: drive with traffic; while the player is wanted they chase along the
## streets (lights flashing, siren on, through red lights), and close to the player they
## stop and two officers get out.
var police := false
var state := "walk"  # "walk" (patrol) or "chase"; read by the wanted level like an officer
var _wanted: Node
var _deploy_cool := 0.0
var _parked := 0.0
var _siren: AudioStreamPlayer3D
var _flashers: Array[MeshInstance3D] = []
var _flash_time := 0.0
var _ran_reds_before := false
const CHASE_CRUISE := 15.0
## How many of a lane's points are planned at a time.
const AHEAD := 6
const DEPLOY_RANGE := 18.0
const DEPLOY_EVERY := 20.0
var _reach := AABB()
var _reach_radius := 0.0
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
	var model := Content.build_model(def.get("model", {}))
	add_child(model)
	lights = VehicleLights.new()
	lights.setup(model, def)
	model.add_child(lights)
	var bounds: AABB = model.get_meta("aabb")
	_reach = VehicleStrike.reach(bounds)
	_reach_radius = VehicleStrike.radius(_reach)
	var shape := BoxShape3D.new()
	shape.size = bounds.size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = bounds.get_center()
	add_child(collider)
	if def.get("rider_visible", false):
		var rider := Humanoid.new()
		rider.configure(["red", "navy", "white", "green"][randi() % 4], "denim", "skin_tan")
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
	_ran_reds_before = runs_reds
	add_to_group("police")
	_wanted = get_tree().get_first_node_in_group("wanted") if is_inside_tree() else null
	if def.has("siren_sound"):
		_siren = Audio.loop_player(String(def["siren_sound"]), -4.0, 90.0)
		add_child(_siren)
	# Bright copies of the light bar, flashed in turn during a chase.
	for x in [-0.28, 0.28]:
		var flash := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.52, 0.16, 0.28)
		flash.mesh = box
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.15, 0.1) if x < 0 else Color(0.2, 0.4, 1.0)
		flash.material_override = mat
		flash.position = Vector3(x, 1.6, 0.15)
		flash.visible = false
		add_child(flash)
		_flashers.append(flash)


func look_at_direction(dir: Vector3) -> void:
	if dir.length() > 0.01:
		rotation.y = atan2(-dir.x, -dir.z)


func display_name() -> String:
	return Content.display_name(def)


func can_interact(_player: Node) -> bool:
	return true


## The player takes the car: it becomes a normal drivable vehicle.
func interact(player: Node) -> void:
	var world := get_tree().get_first_node_in_group("world_root")
	GameState.say(Content.t("driver"), Content.t("carjacked"))
	GameState.report_crime("carjack_cop" if police else "carjack", global_position, player)
	# Leave the world before the replacement appears: for one physics step the two would
	# overlap, and the drivable car could be pushed down through the road.
	var spot := global_transform
	remove_from_group(ON_WHEELS)
	remove_from_group(traffic.CARS)
	remove_from_group("interactable")
	get_parent().remove_child(self)
	queue_free()
	var taken: Node3D = world.spawn_taken_vehicle(vehicle_id, spot.origin, spot.basis.get_euler().y)
	if taken:
		player.enter_vehicle(taken)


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
		var whose: Node = traffic if lanes.kinds[_lane] == traffic.DRIVES or traffic.beyond == null else traffic.beyond
		var next: int = whose.next_lane(_lane, global_position, _wanted.target() if _chasing() else Vector3.INF, police)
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


## Patrol car duties before driving. Returns true while parked (officers out).
func _patrol(delta: float) -> bool:
	if _wanted == null:
		_wanted = get_tree().get_first_node_in_group("wanted")
	var chasing := _chasing()
	var was := state
	state = "chase" if chasing else "walk"
	if state != was:
		# The route already planned stays; from the next junction on it heads for the player.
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
	if not chasing:
		return false
	_flash_time += delta
	var lit := int(_flash_time * 4.0) % 2
	_flashers[0].visible = lit == 0
	_flashers[1].visible = lit == 1
	_deploy_cool -= delta
	if _parked > 0.0:
		_parked -= delta
		speed = move_toward(speed, 0.0, 14.0 * delta)
		return true
	var gap := global_position.distance_to(_wanted.player_position())
	if gap < DEPLOY_RANGE and _deploy_cool <= 0.0 and _wanted.seen:
		_deploy_cool = DEPLOY_EVERY
		_parked = 6.0
		var world := get_tree().get_first_node_in_group("world_root")
		var right := global_transform.basis.x
		for k in 2:
			world.spawn_cop_at(global_position + right * (1.6 if k == 0 else -1.6) + global_transform.basis.z * (0.8 - k * 1.6))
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
	if police and _patrol(delta):
		return
	if _waypoints.size() < 3:
		_plan_next()
		if _waypoints.is_empty():
			return  # (taken off the road)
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

	var target_speed := CHASE_CRUISE if _chasing() else cruise
	if _turning[0] or (_turning.size() > 1 and _turning[1] and to_target.length() < 10.0):
		target_speed = minf(target_speed, 6.0 if _chasing() else 4.5)
	var stop_at := INF
	if _red_light_ahead(to_target.length()):
		# Roll up to the stop line and wait there.
		target_speed = minf(target_speed, sqrt(2.0 * 3.0 * maxf(0.0, to_target.length() - 1.0)))
		stop_at = to_target.length()
	if _blocked():
		target_speed = 0.0
		if _chasing():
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

	var rate := 10.0 if target_speed < speed - 1.0 else 3.5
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
	# Pedestrians on the road (crossing at a zebra).
	for npc in Nearby.along(&"npc", origin, far, 1.9):
		if npc.global_position.y < 0.1 and _ahead(origin, forward, npc.global_position, look):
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
