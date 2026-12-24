extends Node3D
## Places you may not be (region "world.zones"): a yard behind a fence (RoadNetwork.yards),
## with one way in, and somebody at it. Nobody is punished for coming near. The guard says
## so before you are at the barrier; inside you are told once more, by the guard or by the
## loudspeakers, and have GRACE seconds to turn round. After that the police know, and see
## you for as long as you stay (there are cameras), and whoever is stationed there comes
## out. Already wanted, nobody asks you twice.
##
## A zone in region data:
##   "yard"      which of the world's yards it is
##   "look"      what stands on it: "base", "customs" or "apron" (an airfield's, whose fence is
##               open to the field)
##   "name"      in each language
##   "crime"     what being in there is (core/crimes.gd)
##   "team"      who comes out: {"role", "count"}
##   "vehicles"  what is parked in there, and yours if you get out with it: {"vehicle",
##               "at": [x, z] (m from its middle), "rot", "paint"}

const Yard := preload("res://core/yard.gd")
const Fence := preload("res://core/fence.gd")
const Boom := preload("res://core/gate_boom.gd")
const PersonScript := preload("res://core/person.gd")
const Shapes := preload("res://core/shapes.gd")
const Around := preload("res://core/around.gd")
const AirfieldKit := preload("res://core/airfield_kit.gd")

const GATE_WIDE := 7.6
## Beside the barrier there is room for someone on foot (m).
const WAY_ROUND := 1.5
const HALT_FROM := 17.0
const GRACE := 7.0
const WARNS_AGAIN := 40.0
## Over a zone this high you are out of it (m).
const ABOVE := 45.0
const CHECK_EVERY := 0.25
const FENCE_HIGH := 2.9
## How much of an apron's back is open to the field, to either side of where (m).
const TAXI_WIDE := 27.0

var world: Node
var zones: Array[Dictionary] = []
## Yards where you are expected just now, by a mission: the barrier is up and nobody asks.
var passes: Array[String] = []
var _check := 0.0


func setup(p_world: Node) -> void:
	world = p_world
	var gen: RefCounted = world.world_gen
	for cfg: Dictionary in world.region.get("world", {}).get("zones", []):
		if gen == null or gen.roads == null or not gen.roads.yards.has(cfg["yard"]):
			continue
		zones.append(_build(cfg, gen.roads.yards[cfg["yard"]]))
	set_process(not zones.is_empty())
	populate()


func populate() -> void:
	for zone in zones:
		var parked: Array = zone["cfg"].get("vehicles", [])
		for k in parked.size():
			var entry: Dictionary = parked[k]
			var at: Vector3 = zone["yard"].global_transform * Vector3(entry["at"][0], Yard.UP, entry["at"][1])
			world.spawn_vehicle(entry["vehicle"], at, zone["yard"].rotation.y + deg_to_rad(float(entry.get("rot", 0))), "%s:%d" % [zone["cfg"]["yard"], k], entry.get("paint", ""))


## Somebody has seen to it that you may be in that yard, or no longer has.
func let_in(yard: String, on := true) -> void:
	if on == passes.has(yard):
		return
	if on:
		passes.append(yard)
	else:
		passes.erase(yard)
	for zone in zones:
		if zone["cfg"]["yard"] == yard:
			zone["left"] = GRACE
			zone["boom"].lift(on)


## The zone someone is in at a place, or {}.
func at(place: Vector3) -> Dictionary:
	for zone in zones:
		var local: Vector3 = zone["yard"].to_local(place)
		var half: Vector2 = zone["yard"].half
		if absf(local.x) < half.x and absf(local.z) < half.y and local.y > -3.0 and local.y < ABOVE:
			return zone
	return {}


func _process(delta: float) -> void:
	for zone in zones:
		if _on_guard(zone) and zone["guard"]._body.pose != "stand":
			zone["guard"]._body.animate(0.0, delta)
	_check -= delta
	if _check > 0.0:
		return
	_check = CHECK_EVERY
	var here: Vector3 = world.wanted.player_position()
	var inside := at(here)
	for zone in zones:
		if zone["yard"].global_position.distance_to(here) > 260.0:
			zone["told"] = 0.0
			zone["known"] = false
			continue
		if passes.has(zone["cfg"]["yard"]):
			continue
		if zone == inside:
			_inside(zone, here)
		else:
			_outside(zone, here)


