extends Node3D
## The animals about you: which, where and when, out of what each kind says of itself
## (content/**/animals, "lives"), and all of them moved from here in one go. Like people
## (core/population.gd) they are only ever around you: a herd comes out where nobody can see
## it happen and is taken in again behind you, and core/quality.gd says how many a device has
## room for. Far off they move every few frames, and nobody has a body in the physics. A herd
## comes one a frame, and at speed there are fewer: there is no time to see them.
##
##   "lives": [{"where", "weight", "herd": [least, most], "hours": [from, to], "dry"}]
##
## "where" is what `habitat` calls a place: street, bins, beach, shore, shallows, marsh,
## forest, hills, pasture (fields by a village) or field.
##
## It also answers what an animal asks of the country: how high the ground is as it is drawn,
## where it is open, where the wind blows, what was just heard.

const Animal := preload("res://core/animal.gd")
const CityPlan := preload("res://core/city_plan.gd")
const Quality := preload("res://core/quality.gd")
const Screen := preload("res://core/screen.gd")

const LOOK := 0.2
## You have been put somewhere else if you went this far between two looks (m).
const JUMP := 60.0
## Herds come out no nearer than this, unless the place is new to you (m).
const NEAR := 26.0
const FAR := 215.0
const AT_FIRST := 12.0
const TRIES := 3
const TRIES_AT_FIRST := 46
## Taken in this much further off than they can be seen, and never nearer than so (m).
const GONE := 1.2
const GONE_LEAST := 95.0
## The phone's renderer has less time for each.
const SMALL_DEVICE := 0.6
## Herds of one kind at once.
const ALIKE := 2
## Nearer than this every frame, and with the small things; then every other, every fourth and
## every eighth frame (m), and so do those behind you.
const CLOSE := 24.0
const HERE := 48.0
const YONDER := 110.0
const SELDOM := 8
## They think in one frame of so many (not a divisor of those above), so that who is near whom
## is only sorted out for that one (core/nearby.gd).
const THINK_IN := 3
## From here on you are going fast, and at this speed there is half the room (m/s).
const FAST := 10.0
const FASTEST := 24.0
## The terrain is drawn with a point at every so many metres (core/terrain.gd).
const GRID := 4.0
const MARSH := 0.45
## From the middle of a road to its edge (m).
const ROAD := 4.5
## Seconds between two of the same call, and between two trucks for a dangerous one.
const SAME_CALL := 1.1
const WARDEN_AGAIN := 150.0
## How far a shot and a blast frighten animals (m).
const LOUD := {"gunfire": 130.0, "explosion": 240.0, "car_alarm": 25.0, "house_alarm": 30.0}

var world: Node
var animals: Array[Animal] = []
var herds: Array[Dictionary] = []
## Those that eat others.
var hunters: Array[Animal] = []
## What was just heard: {"at", "far", "until"}.
var noises: Array[Dictionary] = []
var your_place := Vector3.ZERO
## How far your steps carry just now (m).
var noise := 0.0
## None come out by themselves (tests, pictures).
var closed := false
## What a frame of all this takes (µs), evened out over the last second or so.
var spent := 0.0
## Is this a frame to think in?
var may_think := true

var _gen: RefCounted
var _plan: CityPlan
var _dice := RandomNumberGenerator.new()
var _look_in := 0.0
var _was_at := Vector3.INF
var _frame := 0
var _feels := 0
var _speed := 0.0
## A place (`habitat`) -> who lives there: [kind, that one of its "lives"].
var _live_in: Dictionary = {}
## The kinds there is a skin of (core/animal_body.gd).
var _made: Dictionary = {}
## The herd that is just coming out, and how many more are in it.
var _coming: Dictionary = {}
var _to_come := 0
var _tries_left := 0  # to have the first herds of a place come out
var _now := 0.0
var _soon: Array[Dictionary] = []
var _heights: Dictionary = {}
var _said: Dictionary = {}
var _warden_at := -INF
var _frogs: AudioStreamPlayer
var _crickets: AudioStreamPlayer
var _night_in := 0.0
var _near_marsh := 0.0
var _near_grass := 0.0


func setup(p_world: Node) -> void:
	world = p_world
	_gen = world.world_gen
	_plan = CityPlan.of(world.city_cfg)
	_dice.randomize()
	Animal.land = self
	for def: Dictionary in Content.kinds("animals").values():
		for life: Dictionary in def["lives"]:
			_live_in.get_or_add(StringName(life["where"]), []).append([def, life])
	GameState.crime.connect(_on_crime)
	_frogs = _night_sound("sounds/frogs.wav")
	_crickets = _night_sound("sounds/crickets.wav")


