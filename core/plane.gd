extends "res://core/vehicle.gd"
## An aeroplane: a vehicle ("air": true, with a "plane" block) that its wings hold up, and
## those only while it goes. What it does in the air follows from that:
##
##   the angle  between where the nose points and where it goes is what the wings bite the air
##              with. The more of it, and the faster, the more they lift; past CRITICAL the
##              air lets go of them, and it falls until the nose is down and the speed back.
##   drag       what the air takes: more the faster it goes, and more again the slower, when
##              the wings have to be held at a steep angle. In between it glides furthest.
##   the pull   of its propellers, strong standing and weaker the faster it goes: its top
##              speed is where that is all the drag there is.
##   a turn     is made by banking: the lift that held it up now also pulls it round, so it
##              has to pull harder, which costs speed.
##   the ground is a runway: it gathers speed on its wheels, answers to the rudder, and
##              comes up once the wings carry it. Coming down harder than GEAR breaks it.
##
## Whoever has the controls is `driver` (the player) or `pilot` (anything with
## `hands(plane) -> Vector3`). Both have the same three, each -1 to 1: the stick aside
## (+ right), the stick back (+ nose up), and the throttle lever, up or down. The lever
## stays where it is put. Hands off the stick it rights itself and flies on level, as far as
## its speed allows.
##
## The body stays upright for the engine's sake, as a car's does: the model leans.
##
## In its definition, "plane":
##   "stall"       m/s: the slowest it flies level
##   "thrust"      m/s² standing, all its engines together
##   "glide"       metres on for each one down, engine off, at the best speed for it
##   "roll"        rad/s
##   "propellers"  [{"at": [x, y, z], "radius": m}], an engine behind each
##   "wing"        {"at", "size"}: what a wall meets
##   "floats"      it comes down on water as on land
##   "gear"        a model of the wheels that go up into it once it is off the ground

signal touched_down(sink: float)

const Helicopter := preload("res://core/helicopter.gd")

## Wings: no lift at this angle (rad), all there is at that one.
const NO_LIFT := -0.06
const CRITICAL := 0.26
## The wings are set this much steeper than the hull they are on.
const STANCE := 0.045
## What the wings, and whoever is in it, bear (times its weight).
const MOST_G := 3.4
## Its best glide is at this many times its stalling speed.
const BEST_AT := 1.45
## Hands off, the wings are never asked for more than this of what they have.
const EASY := 0.7
## Slower than this many stalling speeds the stick all the way back stalls it, unless it is
## just over the ground: held back too soon on the runway it only climbs badly.
const CAREFUL := 1.02
const MOST_BANK := deg_to_rad(62.0)
const ROTATES := deg_to_rad(11.0)
const SIDE := 0.9        # 1/s: how the hull stops it going sideways
const LEVER_SECONDS := 1.1
const IDLES := 0.28      # how fast a propeller turns with the lever all the way back
const STEERS := 0.9      # rad/s at a walk
const ROLLS := 0.35      # m/s² the wheels take
const BRAKES := 7.0
const WATER_DRAG := 2.6  # m/s², at its worst: before the floats are up on the water
const DRAUGHT := 0.35    # m the floats are under
## The wheels take a landing this hard (m/s). The floats too.
const GEAR := 4.2
## The last metres: the ground under the wings carries a little.
const CUSHION := 9.0
const CEILING := 420.0
const GEAR_SECONDS := 1.8
const GEAR_ROOM := 0.6   # m it goes up
const HULL := 0.65       # m: how round it is to what it touches
## How rough the air is, by the weather.
const ROUGH := {"cloudy": 0.12, "fog": 0.05, "rain": 0.5, "storm": 1.0}
const GUST := 3.0        # m/s up and down
const GUST_ROLLS := 0.4  # rad/s
## An engine shot at this near its propeller's hub (m) is hit.
const ENGINE_NEAR := 1.3
const ENGINE_SMOKES := 60.0