func _outside(zone: Dictionary, here: Vector3) -> void:
	zone["told"] = maxf(0.0, zone["told"] - CHECK_EVERY)
	zone["left"] = minf(GRACE, zone["left"] + CHECK_EVERY * 0.5)
	zone["known"] = zone["known"] and world.wanted.stars > 0
	if not _on_guard(zone):
		_back_to_the_gate(zone)
		return
	var guard: Node3D = zone["guard"]
	var near := guard.global_position.distance_to(here) < HALT_FROM
	if near:
		_watch(guard, here)
		if zone["told"] <= 0.0:
			zone["told"] = WARNS_AGAIN
			GameState.say(Content.t("guard"), Content.t("guard_halt", [Content.display_name(zone["cfg"])]), guard)
	elif guard._body.pose != "stand":
		guard._body.set_pose("stand")
		guard.rotation.y = zone["guard_yaw"]


func _inside(zone: Dictionary, here: Vector3) -> void:
	var watched: bool = _on_guard(zone) and zone["guard"].global_position.distance_to(here) < HALT_FROM * 1.5
	if watched:
		_watch(zone["guard"], here)
	if zone["known"]:
		world.wanted.spotted()
		return
	if zone["left"] == GRACE and world.wanted.stars == 0:
		if watched:
			GameState.say(Content.t("guard"), Content.t("guard_leave"), zone["guard"])
		else:
			GameState.say(Content.t("loudspeaker"), Content.t("zone_leave", [Content.display_name(zone["cfg"])]))
	zone["left"] -= CHECK_EVERY
	if zone["left"] > 0.0 and world.wanted.stars == 0:
		return
	zone["known"] = true
	zone["left"] = 0.0
	Audio.play_at("sounds/car_alarm.wav", zone["yard"].global_position + Vector3.UP * 6.0, 8.0, 0.7)
	world.wanted.caught(zone["cfg"]["crime"], here)
	_turn_out(zone, here)


## Whoever is stationed there, out of the door that is furthest from you.
func _turn_out(zone: Dictionary, here: Vector3) -> void:
	var doors: Array = zone["doors"].duplicate()
	doors.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(here) > b.distance_to(here))
	var team: Dictionary = zone["cfg"].get("team", {})
	for k in int(team.get("count", 0)):
		var door: Vector3 = doors[k % doors.size()]
		world.spawn_cop_at(door + zone["yard"].global_basis.x * (k * 0.9), StringName(team["role"]))


## Up again, or done with a fight: at the gate again once nobody sees them get there.
func _back_to_the_gate(zone: Dictionary) -> void:
	if not is_instance_valid(zone["guard"]):
		return
	var guard: Node3D = zone["guard"]
	if guard.state != "walk" or Around.in_view(world, guard.global_position + Vector3.UP, 120.0) or Around.in_view(world, zone["post"] + Vector3.UP, 120.0):
		return
	guard.go("stand")
	guard.set_process(false)
	guard.visible = true
	guard.global_position = zone["post"]
	guard.rotation.y = zone["guard_yaw"]
	guard._body.set_pose("stand")


func _on_guard(zone: Dictionary) -> bool:
	return is_instance_valid(zone["guard"]) and zone["guard"].state == "stand"


func _watch(guard: Node3D, here: Vector3) -> void:
	guard._face(Vector3(1, 0, 1) * (here - guard.global_position))
	if guard._body.pose != "point":
		guard._body.set_pose("point")


# --- What stands there --------------------------------------------------------------------

