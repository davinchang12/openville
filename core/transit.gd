extends Node
## You as a passenger of what runs to a timetable: the trains (core/railway.gd) and the
## buses (core/buses.gd), by the same rules. You get on through an open door and are given
## the seat nearest to it; stand up or sit down as you like, look about, and get off at any
## stop while the doors are open. In too much of a hurry for that, `cycle` is the next stop
## at once, with the clock moved on by what it takes; and while you wait at a stop it is the
## next one that comes.
##
## A bus driver sells you the ticket as you get on. For a train you buy one at the window of
## a station, or aboard, or not at all: then it is between you and the inspector, who comes
## through now and then. No ticket is a fine; no money for the fine, or walking off from
## it, is a matter for the police.
##
## Both services answer the same questions (`open_at`, `until`, `seat_at`, `way_off`...).
## Which one, which of its vehicles, how late it is and which seat is all there is to keep in
## a save: where that is now, the clock says.

const Passenger := preload("res://core/passenger.gd")
const Humanoid := preload("res://core/humanoid.gd")

const SERVICES: Array[String] = ["railway", "buses"]
const GETS_IN := 0.7         # s from the door to the seat
const SEEN_FROM := 11.0      # m the view is behind you
const LOOK := 0.3
## Waiting is only worth skipping if it is longer than this, and then you still see it
## come in (s).
const SHORT_WAIT := 9.0
const SEE_IT_COME := 6.0
## How often the inspector is on a stretch between two stations, how long after leaving
## (s), how fast they come through (m/s), and how long they wait for an answer (s).
const INSPECTED := 0.4
const COMES_AFTER := [5.0, 12.0]
const WALKS := 1.3
const WAITS := 5.0

var world: Node
var service: Node  # null: not aboard anything
var unit := 0
var seat := Vector2i(-1, -1)
var paid := false
## Bought at a window, for the next train.
var ticket := false
var riding := false
## How often they come (tests make sure).
var inspected := INSPECTED

var _inspector: Node3D
var _comes_in := INF
var _asked := 0.0
var _settled := 1.0
## Where you would stand if you got out here.
var _beside := Transform3D()
var _from := Transform3D()
var _stop := -1  # the one the doors were open at last
var _told := -1
var _off_next := false
var _look := 0.0
var _waits_for: Array = []  # [service, stop] of where you stand, or []
var _dice := RandomNumberGenerator.new()


func setup(p_world: Node) -> void:
	world = p_world
	process_priority = -1  # (after what you sit in has moved, before the camera)
	_dice.seed = randi()
	world.player.movers.append(self)
	GameState.taken_out.connect(func(_how: String) -> void: _let_go())
	world.touch.buttons.append({"action": "cycle", "icon": "next", "at": Vector2(-206, -164), "size": 50.0, "when": func() -> bool: return riding or may_wait(), "rank": 1})
	world.touch.buttons.append({"action": "interact", "icon": "leave", "at": Vector2(-140, -126), "size": 62.0, "when": func() -> bool: return riding, "rank": 0})


## Are you in this one?
func aboard(p_service: Node, p_unit: int) -> bool:
	return riding and service == p_service and unit == p_unit


# --- On -----------------------------------------------------------------------------------

func buy_ticket(_player: Node3D = null) -> void:
	var price: int = world.systems["railway"].fare
	if GameState.try_spend(price):
		if riding:
			paid = true
		else:
			ticket = true
		GameState.say("", Content.t("ride_ticket", [GameState.format_money(price)]))
	else:
		GameState.say("", Content.t("ride_no_money", [GameState.format_money(price)]))


## In at a door.
func board(p_service: Node, p_unit: int, door: Node3D) -> void:
	if riding:
		return
	if p_service.PAY_THE_DRIVER:
		if world.wanted.stars > 0 or not GameState.try_spend(p_service.fare):
			GameState.say(Content.t("driver"), Content.t("ride_no_money", [GameState.format_money(p_service.fare)]))
			return
		GameState.say(Content.t("driver"), Content.t("ride_paid", [p_service.bound_for(p_service.open_at(p_unit)), GameState.format_money(p_service.fare)]))
		paid = true
	else:
		paid = ticket
		ticket = false
	_sit_down(p_service, p_unit, p_service.seat_near(p_unit, door))
	_settled = 0.0
	_stop = p_service.open_at(p_unit)
	if not paid:
		GameState.notify(Content.t("ride_unpaid", [GameState.format_money(service.fare)]))


