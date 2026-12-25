extends "res://core/vehicle.gd"
## A boat: a vehicle ("water": true) that a hull holds up. The body goes over the level sea, as
## the engine's physics wants it; the model on it rides what is seen of the water, on springs:
##
##   the swell    heaves it, and lifts the bow and one side before the other, the more the
##                shorter the hull (core/swell.gd).
##   planing      a light hull with power climbs over its own bow wave: nose up and slow to
##                gain at first, then flat on the water, fast, and drawing less of it.
##   the turn     a rudder turns the hull, not the way it goes: it swings its stern out and
##                slides until the keel bites. What is heavy takes its time over that.
##   the ground   less water than it draws, and it is aground: it scrapes to a stop, and only
##                backs off to where it is deeper.
##   water inside a hard knock, shots or fire hole it. It settles, slows, lists, and in the end
##                goes down, and lies on the bed until it is fetched.
##
## What it does of all this is numbers in its definition's "hull" (CONTRIBUTING.md).
## Whoever has the helm is `driver` (the player), a crew of its own (`crewed`) or a `pilot` (anything with
## `hands(boat) -> Vector3`: core/skipper.gd). Lying where it belongs with nobody aboard, it is
## tied up: what the sea or a bump takes off its place it comes back to.

## Broke through a wave at this many m/s: spray (core/wakes.gd).
signal slapped(hard: float)
## A hole in it; and gone down.
signal foundered

const Swell := preload("res://core/swell.gd")

## No boat goes where there is less water than this (m), whatever it draws.
const SHALLOW := 0.6
const GOES_TO := 160.0  # m from the camera: beyond it nobody sees a hull move on the swell
const PADDLES := 0.9    # m/s with an empty tank
const COASTS := 0.12    # m/s² the last of the way is lost by
## What is solid of it goes no deeper than this (m): on sand it is the sand that stops it, over
## a stretch (_keep_off_the_ground), and not a wall.
const SOLID_TO := 0.15
## Asleep it looks up again after so long (s).
const NAP := 0.6
## This near you (m, and half its length) it goes in every step of the game, whatever the device.
const CLOSE := 20.0
const SCRAPES := 40.0   # m/s² the sand takes off it
const TIED := 4.0       # m from its place: still on its ropes
## A knock this hard (m/s) holes it, and by how much more each m/s does (of what it holds, a
## second); what a shot does; what the pump throws out again while the engine runs.
const HOLED_FROM := 7.0
const HOLE := 0.0045
const SHOT_HOLE := 0.0006
const PUMPS := 0.006
const GOES_DOWN_AT := 0.55  # m/s, once it is full

var pilot: Object
## How long (s) the step it is taking lasts: more than one of the game's, some of them.
var goes_for := 1.0 / 60.0
var slip := 0.0  # m/s to its right
var yaw_rate := 0.0
## How far it is up on the water (0 in it, 1 planing).
var planing := 0.0
var aground := false
## How much of what it can hold is water (1: it founders), and how fast more comes in.
var filled := 0.0
var holes := 0.0
## Under sail just now, its engine still.
var under_sail := false
## How the model rides: heave (m), pitch and roll (rad, bow and right side up).
var riding := Vector3.ZERO

var _shape: Dictionary = {}
var _rigging := {}  # what stands over the hull: "mast", "sails" (set) and "furled"
var _going := Vector3.ZERO
var _half := Vector2.ONE  # half its length, half its beam
var _over := 0.0  # m of water under it
var _sounded := 0.0
var _sounded_at := Vector3.INF
var _awake := true
var _owed := 0.0  # s it has not gone yet
var _went_in := -1  # the picture it last went for
var _bow_was := Vector2.ZERO
var _throttle := 0.0
var _note := 0.0
var _slapped_at := 0
var _rush: AudioStreamPlayer3D
var _told := false
var _lists := 1.0