func _exit_tree() -> void:
	if Animal.land == self:
		Animal.land = null


func _night_sound(path: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = Audio.stream(path, true)
	player.bus = &"Effects"
	player.volume_db = -80.0
	add_child(player)
	return player


func restore(_data: Dictionary) -> void:
	for one in animals.duplicate():
		take_in(one)
	_to_come = 0
	_tries_left = 0
	_was_at = Vector3.INF


# --- Every frame -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	var from := Time.get_ticks_usec()
	_now += delta
	_frame += 1
	may_think = _frame % THINK_IN == 0
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK
		_look()
	elif _tries_left > 0:
		_first_ones(1 if _unwatched() else 0)
	elif _to_come > 0 and Screen.my_turn():
		_one_more_comes()
	for i in range(_soon.size() - 1, -1, -1):
		_soon[i]["in"] -= delta
		if _soon[i]["in"] <= 0.0:
			var one: Variant = _soon[i]["who"]
			if is_instance_valid(one):
				one.startle(_soon[i]["from"], false)
			_soon.remove_at(i)
	_move(delta)
	_night(delta)
	spent = lerpf(spent, float(Time.get_ticks_usec() - from), 0.02)


func _move(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera else your_place
	for i in range(animals.size() - 1, -1, -1):  # (one may be eaten on the way)
		var one := animals[i]
		one.waited += delta
		var off := eye.distance_to(one.position)
		var every := 1 if off < CLOSE else 2 if off < HERE else 4 if off < YONDER else SELDOM
		if (_frame + i) % every != 0:
			continue
		if off > 9.0 and (_frame + i) % SELDOM != 0 and camera and not camera.is_position_in_frustum(one.position + Vector3.UP * 0.5):
			continue
		one.step(minf(one.waited, 0.3), off < CLOSE)
		one.waited = 0.0
		one.meet_the_traffic()
	# One of them a frame looks whether something is in its way.
	if not animals.is_empty():
		_feels = (_feels + 1) % animals.size()
		animals[_feels].feel_ahead()


func _look() -> void:
	var player: Node3D = world.player
	your_place = player.vehicle.global_position if player.vehicle else player.global_position
	_speed = player.vehicle.velocity.length() if player.vehicle else 0.0
	var stealth: Node = world.systems.get("stealth")
	noise = stealth.noise if stealth else 0.0
	noises = noises.filter(func(heard: Dictionary) -> bool: return heard["until"] > _now)
	hunters.assign(hunters.filter(func(one: Variant) -> bool: return is_instance_valid(one)))
	_forget_the_far()
	if closed:
		return
	if your_place.distance_to(_was_at) > JUMP:
		_was_at = your_place
		_tries_left = TRIES_AT_FIRST
		# (While it is dark, a herd a picture.)
		if not _unwatched():
			_first_ones(TRIES_AT_FIRST)
		return
	_was_at = your_place
	if _tries_left > 0:
		return
	if _to_come > 0:
		return
	for n in TRIES if _speed < FAST else 1:
		if animals.size() >= room() or _herd_out(false):
			break


## Is it dark, or has a menu the screen?
func _unwatched() -> bool:
	return world.city != null and (world.city.get("unhurried") == true or world.city.get("gently") == true)


## The herds that were there before you came, so many of them at most (0: and no more then).
func _first_ones(herds_at_most: int) -> void:
	if herds_at_most == 0:
		_tries_left = 0
	while _tries_left > 0 and herds_at_most > 0:
		_tries_left -= 1
		if animals.size() >= room():
			_tries_left = 0
		elif _herd_out(true):
			herds_at_most -= 1


## How many there may be.
func room() -> int:
	return roundi(float(Quality.STEPS[world.quality.step]["animals"]) * (1.0 if Materials.high_quality else SMALL_DEVICE) * remap(clampf(_speed, FAST, FASTEST), FAST, FASTEST, 1.0, 0.5))


func _forget_the_far() -> void:
	for i in range(animals.size() - 1, -1, -1):
		var one := animals[i]
		if one.kept:
			continue
		var off := _flat(one.position, your_place)
		if off > maxf(float(one.def["seen"]) * GONE, GONE_LEAST) or not one.alive() and one.down_for() > one.LIES and out_of_sight(one.position, float(one.def["seen"])):
			take_in(one)
	if animals.size() > room() + 5:
		for one in animals:
			if not one.kept and out_of_sight(one.position, float(one.def["seen"])):
				take_in(one)
				return


func take_in(one: Animal) -> void:
	animals.erase(one)
	hunters.erase(one)
	var herd := one.herd
	if not herd.is_empty():
		herd["members"].erase(one)
		if herd["members"].is_empty():
			herds.erase(herd)
	one.queue_free()


## Would nobody see something come or go there, that can be made out up to `seen` (m)?
func out_of_sight(at: Vector3, seen: float) -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return true
	var eye := camera.global_position
	var off := eye.distance_to(at)
	if off > seen:
		return true
	if off < 8.0:
		return false
	var up := at + Vector3.UP * 0.5
	if not camera.is_position_in_frustum(up) and not camera.is_position_in_frustum(up + Vector3.UP * 1.5):
		return true
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, up, 1))
	return not hit.is_empty() and eye.distance_to(hit["position"]) < off - 2.0


