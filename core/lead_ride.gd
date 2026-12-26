extends Node
## Being driven by the other one of the two you can be (core/leads.gd): you ask on the phone,
## they take the wheel of the car you came in and you sit beside them. They drive to the place
## marked on your map, by the lanes and the lights, and wait at the kerb while there is none.
## Get out when it stands; change over, and you have the wheel.
##
## On the road it is a car of the traffic (core/mission_car.gd) that looks like yours; yours
## is out of the way meanwhile, with what is broken on it and what is in its tank, and stands
## where that one stopped when the ride is over.

const MissionCar := preload("res://core/mission_car.gd")

const PACE := 13.0
## No further than this from a lane is on the road (m).
const ON_ROAD := 11.0
## You sit beside them.
const SEAT := 1
## The last car you drove counts while it is this near (m).
const YOURS_WITHIN := 40.0

var world: Node
## The one on the road, and the one it stands for.
var on_road: Node3D
var car: Node3D

var _last: Node3D
var _at := Transform3D()
var _asked := false
var _wants_out := false
var _goal := Vector3.INF


func setup(p_world: Node) -> void:
	world = p_world
	world.player.movers.append(self)
	world.touch.buttons.append({"action": "interact", "icon": "leave", "at": Vector2(-140, -126), "size": 60.0, "rank": 0, "when": on})


func on() -> bool:
	return car != null


func may_save() -> bool:
	return not on()


## The car you came in, if it is about: null otherwise.
func last_car() -> Node3D:
	if world.player.vehicle:
		return world.player.vehicle
	if is_instance_valid(_last) and _last.is_inside_tree() and _last.driver == null and _last.global_position.distance_to(world.player.global_position) < YOURS_WITHIN:
		return _last
	return null


## On wheels, with a seat for each of you, whole, and on a road.
func can_drive(what: Node3D) -> bool:
	if what == null or what.water or what.def.get("air", false) or what.wrecked or what.sunk or what.handling == null or what._model.seats.size() < 2:
		return false
	var lane: int = world.lanes.nearest_lane(what.global_position)
	if lane < 0:
		return false
	var on_lane: Vector3 = world.lanes.point_at(lane, world.lanes.along(lane, what.global_position))
	return Vector2(on_lane.x - what.global_position.x, on_lane.z - what.global_position.z).length() < ON_ROAD


## They take the wheel. False, and they say so, where nobody could drive off.
func begin() -> bool:
	var company: Node = world.systems["company"]
	var friend: Node3D = company.friend
	var what := last_car()
	if on() or friend == null or company.who == "" or not can_drive(what) or friend.global_position.distance_to(what.global_position) > YOURS_WITHIN:
		GameState.notify(Content.t("lead_no_road"))
		return false
	if world.phone.visible:
		world.phone.toggle()
	var player: Node3D = world.player
	if player.vehicle:
		player.exit_vehicle()
	company.come_along()
	friend.stand()
	friend.visible = false
	friend.process_mode = Node.PROCESS_MODE_DISABLED
	friend.remove_from_group("npc")  # (at the wheel, and not where they stood: they would wait for themselves to step out of the road)
	car = what
	_at = car.global_transform
	var speed: float = maxf(0.0, car.speed)
	on_road = MissionCar.on_the_road(world, car.vehicle_id, _at.origin, PACE, car.paint)
	on_road.plate = car.plate
	on_road.driver["look"] = world.systems["leads"].look_of(company.who)
	on_road.driver["fighter"] = false
	on_road.global_transform = Transform3D(Basis(Vector3.UP, _at.basis.get_euler().y), Vector3(_at.origin.x, on_road.global_position.y, _at.origin.z))
	on_road.speed = speed
	world.systems["leads"].hide_car(car, true)
	_asked = false
	_wants_out = false
	_goal = Vector3.INF
	player.get_up()
	player.focus = null
	player.velocity = Vector3.ZERO
	player._collider.disabled = true
	player._model.set_pose("drive")
	world.camera_rig.target = on_road
	Audio.play_at("sounds/thud.wav", _at.origin, -6.0, 1.2)
	return true


