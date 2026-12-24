extends CharacterBody3D
const VehicleLights := preload("res://core/vehicle_lights.gd")
const VehicleDamage := preload("res://core/vehicle_damage.gd")
const VehicleSuspension := preload("res://core/vehicle_suspension.gd")
const VehicleStrike := preload("res://core/vehicle_strike.gd")
const VehicleSecurity := preload("res://core/vehicle_security.gd")
const VehicleHandling := preload("res://core/vehicle_handling.gd")
const SkidMarks := preload("res://core/skid_marks.gd")
const Injury := preload("res://core/injury.gd")
const Crimes := preload("res://core/crimes.gd")

## Crashes: an impact (speed into whatever was hit) above this does damage.
## How long it takes to open a door and get in (a scooter or a boat has none).
const DOOR_SECONDS := 0.5
const CRASH_FROM := 2.5
const CRASH_DAMAGE := 5.0       # health lost per m/s above CRASH_FROM (divided by "toughness")
const HURT_DRIVER_FROM := 12.0  # m/s: hard enough to hurt whoever drives
## Arcade vehicle driven by values from its JSON definition:
## max_speed (m/s), acceleration, braking, steering, and how it holds the road
## ("handling", see core/vehicle_handling.gd). Models face -Z.

const GRAVITY := 20.0
## Boats need at least this much water (m below sea level) under the bow.
const SHALLOW := 0.6

var vehicle_id := ""
var def: Dictionary = {}
var key := ""
## The color of its bodywork, one of its definition's "paints" ("": as it is drawn). Its
## key's, unless it was given one before `setup`.
var paint := ""
var driver: Node = null
## Somebody else is at the wheel, who has their own `_controls` (core/patrol_boat.gd).
var crewed := false
var speed := 0.0
var _engine: AudioStreamPlayer3D
## The visual model leans with the ground (pitch and roll); the body stays upright so
## driving behaves the same on any slope.
var _model: Node3D
## Land vehicles ride on their wheels (VehicleSuspension): the wheels find the ground, the
## body follows them, and the collision box hangs above the road, tilted like the model.
var suspension: RefCounted
## Land vehicles: which way they really move (core/vehicle_handling.gd): `speed` is along
## the nose, `handling.slip` sideways.
var handling: RefCounted
## `speed` and the heading as this vehicle's own step left them. Changed in between, the
## vehicle was put somewhere by hand (towed, a test, a save), and its slide is forgotten.
var _speed_seen := 0.0
var _yaw_seen := 0.0
## The rear wheels (indices into suspension.wheels), and where each last touched the road
## while sliding (empty when not sliding): the skid marks run from there.
var _rear_wheels: Array[int] = []
var _skid_from: Array[Vector3] = []
## Locked by the handbrake, the rear tyres leave rubber from this speed (m/s).
const SKID_FROM := 2.0
## Wheels on the ground (or, failing that, the belly). Boats: never.
var on_ground := false
## Standing on its wheels, on the world itself. On its belly it may be lying on something
## that can leave (another car), so only a vehicle on its wheels may go to rest.
var _on_wheels := false
## Vertical speed the vehicle keeps if the ground lets go of it (see _ride).
var _lift := 0.0
var _collider: CollisionShape3D
var _box_center := Vector3.ZERO
## Where the vehicle came to rest; while it is still there, parked, it does no work.
var _resting_at := Transform3D()
var _resting := false
## Boats ("water": true) float at sea level and stop where the water gets shallow.
var water := false
## Litres in the tank; vehicles with "fuel_capacity" burn "fuel_per_km" as they drive
## (scaled for the game: a tank lasts tens of kilometres) and won't pull when empty.
var fuel := 0.0
var fuel_capacity := 0.0
var _bob_time := 0.0
var lights: Node3D
## 100 = new, 0 = burnt out. Low health smokes, then burns, then explodes (VehicleDamage).
var health := 100.0
var wrecked := false
var damage: Node3D
## Locked or not, the alarm, the window (see core/vehicle_security.gd).
var security: Node3D
## This try at the door: the window to break first, in seconds (0: the door opens).
var _break_in := 0.0
## The hardest impact this physics frame (for tests and effects).
var last_impact := 0.0
var _crash_cool := 0.0
## Where this vehicle belongs: a wreck is towed back here (new again) once nobody's
## looking; a wrecked car the player took from traffic just disappears.
var home := Transform3D()
var _wrecked_for := 0.0
const TOW_AFTER := 90.0
const TOW_UNSEEN := 60.0  # m from the camera: far enough that nobody sees it go or come back

