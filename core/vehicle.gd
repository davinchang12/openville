extends CharacterBody3D
const VehicleLights := preload("res://core/vehicle_lights.gd")
const VehicleDamage := preload("res://core/vehicle_damage.gd")
const VehicleSuspension := preload("res://core/vehicle_suspension.gd")
const VehicleStrike := preload("res://core/vehicle_strike.gd")
const VehicleSecurity := preload("res://core/vehicle_security.gd")
const VehicleHandling := preload("res://core/vehicle_handling.gd")
const VehicleGears := preload("res://core/vehicle_gears.gd")
const VehicleContact := preload("res://core/vehicle_contact.gd")
const VehicleWear := preload("res://core/vehicle_wear.gd")
const VehicleFittings := preload("res://core/vehicle_fittings.gd")
const FuelTrail := preload("res://core/fuel_trail.gd")
const Siren := preload("res://core/siren.gd")
const SkidMarks := preload("res://core/skid_marks.gd")
const Injury := preload("res://core/injury.gd")
const Crimes := preload("res://core/crimes.gd")
const CarCrew := preload("res://core/car_crew.gd")
const CarWindow := preload("res://core/car_window.gd")
const Screen := preload("res://core/screen.gd")
const Weather := preload("res://core/weather.gd")
const Trunks := preload("res://core/trunks.gd")
const Plates := preload("res://core/plates.gd")

## Crashes: an impact (speed into whatever was hit) above this does damage.
## How long it takes to open a door and get in (a scooter or a boat has none).
const DOOR_SECONDS := 0.5
const CRASH_FROM := 2.5
const CRASH_DAMAGE := 5.0       # health lost per m/s above CRASH_FROM (divided by "toughness")
const HURT_DRIVER_FROM := 12.0  # m/s: hard enough to hurt whoever drives
const HEARD_FROM := 7.0  # m/s: so hard that people in the street look round
## A trunk met with a corner throws the car round no faster than this (rad/s), and a bush or a
## sapling goes down before one that is this fast (m/s).
const THROWN_ROUND := 2.6
const RUNS_DOWN := 1.5
## Arcade vehicle driven by values from its JSON definition:
## max_speed (m/s), acceleration, braking, steering, and how it holds the road
## ("handling", see core/vehicle_handling.gd). Models face -Z.

const GRAVITY := 20.0

var vehicle_id := ""
var def: Dictionary = {}
var key := ""
## The color of its bodywork, one of its definition's "paints" ("": as it is drawn). Its
## key's, unless it was given one before `setup`.
var paint := ""
## What is on its number plates (core/plates.gd). Its key's, unless it was given one.
var plate := "":
	set(value):
		plate = value
		if _model:
			_model.plate = value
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
## Its gears and the note of its engine (null: it has no engine, or floats).
var gears: RefCounted
## What of it is broken: tyres, tank, glass, lamps, panels, dents (core/vehicle_wear.gd).
var wear: RefCounted
## What a workshop has put into it, and what that and its definition come to.
var fittings := VehicleFittings.new()
## Its bodywork as another vehicle meets it, in its own space, and what it weighs (kg).
var hull := AABB()
var mass := 1300.0
const USUAL_MASS := 1300.0
## Standing where someone parked it: its brakes are on, so a blow drags it along the road
## and it does not roll away.
var _held := false
## Taken out of the traffic by a crash, not by you: gone again once nobody is looking.
var left_behind := false
## Bought: nobody comes for it (see main.gd `_take_cars_back`).
var yours := false
## Who sits stunned at its wheel after a crash: they get out once it stands (see `crashed_out`).
var dazed := {}
## Who sat in its other seats then (seat -> who, as in core/car_crew.gd).
var also_in := {}
## Blue lights and a siren, where it has them.
var siren: Node3D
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
## Two wheels ("two_wheels" in its definition): how far it leans into a bend (degrees),
## how eagerly its front comes up ("wheelie"), and for a bicycle what pedalling costs
## ("pedal", energy a second). Empty for anything that stands by itself.
var two_wheels := {}
## The front wheel in the air: how far it is reared up (radians).
var rearing := 0.0
## On its side on the road, until someone picks it up.
var fallen := false
## Reared up further than this it goes over backwards; sliding further than this (radians)
## at speed it goes down on its side.
const GOES_OVER := 1.15
const GOES_DOWN := 0.62
const REARS_BY := 0.95        # rad/s while the front is being pulled up
const PEDALS_EASY := 0.6      # share of a bicycle's top speed without sprinting
const PEDALS_TIRED := 0.35    # and with no energy left
const SPRINT_COSTS := 2.4     # times what easy pedalling does
const KICKSTAND := 0.13       # rad it leans, standing by itself
## Burst tyres: what each takes off the top speed, drags (m/s²), and pulls to its side by.
const FLAT_TOP := 0.72
const FLAT_DRAG := 1.1
const FLAT_PULLS := 0.32      # rad/s at speed, a front one; a rear one a third of it
## A tank with a hole in it: litres a second, and a spot on the road this often (m, s).
const LEAKS := 0.35
const SPILL_EVERY := 0.8
const SPILL_SECONDS := 1.2
var _spilt_at := Vector3.INF
var _spilt_for := 0.0
## Vertical speed the vehicle keeps if the ground lets go of it (see _ride).
var _lift := 0.0
var _collider: CollisionShape3D
var _box_center := Vector3.ZERO
## Where the vehicle came to rest; while it is still there, parked, it does no work.
var _resting_at := Transform3D()
var _resting := false
## A boat ("water": true): core/boat.gd.
var water := false
## Litres in the tank; vehicles with "fuel_capacity" burn "fuel_per_km" as they drive
## (scaled for the game: a tank lasts tens of kilometres) and won't pull when empty.
var fuel := 0.0
var fuel_capacity := 0.0
var lights: Node3D
## 100 = new, 0 = burnt out. Low health smokes, then burns, then explodes (VehicleDamage).
var health := 100.0:
	set(value):
		health = value
		if damage:
			damage.set_process(true)  # (it sleeps while nothing smokes)