var pilot: Object
## How the craft is turned, nose, wings and all.
var attitude := Basis.IDENTITY
## The angle it meets the air at (rad), and what the wings lift (times its weight).
var angle := 0.0
var load_factor := 1.0
var lever := 0.0
## {"at", "hub", "spin" (0 to 1), "health" (100 to 0), "smoke"} each.
var engines: Array[Dictionary] = []
var landed := true
var afloat := false
## Metres of air under it (INF: more than CUSHION).
var over := INF
var stall := 22.0

var _thrust := 7.0
var _top := 60.0
var _top_share := 0.6  # of the thrust, left at top speed
var _drag_flat := 0.001
var _drag_lift := 1000.0
var _rolls_by := 1.6
var _floats := false
var _nose := 0.0
var _bank := 0.0
var _rolling := 0.0
var _pivot := Vector3.ZERO
var _yaw_set := INF
var _air_time := 0.0
var _horn: AudioStreamPlayer3D
var _gear: Node3D
var _gear_up := 0.0


func setup(p_vehicle_id: String, p_def: Dictionary, p_key: String) -> void:
	super(p_vehicle_id, p_def, p_key)
	floor_snap_length = 0.25
	var how: Dictionary = def["plane"]
	stall = float(how["stall"])
	_thrust = float(how["thrust"])
	_rolls_by = float(how.get("roll", 1.6))
	_floats = bool(how.get("floats", false))
	_top = float(def["max_speed"])
	var best := stall * BEST_AT
	_drag_flat = GRAVITY / (2.0 * float(how["glide"]) * best * best)
	_drag_lift = GRAVITY / (2.0 * float(how["glide"])) * best * best
	_top_share = _drag_at(_top, 1.0) / _thrust
	for cfg: Dictionary in how["propellers"]:
		engines.append({"at": Content.vec3(cfg["at"]), "hub": _add_propeller(cfg), "spin": 0.0, "health": 100.0, "smoke": null})
	if how.has("gear"):
		_gear = Content.build_model(how["gear"])
		_model.add_child(_gear)
	# (A long round hull: a box would catch on the edge of every slab it rolls over.)
	var length: float = (_collider.shape as BoxShape3D).size.z
	var hull := CapsuleShape3D.new()
	hull.radius = HULL
	hull.height = length
	_collider.shape = hull
	_collider.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, HULL, _box_center.z))
	var wing := CollisionShape3D.new()
	var span := BoxShape3D.new()
	span.size = Content.vec3(how["wing"]["size"])
	wing.shape = span
	wing.position = Content.vec3(how["wing"]["at"])
	add_child(wing)
	if _engine:
		_engine.max_distance = 420.0
		_engine.unit_size = 12.0


func handbraking() -> bool:
	return false


func can_interact(player: Node) -> bool:
	return pilot == null and super(player)


func moving() -> Vector3:
	return velocity


## Going too slowly, or pulled too hard, for the air to stay on the wings.
func stalled() -> bool:
	return not landed and angle > CRITICAL


## Up in the air, with room for whoever leaves it to fall.
func high_up() -> bool:
	return not landed and over == INF


## What whoever flies asks for: stick aside, stick back, lever.
func _asked() -> Vector3:
	if wrecked or sunk:
		return Vector3(0, 0, -1)
	if pilot:
		return pilot.hands(self)
	if driver:
		return Vector3(Input.get_axis("move_left", "move_right"), Input.get_axis("move_forward", "move_back"), Input.get_axis("sink", "rise"))
	return Vector3(0.0 if landed else 0.35, 0.0 if landed else -0.3, -1.0)  # (nobody: round and down it goes)


## (Standing where it came to rest.)
func _left_alone() -> bool:
	return driver == null and pilot == null and landed and not (wrecked or sunk) and _still() and velocity == Vector3.ZERO \
			and global_transform == _resting_at and attitude.y.y > 0.9999


