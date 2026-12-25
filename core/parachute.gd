extends Node
## Falling, and a parachute. Whoever leaves a craft in the air, or anything else this high,
## falls as a body does: spread out it is slow, head first it is fast and goes further, and
## it turns. With a pack on their back they can open it (the key that jumps). It is a wing
## then: it glides forward faster than it sinks, turns by the toggle on that side, and with
## both pulled down it slows. Pulled down just before the ground, the speed it had becomes
## lift for a moment, and the landing is a step; not at all, and it hurts; held down too long
## it folds and drops. The key that gets out of things cuts it away.
##
## Every craft has a pack under its seat. Others hang at the airfield and in the gun store.

signal opened
## Down on the ground under it: where, and how fast (m/s) down and along.
signal landed(at: Vector3, sink: float, along: float)

const Canopy := preload("res://core/canopy.gd")
const Wind := preload("res://core/wind.gd")
const Injury := preload("res://core/injury.gd")
const Body := preload("res://core/body_mesh.gd")

const PRICE := 350
const PACK := {"parts": [
	{"type": "rounded", "size": [0.36, 0.5, 0.17], "radius": 0.07, "color": "navy", "material": "cloth"},
	{"type": "rounded", "size": [0.3, 0.16, 0.06], "radius": 0.028, "offset": [0, 0.1, 0.09], "color": "orange", "material": "cloth"},
	{"type": "rounded", "size": [0.3, 0.2, 0.05], "radius": 0.024, "offset": [0, -0.12, 0.09], "color": "navy", "material": "cloth"},
	{"type": "rounded", "size": [0.055, 0.52, 0.03], "radius": 0.013, "offset": [0.12, 0.0, -0.28], "color": "dark", "material": "cloth", "mirror": true},
	{"type": "rounded", "size": [0.055, 0.03, 0.24], "radius": 0.013, "offset": [0.12, 0.25, -0.175], "color": "dark", "material": "cloth", "mirror": true},
	{"type": "rounded", "size": [0.055, 0.03, 0.24], "radius": 0.013, "offset": [0.12, -0.24, -0.175], "color": "dark", "material": "cloth", "mirror": true},
	{"type": "rounded", "size": [0.26, 0.035, 0.03], "radius": 0.013, "offset": [0, 0.06, -0.29], "color": "dark", "material": "cloth"},
	{"type": "rounded", "size": [0.05, 0.08, 0.04], "radius": 0.018, "offset": [0.13, -0.08, -0.3], "color": "red", "material": "plastic"}]}

## Falling this fast (m/s) with this much air underfoot (m), it is more than a jump.
const FALLS_FROM := 9.0
const ROOM := 14.0
## How fast a body falls: spread out, spread and pushing back, head first; and goes along.
const SPREAD := 42.0
const FLARED := 36.0
const DIVE := 66.0
const ALONG := Vector2(6.0, 19.0)
const TURNS := 1.7  # rad/s

const OPENS := 1.7   # s until it has filled
## The canopy's flight: along and down (m/s) with the toggles up, and held right down.
const GLIDES := Vector2(11.0, 4.4)
const BRAKED := Vector2(4.4, 3.3)
## Leaning on the front lines: this much more of each.
const DIVES := Vector2(4.0, 3.6)
const TURNS_CANOPY := 1.05
const TURN_SINKS := 3.2
## What a m/s faster than it would settle at takes off the sinking: the flare.
const LIFTS := 0.44
const SLOWS := 0.75  # 1/s
## Held right down this long (s) it stalls.
const HOLDS := 2.8
const STALLED := Vector2(0.4, 11.0)
## Down slower than this and along slower than that is a landing on your feet.
const SOFT := Vector2(2.7, 9.8)
const SEEN_FROM := 12.5

## A pack on your back.
var packed := false:
	set(value):
		packed = value
		if packed:
			Canopy.made()
		_show_pack()
## "", "fall" or "canopy".
var state := &""
var sink := 0.0
var along := 0.0
var brakes := 0.0
var stalled := false