var wrecked := false
## Whoever last did it harm on purpose (a shot, a flame, a blast): what it does as it blows up is
## theirs too. Nobody's, once something else has hurt it that did not find it burning.
var hurt_by: Variant = null
var damage: Node3D
## Locked or not, the alarm, the window (see core/vehicle_security.gd).
var security: Node3D
## This try at the door: the window to break first, in seconds (0: the door opens).
var _break_in := 0.0
## The hardest impact this physics frame (for tests and effects).
var last_impact := 0.0
var _crash_cool := 0.0
## In a lesson: told how hard a crash was, instead of the harm it would have done.
var taught := Callable()
## Where this vehicle belongs: a wreck is towed back here (new again) once nobody's
## looking; a wrecked car the player took from traffic just disappears.
var home := Transform3D()
var _wrecked_for := 0.0
const TOW_AFTER := 90.0
const LEFT_FOR := 45.0  # s a car is left standing after a crash that was none of yours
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


## The body it had while somebody drove it in the traffic (core/traffic_car.gd `give_body`), set
## before `setup`: {} it gets one of its own.
var given := {}


## The other way round: what there is to see of it, for the car of the traffic it is from now on.
## This one is out of the world by then.
func give_body() -> Dictionary:
	if get_parent():
		get_parent().remove_child(self)
	_model.remove_child(security)
	security.queue_free()
	_model.be_close(true)
	_model.transform = Transform3D.IDENTITY
	remove_child(_model)
	lights.hazards = false
	lights.visible = true
	lights.set_process(true)
	queue_free()
	return {"model": _model, "lights": lights, "paint": paint, "plate": plate}


func setup(p_vehicle_id: String, p_def: Dictionary, p_key: String) -> void:
	vehicle_id = p_vehicle_id
	def = p_def
	key = p_key
	add_to_group("vehicle")
	add_to_group("interactable")
	collision_layer = 4
	water = bool(def.get("water", false))
	var on_wheels: bool = not water and not def.get("air", false)
	# (On wheels and afloat, others of their kind are met by mass: `_meet`, core/boat.gd. What
	# flies bumps into things as the engine has it.)
	collision_mask = ((1 | 4 | 8) if def.get("air", false) else (1 | 8)) | Trunks.LAYER
	floor_snap_length = 0.3
	mass = float(def.get("mass", USUAL_MASS))
	two_wheels = def.get("two_wheels", {})
	fuel_capacity = float(def.get("fuel_capacity", 0.0))
	fuel = fuel_capacity
	if water:
		floor_snap_length = 0.0
	if paint == "":
		paint = Content.paint_for(def, key)
	var model: Node3D = given["model"] if given.has("model") else Content.build_model(def.get("model", {}), paint)
	add_child(model)
	_model = model
	plate = plate if plate != "" else Plates.of(key)
	if given.has("lights"):
		lights = given["lights"]
	elif on_wheels:
		lights = VehicleLights.new()
		lights.setup(model)
		model.add_child(lights)
	wear = given["wear"] if given.has("wear") else VehicleWear.new()
	given = {}
	wear.setup(self, model)
	damage = VehicleDamage.new()
	damage.setup(self, model)
	add_child(damage)
	security = VehicleSecurity.new()
	security.setup(self, def, key)
	model.add_child(security)
	var bounds: AABB = model.get_meta("aabb")
	hull = bounds
	_reach = VehicleStrike.reach(bounds)
	_reach_radius = VehicleStrike.radius(_reach)
	if on_wheels:
		suspension = VehicleSuspension.new()
		suspension.setup(model)
		handling = VehicleHandling.new()
		handling.setup(def)
		if two_wheels:
			for wheel in model.wheels:
				suspension.rears_round = maxf(suspension.rears_round, wheel["center"].z)
			suspension.lean.y = KICKSTAND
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
		if on_wheels:
			gears = VehicleGears.new()
			gears.setup(def)
	if def.has("siren_sound"):
		siren = Siren.new()
		siren.setup(def)
		add_child(siren)
	fittings.fit(self)


## The horn; in a car with a siren, the siren on and off.
func honk() -> void:
	if siren:
		siren.switch(not siren.on)
	elif def.has("horn_sound"):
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
	var note := 0.75 + load_factor * 1.1
	var loud := -8.0 + load_factor * 6.0
	if gears:
		note = gears.note()
		loud = -9.0 + clampf(gears.revs, 0.0, 1.0) * 6.0
	note *= float(def.get("engine_pitch", 1.0))
	# (A browser is told of every change, and these are too small to hear.)
	if absf(note - _engine.pitch_scale) > 0.005:
		_engine.pitch_scale = note
	if absf(loud - _engine.volume_db) > 0.2:
		_engine.volume_db = loud