func _step(delta: float) -> void:
	if _rescue_if_fallen():
		return
	_crash_cool -= delta
	last_impact = 0.0
	if wrecked or sunk:
		_tow_wreck(delta)
	var manned := driver != null or pilot != null
	if not manned and landed and _still() and velocity == Vector3.ZERO and global_transform == _resting_at and attitude.y.y > 0.9999:
		return  # (standing where it came to rest)
	if rotation.y != _yaw_set:
		_put_here()
	var asked := _asked()
	_run_engines(asked.z, manned, delta)
	over = _air_under()
	if sunk:
		_go_under()
	elif landed:
		_run_along(asked, delta)
	else:
		_fly(asked, delta)
	var was_at := global_transform
	var before := velocity
	var flew := not landed
	move_and_slide()
	afloat = _floats and not sunk and _on_the_water(before)
	landed = is_on_floor() or afloat
	if not manned:
		_not_through_the_ground(before)
	_touches(before, flew)
	if flew and landed and not wrecked:
		_nose = clampf(asin(clampf(-attitude.z.y, -1.0, 1.0)), 0.0, ROTATES)
		touched_down.emit(-before.y)
	if not _floats and not sunk and global_position.y < _sea_level() + 0.4 and _depth() > 0.5:
		_ditch(before)
	speed = velocity.length()
	if over < 1.5 and speed > 0.5:
		_run_into(was_at, delta)
	_show(delta)
	_update_engine_sound(_top)
	on_ground = landed
	_resting_at = global_transform
	_yaw_set = rotation.y


## Put somewhere by hand (a save, a lesson): level, and pointing where it was turned.
func _put_here() -> void:
	attitude = Basis(Vector3.UP, rotation.y)
	_nose = 0.0
	_bank = 0.0
	_rolling = 0.0


func _still() -> bool:
	for engine in engines:
		if engine["spin"] > 0.0:
			return false
	return true


# --- Engines ------------------------------------------------------------------------------

func _run_engines(asked: float, manned: bool, delta: float) -> void:
	var on := manned and not wrecked and not sunk
	lever = clampf(lever + asked * delta / LEVER_SECONDS, 0.0, 1.0) if on else move_toward(lever, 0.0, delta)
	for engine in engines:
		var wants := IDLES + (1.0 - IDLES) * lever if on and engine["health"] > 0.0 else 0.0
		engine["spin"] = move_toward(engine["spin"], wants, delta * (0.75 if wants > engine["spin"] else 0.5))


## What one engine gives, 0 to 1.
func _power(engine: Dictionary) -> float:
	var good := clampf(engine["health"] / ENGINE_SMOKES, 0.0, 1.0)
	if health < 30.0:  # (it coughs)
		good *= 0.6 + 0.25 * sin(_air_time * 9.0)
	return maxf(0.03 if engine["spin"] >= IDLES else 0.0, (engine["spin"] - IDLES) / (1.0 - IDLES)) * good


## What the propellers pull with at a speed (m/s²).
func _pull_at(along: float) -> float:
	var out := 0.0
	for engine in engines:
		out += _power(engine)
	out *= _thrust / engines.size() * maxf(0.0, lerpf(1.0, _top_share, maxf(along, 0.0) / _top))
	return out * clampf((CEILING - (global_position.y - _sea_level())) / 80.0, 0.0, 1.0)


## How much harder it pulls on its left than on its right (one engine of two gone).
func _uneven() -> float:
	var out := 0.0
	for engine in engines:
		out -= _power(engine) * signf(snappedf(engine["at"].x, 0.1))
	return out / engines.size()


func hurt_engine(engine: Dictionary, harm: float) -> void:
	if engine["health"] <= 0.0:
		return
	engine["health"] = maxf(0.0, engine["health"] - harm)
	if engine["health"] < ENGINE_SMOKES and engine["smoke"] == null:
		var smoke: CPUParticles3D = damage._particles(Color(0.16, 0.16, 0.17, 0.8), 36, 2.4, 0.5, 1.2)
		smoke.scale_amount_curve = damage._swell()
		smoke.position = engine["at"] + Vector3(0, 0.25, 0.6)
		engine["smoke"] = smoke