func _build(cfg: Dictionary, place: Dictionary) -> Dictionary:
	var yard := Yard.new()
	yard.name = String(cfg["yard"]).to_pascal_case()
	var half: Vector2 = place["size"] * 0.5
	var gate := -half.x * 0.5
	yard.setup(place, Vector2(gate, GATE_WIDE), world.world_gen)
	add_child(yard)
	var front := half.y - 0.6
	var side := half.x - 0.6
	var back := -front
	var fence: Array[Vector3] = [Vector3(gate + GATE_WIDE * 0.5, 0, front), Vector3(side, 0, front), Vector3(side, 0, back), Vector3(-side, 0, back), Vector3(-side, 0, front), Vector3(gate - GATE_WIDE * 0.5, 0, front)]
	if cfg["look"] == "apron":
		var way_out := half.x - TAXI_WIDE - 1.0
		var before: Array[Vector3] = [fence[0], fence[1], fence[2], Vector3(way_out + TAXI_WIDE, 0, back)]
		Fence.along(yard, before, FENCE_HIGH)
		var after: Array[Vector3] = [Vector3(way_out - TAXI_WIDE, 0, back), fence[3], fence[4], fence[5]]
		fence = after
	Fence.along(yard, fence, FENCE_HIGH)
	var boom := Boom.new()
	boom.setup(GATE_WIDE - WAY_ROUND)
	yard.add_child(boom)
	boom.position = Vector3(gate - GATE_WIDE * 0.5 + 0.1, Yard.UP, front)
	_booth(yard, Vector3(gate + GATE_WIDE * 0.5 + 2.2, 0, front - 2.6))
	var doors: Array = []
	match cfg["look"]:
		"base": doors = _base(yard, half)
		"customs": doors = _customs(yard, half)
		"apron": doors = AirfieldKit.apron(yard, half)
	yard.words(Content.display_name(cfg).to_upper(), Vector3(gate + GATE_WIDE * 0.5 + 6.6, 1.95, front + 0.12), 0.42, Color("f4f4f0"))
	yard.block(Vector3(6.4, 0.9, 0.08), Vector3(gate + GATE_WIDE * 0.5 + 6.6, 1.95, front + 0.05), Color("a8322a"))
	yard.finish(1500.0 if cfg["look"] == "apron" else 650.0)  # (a hangar is seen from the air)
	var guard: Node3D = PersonScript.new()
	guard.setup(&"guard", world.region.get("city", {}), Vector2i.ZERO, 0, 1)
	guard.go("stand")
	add_child(guard)
	guard.global_position = yard.to_global(Vector3(gate + GATE_WIDE * 0.5 - 0.7, Yard.UP, front - 1.4))
	guard.rotation.y = yard.rotation.y + PI
	guard.set_process(false)
	guard.fighter = true
	return {"cfg": cfg, "yard": yard, "boom": boom, "guard": guard, "guard_yaw": guard.rotation.y, "post": guard.global_position, "gate": yard.to_global(Vector3(gate, 0, front)),
			"doors": doors.map(func(door: Vector3) -> Vector3: return yard.to_global(door)), "told": 0.0, "left": GRACE, "known": false}


## Where the guard sits when it rains: rounded, glass on all sides, a flat hat of a roof.
func _booth(yard: Yard, at_spot: Vector3) -> void:
	yard.rounded(Vector3(2.4, 1.0, 2.6), 0.14, at_spot + Vector3(0, 0.5 + Yard.UP, 0), Color("d8d4c6"))
	yard.batch.put(Shapes.rounded_box(Vector3(2.26, 1.15, 2.46), 0.1), Transform3D(Basis.IDENTITY, at_spot + Vector3(0, 1.6, 0)), Color("4f6f86"), "window", Yard.MeshBatcher.MAIN, Color(0.9, 0.75, 0.5))
	for x: float in [-1.1, 1.1]:
		for z: float in [-1.2, 1.2]:
			yard.pole(at_spot + Vector3(x, 1.0, z), at_spot + Vector3(x, 2.2, z), 0.12, Color("d8d4c6"))
	yard.rounded(Vector3(3.1, 0.24, 3.3), 0.1, at_spot + Vector3(0, 2.3, 0), Color("59633f"))
	yard.solid(Vector3(2.4, 2.4, 2.6), at_spot + Vector3(0, 1.2, 0))


