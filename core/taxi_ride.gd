extends Node
## Being driven: wave down a taxi on the street, get in the back, and it takes you to the
## place you marked on your phone (or where your errand goes next). The driver keeps to the
## lanes and the lights like anyone; you look about, or press on and be there. You pay as
## you get out, by the way you came.
##
## Nobody is on their feet meanwhile: this system moves the player (player.gd `movers`).

const HEARD_FROM := 40.0     # m: a driver sees you wave from here
const WAITS := 25.0          # s it stands there for you
const START := 8             # what it costs to sit down
const PER_METRE := 0.12
const PENNILESS := 5         # with less than this nobody lets you in
## A ride you skip takes as long as it would have at this speed (m/s), by the clock.
const SKIPPED_AT := 8.0
const SEAT := 3              # behind the empty seat

var world: Node
var cab: Node3D
var riding := false
var fare := 0
var _waited := 0.0
var _from := Vector3.ZERO
var _driven := 0.0
var _asked := false
## Where the cab was a step ago (it may be gone the next one).
var _at := Transform3D()


func setup(p_world: Node) -> void:
	world = p_world
	world.player.movers.append(self)
	world.touch.buttons.append({"action": "cycle", "icon": "car", "at": Vector2(-206, -164), "size": 50.0, "when": _may_wave, "rank": 4})
	world.touch.buttons.append({"action": "cycle", "icon": "next", "at": Vector2(-206, -164), "size": 50.0, "when": func() -> bool: return riding, "rank": 1})


func may_save() -> bool:
	return not riding


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cycle"):
		if riding:
			skip()
		elif _may_wave():
			hail()


func _may_wave() -> bool:
	var player: Node3D = world.player
	return not riding and cab == null and player.vehicle == null and not player.swimming and not player.thrown and player.focus == null and _coming() != null


## The nearest free taxi that is driving toward you, or null.
func _coming() -> Node3D:
	var at: Vector3 = world.player.global_position
	var best: Node3D = null
	var least := HEARD_FROM
	for car: Node3D in Nearby.around(&"on_wheels", at, HEARD_FROM):
		if not car.def.get("fares", false) or car.locked or car.mind.fright > 0.0 or car.mind.rage > 0.0:
			continue
		var off := at - car.global_position
		var far := Vector2(off.x, off.z).length()
		var ahead := off.dot(-car.global_basis.z)
		if far < least and ahead > 1.0 and absf(off.dot(car.global_basis.x)) < 12.0:
			least = far
			best = car
	return best


## Waves: the taxi comes over to the kerb beside you. Nobody stops for someone the police
## are after.
func hail() -> bool:
	var car := _coming()
	if car == null:
		return false
	GameState.say("", Content.t("taxi_hail"))
	if world.wanted.stars > 0 or GameState.money < PENNILESS:
		return false
	cab = car
	cab.mind.called_by = world.player
	cab.takes_aboard = board
	_waited = 0.0
	return true


## In the back.
func board() -> void:
	var player: Node3D = world.player
	riding = true
	_asked = false
	_driven = 0.0
	_from = cab.global_position
	_at = cab.global_transform
	cab.mind.called_by = null
	cab.mind.holds = true
	player.get_up()
	player.focus = null
	player.velocity = Vector3.ZERO
	player._collider.disabled = true
	player._model.set_pose("drive")
	player.visible = not cab._model.seats.is_empty()
	world.camera_rig.target = cab
	Audio.play_at("sounds/thud.wav", cab.global_position, -6.0, 1.2)


func _physics_process(delta: float) -> void:
	if cab == null:
		return
	if not is_instance_valid(cab) or not cab.is_inside_tree() or not cab.is_in_group("on_wheels"):
		_out(false)  # (crashed, or somebody else took it)
		return
	if not riding:
		_waited += delta
		if _waited > WAITS or world.player.vehicle != null or world.player.global_position.distance_to(cab.global_position) > HEARD_FROM * 1.5:
			_let_go()
		return
	_driven += cab.global_position.distance_to(_at.origin)
	_at = cab.global_transform
	var goal := _goal()
	if goal == Vector3.INF:
		cab.mind.holds = true
		if not _asked:
			_asked = true
			GameState.say(Content.t("driver"), Content.t("taxi_where"))
		return
	if cab.sent_to != goal:
		cab.sent_to = goal
		cab.mind.holds = false
		cab._there = false
		cab._rethink = 0.0
	elif cab._there and _driven > 4.0:
		cab.mind.holds = true
		if cab.speed < 0.3:
			_out(true)


## Where to: the place marked on the map, or where the errand you are on goes next.
func _goal() -> Vector3:
	var route: Node = world.route
	return route.waypoint if route.waypoint != Vector3.INF else route.goal


## Sitting in the back is all there is to do. Getting out early is `interact`.
func move_player(player: Node3D, _delta: float) -> bool:
	if not riding or not is_instance_valid(cab) or not cab.is_inside_tree():
		return false
	var seat: Transform3D = cab.global_transform
	if not cab._model.seats.is_empty():
		seat = cab._model.global_transform * cab._model.seat_at(mini(SEAT, cab._model.seats.size() - 1), world._driving_side())
	player.global_position = seat.origin
	player._model.global_basis = seat.basis
	player.velocity = Vector3.ZERO
	player.focus = null
	if Input.is_action_just_pressed("interact") and _driven > 1.0:
		cab.mind.holds = true
		_out(true)
	return true


## Be there now: the cab stands where the lanes pass nearest the place, and the clock has
## moved on by what the way takes.
func skip() -> void:
	var goal := _goal()
	if not riding or goal == Vector3.INF:
		return
	var way: float = cab.lanes.metres_to(cab._under, cab.global_position, goal)
	if way == INF:
		return
	_driven += way
	var clock: Node = world.day_night
	var hour: float = clock.time_of_day + way / SKIPPED_AT * 24.0 / (clock.day_length_minutes * 60.0)
	if hour >= 24.0:
		clock.day += 1
	clock.set_time(hour)
	cab.put_on_lane(cab.lanes.nearest_lane(goal), goal)
	_at = cab.global_transform
	world.camera_rig.snap_to_target()
	_out(true)


## Out on the kerb's side, and the fare is due. (Not for a ride that ended in a crash.)
func _out(paid: bool) -> void:
	var player: Node3D = world.player
	var was_riding := riding
	if was_riding:
		_on_foot()
		var kerb := _at.basis.x * float(world._driving_side()) * 1.9
		player.global_position = _at.origin + kerb + Vector3.UP * 0.2
		player.set_facing(_at.basis.get_euler().y)
	if was_riding and paid:
		fare = mini(GameState.money, START + roundi(_driven * PER_METRE))
		GameState.try_spend(fare)
		GameState.say(Content.t("driver"), Content.t("taxi_paid", [GameState.format_money(fare)]))
	_let_go()


func _on_foot() -> void:
	var player: Node3D = world.player
	riding = false
	player._collider.disabled = false
	player._model.set_pose("stand")
	player._model.rotation = Vector3.ZERO
	player.visible = true
	world.camera_rig.target = player


## Another game is loaded: whoever was in the back is where that one has them, on foot or
## at a wheel.
func restore(_data: Dictionary) -> void:
	if riding and world.player.vehicle:
		riding = false
	elif riding:
		var facing: float = world.player.facing()
		_on_foot()
		world.player.set_facing(facing)
	_let_go()


func _let_go() -> void:
	if is_instance_valid(cab):
		cab.mind.called_by = null
		cab.mind.holds = false
		cab.sent_to = Vector3.INF
		cab.takes_aboard = Callable()
	cab = null
