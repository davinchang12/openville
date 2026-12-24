extends RefCounted
## Someone with a weapon who means it: how a person (core/person.gd) fights with one. An
## officer from three stars, a gang's lookout, whoever a job puts in your way: they have
## one of these, tell it whom they are after, and ask it each frame to do the rest.
##
##   var gun := Gunman.new(self, "base.pistol", 0.5)
##   gun.foe = someone
##   if gun.fight(delta): return
##
## They are people, not turrets. Their aim is off by an angle, and the angle grows with the
## distance, with how fast you move and with how hurt they are; it takes them a moment to
## find you and a longer one to settle. They fire in bursts, reload behind something, get
## behind something real when they are shot at (whatever the level has: the place is found
## by looking, no one has marked it), go round to your side, come after you when they have
## lost sight of you, and run when they have had enough.
##
## All chance is in `dice`. Everything goes by `delta`.

const Weapon := preload("res://core/weapon.gd")
const WeaponInHand := preload("res://core/weapon_in_hand.gd")
const HitVolumes := preload("res://core/hit_volumes.gd")
const WeaponPickup := preload("res://core/weapon_pickup.gd")

## How far off they are with a steady aim at nothing much of a distance (degrees), a
## beginner and the best; and what makes it worse: each metre, each m/s of whoever they aim
## at, and being half dead.
const OFF := [4.6, 1.1]
const OFF_FAR := 1.0 / 45.0
const OFF_FAST := 0.32
const OFF_HURT := 0.8
## Just found you, or just been hit, they are this much further off, and get over it in
## SETTLE_SECONDS.
const UNSETTLED := 2.4
const SETTLE_SECONDS := 1.7
## From seeing you to the first shot (s), a beginner and the best.
const NOTICE := [0.9, 0.4]
## Between two bursts (s), and how many shots are in one.
const PAUSE := [0.45, 1.3]
const BURST := [2, 5]
const LOOK_EVERY := 0.12
const SIGHT := 80.0
## Out of sight this long, they come and look; out of sight this long, they have lost you.
const PRESS_AFTER := 2.0
const LOST_AFTER := 14.0
const RUNS_BELOW := 0.25
## Moving with the weapon up, and running for cover (m/s).
const WALK := 2.0
const RUN := 4.6
## Looking for cover: on rings this far round them (m), in so many directions, a few places
## a frame.
const RINGS := [1.6, 3.2, 5.0, 7.5, 10.0]
const DIRECTIONS := 14
const PLACES_A_FRAME := 3
const NEAREST_FIGHT := 5.0
## What is this near before them (m) is something to get behind, and then they stand this
## near to it.
const SHELTER := 1.4
const SNUG := 0.5
## Heights: eyes, a crouching chest, what a crouching one looks over.
const EYES := 1.6
const LOW_CHEST := 0.65
const HIDE := [0.9, 2.1]
const PEEK := [1.2, 2.6]

var who: Node3D
var world: Node3D
var weapon: Weapon
var hands: WeaponInHand
## 0 (never held one) to 1.
var skill := 0.5
## Whom they are after. Null: nobody, and `fight` leaves them to themselves.
var foe: Node3D:
	set(value):
		if value != foe:
			foe = value
			_unseen = 0.0
			_sees = false
			_drop_plan()
			last_seen = value.global_position if value else Vector3.INF
## Where they last saw them.
var last_seen := Vector3.INF
var dice := RandomNumberGenerator.new()
## What they are at: &"open" (standing or walking, firing), &"cover", &"to_cover", &"flank"
## or &"press".
var doing: StringName = &"open"
## May they turn and run when it goes against them?
var runs := true

var _start_health := 100.0
var _sees := false
var _look := 0.0
var _looked := false  # this frame
var _unseen := 0.0
var _seen_for := 0.0
var _unsettled := 0.0
var _pause := 0.0
var _burst := 0
var _spot := Vector3.INF
var _peek := Vector3.INF
var _up := false
var _turn := 0.0
var _think := 0.0
var _wants_cover := false
var _search := -1
var _best := {}
var _barrel := Vector3.ZERO


