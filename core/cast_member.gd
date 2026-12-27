extends "res://core/person.gd"
## Someone with a part to play: a giver, a friend who comes along, a man who would rather
## you had not come. They have a name (a file in content/regions/<region>/people/), and do
## what they are told (`stand`, `walk_to`, `follow`, `ride`, `fight`, `run_from`) where the
## people of the street do as they please. What happens to them they take as anyone does:
## hit, run over, thrown. Knocked down they stay down.
##
## They have business of their own and mind nobody else's: they do not phone the police.

const Places := preload("res://core/places.gd")
const Around := preload("res://core/around.gd")
const WayRound := preload("res://core/way_round.gd")
const CarGunner := preload("res://core/car_gunner.gd")

## Down, for good.
signal fell
## At the place they were walking to.
signal arrived
## You came up to them and spoke (while `ready_to_talk`).
signal spoken_to

const ALL := ["stand", "flee", "fight", "down", "thrown"]
## Keeping up with someone (m): nearer than the first they stand, further than the second
## they run, and further than the third, with nobody looking, they are there already.
const KEEP := Vector3(2.4, 6.0, 55.0)
const WALK := 2.0
const JOG := 4.2
const RUN := 7.4
const HIT_REACH := 1.2
const HIT_EVERY := 1.1
## A blow is seen coming this long (s): time to get out of its way.
const WARNS := 0.3
const HIT := 9.0
## Armed and with you, they fire at whoever has come for you from this near (m), and look
## round for them so often (s).
const COVERS := 40.0
const WITH_YOU := 12.0
const WAITS := 3.0
const LOOKS := 0.4
## How well they shoot (0 to 1): whoever is in your way, and whoever you brought.
const FOES_AIM := 0.35
const FRIENDS_AIM := 0.55
## With a wall, a tree or a lamp post this near before them (m) they go round it, and they
## need this much room on both sides of the way they take.
const ARMS_LENGTH := 0.4
const SHOULDER := 0.3
## How high a car is all along it (m), and the layer they are on.
const BONNET := 0.5
const CARS := 4
## Further off than this (m) the houses may not be solid: then they keep to the streets.
const SOLID := 60.0
## So many places a frame are looked at for a way round, and it does while whoever they want
## to get to is no further from where they were then than this (m).
const LOOKS_AT := 5
const STILL_THERE := 4.0
## Only if that is no further off than this: beyond, the streets know better (m).
const NEAR_BY := 40.0
## Kept from getting on for so long (s), with nobody looking, they are with whoever they
## follow. (A yard with a wall round it, that you came into over the wall.)
const STUCK := 4.0
## Into a car that stands still this near (m).
const BOARD := 7.0
## In the water their feet hang so far under it (m), as yours do (core/player.gd).
const FLOATS := 1.35

var person_id := ""
var name_text := ""
## Hits back, and is hit by whoever you bring along.
var foe := false
## Someone you may not lose or hurt without its being your problem.
var ready_to_talk := false:
	set(value):
		ready_to_talk = value
		if value:
			add_to_group("interactable")
		else:
			remove_from_group("interactable")
## Runs when they have had enough (health at or under this), instead of going down.
var gives_up_at := -1.0
var gave_up := false
## What they carry (content/base/weapons), or "" for their fists.
var weapon := ""
## The pose they stand in, where the body knows it.
var idle_pose := "stand"
## What they ride in, as yours is (core/player.gd): null on their feet.
var vehicle: Node3D:
	get:
		return _seat if riding() else null
## What they are at: "stand", "walk", "follow", "ride", "fight", "run".
var order := "stand"

var _goal := Vector3.INF
var _leader: Node3D
var _target: Node3D
var _seat: Node3D
var _place := 1  # (0 is the driver's)
## What you ride in by a timetable (core/transit.gd), for someone who gets on with you; null
## for anyone else.
var goes_along_by: Node
var _aboard := false
var _line: Array[Vector3] = []
var _footsteps: Array[Vector3] = []
var _held_up := 0.0
var _round: WayRound
## The car they are on their way to, if it is one.
var _to_car: Node3D
var _rethink := 0.0
var _pace := WALK
var _was_down := false
var _gun: RefCounted
var _gunner: CarGunner
var _looks_in := 0.0
var _waited := 0.0  # for a foe they do not see, as far from you as they go (s)
var _lands_in := 0.0
var _hit_by: Node3D