## What a practised driver gets out of the same tyres (core/skills.gd).
var skill := 1.0
## In the wind shadow of whoever is in front, more than 1 (core/races.gd).
var draft := 1.0


## 1 on a dry road, less in the wet (see Weather.grip()), a little more in good hands.
func _road_grip() -> float:
	var weather := get_tree().get_first_node_in_group("weather")
	return (weather.grip() if weather else 1.0) * skill


## Rides on the wheels: finds the ground where the vehicle is about to be and sets the
## vertical speed that keeps the wheels on it. In the air (nothing in reach, or the ground
## dropping away faster than a fall) gravity takes over until the wheels touch down.
func _ride(delta: float) -> void:
	var ahead := get_global_transform()
	ahead.origin += Vector3(get_velocity().x, 0, get_velocity().z) * delta
	suspension.probe(get_world_3d().direct_space_state, ahead)
	var fall := _lift - GRAVITY * delta
	if sunk and _water() and get_global_position().y < _sea.level:
		fall = maxf(fall, -SINK_SPEED)  # water holds it up: it sinks, it doesn't drop
	var follow: float = (suspension.height - get_global_position().y) / delta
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
	damage.set_process(true)
	if sunk:
		damage.douse()
		if siren:
			siren.switch(false)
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
	if driver != null:
		_held = false
	_resting = _resting and driver == null and is_zero_approx(speed) and _slip() == 0.0 and get_global_transform() == _resting_at
	return _resting


## After a physics step: standing still on the ground it just probed, nothing swaying any
## more. Decided here, not from what was true a frame ago: the vehicle may be moved between
## frames, and "was on the ground" says nothing about where it is now.
func _settle() -> void:
	if driver != null or not is_zero_approx(speed) or _slip() != 0.0 or not _on_wheels or absf(get_velocity().y) > 0.01 or not suspension.settled():
		return
	_held = true
	suspension.rest(get_global_position().y)
	_resting = true
	_resting_at = get_global_transform()
	if not dazed.is_empty():
		_crawl_out()


func display_name() -> String:
	return Content.display_name(def)


func can_interact(_player: Node) -> bool:
	return driver == null and not wrecked and not sunk  # (locked too: there is the window)


## Damage from outside (an explosion nearby, another car hitting us). `by`: whoever meant it.
func take_damage(amount: float, by: Node3D = null) -> void:
	if wrecked or sunk or amount <= 0.0:
		return
	if by != null or health > VehicleDamage.FIRE_BELOW:
		hurt_by = by
	health = maxf(0.0, health - amount / fittings.armour)
	if health <= 0.0:
		damage.explode()


func _ready() -> void:
	home = global_transform


## Health as saved: 0 means a wreck (no explosion on load).
func set_condition(value: float) -> void:
	health = clampf(value, 0.0, 100.0)
	hurt_by = null
	wrecked = health <= 0.0
	sunk = false
	damage.reset()
	if wrecked and lights:
		lights.visible = false
		lights.set_process(false)


func _tow_wreck(delta: float) -> void:
	if driver != null:
		return
	_wrecked_for += delta
	if _wrecked_for < (LEFT_FOR if left_behind and not wrecked else TOW_AFTER):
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
	hurt_by = null
	wrecked = false
	sunk = false
	_in_water = false
	fallen = false
	wear.mend()
	_tyres_changed()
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
	return Transform3D(Basis(Vector3.UP, atan2(-to_car.x, -to_car.z)), global_transform * Vector3(-side * maxf(1.9, hull.size.x * 0.5 + 0.9), 0.0, _model.seats[0][2] if not _model.seats.is_empty() else 0.0))


## Locked, the way in is the window: broken now, and that is a crime, heard as far as
## its alarm carries if it has one. Then it takes as long as the car's security says to
## reach in for the lock, and the door.
## One the police hold (core/impound.gd) is paid for first.
func door_tried(player: Node) -> bool:
	_break_in = 0.0
	if has_meta(&"impounded") and not get_tree().get_first_node_in_group("world_root").systems["impound"].pay(self):
		return false
	if not dazed.is_empty():
		GameState.report_crime("carjack", global_position, player)
		_crawl_out()
	if security.locked:
		security.smash()
		GameState.report_crime("car_alarm" if security.has_alarm else "break_in", global_position, player)
		_break_in = security.break_in_seconds()
	return true


func entry_seconds() -> float:
	return (0.0 if def.get("rider_visible", false) else DOOR_SECONDS) + _break_in


## A car people lock, standing where its owner left it.
func parked_by_owner() -> bool:
	return def.has("security") and not key.begins_with("taken:") and not key.begins_with("own:") and global_position.distance_to(home.origin) < 2.0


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


## How fast it goes sideways (m/s, + to its right).
func _slip() -> float:
	return handling.slip if handling else 0.0


## The handbrake: held by whoever drives (a land vehicle's rear wheels lock).
func handbraking() -> bool:
	return handling != null and handling.handbrake


func _physics_process(delta: float) -> void:
	if _left_alone():
		_crash_cool -= delta
		last_impact = 0.0
		if Screen.sparing and _far_off():
			_doze()
		return
	if handling and (speed != _speed_seen or get_rotation().y != _yaw_seen):
		handling.reset(get_rotation().y != _yaw_seen)
		_held = false
	_step(delta)
	_speed_seen = speed
	_yaw_seen = get_rotation().y