## `p_who` is a Person in the scene, `id` a weapon of content/base/weapons.
func _init(p_who: Node3D, id: String, p_skill := 0.5) -> void:
	who = p_who
	world = who.get_tree().get_first_node_in_group("world_root")
	skill = clampf(p_skill, 0.0, 1.0)
	weapon = Weapon.new(id)
	hands = WeaponInHand.new(who._body)
	hands.hold(id)
	_start_health = maxf(1.0, float(who.health))
	dice.randomize()


## The angle a shot of theirs may be off by (radians): the whole of what makes them
## people. `metres` to whom they aim at, who moves at `speed`; `health` of their own,
## 1 whole to 0; `settled` 0 to 1.
static func aim_error(p_skill: float, metres: float, speed: float, health: float, settled: float) -> float:
	var off := lerpf(OFF[0], OFF[1], p_skill) * (1.0 + metres * OFF_FAR) + speed * OFF_FAST * (1.2 - p_skill)
	return deg_to_rad(off * (1.0 + (1.0 - health) * OFF_HURT) * lerpf(UNSETTLED, 1.0, settled))


# --- What they are told ------------------------------------------------------------------

## A frame of the fight. True: they were moved, turned and posed, and it is not for whoever
## called to do it. False: there is no fight, or none they can see a way to (then
## `last_seen` is where to go).
func fight(delta: float) -> bool:
	if not is_instance_valid(foe) or _beaten(foe):
		foe = null
		if hands.raised:
			_stand_down()
		return false
	if weapon.tick(delta):
		weapon.fill(weapon.magazine())
	_watch(delta)
	if runs and who.health < _start_health * RUNS_BELOW and who.has_method("flee"):
		var from := foe.global_position
		foe = null
		_stand_down()
		who.flee(from)
		return false
	if weapon.loaded <= 0 and weapon.reloading <= 0.0:
		weapon.reload()
		_sound_of_reload()
		_wants_cover = doing != &"cover"
	_pause -= delta
	_turn -= delta
	_think -= delta
	if _search >= 0:
		_look_for_cover()
	elif _wants_cover and doing != &"to_cover" and doing != &"cover":
		_wants_cover = false
		_search = 0
		_best = {}
	match doing:
		&"to_cover", &"flank":
			_go(delta)
		&"cover":
			_from_cover(delta)
		_:
			if not _in_the_open(delta):
				_stand_down()
				return false
	hands.follow(delta)
	return true


## A weapon held on someone, or on a place, without a shot. For an arrest, a robbery.
func point(delta: float, where: Vector3) -> void:
	who._body.low = false
	_raise(where, delta)
	who._body.animate(0.0, delta)
	hands.follow(delta)


## They were hit: it spoils their aim, and they want something between you and them.
func felt(damage: float) -> void:
	_unsettled = 1.0
	_pause = maxf(_pause, 0.25)
	_burst = 0
	if damage > 0.0 and doing != &"cover":
		_wants_cover = true
	elif doing == &"cover":
		_up = false
		_turn = maxf(_turn, dice.randf_range(HIDE[0], HIDE[1]))


## They go down: the weapon lies where they fell, for whoever wants it.
func drop() -> void:
	if hands.held == "":
		return
	foe = null
	_stand_down()
	hands.hold("")
	WeaponPickup.lay(world, weapon.id, weapon.loaded, who.global_position + who.global_basis.x * 0.5)


## Out of their hand, or back into it, as with an officer who is off the chase.
func put_away() -> void:
	_stand_down()
	hands.hold("")


func take_out() -> void:
	hands.hold(weapon.id)


# --- Seeing ------------------------------------------------------------------------------

static func _beaten(someone: Node3D) -> bool:
	return someone.get("state") == "down" or (someone.is_in_group("player") and GameState.health <= 0.0)


func _watch(delta: float) -> void:
	_look -= delta
	_looked = _look <= 0.0
	if _looked:
		_look = LOOK_EVERY
		var saw := _sees
		_sees = _can_see(who.global_position + Vector3.UP * (1.05 if who._body.low else EYES))
		if _sees and not saw:
			_seen_for = 0.0
			_unsettled = maxf(_unsettled, 0.8)
	if _sees:
		_unseen = 0.0
		_seen_for += delta
		last_seen = foe.global_position
	else:
		_unseen += delta
	_unsettled = maxf(0.0, _unsettled - delta / SETTLE_SECONDS)