func setup(p_vehicle_id: String, p_def: Dictionary, p_key: String) -> void:
	super(p_vehicle_id, p_def, p_key)
	add_to_group("boat")
	_shape = def["hull"]
	for part: String in def.get("rigging", {}):
		_rigging[part] = Content.build_model(def["rigging"][part])
		_model.add_child(_rigging[part])
	_set_sails()
	_half = Vector2(hull.size.z, hull.size.x) * 0.5
	if not def.has("submarine"):
		var sole := maxf(hull.position.y, -SOLID_TO)
		var solid: BoxShape3D = _collider.shape
		solid.size.y = hull.end.y - sole
		_box_center.y = (hull.end.y + sole) * 0.5
		_collider.position = _box_center
	_lists = 1.0 if hash(key) % 2 == 0 else -1.0
	if _engine:
		_engine.max_distance = 160.0


## Somebody has the helm.
func manned() -> bool:
	return driver != null or pilot != null or crewed


## Where its deck is as you see it, not where its body floats (the camera at the helm).
func deck() -> Transform3D:
	return _model.global_transform


func _slip() -> float:
	return slip


func spinning() -> float:
	return yaw_rate


func shove(change: Vector3, turn: float, _by: Node3D = null) -> void:
	super(change, turn)
	slip += change.dot(global_transform.basis.x)
	yaw_rate += turn


func _rider_in_the_open() -> bool:
	return bool(_shape.get("astride", false))


func sitting() -> String:
	return String(def.get("pose", super()))


## Astride a small fast one the rider leans into the turn, further than it does itself.
func saddle() -> Transform3D:
	var seat := super()
	if _rider_in_the_open():
		seat.basis = seat.basis * Basis.from_euler(Vector3(-0.1 * planing, 0.0, clampf(yaw_rate * speed * 0.035, -0.5, 0.5)))
	return seat


func can_interact(player: Node) -> bool:
	return super(player) and (pilot == null or absf(speed) < 3.0)


## How far a place is from its side, as a boat is stepped into: a pace further than it looks.
func off_the_rail(at: Vector3) -> float:
	var local := to_local(at)
	return Vector2(maxf(absf(local.x) - _half.y, 0.0), maxf(absf(local.z) - _half.x, 0.0)).length() + 1.0


## Whoever had it is over the side, and that is a crime.
func got_in(player: Node) -> void:
	set_physics_process(true)
	if pilot:
		pilot.abandon()
		GameState.report_crime("carjack", global_position, player)
	super(player)


func repair() -> void:
	super()
	_dry()


func set_condition(value: float) -> void:
	super(value)
	_dry()


func _dry() -> void:
	filled = 0.0
	holes = 0.0
	_told = false
	if _model:
		riding = Vector3.ZERO
		_going = Vector3.ZERO


func state_to_dict() -> Dictionary:
	var out := super()
	if filled > 0.01 or holes > 0.0:
		out["leaks"] = [snappedf(filled, 0.01), snappedf(holes, 0.0001)]
	return out


func state_from_dict(data: Dictionary) -> void:
	super(data)
	var leaks: Array = data.get("leaks", [0.0, 0.0])
	filled = float(leaks[0])
	holes = float(leaks[1])


## A harbour full of them lies on the swell. Where the device has little to spare, and so
## several steps to a picture, those you are not near go once for each, all of it together.
func _physics_process(delta: float) -> void:
	_owed += delta
	var picture := Engine.get_process_frames()
	if Screen.sparing and picture == _went_in and not _is_close():
		return
	_went_in = picture
	goes_for = _owed
	_owed = 0.0
	super(goes_for)


func _is_close() -> bool:
	if driver:
		return true
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var near := CLOSE + _half.x
	return player != null and player.global_position.distance_squared_to(global_position) < near * near


func _step(delta: float) -> void:
	if _rescue_if_fallen() or _water() == null:
		return
	_crash_cool -= delta
	last_impact = 0.0
	if driver:
		left_behind = false
	if wrecked or sunk or left_behind:
		_tow_wreck(delta)
	if _dozes(delta):
		if not (wrecked or sunk or left_behind):
			_nap()
		return
	_take_on_water(delta)
	if sunk:
		_go_under(delta)
		return
	var hands := _hands()
	_throttle = hands.x
	_drive(hands.x, delta)
	_steer(hands, delta)
	if fuel_capacity > 0.0 and driver and not under_sail:
		fuel = maxf(0.0, fuel - absf(speed) * delta / 1000.0 * float(def.get("fuel_per_km", 2.0)) * (0.4 + 0.6 * absf(hands.x)))
	_go(delta)
	_float(hands.x, delta)
	_update_engine_sound(fittings.top_speed)