## Parked, which most are: a step of it would change nothing.
func _left_alone() -> bool:
	return _at_rest() and not (crewed or wear.leaking or wrecked or sunk or left_behind)


## One that is left alone this far from you (m) is asked again only after so long (s), where
## the device has little to spare.
const DOZES_FROM := 60.0
const DOZES := 0.25


## A city full of parked cars, and not one of them is called, nor its lamps: now and then it
## looks up. (Asleep it stays while it can: each that joins those who are called has the engine
## put all of them in order again.)
func _doze() -> void:
	set_physics_process(false)
	if lights:
		lights.nap()
	get_tree().create_timer(DOZES, false, true).timeout.connect(_look_up)


func _look_up() -> void:
	if not is_physics_processing() and _left_alone() and Screen.sparing and _far_off():
		_crash_cool = 0.0
		_doze()
		return
	set_physics_process(true)
	if lights:
		lights.set_process(lights.visible)  # (on a wreck there are none)


func _far_off() -> bool:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	return player != null and player.get_global_position().distance_squared_to(get_global_position()) > DOZES_FROM * DOZES_FROM


## What whoever drives asks of it: the pedals (-1 to 1), the wheel (+ to the left) and the
## handbrake (above 0: pulled).
func _controls() -> Vector3:
	if driver and driver.get("away"):
		return Vector3.ZERO  # (slumped over it: core/going_down.gd)
	return Vector3(Input.get_axis("move_back", "move_forward"), Input.get_axis("move_right", "move_left"),
			1.0 if Input.is_action_pressed("handbrake") else 0.0)


func _step(delta: float) -> void:
	if _rescue_if_fallen():
		return
	var max_speed: float = fittings.top_speed * draft
	var acceleration: float = fittings.pull
	var road := _road_grip()
	var braking: float = fittings.braking * road
	var steering := float(def.get("steering", 2.0))

	var throttle := 0.0
	var turn := 0.0
	var pulling := false
	# Where it stood before this step, turn included: the tail of a turning car swings.
	var was_at := get_global_transform()
	_crash_cool -= delta
	last_impact = 0.0
	if driver:
		fallen = false
		left_behind = false
	if health < 30.0:
		max_speed *= 0.6  # the engine coughs and loses power
	# Parked, a vehicle is dry (it was driven to where it stands), and sunk it stays sunk.
	var wade := 0.0 if sunk or _resting else _wade()
	if wade > 0.0:
		max_speed *= lerpf(1.0, WADE_CRAWL, wade)
	max_speed *= 1.0 - 0.5 * Weather.flooded_at(get_global_position())
	if wear.leaking:
		_leak(delta)
	if not wear.tyres.is_empty():
		max_speed *= pow(FLAT_TOP, wear.tyres.size())
	if wrecked or sunk or left_behind:
		_tow_wreck(delta)
	elif driver or crewed:
		var hands := _controls()
		throttle = hands.x
		turn = hands.y
		if driver != null and "sway" in driver:
			turn = clampf(turn + driver.sway * 0.42 * minf(1.0, absf(speed) / 6.0), -1.0, 1.0)  # (a drink or two)
		pulling = hands.z > 0.0
	elif _held:
		pulling = true
	if two_wheels and driver:
		max_speed *= _pedal(throttle, delta)
		_rear_up(throttle, delta)
	handling.handbrake = pulling
	var was_going := absf(speed)

	if fuel_capacity > 0.0 and fuel <= 0.0:
		throttle = minf(throttle, 0.0) if speed > 0.5 else 0.0  # out of fuel: brakes still work
	if pulling:
		# The rear wheels lock: they drag, and if they drive they no longer push.
		speed = move_toward(speed, 0.0, handling.handbrake_drag(road) * delta)
		throttle = minf(throttle, 0.0) if handling.drive_rear >= 0.5 else throttle
	if throttle > 0.0:
		# (No more than the driven tyres can put down: on a wet road they would spin first.)
		var engine: float = acceleration * gears.pull(speed / fittings.top_speed) if gears else acceleration
		var pull_most: float = handling.most_pull(engine, road)
		speed = move_toward(speed, max_speed * throttle, pull_most * delta)
	elif throttle < 0.0:
		if speed > 0.5:
			speed = move_toward(speed, 0.0, braking * delta)
		else:
			speed = move_toward(speed, -max_speed * 0.3, acceleration * 0.6 * delta)
	else:
		speed = move_toward(speed, 0.0, acceleration * 0.4 * delta)
	if not wear.tyres.is_empty():
		speed = move_toward(speed, 0.0, FLAT_DRAG * wear.tyres.size() * delta)
	if gears:
		gears.step(speed / maxf(fittings.top_speed, 1.0), absf(throttle), delta)
	if sunk:
		speed *= exp(-SINK_DRAG * delta)
	elif wade > 0.0 and absf(speed) > max_speed:
		speed = move_toward(speed, signf(speed) * max_speed, WADE_DRAG * wade * delta)

	if lights:
		lights.braking = driver != null and ((throttle < 0.0 and speed > 0.5) or (throttle > 0.0 and speed < -0.5))
		lights.reversing = speed < -0.3
		lights.signal_dir = (-1 if turn > 0.0 else 1) if driver != null and absf(turn) > 0.3 and absf(speed) > 1.0 else 0
		lights.beam = driver != null
		lights.lit = lights.beam or crewed

	# Steering only bites when moving, and flips when reversing (like a real car).
	var asked := turn * steering * clampf(absf(speed) / 4.0, 0.0, 1.0) * signf(speed)
	# The tyres decide (core/vehicle_handling.gd). In the air nothing steers.
	var pull := (absf(speed) - was_going) / delta
	if not wear.tyres.is_empty():
		asked += _flats_pull()
	asked *= 1.0 - minf(rearing, 1.0) * 0.8  # (nothing to steer with, up there)
	var yaw: float = handling.swing(handling.yaw_rate(asked, speed, road, pull), speed, on_ground, delta)
	rotation.y += yaw * delta
	speed = handling.step(speed, yaw, road, pull, on_ground, delta)
	if sunk:
		handling.slip *= exp(-SINK_DRAG * delta)
	_lean(pull, yaw)

	if fuel_capacity > 0.0 and driver:
		fuel = maxf(0.0, fuel - absf(speed) * delta / 1000.0 * float(def.get("fuel_per_km", 2.0)) * (0.4 + 0.6 * absf(throttle)))
	_update_engine_sound(max_speed)
	var forward := -get_global_transform().basis.z
	if _at_rest():
		return  # Parked: skip physics work entirely.
	var right := get_global_transform().basis.x
	var aside := _slip()
	velocity.x = forward.x * speed + right.x * aside
	velocity.z = forward.z * speed + right.z * aside
	_ride(delta)
	var before := get_velocity()
	move_and_slide()
	if aside != 0.0 and get_slide_collision_count() > 0:
		# Slid into something: what it let through sideways is what is left.
		var through := get_velocity().dot(right)
		if absf(through) < absf(aside):
			handling.slip = through
	_meet(delta)
	suspension.animate(get_global_position().y, delta)
	_skid()
	_crashes(before)
	_brush(before)
	_run_into(was_at, delta)
	if two_wheels and driver:
		_stay_up()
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
	var where := get_global_position()
	var way := Vector3.ZERO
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
		if collider and collider.has_meta(&"trunks"):
			normal = _off_the_bark(collider, c.get_collider_shape_index(), normal)
		var impact := -Vector3(before.x, 0, before.z).dot(normal)
		if impact > hardest:
			hardest = impact
			hit = collider
			where = c.get_position()
			way = normal
	if hardest <= 0.5:
		return
	if hit and hit.has_meta(&"trunks") and handling:
		# (It stands where it stands, and is thin: what does not meet it square on goes round it.)
		hardest = VehicleContact.post(self, where, Vector3(way.x, 0.0, way.z).normalized(), before, THROWN_ROUND)
		if hardest <= 0.5:
			return
		last_impact = maxf(last_impact, hardest)
		_crash(hardest, hit, before, where, way)
		return
	last_impact = maxf(last_impact, hardest)
	var flat_speed := Vector2(before.x, before.z).length()
	var head_on := clampf(hardest / maxf(flat_speed, 0.01), 0.0, 1.0)
	# Glancing blows scrape along; head-on ones stop the car dead and bounce it back a bit.
	speed = -speed * 0.15 if head_on > 0.8 else speed * (1.0 - 0.8 * head_on)
	_crash(hardest, hit, before, where, way)


