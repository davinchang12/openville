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

const WALK_SPEED := 4.0
const RUN_SPEED := 8.0
const AIM_SPEED := 2.4
const JUMP_VELOCITY := 6.5
const GRAVITY := 20.0
const INTERACT_RANGE := 2.6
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

## Systems that may move the player in a step of their own (climbing, diving, cover): each is
## asked in turn, `move_player(player, delta) -> bool`, and one that says true has done it.
var movers: Array[Node] = []
var camera_rig: Node3D
## Your weapons (core/gunplay.gd), and whether one is up: then you walk, facing where the
## camera looks.
var gunplay: Node
var aiming := false
var vehicle: Node3D = null
var focus: Node3D = null
## At a car's door, getting in: {"car", "left"} (the car, and the seconds still to go),
## or empty. See `get_in`.
var getting_in := {}
## Afloat. Worked out again every physics frame from the water's depth at the feet, so
## nothing that moves the player (a save, the hospital, a boat) has to keep it right.
var swimming := false
## Tumbling after a blow: no walking, punching, using or dropping until you are up.
var thrown := false
## How fast the body really came down in the last step (m/s), whatever `velocity` says.
var _descent := 0.0
## How fast the last landing was (m/s), whether it hurt or not.
var last_landing := 0.0

var _model: Node3D
var _collider: CollisionShape3D
var _held: Node3D
var _highlighted: Node3D
var _step_timer := 0.0
var _sea: Node3D
var _sea_looked := false
var phone: Control  # core/phone.gd: open, a gamepad's buttons are for it
static var _glow: StandardMaterial3D


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | 4 | 8
	floor_snap_length = 0.3

	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	_collider = CollisionShape3D.new()
	_collider.shape = capsule
	_collider.position.y = 0.9
	add_child(_collider)

	_model = Humanoid.new()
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
	_tick_fists(delta)
	if _thrown_off:
		_solid_again()
	if vehicle:
		# In the vehicle's seat, leaning as it leans.
		var seat: Transform3D = vehicle.saddle()
		global_position = seat.origin
		_model.global_basis = seat.basis
		focus = null
		return

	for mover in movers:
		if not thrown and mover.move_player(self, delta):
			return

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

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var yaw: float = camera_rig.yaw if camera_rig else 0.0
	var direction := Vector3(input.x, 0, input.y).rotated(Vector3.UP, yaw)
	var moving := direction.length() > 0.1
	if not getting_in.is_empty() and _at_the_door(delta, moving):
		return
	var running := moving and Input.is_action_pressed("run") and GameState.energy > 0.0 and GameState.carrying == "" and not aiming

	var move_speed := RUN_SPEED if running else AIM_SPEED if aiming else WALK_SPEED
	if swimming:
		move_speed = SWIM_FAST_SPEED if running else SWIM_SPEED
		GameState.drain_energy((SWIM_FAST_ENERGY_PER_SECOND if running else SWIM_ENERGY_PER_SECOND) * delta)
		if GameState.energy <= 0.0:
			GameState.hurt(DROWN_PER_SECOND * delta)
	else:
		# Wading: the deeper the water, the slower the going.
		move_speed *= lerpf(1.0, WADE_SLOWEST, clampf(deep / SWIM_DEPTH, 0.0, 1.0))
		if running:
			GameState.drain_energy(RUN_ENERGY_PER_SECOND * delta)

	velocity.x = direction.x * move_speed
	velocity.z = direction.z * move_speed
	if swimming:
		# Afloat: no gravity and no jumping. The body is drawn to where it floats, fast
		# enough to come up from the bottom and soft enough to bob after a plunge.
		var rise := clampf((deep - FLOAT_DEPTH) * 3.0, -1.5, 3.0)
		velocity.y = lerpf(velocity.y, rise, minf(1.0, 8.0 * delta))
	elif is_on_floor():
		if Input.is_action_just_pressed("jump") and not (phone and phone.has_the_pad()) and not dodge(direction):
			velocity.y = JUMP_VELOCITY
	else:
		velocity.y -= GRAVITY * delta
	if _dodging > 0.0:
		velocity.x = _aside.x
		velocity.z = _aside.z
	_move(delta)

	if aiming:
		_model.rotation.y = lerp_angle(_model.rotation.y, yaw, minf(1.0, 18.0 * delta))
		_model.heading = angle_difference(_model.rotation.y, atan2(-direction.x, -direction.z)) if moving else 0.0
	elif moving and _dodging <= 0.0:
		var target_angle := atan2(-direction.x, -direction.z)
		_model.rotation.y = lerp_angle(_model.rotation.y, target_angle, 12.0 * delta)
	var ground_speed := Vector2(velocity.x, velocity.z).length()
	if swimming:
		_model.swim(ground_speed, delta, FLOAT_DEPTH)
	else:
		_model.animate(ground_speed, delta)
	_footsteps(ground_speed if deep < 0.3 else 0.0, delta)
	update_focus()