## Water. A land vehicle asks one thing, how deep its wheels stand (Water.depth at its
## origin, which is where the tyres touch the ground), and the rest follows:
##   0                 dry
##   up to wade_depth  wading: the deeper, the slower; it drives out again, unharmed
##   deeper            flooded: `sunk` from then on. The engine is dead, whoever drove is
##                     out, and it goes down to the bed and lies there, like a wreck,
##                     until it is towed home (see _tow_wreck) and comes back dry.
## A sunk vehicle is still a vehicle on its wheels: it rides the bed like the road, only
## with no engine, the water's drag, and a slow fall instead of gravity.
const WADE_CRAWL := 0.15  # share of its top speed left when the water is at the limit
const WADE_DRAG := 25.0   # m/s² the water takes off anything going faster than that
const SINK_SPEED := 0.45  # m/s down through the water: slow enough to watch it go
const SINK_DRAG := 3.0    # 1/s: it coasts a third of a second's worth of its speed (at 20 m/s, under 7 m)
const SINK_NOSE := 0.21   # rad (12°): the engine's end goes down first
const SPLASH_FROM := 0.12  # m of water before it counts as going in
var sunk := false
## Deeper than this the engine floods. The top of the wheels, unless the definition says
## otherwise ("wade_depth"): about where water reaches a car's air intake and exhaust,
## and with a scooter's small wheels its whole engine.
var wade_depth := 0.5
var _sea: Node3D
var _in_water := false
## Times it had to ask the sea how deep it stands (for the performance test).
var depth_lookups := 0

## People. They have no collider to stop a vehicle, so a vehicle that moved asks who it
## moved onto (see core/vehicle_strike.gd) and they are `struck` with the speed of the
## part of it that met them. A blow that hurts is the driver's crime, costs the vehicle a
## tenth of its speed (what a bin costs) and dents it by a fifth of the harm done.
const PERSON_SLOWS := 0.9
const PERSON_DENT := 0.2
## A rider in the open (a scooter) is hurt by a crash as anyone hit is (Injury.hit, from
## 3 m/s), not as a driver in a shell is (from HURT_DRIVER_FROM), and from this impact on
## is thrown off. 6 m/s is 22 km/h into something solid: below it you keep your seat
## (walls get brushed all the time), at it you lose 15 health, flat out head-on (16 m/s) 65.
const THROWN_FROM := 6.0
## Running a person over is a softer thing to hit than a wall: half its speed, to the rider.
const PERSON_JOLT := 0.5
## Coming down, the springs take this much of the landing speed; what is left is a crash
## like any other. 7.5 m/s is a 1.4 m drop, so with CRASH_FROM a drop of 2.5 m costs
## nothing, 5 m costs a car 21 health, 10 m 50, and from 9.5 m it hurts the driver too.
const LANDING_SOAK := 7.5
var _reach := AABB()
var _reach_radius := 0.0
## Times it looked for people in its way, and how many it had to look at closely.
var people_lookups := 0
var people_examined := 0


