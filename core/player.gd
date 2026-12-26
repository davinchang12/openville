extends CharacterBody3D
## The player: walks relative to the camera, runs (costs energy), jumps, uses the nearest
## interactable (which glows softly; there are no on-screen prompts), rides vehicles and
## carries one thing at a time in their hands.
##
## Water: everything follows from how far the feet are under the surface (the sea's
## depth()). Feet under: wading, slower the deeper. Water at the chest: swimming, which
## costs energy; out of energy you drown.
##
## Blows (core/injury.gd): landing from a fall hurts by the speed you land at; run into
## by something, or thrown off what you ride, you tumble (`thrown`): in the air and then
## on the ground for a moment, with nothing you can do until you are up.
##
## A body with weight: it takes a moment to be at a speed and out of it, leans into both and
## into a turn, and looks where it is going before the hips have come round. It still moves in
## the first step after a key goes down. Crouched it is low, slow and quiet (core/stealth.gd);
## crouching at a run is a slide; coming down hard while going somewhere is a roll.

const WALK_SPEED := 4.0
const RUN_SPEED := 8.0
const CROUCH_SPEED := 2.0
## Aiming, you step round what you aim at.
const AIM_SPEED := 2.4
const JUMP_VELOCITY := 6.5
## How a speed is got (m/s²): from standing to a walk in 0.12 s, on to a run in another 0.3;
## and lost, or turned aside. In the air there is little to push against, in the water less.
const PUSH := 34.0
const PUSH_ON := 13.0
const BRAKE := 40.0
const PUSH_IN_AIR := 14.0
const PUSH_IN_WATER := 12.0
## A jump asked for this long before landing, or after walking off an edge, is still one (s).
const JUMP_GRACE := 0.1
const GRAVITY := 20.0
const INTERACT_RANGE := 2.6
## The middle of the longest boat is no further than this from whoever stands beside it (m).
const ALONGSIDE := 9.0
const USED := &"interactable"
## Further than anyone comes before it is asked again (m).
const WITHIN := 18.0
const RUN_ENERGY_PER_SECOND := 4.0
## Water over the feet at which you stop walking and float (chest height).
const SWIM_DEPTH := 1.25
## How far under the surface a swimmer's feet hang: head and shoulders out.
const FLOAT_DEPTH := 1.35
const SWIM_SPEED := 2.0
const SWIM_FAST_SPEED := 3.2
## Staying afloat is work too, so this is paid whether you move or not: a full bar is
## 80 s, 160 m at an easy stroke. Swimming fast costs what running costs.
const SWIM_ENERGY_PER_SECOND := 1.25
const SWIM_FAST_ENERGY_PER_SECOND := 4.0
## Out of energy in the water: health per second. From full health that is 12.5 s, 25 m:
## about the swim in from the end of the pier.
const DROWN_PER_SECOND := 8.0
## Walking speed left when the water reaches the chest.
const WADE_SLOWEST := 0.45
const Humanoid := preload("res://core/humanoid.gd")
const Injury := preload("res://core/injury.gd")
const Trunks := preload("res://core/trunks.gd")
const Boat := preload("res://core/boat.gd")
const Screen := preload("res://core/screen.gd")
const HEIGHT := 1.8
const LOW_HEIGHT := 1.2
## Crouching at this speed or more (m/s) is a slide: off at SLIDE_SPEED or as fast as you were
## going, losing SLIDE_LOSES a second, until it is no faster than a walk.
const SLIDE_FROM := 5.5
const SLIDE_SPEED := 8.5
const SLIDE_LOSES := 6.5
## Coming down faster than this (m/s; a drop of 1.6 m) while going somewhere, you roll with
## it: this long, and with half the harm (never more than ROLL_TAKES less).
const ROLL_FROM := 8.0
const ROLL_SECONDS := 0.55
const ROLL_TAKES := 30.0

## Something practised (core/skills.gd has the names), and how much of it.
signal did(skill: StringName, amount: float)
## Something done well: how much of the slow seconds it earns (1: all of them).
signal done_well(amount: float)
## Someone hurt you, from there.
signal hurt_by(from: Vector3)

## Systems that may move the player in a step of their own (climbing, diving, cover): each is
## asked in turn, `move_player(player, delta) -> bool`, and one that says true has done it.
var movers: Array[Node] = []
var camera_rig: Node3D
## Your weapons (core/gunplay.gd), and whether one is up: then you walk, facing where the
## camera looks.
var gunplay: Node
var aiming := false
var vehicle: Node3D = null
## Fists against more than one (core/brawl.gd), and whom of them you are squared up to: you
## face them however you step.
var brawl: Node
var rival: Node3D
var focus: Node3D = null
var _focused_in := -1  # the picture it was last looked for in
var _use_near: Array = []  # what there is to use WITHIN of `_use_from`, of `_use_count` in all
var _use_from := Vector3.INF
var _use_count := -1
var _use_until := 0  # the step it is good to
## At a car's door, getting in: {"car", "left"} (the car, and the seconds still to go),
## or empty. See `get_in`.
var getting_in := {}
## Afloat. Worked out again every physics frame from the water's depth at the feet, so
## nothing that moves the player (a save, the hospital, a boat) has to keep it right.
var swimming := false
## Tumbling after a blow: no walking, punching, using or dropping until you are up.
var thrown := false
## Low, by choice or for want of room to stand.
var crouching := false:
	set(value):
		if value == crouching:
			return
		crouching = value
		_model.low = value
		_fit_collider()
## Moved by one of `movers` in the last step, and the hands are busy with it. (Not in cover:
## that one says it `leaves_hands_free`.)
var busy := false
## Being put down somewhere while the screen is dark (core/menu.gd): what you press and what
## happens there does not reach you, and you stay where you were put.
var away := false
var _mover: Node  # and which of them it was
## Under water (core/diving.gd).
var diving := false:
	set(value):
		diving = value
		_fit_collider()