## One step of the body, and what the ground does to it: coming down on it from the air
## hurts by how fast (nothing when afloat: the water takes it).
func _move(delta: float) -> void:
	# The speed halfway through this step: the ground is met somewhere inside it. (At
	# the end of the step it reads up to a third of a m/s too fast, which made a 3 m
	# drop land at exactly the 11 m/s that is still free, or a hair over.)
	var falling := -velocity.y - GRAVITY * delta * 0.5
	# Down a slope too steep to stand on, that speed keeps gathering gravity while the
	# slope turns the motion aside: a 3 m bank at 50° read 14.2 m/s where a sheer 3 m
	# drop lands at 10.8. So no faster than the body was really coming down a step ago,
	# plus what one step of free fall adds.
	falling = minf(falling, _descent + GRAVITY * delta)
	var in_air := not is_on_floor()
	var height := global_position.y
	move_and_slide()
	_descent = (height - global_position.y) / delta
	# (Water deep enough to float in takes the fall, even if you touch the bottom.)
	if in_air and is_on_floor() and water_depth() < SWIM_DEPTH:
		last_landing = falling
		var harm := Injury.landing(falling)
		if harm > 0.0:
			_jolt(harm)
			GameState.hurt(harm)
			if GameState.health <= 0.0 and thrown:
				_end_tumble()  # (the hospital has you: you don't wake up there still tumbling)


## A blow felt: the thud of a body and the camera shaken by how much it hurt.
func _jolt(harm: float) -> void:
	Audio.play_at("sounds/thud.wav", global_position + Vector3.UP * 0.5, clampf(-8.0 + harm / 8.0, -8.0, 4.0), randf_range(0.9, 1.1))
	if camera_rig:
		camera_rig.shake(clampf(harm / 50.0, 0.15, 1.0))


## How far the feet are under the water (m), 0 when dry. Free above the surface.
func water_depth() -> float:
	if not _sea_looked:
		_sea_looked = true
		var world := get_tree().get_first_node_in_group("world_root")
		_sea = world.get("water") if world else null
	return _sea.depth(global_position) if _sea else 0.0


func _set_swimming(now: bool) -> void:
	if now == swimming:
		return
	swimming = now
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
		_step_timer = 0.3 if ground_speed > WALK_SPEED + 0.5 else 0.48
		Audio.play_at("sounds/footstep_%d.wav" % randi_range(1, 3), global_position, -10.0, randf_range(0.9, 1.1))


## Finds the closest usable thing within reach and makes it glow softly.
func update_focus() -> void:
	var best: Node3D = null
	var best_distance := INTERACT_RANGE
	# (Through all of them, not through core/nearby.gd: a view is drawn up for whoever
	# asks first in a step and pays when several ask. Here one asks, and going through
	# the 39 things in the city cost 42 µs a frame against 107 through a view.)
	for node in get_tree().get_nodes_in_group("interactable"):
		if node.is_queued_for_deletion():
			continue
		var offset: Vector3 = node.global_position - global_position
		if absf(offset.y) > 3.0:
			continue  # on another floor (or fallen out of the world)
		offset.y = 0.0
		var distance := offset.length()
		if distance < best_distance and node.can_interact(self):
			best = node
			best_distance = distance
	focus = best
	_set_highlight(best)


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
	if thrown:
		return
	if event is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return  # (that click is how the game gets the mouse)
	if event is InputEventJoypadMotion and phone and phone.visible:
		return  # (the triggers zoom the phone's map)
	if event.is_action_pressed("interact"):
		if vehicle:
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
	elif event.is_action_pressed("attack") and not (gunplay and gunplay.armed()):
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
	if vehicle or swimming or thrown or _punch_cool > 0.0:
		return null
	var tool: Dictionary = gunplay.weapon().def if gunplay and gunplay.weapon() and gunplay.usable() else {}
	if tool.get("class", "") != "melee":
		tool = {}
	_punch_cool = 1.0 / float(tool["rate"]) if not tool.is_empty() else PUNCH_COOLDOWN
	_model.punch()
	if not tool.is_empty():
		Audio.play_at("sounds/swing.wav", global_position + Vector3.UP * 1.2, -8.0, randf_range(0.92, 1.08))
	var reach := float(tool.get("reach", PUNCH_REACH))
	var forward := Vector3(0, 0, -1).rotated(Vector3.UP, facing())
	var target: Node3D = null
	var best := reach
	for npc in Nearby.around(&"npc", global_position, reach):
		var to: Vector3 = npc.global_position - global_position
		to.y = 0.0
		var distance := to.length()
		if distance < best and distance > 0.01 and forward.dot(to / distance) > PUNCH_CONE and npc.visible and npc.has_method("take_hit"):
			best = distance
			target = npc
	if target:
		target.take_hit(float(tool.get("damage", PUNCH_DAMAGE)) * _weight_of_blow(target), self)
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
	if _dodging > 0.0 or vehicle or swimming or thrown:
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
func take_hit(damage: float, _from: Node3D) -> void:
	if thrown:
		return
	if _dodging > 0.0:
		_counter_left = COUNTER_SECONDS
		return
	_hurt(damage)