func setup(p_vehicle_id: String, p_def: Dictionary, p_key: String) -> void:
	vehicle_id = p_vehicle_id
	def = p_def
	key = p_key
	add_to_group("vehicle")
	add_to_group("interactable")
	collision_layer = 4
	collision_mask = 1 | 4 | 8
	floor_snap_length = 0.3
	water = bool(def.get("water", false))
	var on_wheels: bool = not water and not def.get("air", false)
	fuel_capacity = float(def.get("fuel_capacity", 0.0))
	fuel = fuel_capacity
	if water:
		floor_snap_length = 0.0
	if paint == "":
		paint = Content.paint_for(def, key)
	var model := Content.build_model(def.get("model", {}), paint)
	add_child(model)
	_model = model
	if on_wheels:
		lights = VehicleLights.new()
		lights.setup(model)
		model.add_child(lights)
	damage = VehicleDamage.new()
	damage.setup(self, model)
	add_child(damage)
	security = VehicleSecurity.new()
	security.setup(self, def, key)
	model.add_child(security)
	var bounds: AABB = model.get_meta("aabb")
	_reach = VehicleStrike.reach(bounds)
	_reach_radius = VehicleStrike.radius(_reach)
	if on_wheels:
		suspension = VehicleSuspension.new()
		suspension.setup(model)
		handling = VehicleHandling.new()
		handling.setup(def)
		for i in suspension.wheels.size():
			if suspension.wheels[i]["rest"].z > 0.0:
				_rear_wheels.append(i)  # (models face -Z: the rear is +Z)
		bounds = VehicleSuspension.body_box(bounds)
		wade_depth = float(def.get("wade_depth", suspension.wheel_top if suspension.wheel_top > 0.0 else wade_depth))
	var shape := BoxShape3D.new()
	shape.size = bounds.size
	_collider = CollisionShape3D.new()
	_collider.shape = shape
	_box_center = bounds.get_center()
	_collider.position = _box_center
	add_child(_collider)
	if def.has("engine_sound"):
		_engine = Audio.loop_player(String(def["engine_sound"]), -4.0)
		add_child(_engine)


func honk() -> void:
	if def.has("horn_sound"):
		Audio.play_at(String(def["horn_sound"]), global_position, 2.0)


func _update_engine_sound(max_speed: float) -> void:
	if _engine == null:
		return
	var running := (driver != null or absf(speed) > 0.3) and not sunk
	if running and not _engine.playing:
		_engine.play()
	elif not running and _engine.playing:
		_engine.stop()
	var load_factor := absf(speed) / maxf(1.0, max_speed)
	_engine.pitch_scale = float(def.get("engine_pitch", 1.0)) * (0.75 + load_factor * 1.1)
	_engine.volume_db = -8.0 + load_factor * 6.0


## Boats: hold the water line with a gentle bob, and run aground before reaching land.
func _sail(delta: float, forward: Vector3) -> void:
	var world := get_tree().get_first_node_in_group("world_root")
	var gen: RefCounted = world.world_gen if world else null
	if gen == null:
		return
	_bob_time += delta
	if absf(speed) > 0.1:
		var bow: Vector3 = global_position + forward * signf(speed) * 3.2 + forward * speed * delta
		if gen.height(bow.x, bow.z) > gen.sea_level - SHALLOW:
			speed = 0.0  # too shallow ahead: the boat stops short of the shore
	var level: float = gen.sea_level + float(def.get("float_height", 0.0)) + sin(_bob_time * 1.4) * 0.05
	velocity = forward * speed
	velocity.y = (level - global_position.y) * 4.0
	move_and_slide()
	# Nose lifts a little with speed; the hull rocks on the swell.
	_model.rotation.x = -absf(speed) * 0.006 + sin(_bob_time * 1.1) * 0.02
	_model.rotation.z = sin(_bob_time * 0.9) * 0.03


## 1 on a dry road, less in the wet (see Weather.grip()).
func _road_grip() -> float:
	var weather := get_tree().get_first_node_in_group("weather")
	return weather.grip() if weather else 1.0