func struck_by_shot(part: StringName, harm: float, from: Node3D, point: Vector3) -> void:
	super(part, harm, from, point)
	var here := _model.global_transform.affine_inverse() * point
	for engine in engines:
		if here.distance_to(engine["at"] + Vector3(0, 0, 0.6)) < ENGINE_NEAR:
			hurt_engine(engine, harm)


# --- On its wheels ------------------------------------------------------------------------

func _run_along(asked: Vector3, delta: float) -> void:
	var pace := -global_basis.z.dot(velocity)
	var share := absf(pace) / stall
	var steer := asked.x * STEERS * clampf(pace / 5.0, -1.0, 1.0) * lerpf(1.0, 0.2, smoothstep(8.0, 30.0, absf(pace)))
	rotate_y(-(steer + _uneven() * 0.12 * clampf(share, 0.0, 1.0)) * delta)
	_nose = move_toward(_nose, maxf(asked.y, 0.0) * ROTATES * smoothstep(0.65, 0.95, share), 0.4 * delta)
	_bank = lerpf(_bank, 0.0, minf(1.0, 6.0 * delta))
	attitude = Basis(Vector3.UP, rotation.y) * Basis.from_euler(Vector3(_nose, 0.0, -_bank))
	angle = _nose + STANCE
	load_factor = share * share * _lift_at(angle)
	pace += (_pull_at(pace) - signf(pace) * _drag_at(absf(pace), load_factor)) * delta
	var stops := ROLLS
	if afloat:
		stops = 0.5 + WATER_DRAG * sin(PI * clampf(share, 0.0, 1.0))
	elif asked.z < 0.0 and lever == 0.0:
		stops = BRAKES
	pace = move_toward(pace, 0.0, stops * (1.0 - clampf(load_factor, 0.0, 0.8)) * delta)
	var ahead := -global_basis.z
	velocity = Vector3(ahead.x * pace, velocity.y, ahead.z * pace)
	var lifts := (load_factor * cos(_nose) - 1.0) * GRAVITY + _pull_at(pace) * sin(_nose)
	if lifts > 0.0:
		velocity.y = maxf(velocity.y, 0.0) + lifts * delta
	else:
		velocity.y = 0.0 if afloat or pace == 0.0 else -1.0  # (kept on its wheels over a bump)


## Is it on the water, on its floats? Then it rides there.
func _on_the_water(before: Vector3) -> bool:
	if _water() == null or _sea.over_ground(global_position.x, global_position.z) < DRAUGHT:
		return false
	var rides: float = _sea.level - DRAUGHT
	if global_position.y > rides + 0.02 or velocity.y > 0.05:
		return false
	if before.y < -1.5:
		_splash()
		if -before.y > GEAR:
			last_impact = -before.y
			_crash(-before.y - GEAR + CRASH_FROM, null, before)
	global_position.y = rides
	velocity.y = 0.0
	return true


## Down on the sea with no floats: at speed that is a wall, and then it fills.
func _ditch(before: Vector3) -> void:
	var hard := maxf(-before.y, before.length() * 0.35)
	if hard > CRASH_FROM:
		last_impact = hard
		_crash(minf(hard, 9.0), null, before)
	velocity *= 0.3
	if not sunk:
		_flood()


func _go_under() -> void:
	velocity = Vector3(velocity.x * 0.96, maxf(velocity.y - 2.0 * get_physics_process_delta_time(), -SINK_SPEED), velocity.z * 0.96)
	var bed: float = _sea.level - _sea.over_ground(global_position.x, global_position.z)
	if global_position.y <= bed:
		global_position.y = bed
		velocity = Vector3.ZERO


# --- In the air ---------------------------------------------------------------------------