## Which way a trunk is met: from its middle to the nearest of the box. (The engine says whichever
## way out is the shortest, and for one met with the car's edge that is to the side.)
func _off_the_bark(trunks: StaticBody3D, shape: int, normal: Vector3) -> Vector3:
	var stands := trunks.shape_owner_get_transform(trunks.shape_find_owner(shape))
	if stands.basis.y.y < 0.9:
		return normal  # (it lies)
	var at := global_transform.affine_inverse() * (trunks.global_transform * stands.origin)
	var half: Vector3 = (_collider.shape as BoxShape3D).size * 0.5
	var out := Vector3(clampf(at.x, _box_center.x - half.x, _box_center.x + half.x) - at.x, 0.0, clampf(at.z, _box_center.z - half.z, _box_center.z + half.z) - at.z)
	return (global_basis * out).normalized() if out.length() > 0.02 else normal


## Bushes and saplings give way: they go down, and each takes a little of the speed.
func _brush(before: Vector3) -> void:
	var going := Vector2(before.x, before.z).length()
	if going < RUNS_DOWN or not on_ground or sunk:
		return
	var inside := global_transform.affine_inverse()
	for one: Array in Trunks.cells(global_position, _reach_radius):
		var all: PackedFloat32Array = one[0].standing[one[1]]
		for i in range(0, all.size(), Trunks.PLANT):
			var gives: Vector2 = one[0].kind_of(int(all[i + 6])).gives
			if gives.x <= 0.0 or all[i + 3] <= 0.0:
				continue
			var at := inside * Vector3(all[i], all[i + 2], all[i + 1])
			var reach := gives.x * all[i + 3] * 0.6
			if absf(at.y) > 1.5 or at.x < hull.position.x - reach or at.x > hull.end.x + reach or at.z < hull.position.z - reach or at.z > hull.end.z + reach:
				continue
			speed *= 1.0 - gives.y * all[i + 3]
			Audio.play_at("sounds/swish.wav", global_position, clampf(-16.0 + going * 0.5, -16.0, -4.0), randf_range(0.5, 0.65))
			get_tree().call_group("terrain", "run_down", one[0], one[1], i, before)