func _sit_down(p_service: Node, p_unit: int, p_seat: Vector2i) -> void:
	var player: Node3D = world.player
	service = p_service
	unit = p_unit
	seat = p_seat
	riding = true
	_told = -1
	_off_next = false
	_comes_in = INF
	_from = player.global_transform
	Passenger.get_in(player, _pose())
	player.seen_from = SEEN_FROM


func _pose() -> String:
	return "aboard" if seat.y >= 0 else "stand"


## Nobody is on their feet meanwhile: this is all that moves the player.
func move_player(player: Node3D, delta: float) -> bool:
	if not riding:
		return false
	if service.body_of(unit) == null:
		_thrown_out()
		return false
	_beside = service.way_off(unit, player.global_position)
	var there: Transform3D = service.seat_at(unit, seat)
	if _settled < 1.0:
		_settled = minf(1.0, _settled + delta / GETS_IN)
		there = Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(there.basis.get_rotation_quaternion(), _settled)), _from.origin.lerp(there.origin, smoothstep(0.0, 1.0, _settled)))
	Passenger.keep(player, there)
	if delta > 0.0 and _settled >= 1.0 and not world.phone.visible:
		if Input.is_action_just_pressed("interact"):
			_use()
		elif Input.is_action_just_pressed("jump"):
			stand_or_sit()
	return true


## Off, if the doors are open. On the way, the ticket you have not got.
func _use() -> void:
	if service.open_at(unit) >= 0:
		get_off()
	elif not paid and _inspector == null:
		buy_ticket()
	else:
		GameState.say("", Content.t("ride_next", [service.stop_name(service.next_stop(unit))]))


## To your feet, by the door, or back into a seat.
func stand_or_sit() -> void:
	var body: Node3D = service.body_of(unit)
	_from = world.player._model.global_transform
	seat = body.seat_by(body.door_nearest(world.player.global_position)) if seat.y < 0 else Vector2i(seat.x, -1)
	world.player._model.set_pose(_pose())
	_settled = 0.4


# --- On the way ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cycle"):
		if riding:
			skip()
		elif may_wait():
			wait_here()


## (The clock moves once a picture, and a train with it: you have to go with that, and not
## only with the steps of the game.)
func _process(_delta: float) -> void:
	if riding:
		move_player(world.player, 0.0)


func _physics_process(delta: float) -> void:
	_look -= delta
	if _look <= 0.0:
		_look = LOOK
		_waits_for = [] if riding or world.player.vehicle else _stop_here()
	if not riding:
		return
	var at: int = service.open_at(unit)
	if at >= 0 and at != _stop:
		_stop = at
		GameState.notify(service.stop_name(at))
		_send_away()
		if _off_next:
			get_off()
			return
	elif at < 0 and _stop >= 0 and service.next_stop(unit) != _told:
		_told = service.next_stop(unit)
		_stop = -1
		GameState.notify(Content.t("ride_next", [service.stop_name(_told)]))
		if service.INSPECTED and _dice.randf() < inspected:
			_comes_in = _dice.randf_range(COMES_AFTER[0], COMES_AFTER[1])
	if _comes_in < INF:
		_comes_in -= delta
		if _comes_in <= 0.0:
			_comes_in = INF
			_send_through()
	if _inspector:
		_inspect(delta)


## The next stop, now: the clock moves on by what it takes to get there.
func skip() -> void:
	if not riding or world.wanted.stars > 0:
		return
	_send_away()
	_comes_in = INF
	# (As late as it is: on time it might be leaving there by now, or be gone from there.)
	var stop: int = service.next_stop(unit)
	Passenger.pass_time(world.day_night, service.until(unit, stop))
	_told = stop
	world.camera_rig.snap_to_target()


func get_off() -> void:
	var player: Node3D = world.player
	var out: Transform3D = service.way_off(unit, player.global_position)
	var slipped := _inspector != null and not paid
	_let_go()
	player.global_position = out.origin
	player.set_facing(out.basis.get_euler().y)
	if slipped:
		_police()


## It crashed, or somebody drove off with it: you stand beside where it was.
func _thrown_out() -> void:
	_let_go()
	world.player.global_position = _beside.origin
	world.player.set_facing(_beside.basis.get_euler().y)