## Seconds of a slide or of a roll still to come.
var sliding := 0.0
var rolling := 0.0
## How far a light head carries you to a side just now (-1 to 1, core/indoors.gd): your step,
## and your hands on a wheel.
var sway := 0.0
## What practice makes of you (core/skills.gd): what running takes, beside what it takes a
## beginner, and the same for what a blow of yours does and how wide your shots go.
var run_cost := 1.0
var strength := 1.0
var spread := 1.0
## Standing your ground (core/skills.gd), 0 to 1: that much less of a blow is felt, and fully in
## it nothing knocks you down.
var braced := 0.0
const BRACED_TAKES := 0.3
## How fast the body really came down in the last step (m/s), whatever `velocity` says.
var _descent := 0.0
var _moved_in := -1  # the picture of the last step
## How fast the last landing was (m/s), whether it hurt or not.
var last_landing := 0.0
## From how far (m) the camera follows, where it is not as on foot (0: as on foot).
var seen_from := 0.0

var _model: Node3D
var _collider: CollisionShape3D
var _held: Node3D
var _highlighted: Node3D
var _step_timer := 0.0
var _off_ground := 0.0  # seconds since the ground was underfoot
var _jump_asked := 10.0  # seconds since
var _sprang := false  # off the ground by a jump, not over an edge
var _sea: Node3D
var _sea_looked := false
var _in_leaves := false
var phone: Control  # core/phone.gd: open, a gamepad's buttons are for it
static var _glow: StandardMaterial3D


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | 4 | 8 | Trunks.LAYER
	floor_snap_length = 0.3

	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	_collider = CollisionShape3D.new()
	_collider.shape = capsule
	_fit_collider()
	add_child(_collider)

	_model = Humanoid.new()
	_model.weighs = false
	_model.pick_up = 60.0  # (the speed it is given is a body's own already)
	_model.configure("blue", "denim", "skin_tan")
	GameState.health_changed.connect(func(amount: float) -> void:
		if amount < 0.0:
			_calm = 0.0)
	add_child(_model)
	GameState.changed.connect(func() -> void:
		var want := GameState.outfit if GameState.outfit != "" else "blue"
		if _model.shirt != want:
			_model.set_shirt(want))
	GameState.changed.connect(_refresh_held)


func _physics_process(delta: float) -> void:
	if away:
		if vehicle:
			_keep_the_seat()
		return
	_tick_fists(delta)
	if _thrown_off:
		_solid_again()
	if vehicle:
		_keep_the_seat()
		return

	_jump_asked += delta
	if Input.is_action_just_pressed("jump") and not (phone and phone.has_the_pad()):
		_jump_asked = 0.0
	# (Out of the way of a blow, where there is one, comes before up on whatever is near.)
	if wants_to_jump() and is_on_floor() and _mover == null and not crouching and dodge(wish()):
		jumped()
	if not thrown and getting_in.is_empty():
		for mover in movers:
			if mover.move_player(self, delta):
				if _mover != null and _mover != mover and _mover.has_method("let_go"):
					_mover.let_go()
				_mover = mover
				busy = not mover.has_method("leaves_hands_free")
				return
	_mover = null
	busy = false

	var deep := water_depth()
	if thrown and deep >= SWIM_DEPTH:
		_end_tumble()  # thrown into the water: swimming takes over
	# (Once afloat you stay afloat until the water is clearly shallower, so bobbing at
	# the surface is not going in and out of the water.)
	_set_swimming(deep >= (SWIM_DEPTH - 0.1 if swimming else SWIM_DEPTH))
	if thrown:
		getting_in = {}
		_tumble(delta)
		return

	var yaw: float = camera_rig.yaw if camera_rig else 0.0
	var direction := wish()
	var moving := direction.length() > 0.1
	if not getting_in.is_empty() and _at_the_door(delta, moving):
		return
	if rolling > 0.0 or sliding > 0.0:
		_tuck(direction, delta)
		return
	var facing_view: bool = aiming or is_instance_valid(rival) or (camera_rig != null and camera_rig.in_first())
	var running := moving and Input.is_action_pressed("run") and GameState.energy > 0.0 and GameState.carrying == "" and not aiming
	if crouching and running and not swimming:
		stand_up()

	var move_speed := RUN_SPEED if running else WALK_SPEED
	if swimming:
		move_speed = SWIM_FAST_SPEED if running else SWIM_SPEED
		GameState.drain_energy((SWIM_FAST_ENERGY_PER_SECOND if running else SWIM_ENERGY_PER_SECOND) * delta)
		if GameState.energy <= 0.0:
			GameState.hurt(DROWN_PER_SECOND * delta)
	else:
		if crouching:
			move_speed = CROUCH_SPEED
		elif aiming:
			move_speed = AIM_SPEED
		# Wading: the deeper the water, the slower the going.
		move_speed *= lerpf(1.0, WADE_SLOWEST, clampf(deep / SWIM_DEPTH, 0.0, 1.0)) * _through_leaves(moving)
		if running:
			GameState.drain_energy(RUN_ENERGY_PER_SECOND * run_cost * delta)

	var was := Vector2(get_velocity().x, get_velocity().z)
	var goes := Trunks.along(get_global_position(), direction, 0.45) if moving and is_on_floor() else direction
	_gather(Vector2(goes.x, goes.z), move_speed, delta)
	if swimming:
		# Afloat: no gravity and no jumping. The body is drawn to where it floats, fast
		# enough to come up from the bottom and soft enough to bob after a plunge.
		var rise := clampf((deep - FLOAT_DEPTH) * 3.0, -1.5, 3.0)
		velocity.y = lerpf(get_velocity().y, rise, minf(1.0, 8.0 * delta))
	elif wants_to_jump() and (is_on_floor() or (_off_ground < JUMP_GRACE and not _sprang)) and (not crouching or stand_up()):
		jumped()
		_sprang = true
		velocity.y = JUMP_VELOCITY
	elif not is_on_floor():
		velocity.y -= GRAVITY * delta
	if _dodging > 0.0:
		velocity.x = _aside.x
		velocity.z = _aside.z
	var asked := get_velocity()
	_move(delta)
	if rolling > 0.0 or thrown:
		return  # (came down in this step)

	if facing_view:
		var faces := yaw
		if is_instance_valid(rival) and not aiming:
			var to := rival.global_position - get_global_position()
			faces = atan2(-to.x, -to.z)
		_model.rotation.y = lerp_angle(_model.rotation.y, faces, minf(1.0, 24.0 * delta))
	var ahead := atan2(-direction.x, -direction.z) if moving else facing()
	_model.heading = wrapf(ahead - facing(), -PI, PI) if facing_view else 0.0
	var before := facing()
	if not facing_view and moving and _dodging <= 0.0:
		_model.rotation.y = lerp_angle(before, ahead, 12.0 * delta)
	var ground_speed := Vector2(get_velocity().x, get_velocity().z).length()
	_off_ground = 0.0 if is_on_floor() or swimming else _off_ground + delta
	if is_on_floor() or swimming:
		_sprang = false
	if swimming:
		_model.swim(ground_speed, delta, FLOAT_DEPTH)
		_model.position.y = _sea.swell(get_global_position().x, get_global_position().z).y  # (what is seen of you rides the swell)
	else:
		_weigh((Vector2(asked.x, asked.z) - was) / delta, 0.0 if facing_view else wrapf(ahead - before, -PI, PI), ground_speed, delta)
		if not _leap():
			_model.animate(ground_speed, delta)
	_footsteps(ground_speed if deep < 0.3 else 0.0, delta)
	update_focus()