func _can_see(from: Vector3) -> bool:
	var to := HitVolumes.chest(foe)
	if from.distance_to(to) > SIGHT:
		return false
	var car: Node3D = foe.get("vehicle")
	if car == null:
		return HitVolumes.clear(world, from, to)
	# (In a car: is there nothing before the car?)
	var wall := who.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, HitVolumes.SOLID | 4))
	return wall.is_empty() or wall["collider"] == car


# --- Fighting ----------------------------------------------------------------------------

## Firing from where they stand, stepping closer or aside; or on their way to where they
## last saw you. False: there is something in the way, or they have lost you.
func _in_the_open(delta: float) -> bool:
	who._body.low = false
	if not _sees:
		if _unseen < PRESS_AFTER:
			_raise(last_seen + Vector3.UP * 1.2, delta)
			who._body.animate(0.0, delta)
			return true
		if _unseen > LOST_AFTER or last_seen == Vector3.INF:
			return false
		doing = &"press"
		if _flat(last_seen).length() < 1.0:
			_unseen = LOST_AFTER
			return false
		_raise(last_seen + Vector3.UP * 1.2, delta)
		return _step(last_seen, WALK * 1.3, delta)
	doing = &"open"
	_raise(HitVolumes.chest(foe), delta)
	if _think <= 0.0:
		_think = dice.randf_range(1.2, 2.6)
		if dice.randf() < 0.35 + 0.3 * skill:
			_wants_cover = true
		elif dice.randf() < 0.25 + 0.35 * skill:
			_plan_flank()
	var far := _flat(foe.global_position).length()
	var reach := float(weapon.def.get("range", [15.0, 40.0])[1])
	if far > minf(reach, 45.0):
		_step(foe.global_position, WALK, delta)
	elif far < NEAREST_FIGHT * 0.6:
		_step(who.global_position * 2.0 - foe.global_position, WALK * 0.8, delta)
	else:
		who._body.heading = 0.0
		who._body.animate(0.0, delta)
	_shoot()
	return true


## Down behind it, and up (or a step out) for a burst, by turns. Not worth it any more when
## you have come round it.
func _from_cover(delta: float) -> void:
	if _looked and not _up and _flat(_spot).length() < 0.2 and _can_be_hit_at(who.global_position):
		_drop_plan()
		_wants_cover = dice.randf() < 0.7
		return
	if _turn <= 0.0:
		_up = not _up and weapon.reloading <= 0.0
		_turn = dice.randf_range(PEEK[0], PEEK[1]) if _up else dice.randf_range(HIDE[0], HIDE[1])
		if _up and _unseen > PRESS_AFTER * 3.0:
			_drop_plan()  # (nobody there: go and look)
			return
	var place := _peek if _up and _peek != Vector3.INF else _spot
	who._body.low = not (_up and _peek == Vector3.INF)
	_raise(HitVolumes.chest(foe) if _sees else last_seen + Vector3.UP * 1.2, delta)
	if _flat(place).length() > 0.12:
		_step(place, WALK, delta)
	else:
		who._body.heading = 0.0
		who._body.animate(0.0, delta)
	if _up and _sees:
		_shoot()


## To cover, or round to your side, firing on the way when they see you.
func _go(delta: float) -> void:
	who._body.low = false
	_raise(HitVolumes.chest(foe) if _sees else last_seen + Vector3.UP * 1.2, delta)
	if _flat(_spot).length() < 0.2:
		if doing == &"to_cover":
			doing = &"cover"
			_up = false
			_turn = dice.randf_range(HIDE[0], HIDE[1]) * 0.6
		else:
			_drop_plan()
		return
	if not _step(_spot, RUN if doing == &"to_cover" else WALK * 1.4, delta):
		_drop_plan()
	if _sees and doing == &"flank":
		_shoot()