## An army base: a hangar and the pad before it, two halls to sleep in, a watchtower at two
## corners, a water tank on legs, lamps. Returns the doors people come out of.
func _base(yard: Yard, half: Vector2) -> Array:
	var green := Color("6d7552")
	var hangar := Vector3(half.x - 21.0, Yard.UP, -half.y + 17.0)
	yard.arched_hall(30.0, 11.0, 24.0, hangar, green)
	# Its doors: four tall leaves on a rail, the middle two a little open on the dark.
	yard.block(Vector3(21.0, 7.4, 0.1), hangar + Vector3(0, 3.7, 12.02), Color("23262a"))
	for x: float in [-8.7, -4.6, 4.6, 8.7]:
		yard.block(Vector3(4.9, 7.2, 0.22), hangar + Vector3(x, 3.6, 12.2 + (0.24 if absf(x) < 5.0 else 0.0)), green.lightened(0.14))
		for rib in 3:
			yard.block(Vector3(4.7, 0.12, 0.3), hangar + Vector3(x, 1.4 + rib * 2.2, 12.2 + (0.24 if absf(x) < 5.0 else 0.0)), green.darkened(0.2))
	yard.block(Vector3(22.0, 0.3, 0.7), hangar + Vector3(0, 7.45, 12.3), Color("4a4f45"))
	yard.landing_mark(Vector3(hangar.x, 0, half.y - 24.0), 8.5)
	var doors := [Vector3(hangar.x, 0, hangar.z + 14.0)]
	for k in 2:
		var hall := Vector3(-half.x + 16.0 + k * 17.0, Yard.UP, -half.y + 16.0)
		yard.arched_hall(10.0, 4.6, 20.0, hall, green.lightened(0.08))
		yard.block(Vector3(1.5, 2.2, 0.12), hall + Vector3(0, 1.1, 10.05), Color("3a4034"))
		for x: float in [-2.7, 2.7]:
			yard.batch.put(Yard.MeshBatcher.unit_arrays("box"), Transform3D(Basis.from_scale(Vector3(1.3, 1.0, 0.08)), hall + Vector3(x, 1.8, 10.04)), Color("4f6f86"), "window", Yard.MeshBatcher.MAIN, Color(0.8, 0.66, 0.4))
		doors.append(Vector3(hall.x, 0, hall.z + 11.0))
	_tower(yard, Vector3(half.x - 4.5, 0, half.y - 4.5))
	_tower(yard, Vector3(-half.x + 4.5, 0, -half.y + 4.5))
	_tank(yard, Vector3(-half.x + 6.5, 0, half.y - 14.0))
	yard.floodlight(Vector3(half.x - 3.0, 0, 0), 9.0, Vector3(-1, 0, 0))
	yard.floodlight(Vector3(-half.x + 3.0, 0, 4.0), 9.0, Vector3(1, 0, 0))
	yard.floodlight(Vector3(0, 0, -half.y + 3.0), 9.0, Vector3(0, 0, 1))
	yard.pole(Vector3(-half.x * 0.5 + 17.0, 0, half.y - 6.0), Vector3(-half.x * 0.5 + 17.0, 9.0, half.y - 6.0), 0.12, Color("d9dcde"))
	yard.block(Vector3(2.2, 1.3, 0.03), Vector3(-half.x * 0.5 + 18.15, 8.2, half.y - 6.0), Color("2e8b57"))
	yard.block(Vector3(2.2, 0.4, 0.035), Vector3(-half.x * 0.5 + 18.15, 8.2, half.y - 6.0), Color("f2c94c"))
	return doors


func _tower(yard: Yard, foot: Vector3) -> void:
	var wood := Color("6d6047")
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			yard.pole(foot + Vector3(x * 1.7, 0, z * 1.7), foot + Vector3(x * 1.25, 6.0, z * 1.25), 0.2, wood, "wood")
	for turn in 4:
		var way := Basis(Vector3.UP, turn * PI * 0.5)
		yard.pole(foot + way * Vector3(-1.6, 1.0, 1.6), foot + way * Vector3(1.35, 5.0, 1.35), 0.09, wood, "wood")
		yard.block(Vector3(3.0, 1.0, 0.1), foot + way * Vector3(0, 6.6, 1.45), wood.lightened(0.1), "wood", turn * PI * 0.5)
		yard.pole(foot + way * Vector3(1.4, 7.0, 1.4), foot + way * Vector3(1.4, 8.4, 1.4), 0.12, wood, "wood")
	yard.block(Vector3(3.2, 0.2, 3.2), foot + Vector3(0, 6.05, 0), wood, "wood")
	yard.batch.put(Yard.MeshBatcher.unit_arrays("cone"), Transform3D(Basis(Vector3.UP, PI / 4.0) * Basis.from_scale(Vector3(5.2, 1.3, 5.2)), foot + Vector3(0, 9.0, 0)), Color("59633f"), "paint")
	yard.solid(Vector3(3.6, 9.0, 3.6), foot + Vector3(0, 4.5, 0))


func _tank(yard: Yard, foot: Vector3) -> void:
	var white := Color("dfe0d8")
	for k in 6:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 6.0)
		yard.pole(foot + way * 2.6, foot + way * 2.2 + Vector3(0, 8.0, 0), 0.22, white)
	yard.batch.put(_turned([[7.4, 0.3], [7.5, 1.0], [7.8, 1.75], [8.25, 2.4], [8.8, 2.8], [9.4, 3.0], [11.1, 3.0], [11.7, 2.85], [12.25, 2.5], [12.75, 1.95], [13.1, 1.3], [13.32, 0.65], [13.4, 0.1]]), Transform3D(Basis.IDENTITY, foot), white, "metal")
	yard.batch.put(_turned([[9.9, 3.02], [9.95, 3.05], [10.5, 3.05], [10.55, 3.02]]), Transform3D(Basis.IDENTITY, foot), Color("a8322a"), "metal")
	yard.pole(foot, foot + Vector3(0, 7.6, 0), 0.4, white)
	yard.solid(Vector3(5.0, 13.0, 5.0), foot + Vector3(0, 6.5, 0))