var _world: Node
var _player: CharacterBody3D
var _canopy: Canopy
var _heading := 0.0
var _dive := 0.0
var _turning := 0.0
var _filled := 0.0
var _held := 0.0
var _left := Vector3.INF  # where the last step ended
var _was_in: Node3D
var _pack: Node3D
var _rush: AudioStreamPlayer
var _cut := false


func setup(world: Node) -> void:
	_world = world
	_player = world.player
	_player.movers.append(self)
	world.touch.buttons.append({"action": "jump", "icon": "parachute", "at": Vector2(-64, -150), "size": 84.0, "rank": 0, "when": func() -> bool: return state == &"fall" and packed})
	world.touch.buttons.append({"action": "interact", "icon": "leave", "at": Vector2(-150, -190), "size": 54.0, "rank": 1, "when": func() -> bool: return state == &"canopy"})


func save() -> Dictionary:
	return {"packed": true} if packed else {}


func restore(data: Dictionary) -> void:
	let_go()
	packed = bool(data.get("packed", false))


func _physics_process(_delta: float) -> void:
	var craft: Node3D = _player.vehicle
	if craft and craft != _was_in and craft.def.get("air", false):
		packed = true  # (from under its seat)
	if craft:
		_was_in = craft


## So many metres of nothing below someone?
func _room_below(who: CharacterBody3D, deep: float) -> bool:
	var from := who.global_position + Vector3.UP * 0.5
	if _world.surface_at(from.x, from.z).y > from.y - deep or from.y - deep < _sea():
		return false
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * deep, 1 | 8, [who.get_rid()])
	return who.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _sea() -> float:
	return _world.water.level if _world.water else -INF


func let_go() -> void:
	if state == &"":
		return
	if _canopy:
		_drop_canopy()
	state = &""
	stalled = false
	_player.seen_from = 0.0
	_player.body().rotation = Vector3(0.0, _player.body().rotation.y, 0.0)
	if _rush:
		_rush.stop()


func move_player(who: CharacterBody3D, delta: float) -> bool:
	if state != &"" and who.global_position.distance_to(_left) > 3.0:
		let_go()  # (put somewhere else)
	if state == &"":
		if who.is_on_floor() or who.swimming:
			_was_in = null
			return false
		var out_of_a_craft: bool = is_instance_valid(_was_in) and _was_in.def.get("air", false) and who.velocity.length() > 4.0
		if not (out_of_a_craft or who.velocity.y < -FALLS_FROM) or not _room_below(who, ROOM):
			return false
		_begin(who)
	_cut = _cut or Input.is_action_just_pressed("interact")
	if state == &"fall":
		_fall(who, delta)
	else:
		_hang(who, delta)
	_cut = false
	_left = who.global_position
	return state != &""


func _begin(who: CharacterBody3D) -> void:
	_was_in = null
	state = &"fall"
	var going := who.velocity
	_heading = atan2(-going.x, -going.z) if Vector2(going.x, going.z).length() > 2.0 else who.facing()
	_dive = 0.0
	_turning = 0.0
	who.take_over("skydive")
	who.velocity = going
	who.seen_from = 6.0
	if _rush == null:
		_rush = AudioStreamPlayer.new()
		_rush.stream = Audio.stream("sounds/rush.wav", true)
		_rush.bus = &"Effects"
		add_child(_rush)
	_rush.play()


## The view swings round behind, when it is left alone, as it does behind a car.
func _look_after(delta: float) -> void:
	var rig: Node3D = _world.camera_rig
	if rig._mouse_idle > 1.0:
		rig.yaw = lerp_angle(rig.yaw, _heading, minf(1.0, 2.4 * delta))


# --- Falling ------------------------------------------------------------------------------