## In the vehicle's seat, leaning as it leans.
func _keep_the_seat() -> void:
	var seat: Transform3D = vehicle.saddle()
	global_position = seat.origin
	_model.global_basis = seat.basis
	focus = null


## Through a bush or a sapling you go more slowly: what share of your pace is left.
func _through_leaves(moving: bool) -> float:
	var left := Trunks.through(global_position)
	if left < 1.0 and moving and not _in_leaves:
		Audio.play_at("sounds/swish.wav", global_position, -18.0, randf_range(0.55, 0.7))
	_in_leaves = left < 1.0
	return left


## Where the keys or the stick want to go, as the camera sees it: flat, up to 1 long.
func wish() -> Vector3:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	return Vector3(input.x, 0, input.y).rotated(Vector3.UP, (camera_rig.yaw if camera_rig else 0.0) + sway * 0.55)


## Asked for a jump just now, and nobody has jumped or climbed for it yet (`jumped`).
func wants_to_jump() -> bool:
	return _jump_asked < JUMP_GRACE


func jumped() -> void:
	_jump_asked = JUMP_GRACE


# For `movers`: one takes the body over in a pose, places it step by step, and hands it back
# at a speed.

func body() -> Node3D:
	return _model


func take_over(pose: String) -> void:
	_end_tuck()
	crouching = false
	velocity = Vector3.ZERO
	_go_low(pose)


func hand_back(p_velocity: Vector3) -> void:
	busy = false
	velocity = p_velocity
	_descent = maxf(0.0, -p_velocity.y)
	_sprang = true  # (no jumping off the air it is left in)
	_model.set_pose("swim" if swimming else "stand")
	crouching = not can_stand()


## A step nearer the speed that is asked for: along the way they want to go it is gathered,
## first quickly and past a walk less so, and whatever goes another way is braked.
func _gather(way: Vector2, speed: float, delta: float) -> void:
	var now := Vector2(get_velocity().x, get_velocity().z)
	var braked := BRAKE
	var push := PUSH
	if swimming:
		braked = PUSH_IN_WATER
		push = PUSH_IN_WATER
	elif not is_on_floor():
		braked = PUSH_IN_AIR
		push = PUSH_IN_AIR
	if way.length() <= 0.1:
		now = now.move_toward(Vector2.ZERO, braked * delta)
	else:
		var want := way.length() * speed
		way = way.normalized()
		var along := now.dot(way)
		var aside := (now - way * along).move_toward(Vector2.ZERO, braked * delta)
		if along >= WALK_SPEED and is_on_floor():
			push = PUSH_ON
		now = aside + way * move_toward(along, want, (push if along < want else braked) * delta)
	velocity.x = now.x
	velocity.z = now.y


## Leaning into a start, out of a stop and into a turn, and looking round before the hips do.
func _weigh(push: Vector2, to_go: float, speed: float, delta: float) -> void:
	var ahead := Vector2(-sin(facing()), -cos(facing()))
	var over := Vector2.ZERO
	var turn := 0.0
	if is_on_floor() and not crouching and not aiming and not camera_rig.in_first():
		over.x = clampf(-push.dot(ahead) * 0.0055, -0.2, 0.16)
		over.y = clampf(to_go * speed * 0.045, -0.24, 0.24)
	if speed > 0.5:
		turn = clampf(to_go * 0.6, -0.55, 0.55)
	var soon := minf(1.0, 11.0 * delta)
	var lean: Vector2 = _model.lean.lerp(over, soon)
	_model.lean = Vector2.ZERO if over == Vector2.ZERO and lean.length() < 0.004 else lean
	var twist := lerpf(_model.twist, turn, minf(1.0, 16.0 * delta))
	_model.twist = 0.0 if turn == 0.0 and absf(twist) < 0.01 else twist


## In the air, unless the arms are busy: true, and it is shown. (A kerb or a stair is not the
## air yet.)
func _leap() -> bool:
	var up := not is_on_floor() and (_sprang or _off_ground > 0.15)
	if up and _model.pose == "stand" and GameState.carrying == "":
		_model.set_pose("leap")
	elif not up and _model.pose == "leap":
		_model.set_pose("stand")
	if _model.pose != "leap":
		return false
	_model.stage(clampf(0.5 - velocity.y / 9.0, 0.0, 1.0))
	return true


## How much lower the head is than standing (m), for the camera.
func stoops() -> float:
	return 0.95 if rolling > 0.0 else 0.85 if sliding > 0.0 else 0.45 if crouching and _mover == null else 0.4 if busy and _model.pose in ["sit", "sip"] else 0.0


# --- Low ----------------------------------------------------------------------------------

func _fit_collider() -> void:
	var height := LOW_HEIGHT if crouching or sliding > 0.0 or rolling > 0.0 else HEIGHT
	_collider.shape.height = 0.9 if diving else height
	_collider.position.y = 0.95 if diving else height * 0.5  # (stretched out in the water)