## Rides on the wheels: finds the ground where the vehicle is about to be and sets the
## vertical speed that keeps the wheels on it. In the air (nothing in reach, or the ground
## dropping away faster than a fall) gravity takes over until the wheels touch down.
func _ride(delta: float) -> void:
	var ahead := global_transform
	ahead.origin += Vector3(velocity.x, 0, velocity.z) * delta
	suspension.probe(get_world_3d().direct_space_state, ahead)
	var fall := _lift - GRAVITY * delta
	if sunk and _water() and global_position.y < _sea.level:
		fall = maxf(fall, -SINK_SPEED)  # water holds it up: it sinks, it doesn't drop
	var follow: float = (suspension.height - global_position.y) / delta
	var flying := not on_ground
	if suspension.hits > 0 and follow >= fall:
		velocity.y = follow
		# Leaving the ground, the vehicle keeps the climb of the slope it was on (a ramp
		# launches it), not the one-frame kick of a curb (which would throw it in the air).
		_lift = speed * tan(suspension.pitch)
		if flying:
			_land(_lift - fall)  # onto a slope that falls away under it, softer
		on_ground = true
		_on_wheels = true
	elif is_on_floor():
		velocity.y = 0.0  # no wheel reaches the ground: resting on its belly
		_lift = 0.0
		if flying:
			_land(-fall)
		on_ground = true
		_on_wheels = false
	else:
		velocity.y = fall
		_lift = fall
		on_ground = false
		_on_wheels = false
	if suspension.hits > 0:
		_tilt_box(suspension.pitch, suspension.roll)
	elif sunk:
		suspension.pitch = -SINK_NOSE
		_stop_at_bed()


## Back on the ground at `closing` m/s. The springs take the first of it.
func _land(closing: float) -> void:
	var hard := closing - LANDING_SOAK
	if hard <= 0.5:
		return
	last_impact = maxf(last_impact, hard)
	_crash(hard, null, velocity)


## How deep the wheels stand in water (m), 0 when dry. Above the surface this is one
## comparison; only under it is the sea asked, which looks up the ground there.
func _depth() -> float:
	if _water() == null or global_position.y >= _sea.level:
		return 0.0
	depth_lookups += 1
	return _sea.depth(global_position)


## The sea (null in a world without one).
func _water() -> Node3D:
	if _sea == null:
		var world := get_tree().get_first_node_in_group("world_root")
		_sea = world.get("water") if world else null
	return _sea


## Wading or flooding, by how deep the wheels stand. Returns the share of wade_depth the
## water has reached (0 dry, up to 1), for the drag.
func _wade() -> float:
	var deep := _depth()
	if deep <= 0.0:
		_in_water = false
		return 0.0
	if deep >= SPLASH_FROM and not _in_water:
		_in_water = true
		_splash()
	if deep < wade_depth:
		return deep / wade_depth
	_flood()
	return 1.0


func _splash() -> void:
	var hard := Vector2(speed, velocity.y).length()
	Audio.play_at("sounds/vehicle_splash.wav", global_position, clampf(-9.0 + hard * 0.8, -9.0, 6.0), randf_range(0.9, 1.1))


## Water in the engine: that was that. Whoever drove is put out beside it.
func _flood() -> void:
	if not _in_water:
		_splash()  # dropped straight in, off a pier or a bridge
	var was_driven := driver != null
	set_sunk(true)
	_wrecked_for = 0.0
	if was_driven:
		driver.exit_vehicle()
		GameState.notify(Content.t("vehicle_flooded"))


## Under water for good (until it is towed home), or dry again. Also how a saved game
## puts a vehicle back on the bed: no splash, nobody to put out.
func set_sunk(value: bool) -> void:
	sunk = value
	_in_water = value
	if sunk:
		damage.douse()
	if lights:
		lights.visible = not (sunk or wrecked)
		lights.set_process(not (sunk or wrecked))


## Sinking with nothing under the wheels to find (far from the player the ground has no
## collision): the bed is where the sea says it is, and there it stops.
func _stop_at_bed() -> void:
	if _water() == null:
		return
	var bed: float = _sea.level - _sea.over_ground(global_position.x, global_position.z)
	if global_position.y + velocity.y * get_physics_process_delta_time() > bed:
		return
	global_position.y = bed
	velocity = Vector3.ZERO
	speed = 0.0
	suspension.pitch = 0.0
	suspension.rest(bed)
	_resting = true
	_resting_at = global_transform


## The collision box leans with the wheels, so it keeps its clearance on a slope.
func _tilt_box(pitch: float, roll: float) -> void:
	var tilt := Basis.from_euler(Vector3(pitch, 0, roll))
	if tilt.is_equal_approx(_collider.basis):
		return
	_collider.transform = Transform3D(tilt, tilt * _box_center)