## def: their file in people/. look: what a mission has them wear instead.
func cast_as(p_person: String, def: Dictionary, look := {}) -> void:
	person_id = p_person
	name_text = Content.display_name(def)
	setup(&"pedestrian", GameState.region().get("city", {}), Vector2i.ZERO, 0, 1, (def.get("look", {}) as Dictionary).merged(look, true))
	role = &"cast"  # (nobody of the street: no fare, no one to be counted among them)
	fighter = false
	state = "stand"
	_may = {}
	for one: String in ALL:
		_may[one] = ALL
	notices = 0.0


## Put somewhere, facing the way the place does.
func place(at: Transform3D) -> void:
	global_position = at.origin
	rotation.y = at.basis.get_euler().y
	_line.clear()
	_rest()


func down() -> bool:
	return state == "down"


func display_name() -> String:
	return name_text


# --- What they are told -----------------------------------------------------------------

func stand(facing: Variant = null) -> void:
	_leave_seat()
	_put_gun_away()
	order = "stand"
	_rest()
	if facing != null:
		rotation.y = facing


func walk_to(at: Vector3, hurry := false) -> void:
	_leave_seat()
	_put_gun_away()
	order = "walk"
	_body.feeling = ""
	_goal = at
	_pace = JOG if hurry else WALK
	_line.clear()


func follow(who: Node3D) -> void:
	order = "follow"
	_body.feeling = ""
	_leader = who
	_line.clear()


## Into a car, and along with it until told otherwise (someone who follows you gets in and
## out as you do).
func ride(car: Node3D, at_the_wheel := false) -> void:
	_put_gun_away()
	if idle_pose == "swim":
		idle_pose = "stand"
	_seat = car
	if order != "follow" or at_the_wheel:
		order = "ride"
	var taken := get_tree().get_nodes_in_group("npc").filter(func(one: Node) -> bool: return one != self and one.get("_seat") == car).map(func(one: Node) -> int: return one._place)
	_place = 0 if at_the_wheel else 1
	while taken.has(_place):
		_place += 1
	visible = bool(car.def.get("rider_visible", false)) or _place < car._model.seats.size()
	_body.set_pose("stand" if not visible else "ride" if car._model.seats.is_empty() else "drive")


## The car they sit at the wheel of (one half of a job waiting for the other), or null.
func driving() -> Node3D:
	return _seat if riding() and _place == 0 else null


func fight(whom: Node3D) -> void:
	if down() or gave_up:
		return
	_leave_seat()
	order = "fight"
	_body.feeling = "angry"
	_target = whom
	_line.clear()
	_draw_on(whom)


## Their gun out, if they have one, and on someone.
func _draw_on(whom: Node3D) -> void:
	if weapon == "":
		return
	if _gun == null:
		_gun = Gunman.new(self, weapon, FOES_AIM if foe else FRIENDS_AIM)
		_gun.runs = false
	elif _gun.foe == null:
		_gun.take_out()
	_gun.foe = whom
	_gun.by = _leader if order == "follow" else null
	_gun.within = WITH_YOU * 1.4


func _put_gun_away() -> void:
	if _gun and _gun.hands.held != "":
		_gun.foe = null
		_gun.put_away()


## Down, it falls from their hand.
func _drop_gun() -> void:
	if _gun:
		_gun.drop()


## With you and armed: whoever of the other side is up and fighting is fired at, and before
## that whoever goes for them (a passer-by who was hit by a shot that went past, say).
func _covers_you(delta: float) -> bool:
	if weapon == "" or not is_instance_valid(_leader) or _flat(_leader.global_position, global_position) > COVERS:
		return false
	_looks_in -= delta
	if _looks_in <= 0.0:
		_looks_in = LOOKS
		var nearest: Node3D = _hit_by if is_instance_valid(_hit_by) and _hit_by.state == "fight" and _hit_by.get("_foe") == self else null
		for one: Node3D in get_tree().get_nodes_in_group("fair_game") if nearest == null else []:
			if one.get("order") == "fight" and one.state == "stand" and _flat(one.global_position, global_position) < COVERS \
					and (nearest == null or _flat(one.global_position, global_position) < _flat(nearest.global_position, global_position)):
				nearest = one
		if nearest:
			_draw_on(nearest)
		else:
			_put_gun_away()
	return _gun != null and _gun.foe != null and (_gun.fight(delta) or _to_a_view(delta))