# --- Who lives here --------------------------------------------------------------------------

## What a place is to an animal.
func habitat(x: float, z: float) -> StringName:
	if _gen == null:
		return &"street"
	var gap: float = _gen.city_gap(x, z)
	if gap <= 0.0:
		return &"street"
	var h: float = _gen.height(x, z)
	var sea: float = _gen.sea_level
	if h < sea - 1.1:
		return &"sea"
	var land: float = _gen.land(x, z)
	if _gen.swamp(x, z, h, land) > MARSH:
		return &"marsh"
	if h < sea - 0.03:
		return &"shallows"
	if _gen.road_distance(x, z) < 8.0:
		return &"road"
	if h < sea + 1.9 and (gap < 45.0 or land < 0.75):
		return &"beach" if gap < 45.0 else &"shore"
	if gap < 12.0:
		return &"street"
	if h > 60.0:
		return &"hills"
	if _gen.is_forest(x, z):
		return &"forest"
	if _gen.roads:
		var at := Vector2(x, z)
		for town: Dictionary in _gen.roads.settlements:
			var off: float = at.distance_to(town["center"]) - float(town["radius"])
			if off < 10.0:
				return &"road"  # (somebody's garden)
			if off < 320.0:
				return &"pasture"
	return &"field"


func within_hours(hours: Array) -> bool:
	var now: float = world.day_night.time_of_day
	return now >= hours[0] and now < hours[1] if hours[0] <= hours[1] else now >= hours[0] or now < hours[1]


## One more herd somewhere round you. True: one came out.
func _herd_out(first: bool) -> bool:
	var least := AT_FIRST if first else NEAR
	var at := Vector2(your_place.x, your_place.z) + Vector2.from_angle(_dice.randf() * TAU) * lerpf(least, FAR, pow(_dice.randf(), 0.8))
	var where := habitat(at.x, at.y)
	if where == &"street":
		if _dice.randf() < 0.3:
			var bin := _a_bin()
			if bin == Vector3.INF:
				return false
			at = Vector2(bin.x, bin.z)
			where = &"bins"
		else:
			at = _on_a_pavement()
			if at == Vector2.INF:
				return false
	var wet: bool = world.weather._rain > 0.15
	var off := at.distance_to(Vector2(your_place.x, your_place.z))
	var could: Array[Array] = []
	var weights := PackedFloat32Array()
	var about := {}
	for herd in herds:
		about[herd["kind"]] = about.get(herd["kind"], 0) + 1
	for who: Array in _live_in.get(where, []):
		var def: Dictionary = who[0]
		var life: Dictionary = who[1]
		if off > maxf(float(def["seen"]) * GONE, GONE_LEAST) * 0.92 or off < float(def["keeps_off"]) * 1.2 + 4.0:
			continue
		if about.get(def["id"], 0) >= (1 if def.has("attack") else ALIKE) or not within_hours(life["hours"]) or wet and life.get("dry", false):
			continue
		if not _made.has(def["id"]):
			if not Animal.Body.made(def):
				continue
			_made[def["id"]] = true
		could.append(who)
		weights.append(float(life["weight"]))
	if could.is_empty():
		return false
	var chosen: Array = could[_dice.rand_weighted(weights)]
	var def: Dictionary = chosen[0]
	var spot := Vector3(at.x, ground(at.x, at.y), at.y)
	var herd: Array = chosen[1]["herd"]
	var count := mini(_dice.randi_range(herd[0], herd[1]), maxi(1, room() + 2 - animals.size()))
	# (Nor any of those round the first of them.)
	for aside: Vector3 in [Vector3.ZERO] if count == 1 else [Vector3.ZERO, Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1)]:
		if not first and not out_of_sight(spot + aside * _spread(def, count) * 0.71, float(def["seen"])):
			return false
	if first:
		bring(def["id"], spot, count, chosen[1])
	else:
		_coming = _new_herd(def, spot, count, chosen[1])
		_to_come = count
	return true