## Parked where it came to rest: no physics work until someone drives it or moves it.
## Moved by hand (towed home, put somewhere), it wakes up and finds the ground again.
func _at_rest() -> bool:
	_resting = _resting and driver == null and is_zero_approx(speed) and _slip() == 0.0 and global_transform == _resting_at
	return _resting


## After a physics step: standing still on the ground it just probed, nothing swaying any
## more. Decided here, not from what was true a frame ago: the vehicle may be moved between
## frames, and "was on the ground" says nothing about where it is now.
func _settle() -> void:
	if driver != null or not is_zero_approx(speed) or _slip() != 0.0 or not _on_wheels or absf(velocity.y) > 0.01 or not suspension.settled():
		return
	suspension.rest(global_position.y)
	_resting = true
	_resting_at = global_transform


func display_name() -> String:
	return Content.display_name(def)


func can_interact(_player: Node) -> bool:
	return driver == null and not wrecked and not sunk  # (locked too: there is the window)


## Damage from outside (an explosion nearby, another car hitting us).
func take_damage(amount: float) -> void:
	if wrecked or sunk or amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	if health <= 0.0:
		damage.explode()


func _ready() -> void:
	home = global_transform


## Health as saved: 0 means a wreck (no explosion on load).
func set_condition(value: float) -> void:
	health = clampf(value, 0.0, 100.0)
	wrecked = health <= 0.0
	sunk = false
	damage.reset()
	if wrecked and lights:
		lights.visible = false
		lights.set_process(false)


func _tow_wreck(delta: float) -> void:
	_wrecked_for += delta
	if _wrecked_for < TOW_AFTER or driver != null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_to(global_position) < TOW_UNSEEN:
		return
	if key.begins_with("taken:"):
		queue_free()
		return
	# Nor may anyone be standing where it comes back: a new car would pop up in front of them.
	if camera and camera.global_position.distance_to(home.origin) < TOW_UNSEEN:
		return
	_wrecked_for = 0.0
	global_transform = home
	speed = 0.0
	velocity = Vector3.ZERO
	_lift = 0.0  # (or it lands at home with the speed of whatever fall it was in)
	if handling:
		handling.reset()
	fuel = fuel_capacity
	repair()
	security.set_window(false)  # (a new car: whole, and locked as it was; not so at a pump)


## Back to new: repaired, or put back at its spawn.
func repair() -> void:
	health = 100.0
	wrecked = false
	sunk = false
	_in_water = false
	damage.reset()


## Going for it: at its door (see player.gd `get_in`).
func interact(player: Node) -> void:
	if driver == null:
		player.get_in(self)


## Where you stand to get in, facing it: beside the driver's door (on the side away from
## the kerb they drive by). A scooter or a boat has no door, and you are on at once.
func door() -> Transform3D:
	var side: float = get_tree().get_first_node_in_group("world_root")._driving_side()
	var to_car := global_transform.basis.x * side
	return Transform3D(Basis(Vector3.UP, atan2(-to_car.x, -to_car.z)), global_position - to_car * 1.9)


## Locked, the way in is the window: broken now, and that is a crime, heard as far as
## its alarm carries if it has one. Then it takes as long as the car's security says to
## reach in for the lock, and the door.
## One the police hold (core/impound.gd) is paid for first.
func door_tried(player: Node) -> bool:
	_break_in = 0.0
	if has_meta(&"impounded") and not get_tree().get_first_node_in_group("world_root").systems["impound"].pay(self):
		return false
	if security.locked:
		security.smash()
		GameState.report_crime("car_alarm" if security.has_alarm else "break_in", global_position, player)
		_break_in = security.break_in_seconds()
	return true


func entry_seconds() -> float:
	return (0.0 if def.get("rider_visible", false) else DOOR_SECONDS) + _break_in


## A car people lock, standing where its owner left it.
func parked_by_owner() -> bool:
	return def.has("security") and not key.begins_with("taken:") and global_position.distance_to(home.origin) < 2.0


## Getting into someone's parked car is a theft. (With its window broken for it, that was
## the crime.)
func got_in(player: Node) -> void:
	if _break_in == 0.0 and parked_by_owner():
		GameState.report_crime("car_theft", global_position, player)
	player.enter_vehicle(self)