## They know of him and see nothing of him, for a car or a corner: to where they do, but no
## further from you than WITH_YOU. There they wait for him, and after WAITS look for another way.
func _to_a_view(delta: float) -> bool:
	if _gun.foe == null:
		return false
	var off := _flat(_leader.global_position, global_position)
	if off > WITH_YOU * 1.4 or _flat(_leader.global_position, _gun.foe.global_position) > WITH_YOU * 2.0:
		return false
	if off > WITH_YOU or _go(_gun.foe.global_position, JOG, delta, KEEP.x):
		_tread(delta)
		_waited += delta
		if _waited > WAITS:
			_waited = 0.0
			_gun.told(_gun.foe.global_position)
	return true


func run_from(what: Vector3) -> void:
	_leave_seat()
	_put_gun_away()
	order = "run"
	_body.feeling = "afraid"
	var away := global_position - what
	away.y = 0.0
	_goal = global_position + (away.normalized() if away.length() > 0.1 else Vector3.FORWARD) * 70.0
	_pace = RUN
	_line.clear()


## From the seat they are in, out of its window (whoever comes along with you does so by
## themselves). Null: no more.
func fire_from_the_seat(whom: Node3D) -> void:
	_target = whom


func riding() -> bool:
	return is_instance_valid(_seat)


# --- What happens to them ---------------------------------------------------------------

func take_hit(damage: float, from: Node3D) -> void:
	if state == "down" or state == "thrown":
		return
	health -= damage
	Audio.play_at("sounds/punch.wav", global_position + Vector3.UP)
	if _gun:
		_gun.felt(damage)
	if _gunner:
		_gunner.felt(damage)
	if health <= 0.0:
		_drop(damage, from)
		_go_down()
	elif gives_up_at >= 0.0 and health <= gives_up_at:
		gave_up = true
		run_from(from.global_position if from else global_position)
	elif foe and from:
		fight(from)
	elif from and from.is_in_group("npc"):
		_hit_by = from
	if health > 0.0:
		_flinch(damage, from)


func _go_down() -> void:
	_leave_seat()
	state = "down"
	_drop_gun()
	_body.set_pose("down")
	_tell_down()


func _tell_down() -> void:
	if not _was_down:
		_was_down = true
		_drop_gun()
		ready_to_talk = false
		fell.emit()


func struck(velocity: Vector3, by: Node) -> void:
	if not riding():
		super(velocity, by)


## Trouble in the street is not why they are here.
func _on_crime(_kind: String, _where: Vector3, _by: Node) -> void:
	pass


func flee(_danger: Vector3) -> void:
	pass


func _get_up() -> void:
	state = "stand"
	_rest()


## Theirs is no block to walk round.
func _back_to_walking() -> void:
	state = "stand"


# --- Doing it ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if state == "thrown":
		_state_time -= delta
		_thrown(delta)
		if state == "down":
			_tell_down()
		return
	if state == "down":
		return
	if riding():
		_ride_along(delta)
		return
	if _reeling > -REELS_AGAIN and _stagger(delta):
		return
	if goes_along_by and order == "follow" and _gets_on(delta):
		return
	_punch_cool -= delta
	match order:
		"walk", "run":
			if _go(_goal, _pace, delta, 0.6):
				order = "stand"
				_rest()
				arrived.emit()
		"follow":
			if not _covers_you(delta):
				_keep_up(delta)
		"fight":
			_go_for(delta)
		_:
			_tread(delta)


## Standing about: on the ground, or upright in the water.
func _tread(delta: float) -> void:
	if _body.pose == "swim":
		_body.swim(0.0, delta, FLOATS)
	else:
		_body.animate(0.0, delta)


## On the train or the bus you are on: on their feet by the door, for as long as you ride.
func _gets_on(delta: float) -> bool:
	if goes_along_by.riding != _aboard:
		_aboard = goes_along_by.riding
		process_priority = 1 if _aboard else 0  # (after what carries them has moved)
		_line.clear()
		_footsteps.clear()
		if not _aboard:
			_come_up_to(_leader)
	if not _aboard:
		return false
	var by: Vector2i = goes_along_by.seat
	global_transform = goes_along_by.service.seat_at(goes_along_by.unit, Vector2i(by.x, -1 if by.y != -1 else -2)).orthonormalized()
	_body.animate(0.0, delta)
	return true


