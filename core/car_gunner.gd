extends RefCounted
## Someone in a seat who fires out of the window: an officer beside the one who drives, one
## of a gang that comes after you, whoever rides along with you. They are the people of
## core/gunman.gd sitting down: their aim is off by the same angles, they need as long to
## find you, their first goes past you too, they fire in bursts. What a seat adds is where
## they can point at all (core/car_window.gd) and that everything moves.
##
##   var gunner := CarGunner.new(car, 1, car, "base.pistol", 0.3)
##   gunner.foe = someone
##   gunner.step(delta, body)      each step; body: who is drawn in that seat, or null

const Weapon := preload("res://core/weapon.gd")
const WeaponInHand := preload("res://core/weapon_in_hand.gd")
const HitVolumes := preload("res://core/hit_volumes.gd")
const CarWindow := preload("res://core/car_window.gd")
const Gunman := preload("res://core/gunman.gd")
const Screen := preload("res://core/screen.gd")

const LOOK_EVERY := 0.15
## No further off than this do they fire out of a moving car (m), and between two bursts
## they wait this much longer than someone on their feet.
const REACH := 48.0
const PAUSE := [1.4, 3.0]
const BURST := [2, 3]
## The speed of the car they sit in counts for this much of the speed of whoever they aim
## at: it shakes.
const SHAKES := 0.3
## However near, a shot goes this far wide of the middle (m).
const WIDE := 0.5
## With several cars round you one of them fires at a time: the next burst at you from a seat
## comes this long after the last (s), whoever's it is.
const TAKE_TURNS := 2.2
## They look back at what they do and not at you once it has been out of sight this long (s).
const LOSES := 2.5

var car: Node3D
var seat := 1
## Whose shots these are: their own node, or the car.
var who: Node3D
var weapon: Weapon
var skill := 0.3
var health := 100.0
var dice := RandomNumberGenerator.new()
var hands: WeaponInHand
## Until which physics frame nobody else begins a burst at you.
static var _your_turn := 0
## The weapon is out of the window now.
var out := false
var foe: Node3D:
	set(value):
		if value != foe:
			foe = value
			_sees = false
			_unseen = LOSES
			_seen_for = 0.0
var _world: Node3D
var _side := 1.0
var _look := 0.0
var _sees := false
var _unseen := LOSES
var _seen_for := 0.0
var _unsettled := 1.0
var _pause := 0.0
var _burst := 0
var _barrel := Vector3.ZERO
var _at_you := -(1 << 30)  # the physics frame of their last shot at you
var _arm := -1


func _init(p_car: Node3D, p_seat: int, p_who: Node3D, id: String, p_skill := 0.3) -> void:
	car = p_car
	seat = p_seat
	who = p_who
	skill = p_skill
	weapon = Weapon.new(id)
	_world = car.get_tree().get_first_node_in_group("world_root")
	_side = _world._driving_side()
	dice.seed = randi()


## Can someone with this fire it with one hand, out of a window?
static func suits(id: String) -> bool:
	return bool(Content.weapons.get(id, {}).get("one_handed", false)) and Content.weapons[id].has("magazine")


func down() -> bool:
	return health <= 0.0


## Hit: it spoils their aim, or ends it.
func felt(harm: float) -> void:
	health -= harm
	_unsettled = 1.0
	_burst = 0
	_pause = maxf(_pause, 0.5)
	if down():
		rest()


## The weapon in, and nobody after it.
func rest() -> void:
	foe = null
	_bring_in()


func _bring_in() -> void:
	out = false
	_barrel = Vector3.ZERO
	_arm = -1
	if hands and is_instance_valid(hands.body):
		hands.hold("")


## One step. True: they have it out of the window.
func step(delta: float, body: Node3D) -> bool:
	if not is_instance_valid(foe) or not foe.is_inside_tree() or Gunman._beaten(foe) or down():
		if out:
			_bring_in()
		return false
	if weapon.tick(delta):
		weapon.fill(weapon.magazine())
	_pause -= delta
	_unsettled = maxf(0.0, _unsettled - delta / Gunman.SETTLE_SECONDS)
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY
		var saw := _sees
		_sees = can_see()
		if _sees and not saw:
			_seen_for = 0.0
			_unsettled = maxf(_unsettled, 0.8)
	_unseen = 0.0 if _sees else _unseen + delta
	if _sees:
		_seen_for += delta
	if _unseen > LOSES:
		if out:
			_bring_in()
		return false
	var way := (HitVolumes.chest(foe) - eyes()).normalized()
	if _barrel == Vector3.ZERO:
		_barrel = way
	_barrel = _barrel.slerp(way, minf(1.0, 9.0 * delta)).normalized() if _barrel.dot(way) > -0.95 else way
	var window := CarWindow.out(car, seat, _barrel, _side, _arm)
	out = window["open"]
	if not out:
		_bring_in()
		return false
	_arm = window["arm"]
	_hold(body, window, delta)
	if weapon.loaded <= 0:
		weapon.reload()
	else:
		_shoot(window)
	return true