## Below anything in the world (the sea floor is around -30 m): something pushed us
## through the ground. Put the vehicle back on it rather than let it fall forever.
const FELL_OUT_Y := -120.0


func _rescue_if_fallen() -> bool:
	if global_position.y > FELL_OUT_Y:
		return false
	var world := get_tree().get_first_node_in_group("world_root")
	if world == null:
		return false
	global_position = world.surface_at(global_position.x, global_position.z) + Vector3.UP
	velocity = Vector3.ZERO
	speed = 0.0
	_lift = 0.0  # (or it lands with the speed of the fall it was saved from)
	if handling:
		handling.reset()  # (or it lands sliding the way it fell)
	return true


## How fast it goes sideways (m/s, + to its right); boats: 0.
func _slip() -> float:
	return handling.slip if handling else 0.0


## The handbrake: held by whoever drives (a land vehicle's rear wheels lock).
func handbraking() -> bool:
	return handling != null and handling.handbrake


func _physics_process(delta: float) -> void:
	if handling and (speed != _speed_seen or rotation.y != _yaw_seen):
		handling.reset()
	_step(delta)
	_speed_seen = speed
	_yaw_seen = rotation.y


## What whoever drives asks of it: the pedals (-1 to 1), the wheel (+ to the left) and the
## handbrake (above 0: pulled).
func _controls() -> Vector3:
	return Vector3(Input.get_axis("move_back", "move_forward"), Input.get_axis("move_right", "move_left"),
			1.0 if Input.is_action_pressed("handbrake") else 0.0)


func _step(delta: float) -> void:
	if _rescue_if_fallen():
		return
	var max_speed := float(def.get("max_speed", 15.0))
	var acceleration := float(def.get("acceleration", 6.0))
	var road := _road_grip()
	var braking := float(def.get("braking", 12.0)) * road
	var steering := float(def.get("steering", 2.0))

	var throttle := 0.0
	var turn := 0.0
	var pulling := false
	# Where it stood before this step, turn included: the tail of a turning car swings.
	var was_at := global_transform
	_crash_cool -= delta
	last_impact = 0.0
	if health < 30.0:
		max_speed *= 0.6  # the engine coughs and loses power
	# Parked, a vehicle is dry (it was driven to where it stands), and sunk it stays sunk.
	var wade := 0.0 if water or sunk or _resting else _wade()
	if wade > 0.0:
		max_speed *= lerpf(1.0, WADE_CRAWL, wade)
	if wrecked or sunk:
		_tow_wreck(delta)
	elif driver or crewed:
		var hands := _controls()
		throttle = hands.x
		turn = hands.y
		pulling = hands.z > 0.0
	if handling:
		handling.handbrake = pulling
	var was_going := absf(speed)

	if fuel_capacity > 0.0 and fuel <= 0.0:
		throttle = minf(throttle, 0.0) if speed > 0.5 else 0.0  # out of fuel: brakes still work
	if pulling and not water:
		# The rear wheels lock: they drag, and if they drive they no longer push.
		speed = move_toward(speed, 0.0, handling.handbrake_drag(road) * delta)
		throttle = minf(throttle, 0.0) if handling.drive_rear >= 0.5 else throttle
	if throttle > 0.0:
		# (No more than the driven tyres can put down: on a wet road they would spin first.)
		var pull_most: float = handling.most_pull(acceleration, road) if handling else acceleration
		speed = move_toward(speed, max_speed * throttle, pull_most * delta)
	elif throttle < 0.0:
		if speed > 0.5:
			speed = move_toward(speed, 0.0, braking * delta)
		else:
			speed = move_toward(speed, -max_speed * 0.3, acceleration * 0.6 * delta)
	else:
		speed = move_toward(speed, 0.0, acceleration * 0.4 * delta)
	if sunk:
		speed *= exp(-SINK_DRAG * delta)
	elif wade > 0.0 and absf(speed) > max_speed:
		speed = move_toward(speed, signf(speed) * max_speed, WADE_DRAG * wade * delta)

	if lights:
		lights.braking = driver != null and ((throttle < 0.0 and speed > 0.5) or (throttle > 0.0 and speed < -0.5))
		lights.reversing = speed < -0.3
		lights.signal_dir = (-1 if turn > 0.0 else 1) if driver != null and absf(turn) > 0.3 and absf(speed) > 1.0 else 0
		lights.beam = driver != null

	# Steering only bites when moving, and flips when reversing (like a real car).
	var asked := turn * steering * clampf(absf(speed) / 4.0, 0.0, 1.0) * signf(speed)
	if handling == null:
		rotation.y += asked * road * delta  # a boat: the water gives as the road does
	else:
		# Land: the tyres decide (core/vehicle_handling.gd). In the air nothing steers.
		var pull := (absf(speed) - was_going) / delta
		var yaw: float = handling.yaw_rate(asked, speed, road, pull) if on_ground else 0.0
		rotation.y += yaw * delta
		speed = handling.step(speed, yaw, road, pull, on_ground, delta)
		if sunk:
			handling.slip *= exp(-SINK_DRAG * delta)

	if fuel_capacity > 0.0 and driver:
		fuel = maxf(0.0, fuel - absf(speed) * delta / 1000.0 * float(def.get("fuel_per_km", 2.0)) * (0.4 + 0.6 * absf(throttle)))
	_update_engine_sound(max_speed)
	var forward := -global_transform.basis.z
	if water:
		_sail(delta, forward)
		return
	if _at_rest():
		return  # Parked: skip physics work entirely.
	var right := global_transform.basis.x
	var aside := _slip()
	velocity.x = forward.x * speed + right.x * aside
	velocity.z = forward.z * speed + right.z * aside
	_ride(delta)
	var before := velocity
	move_and_slide()
	if aside != 0.0 and get_slide_collision_count() > 0:
		# Slid into something: what it let through sideways is what is left.
		var through := velocity.dot(right)
		if absf(through) < absf(aside):
			handling.slip = through
	suspension.animate(global_position.y, delta)
	_skid()
	_crashes(before)
	_run_into(was_at, delta)
	_settle()