## The next of the herd that is coming, or no more of them if it would be seen.
func _one_more_comes() -> void:
	_to_come -= 1
	if not _bring_one(_coming, true):
		_to_come = 0
	if _to_come <= 0 and not _coming["members"].is_empty():
		_has_come(_coming)


## How far a herd of so many is spread out from its first (m).
static func _spread(def: Dictionary, count: int) -> float:
	return (1.6 + count * 0.8) * clampf(sqrt(float(def["health"])) * 0.16, 1.0, 2.4)


func _a_bin() -> Vector3:
	var bins := Nearby.around(&"prop", your_place, 90.0).filter(func(p: Node3D) -> bool: return p.get("kind") == "bin")
	return bins[_dice.randi() % bins.size()].global_position if not bins.is_empty() else Vector3.INF


func _on_a_pavement() -> Vector2:
	var blocks := _plan.blocks_near(Vector2(your_place.x, your_place.z), 75.0)
	if blocks.is_empty():
		return Vector2.INF
	var ring := _plan.ring(blocks[_dice.randi() % blocks.size()], _dice.randf_range(0.6, maxf(0.8, _plan.walk - 0.5)))
	var corner := _dice.randi() % 4
	var at := ring[corner].lerp(ring[(corner + 1) % 4], _dice.randf())
	return Vector2(at.x, at.z)


## A herd of a kind, put down at a place now.
func bring(id: String, at: Vector3, count: int, life: Dictionary = {}) -> Array[Animal]:
	var def: Dictionary = Content.kinds("animals")[id]
	var herd := _new_herd(def, at, count, def["lives"][0] if life.is_empty() else life)
	for i in count:
		_bring_one(herd, false)
	_has_come(herd)
	var out: Array[Animal] = []
	out.assign(herd["members"])
	return out


func _new_herd(def: Dictionary, at: Vector3, count: int, life: Dictionary) -> Dictionary:
	return {"kind": def["id"], "life": life, "home": at, "began": at, "count": count, "members": []}


## One more of it. False: not there, where it would be seen to appear (`unseen`).
func _bring_one(herd: Dictionary, unseen: bool) -> bool:
	var def: Dictionary = Content.kinds("animals")[herd["kind"]]
	var at: Vector3 = herd["began"]
	var follows: bool = not herd["members"].is_empty()
	var one := Animal.new()
	one.be(def, _dice.randi() % def["coats"].size(), _dice.randf() < float(def.get("male", 0.5)), follows and def.has("young") and _dice.randf() < 0.6)
	one.herd = herd
	var spot := at
	if follows:
		spot = place_for(one, at + Vector3.FORWARD.rotated(Vector3.UP, _dice.randf() * TAU) * lerpf(0.8, _spread(def, herd["count"]), _dice.randf()))
		if spot == Vector3.INF:
			spot = at
	spot.y = stands_at(one, spot.x, spot.z)
	if unseen and not out_of_sight(spot, float(def["seen"])):
		one.free()
		return false
	one.put(spot)
	add_child(one)
	if not follows:
		herds.append(herd)
	herd["members"].append(one)
	animals.append(one)
	if def.has("hunts"):
		hunters.append(one)
	return true


## All of it is there: hunting.gd has it leave its tracks.
func _has_come(herd: Dictionary) -> void:
	var hunting: Node = world.systems.get("hunting")
	if hunting:
		hunting.came_by(herd)


# --- The lie of the land ---------------------------------------------------------------------

func _corner(x: int, z: int) -> float:
	var key := Vector2i(x, z)
	if not _heights.has(key):
		if _heights.size() > 6000:
			_heights.clear()
		_heights[key] = _gen.height(x * GRID, z * GRID)
	return _heights[key]


## The ground as it is drawn: straight between its points.
func ground(x: float, z: float) -> float:
	if _gen == null or _gen.city_gap(x, z) < GRID * 1.5:
		return world.on_ground(Vector3(x, 0.0, z)).y if _gen == null or _gen.city_gap(x, z) <= 0.0 else _gen.height(x, z)
	var u := x / GRID
	var v := z / GRID
	var i := floori(u)
	var k := floori(v)
	u -= i
	v -= k
	return lerpf(lerpf(_corner(i, k), _corner(i + 1, k), u), lerpf(_corner(i, k + 1), _corner(i + 1, k + 1), u), v)