func _let_go() -> void:
	if not riding:
		return
	riding = false
	service = null
	_send_away()
	_comes_in = INF
	Passenger.get_out(world.player)
	world.player.seen_from = 0.0


# --- Waiting ------------------------------------------------------------------------------

func _stop_here() -> Array:
	for called in SERVICES:
		var one: Node = world.systems.get(called)
		var stop: int = one.stop_near(world.player.global_position) if one else -1
		if stop >= 0:
			return [one, stop]
	return []


func may_wait() -> bool:
	var player: Node3D = world.player
	return not riding and not _waits_for.is_empty() and player.vehicle == null and player.focus == null and not player.busy and not player.crouching and world.wanted.stars == 0


## Until the next one is about to come in.
func wait_here() -> void:
	var from: Node = _waits_for[0]
	var next: Dictionary = from.next_at(_waits_for[1])
	if next["wait"] < SHORT_WAIT:
		GameState.say("", Content.t("ride_coming"))
		return
	from.on_time(next["unit"])
	Passenger.pass_time(world.day_night, next["wait"] - SEE_IT_COME)


# --- Tickets, please ----------------------------------------------------------------------

func _send_through() -> void:
	var body: Node3D = service.body_of(unit)
	if seat.x < 0 or service.until(unit, service.next_stop(unit)) < 16.0:
		return
	_inspector = Humanoid.new()
	_inspector.configure("navy", "dark", "skin_medium")
	_inspector.cap = "navy"
	body.cars[seat.x].add_child(_inspector)
	var you := _you_in_the_car()
	_inspector.position = Vector3(0, 0.82, 4.6 if you.z < 0.0 else -4.6)
	_asked = 0.0


func _you_in_the_car() -> Vector3:
	var body: Node3D = service.body_of(unit)
	return body.cars[seat.x].global_transform.affine_inverse() * world.player.global_position


func _inspect(delta: float) -> void:
	var to := _you_in_the_car().z - _inspector.position.z
	var there := absf(to) < 1.0
	if not there and _asked == 0.0:
		_inspector.position.z += signf(to) * WALKS * delta
		_inspector.rotation.y = PI if to > 0.0 else 0.0
		_inspector.animate(WALKS, delta)
		return
	_inspector.animate(0.0, delta)
	if _asked == 0.0:
		GameState.say(Content.t("inspector"), Content.t("inspector_ticket"))
	_asked += delta
	if _asked < (1.6 if paid else WAITS):
		return
	if paid:
		GameState.say(Content.t("inspector"), Content.t("inspector_thanks"))
	elif GameState.try_spend(service.fine):
		paid = true
		GameState.say(Content.t("inspector"), Content.t("inspector_fine", [GameState.format_money(service.fine)]))
	else:
		_off_next = true
		GameState.say(Content.t("inspector"), Content.t("inspector_police"))
		_police()
	_send_away()


func _send_away() -> void:
	if is_instance_valid(_inspector):
		_inspector.queue_free()
	_inspector = null


func _police() -> void:
	world.wanted.caught("fare_dodging", world.player.global_position)


# --- Kept ---------------------------------------------------------------------------------

func save() -> Dictionary:
	if not riding:
		return {"ticket": true} if ticket else {}
	return {"service": SERVICES.filter(func(called: String) -> bool: return world.systems[called] == service)[0],
		"unit": unit, "seat": [seat.x, seat.y], "paid": paid, "late": service.late[unit]}


## Back into the same seat, wherever the clock has that by now.
func restore(data: Dictionary) -> void:
	_let_go()
	ticket = bool(data.get("ticket", false))
	var from: Node = world.systems.get(String(data.get("service", "")))
	var kept: Variant = data.get("seat")
	if from == null or world.player.vehicle or not from.has_unit(int(data.get("unit", -1))) or not (kept is Array and kept.size() == 2):
		return
	from.late[int(data["unit"])] = clampf(float(data.get("late", 0.0)), -600.0, 600.0)
	_sit_down(from, int(data["unit"]), Vector2i(int(kept[0]), int(kept[1])))
	paid = bool(data.get("paid", false))
	_stop = from.open_at(unit)
	move_player(world.player, 0.0)
	world.camera_rig.snap_to_target()