func _fall(who: CharacterBody3D, delta: float) -> void:
	var stick := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	_dive = move_toward(_dive, maxf(0.0, -stick.y), 1.7 * delta)
	_turning = lerpf(_turning, -stick.x * TURNS, minf(1.0, 4.0 * delta))
	_heading += _turning * delta
	var fastest := lerpf(lerpf(SPREAD, FLARED, maxf(0.0, stick.y)), DIVE, _dive)
	var down := -who.velocity.y
	down += who.GRAVITY * (1.0 - signf(down) * down * down / (fastest * fastest)) * delta
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, _heading)
	var want := ahead * lerpf(ALONG.x, ALONG.y, _dive) * (1.0 - 1.4 * maxf(0.0, stick.y))
	var flat := Vector3(who.velocity.x, 0.0, who.velocity.z).lerp(want, minf(1.0, 0.7 * delta))
	who.velocity = Vector3(flat.x, -down, flat.z)
	who.set_facing(_heading)
	who.body().rotation.z = lerpf(who.body().rotation.z, _turning * 0.32, minf(1.0, 6.0 * delta))
	who.body().stage(clampf(_dive - 0.12 * maxf(0.0, stick.y), 0.0, 1.0))
	_look_after(delta)
	_rush.volume_db = lerpf(-26.0, -4.0, clampf(who.velocity.length() / DIVE, 0.0, 1.0))
	_rush.pitch_scale = 0.8 + 0.4 * clampf(who.velocity.length() / DIVE, 0.0, 1.0)
	var pulls: bool = packed and who.wants_to_jump()
	if pulls:
		who.jumped()
	who._move(delta)
	if state == &"":
		return  # (it was the end of them)
	if who.is_on_floor() or who.water_depth() > 0.6:
		_done(who, Vector3.ZERO if who.is_on_floor() else who.velocity * 0.3)
	elif pulls:
		open()


# --- Under it -----------------------------------------------------------------------------

func open() -> void:
	var speed := _player.velocity
	state = &"canopy"
	packed = false
	sink = -speed.y
	along = Vector2(speed.x, speed.z).dot(Vector2(-sin(_heading), -cos(_heading)))
	brakes = 0.0
	stalled = false
	_filled = 0.0
	_held = 0.0
	_canopy = Canopy.new()
	_world.add_child(_canopy)
	_hold_up(_player)
	_player.body().rotation = Vector3(0.0, _heading, 0.0)
	_player.body().set_pose("canopy")
	_player.seen_from = SEEN_FROM
	Audio.play_at("sounds/canopy.wav", _player.global_position + Vector3.UP * 3.0, 2.0)
	_world.camera_rig.shake(0.35)
	opened.emit()


func _hang(who: CharacterBody3D, delta: float) -> void:
	var stick := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	brakes = move_toward(brakes, maxf(0.0, stick.y), 2.4 * delta)
	var leans := maxf(0.0, -stick.y)
	_filled = minf(1.0, _filled + delta / OPENS)
	_held = _held + delta if brakes > 0.92 else maxf(0.0, _held - 3.0 * delta)
	if _held > HOLDS:
		stalled = true
	elif brakes < 0.4:
		stalled = false
	_turning = lerpf(_turning, -stick.x * TURNS_CANOPY * (0.3 if stalled else 1.0), minf(1.0, 2.2 * delta))
	_heading += _turning * delta
	var goes := GLIDES.lerp(BRAKED, brakes) + DIVES * leans
	if stalled:
		goes = STALLED
	along = lerpf(along, goes.x, minf(1.0, SLOWS * (1.6 if stalled else 1.0) * delta))
	var turned := _turning / TURNS_CANOPY
	var down := goes.y + TURN_SINKS * turned * turned
	if not stalled:
		down = maxf(0.0, down - maxf(0.0, along - goes.x) * LIFTS)  # (it holds you up, never lifts you)
	# (Filling, it takes hold little by little: nobody is stopped dead.)
	sink = lerpf(sink, down, minf(1.0, 4.0 * _filled * _filled * delta))
	if _filled < 1.0:
		sink += who.GRAVITY * maxf(0.0, 0.25 - _filled) * delta
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, _heading)
	who.velocity = ahead * along + Vector3.DOWN * sink + Wind.carries() * _filled
	var before := who.velocity
	who.move_and_slide()
	who.set_facing(_heading)
	var body: Node3D = who.body()
	body.rotation.z = lerpf(body.rotation.z, _turning * 0.42, minf(1.0, 3.0 * delta))
	body.rotation.x = lerpf(body.rotation.x, clampf((along - goes.x) * 0.045, -0.3, 0.35), minf(1.0, 3.0 * delta))
	body.stage(brakes)
	_hold_up(who)
	_look_after(delta)
	_rush.volume_db = lerpf(-30.0, -12.0, clampf(before.length() / 20.0, 0.0, 1.0))
	_rush.pitch_scale = 0.7
	if who.is_on_floor():
		_touch_down(who, before)
	elif who.water_depth() > 0.7:
		_done(who, before * 0.3)
	elif _cut:
		cut_away()
	else:
		_meet_a_wall(who, before)