## Room over the head to stand up here.
func can_stand() -> bool:
	return fits(global_position)


## No wall, car or roof where the body would be with its feet at `feet`. (Its lowest half
## metre may touch: a slope and a kerb do.)
func fits(feet: Vector3, height := HEIGHT) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = 0.3
	body.height = height - 0.35
	query.shape = body
	query.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * (0.35 + body.height * 0.5))
	query.collision_mask = 1 | 4 | Trunks.LAYER
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func stand_up() -> bool:
	if crouching and can_stand():
		crouching = false
	return not crouching


## The key that gets you down and up again: at a run it is a slide.
func crouch() -> void:
	if vehicle or swimming or thrown or _mover != null or sliding > 0.0 or rolling > 0.0 or not getting_in.is_empty():
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	if crouching:
		stand_up()
	elif speed >= SLIDE_FROM and is_on_floor() and GameState.carrying == "":
		_go_low("slide")
		sliding = 1.0
		_fit_collider()
		var way := Vector3(velocity.x, 0.0, velocity.z).normalized() * maxf(speed, SLIDE_SPEED)
		velocity = Vector3(way.x, velocity.y, way.z)
		set_facing(atan2(-way.x, -way.z))
		Audio.play_at("sounds/footstep_1.wav", global_position, -4.0, 0.6)
	else:
		crouching = true


func _go_low(pose: String) -> void:
	_model.lean = Vector2.ZERO
	_model.twist = 0.0
	_model.heading = 0.0
	_model.set_pose(pose)
	focus = null
	_set_highlight(null)