## Rubber on the road: the rear tyres leave a mark while they slide (a slide past their
## grip, or locked by the handbrake at speed). Not sliding, this is one comparison.
func _skid() -> void:
	var scrubbing: bool = on_ground and (handling.sliding or (handling.handbrake and absf(speed) > SKID_FROM))
	if not scrubbing:
		_skid_from.clear()
		return
	var marks: Node = SkidMarks.of(get_tree())
	for k in _rear_wheels.size():
		var at: Vector3 = suspension.contact_point(_rear_wheels[k])
		if k < _skid_from.size():
			marks.lay(_skid_from[k], at, 0.2)
			_skid_from[k] = at
		else:
			_skid_from.append(at)


## What we hit this frame, and how hard: the part of our velocity going into it.
func _crashes(before: Vector3) -> void:
	var hardest := 0.0
	var hit: Object = null
	var knocked: Array[Object] = []
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var normal := c.get_normal()
		if normal.y > 0.6:
			continue  # the ground
		var collider := c.get_collider()
		if collider and collider.has_method("knock"):
			# One slide can touch the same prop several times: it is still one hit.
			if not knocked.has(collider):
				knocked.append(collider)
				collider.knock(before, c.get_position())
				_ram(Vector2(before.x, before.z).length())
				speed *= 0.9  # a bin or a sign barely slows a car down
			continue
		var impact := -Vector3(before.x, 0, before.z).dot(normal)
		if impact > hardest:
			hardest = impact
			hit = collider
	if hardest <= 0.5:
		return
	last_impact = maxf(last_impact, hardest)
	var flat_speed := Vector2(before.x, before.z).length()
	var head_on := clampf(hardest / maxf(flat_speed, 0.01), 0.0, 1.0)
	# Glancing blows scrape along; head-on ones stop the car dead and bounce it back a bit.
	speed = -speed * 0.15 if head_on > 0.8 else speed * (1.0 - 0.8 * head_on)
	_crash(hardest, hit, before)