func eyes() -> Vector3:
	return car._model.global_transform * CarWindow.head_at(car, seat, _side)


## Is there nothing between them and whoever they are after, but the glass of two cars?
func can_see() -> bool:
	var from := eyes()
	var to := HitVolumes.chest(foe)
	if from.distance_to(to) > REACH:
		return false
	var ray := PhysicsRayQueryParameters3D.create(from, to, HitVolumes.SOLID | 4, [car.get_rid()])
	var wall := car.get_world_3d().direct_space_state.intersect_ray(ray)
	var sits_in: Node3D = foe.get("vehicle")
	return wall.is_empty() or wall["collider"] == foe or (sits_in != null and wall["collider"] == sits_in)


func _hold(body: Node3D, window: Dictionary, delta: float) -> void:
	if body == null:
		return
	if hands == null or hands.body != body:
		hands = WeaponInHand.new(body)
	hands.hold(weapon.id, weapon.fitted)
	hands.reach_out(_barrel, window["arm"], window["palm"])
	hands.follow(delta)


func _shoot(window: Dictionary) -> void:
	if _seen_for < lerpf(Gunman.NOTICE[0], Gunman.NOTICE[1], skill) or _pause > 0.0 or not _sees or not weapon.ready():
		return
	var at_you := foe.is_in_group("player")
	var now := Engine.get_physics_frames()
	if _burst <= 0:
		if at_you and now < _your_turn:
			return
		_burst = dice.randi_range(BURST[0], BURST[1])
		if at_you:
			_your_turn = now + int(TAKE_TURNS * Screen.steps)
	var from: Vector3 = window["from"]
	var to := HitVolumes.chest(foe)
	var mates := _with_them()
	if not Gunman.nobody_between(from, to, [who, foe] + mates) or not _nothing_between(from, to):
		_pause = 0.4
		return
	if not weapon.fire():
		return
	_burst -= 1
	if _burst <= 0:
		_pause = dice.randf_range(PAUSE[0], PAUSE[1])
	if window["glass"] != &"":
		car.break_glass()
	var fast := absf(float(car.speed)) * SHAKES + (Gunman.pace_of(foe) - _going()).length() * 0.5
	var off := Gunman.aim_error(skill, from.distance_to(to), fast, clampf(health / 100.0, 0.0, 1.0), 1.0 - _unsettled)
	off = maxf(off, atan(WIDE / maxf(from.distance_to(to), 1.0)))
	var way := Weapon.within_cone((to - from).normalized(), off, dice)
	var wide := weapon.spread_of_theirs(0.6)
	if Gunman.warns(foe, _at_you):
		way = Gunman.over_head(from, to, wide)
		Gunman.hear_it_pass(from, way, to)
	if at_you:
		_at_you = now
	_world.get_node("Shots").fire(who, weapon.def, from, way, wide, dice, mates)
	if hands and is_instance_valid(hands.body):
		hands.kick()


## Nobody else's car, and no other of theirs, in the line.
func _nothing_between(from: Vector3, to: Vector3) -> bool:
	var hit := HitVolumes.ray(_world, from, to, [who, car, foe, foe.get("vehicle")] + aboard())
	return hit.is_empty() or hit["who"] == null


## What a shot of theirs that goes wide does nothing to: their own car, whoever is in it,
## and the other cars that are after the same one.
func _with_them() -> Array:
	var all: Array = [car] + aboard()
	if car.is_in_group("on_wheels"):
		all += Nearby.around(&"on_wheels", car.global_position, REACH).filter(func(one: Node3D) -> bool: return one != foe and one._chasing() and one.police == car.police)
	return all


func _going() -> Vector3:
	return -car.global_basis.z * float(car.speed)


## Whoever else sits in the same car with a node of their own.
func aboard() -> Array:
	return riders_of(car)


static func riders_of(p_car: Node3D) -> Array:
	return Nearby.around(&"npc", p_car.global_position, 4.0).filter(func(one: Node3D) -> bool: return one.get("vehicle") == p_car)