## A crash at `hardest` m/s, into a wall, another car (`hit`) or the ground: the dent, the
## noise, and what it does to whoever drives. `before` is how the vehicle was moving;
## the metal is pushed along `way` at `where`.
func _crash(hardest: float, hit: Object, before: Vector3, where := Vector3.ZERO, way := Vector3.ZERO) -> void:
	if hardest < CRASH_FROM or _crash_cool > 0.0 or sunk:
		return  # (under water nothing hits hard enough to dent or to hear)
	_crash_cool = 0.4
	if taught.is_valid():
		taught.call(hardest)
		return
	var amount := (hardest - CRASH_FROM) * CRASH_DAMAGE / float(def.get("toughness", 1.0))
	take_damage(amount)
	if way != Vector3.ZERO:
		wear.blow(where, way, hardest)
	Audio.play_at("sounds/crash.wav", global_position, clampf(-12.0 + hardest, -12.0, 6.0), randf_range(0.9, 1.1))
	if driver and hardest > HEARD_FROM:
		var world := get_tree().get_first_node_in_group("world_root")
		var reactions: Node = world.systems.get("reactions") if world else null
		if reactions and reactions.can_process():
			reactions.happened("crash", global_position, self)
	if driver:
		var rig := get_tree().get_first_node_in_group("camera_rig")
		if rig:
			rig.shake(clampf(hardest / 20.0, 0.1, 1.0))
		if _rider_in_the_open():
			_jolt_rider(hardest, before)
		elif hardest > HURT_DRIVER_FROM:
			GameState.hurt((hardest - HURT_DRIVER_FROM) * 3.0)


## Every other vehicle this one touches: they part along the ground, each gets its share of
## the blow by its mass (core/vehicle_contact.gd). Of two that both move, one asks.
func _meet(delta: float) -> void:
	var near := _reach_radius + LONGEST
	for group: StringName in [&"vehicle", &"on_wheels"]:
		for other: Node3D in Nearby.around(group, get_global_position(), near):
			if other == self or not other.is_inside_tree():
				continue
			var apart := other.global_position - get_global_position()
			var reach: float = _reach_radius + other._reach_radius
			if apart.x * apart.x + apart.z * apart.z > reach * reach:
				continue
			if group == &"vehicle" and (other.water or (not other._resting and other.get_instance_id() < get_instance_id())):
				continue
			if group == &"on_wheels" and (other.mind.shoulders == self or other.mind.as_well() == self):
				continue  # (that one moves this one over: TrafficCar._shoulder)
			var before := get_velocity()
			var hit := VehicleContact.meet(self, other, delta)
			if hit.is_empty() or float(hit["closing"]) <= 0.5:
				continue
			var normal: Vector3 = hit["normal"]
			last_impact = maxf(last_impact, hit["one"])
			_ram(-before.dot(normal))
			_crash(hit["one"], other, before, hit["at"], normal)
			if is_instance_valid(other) and other.has_method("knocked"):
				other.knocked(hit["other"], hit["at"], -normal, self)


## No vehicle reaches further than this from its middle (m).
const LONGEST := 7.0


## Another vehicle ran into this one, as hard as a wall at `hard` m/s: what `_crash` is for
## the one that did the asking.
func knocked(hard: float, where: Vector3, way: Vector3, by: Node3D) -> void:
	last_impact = maxf(last_impact, hard)
	if hard > VehicleWear.BENDS and driver == null and security.locked and security.has_alarm:
		security.sound_alarm()
	_crash(hard, by, velocity, where, way)


## How it moves along the ground, and how it turns (see core/vehicle_contact.gd).
func moving() -> Vector3:
	var out := -global_transform.basis.z * speed + global_transform.basis.x * _slip()
	out.y = 0.0
	return out


func spinning() -> float:
	return handling.yaw + handling.spin if handling else 0.0


## A blow changes its speed by `change` and its turning by `turn`.
func shove(change: Vector3, turn: float, _by: Node3D = null) -> void:
	speed += change.dot(-global_transform.basis.z)
	if handling:
		handling.slip += change.dot(global_transform.basis.x)
		handling.spin += turn
	_speed_seen = speed
	_resting = false


func nudge(offset: Vector3) -> void:
	global_position += offset
	_resting = false


## Out of the traffic at the speed it had there, with its brakes on.
func thrown_in(going: Vector3, turning: float) -> void:
	speed = going.dot(-global_transform.basis.z)
	if handling:
		handling.slip = going.dot(global_transform.basis.x)
		handling.spin = turning
	_speed_seen = speed
	_yaw_seen = rotation.y
	_held = true


## Somebody is still at the wheel, dazed, and `others` in the other seats.
func seat_dazed(who: Dictionary, others := {}) -> void:
	dazed = who
	also_in = others
	var side: float = get_tree().get_first_node_in_group("world_root")._driving_side()
	for at: int in [0] + others.keys():
		var one: Dictionary = who if at == 0 else others[at]
		if _model.who_sits(at):
			continue  # (as they sat in it before it came off the road)
		_model.sit(at, one["look"], side)
		if one.get("down", false):
			_model.slump(at)


## The driver of a car the traffic lost to a crash comes to and gets out: to have it out
## with you, or away from you, as they are.
func _crawl_out() -> void:
	var world := get_tree().get_first_node_in_group("world_root")
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var who := dazed
	var others := also_in
	dazed = {}
	also_in = {}
	left_behind = true
	for at: int in [0] + others.keys():
		_model.sit(at, null, 1.0)
		CarCrew.put_out(world, who if at == 0 else others[at], at, global_transform, player, hull.end.z, hull.size.x * 0.5)