## What the wings give at an angle: 1 is all they have.
static func _lift_at(at: float) -> float:
	if at <= CRITICAL:
		return maxf((at - NO_LIFT) / (CRITICAL - NO_LIFT), -0.8)
	return lerpf(1.0, 0.42, smoothstep(CRITICAL, CRITICAL + 0.2, at)) * maxf(cos(at), 0.0)


static func _angle_for(lifts: float) -> float:
	return NO_LIFT + (CRITICAL - NO_LIFT) * lifts


## What the air takes (m/s²) at a speed, with the wings lifting so many times its weight.
func _drag_at(pace: float, lifts: float) -> float:
	return _drag_flat * pace * pace + _drag_lift * lifts * lifts / maxf(pace * pace, 100.0)


## The air going up and down under it (m/s), and what that rolls it by (rad/s).
func _gust() -> Vector2:
	var weather := get_tree().get_first_node_in_group("weather")
	var rough: float = ROUGH.get(weather.state, 0.0) if weather else 0.0
	if rough == 0.0:
		return Vector2.ZERO
	rough *= 1.0 - 0.55 * clampf((skill - 1.0) * 10.0, 0.0, 1.0)  # (a practised hand is ahead of it)
	var time := _air_time
	return Vector2(sin(time * 1.7) + 0.6 * sin(time * 3.9 + 1.0), (sin(time * 2.3 + 0.5) + 0.7 * sin(time * 4.7)) * GUST_ROLLS / GUST) * GUST * rough


func _fly(asked: Vector3, delta: float) -> void:
	_air_time += delta
	var gust := _gust()
	var air := velocity - Vector3.UP * gust.x
	var pace := maxf(air.length(), 0.1)
	var way := air / pace
	var ahead := -attitude.z
	var up := attitude.y
	var aside := attitude.x
	var along := maxf(air.dot(ahead), 0.1)
	angle = atan2(-air.dot(up), along) + STANCE  # (how the wings are set on it)
	var slip := atan2(air.dot(aside), along)
	var share := pace / stall
	load_factor = clampf(share * share * _lift_at(angle), -MOST_G * 0.5, MOST_G)
	var takes := _drag_at(pace, load_factor)
	if over < CUSHION:
		load_factor *= 1.0 + 0.12 * (1.0 - over / CUSHION)
		takes *= lerpf(0.7, 1.0, over / CUSHION)
	if angle > CRITICAL:
		takes += 5.0 * smoothstep(CRITICAL, CRITICAL + 0.3, angle)
	if wrecked:
		load_factor *= 0.15
	var push := ahead * _pull_at(along) - way * takes - aside * air.dot(aside) * SIDE * share - Vector3.UP * GRAVITY
	push += (up - way * up.dot(way)).normalized() * load_factor * GRAVITY
	velocity += push * delta
	_steer(asked, share, pace, slip, gust.y, delta)