func _shoot() -> void:
	if _seen_for < lerpf(NOTICE[0], NOTICE[1], skill) or _pause > 0.0 or not weapon.ready() or weapon.loaded <= 0:
		return
	if _burst <= 0:
		_burst = 1 if weapon.kind() in ["shotgun", "sniper"] else dice.randi_range(BURST[0], BURST[1])
	var from := hands.muzzle()
	var chest := who.global_position + Vector3.UP * (1.0 if who._body.low else 1.35)
	if not HitVolumes.clear(world, chest, from):
		from = chest
	var to := HitVolumes.chest(foe)
	if not _way_is_free(from, to):
		_pause = 0.4  # (a friend, or a passer-by, in the line)
		return
	if not weapon.fire():
		return
	_burst -= 1
	if _burst <= 0:
		_pause = dice.randf_range(PAUSE[0], PAUSE[1])
	var fast := 0.0
	var moves: Variant = foe.get("velocity")
	var car: Node3D = foe.get("vehicle")
	if car:
		fast = absf(float(car.speed))
	elif moves is Vector3:
		fast = moves.length()
	var off := aim_error(skill, from.distance_to(to), fast, clampf(who.health / _start_health, 0.0, 1.0), 1.0 - _unsettled)
	world.get_node("Shots").fire(who, weapon.def, from, Weapon.within_cone((to - from).normalized(), off, dice), weapon.spread(0.8), dice)
	hands.kick()


## Nobody who has nothing to do with it between here and there.
func _way_is_free(from: Vector3, to: Vector3) -> bool:
	var way := to - from
	var far := way.length()
	for someone: Node3D in Nearby.along(&"npc", from, to, 0.6):
		if someone == who or someone == foe or not someone.visible or someone.get("state") == "down":
			continue
		if not HitVolumes.person(someone, from, way / far, far).is_empty():
			return false
	return true


# --- Where to be -------------------------------------------------------------------------

func _drop_plan() -> void:
	doing = &"open"
	_spot = Vector3.INF
	_peek = Vector3.INF
	_search = -1
	_up = false
	if who:
		who._body.low = false


## A few places a frame, ring by ring. Cover is where your shot would not reach a
## crouching body, and from which, standing up or with a step to the side, they reach you.
func _look_for_cover() -> void:
	for n in PLACES_A_FRAME:
		if _search >= RINGS.size() * DIRECTIONS:
			break
		var ring := int(_search / float(DIRECTIONS))
		var turn := TAU * float(_search % DIRECTIONS) / DIRECTIONS + ring * 0.4
		_search += 1
		_consider(who.global_position + Vector3(cos(turn), 0.0, sin(turn)) * float(RINGS[ring]), float(RINGS[ring]))
	var done: bool = _search >= RINGS.size() * DIRECTIONS
	if not _best.is_empty() and (done or _search % DIRECTIONS == 0):
		_spot = _best["at"]
		_peek = _best["peek"]
		doing = &"to_cover"
		_search = -1
	elif done:
		_search = -1


func _consider(at: Vector3, far: float) -> void:
	var y: float = who._footing(at)
	if is_nan(y) or absf(y - who.global_position.y) > 1.2:
		return
	at.y = y
	var from_foe := (last_seen if foe.get("vehicle") == null else foe.global_position) + Vector3.UP * EYES
	at = _up_against(at, from_foe)
	if at == Vector3.INF:
		return
	if Vector2(at.x - from_foe.x, at.z - from_foe.z).length() < NEAREST_FIGHT:
		return
	if not _hides(from_foe, at) or not _walkable(who.global_position, at):
		return
	var score := far
	var peek := Vector3.INF
	if not _open(from_foe, at + Vector3.UP * EYES):
		var aside := (at - from_foe).cross(Vector3.UP).normalized()
		for side: float in [0.9, -0.9]:
			var out := at + aside * side
			if _open(from_foe, out + Vector3.UP * 1.35) and _walkable(at, out):
				peek = out
				break
		if peek == Vector3.INF:
			return  # (a wall: safe, and no use)
		score += 1.0
	if _best.is_empty() or score < _best["score"]:
		_best = {"at": at, "peek": peek, "score": score}