## Lying far off it is not even asked: a harbour full of boats costs a city nothing.
func _nap() -> void:
	_sounded = 0.0
	set_physics_process(false)
	# (Not all of a harbour at the same moment.)
	get_tree().create_timer(NAP * randf_range(0.7, 1.3), false, true).timeout.connect(set_physics_process.bind(true))


## Far off with nobody aboard it does no work.
func _dozes(delta: float) -> bool:
	if manned():
		_awake = true
		return false
	_sounded -= delta
	if _sounded <= 0.0:
		_sounded = 0.4
		var camera := get_viewport().get_camera_3d()
		_awake = camera == null or camera.global_position.distance_to(global_position) < GOES_TO or absf(speed) > 0.5 or (holes > 0.0 and not sunk)
		# (Where it lies still there is as much water as there was.)
		if _over == INF or global_position != _sounded_at:
			_sounded_at = global_position
			_over = _sea.over_ground(global_position.x, global_position.z)
		if sunk and not _awake:
			global_position.y = _bed()  # (nobody watched it go)
	return not _awake


## The throttle (-1 to 1), the wheel (+ to the left), and how far down (core/submarine.gd).
func _hands() -> Vector3:
	if wrecked or sunk:
		return Vector3.ZERO
	if pilot:
		return pilot.hands(self)
	return _controls() if manned() else Vector3.ZERO


# --- The way it goes ------------------------------------------------------------------------

func _drive(throttle: float, delta: float) -> void:
	var on := absf(speed) / maxf(float(_shape["planes_from"]), 0.1) if _shape["planes_from"] > 0.0 else 0.0
	planing = smoothstep(0.75, 1.25, on)
	# Climbing its own bow wave costs a light hull most of what its engine has.
	var pull: float = fittings.pull * (1.0 - 0.4 * exp(-pow((on - 0.85) / 0.25, 2.0)))
	var most := _fastest(throttle)
	if fuel_capacity > 0.0 and fuel <= 0.0 and not under_sail:
		most = minf(most, PADDLES)
		pull = PADDLES
	most *= (0.6 if health < 30.0 else 1.0) * (1.0 - 0.6 * filled)
	if throttle > 0.0 and speed < most * throttle:
		speed = move_toward(speed, most * throttle, pull * delta)
	elif throttle < 0.0:
		speed = move_toward(speed, 0.0, fittings.braking * delta) if speed > 0.5 else move_toward(speed, -most * 0.3, pull * 0.6 * delta)
	else:
		# The water takes the way off it: soon off a light one, long after off a heavy one.
		speed *= exp(-delta / float(_shape["glides"]))
		speed = move_toward(speed, 0.0, COASTS * delta)


## Its best speed at that throttle. Under sail the wind decides: none straight into it, most
## of it from the side. Where that is less than its little engine gives, the engine runs.
func _fastest(throttle: float) -> float:
	under_sail = false
	if not _shape.has("motors"):
		return fittings.top_speed
	var makes_way := throttle > 0.0 or (throttle == 0.0 and speed > 1.5)
	var off := absf(angle_difference(rotation.y, atan2(-wind().x, -wind().z) + PI))
	var share := smoothstep(0.55, 1.35, off) * (1.0 - 0.3 * smoothstep(1.9, PI, off))
	var sailed: float = fittings.top_speed * share * clampf(0.55 + Swell.strength * 0.4, 0.0, 1.25)
	var motors := float(_shape["motors"])
	under_sail = makes_way and manned() and sailed > motors
	if _rigging.has("sails") and _rigging["sails"].visible != under_sail:
		_set_sails()
	return sailed if under_sail else motors


func _set_sails() -> void:
	if _rigging.has("sails"):
		_rigging["sails"].visible = under_sail
		_rigging["furled"].visible = not under_sail