## A bullet that found you (core/shots.gd), at the wheel through the glass too.
func struck_by_shot(_part: StringName, damage: float, _from: Node3D, point: Vector3) -> void:
	var harm := minf(damage * SHOT_SHARE, SHOT_MOST)
	Audio.play_at("sounds/thud.wav", point, -12.0, randf_range(1.2, 1.4))
	_hurt(harm)


## Armour takes it first, and what gets through is yours.
func _hurt(harm: float) -> void:
	if camera_rig:
		camera_rig.shake(clampf(harm / 40.0, 0.08, 0.5))
	GameState.hurt(GameState.wear_down(harm))


# --- Blows ------------------------------------------------------------------------------

## Lying where you landed before you are up again.
const LIE_SECONDS := 1.0
## What the ground takes off a body sliding along it (m/s²).
const SLIDE_DRAG := 14.0
## Still in the air after the throw (you are on the ground at the moment of the blow, so
## the floor under you says nothing until you have left it).
var _flying := false
var _lying := 0.0
var _tipped := 0.0
var _face_down := false
## The vehicle you were thrown off: you pass through it until you are clear of it.
var _thrown_off: PhysicsBody3D


## Run into by something moving at `velocity` relative to you (see core/injury.gd).
## Too slow to hurt, it is a push and you keep your feet.
func struck(velocity: Vector3, _by: Node) -> void:
	if thrown or vehicle:
		return  # (nothing more lands on someone in the air or on the ground; in a
		        # vehicle it is the vehicle that is hit)
	var harm := Injury.hit(Vector3(velocity.x, 0.0, velocity.z).length())
	if harm <= 0.0:
		return
	_jolt(harm)
	GameState.hurt(GameState.wear_down(harm))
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
		# Wasted by the blow: the hospital has you next. On your feet for it, not in the
		# seat you were thrown from.
		_model.set_pose("stand")
		return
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
	else:
		velocity.y -= GRAVITY * delta  # slid over an edge: on down, as you lie
	_move(delta)


func _end_tumble() -> void:
	thrown = false
	_model.set_pose("swim" if swimming else "stand")


## On your feet now, wherever you are (for whoever puts you somewhere else).
func get_up() -> void:
	getting_in = {}  # (put somewhere else: not at that door any more)
	if thrown:
		_end_tumble()


# --- Vehicles ---------------------------------------------------------------------------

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
	getting_in = {"car": car, "left": seconds}


## A step at the door: standing there, facing the car, until it is done. Walking off, or
## the car gone or no longer to be got into, and it is off. True: this step was that.
func _at_the_door(delta: float, moving: bool) -> bool:
	var car: Node3D = getting_in["car"]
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
	thrown = false
	vehicle = v
	v.driver = self
	swimming = false
	visible = bool(v.def.get("rider_visible", false)) or not v._model.seats.is_empty()
	_model.set_pose(v.sitting())
	_collider.disabled = true
	velocity = Vector3.ZERO
	if camera_rig:
		camera_rig.target = v


func exit_vehicle() -> void:
	if vehicle == null:
		return
	var v := vehicle
	var step_off: Vector3 = v.global_position + v.global_transform.basis.x * 1.6 + Vector3.UP * 0.2
	if v.get("water"):
		# Off a boat onto a pier or the shore where one is in reach, otherwise over the
		# side into the water.
		var landing := _landing_near(v)
		if landing != Vector3.INF:
			step_off = landing
		else:
			# Afloat where it is deep enough; in the shallows, on the bottom (1.35 m
			# down would be inside the sea floor there).
			step_off.y = v.global_position.y - FLOAT_DEPTH
			var query := PhysicsRayQueryParameters3D.create(step_off + Vector3(0, 6, 0), step_off, 1)
			var bottom := get_world_3d().direct_space_state.intersect_ray(query)
			if not bottom.is_empty():
				step_off.y = bottom["position"].y + 0.1
	v.driver = null
	vehicle = null
	# Step off on the right-hand side of the vehicle.
	global_position = step_off
	_model.rotation = Vector3(0.0, v.rotation.y, 0.0)
	_model.set_pose("stand")
	visible = true
	_collider.disabled = false
	if camera_rig:
		camera_rig.target = self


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
	if vehicle or swimming or thrown:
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