func sea_level() -> float:
	return _gen.sea_level if _gen else -INF


## How high this animal's feet are there: on the ground, or as deep in water as it swims.
func stands_at(one: Animal, x: float, z: float) -> float:
	return maxf(ground(x, z), sea_level() - float(one.def.get("floats", one.def.get("wades", 0.25))) * one.size)


## Can it be there: on the pavement for those of the street, in water no deeper than it wades.
func suits(one: Animal, at: Vector3) -> bool:
	var h := ground(at.x, at.z)
	if h < sea_level() - 0.02:
		return one.def.has("floats") and h > sea_level() - 2.5 or h > sea_level() - float(one.def.get("wades", 0.0)) * one.size
	if _lives_in(one, [&"street", &"bins"]):
		return _plan.block_at(Vector2(at.x, at.z)) != Vector2i.MAX
	if one.def["lives"].size() == 1 and _lives_in(one, [&"shallows"]):
		return h < sea_level() + 0.8
	return true


func _lives_in(one: Animal, where: Array) -> bool:
	return StringName(one.herd.get("life", {}).get("where", "")) in where


## A place it can be, near `to` (INF: none).
func place_for(one: Animal, to: Vector3) -> Vector3:
	if _lives_in(one, [&"street", &"bins"]) and _plan.in_city(to.x, to.z):
		var p := _plan.pavement(Vector2(to.x, to.z), _dice.randf_range(0.6, maxf(0.8, _plan.walk - 0.5)))
		to = Vector3(p.x, 0.0, p.y)
	var home: Vector3 = one.herd.get("home", to)
	for share: float in [1.0, 0.5, 0.0]:
		var spot := home.lerp(to, share)
		if suits(one, spot):
			spot.y = stands_at(one, spot.x, spot.z)
			return spot
	return Vector3.INF


func landing_for(one: Animal, to: Vector3) -> Vector3:
	var spot := place_for(one, to)
	if spot == Vector3.INF:
		# (None of its own near: on whatever is dry there, and not back to where it was scared.)
		spot = to if ground(to.x, to.z) > sea_level() else one.herd.get("home", to)
		spot.y = stands_at(one, spot.x, spot.z)
	return spot


## How good a place is to run over: open, level, dry (or wet, for a swimmer).
func openness(at: Vector3, from_height: float, swims: bool) -> float:
	if _gen == null:
		return 0.0
	var h := ground(at.x, at.z)
	var good := -absf(h - from_height) * 0.12
	if h < _gen.sea_level - 0.2:
		return good + (0.9 if swims else -3.0)
	if _gen.city_gap(at.x, at.z) > 0.0 and _gen.is_forest(at.x, at.z):
		good -= 0.25
	return good


## Is that where cars go? The streets of the city, and the roads between towns.
func on_road(at: Vector3) -> bool:
	if _gen == null or _gen.city_gap(at.x, at.z) <= 0.0:
		return _plan.block_at(Vector2(at.x, at.z)) == Vector2i.MAX
	return _gen.road_distance(at.x, at.z) < ROAD


func clear(from: Vector3, way: Vector3, far: float) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * far, 1 | 8)).is_empty()


## The water's edge, if there is some near.
func water_near(at: Vector3) -> Vector3:
	if _gen == null:
		return Vector3.INF
	var turn := _dice.randf() * TAU
	for k in 8:
		var way := Vector3.FORWARD.rotated(Vector3.UP, turn + k * TAU / 8.0)
		if ground(at.x + way.x * 26.0, at.z + way.z * 26.0) < _gen.sea_level:
			for step: float in [4.0, 8.0, 12.0, 16.0, 20.0, 26.0]:
				if ground(at.x + way.x * step, at.z + way.z * step) < _gen.sea_level + 0.05:
					return at + way * (step - 1.5)
	return Vector3.INF


func away_from_town(at: Vector3) -> bool:
	return _gen != null and _gen.city_gap(at.x, at.z) > 90.0 and (_gen.roads == null or _gen.roads.settlement_at(Vector2(at.x, at.z)).is_empty())


# --- Wind, noise and each other --------------------------------------------------------------