## Where the wind blows to: the way the longest waves run.
static func wind() -> Vector3:
	var wave: Vector4 = Swell.table()[0]
	return Vector3(wave.x, 0.0, wave.y).normalized()


func _steer(hands: Vector3, delta: float) -> void:
	var bite := clampf(absf(speed) / 4.0, 0.0, 1.0)
	if _shape.get("jet", false):
		bite *= lerpf(0.35, 1.0, absf(hands.x))  # (only what is pushed out behind turns it)
	bite = maxf(bite, 0.3 * maxf(hands.x, 0.0))
	var most := minf(float(def.get("steering", 1.0)) * bite, float(_shape["holds"]) / maxf(absf(speed), 0.1))
	var want := hands.y * most * (-1.0 if speed < -0.3 else 1.0)
	if not manned() and _tied():
		want = clampf(angle_difference(rotation.y, home.basis.get_euler().y), -0.3, 0.3)
	yaw_rate = lerpf(yaw_rate, want, 1.0 - exp(-delta / float(_shape["answers"])))
	var turned := yaw_rate * delta
	rotation.y += turned
	# The hull has turned, the way it goes has not: part of that is sideways now.
	var ahead := speed * cos(turned) - slip * sin(turned)
	slip = slip * cos(turned) + speed * sin(turned)
	speed = ahead
	slip *= exp(-float(_shape["grip"]) * delta)


func _tied() -> bool:
	var off := home.origin - global_position
	return Vector2(off.x, off.z).length_squared() < TIED * TIED


## Along, as far as there is water and nothing in the way.
func _go(delta: float) -> void:
	var here := global_transform.basis
	if not manned() and _tied():
		var back := home.origin - global_position
		speed = lerpf(speed, -here.z.dot(back) * 0.6, minf(1.0, 2.0 * delta))
		slip = lerpf(slip, here.x.dot(back) * 0.6, minf(1.0, 2.0 * delta))
	_keep_off_the_ground(delta)
	velocity = -here.z * speed + here.x * slip
	velocity.y = _climb()
	var before := velocity
	# (The engine moves it for one step, whatever it goes for.)
	var steps := delta / get_physics_process_delta_time()
	velocity *= steps
	move_and_slide()
	velocity /= steps
	if get_slide_collision_count() > 0:
		var through := velocity.dot(here.x)
		if absf(through) < absf(slip):
			slip = through
		_crashes(before)
	_meet(delta)


## Up or down in a step: to the level of the sea.
func _climb() -> float:
	return (_sea.level + float(def.get("float_height", 0.0)) - global_position.y) * 4.0


## How much water it needs under it. Up on the plane, less.
func draws() -> float:
	return maxf(SHALLOW, float(_shape["draft"]) * (1.0 - 0.4 * planing) + filled * 0.4)


func _keep_off_the_ground(delta: float) -> void:
	var here := global_transform.basis
	var way := -here.z * speed + here.x * slip
	var fast := way.length()
	if fast < 0.05:
		return
	way /= fast
	var reach := absf(way.dot(here.z)) * _half.x + absf(way.dot(here.x)) * _half.y
	var bow := global_position + way * (reach + fast * delta)
	var water: float = _sea.over_ground(bow.x, bow.z)
	if water >= draws() or water > _sea.over_ground(global_position.x, global_position.z) + 0.05:
		aground = false
		return
	# (Once for each time it runs up, not for every step of the way it scrapes.)
	if not aground and fast > 1.5:
		Audio.play_at("sounds/hull_scrape.wav", bow, clampf(-14.0 + fast, -14.0, 2.0), randf_range(0.9, 1.1))
		take_damage(maxf(0.0, fast - 5.0) * 1.2 / float(def.get("toughness", 1.0)))
		if driver:
			var rig := get_tree().get_first_node_in_group("camera_rig")
			if rig:
				rig.shake(clampf(fast / 25.0, 0.05, 0.6))
	aground = true
	var left := move_toward(fast, 0.0, SCRAPES * delta) / fast if water > maxf(SHALLOW * 0.5, draws() * 0.6) else 0.0
	speed *= left
	slip *= left