## Turns it: the nose to the angle that lifts what is wanted, the wings to the bank, and
## all of it round with the way it goes.
func _steer(asked: Vector3, share: float, pace: float, slip: float, gust: float, delta: float) -> void:
	var up := attitude.y
	var aside := attitude.x
	var ahead := -attitude.z
	var flat := Vector2(ahead.x, ahead.z).length()
	# (The slower the air goes over them, the less its controls do.)
	var holds := 0.0 if wrecked else smoothstep(0.35, 1.05, share)
	# (And hardly any air does nothing to it: let fall from a hand's height it just falls.)
	var blows := clampf(share * 2.0, 0.0, 1.0)
	var bank := atan2(-aside.y, up.y)
	var gone := smoothstep(CRITICAL, CRITICAL + 0.12, angle)
	var rolls := 0.0
	if up.y > 0.0 or asked.y < 0.3:  # (in a loop it is not righted on the way over)
		rolls = clampf((asked.x * MOST_BANK - bank) * 2.6, -_rolls_by, _rolls_by) * clampf(flat * 2.0, 0.0, 1.0)
	rolls = rolls * holds * (1.0 - gone * 0.7) + (gust + gone * 0.55) * blows
	_rolling = lerpf(_rolling, rolls, minf(1.0, 6.0 * delta))
	var path := asin(clampf(velocity.y / maxf(velocity.length(), 0.1), -1.0, 1.0))
	var steep := share * share
	var level := cos(path) / maxf(cos(bank), 0.35) + clampf(-path * 1.6, -0.6, 0.6)
	var wants := minf(level / steep, EASY)
	if asked.y > 0.0:
		wants = lerpf(wants, minf(MOST_G / steep, 0.96), asked.y)
	elif asked.y < 0.0:
		wants = lerpf(wants, maxf(-1.2 / steep, -0.5), -asked.y)
	var to := _angle_for(wants)
	if asked.y > 0.5 and share < CAREFUL and over == INF:
		to = CRITICAL + 0.14
	var bends := (load_factor - up.y) * GRAVITY / pace
	var pitches := clampf((to - angle) * 4.0, -1.2, 1.2) * holds + (clampf(bends, -1.5, 1.5) - maxf(angle, 0.0) * 1.8 * (1.0 - holds) - gone * 0.25) * blows
	var yaws := -clampf(slip * 2.5, -1.0, 1.0) + clampf(aside.y * GRAVITY / pace, -1.5, 1.5) - _uneven() * 0.35
	attitude = (attitude * Basis.from_euler(Vector3(pitches, yaws, -_rolling) * delta)).orthonormalized()
	_bank = bank
	if attitude.y.y > 0.0 and flat > 0.25:
		rotation = Vector3(0.0, atan2(attitude.z.x, attitude.z.z), 0.0)


## What it came up against in this step. The wheels take a landing with the wings level; a
## wall, or the ground at more than one, takes health.
func _touches(before: Vector3, flew: bool) -> void:
	var hardest := 0.0
	var hit: Object = null
	var where := Vector3.ZERO
	var way := Vector3.ZERO
	for i in get_slide_collision_count():
		var touch := get_slide_collision(i)
		var normal := touch.get_normal()
		var closing := -before.dot(normal)
		if normal.y > 0.7:
			if not flew:
				continue  # (rolling: a bump is not a landing)
			closing -= GEAR - CRASH_FROM
			closing += maxf(0.0, absf(_bank) - 0.2) * 8.0 + maxf(0.0, attitude.z.y - 0.12) * 20.0
			if wrecked:
				closing = 0.0
		if closing > hardest:
			hardest = closing
			hit = touch.get_collider()
			where = touch.get_position()
			way = normal
	if hardest > CRASH_FROM:
		last_impact = hardest
		_crash(hardest, hit, before, where, way)


## Metres from the wheels to whatever is under them, or INF.
func _air_under() -> float:
	if landed:
		return 0.0
	var from := global_position + Vector3.UP * 0.3
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (CUSHION + 0.3), 1 | 4, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var out: float = INF if hit.is_empty() else from.y - 0.3 - hit["position"].y
	if _water():
		var above: float = global_position.y - _sea.level
		if above < CUSHION and _sea.over_ground(global_position.x, global_position.z) > 0.0:
			out = minf(out, maxf(above, 0.0))
	return out


## Left alone where the ground is not solid (far from the player), it comes down on it all
## the same.
func _not_through_the_ground(before: Vector3) -> void:
	var world := get_tree().get_first_node_in_group("world_root")
	if world == null or sunk or landed:
		return
	if _water() and _sea.over_ground(global_position.x, global_position.z) > 0.0:
		return  # (the sea is there wherever it is)
	var ground: float = world.surface_at(global_position.x, global_position.z).y
	if global_position.y < ground:
		global_position.y = ground
		landed = true
		velocity = Vector3.ZERO
		_crash(before.length(), null, before)


func _sea_level() -> float:
	return _sea.level if _water() else -INF


## Loaded from a save: in the air it was flying.
func carry_on() -> void:
	landed = false
	if _air_under() < 2.0:
		landed = true
		return
	_launch(stall * 1.8, 0.75)