## The seats with someone in them who can be hit through the glass (yours is not among
## them: core/shots.gd): dazed after a crash, or along with you.
func seats_taken() -> Array:
	var out: Array = also_in.keys() if not dazed.is_empty() else []
	if not dazed.is_empty():
		out.append(0)
	for one: Node3D in _riding():
		out.append(one._place)
	return out


func _riding() -> Array:
	return CarCrew.CarGunner.riders_of(self)


func driver_spot() -> Vector3:
	return _model.global_transform * CarWindow.seen_of(self, 0, get_tree().get_first_node_in_group("world_root")._driving_side())


## Hit where they sit. True: it was the last they could take.
func occupant_hit(at: int, _part: StringName, harm: float, by: Node3D) -> bool:
	for one: Node3D in _riding():
		if one._place == at:
			one.take_hit(harm, by)
			return one.state == "down"
	var who: Dictionary = dazed if at == 0 else also_in.get(at, {})
	if who.is_empty() or who.get("down", false):
		return false
	who["health"] = float(who.get("health", 100.0)) - harm
	who["down"] = who["health"] <= 0.0
	if who["down"]:
		_model.slump(at)
	return who["down"]


## What is broken and what is fitted, for a save, and back.
func state_to_dict() -> Dictionary:
	var out: Dictionary = wear.to_dict()
	if not fittings.fitted.is_empty():
		out["fitted"] = fittings.fitted.duplicate()
	if yours:
		out["yours"] = true
	return out


func state_from_dict(data: Dictionary) -> void:
	wear.from_dict(data)
	fittings.restore(self, data.get("fitted", {}))
	yours = bool(data.get("yours", false))
	_tyres_changed()


# --- Broken things ------------------------------------------------------------------------

## A tyre lets go (`wheel` as in its model's `wheels`): it drags, pulls to that side, and
## that corner drives on its rim.
func burst_tyre(wheel: int) -> void:
	if handling == null or fittings.run_flat or not wear.burst(wheel):
		return
	Audio.play_at("sounds/tyre_burst.wav", global_position, 2.0, randf_range(0.92, 1.08))
	_tyres_changed()
	_resting = false
	if two_wheels and driver and absf(speed) > 7.0:
		_fall_off(0.5)


func _tyres_changed() -> void:
	if handling == null:
		return
	var gone := [0, 0]
	for i in suspension.wheels.size():
		var rear := 1 if suspension.wheels[i]["rest"].z > 0.0 else 0
		var flat: bool = wear.tyres.has(i)
		gone[rear] += 1 if flat else 0
		suspension.sag(i, _model.wheels[i]["radius"] * _model.FLAT_SHARE if flat and i < _model.wheels.size() else 0.0)
	handling.burst(gone[0], suspension.wheels.size() - _rear_wheels.size(), gone[1], _rear_wheels.size())


## What the burst tyres turn it by (rad/s, + to the left).
func _flats_pull() -> float:
	var out := 0.0
	for i: int in wear.tyres:
		var at: Vector3 = _model.wheels[i]["center"]
		out -= signf(at.x) * FLAT_PULLS * (1.0 if at.z < 0.0 else 0.33)
	return out * clampf(speed / 10.0, -1.0, 1.0)


## A hole in the tank: it leaves a trail of fuel until it is empty, and fire follows that.
func hole_tank() -> void:
	if fuel_capacity > 0.0 and fuel > 0.0 and not sunk:
		wear.leaking = true
		_spilt_at = Vector3.INF


## The windows gone.
func break_glass() -> void:
	if wear.break_glass():
		security.scatter_glass()


## Where the tank is: under the back.
func tank_spot() -> Vector3:
	return global_transform * Vector3(0.0, 0.0, hull.end.z * 0.7)


func _leak(delta: float) -> void:
	if sunk or fuel <= 0.0:
		wear.leaking = false
		return
	fuel = maxf(0.0, fuel - LEAKS * delta)
	_spilt_for += delta
	var at := tank_spot()
	if _spilt_at.distance_to(at) > SPILL_EVERY or (_spilt_at.distance_to(at) > 0.3 and _spilt_for > SPILL_SECONDS):
		_spilt_at = at
		_spilt_for = 0.0
		var trail := FuelTrail.of(get_tree())
		trail.spill(at)
		if damage.burning():
			trail.light(at)


## Fire has reached the tank.
func catch_fire() -> void:
	if not wrecked and not sunk and health > VehicleDamage.FIRE_BELOW:
		health = VehicleDamage.FIRE_BELOW - 0.5


## Shot at. `part`: what of it was hit ("tyre", "tank", "glass", "body": core/hit_volumes.gd).
func struck_by_shot(part: StringName, harm: float, from: Node3D, point: Vector3) -> void:
	var at_you: bool = driver != null and driver.is_in_group("player") and from != driver
	match part:
		&"tyre":
			burst_tyre(VehicleWear.wheel_near(_model, point, 1.6))
		&"tank":
			if wear.leaking and not at_you:
				FuelTrail.of(get_tree()).light(tank_spot(), 4.0)
			hole_tank()
		&"glass":
			break_glass()
	var wears := harm * (0.3 if part == &"body" or part == &"tank" else 0.1)
	if at_you:
		wears = clampf((health - SHOT_AT_LEAST) * float(def.get("toughness", 1.0)) * fittings.armour / SHOT_SHARE, 0.0, wears * SHOT_AT_YOURS)
	take_hit(wears, from)