## Every other boat it touches: they part along the water by what they weigh, and each has
## its share of the blow (core/vehicle_contact.gd). Of two, one asks.
func _meet(delta: float) -> void:
	for other: Node3D in Nearby.around(&"boat", global_position, _reach_radius + LONGEST):
		if other == self or not other.is_inside_tree() or (other._awake and other.get_instance_id() < get_instance_id()):
			continue
		if other.global_position.distance_to(global_position) > _reach_radius + other._reach_radius:
			continue
		var before := velocity
		var hit := VehicleContact.meet(self, other, delta)
		if hit.is_empty() or float(hit["closing"]) <= 0.5:
			continue
		var normal: Vector3 = hit["normal"]
		last_impact = maxf(last_impact, hit["one"])
		_ram(-before.dot(normal))
		_crash(hit["one"], other, before, hit["at"], normal)
		if is_instance_valid(other):
			other.knocked(hit["other"], hit["at"], -normal, self)


# --- Water inside ---------------------------------------------------------------------------

func _crash(hardest: float, hit: Object, before: Vector3, where := Vector3.ZERO, way := Vector3.ZERO) -> void:
	var counts := _crash_cool <= 0.0 and not sunk
	super(hardest, hit, before, where, way)
	if counts and hardest > HOLED_FROM:
		holes += (hardest - HOLED_FROM) * HOLE / float(def.get("toughness", 1.0))


func take_hit(harm: float, from: Node3D) -> void:
	super(harm, from)
	if not sunk:
		holes += harm * SHOT_HOLE / float(def.get("toughness", 1.0))


func _take_on_water(delta: float) -> void:
	if sunk:
		return
	if wrecked:
		holes = maxf(holes, 0.05)  # (burnt to the water)
	if holes <= 0.0 and filled <= 0.0:
		return
	var pumped := PUMPS if manned() and not wrecked and (fuel_capacity <= 0.0 or fuel > 0.0) else PUMPS * 0.3
	filled = clampf(filled + (holes - pumped) * delta, 0.0, 1.0)
	if filled > 0.12 and driver and not _told:
		_told = true
		GameState.notify(Content.t("boat_leaks"))
	if filled >= 1.0:
		_founder()


func _founder() -> void:
	var was_driven := driver != null
	set_sunk(true)
	filled = 1.0
	_wrecked_for = 0.0
	speed = 0.0
	slip = 0.0
	Audio.play_at("sounds/boat_goes_down.wav", global_position, 2.0)
	if pilot:
		pilot.abandon()
	if was_driven:
		driver.exit_vehicle()
		GameState.notify(Content.t("boat_lost"))
	foundered.emit()


## Down by one end, slowly, to the bed, where it settles on its side.
func _go_under(delta: float) -> void:
	var bed := _bed()
	if global_position.y <= bed:
		return
	velocity = Vector3.ZERO
	global_position.y = maxf(bed, global_position.y - GOES_DOWN_AT * delta)
	var near := smoothstep(4.0, 0.0, global_position.y - bed)
	var tipped := Vector3(0.0, lerpf(-0.5, 0.0, near) * _lists, lerpf(0.25, 0.45, near) * _lists)
	riding = riding.lerp(tipped, minf(1.0, 0.8 * delta))
	_show_riding()
	_quiet()


func _bed() -> float:
	return _sea.level - _over - hull.position.y * 0.5


## Damage and all: how it lies when a save has it on the bed.
func set_sunk(value: bool) -> void:
	super(value)
	if value:
		filled = 1.0
		riding = Vector3(0.0, 0.0, 0.45 * _lists)
		_over = INF  # (sounded on its next step)
		_sounded = 0.0
		if is_inside_tree() and _water():
			_over = _sea.over_ground(global_position.x, global_position.z)


# --- On the swell ---------------------------------------------------------------------------