## In the air, at this speed the way it points, its engines running.
func _launch(pace: float, p_lever: float) -> void:
	_put_here()
	_yaw_set = rotation.y
	landed = false
	afloat = false
	lever = p_lever
	velocity = -attitude.z * pace
	for engine in engines:
		engine["spin"] = IDLES + (1.0 - IDLES) * lever


func repair() -> void:
	super()
	lever = 0.0
	landed = true
	for engine in engines:
		engine["spin"] = 0.0
		engine["health"] = 100.0
		if engine["smoke"]:
			engine["smoke"].queue_free()
			engine["smoke"] = null
	_put_here()


func state_to_dict() -> Dictionary:
	var out := super()
	var how := engines.map(func(engine: Dictionary) -> int: return roundi(engine["health"]))
	if how.any(func(left: int) -> bool: return left < 100):
		out["engines"] = how
	return out


func state_from_dict(data: Dictionary) -> void:
	super(data)
	var how: Array = data.get("engines", [])
	for k in mini(how.size(), engines.size()):
		hurt_engine(engines[k], 100.0 - float(how[k]))


# --- What it looks and sounds like --------------------------------------------------------

func _update_engine_sound(_max_speed: float) -> void:
	if _horn == null and driver:
		_horn = Audio.loop_player("sounds/stall_horn.wav", -10.0)
		add_child(_horn)
	if _horn:
		var warns := driver != null and not landed and not wrecked and angle > CRITICAL * 0.86
		if warns != _horn.playing:
			_horn.playing = warns
		if warns and stalled():
			var rig := get_tree().get_first_node_in_group("camera_rig")
			if rig:
				rig.shake(0.16)
	if _engine == null:
		return
	var spin := 0.0
	for engine in engines:
		spin = maxf(spin, engine["spin"])
	if spin > 0.03 and not _engine.playing:
		_engine.play()
	elif spin <= 0.03 and _engine.playing:
		_engine.stop()
	_engine.pitch_scale = float(def.get("engine_pitch", 1.0)) * (0.4 + 0.6 * spin + 0.1 * speed / _top)
	_engine.volume_db = lerpf(-20.0, 3.0, spin)


func _show(delta: float) -> void:
	# On its wheels it tips about them, in the air about its middle.
	var middle := Vector3(0.0, 0.0, 0.5) if landed else Vector3(0.0, 1.1, 0.0)
	_pivot = _pivot.lerp(middle, minf(1.0, 5.0 * delta))
	var leaning := global_basis.inverse() * attitude
	_model.transform = Transform3D(leaning, _pivot - leaning * _pivot)
	if _gear:
		_gear_up = move_toward(_gear_up, 1.0 if over == INF and not wrecked else 0.0, delta / GEAR_SECONDS)
		_gear.position.y = GEAR_ROOM * smoothstep(0.0, 1.0, _gear_up)
		_gear.visible = _gear_up < 1.0
	for engine in engines:
		var hub: Node3D = engine["hub"]
		var spin: float = engine["spin"]
		var blurred := spin > 0.3
		(hub.get_child(0) as Node3D).visible = not blurred
		(hub.get_child(1) as Node3D).visible = blurred
		if spin > 0.0:
			hub.rotate_object_local(Vector3.UP, (7.0 if blurred else 60.0 * spin) * delta)


func _add_propeller(cfg: Dictionary) -> Node3D:
	var hub := Node3D.new()
	hub.position = Content.vec3(cfg["at"])
	hub.rotation.x = -PI * 0.5
	var blades := int(cfg.get("blades", 2))
	var radius := float(cfg["radius"])
	hub.add_child(Helicopter._part(Helicopter._blade_mesh(radius, blades, 0.2), Content.material("dark", "plastic")))
	hub.add_child(Helicopter._part(Helicopter._disc_mesh(radius, blades), Helicopter._blur()))
	hub.get_child(1).visible = false
	_model.add_child(hub)
	return hub