func _rest() -> void:
	if _body and state == "stand":
		_body.feeling = ""
		_body.set_pose(idle_pose if _body.has_pose(idle_pose) else "stand")


## Where whoever they follow has walked, so that they come round the same corners and in at
## the same doors.
func _mind_the_trail(at: Vector3) -> void:
	if _footsteps.is_empty() or _flat(_footsteps[-1], at) > 0.8:
		_footsteps.append(at)
		if _footsteps.size() > 60:
			_footsteps.pop_front()


## Nothing solid between two places, for somebody with shoulders.
func _clear(from: Vector3, to: Vector3) -> bool:
	var aside := Vector3(to.z - from.z, 0.0, from.x - to.x).normalized() * SHOULDER
	return _meets(from + aside, to + aside).is_empty() and _meets(from - aside, to - aside).is_empty()


## The first wall on the way there, or else the first car, which is lower. (But the one they are
## on their way to is nothing in the way.)
func _meets(from: Vector3, to: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.1, to + Vector3.UP * 1.1, 1))
	if not wall.is_empty():
		return wall
	var low := PhysicsRayQueryParameters3D.create(from + Vector3.UP * BONNET, to + Vector3.UP * BONNET, CARS)
	if is_instance_valid(_to_car):
		low.exclude = [(_to_car as CollisionObject3D).get_rid()]
	return space.intersect_ray(low)


## This step, or along the wall it would go into. ZERO: into a corner.
func _past_walls(step: Vector3) -> Vector3:
	for k in 2:
		var hit := _meets(global_position, global_position + step + step.normalized() * ARMS_LENGTH)
		if hit.is_empty():
			return step
		var wall := ((hit["normal"] as Vector3) * Vector3(1, 0, 1)).normalized()
		var on := step.slide(wall)
		# (Straight into it: to the left, then, rather than stand there.)
		step = on.normalized() * step.length() if on.length() > step.length() * 0.05 else wall.cross(Vector3.UP) * step.length()
	return Vector3.ZERO


func _keep_up(delta: float) -> void:
	if not is_instance_valid(_leader):
		stand()
		return
	var car: Node3D = _leader.get("vehicle")
	_to_car = car
	var at: Vector3 = car.global_position if car else _leader.global_position
	var gap := _flat(at, global_position)
	if car and gap < BOARD and absf(car.speed) < 2.0 and not car.wrecked:
		ride(car)
		return
	if _body.pose == "swim":
		_tread(delta)  # (they wait to be fished out)
		return
	if car:
		_footsteps.clear()
	else:
		_mind_the_trail(at)
	var lost := _held_up > STUCK and not Around.in_view(_leader.get_parent(), global_position + Vector3.UP, SLEEP_DISTANCE)
	if gap > KEEP.z and not _near_camera(SLEEP_DISTANCE * 0.5) or gap > KEEP.z * 3.0 or lost:
		_come_up_to(_leader)
		return
	if gap < (KEEP.x if car == null else BOARD * 0.6):
		_line.clear()
		if state != "stand":
			state = "stand"
		_face_to(at, delta)
		_body.animate(0.0, delta)
		return
	_go(at, RUN if gap > KEEP.y else (JOG if gap > KEEP.x * 1.6 else WALK), delta, KEEP.x * 0.8)


## There all at once, a few steps behind, where nobody saw how, and on your side of the wall.
func _come_up_to(who: Node3D) -> void:
	var facing: float = who.facing() if who.has_method("facing") else who.global_rotation.y
	var there := who.global_position
	for turn: float in [0.0, 0.8, -0.8, 1.6, -1.6]:
		var back := Trunks.beside(who.global_position + Vector3(0, 0, 3.0).rotated(Vector3.UP, facing + turn))
		back.y = _footing(back)
		if not is_nan(back.y) and _clear(who.global_position, back):
			there = back
			break
	global_position = there
	_held_up = 0.0
	_line.clear()
	_footsteps.clear()