## A shape turned on a lathe: [height, radius] from the bottom up.
static func _turned(rows: Array) -> Array:
	var rings: Array[PackedVector3Array] = []
	for row: Array in rows:
		var ring := PackedVector3Array()
		for k in 28:
			ring.append(Vector3(cos(TAU * k / 28.0) * row[1], row[0], -sin(TAU * k / 28.0) * row[1]))
		rings.append(ring)
	return Shapes.loft(rings)


const BOX_COLORS := ["a8322a", "2f6db5", "d9822b", "3d7a52", "8a8f94", "e0d9c8", "1f5f5b"]


## A customs yard: containers in stacks with lanes between them, the hall where they are
## opened, lamps.
func _customs(yard: Yard, half: Vector2) -> Array:
	var hall := Vector3(half.x - 9.0, Yard.UP, -half.y + 13.0)
	yard.slab(Vector3(13.0, 5.2, 20.0), hall + Vector3(0, 2.6, 0), Color("cfc8b6"))
	var roof: Array[PackedVector3Array] = []
	for z: float in [-10.6, 10.6]:
		var ring := PackedVector3Array()
		for k in 11:
			var u := k / 10.0
			ring.append(Vector3(lerpf(7.2, -7.2, u), 5.1 + sin(PI * u) * 1.7, z))
		ring.append(Vector3(-7.2, 4.9, z))
		ring.append(Vector3(7.2, 4.9, z))
		roof.append(ring)
	yard.batch.put(Shapes.loft(roof), Transform3D(Basis.IDENTITY, hall), Color("7d8a93"), "metal")
	for z: float in [-6.0, 0.0, 6.0]:
		yard.block(Vector3(0.14, 3.6, 4.2), hall + Vector3(-6.55, 1.8, z), Color("9ea3a8"), "metal")
		for rib in 8:
			yard.block(Vector3(0.2, 0.05, 4.2), hall + Vector3(-6.56, 0.3 + rib * 0.45, z), Color("7d8288"), "metal")
		yard.block(Vector3(2.0, 0.16, 4.8), hall + Vector3(-7.4, 4.1, z), Color("2f6db5"))
	var box := _container()
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	for row in 3:
		for column in 4:
			var at_spot := Vector3(-half.x + 6.5 + column * 7.0, Yard.UP, -half.y + 5.0 + row * 9.0)
			if at_spot.z > half.y - 12.0:
				continue
			for level in dice.randi_range(1, 3):
				var tint := Color(String(BOX_COLORS[dice.randi() % BOX_COLORS.size()]))
				yard.batch.put(box, Transform3D(Basis(Vector3.UP, dice.randf_range(-0.02, 0.02)), at_spot + Vector3(0, level * 2.62, 0)), tint, "paint")
				yard.solid(Vector3(6.1, 2.6, 2.45), at_spot + Vector3(0, level * 2.62 + 1.3, 0))
	yard.floodlight(Vector3(0, 0, -half.y + 2.5), 10.0, Vector3(0, 0, 1))
	yard.floodlight(Vector3(-half.x + 2.5, 0, half.y - 4.0), 10.0, Vector3(1, 0, -0.4))
	yard.floodlight(Vector3(half.x - 2.5, 0, half.y - 6.0), 10.0, Vector3(-1, 0, 0))
	return [Vector3(hall.x - 8.0, 0, hall.z), Vector3(hall.x - 8.0, 0, hall.z + 6.0)]


## A freight container, 6.06 m long along X, standing on 0: ribbed sides, corner posts, two
## doors with their bars at one end.
static func _container() -> Array:
	var boxes: Array = [[Vector3(5.96, 2.45, 2.3), Vector3(0, 1.3, 0)]]
	for x: float in [-2.96, 2.96]:
		for z: float in [-1.15, 1.15]:
			boxes.append([Vector3(0.16, 2.59, 0.16), Vector3(x, 1.295, z)])
	for z: float in [-1.16, 1.16]:
		boxes.append([Vector3(6.0, 0.14, 0.12), Vector3(0, 0.07, z)])
		boxes.append([Vector3(6.0, 0.12, 0.12), Vector3(0, 2.53, z)])
		for k in 13:
			boxes.append([Vector3(0.2, 2.3, 0.06), Vector3(-2.7 + k * 0.45, 1.3, z)])
	for z: float in [-0.85, -0.3, 0.3, 0.85]:
		boxes.append([Vector3(0.05, 2.3, 0.05), Vector3(3.02, 1.3, z)])
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var unit := Yard.MeshBatcher.unit_arrays("box")
	for box: Array in boxes:
		points.append_array(Transform3D(Basis.from_scale(box[0]), box[1]) * (unit[0] as PackedVector3Array))
		normals.append_array(unit[1])
	return [points, normals]