func _where_to() -> Vector3:
	return world.route.waypoint if world.route.waypoint != Vector3.INF else world.route.goal


func _physics_process(_delta: float) -> void:
	if world.player.vehicle:
		_last = world.player.vehicle
	if not on():
		return
	if not is_instance_valid(on_road) or not on_road.is_inside_tree() or not on_road.is_in_group("on_wheels"):
		_crashed()
		return
	_at = on_road.global_transform
	if _wants_out:
		on_road.wait_here()
		if on_road.speed < 0.4:
			stop(false)
		return
	var goal := _where_to()
	if goal == Vector3.INF:
		on_road.wait_here()
		if not _asked:
			_asked = true
			_say("lead_where_to")
	elif goal != _goal:
		_asked = false
		on_road.drive_to(goal, PACE)
	elif on_road.there and not _asked:
		_asked = true
		_say("lead_there")
	_goal = goal


func _say(line: String) -> void:
	GameState.say(world.systems["leads"].name_of(world.systems["company"].who), Content.t(line))


## Sitting beside them is all there is to do; getting out is `interact`, once it stands.
func move_player(player: Node3D, _delta: float) -> bool:
	if not on() or not is_instance_valid(on_road) or not on_road.is_inside_tree():
		return false
	var seat: Transform3D = on_road._model.global_transform * on_road._model.seat_at(SEAT, world._driving_side())
	player.global_position = seat.origin
	player._model.global_basis = seat.basis
	player.velocity = Vector3.ZERO
	player.focus = null
	if Input.is_action_just_pressed("interact"):
		_wants_out = true
	return true


func let_go() -> void:
	pass


## It came off the road: what it hit has hurt the car, and the two of you get out beside it.
func _crashed() -> void:
	var wreck: Variant = on_road.became if is_instance_valid(on_road) else null
	if is_instance_valid(wreck):
		_at = wreck.global_transform
		car.set_condition(minf(car.health, wreck.health))
		wreck.get_parent().remove_child(wreck)
		wreck.queue_free()
	on_road = null
	stop(false)


## The ride is over: your car stands where the other one was, going as fast if you are to have
## its wheel (`at_wheel`), and otherwise the two of you are out beside it.
func stop(at_wheel: bool) -> void:
	if not on():
		return
	var player: Node3D = world.player
	var company: Node = world.systems["company"]
	var speed := 0.0
	if is_instance_valid(on_road):
		speed = on_road.speed
		if on_road.is_inside_tree():
			on_road.get_parent().remove_child(on_road)
		on_road.queue_free()
	on_road = null
	var yours := car
	car = null
	var leads: Node = world.systems["leads"]
	leads.put_car(yours, _at)
	_on_foot()
	if at_wheel and not yours.wrecked:
		player.enter_vehicle(yours)
		yours.speed = speed
	else:
		player.global_position = _at.origin + _at.basis.x * float(world._driving_side()) * (yours.hull.size.x * 0.5 + 1.0) + Vector3.UP * 0.2
		player.set_facing(_at.basis.get_euler().y)
	var friend: Node3D = company.friend
	if is_instance_valid(friend):
		friend.process_mode = Node.PROCESS_MODE_INHERIT
		friend.visible = true
		friend.add_to_group("npc")
		friend.place(Transform3D(_at.basis, _at.origin - _at.basis.x * float(world._driving_side()) * (yours.hull.size.x * 0.5 + 0.9)))
		friend.follow(player)
		if at_wheel and player.vehicle:
			friend.ride(yours)


func _on_foot() -> void:
	var player: Node3D = world.player
	player._collider.disabled = false
	player._model.set_pose("stand")
	player._model.rotation = Vector3.ZERO
	player.visible = true
	world.camera_rig.target = player


## Another game: whoever was driven is where that one has them.
func restore(_data: Dictionary) -> void:
	if is_instance_valid(on_road):
		if on_road.is_inside_tree():
			on_road.get_parent().remove_child(on_road)
		on_road.queue_free()
	var was := on()
	on_road = null
	car = null
	_last = null
	if was and world.player.vehicle == null:
		var facing: float = world.player.facing()
		_on_foot()
		world.player.set_facing(facing)