## Which way the wind goes and how hard (0 to 1): the same at the same hour of the same day.
func wind() -> Vector3:
	var t: float = world.day_night.day * 24.0 + world.day_night.time_of_day
	var turn := 2.1 * sin(t * 0.071 + 1.0) + 1.3 * sin(t * 0.19 + 4.0) + 0.5 * sin(t * 0.61)
	var hard := clampf(0.45 + 0.25 * sin(t * 0.23) + 0.15 * sin(t * 0.77 + 2.0) + world.weather._rain * 0.3, 0.1, 1.0)
	return Vector3.FORWARD.rotated(Vector3.UP, turn) * hard


## How far off someone at `who` is smelled by a nose at `nose_at` that reaches `nose` (m).
func smell_reaches(who: Vector3, nose_at: Vector3, nose: float) -> float:
	var blows := wind()
	var to := (nose_at - who) * Vector3(1, 0, 1)
	var down := blows.normalized().dot(to.normalized())
	return nose * clampf(down * 1.4 - 0.4, 0.0, 1.0) * (0.45 + 0.55 * blows.length()) * lerpf(1.0, 0.5, clampf(world.weather._rain, 0.0, 1.0))


func _on_crime(crime: String, where: Vector3, _by: Node) -> void:
	if LOUD.has(crime):
		heard(where, LOUD[crime])


## A bang there: whoever is within `far` (m) is off.
func heard(where: Vector3, far: float) -> void:
	noises.append({"at": where, "far": far, "until": _now + 0.7})


func soon(one: Animal, from: Vector3, seconds: float) -> void:
	_soon.append({"who": one, "from": from, "in": seconds})


## Not the same call from ten throats at once, and none that nobody would hear.
func may_call(path: String, at: Vector3) -> bool:
	if _now - float(_said.get(path, -INF)) < SAME_CALL or at.distance_to(your_place) > 55.0:
		return false
	_said[path] = _now
	return true


func prey_of(hunter: Animal, far: float) -> Animal:
	var best: Animal = null
	for one in animals:
		if one.kind in hunter.def["hunts"] and one.alive() and one.position.distance_to(hunter.position) < far:
			far = one.position.distance_to(hunter.position)
			best = one
	return best


## Something that bites is showing its teeth: people see it, and somebody rings the rangers.
func beast_seen(one: Animal) -> void:
	var reactions: Node = world.systems.get("reactions")
	if reactions:
		reactions.happened("beast", one.global_position, one)
	if _now - _warden_at > WARDEN_AGAIN and not away_from_town(one.global_position) and not Nearby.around(&"npc", one.global_position, 25.0).is_empty():
		_warden_at = _now
		var emergency: Node = world.systems.get("emergency")
		if emergency:
			emergency.send("warden", one)


func died(one: Animal, by: Node3D) -> void:
	var hunting: Node = world.systems.get("hunting")
	if hunting:
		hunting.fell(one, by)


# --- Night by ear ----------------------------------------------------------------------------

## Frogs where it is wet and crickets where grass grows, from dusk on; frogs like rain.
func _night(delta: float) -> void:
	_night_in -= delta
	if _night_in <= 0.0:
		_night_in = 1.0
		_near_marsh = 0.0
		_near_grass = 0.0
		if Materials.night > 0.05:
			for k in 5:
				var way := Vector3.ZERO if k == 0 else Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 4.0) * 32.0
				match habitat(your_place.x + way.x, your_place.z + way.z):
					&"marsh":
						_near_marsh += 0.4 if k == 0 else 0.2
						_near_grass += 0.1
					&"shallows":
						_near_marsh += 0.08
					&"field", &"pasture", &"forest", &"hills":
						_near_grass += 0.3 if k == 0 else 0.18
					&"street":
						_near_grass += 0.03
	var rain: float = clampf(world.weather._rain, 0.0, 1.0)
	_fade(_frogs, _near_marsh * (0.8 + 0.5 * rain) * 0.55, delta)
	_fade(_crickets, _near_grass * (1.0 - 0.8 * rain) * 0.35, delta)


func _fade(player: AudioStreamPlayer, to: float, delta: float) -> void:
	var was := db_to_linear(player.volume_db)
	var loud := move_toward(was, clampf(to * Materials.night, 0.0, 1.0), 0.25 * delta)
	if absf(loud - was) < 0.0001:
		return
	player.volume_db = linear_to_db(maxf(loud, 0.0001))
	if loud > 0.004 and not player.playing:
		player.play()
	elif loud <= 0.004 and player.playing:
		player.stop()


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