func _go_for(delta: float) -> void:
	var gone: bool = not is_instance_valid(_target) or (_target.has_method("down") and _target.down()) or (_target.is_in_group("player") and GameState.health <= 0.0)
	if gone:
		stand()
		return
	var car: Node3D = _target.get("vehicle")
	_to_car = car
	var at: Vector3 = car.global_position if car else _target.global_position
	if _gun:
		_gun.foe = _target
		if _gun.fight(delta):
			return
	if _flat(at, global_position) > (HIT_REACH if car == null else 2.6):
		_lands_in = 0.0
		_go(at, JOG * 1.25, delta, HIT_REACH * 0.8)
		return
	_line.clear()
	_face_to(at, delta)
	_body.animate(0.0, delta)
	if _lands_in > 0.0:
		_lands_in -= delta
		if _lands_in <= 0.0:
			Audio.play_at("sounds/punch.wav", global_position + Vector3.UP)
			_target.take_hit(HIT, self)
	elif _punch_cool <= 0.0 and car == null:
		_punch_cool = HIT_EVERY
		_lands_in = WARNS
		_body.punch()
		if _target.has_method("blow_coming"):
			_target.blow_coming(self, WARNS)


func _face_to(at: Vector3, delta: float) -> void:
	var to := at - global_position
	if Vector2(to.x, to.z).length() > 0.3:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, 8.0 * delta))


## A step of the way to a place: straight there where that can be walked, otherwise in your
## footsteps, round what is in between (core/way_round.gd) or by the streets (core/ways.gd),
## and never into a wall. (But where a part they
## play has them walk, they walk: in at a door that is only painted, say.) True: there.
func _go(to: Vector3, pace: float, delta: float, near: float) -> bool:
	if to == Vector3.INF or _flat(to, global_position) < near:
		return true
	if _body.pose != "stand":
		_body.set_pose("stand")
	pace = _eased(pace, INF, delta)
	_rethink -= delta
	if _round and not _round.done and _round.look(LOOKS_AT):
		_rethink = 0.0
	if _line.is_empty() or _rethink <= 0.0:
		_rethink = 1.2
		_line = _way_to(to)
	while _line.size() > 1 and _flat(_line[0], global_position) < 0.7:
		_line.pop_front()
	var step := _line[0] - global_position
	step.y = 0.0
	if step.length() < 0.05:
		_line.pop_front()
		return _line.is_empty()
	var stride := step.normalized() * minf(pace * delta, step.length())
	if order != "walk":
		var kept := _past_walls(stride)
		var no_way := _round != null and _round.done and _round.line.is_empty()
		_held_up = _held_up + delta if no_way or kept.dot(stride) < stride.length_squared() * 0.3 else maxf(0.0, _held_up - delta)
		step = step if kept == stride else kept
		stride = kept
	var left := _flat(_line[0], global_position)
	var bent := Trunks.past(global_position, stride, SHOULDER, left, get_instance_id())
	if Fallen.someone:
		bent = Fallen.past(self, global_position, bent, left)
	step = step if bent == stride else bent.normalized()
	stride = bent
	var next := global_position + stride
	var y := _footing(next)
	if is_nan(y) or stride == Vector3.ZERO:
		_body.animate(0.0, delta)  # (the water's edge, a corner)
		return false
	global_position = Vector3(next.x, y, next.z)
	_face_to(global_position + step, delta)
	_body.animate(pace, delta)
	return false


func _way_to(to: Vector3) -> Array[Vector3]:
	var world: Node = get_tree().get_first_node_in_group("world_root")
	var line: Array[Vector3] = [to]
	var ways: RefCounted = world.ways_on_foot if world else null
	var way := PackedVector3Array()
	var trail: Array[Vector3] = []
	if order == "walk":
		if _flat(to, global_position) >= 22.0 and ways:
			way = ways.route(global_position, to)
	elif _flat(to, global_position) < SOLID:
		if _clear(global_position, to):
			_footsteps.clear()
			_round = null
			return line
		if order == "follow":
			# (The furthest along the trail they can get to from here.)
			for k in range(_footsteps.size() - 1, -1, -1):
				if _clear(global_position, _footsteps[k]):
					line = _footsteps.slice(k)
					line.append(to)
					return line
			trail = _footsteps
		var start := trail[0] if not trail.is_empty() else to
		if _flat(start, global_position) < NEAR_BY:
			var found := _found_round(start)
			if not found.is_empty():
				found.append_array(trail)
				found.append(to)
				return found
			if not _round.done:
				return line  # (that way meanwhile, along the wall)
		if ways:
			way = ways.route(global_position, trail[0] if not trail.is_empty() else to, _clear)
	elif ways:
		way = ways.route(global_position, to)
	if way.is_empty():
		return line
	# (Not back to a corner already passed.)
	var from := 0
	if way.size() > 1 and _flat(global_position, way[1]) < _flat(way[0], way[1]):
		from = 1
	line.clear()
	for k in range(from, way.size()):
		line.append(way[k])
	line.append_array(trail)
	line.append(to)
	return line


