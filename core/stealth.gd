extends Node
## Being heard and being seen, and what can be done with neither. How far your steps carry
## goes by your pace and what is under them (`noise`), and whoever is within that is asked
## to listen (`hear`). Crouched, an officer has to be nearer to notice you, and nearer still
## where no lamp reaches (`noticed`, read by core/wanted.gd). From behind, someone who has not
## noticed can be put to sleep without a sound. And a whistle is for whoever should come and
## look.
##
## Whoever can hear answers one call:
##     hear(where: Vector3)     a sound from there that is worth a look

const PierBuilder := preload("res://core/pier_builder.gd")
const Screen := preload("res://core/screen.gd")

## How far steps carry on a hard street (m): standing, crouched, walking, running, and
## sliding or rolling.
const STILL := 0.0
const CROUCHED := 1.6
const WALKING := 5.0
const RUNNING := 13.0
const TUMBLING := 11.0
## And what the ground makes of it.
const ON_PLANKS := 1.25
const ON_GRASS := 0.6
const IN_WATER := 1.4
const IN_RAIN := 0.65  # (at its heaviest: rain covers it)
## Listening is asked for this often (s), and the same person not again before a while.
const EVERY := 0.4
const AGAIN := 3.0

## Crouched: how near an officer notices you whichever way they face (m), and the share of
## their sight that is left; in the dark of night less, except near a lamp.
const NEAR_CROUCHED := 1.1
const SEEN_CROUCHED := 0.6
const SEEN_IN_THE_DARK := 0.4
const LAMP := 9.0

## From behind: within this (m), and their back turned this far (cosine).
const REACH := 1.5
const BEHIND := -0.35
const HOLD_SECONDS := 1.5
const WHISTLE := 16.0

## How far off you are heard now (m).
var noise := 0.0

var _world: Node
var _player: CharacterBody3D
var _heard_in := -1  # the picture `noise` was last worked out in
var _listen := 0.0
var _told := {}  # who has been asked to listen, and when
var _now := 0.0
var _victim: Node3D
var _held := 0.0


func setup(world: Node) -> void:
	_world = world
	_player = world.player
	_player.movers.append(self)
	world.touch.buttons.append({"action": "crouch", "icon": "crouch", "at": Vector2(-222, -38), "size": 50.0, "when": _may_crouch})
	world.touch.buttons.append({"action": "cycle", "icon": "whistle", "at": Vector2(-206, -164), "size": 50.0, "when": _may_whistle})


func _may_crouch() -> bool:
	return not _player.busy and not _player.thrown


func _may_whistle() -> bool:
	return _player.crouching and _player.focus == null


func _physics_process(delta: float) -> void:
	_now += delta
	if not Screen.sparing or Engine.get_process_frames() != _heard_in:
		_heard_in = Engine.get_process_frames()
		noise = carries()  # (once a picture will do, however many steps it takes)
	_listen -= delta
	if _listen <= 0.0:
		_listen = EVERY
		if noise > WALKING:
			tell(_player.global_position, noise)


## How far the player's own steps carry just now (m).
func carries() -> float:
	if _player.vehicle or _player.thrown or _player.busy:
		return STILL
	var speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	if _player.sliding > 0.0 or _player.rolling > 0.0:
		return TUMBLING * _ground()
	if speed < 0.4 or not (_player.is_on_floor() or _player.swimming):
		return STILL
	var pace := CROUCHED if _player.crouching else RUNNING if speed > _player.WALK_SPEED + 1.0 else WALKING
	var skills: Node = _world.systems.get("skills")
	return pace * _ground() * (lerpf(1.0, skills.STEPS_LEAST, skills.share(&"stealth")) if skills else 1.0)


func _ground() -> float:
	var at := _player.global_position
	var share := 1.0
	if _player.water_depth() > 0.05:
		share = IN_WATER
	elif _world.pier and absf(at.y - PierBuilder.deck_height(_world.pier, at.x, at.z)) < 0.3:
		share = ON_PLANKS
	elif _world.world_gen and not _world.world_gen.in_city(at.x, at.z) and _world.world_gen.road_distance(at.x, at.z) > 6.0:
		share = ON_GRASS
	return share * lerpf(1.0, IN_RAIN, clampf(_world.weather._rain, 0.0, 1.0))