func take_hit(harm: float, from: Node3D) -> void:
	take_damage(harm * SHOT_SHARE / float(def.get("toughness", 1.0)), from)


## What a hit made for a body does to a car.
const SHOT_SHARE := 0.6
## The car you drive takes this much of it from those who fire at you, who are many, and is
## left with this much health. It smokes, and its tank runs out; it is a crash or a flame
## that sets it on fire, not their bullets: from behind that took one of them ten seconds.
const SHOT_AT_YOURS := 0.5
const SHOT_AT_LEAST := 20.0


# --- Two wheels and leaning ---------------------------------------------------------------

## What the body does by itself: back as it pulls away and down at the nose as it brakes,
## out of a bend on four wheels ("soft" in its handling: how much), into it on two.
func _lean(pull: float, yaw: float) -> void:
	var sideways := speed * yaw
	if two_wheels:
		var most := deg_to_rad(float(two_wheels.get("lean", 45.0)))
		if fallen:
			suspension.lean = Vector2(0.0, PI * 0.46)
		elif driver == null and absf(speed) < 0.5:
			suspension.lean = Vector2(0.0, KICKSTAND)
		else:
			suspension.lean = Vector2(rearing, clampf(atan2(sideways, 9.8), -most, most))
		return
	var soft: float = handling.soft
	suspension.lean = Vector2(clampf(pull, -12.0, 12.0) * 0.0032, clampf(-sideways, -14.0, 14.0) * 0.0052) * soft if on_ground and absf(speed) > 0.3 else Vector2.ZERO


## Pedalling: the share of the top speed the legs are good for, and what it costs them.
func _pedal(throttle: float, delta: float) -> float:
	var cost := float(two_wheels.get("pedal", 0.0))
	if cost <= 0.0:
		return 1.0
	var sprinting := Input.is_action_pressed("run") and GameState.energy > 0.0
	if throttle > 0.0:
		GameState.drain_energy(cost * (SPRINT_COSTS if sprinting else 1.0) * throttle * delta)
	return PEDALS_TIRED if GameState.energy <= 0.0 else (1.0 if sprinting else PEDALS_EASY)


## Pulling the front up: hold run with the throttle open. Let go and it comes down; hold it
## too long and you go over the back.
func _rear_up(throttle: float, delta: float) -> void:
	var eager := float(two_wheels.get("wheelie", 0.0))
	if eager > 0.0 and throttle > 0.3 and speed > 2.0 and on_ground and Input.is_action_pressed("run"):
		rearing += REARS_BY * eager * delta
		if rearing > GOES_OVER:
			_fall_off(0.35)
	else:
		rearing = move_toward(rearing, 0.0, 2.4 * delta)


## A slide that has gone too far on two wheels ends on its side.
func _stay_up() -> void:
	if handling.sliding and absf(speed) > 6.0 and handling.angle(speed) > GOES_DOWN:
		_fall_off(0.4)


## The rider comes off, hurt by this share of the speed, and it slides on by itself.
func _fall_off(share: float) -> void:
	var rider := driver
	rearing = 0.0
	fallen = true
	if rider == null:
		return
	var going := moving()
	GameState.hurt(Injury.hit(going.length() * share))
	if driver == rider and rider.has_method("throw"):
		rider.throw(Injury.pitch(going))


## Where whoever drives it sits, leaning as it leans, and the pose they sit in.
func saddle() -> Transform3D:
	if not _model.seats.is_empty():
		var world := get_tree().get_first_node_in_group("world_root")
		return _model.global_transform * _model.seat_at(0, world._driving_side() if world else 1.0)
	return _model.global_transform * Transform3D(Basis.IDENTITY, Content.vec3(def.get("seat", [0, 0, 0])))


func sitting() -> String:
	return "ride" if _model.seats.is_empty() else "drive"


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
		fallen = not two_wheels.is_empty()
		rider.throw(Injury.pitch(before))


## Who the vehicle moved onto in this step (see core/vehicle_strike.gd). Asked only by a
## vehicle that moved: parked, or standing with someone at the wheel, it asks nothing.
func _run_into(was_at: Transform3D, delta: float) -> void:
	if sunk or was_at == global_transform:
		return
	people_lookups += 1
	var examined_before := people_examined
	var here := get_global_position()
	var to_before := Transform3D()
	var to_now := Transform3D()
	var near := _reach_radius * _reach_radius
	var people := Nearby.around(&"npc", here, _reach_radius) + Nearby.around(&"animal", here, _reach_radius)
	var player := get_tree().get_first_node_in_group("player")
	if player and player.get("vehicle") == null:
		people.append(player)
	for person: Node3D in people:
		var at := person.global_position
		if Vector2(at.x - here.x, at.z - here.z).length_squared() > near:
			continue
		if people_examined == examined_before:
			to_before = was_at.affine_inverse()
			to_now = get_global_transform().affine_inverse()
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
		var animal := person.is_in_group("animal")
		if animal and not person.heavy():
			continue
		if driver and not animal:
			GameState.report_crime("run_over_cop" if person.is_in_group("police") else "run_over", at, driver)
		speed *= PERSON_SLOWS
		take_damage(Injury.hit(closing) * PERSON_DENT / float(def.get("toughness", 1.0)))
		if driver and _rider_in_the_open():
			_jolt_rider(closing * PERSON_JOLT, get_velocity())