## A crash at `hardest` m/s, into a wall, another car (`hit`) or the ground: the dent, the
## noise, and what it does to whoever drives. `before` is how the vehicle was moving.
func _crash(hardest: float, hit: Object, before: Vector3) -> void:
	if hardest < CRASH_FROM or _crash_cool > 0.0 or sunk:
		return  # (under water nothing hits hard enough to dent or to hear)
	_crash_cool = 0.4
	var amount := (hardest - CRASH_FROM) * CRASH_DAMAGE / float(def.get("toughness", 1.0))
	take_damage(amount)
	if hit and hit != self and hit.has_method("take_damage"):
		hit.take_damage(amount * 0.8)
	if hit is Node and (hit.is_in_group("vehicle") or hit.is_in_group("on_wheels")):
		_ram(hardest)
	Audio.play_at("sounds/crash.wav", global_position, clampf(-12.0 + hardest, -12.0, 6.0), randf_range(0.9, 1.1))
	if driver:
		var rig := get_tree().get_first_node_in_group("camera_rig")
		if rig:
			rig.shake(clampf(hardest / 20.0, 0.1, 1.0))
		if _rider_in_the_open():
			_jolt_rider(hardest, before)
		elif hardest > HURT_DRIVER_FROM:
			GameState.hurt((hardest - HURT_DRIVER_FROM) * 3.0)


## Someone's car, or the street's bins and signs, driven into at `impact` m/s.
func _ram(impact: float) -> void:
	if driver and impact >= Crimes.RAM_FROM:
		GameState.report_crime("damage", global_position, driver)


## A scooter's rider has nothing around them; a car's driver, and a boat's, has.
func _rider_in_the_open() -> bool:
	return not water and bool(def.get("rider_visible", false))


## What an impact does to a rider in the open: hurt as anyone hit at that speed, and from
## THROWN_FROM thrown off, the way they were going.
func _jolt_rider(impact: float, before: Vector3) -> void:
	var rider := driver
	if rider == null:
		return
	GameState.hurt(Injury.hit(impact))
	# (Wasted by it, they are already out and at the hospital.)
	if impact >= THROWN_FROM and driver == rider and rider.has_method("throw"):
		rider.throw(Injury.pitch(before))


## Who the vehicle moved onto in this step (see core/vehicle_strike.gd). Asked only by a
## vehicle that moved: parked, or standing with someone at the wheel, it asks nothing.
func _run_into(was_at: Transform3D, delta: float) -> void:
	if sunk or was_at == global_transform:
		return
	people_lookups += 1
	var examined_before := people_examined
	var here := global_position
	var to_before := Transform3D()
	var to_now := Transform3D()
	var near := _reach_radius * _reach_radius
	var people := Nearby.around(&"npc", here, _reach_radius)
	var player := get_tree().get_first_node_in_group("player")
	if player and player.get("vehicle") == null:
		people.append(player)
	for person: Node3D in people:
		var at := person.global_position
		if Vector2(at.x - here.x, at.z - here.z).length_squared() > near:
			continue
		if people_examined == examined_before:
			to_before = was_at.affine_inverse()
			to_now = global_transform.affine_inverse()
		people_examined += 1
		var lying: Variant = person.get("state")
		if lying == "thrown" or lying == "down" or not person.visible:
			continue  # (out of sight is asleep far away, or riding in a taxi: not there)
		if not VehicleStrike.moved_onto(_reach, to_before, to_now, at):
			continue
		var blow := VehicleStrike.velocity_at(was_at, to_now, at, delta)
		var closing := Vector2(blow.x, blow.z).length()
		person.struck(blow, driver)
		if Injury.hit(closing) <= 0.0:
			continue  # a nudge at walking pace: they get out of the way, and that is all
		if driver:
			GameState.report_crime("run_over_cop" if person.is_in_group("police") else "run_over", at, driver)
		speed *= PERSON_SLOWS
		take_damage(Injury.hit(closing) * PERSON_DENT / float(def.get("toughness", 1.0)))
		if driver and _rider_in_the_open():
			_jolt_rider(closing * PERSON_JOLT, velocity)