func _float(throttle: float, delta: float) -> void:
	_sounded -= delta
	if _sounded <= 0.0 and manned():
		_sounded = 0.3
		_over = _sea.over_ground(global_position.x, global_position.z)
	var on := absf(speed) / float(_shape["planes_from"]) if _shape["planes_from"] > 0.0 else 0.0
	var trim := float(_shape["trim"])
	var want := _swell_under()
	want.x += 0.1 * planing - filled * float(_shape["freeboard"])
	want.y += trim * (exp(-pow((on - 0.85) / 0.4, 2.0)) + 0.4 * planing) + trim * 0.25 * throttle * (1.0 - planing) + 0.05 * filled
	want.z += float(_shape["leans"]) * yaw_rate * speed + 0.16 * filled * _lists + (0.06 * _lists if aground else 0.0)
	if under_sail:
		# The wind leans it over, away from where it blows from.
		want.z -= 0.2 * global_transform.basis.x.dot(wind()) * clampf(Swell.strength, 0.5, 1.6)
	var swings := Vector3(5.0, TAU / float(_shape["pitches"]), TAU / float(_shape["rolls"]))
	var damped := Vector3(0.6, 0.7, 0.22)
	_going += (swings * swings * (want - riding) - 2.0 * damped * swings * _going) * delta
	riding += _going * delta
	_slap(delta)
	_show_riding()
	_hear()


## How the water stands under it: over its level at the middle, and from end to end and side
## to side as angles. Each is taken over the length of the hull: a long one lies across the
## short waves and hardly feels them.
func _swell_under() -> Vector3:
	if Swell.share(_over) <= 0.0:
		return Vector3.ZERO
	var at := global_position
	var ahead := -global_transform.basis.z * _half.x * 0.7
	var aside := global_transform.basis.x * _half.y * 0.8
	var bow := Swell.at(at.x + ahead.x, at.z + ahead.z, _over).y
	var stern := Swell.at(at.x - ahead.x, at.z - ahead.z, _over).y
	var right := Swell.at(at.x + aside.x, at.z + aside.z, _over).y
	var left := Swell.at(at.x - aside.x, at.z - aside.z, _over).y
	_bow_was = Vector2(_bow_was.y, bow)
	return Vector3((bow + stern + right + left) * 0.25, atan2(bow - stern, _half.x * 1.4), atan2(right - left, _half.y * 1.6))


## The bow comes down off a crest at speed: a slap and spray.
func _slap(delta: float) -> void:
	var fell := _bow_was.x - _bow_was.y
	var hard := absf(speed) * fell / delta
	if hard < 7.0 or _slapped_at + 700 > Time.get_ticks_msec():
		return
	_slapped_at = Time.get_ticks_msec()
	Audio.play_at("sounds/wave_slap_%d.wav" % randi_range(1, 2), global_position - global_transform.basis.z * _half.x, clampf(-18.0 + hard * 0.7, -18.0, -2.0), randf_range(0.85, 1.15))
	slapped.emit(hard)


func _show_riding() -> void:
	_model.transform = Transform3D(Basis.from_euler(Vector3(riding.y, 0.0, riding.z)), Vector3(0.0, riding.x, 0.0))


# --- What it sounds like --------------------------------------------------------------------

func _update_engine_sound(max_speed: float) -> void:
	if _engine == null:
		return
	var runs := manned() and not wrecked and not under_sail and (fuel_capacity <= 0.0 or fuel > 0.0)
	if runs != _engine.playing:
		_engine.playing = runs
	_note = lerpf(_note, maxf(absf(_throttle) * 0.75, absf(speed) / max_speed), 0.05)
	_engine.pitch_scale = float(def.get("engine_pitch", 1.0)) * (0.7 + 0.8 * _note)
	_engine.volume_db = -9.0 + 7.0 * _note


## Water along the hull: lapping at rest, rushing at speed.
func _hear() -> void:
	if driver == null and absf(speed) < 1.0:
		_quiet()
		return
	if _rush == null:
		_rush = Audio.loop_player("sounds/hull_rush.wav", -40.0, 70.0)
		add_child(_rush)
	if not _rush.playing:
		_rush.play(randf())
	var fast := clampf(absf(speed) / 14.0, 0.0, 1.0)
	_rush.pitch_scale = 0.6 + 0.6 * fast
	_rush.volume_db = lerpf(-24.0, -5.0, sqrt(fast))


func _quiet() -> void:
	if _rush and _rush.playing:
		_rush.stop()