## Close behind whatever stands between `at` and there, if it is near and will stay: a car
## in traffic is gone the next moment.
func _up_against(at: Vector3, from: Vector3) -> Vector3:
	var chest := at + Vector3.UP * LOW_CHEST
	var way := ((from - at) * Vector3(1, 0, 1)).normalized()
	var hit := who.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + way * SHELTER, HitVolumes.SOLID | 4))
	if hit.is_empty() or hit["collider"].is_in_group("on_wheels") or absf(float(hit["collider"].get("speed") if hit["collider"].is_in_group("vehicle") else 0.0)) > 0.1:
		return Vector3.INF
	return at + way * maxf(0.0, chest.distance_to(hit["position"]) - SNUG)


func _open(from: Vector3, to: Vector3) -> bool:
	return HitVolumes.clear(world, from, to)


## Does a crouching body at `at` have something before it, on both sides of its middle?
func _hides(from: Vector3, at: Vector3) -> bool:
	var aside := (at - from).cross(Vector3.UP).normalized() * 0.18
	return not _open(from, at + Vector3.UP * LOW_CHEST + aside) and not _open(from, at + Vector3.UP * LOW_CHEST - aside)


func _can_be_hit_at(at: Vector3) -> bool:
	return is_instance_valid(foe) and _open(HitVolumes.chest(foe) + Vector3.UP * 0.25, at + Vector3.UP * LOW_CHEST)


## Straight there, knee high and chest high, with nothing in between.
func _walkable(from: Vector3, to: Vector3) -> bool:
	return _open(from + Vector3.UP * 0.45, to + Vector3.UP * 0.45) and _open(from + Vector3.UP * 1.3, to + Vector3.UP * 1.3)


## Round to your side: somewhere they can walk to and see you from.
func _plan_flank() -> void:
	var out := (who.global_position - foe.global_position) * Vector3(1, 0, 1)
	var turn := deg_to_rad(dice.randf_range(35.0, 70.0)) * (1.0 if dice.randf() < 0.5 else -1.0)
	for side: float in [1.0, -1.0]:
		var at := foe.global_position + out.normalized().rotated(Vector3.UP, turn * side) * clampf(out.length() * 0.85, NEAREST_FIGHT, 25.0)
		var y: float = who._footing(at)
		if is_nan(y) or absf(y - who.global_position.y) > 1.2:
			continue
		at.y = y
		if _walkable(who.global_position, at) and _open(at + Vector3.UP * EYES, HitVolumes.chest(foe)):
			_spot = at
			doing = &"flank"
			return


# --- Their body --------------------------------------------------------------------------

func _flat(to: Vector3) -> Vector3:
	return (to - who.global_position) * Vector3(1, 0, 1)


## The weapon on `where`, the body turned to it: quickly, not at once.
func _raise(where: Vector3, delta: float) -> void:
	var way := where - (who.global_position + Vector3.UP * (1.0 if who._body.low else 1.4))
	if way.length() < 0.3:
		return
	way = way.normalized()
	if _barrel == Vector3.ZERO or not hands.raised:
		_barrel = -who.global_basis.z
	_barrel = _barrel.slerp(way, minf(1.0, 11.0 * delta)).normalized() if _barrel.dot(way) > -0.95 else way
	who._face(_barrel * Vector3(1, 0, 1))
	hands.aim(_barrel)


func _stand_down() -> void:
	who._body.low = false
	hands.lower()
	_barrel = Vector3.ZERO


## A step towards `to`. False: a wall, a car or water is there.
func _step(to: Vector3, speed: float, delta: float) -> bool:
	var way := _flat(to)
	var far := way.length()
	if far < 0.01:
		who._body.animate(0.0, delta)
		return true
	way /= far
	var next := who.global_position + way * minf(speed * delta, far)
	var y: float = who._footing(next)
	var ahead := who.global_position + way * minf(0.6, far)
	if is_nan(y) or absf(y - who.global_position.y) > 0.6 or not _walkable(who.global_position, ahead):
		who._body.heading = 0.0
		who._body.animate(0.0, delta)
		return false
	next.y = y
	who.global_position = next
	who._body.heading = angle_difference(who.global_rotation.y, atan2(-way.x, -way.z))
	who._body.animate(speed, delta)
	return true


func _sound_of_reload() -> void:
	Audio.play_at("sounds/gun_reload.wav", who.global_position + Vector3.UP * 1.2, -10.0, dice.randf_range(0.95, 1.05))