## A step of a slide or a roll. Both keep going the way they went, turned a little by the
## stick; both end on the feet, and low if there is no room for more.
func _tuck(direction: Vector3, delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	var way := flat / speed if speed > 0.1 else Vector3(0, 0, -1).rotated(Vector3.UP, facing())
	if direction.length() > 0.1:
		way = way.slerp(direction.normalized(), minf(1.0, 1.8 * delta)) if way.dot(direction) > -0.9 else way
	var over := false
	if sliding > 0.0:
		speed = move_toward(speed, 0.0, SLIDE_LOSES * delta)
		over = speed < WALK_SPEED or water_depth() > 0.3
		if wants_to_jump() and is_on_floor() and can_stand():
			jumped()
			_sprang = true
			velocity.y = JUMP_VELOCITY
			over = true
	else:
		speed = clampf(speed, WALK_SPEED, RUN_SPEED)
		rolling = maxf(0.0, rolling - delta)
		over = rolling == 0.0
		_model.stage(1.0 - rolling / ROLL_SECONDS)
	set_facing(atan2(-way.x, -way.z))
	velocity = Vector3(way.x * speed, velocity.y - (0.0 if is_on_floor() else GRAVITY * delta), way.z * speed)
	_move(delta)
	if over and not thrown:
		_end_tuck()


func _end_tuck() -> void:
	if sliding <= 0.0 and rolling <= 0.0:
		return
	sliding = 0.0
	rolling = 0.0
	crouching = not can_stand()
	_fit_collider()
	_model.set_pose("stand")


## One step of the body, and what the ground does to it: coming down on it from the air
## hurts by how fast (nothing when afloat: the water takes it).
func _move(delta: float) -> void:
	if _stands():
		return
	# The speed halfway through this step: the ground is met somewhere inside it. (At
	# the end of the step it reads up to a third of a m/s too fast, which made a 3 m
	# drop land at exactly the 11 m/s that is still free, or a hair over.)
	var falling := -get_velocity().y - GRAVITY * delta * 0.5
	# Down a slope too steep to stand on, that speed keeps gathering gravity while the
	# slope turns the motion aside: a 3 m bank at 50° read 14.2 m/s where a sheer 3 m
	# drop lands at 10.8. So no faster than the body was really coming down a step ago,
	# plus what one step of free fall adds.
	falling = minf(falling, _descent + GRAVITY * delta)
	var in_air := not is_on_floor()
	var height := get_global_position().y
	move_and_slide()
	_descent = (height - get_global_position().y) / delta
	# (Water deep enough to float in takes the fall, even if you touch the bottom.)
	if in_air and is_on_floor() and water_depth() < SWIM_DEPTH:
		last_landing = falling
		var harm := Injury.landing(falling)
		if falling > ROLL_FROM and _rolls():
			harm = maxf(harm * 0.5, harm - ROLL_TAKES)
			rolling = ROLL_SECONDS
			_go_low("roll")
			_fit_collider()
			Audio.play_at("sounds/thud.wav", get_global_position(), -14.0, 1.3)
		if falling > GIVES_FROM and rolling <= 0.0 and not thrown:
			_model.buckle(clampf(falling / GIVES_MOST, 0.0, 1.0))
		if harm > 0.0:
			_jolt(harm)
			GameState.hurt(harm)


## Standing still on what stands still, where the device has little to spare: whether anything
## has come up against you is looked at once a picture, however many steps it takes.
func _stands() -> bool:
	var picture := Engine.get_process_frames()
	var stands := Screen.sparing and picture == _moved_in and get_velocity() == Vector3.ZERO and is_on_floor() and get_platform_velocity() == Vector3.ZERO
	_moved_in = picture
	return stands


## Coming down while going somewhere, and with the hands free for it.
func _rolls() -> bool:
	return rolling <= 0.0 and sliding <= 0.0 and not thrown and not aiming and GameState.carrying == "" \
		and wish().length() > 0.5 \
		and Vector2(velocity.x, velocity.z).length() > 1.0


## A blow felt: the thud of a body and the camera shaken by how much it hurt.
func _jolt(harm: float) -> void:
	Audio.play_at("sounds/thud.wav", global_position + Vector3.UP * 0.5, clampf(-8.0 + harm / 8.0, -8.0, 4.0), randf_range(0.9, 1.1))
	if camera_rig:
		camera_rig.shake(clampf(harm / 50.0, 0.15, 1.0))


## How far the feet are under the water (m), 0 when dry. Free above the surface.
func water_depth() -> float:
	return sea_depth(get_global_position())


func sea_depth(at: Vector3) -> float:
	if not _sea_looked:
		_sea_looked = true
		var world := get_tree().get_first_node_in_group("world_root")
		_sea = world.get("water") if world else null
	return _sea.depth(at) if _sea else 0.0


func _set_swimming(now: bool) -> void:
	if now == swimming:
		return
	swimming = now
	_model.position.y = 0.0
	if swimming:
		_end_tuck()
		crouching = false
	if not thrown:
		_model.set_pose("swim" if swimming else "stand")
	if swimming:
		# Louder the harder you hit the water: wading in is a ripple, a jump is a splash.
		Audio.play_at("sounds/splash.wav", global_position + Vector3.UP * FLOAT_DEPTH, clampf(-14.0 - velocity.y * 1.5, -14.0, 0.0), randf_range(0.9, 1.1))


func _footsteps(ground_speed: float, delta: float) -> void:
	if ground_speed < 0.5 or not is_on_floor():
		_step_timer = 0.0
		return
	_step_timer -= delta
	if _step_timer <= 0.0:
		_step_timer = 0.3 if ground_speed > WALK_SPEED + 0.5 else 0.7 if crouching else 0.48
		Audio.play_at("sounds/footstep_%d.wav" % randi_range(1, 3), get_global_position(), -24.0 if crouching else -10.0, randf_range(0.9, 1.1))


## Finds the closest usable thing within reach and makes it glow softly.
func update_focus() -> void:
	if Screen.sparing and Engine.get_process_frames() == _focused_in:
		return  # (once a picture will do, however many steps it takes)
	_focused_in = Engine.get_process_frames()
	var best: Node3D = null
	var best_distance := INTERACT_RANGE
	for node: Variant in _to_use():
		if not is_instance_valid(node) or node.is_queued_for_deletion() or not node.is_in_group(USED):
			continue
		var offset: Vector3 = node.global_position - get_global_position()
		if absf(offset.y) > 3.0:
			continue  # on another floor (or fallen out of the world)
		offset.y = 0.0
		var distance := offset.length()
		if distance > INTERACT_RANGE and distance < ALONGSIDE and node is Boat:
			distance = node.off_the_rail(get_global_position())  # (long and wide: any part of it will do)
		if distance < best_distance and node.can_interact(self):
			best = node
			best_distance = distance
	focus = best
	_set_highlight(best)


## What there is to use. Through all of it, not through core/nearby.gd: a view is drawn up for
## whoever asks first in a step and pays when several ask, and here one asks. Where the device
## has little to spare, what is WITHIN of you is kept until you have gone some way, there is
## more or less of it, or a moment has passed.
func _to_use() -> Array:
	if not Screen.sparing:
		return get_tree().get_nodes_in_group(USED)
	var count := get_tree().get_node_count_in_group(USED)
	var step := Engine.get_physics_frames()
	if count != _use_count or step >= _use_until or get_global_position().distance_squared_to(_use_from) > 9.0:
		_use_count = count
		_use_until = step + Engine.physics_ticks_per_second / 5
		_use_from = get_global_position()
		_use_near = get_tree().get_nodes_in_group(USED).filter(func(node: Node3D) -> bool:
			return node.global_position.distance_squared_to(_use_from) < WITHIN * WITHIN)
	return _use_near


func _set_highlight(node: Node3D) -> void:
	if node == _highlighted:
		return
	if is_instance_valid(_highlighted):
		_apply_overlay(_highlighted, null)
	_highlighted = node
	if node:
		if _glow == null:
			_glow = StandardMaterial3D.new()
			_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_glow.albedo_color = Color(1.0, 0.92, 0.7, 0.16)
		_apply_overlay(node, _glow)


static func _apply_overlay(node: Node, material: Material) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			child.material_overlay = material
		_apply_overlay(child, material)


## Shows whatever the player carries in their hands.
func _refresh_held() -> void:
	var item_id := GameState.carrying
	if _held and String(_held.get_meta("item_id", "")) == item_id:
		return
	if _held:
		_held.queue_free()
		_held = null
	_model.carrying = item_id != ""
	if item_id == "":
		return
	_held = Content.build_model(Content.items.get(item_id, {}).get("model", {}))
	_held.set_meta("item_id", item_id)
	var bounds: AABB = _held.get_meta("aabb")
	_held.position = Vector3(0, 1.05 - bounds.get_center().y, -0.38)
	_model.add_child(_held)


func facing() -> float:
	return _model.rotation.y


func set_facing(angle: float) -> void:
	_model.rotation.y = angle


func _unhandled_input(event: InputEvent) -> void:
	if thrown or busy or away:
		return
	if event is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return  # (that click is how the game gets the mouse)
	if event is InputEventJoypadMotion and phone and phone.visible:
		return  # (the triggers zoom the phone's map)
	if event.is_action_pressed("interact"):
		if vehicle and vehicle.has_method("high_up") and vehicle.high_up():
			jump_out()
		elif vehicle:
			exit_vehicle()
		elif focus:
			focus.interact(self)
	elif event.is_action_pressed("cycle"):
		if vehicle and vehicle.has_method("honk"):
			vehicle.honk()
		elif focus and focus.has_method("cycle"):
			focus.cycle()
	elif event.is_action_pressed("drop"):
		drop_carried()
	elif event.is_action_pressed("crouch"):
		crouch()
	elif event.is_action_pressed("attack") and not (gunplay and gunplay.armed()):
		for mover in movers:
			if mover.has_method("strikes") and mover.strikes():
				return
		punch()


# --- Fists ------------------------------------------------------------------------------

const PUNCH_REACH := 1.7
const PUNCH_CONE := 0.5  # cos(60°): anyone within ±60° of where the player faces.
const PUNCH_DAMAGE := 34.0
const PUNCH_COOLDOWN := 0.45
## The third blow in a row, each landed this soon after the last (s), has the body in it.
const COMBO_SECONDS := 0.95
const COMBO := 1.6
## On someone who has not noticed you, from behind; and after a blow you got out of the way
## of, for this long (s).
const FROM_BEHIND := 2.0
const COUNTER := 2.0
const COUNTER_SECONDS := 0.9
## Out of the way of a blow: how near who throws them has to be for it (m), how long nothing
## lands (s), and how fast you go (m/s).
const DODGE_FROM := 2.6
const DODGE_SECONDS := 0.4
const DODGE_SPEED := 5.0
const HEALTH_REGEN := 2.0  # per second, after a few calm seconds
## By itself health only comes back this far: food and a night's sleep do the rest.
const HEALS_TO := 0.5
var _punch_cool := 0.0
var _calm := 0.0
var _combo := 0
var _combo_left := 0.0
var _counter_left := 0.0
var _dodging := 0.0
var _aside := Vector3.ZERO
## Someone's blow is on its way for this much longer (s): see `blow_coming`.
var _coming := 0.0


## Throws a punch, or swings what you hold for it; returns whoever it landed on (or null).
func punch() -> Node3D:
	if vehicle or swimming or thrown or busy or rolling > 0.0 or sliding > 0.0 or _punch_cool > 0.0:
		return null
	var tool: Dictionary = gunplay.weapon().def if gunplay and gunplay.weapon() and gunplay.usable() else {}
	if tool.get("class", "") != "melee":
		tool = {}
	_punch_cool = 1.0 / float(tool["rate"]) if not tool.is_empty() else PUNCH_COOLDOWN
	_model.punch(["jab", "cross", "hook"][_combo % 3] if tool.is_empty() and _combo_left > 0.0 else "jab")
	if not tool.is_empty():
		Audio.play_at("sounds/swing.wav", global_position + Vector3.UP * 1.2, -8.0, randf_range(0.92, 1.08))
	var reach := float(tool.get("reach", PUNCH_REACH))
	var forward := Vector3(0, 0, -1).rotated(Vector3.UP, facing())
	var target: Node3D = brawl.struck_at(reach) if brawl else null
	var best := reach if target == null else 0.0
	for npc in Nearby.around(&"npc", global_position, reach) + Nearby.around(&"animal", global_position, reach):
		var to: Vector3 = npc.global_position - global_position
		to.y = 0.0
		var distance := to.length()
		if distance < best and distance > 0.01 and forward.dot(to / distance) > PUNCH_CONE and npc.visible and npc.has_method("take_hit"):
			best = distance
			target = npc
	if target:
		var harm := float(tool.get("damage", PUNCH_DAMAGE)) * _weight_of_blow(target) * strength
		if brawl and brawl.ends(target, harm):
			brawl.finish(target, not tool.is_empty())
		else:
			target.take_hit(harm, self)
		did.emit(&"strength", 1.5)
		if not target.is_in_group("fair_game"):
			GameState.report_crime("assault_cop" if target.is_in_group("police") else "assault", global_position, self)
	else:
		_combo = 0
	return target


## What the moment makes of a blow about to land on `target`.
func _weight_of_blow(target: Node3D) -> float:
	_combo = _combo + 1 if _combo_left > 0.0 else 1
	_combo_left = COMBO_SECONDS
	var weight := 1.0
	if _combo >= 3:
		_combo = 0
		weight = COMBO
	if _counter_left > 0.0:
		_counter_left = 0.0
		weight = maxf(weight, COUNTER)
	var to_you := (global_position - target.global_position) * Vector3(1, 0, 1)
	if target.get("state") in ["walk", "stand", "call"] and (-target.global_basis.z).dot(to_you.normalized()) < -0.5:
		weight = maxf(weight, FROM_BEHIND)
	return weight


## Someone's blow will land in `seconds`: time to get out of its way.
func blow_coming(_who: Node3D, seconds: float) -> void:
	_coming = maxf(_coming, seconds)


## Out of the way of whoever is fighting you: `way`, or back from them. False: nobody is.
func dodge(way: Vector3) -> bool:
	if _dodging > 0.0 or vehicle or swimming or thrown or sliding > 0.0 or rolling > 0.0:
		return false
	var foe: Node3D = null
	for npc in Nearby.around(&"npc", global_position, DODGE_FROM):
		if npc.global_position.distance_to(global_position) < DODGE_FROM and (_coming > 0.0 or (npc.get("state") == "fight" and npc.get("_foe") == self)):
			foe = npc
	if foe == null:
		return false
	var back := ((global_position - foe.global_position) * Vector3(1, 0, 1)).normalized()
	_dodging = DODGE_SECONDS
	_aside = (way.normalized() if way.length() > 0.1 else back) * DODGE_SPEED
	set_facing(atan2(back.x, back.z))
	return true


func _tick_fists(delta: float) -> void:
	_punch_cool -= delta
	_calm += delta
	_combo_left -= delta
	_counter_left -= delta
	_dodging -= delta
	_coming -= delta
	if GameState.health < GameState.MAX_HEALTH * HEALS_TO and _calm > 5.0:
		GameState.heal(minf(HEALTH_REGEN * delta, GameState.MAX_HEALTH * HEALS_TO - GameState.health))


# --- Hurt by someone --------------------------------------------------------------------

## What a bullet does to you, of what it does to others, and the most one can (health): you
## are one against many, and there is time to get behind something.
const SHOT_SHARE := 0.4
const SHOT_MOST := 35.0


## A blow from someone. Nothing, if you are just getting out of its way: then it is yours.
func take_hit(damage: float, from: Node3D) -> void:
	if thrown:
		return
	if _dodging > 0.0:
		_counter_left = COUNTER_SECONDS
		return
	_hurt(damage)
	if is_instance_valid(from) and from.is_inside_tree():
		_give(global_position - from.global_position, damage)
		hurt_by.emit(from.global_position)


## A bullet that found you (core/shots.gd), at the wheel through the glass too.
func struck_by_shot(_part: StringName, damage: float, from: Node3D, point: Vector3) -> void:
	var harm := minf(damage * SHOT_SHARE, SHOT_MOST)
	Audio.play_at("sounds/thud.wav", point, -12.0, randf_range(1.2, 1.4))
	_hurt(harm)
	_give(global_position - (from.global_position if is_instance_valid(from) and from.is_inside_tree() else point), harm)
	hurt_by.emit(from.global_position if is_instance_valid(from) and from.is_inside_tree() else point)


## Your shoulders give with a blow, and you stand where you stood.
func _give(way: Vector3, harm: float) -> void:
	_side_hit = -_side_hit
	if not in_a_seat() and not thrown and GameState.health > 0.0:
		_model.jolt(way, clampf(harm / 30.0, 0.35, 1.0) * lerpf(1.0, BRACED_TAKES, braced), _side_hit)


## Armour takes it first, and what gets through is yours.
func _hurt(harm: float) -> void:
	harm *= lerpf(1.0, BRACED_TAKES, braced)
	if camera_rig:
		camera_rig.shake(clampf(harm / 40.0, 0.08, 0.5))
	GameState.hurt(GameState.wear_down(harm))


# --- Blows ------------------------------------------------------------------------------

## Coming down faster than this your knees are seen to give, and as far as they do from that on (m/s).
const GIVES_FROM := 6.9
const GIVES_MOST := 15.0
## Lying where you landed before you are up again.
const LIE_SECONDS := 1.0
## You begin to get up so long before that is over (s), and would take so long over it; the last of
## it you do on the move.
const RISES := 0.55
const RISE_SECONDS := 0.9
## What the ground takes off a body sliding along it (m/s²).
const SLIDE_DRAG := 14.0
## Still in the air after the throw (you are on the ground at the moment of the blow, so
## the floor under you says nothing until you have left it).
var _flying := false
var _lying := 0.0
var _side_hit := 1.0
var _tipped := 0.0
var _face_down := false
## The vehicle you were thrown off: you pass through it until you are clear of it.
var _thrown_off: PhysicsBody3D


## Run into by something moving at `velocity` relative to you (see core/injury.gd).
## Too slow to hurt, it is a push and you keep your feet.
func struck(velocity: Vector3, _by: Node) -> void:
	if thrown or in_a_seat() or away:
		return  # (nothing more lands on someone in the air or on the ground; in a
		        # vehicle it is the vehicle that is hit)
	var harm := Injury.hit(Vector3(velocity.x, 0.0, velocity.z).length())
	if harm <= 0.0:
		return
	harm *= lerpf(1.0, BRACED_TAKES, braced)
	_jolt(harm)
	GameState.hurt(GameState.wear_down(harm))
	if braced < 1.0:
		throw(Injury.toss(velocity))


## Leave whatever you ride and fly with this velocity. No harm of its own: the landing
## is a landing like any other.
func throw(p_velocity: Vector3) -> void:
	if vehicle:
		# From the seat, not the step to the side: and through the vehicle, which is
		# where the seat is, until you are out of it.
		var v := vehicle
		v.driver = null
		vehicle = null
		_model.rotation = Vector3(0.0, v.rotation.y, 0.0)
		visible = true
		_collider.disabled = false
		if v is PhysicsBody3D:
			_thrown_off = v
			add_collision_exception_with(v)
		if camera_rig:
			camera_rig.target = self
	if GameState.health <= 0.0:
		# Wasted by the blow: from here on it is core/going_down.gd's, out of the seat you were
		# thrown from and the way you were thrown.
		_model.set_pose("stand")
		velocity = p_velocity
		return
	_let_go()
	_model.fall(p_velocity, &"off" if _thrown_off else &"struck", 0.0, true)
	velocity = p_velocity
	thrown = true
	_flying = true
	_lying = 0.0
	_tipped = 0.0
	# Thrown the way you face you go down on your face, otherwise on your back; either
	# way you lie along the way you were thrown.
	var flat := Vector3(p_velocity.x, 0.0, p_velocity.z)
	if flat.length() > 0.1:
		var facing_dir := Vector3(0, 0, -1).rotated(Vector3.UP, facing())
		_face_down = facing_dir.dot(flat) > 0.0
		set_facing(atan2(-flat.x, -flat.z) if _face_down else atan2(flat.x, flat.z))
	_model.set_pose("thrown")


## A frame of tumbling: through the air as thrown, then sliding to a stop and lying there.
func _tumble(delta: float) -> void:
	focus = null
	_set_highlight(null)
	if _flying:
		velocity.y -= GRAVITY * delta
		_tipped = minf(1.0, _tipped + delta * 4.0)
		_model.lead(velocity)
		_model.tumble(_tipped, _face_down)
		_move(delta)
		if thrown and is_on_floor():
			_flying = false
			_model.set_pose("prone" if _face_down else "down")
			_put_down()  # what you carried lies where you landed
		return
	var flat := Vector2(velocity.x, velocity.z).move_toward(Vector2.ZERO, SLIDE_DRAG * delta)
	velocity.x = flat.x
	velocity.z = flat.y
	if is_on_floor():
		_lying += delta
		if _lying >= LIE_SECONDS and flat.length() < 0.1:
			_end_tumble()
			return
		if maxf(LIE_SECONDS - _lying, flat.length() / SLIDE_DRAG) <= RISES:
			_model.rise(RISE_SECONDS)
	else:
		velocity.y -= GRAVITY * delta  # slid over an edge: on down, as you lie
	_model.lead(velocity)
	_move(delta)


## Out of whatever else the body was busy with: a slide, a roll, a ladder, a dive.
func _let_go() -> void:
	_end_tuck()
	busy = false  # (into a craft out of a fall, no step on foot comes to say so)
	for mover in movers:
		if mover.has_method("let_go"):
			mover.let_go()


func _end_tumble() -> void:
	thrown = false
	_model.set_pose("swim" if swimming else "stand")


## On your feet now, wherever you are (for whoever puts you somewhere else).
func get_up() -> void:
	getting_in = {}  # (put somewhere else: not at that door any more)
	_let_go()
	crouching = false
	_off_ground = 0.0
	_sprang = false
	if thrown:
		_end_tumble()


# --- Vehicles ---------------------------------------------------------------------------

## In something that drives, flies or floats, at its wheel or as a passenger (core/passenger.gd):
## in nobody's way, and nothing runs into you but into what you sit in.
func in_a_seat() -> bool:
	return _collider.disabled


## Going for a vehicle: at its door, getting in takes as long as the vehicle says
## (opening the door; pulling out whoever is in the seat). Whoever is in it may have
## something to say about that first (`door_tried`: false, not this way in).
func get_in(car: Node3D) -> void:
	if not getting_in.is_empty() or not car.is_inside_tree() or not car.can_interact(self):
		return  # (at a door already: one at a time; or not one to be got into)
	if not car.door_tried(self):
		return
	var seconds: float = car.entry_seconds()
	if seconds <= 0.0:
		car.got_in(self)
		return
	_let_go()  # (of what you were behind)
	getting_in = {"car": car, "left": seconds}


## A step at the door: standing there, facing the car, until it is done. Walking off, or
## the car gone or no longer to be got into, and it is off. True: this step was that.
func _at_the_door(delta: float, moving: bool) -> bool:
	var car: Variant = getting_in["car"]
	if moving or not is_instance_valid(car) or not car.is_inside_tree() or not car.can_interact(self):
		getting_in = {}
		return false
	var door: Transform3D = car.door()
	global_position = Vector3(door.origin.x, global_position.y, door.origin.z)
	velocity = Vector3.ZERO
	_model.rotation.y = door.basis.get_euler().y
	_model.animate(0.0, delta)
	focus = null
	_set_highlight(null)
	getting_in["left"] -= delta
	if getting_in["left"] <= 0.0:
		getting_in = {}
		car.got_in(self)
	return true


func enter_vehicle(v: Node3D) -> void:
	_let_go()
	thrown = false
	crouching = false
	aiming = false
	vehicle = v
	v.driver = self
	v.set_physics_process(true)  # (what stands far off naps, and would not answer the wheel until it wakes)
	swimming = false
	_model.position.y = 0.0
	visible = bool(v.def.get("rider_visible", false)) or not v._model.seats.is_empty()
	_model.drive(v)
	_collider.disabled = true
	velocity = Vector3.ZERO
	if camera_rig:
		camera_rig.target = v


func exit_vehicle() -> void:
	if vehicle == null:
		return
	var v := vehicle
	var clear: float = maxf(1.6, v.hull.end.x + 0.45) if v.get("water") else 1.6  # (some hulls are wide)
	var step_off: Vector3 = v.global_position + v.global_transform.basis.x * clear + Vector3.UP * 0.2
	if v.get("water"):
		# Off a boat onto a pier or the shore where one is in reach, otherwise over the
		# side into the water.
		var landing := _landing_near(v)
		if landing != Vector3.INF:
			step_off = Trunks.beside(landing)
		else:
			# Afloat where it is deep enough; in the shallows, on the bottom (1.35 m
			# down would be inside the sea floor there).
			step_off.y = v.global_position.y - FLOAT_DEPTH
			var query := PhysicsRayQueryParameters3D.create(step_off + Vector3(0, 6, 0), step_off, 1)
			var bottom := get_world_3d().direct_space_state.intersect_ray(query)
			if not bottom.is_empty():
				step_off.y = bottom["position"].y + 0.1
	elif Trunks.taken(step_off):
		var other: Vector3 = v.global_position - v.global_transform.basis.x * clear + Vector3.UP * 0.2
		step_off = Trunks.beside(step_off) if Trunks.taken(other) else other
	v.driver = null
	vehicle = null
	# Step off on the right-hand side of the vehicle (the other one, where a tree is there).
	global_position = step_off
	_model.rotation = Vector3(0.0, v.rotation.y, 0.0)
	_model.set_pose("stand")
	visible = true
	_collider.disabled = false
	if camera_rig:
		camera_rig.target = self
	if v.has_method("let_out"):
		v.let_out(self)


## Out of a craft in the air: from beside and under it, going as it goes, and through it
## until clear of it.
func jump_out() -> void:
	var craft := vehicle
	exit_vehicle()
	global_position += Vector3.DOWN * 1.4
	velocity = craft.velocity
	_thrown_off = craft
	add_collision_exception_with(craft)


## Solid again to the vehicle you were thrown off, once you are up and none of you is
## inside it. One shape query a frame, and only between a throw and that moment.
func _solid_again() -> void:
	if is_instance_valid(_thrown_off):
		if thrown and not vehicle:
			return
		if not vehicle:
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = _collider.shape
			query.transform = _collider.global_transform
			query.collision_mask = _thrown_off.collision_layer
			for touch in get_world_3d().direct_space_state.intersect_shape(query, 8):
				if touch["collider"] == _thrown_off:
					return
		remove_collision_exception_with(_thrown_off)
	_thrown_off = null


## Somewhere dry within a few meters of a boat (pier deck or shore), or INF.
func _landing_near(v: Node3D) -> Vector3:
	var world := get_tree().get_first_node_in_group("world_root")
	var sea: float = world.world_gen.sea_level if world and world.world_gen else 0.0
	var space := get_world_3d().direct_space_state
	var right: Vector3 = v.global_transform.basis.x
	var ahead: Vector3 = -v.global_transform.basis.z
	for offset in [right * 2.2, -right * 2.2, right * 3.5, -right * 3.5, ahead * 4.0, -ahead * 4.0, right * 5.0, -right * 5.0]:
		var p: Vector3 = v.global_position + offset
		var query := PhysicsRayQueryParameters3D.create(p + Vector3(0, 4, 0), p - Vector3(0, 6, 0))
		query.exclude = [v.get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and hit["position"].y > sea + 0.15:
			return hit["position"] + Vector3.UP * 0.2
	return Vector3.INF


# --- Carrying ---------------------------------------------------------------------------

## Puts down whatever is in the player's hands, just in front of them.
func drop_carried() -> void:
	if vehicle or swimming or thrown or busy:
		return  # (in the water there is nowhere to put it down)
	_put_down()


func _put_down() -> void:
	if GameState.carrying == "":
		return
	var job := GameState.carrying_job
	var item_id := GameState.put_down()
	var forward := Vector3(0, 0, -1).rotated(Vector3.UP, facing())
	var pos := global_position + forward * 0.9
	pos.y = global_position.y
	var world := get_tree().get_first_node_in_group("world_root")
	var dropped: Node3D = world.spawn_dropped_item(item_id, pos, facing())
	if job and dropped:
		dropped.set_meta("job_parcel", true)
		world.jobs.track_parcel(dropped)