## Whoever is within `far` of a sound and can hear, hears it (and not again for a while).
## `called`: a sound made to be heard, not just steps.
func tell(where: Vector3, far: float, called := false) -> int:
	var heard := 0
	var wildlife: Node = _world.systems.get("wildlife")
	if wildlife and called:
		wildlife.heard(where, far)
	for someone: Node3D in Nearby.around(&"npc", where, far):
		if not someone.has_method("hear") or someone.global_position.distance_to(where) > far:
			continue
		if _told.has(someone) and _now - _told[someone] < AGAIN:
			continue
		if _told.size() > 64:
			_told.clear()
		_told[someone] = _now
		someone.hear(where, called)
		heard += 1
	return heard


## For an officer looking for someone at `where`: how near they notice them whichever way they
## face, and what share of their sight is left. (Vector2(near, 1.0) for anyone but the player,
## and for the player on their feet.)
func noticed(where: Vector3, near: float) -> Vector2:
	if not _player.crouching or _player.vehicle or where.distance_to(_player.global_position) > 0.5:
		return Vector2(near, 1.0)
	return Vector2(minf(near, NEAR_CROUCHED), lerpf(SEEN_CROUCHED, SEEN_CROUCHED if Materials.lamp_near(where, LAMP) else SEEN_IN_THE_DARK, Materials.night))


# --- What can be done with it --------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cycle") and _may_whistle() and not _player.vehicle:
		whistle()


func whistle() -> int:
	Audio.play_at("sounds/whistle.wav", _player.global_position + Vector3.UP, -6.0, randf_range(0.96, 1.04))
	_told.clear()  # (it is made to be heard)
	return tell(_player.global_position, WHISTLE, true)


## Someone with their back to you, near enough and unaware: who a quiet arm would take.
func within_reach() -> Node3D:
	if _player.vehicle or _player.swimming or _player.thrown or _player.busy or not _player.crouching or GameState.carrying != "":
		return null
	var ahead := Vector3(0, 0, -1).rotated(Vector3.UP, _player.facing())
	var best := REACH
	var who: Node3D = null
	for npc: Node3D in Nearby.around(&"npc", _player.global_position, REACH):
		var to := npc.global_position - _player.global_position
		to.y = 0.0
		var gap := to.length()
		if gap > best or gap < 0.05 or not npc.visible or not npc.get("state") in ["walk", "stand"] or not npc.has_method("take_hit"):
			continue
		var from_them := (-npc.global_basis.z).dot(-to / gap)
		if from_them < BEHIND and ahead.dot(to / gap) > 0.3:
			best = gap
			who = npc
	return who


## An attack (core/player.gd asks before it throws a punch): true when it was this.
func strikes() -> bool:
	var who := within_reach()
	if who == null:
		return false
	_victim = who
	_held = 0.0
	who.set_process(false)  # (an arm round the neck: no further)
	var way := -who.global_basis.z
	_player.take_over("choke")
	_player.set_facing(atan2(-way.x, -way.z))
	return true


func move_player(who: CharacterBody3D, delta: float) -> bool:
	if _victim == null:
		return false
	if not is_instance_valid(_victim) or not _victim.is_inside_tree():
		_victim = null
		who.hand_back(Vector3.ZERO)
		return false
	_held += delta
	var ahead := -_victim.global_basis.z
	var spot := _victim.global_position - ahead * 0.36
	spot.y = who.global_position.y
	who.global_position = who.global_position.move_toward(spot, 4.0 * delta)
	who.body().animate(0.0, delta)
	if _held >= HOLD_SECONDS:
		var them := _victim
		_victim = null
		who.hand_back(Vector3.ZERO)
		who.crouching = true
		_put_down(them)
	return true


## Out, and laid down: nobody but who saw it knows.
func _put_down(them: Node3D) -> void:
	them.set_process(true)
	var cop: bool = them.is_in_group("police")
	var seen := false
	for other: Node3D in Nearby.around(&"npc", them.global_position, _world.wanted.WITNESS_RANGE):
		seen = seen or (other != them and _world.wanted.sees(other, them.global_position))
	them.take_hit(1000.0, _player)
	if seen:
		GameState.report_crime("assault_cop" if cop else "assault", them.global_position, _player)
	_player.did.emit(&"stealth", 4.0)
	_player.done_well.emit(0.2)


## Interrupted: whoever was held is let go of.
func let_go() -> void:
	if is_instance_valid(_victim):
		_victim.set_process(true)
	_victim = null