## What is left of the way round to there. Empty: there is none, or none yet.
func _found_round(to: Vector3) -> Array[Vector3]:
	if _round and _flat(_round.to, to) < STILL_THERE:
		for k in range(_round.line.size() - 1, -1, -1):
			if _clear(global_position, _round.line[k]):
				return _round.line.slice(k)
		if not _round.done or _flat(_round.from, global_position) < STILL_THERE:
			return []
	_round = WayRound.new(global_position, to, _clear, _footing)
	return []


func _ride_along(delta: float) -> void:
	var leader_left: bool = order == "follow" and is_instance_valid(_leader) and _leader.get("vehicle") != _seat
	if leader_left or not _seat.is_inside_tree():
		_leave_seat()
		return
	if _place == 0 and _seat.driver == get_tree().get_first_node_in_group("player"):
		ride(_seat)  # (that seat is yours: they move over)
	if _place < _seat._model.seats.size():
		global_transform = _seat._model.global_transform * _seat._model.seat_at(_place, get_tree().get_first_node_in_group("world_root")._driving_side())
	else:
		var seat := Content.vec3(_seat.def.get("seat", [0, 0, 0]))
		global_position = _seat.global_transform * (seat + Vector3(0, 0, 0.55 * _place))
		rotation.y = _seat.global_rotation.y
	if visible and CarGunner.suits(weapon):
		_fire_along(delta)


## Out of the window beside them: at whoever comes for you, if they are with you.
func _fire_along(delta: float) -> void:
	if _gunner == null or _gunner.car != _seat or _gunner.seat != _place:
		_gunner = CarGunner.new(_seat, _place, self, weapon, FOES_AIM if foe else FRIENDS_AIM)
		_gunner.health = health
	_looks_in -= delta
	if _looks_in <= 0.0:
		_looks_in = LOOKS
		_gunner.foe = _target if foe else _after_you()
	_gunner.step(delta, _body)


## The nearest of those who are after you now: on their feet, or at the wheel (then their
## car). Of the police only while they fire at you too.
func _after_you() -> Node3D:
	var nearest: Node3D = null
	var gap := COVERS
	var them: Array = get_tree().get_nodes_in_group("fair_game").filter(func(one: Node3D) -> bool: return one.get("state") == "fight" or (one.get("order") == "fight" and one.state == "stand"))
	them += Nearby.around(&"on_wheels", global_position, COVERS).filter(func(car: Node3D) -> bool: return car._crew_foe() != null)
	for one: Node3D in them:
		var far := _flat(one.global_position, global_position)
		if far < gap:
			gap = far
			nearest = one
	return nearest


func _leave_seat() -> void:
	if not riding():
		_seat = null
		return
	var car := _seat
	_seat = null
	if _gunner:
		_gunner.rest()
		_gunner = null
	visible = true
	rotation = Vector3(0, rotation.y, 0)
	_body.set_pose("stand")
	if car.is_inside_tree():
		var side: Vector3 = car.global_position - car.global_basis.x * 1.7
		var y := _footing(side)
		if is_nan(y) or Trunks.taken(side):
			side = Trunks.beside(car.global_position + car.global_basis.x * 1.7)
			y = _footing(side)
		global_position = Vector3(side.x, car.global_position.y if is_nan(y) else y, side.z)
	_line.clear()


# --- Talking to them --------------------------------------------------------------------

func can_interact(player: Node) -> bool:
	return ready_to_talk and visible and state == "stand" and player.get("vehicle") == null


func interact(player: Node) -> void:
	_face(player.global_position - global_position)
	spoken_to.emit()


## The sign on the button of a touch screen (core/touch_controls.gd).
func touch_icon() -> String:
	return "talk"