func _hold_up(who: CharacterBody3D) -> void:
	var lean := Basis(Vector3.UP, _heading) * Basis(Vector3.BACK, _turning * 0.5)
	_canopy.global_transform = Transform3D(lean, who.global_position + who.body().basis * Vector3(0, 1.45, 0))
	var left := clampf(brakes + maxf(0.0, _turning / TURNS_CANOPY) * 0.8, 0.0, 1.0)
	var right := clampf(brakes + maxf(0.0, -_turning / TURNS_CANOPY) * 0.8, 0.0, 1.0)
	_canopy.shape(smoothstep(0.0, 1.0, _filled), left, right, 1.0 if stalled else 0.0)


## The ground. On your feet with the speed gone out of it, running it out; otherwise down.
func _touch_down(who: CharacterBody3D, before: Vector3) -> void:
	var down := -before.y
	var fast := Vector2(before.x, before.z).length()
	who.last_landing = down
	if down <= SOFT.x and fast <= SOFT.y:
		_done(who, Vector3(before.x, 0.0, before.z))
		Audio.play_at("sounds/thud.wav", who.global_position, -16.0, 1.3)
	else:
		_done(who, Vector3.ZERO)
		var harm := maxf(0.0, before.length() - 7.0) * 3.0
		who._jolt(harm)
		GameState.hurt(harm)
		if GameState.health > 0.0:
			who.throw(Vector3(before.x, 0.0, before.z) * 0.55 + Vector3.UP * 1.5)
	landed.emit(who.global_position, down, fast)


## Into the side of a house: it folds, and you have what is left of the way down.
func _meet_a_wall(who: CharacterBody3D, before: Vector3) -> void:
	for i in who.get_slide_collision_count():
		var hard := -before.dot(who.get_slide_collision(i).get_normal())
		if hard > 6.0:
			who._jolt((hard - 6.0) * 3.0)
			GameState.hurt((hard - 6.0) * 3.0)
			if state != &"":
				cut_away()
			return


## Out of the harness: falling again, with nothing on your back.
func cut_away() -> void:
	if state != &"canopy":
		return
	var going := _player.velocity
	_drop_canopy()
	if _room_below(_player, ROOM):
		state = &"fall"
		_dive = 0.0
		_player.body().set_pose("skydive")
		_player.seen_from = 6.0
	else:
		_done(_player, going)


func _done(who: CharacterBody3D, going: Vector3) -> void:
	let_go()
	who.hand_back(going)


## Left to itself it sinks beside you, empties, and is gone.
func _drop_canopy() -> void:
	var cloth := _canopy
	_canopy = null
	var ends := cloth.global_position + Vector3(0, -4.2, 0) + cloth.global_basis.z * 3.0
	var falls := cloth.create_tween().set_parallel()
	falls.tween_property(cloth, "global_position", ends, 1.6).set_ease(Tween.EASE_IN)
	falls.tween_method(func(left: float) -> void: cloth.shape(left, 0.0, 0.0, 1.0 - left), 1.0, 0.15, 1.6)
	falls.tween_property(cloth, "scale", Vector3(1.0, 0.12, 1.0), 1.6).set_ease(Tween.EASE_IN)
	falls.chain().tween_interval(4.0)
	falls.chain().tween_callback(cloth.queue_free)


# --- The pack -----------------------------------------------------------------------------

func _show_pack() -> void:
	if _player == null or _player.body()._pelvis == null:
		return
	if _pack == null:
		var strap := BoneAttachment3D.new()
		strap.bone_name = Body.NAMES[Body.SPINE]
		_player.body()._pelvis.add_child(strap)
		_pack = Content.build_model(PACK)
		_pack.position = Vector3(0.0, 0.2, 0.2)
		strap.add_child(_pack)
	_pack.visible = packed
