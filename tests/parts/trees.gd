extends RefCounted
## Trees out of town are in the way (core/trunks.gd), as you would find out: at the wheel, on foot,
## with a gun, hiding, and through the camera's eye (core/camera_wood.gd); and so they are for
## everyone else. And none is in the way of what is played out there.
##
## Each check looks for a tree that stands so that nothing else decides it: its own strip of
## ground before and behind it is level and has nothing growing on it.

const Trunks := preload("res://core/trunks.gd")
const Tile := preload("res://core/terrain_tile.gd")
const Terrain := preload("res://core/terrain.gd")
const HitVolumes := preload("res://core/hit_volumes.gd")
const Gunman := preload("res://core/gunman.gd")
const CastMember := preload("res://core/cast_member.gd")
const TrafficCar := preload("res://core/traffic_car.gd")
const Pursuit := preload("res://core/pursuit.gd")
const Lanes := preload("res://core/lanes.gd")
const Wanted := preload("res://core/wanted.gd")
const Places := preload("res://core/places.gd")

const GROWN := ["base.live_oak", "base.broadleaf", "base.slash_pine", "base.bald_cypress", "base.sabal_palm"]

## By which of its words one tells a place (core/places.gd, core/town_places.gd).
const PLACED := ["shop", "landmark", "town", "pier", "station", "stop", "moored", "round", "yard"]
const LAID := ["node", "block", "shore", "kerb"]

var t: Node
var main: Node
var player: CharacterBody3D
var car: CharacterBody3D
var gen: RefCounted
var plants: Array[Dictionary] = []  # {id, at, thick, top, gives, tile, cell, i}
var used := {}


func run(kit: Node) -> void:
	t = kit
	seed(20261226)
	main = await t.world()
	player = main.player
	gen = main.world_gen
	main.traffic.set_process(false)
	main.highway.set_process(false)
	main.weather.set_process(false)
	car = main.spawn_vehicle("base.hatchback", player.global_position + Vector3(0, 0.3, 0), 0.0, "test:trees")
	await _look_about(_in_a_wood())
	t.check(plants.size() > 1500, "there is a wood to try it in (%d plants round it)" % plants.size())
	await _by_car()
	await _through_bushes()
	await _on_foot()
	await _shots_and_looks()
	await _behind_one()
	await _with_the_camera()
	await _others_go_round()
	await _cars_after_you()
	await _nobody_inside()
	await _few_shapes()
	# (What is played, in the city as it is: the small one has other roads.)
	t.small_bayport(false)
	main = await t.world()
	player = main.player
	gen = main.world_gen
	_in_no_ones_way()
	_where_things_are_set()


# --- Finding a tree --------------------------------------------------------------------------

func _in_a_wood() -> Vector3:
	for ring in range(12, 110):
		for k in 24:
			var at := Vector3(cos(k * TAU / 24.0), 0.0, sin(k * TAU / 24.0)) * ring * 30.0
			var fits := true
			for aside: Vector3 in [Vector3.ZERO, Vector3(35, 0, 0), Vector3(-35, 0, 0), Vector3(0, 0, 35), Vector3(0, 0, -35)]:
				var p := at + aside
				var h: float = gen.height(p.x, p.z)
				if h < gen.sea_level + 4.0 or h > gen.sea_level + 60.0 or gen.city_gap(p.x, p.z) < 60.0 or gen.wood(p.x, p.z, h - gen.sea_level) < 0.75:
					fits = false
					break
			if fits:
				at.y = gen.height(at.x, at.z)
				return at
	return Vector3.INF


## Puts the ground there, and lists what grows on it.
func _look_about(at: Vector3) -> void:
	if player.vehicle:
		player.exit_vehicle()
	player.global_position = at + Vector3.UP * 0.6
	player.velocity = Vector3.ZERO
	main.terrain.build_near_now(at)
	await t.frames(4)
	plants.clear()
	for tile: Tile in Trunks._tiles.values():
		for cell: Vector2i in tile.standing:
			var all: PackedFloat32Array = tile.standing[cell]
			for i in range(0, all.size(), Trunks.PLANT):
				var kind: RefCounted = tile.kind_of(int(all[i + 6]))
				var big := all[i + 3]
				plants.append({"id": kind.id, "at": Vector3(all[i], all[i + 2], all[i + 1]), "thick": kind.solid.x * big, "top": kind.solid.y * big * all[i + 4],
						"round": 3.2 * big if kind.lies != Vector2.ZERO else maxf(kind.solid.x, kind.gives.x) * big, "big": big, "tall": big * all[i + 4], "tile": tile, "cell": cell, "i": i, "kind": kind})


## One of these kinds with a level strip before and behind it, so many metres and half so wide:
## {the plant, "way": over it along the strip}. Each is given once.
func _one(ids: Array, before: float, after: float, half: float) -> Dictionary:
	for plant in plants:
		if not plant["id"] in ids or used.has(plant["at"]):
			continue
		var at: Vector3 = plant["at"]
		var near := plants.filter(func(other: Dictionary) -> bool: return other["at"] != at and absf(other["at"].x - at.x) < before + 6.0 and absf(other["at"].z - at.z) < before + 6.0)
		for k in 16:
			var way := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 16.0)
			if _strip_is_free(at, way, before, after, half, near):
				used[at] = true
				return plant.merged({"way": way})
	return {}


func _strip_is_free(at: Vector3, way: Vector3, before: float, after: float, half: float, near: Array) -> bool:
	var a := Vector2(at.x - way.x * before, at.z - way.z * before)
	var b := Vector2(at.x + way.x * after, at.z + way.z * after)
	for other: Dictionary in near:
		var p := Vector2(other["at"].x, other["at"].z)
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < half + float(other["round"]):
			return false
	var last := NAN
	for metres in range(-int(before), int(after) + 1, 3):
		var p := at + way * metres
		var h: float = gen.height(p.x, p.z)
		if h < gen.sea_level + 0.5 or gen.road_distance(p.x, p.z) < 8.0 or (not is_nan(last) and absf(h - last) > 0.45):
			return false
		last = h
	return true


func _on_ground(at: Vector3, up := 0.05) -> Vector3:
	return Vector3(at.x, gen.height(at.x, at.z) + up, at.z)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _yaw(way: Vector3) -> float:
	return atan2(-way.x, -way.z)


# --- At the wheel ----------------------------------------------------------------------------

## Off it goes at a tree, at this speed and so far to its right, until something has happened to it.
func _drive_at(tree: Dictionary, pace: float, aside: float, seconds := 2.6, before := 20.0) -> Dictionary:
	var way: Vector3 = tree["way"]
	var right := way.cross(Vector3.UP)
	var from: Vector3 = tree["at"] - way * before + right * aside
	car.repair()
	if player.vehicle != car:
		player.enter_vehicle(car)
	car.fuel = car.fuel_capacity
	car.global_position = _on_ground(from, 0.4)
	car.rotation = Vector3(0.0, _yaw(way), 0.0)
	car.velocity = Vector3.ZERO
	car.speed = 0.0
	car.handling.slip = 0.0
	car.handling.spin = 0.0
	GameState.health = 100.0
	main.terrain.build_near_now(car.global_position)
	await t.frames(12)
	t._hush(Audio.stream("sounds/crash.wav"))
	var out := {"hit": 0.0, "on": -INF, "turned": 0.0, "slowest": INF, "shook": 0.0, "crashes": 0, "after": 0.0, "nearest": INF}
	car.rotation.y = _yaw(way)
	car.speed = pace
	var since := 0
	for i in int(seconds * 60.0):
		if out["hit"] > 2.5 or car.speed > pace + 1.0:
			Input.action_release("move_forward")
		else:
			Input.action_press("move_forward")
		await t.frames(1)
		var to: Vector3 = car.global_position - tree["at"]
		out["on"] = maxf(out["on"], to.dot(way))
		out["nearest"] = minf(out["nearest"], Vector2(to.x, to.z).length())
		out["hit"] = maxf(out["hit"], car.last_impact)
		out["shook"] = maxf(out["shook"], main.camera_rig._shake)
		out["crashes"] = maxi(out["crashes"], t._sounds(Audio.stream("sounds/crash.wav")))
		if out["hit"] > 2.5 or to.dot(way) > 0.0:
			since += 1
			out["slowest"] = minf(out["slowest"], absf(car.speed))
			out["turned"] = maxf(out["turned"], absf(angle_difference(car.rotation.y, _yaw(way))))
		if since == 6:
			out["after"] = car.moving().length()
	Input.action_release("move_forward")
	out["health"] = car.health
	out["you"] = GameState.health
	car.speed = 0.0
	return out


func _by_car() -> void:
	var tree := _one(GROWN, 24.0, 9.0, 2.4)
	t.check(not tree.is_empty(), "a grown tree to drive at")
	if tree.is_empty():
		return
	var met := await _drive_at(tree, 17.0, 0.0)
	print("  %s, %.2f m thick, square on: %s" % [tree["id"], tree["thick"], met])
	t.check(met["on"] < 0.0 and met["after"] < 5.0 and met["hit"] > 11.0, "a car driven into a trunk at 60 km/h stops at it (%.1f m short of its middle, %.1f m/s left)" % [-met["on"], met["after"]])
	t.check(met["health"] < 70.0 and met["crashes"] > 0 and met["shook"] > 0.4, "dented, with the noise and the jolt of a crash (condition %.0f, %d heard, shaken %.2f)" % [met["health"], met["crashes"], met["shook"]])
	t.check(met["you"] < 96.0, "and you are hurt (health %.0f)" % met["you"])
	var half: float = car.hull.size.x * 0.5
	var corner := await _drive_at(tree, 17.0, half * 0.72)
	print("  with a corner: %s" % corner)
	t.check(corner["hit"] > 6.0 and corner["turned"] > 0.35 and corner["turned"] > met["turned"] + 0.2, "met with a corner it is thrown round (%.2f rad; square on %.2f)" % [corner["turned"], met["turned"]])
	# (A thick one, which the box of the car meets with nothing but its edge.)
	tree = _one(["base.live_oak"], 24.0, 12.0, 2.6)
	t.check(not tree.is_empty(), "a thick one to drive past, too near")
	if tree.is_empty():
		return
	# (It goes by to the right of it: the left side of its box, which need not be as far out as the other.)
	var left: float = car._collider.shape.size.x * 0.5 - car._box_center.x
	print("  %s, %.2f m thick; the car %.2f m to its left, %.2f m to its right" % [tree["id"], tree["thick"], left, car._collider.shape.size.x - left])
	var scraped := await _drive_at(tree, 17.0, left + tree["thick"] * 0.6)
	print("  with its side: %s" % scraped)
	t.check(scraped["hit"] > 2.5 and scraped["on"] > 2.0 and scraped["after"] > 6.0, "met with its edge it goes on, thrown aside (%.1f m past it, still %.1f m/s, turned %.2f rad)" % [scraped["on"], scraped["after"], scraped["turned"]])
	var slow := await _drive_at(tree, 2.0, 0.0, 5.0, 7.0)
	t.check(slow["on"] < 0.0 and slow["on"] > -4.0 and slow["you"] == 100.0, "rolled up to slowly it stops the car and hurts nobody (%.1f m short of its middle, health %.0f)" % [-slow["on"], slow["you"]])
	player.exit_vehicle()


func _through_bushes() -> void:
	for id: String in ["base.sapling", "base.wax_myrtle"]:
		var plant := _one([id], 24.0, 14.0, 1.6)
		t.check(not plant.is_empty(), "a %s to drive at" % id)
		if plant.is_empty():
			continue
		# (The same way beside it, for what the ground alone does.)
		var met := await _drive_at(plant, 13.0, 0.0, 2.2)
		var tile: Tile = plant["tile"]
		var all: PackedFloat32Array = tile.standing[plant["cell"]]
		var i: int = plant["i"]
		var drawn: PackedFloat32Array = tile.plants[id][int(all[i + 7])]
		var up := drawn[int(all[i + 8]) * 16 + 5]
		print("  %s: %s, %.2f of its height" % [id, met, up / plant["tall"]])
		t.check(met["on"] > 4.0 and met["hit"] < 2.5 and met["slowest"] > 8.0 and met["health"] == 100.0, "a car goes through a %s: %.1f m past it, never under %.1f m/s, no dent" % [id, met["on"], met["slowest"]])
		t.check(all[i + 3] == 0.0 and up < plant["tall"] * 0.5, "and it lies there afterwards (%.0f %% of its height)" % (100.0 * up / plant["tall"]))
		var afar := _stand_in_of(tile, plant["at"])
		t.check(afar.x >= 0.0 and afar.x < plant["tall"] * 0.5 and afar.y >= 0.0 and afar.y < plant["tall"] * 0.5,
				"and is seen to lie there from down the road as well (%.2f m and, as it is drawn now, %.2f m of %.1f)" % [afar.x, afar.y, plant["tall"]])
		player.exit_vehicle()


## How high what stands for a plant from afar is: as its tile has it, and as it is drawn (-1: there is none).
func _stand_in_of(tile: Tile, at: Vector3) -> Vector2:
	for k in tile.stand_ins.size():
		var square: PackedFloat32Array = tile.stand_ins[k]
		for i in range(0, square.size(), 16):
			if absf(square[i + 3] - at.x) < 0.01 and absf(square[i + 11] - at.z) < 0.01:
				var many: MultiMeshInstance3D = main.terrain._draws(tile, Terrain.FROM_AFAR, k)
				return Vector2(square[i + 5], many.multimesh.get_instance_transform(i / 16).basis.y.y if many else -1.0)
	return Vector2(-1.0, -1.0)


# --- On foot ---------------------------------------------------------------------------------

func _stand(at: Vector3) -> void:
	player.global_position = _on_ground(at)
	player.velocity = Vector3.ZERO
	GameState.health = 100.0
	GameState.energy = 100.0
	await t.frames(6)


func _walk_at(tree: Dictionary, aside: float, seconds: float) -> Dictionary:
	var way: Vector3 = tree["way"]
	await _stand(tree["at"] - way * 3.0 + way.cross(Vector3.UP) * aside)
	main.camera_rig.yaw = _yaw(way)
	var out := {"nearest": INF, "on": -INF}
	Input.action_press("move_forward")
	for i in int(seconds * 60.0):
		await t.frames(1)
		out["nearest"] = minf(out["nearest"], _flat(player.global_position, tree["at"]))
		out["on"] = maxf(out["on"], (player.global_position - tree["at"]).dot(way))
	Input.action_release("move_forward")
	return out


func _on_foot() -> void:
	car.global_position += Vector3(0, 0, 40)
	for id: String in ["base.live_oak", "base.slash_pine", "base.boulder"]:
		var tree := _one([id], 6.0, 5.0, 1.4)
		if tree.is_empty():
			t.check(false, "a %s to walk at" % id)
			continue
		var met := await _walk_at(tree, 0.12, 4.0)
		var body: float = tree["thick"] + 0.35
		t.check(met["nearest"] > body - 0.12 and met["nearest"] < body + 0.25 and met["on"] > 1.0, "you cannot walk through a %s (never nearer than %.2f m to its middle, it is %.2f m thick), you slide round it (%.1f m past it)" % [id, met["nearest"], tree["thick"], met["on"]])
	var bush := _one(["base.wax_myrtle"], 6.0, 5.0, 1.0)
	if not bush.is_empty():
		var through := await _walk_at(bush, 0.0, 2.4)
		t.check(through["nearest"] < 0.4 and through["on"] > 1.0, "through a bush you can go (%.1f m past it)" % through["on"])
		await _stand(bush["at"])
		var slowed := Trunks.through(player.global_position)
		t.check(slowed < 0.75 and Trunks.through(player.global_position + bush["way"] * 4.0) == 1.0, "slowly (%.0f %% of your pace)" % (slowed * 100.0))


# --- Shots, eyes and cover -------------------------------------------------------------------

func _someone(at: Vector3) -> Node3D:
	var one: Node3D = t._stander(_on_ground(at))
	one.fighter = false
	one._back_to_walking()
	one.set_process(false)
	one.visible = true
	one.global_position = _on_ground(at)
	return one


func _shots_and_looks() -> void:
	var tree := _one(GROWN, 16.0, 5.0, 1.5)
	if tree.is_empty():
		t.check(false, "a tree to hide behind")
		return
	var way: Vector3 = tree["way"]
	var right := way.cross(Vector3.UP)
	var here := _on_ground(tree["at"] - way * 13.0)
	await _stand(here)
	var them := _someone(tree["at"] + way * (tree["thick"] + 0.6))
	await t.frames(3)
	var from := here + Vector3.UP * 1.35
	var chest := HitVolumes.chest(them)
	var behind := HitVolumes.ray(main, from, chest, [player])
	var was: float = them.health
	var dice := RandomNumberGenerator.new()
	dice.seed = 3
	main.get_node("Shots").fire(player, Content.weapons["base.rifle"], from, (chest - from).normalized(), 0.0, dice)
	t.check(not behind.is_empty() and behind["who"] == null and behind["surface"] == &"wood" and them.health == was, "a trunk stops a bullet meant for whoever stands behind it (%s after %.1f m, health %.0f)" % [behind.get("surface", ""), behind.get("far", 0.0), them.health])
	t.check(not main.wanted._clear_line(here, them.global_position) and main.wanted._clear_line(here, them.global_position, false), "and hides them")
	them.global_position = _on_ground(tree["at"] + way * (tree["thick"] + 0.6) + right * 1.3)
	var beside := HitVolumes.ray(main, from, HitVolumes.chest(them), [player])
	t.check(beside.get("who") == them and main.wanted._clear_line(here, them.global_position), "a step to the side they are seen, and hit")

	# (An officer looks for you.)
	var cop := _someone(here)
	cop.look_at(cop.global_position + way, Vector3.UP)
	await _stand(tree["at"] + way * (tree["thick"] + 0.6))
	var hidden: bool = not main.wanted.sees(cop, player.global_position)
	await _stand(tree["at"] + way * (tree["thick"] + 0.6) + right * 1.3)
	t.check(hidden and main.wanted.sees(cop, player.global_position), "an officer 13 m off does not see you behind it, and does beside it")

	# (Too far from you for any of them to have a shape.)
	them.global_position = _on_ground(tree["at"] + way * (tree["thick"] + 0.6))
	chest = HitVolumes.chest(them)
	await _stand(tree["at"] - way * 170.0)
	await t.frames(8)
	var far_off := HitVolumes.ray(main, from, chest)
	t.check(not Trunks._is_up(tree["at"]) and far_off.get("surface") == &"wood" and not main.wanted._clear_line(here, them.global_position), "170 m from you a trunk does the same (%s)" % far_off.get("surface", "nothing"))
	them.free()
	cop.free()


## Shot at in a wood, they get behind a trunk.
func _behind_one() -> void:
	var tree := _one(GROWN.slice(0, 4), 18.0, 6.0, 1.6)
	if tree.is_empty() or tree["thick"] < Gunman.HIDES_FROM:
		t.check(false, "a tree to take cover behind")
		return
	var way: Vector3 = tree["way"]
	await _stand(tree["at"] - way * 15.0)
	var them := _someone(tree["at"] + way.cross(Vector3.UP) * 2.5 - way * 0.5)
	them.look_at(player.global_position * Vector3(1, 0, 1) + Vector3.UP * them.global_position.y, Vector3.UP)
	var gun := Gunman.new(them, "base.pistol", 0.6)
	gun.dice.seed = 5
	gun.foe = player
	gun.runs = false
	gun.felt(10.0)
	var after := INF
	var nearest := INF
	for i in 60 * 8:
		GameState.health = 100.0
		gun.fight(1.0 / 60.0)
		for plant in _round(them.global_position, 3.0):
			nearest = minf(nearest, _flat(them.global_position, plant["at"]) - plant["thick"])
		if gun.doing == &"cover" and them._body.low:
			after = i / 60.0
			break
		await t.get_tree().physics_frame
	var by := _round(them.global_position, 1.4)
	var eyes := player.global_position + Vector3.UP * 1.6
	t.check(after < 6.0 and not by.is_empty() and not HitVolumes.clear(main, eyes, them.global_position + Vector3.UP * 0.65), "shot at in a wood they get down behind a trunk (%s, after %.1f s)" % [by[0]["id"] if not by.is_empty() else "nothing", after])
	t.check(nearest > 0.2, "and never went through one (%.2f m from the bark at the nearest)" % nearest)
	them.free()


## The trunks that come this near to a place.
func _round(at: Vector3, within: float) -> Array[Dictionary]:
	return plants.filter(func(one: Dictionary) -> bool: return one["thick"] > 0.0 and one["kind"].lies == Vector2.ZERO and _flat(one["at"], at) < within + one["thick"])


# --- The camera ------------------------------------------------------------------------------

func _with_the_camera() -> void:
	var rig: Node3D = main.camera_rig
	rig.style = &"follow"
	await _past_the_camera(rig)
	var needed := 0  # steps the camera would have been in leaves, had it stayed up where it wants to be
	for how: String in ["walking", "running", "driving"]:
		var worst := {"in": 0, "crown": 0, "jump": 0.0, "steps": 0, "gone": 0.0, "near": INF}
		var from := _in_a_wood()
		var way := Vector3.ZERO
		for k in 12:  # (the way with the most trees along it)
			var other := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 12.0)
			if way == Vector3.ZERO or _along(from, other) > _along(from, way):
				way = other
		await _stand(from - way * 35.0)
		var yaw := _yaw(way)
		main.camera_rig.yaw = yaw
		main.camera_rig.pitch = -0.35
		main.camera_rig.snap_to_target()
		await t.frames(20)
		var began: Vector3 = player.global_position
		var last := Vector3.INF
		var where := ""
		var leaves := ""
		rig.set_process(false)  # (a picture each step, however fast this machine is)
		if how == "driving":
			player.enter_vehicle(car)
			car.set_physics_process(false)
			await t.frames(30)
		else:
			Input.action_press("move_forward")
			if how == "running":
				Input.action_press("run")
		var on := 0.0
		for i in 60 * (12 if how == "walking" else 8):
			main.camera_rig.yaw = yaw
			GameState.energy = 100.0
			if how == "driving":
				# (Straight on through whatever is there: where the camera is, not how one steers.)
				on += 9.0 / 60.0
				var spot := began + way * on
				car.global_transform = Transform3D(Basis(Vector3.UP, yaw), _on_ground(spot, 0.3))
				car.speed = 9.0
				car.velocity = way * 9.0
			await t.frames(1)
			rig._process(1.0 / 60.0)
			var eye: Vector3 = rig._camera.get_camera_transform().origin
			var you: Vector3 = main.camera_rig.global_position
			worst["steps"] += 1
			var wants := _wants(rig)
			needed += int(_round(wants, 7.0).any(func(plant: Dictionary) -> bool: return _in_its_crown(plant, _flat(wants, plant["at"]), wants.y - plant["at"].y)))
			for plant in _round(eye, 7.0):
				var off := _flat(eye, plant["at"])
				var up: float = eye.y - plant["at"].y
				if up < plant["top"]:
					worst["near"] = minf(worst["near"], off - plant["thick"])
					worst["in"] += int(off < plant["thick"] + 0.05)
				# (Where a tree stands so far down a slope that you go through its leaves yourself, so does the camera.)
				if _in_its_crown(plant, off, up) and you.y - plant["at"].y < plant["kind"].under.y * plant["tall"]:
					worst["crown"] += 1
					leaves = "step %d, %s, %.1f m from it, %.1f m up, it is %s, lid %.1f, arm from %.1f" % [i, plant["id"], off, up, Vector2(plant["kind"].under.x * plant["big"], plant["kind"].under.y * plant["tall"]), rig._wood.lid, you.y - plant["at"].y]
			if last != Vector3.INF:
				var gone := (eye - you).distance_to(last)
				if gone > worst["jump"]:
					worst["jump"] = gone
					where = "step %d, %.1f m back of %.1f, room %.1f, lid %.1f, aside %s" % [i, rig._spring.get_hit_length(), rig._spring.spring_length, rig._room.room, rig._wood.lid, rig._wood.aside]
			last = eye - you
		worst["gone"] = _flat(began, main.camera_rig.global_position)
		Input.action_release("move_forward")
		Input.action_release("run")
		if how == "driving":
			car.speed = 0.0
			car.velocity = Vector3.ZERO
			car.set_physics_process(true)
			player.exit_vehicle()
		rig.set_process(true)
		print("  the camera, %s: %s, most at %s; in leaves at %s" % [how, worst, where, leaves])
		t.check(worst["gone"] > 25.0 and worst["in"] == 0, "%s %.0f m through a wood the camera is never in a trunk (%d of %d steps; %.2f m from one at the nearest)" % [how, worst["gone"], worst["in"], worst["steps"], worst["near"]])
		t.check(worst["crown"] < worst["steps"] * 0.01, "nor among the leaves of a crown (%d steps)" % worst["crown"])
		t.check(worst["jump"] < 0.3, "and it does not jump (%.2f m in a sixtieth of a second at most)" % worst["jump"])
	t.check(needed > 20, "(it would have been in leaves for %d steps, had it not come down)" % needed)


## Where the camera would be if no tree minded.
func _wants(rig: Node3D) -> Vector3:
	return rig.global_position + rig.global_basis * Vector3(0.0, -sin(rig.pitch), cos(rig.pitch)) * rig._length


## Away from a trunk at your back: it stands right where the camera comes along behind you.
func _past_the_camera(rig: Node3D) -> void:
	for id: String in ["base.live_oak", "base.slash_pine"]:
		var tree := _one([id], 7.0, 14.0, 1.4)
		if tree.is_empty():
			t.check(false, "a %s to walk away from" % id)
			continue
		var way: Vector3 = tree["way"]
		await _stand(tree["at"] + way * (tree["thick"] + 0.6) + way.cross(Vector3.UP) * 0.1)
		rig.yaw = _yaw(way)
		rig.pitch = -0.2
		rig.snap_to_target()
		await t.frames(20)
		rig.set_process(false)
		var would := 0
		var inside := 0
		var jump := 0.0
		var last := Vector3.INF
		Input.action_press("move_forward")
		for i in 60 * 4:
			rig.yaw = _yaw(way)
			await t.frames(1)
			rig._process(1.0 / 60.0)
			var eye: Vector3 = rig._camera.get_camera_transform().origin
			would += int(_flat(_wants(rig), tree["at"]) < tree["thick"] and _wants(rig).y < tree["at"].y + tree["top"])
			inside += int(_flat(eye, tree["at"]) < tree["thick"] + 0.05 and eye.y < tree["at"].y + tree["top"])
			if last != Vector3.INF:
				jump = maxf(jump, (eye - rig.global_position).distance_to(last))
			last = eye - rig.global_position
		Input.action_release("move_forward")
		rig.set_process(true)
		t.check(would > 0 and inside == 0 and jump < 0.3, "walk away from a %s and the camera comes round it, not through it (in it for %d steps where %d were to be had, %.2f m in a step at most)" % [id, inside, would, jump])


func _along(from: Vector3, way: Vector3) -> int:
	var a := Vector2(from.x - way.x * 35.0, from.z - way.z * 35.0)
	var b := Vector2(from.x + way.x * 40.0, from.z + way.z * 40.0)
	return plants.filter(func(one: Dictionary) -> bool:
		var p := Vector2(one["at"].x, one["at"].z)
		return one["thick"] > 0.0 and p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < 2.5).size()


## Well inside the leaves, as the outline of its kind has them.
func _in_its_crown(plant: Dictionary, off: float, up: float) -> bool:
	if plant["kind"].under.x < 0.6 or plant["kind"].gives.x > 0.0:
		return false
	var rings: Array = Content.kinds("plants")[plant["id"]]["outline"]
	var y: float = up / plant["tall"]
	for k in range(2, rings.size() - 1):
		var low := minf(rings[k][1], rings[k + 1][1])
		var high := maxf(rings[k][1], rings[k + 1][1])
		if y > low + 0.1 and y < high and off < minf(rings[k][0], rings[k + 1][0]) * plant["big"] * 0.85:
			return true
	return false


# --- Everybody else --------------------------------------------------------------------------

## Runs until `there` says so: how long it took (s; INF: never), and how near the middle of a trunk
## they came for how thick it is.
func _goes(who: Node3D, seconds: float, there: Callable, each := Callable()) -> Dictionary:
	var out := {"after": INF, "bark": INF}
	for i in int(seconds * 60.0):
		if each.is_valid():
			each.call()
		await t.frames(1)
		if not is_instance_valid(who):
			break
		for plant in _round(who.global_position, 2.0):
			out["bark"] = minf(out["bark"], _flat(who.global_position, plant["at"]) - plant["thick"])
		if there.call():
			out["after"] = i / 60.0
			break
	return out


func _others_go_round() -> void:
	var tree := _one(GROWN, 9.0, 9.0, 1.8)
	if tree.is_empty():
		t.check(false, "a tree to go round")
		return
	var way: Vector3 = tree["way"]
	var beyond: Vector3 = tree["at"] + way * 7.0
	await _stand(beyond)
	main.camera_rig.yaw = _yaw(-way)

	# (An officer on foot who has seen you: straight at you, and there is a tree.)
	main.wanted.heat = Wanted.STAR_HEAT[0]
	main.wanted.spotted()
	main.wanted._set_stars(1)
	var cop: Node3D = main.spawn_cop_at(_on_ground(tree["at"] - way * 6.0))
	var came := await _goes(cop, 9.0, func() -> bool: return _flat(cop.global_position, player.global_position) < 2.6, func() -> void: main.wanted.spotted())
	t.check(came["after"] < 8.0 and came["bark"] > 0.2 and came["bark"] < 1.0, "an officer after you on foot goes round it (there after %.1f s, %.2f m from the bark)" % [came["after"], came["bark"]])
	cop.free()
	main.wanted.clear()

	var friend: Node3D = CastMember.new()
	friend.cast_as("bayport.teo", Content.people["bayport.teo"])
	main.npc_root.add_child(friend)
	friend.place(Transform3D(Basis.IDENTITY, _on_ground(tree["at"] - way * 5.0)))
	friend.follow(player)
	var with_you := await _goes(friend, 10.0, func() -> bool: return _flat(friend.global_position, player.global_position) < 3.5)
	t.check(with_you["after"] < 9.0 and with_you["bark"] > 0.2 and with_you["bark"] < 1.0, "whoever is with you does (%.1f s, %.2f m)" % [with_you["after"], with_you["bark"]])
	friend.free()

	var wild: Node = main.systems["wildlife"]
	wild.process_mode = Node.PROCESS_MODE_INHERIT
	wild.closed = true
	await _stand(tree["at"] + way.cross(Vector3.UP) * 60.0)
	for kind: String in ["base.deer", "base.cow"]:
		var one: Node3D = wild.bring(kind, _on_ground(tree["at"] - way * 6.0), 1)[0]
		one.position = _on_ground(tree["at"] - way * 6.0)
		one._heading = _yaw(way)
		var went := await _goes(one, 25.0, func() -> bool: return (one.global_position - tree["at"]).dot(way) > 3.0, func() -> void:
			one._goal = beyond
			one._pace = 2.0
			one._busy = 5.0)
		t.check(went["after"] < 24.0 and went["bark"] > one.wide() - 0.1 and went["bark"] < 2.0, "a %s does (%.1f s, %.2f m from the bark, it is %.2f m to its side)" % [kind, went["after"], went["bark"], one.wide()])
		wild.animals.erase(one)
		one.herd["members"].erase(one)
		one.free()
	wild.process_mode = Node.PROCESS_MODE_DISABLED

	# (All over the wood: from anywhere in it to anywhere else.)
	var stuck: Array[String] = []
	var deepest := INF
	var walks := 0
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var middle := _in_a_wood()
	for n in 60:
		var a := Trunks.beside(middle + Vector3(dice.randf_range(-60, 60), 0, dice.randf_range(-60, 60)))
		var b := Trunks.beside(middle + Vector3(dice.randf_range(-60, 60), 0, dice.randf_range(-60, 60)))
		a.y = gen.height(a.x, a.z)
		b.y = gen.height(b.x, b.z)
		var at := a
		var steps := int(_flat(a, b) / 0.05 * 1.6) + 40
		for i in steps:
			var to := (b - at) * Vector3(1, 0, 1)
			if to.length() < 0.2:
				break
			at += Trunks.past(at, to.normalized() * 0.05, 0.3, to.length(), n + 1)
			at.y = gen.height(at.x, at.z)
			if i % 10 == 0 and Trunks.taken(at, 0.25):
				deepest = 0.0
		walks += 1
		if _flat(at, b) > 0.3:
			stuck.append("%s to %s" % [a, b])
	t.check(stuck.is_empty() and deepest == INF, "%d walks from anywhere to anywhere in the wood, none through a trunk, and nobody is left standing at one %s" % [walks, stuck])


## A patrol car beside the road after you.
func _cars_after_you() -> void:
	var tree := _one(GROWN, 18.0, 18.0, 3.4)
	if tree.is_empty():
		t.check(false, "a tree for a patrol car to go round")
		return
	var way: Vector3 = tree["way"]
	await _stand(tree["at"] + way * 12.0)
	player.enter_vehicle(car)
	car.set_physics_process(false)
	car.global_transform = Transform3D(Basis(Vector3.UP, _yaw(way)), _on_ground(tree["at"] + way * 12.0, 0.3))
	var lane := 0
	for one in main.lanes.lengths.size():
		if main.lanes.kinds[one] == Lanes.ROAD:
			lane = one
			break
	var cop: Node3D = TrafficCar.new()
	cop.sent = true
	cop.setup(main.highway, "base.police_car", Content.vehicles["base.police_car"], lane, 1, main.lanes.point_at(lane, 20.0), 12.0)
	main.highway.add_child(cop)
	cop.set_process(false)
	cop.set_physics_process(false)
	cop.global_transform = Transform3D(Basis(Vector3.UP, _yaw(way)), _on_ground(tree["at"] - way * 15.0))
	cop.speed = 9.0
	var chase := Pursuit.new()
	chase.car = cop
	chase._world = main
	chase.place = Pursuit.BEHIND
	var bark := INF
	var on := -INF
	for i in 60 * 7:
		car.speed = 7.0
		car.global_position = _on_ground(tree["at"] + way * minf(12.0 + i * 7.0 / 60.0, 24.0), 0.3)
		chase._go(1.0 / 60.0, car)
		await t.frames(1)
		bark = minf(bark, _flat(cop.global_position, tree["at"]) - tree["thick"])
		on = maxf(on, (cop.global_position - tree["at"]).dot(way))
	t.check(on > 4.0 and bark > 0.8, "a patrol car off the road steers round it (%.1f m past it, its middle %.2f m from the bark)" % [on, bark])
	cop.free()
	car.set_physics_process(true)
	car.speed = 0.0
	player.exit_vehicle()

	# (And back to its lane from beside the road, where trees stand too.)
	var found := {}
	for one in main.lanes.lengths.size():
		if main.lanes.kinds[one] != Lanes.ROAD or not found.is_empty():
			continue
		for metres in range(60, int(main.lanes.lengths[one]) - 60, 25):
			var spot: Vector3 = main.lanes.point_at(one, metres)
			if gen.city_gap(spot.x, spot.z) < 80.0 or gen.wood(spot.x, spot.z, gen.height(spot.x, spot.z) - gen.sea_level) < 0.4:
				continue
			await _look_about(_on_ground(spot))
			for plant in plants:
				var at: Vector3 = plant["at"]
				if plant["thick"] <= 0.0 or plant["kind"].lies != Vector2.ZERO or _flat(at, spot) > 90.0:
					continue
				var by: int = main.lanes.nearest_lane(at)
				var along: float = main.lanes.along(by, at)
				var out: Vector3 = (at - main.lanes.point_at(by, along)) * Vector3(1, 0, 1)
				if out.length() < 11.0 and out.length() > 5.0 and along > 40.0 and along < main.lanes.lengths[by] - 60.0 and not Trunks.taken(at + out.normalized() * (plant["thick"] + 1.6), 1.2):
					found = {"at": at, "thick": plant["thick"], "out": out.normalized(), "lane": by}
					break
			break
	t.check(not found.is_empty(), "a tree beside a road")
	if found.is_empty():
		return
	cop = TrafficCar.new()
	cop.sent = true
	cop.setup(main.highway, "base.police_car", Content.vehicles["base.police_car"], found["lane"], 1, main.lanes.point_at(found["lane"], 20.0), 12.0)
	main.highway.add_child(cop)
	cop.set_process(false)
	cop.set_physics_process(false)
	var starts: Vector3 = found["at"] + found["out"] * (found["thick"] + 1.6)
	cop.global_transform = Transform3D(Basis(Vector3.UP, _yaw(-found["out"])), _on_ground(starts))
	cop.speed = 5.0
	cop.rejoin()
	var closest := INF
	var astray: bool = cop._astray
	for i in 60 * 8:
		cop.speed = maxf(cop.speed, 4.0)
		cop._along(1.0 / 60.0)
		closest = minf(closest, _flat(cop.global_position, found["at"]) - found["thick"])
		if not cop._astray:
			break
	var off_lane: Vector3 = cop.global_position - main.lanes.point_at(cop._lane, main.lanes.along(cop._lane, cop.global_position))
	t.check(astray and not cop._astray and closest > 0.85 and Vector2(off_lane.x, off_lane.z).length() < 3.0, "and back to its lane it goes round the tree in between (%.2f m from the bark, %.1f m from the lane)" % [closest, Vector2(off_lane.x, off_lane.z).length()])
	cop.free()
	await _look_about(_in_a_wood())


# --- Nothing inside one, and nothing in the way ----------------------------------------------

func _nobody_inside() -> void:
	var tree := _one(["base.live_oak", "base.broadleaf", "base.slash_pine"], 5.0, 5.0, 2.6)
	if tree.is_empty():
		t.check(false, "a tree to be put in")
		return
	var at := _on_ground(tree["at"])
	await _stand(at + tree["way"] * 3.0)
	var cop: Node3D = main.spawn_cop_at(at)
	t.check(not Trunks.taken(cop.global_position, 0.3) and _flat(cop.global_position, at) < 2.5, "an officer put down where a tree is stands beside it (%.2f m)" % _flat(cop.global_position, at))
	cop.free()
	var wild: Node = main.systems["wildlife"]
	var deer: Node3D = wild.bring("base.deer", at, 1)[0]
	t.check(not Trunks.taken(deer.position, deer.wide()), "so does an animal (%.2f m)" % _flat(deer.position, at))
	wild.animals.erase(deer)
	deer.herd["members"].erase(deer)
	deer.free()
	# (The tree is where you would step out of the car.)
	car.global_transform = Transform3D(Basis(Vector3.UP, _yaw(tree["way"])), at)
	car.global_position = _on_ground(at - car.global_basis.x * (1.6 + 0.1), 0.3)
	car.speed = 0.0
	car.velocity = Vector3.ZERO
	player.enter_vehicle(car)
	player.exit_vehicle()
	var out: Vector3 = player.global_position
	await t.frames(10)
	t.check(not Trunks.taken(out, 0.3) and _flat(player.global_position, out) < 0.6, "and you get out of a car on the side where no tree stands (%.2f m from it)" % _flat(out, at))


func _few_shapes() -> void:
	var here := _in_a_wood()
	await _stand(here)
	await t.frames(90)
	var up := Trunks.shapes_up()
	var without := 0
	var solid := 0
	for plant in plants:
		if plant["thick"] <= 0.0:
			continue
		solid += 1
		if _flat(plant["at"], here) < 24.0:
			without += int(not Trunks._is_up(plant["at"]))
	t.check(up > 20 and up < 420 and solid > up * 3, "of %d trunks round you %d have a shape" % [solid, up])
	t.check(without == 0, "every one within 24 m does (%d do not)" % without)
	# At 30 m/s through the wood they are there before you are.
	var way := Vector3.FORWARD
	var late := 0
	var most := 0
	var before := Trunks._stood.size()
	player.set_physics_process(false)
	for i in 60 * 4:
		player.velocity = way * 30.0
		player.global_position = _on_ground(here + way * (i * 0.5 - 60.0), 0.5)
		await t.frames(1)
		if i < 3:
			continue
		for plant in _round(player.global_position + way * 5.0, 6.0):
			late += int(not Trunks._is_up(plant["at"]))
		most = maxi(most, Trunks._stood.size() - before)
		before = Trunks._stood.size()
	player.velocity = Vector3.ZERO
	player.set_physics_process(true)
	print("  %d shapes standing still, %d after 120 m, at most %d squares in a step" % [up, Trunks.shapes_up(), most])
	t.check(late == 0, "at 30 m/s through the wood they are up before you are there (%d late)" % late)
	t.check(Trunks.shapes_up() < 480, "and those behind you are gone again (%d)" % Trunks.shapes_up())


## Race lines, ramps and wherever a vehicle of the region stands.
func _in_no_ones_way() -> void:
	var races := 0
	var points := 0
	var tiles := {}
	var blocked: Array[String] = []
	for id: String in Content.kinds("races"):
		main.systems["races"].course_of(id)  # (each has the trees on its line cut)
	for race: Dictionary in Content.kinds("races").values():
		var course: RefCounted = main.systems["races"].course_of(race["id"])
		if course == null:
			continue
		var over_land := 0
		for k in course.line.size():
			var leg: Dictionary = course.leg_at(minf(k * course.step, course.length - 0.1))
			if leg["way"] == "water":
				continue
			var at: Vector3 = course.line[k]
			if gen.city_gap(at.x, at.z) < 0.0:
				continue
			over_land += 1
			var room: Vector2 = course.room(k * course.step)
			_look_for_trunks(at, minf(maxf(room.y, -room.x), 7.0) + 1.0 if leg["way"] == "country" else 2.6, tiles, race["id"], blocked)
		races += int(over_land > 0)
		points += over_land
	t.check(races >= 2 and points > 200 and blocked.is_empty(), "no trunk stands in the way of a race, with all the room there is to pass (%d races, %d points out of town) %s" % [races, points, blocked.slice(0, 5)])
	var ramps := 0
	blocked.clear()
	for strip: Dictionary in gen.bare:
		for metres in range(int(strip["from"]), int(strip["to"]), 4):
			var on: Vector2 = strip["at"] + strip["ahead"] * metres
			if gen.city_gap(on.x, on.y) > 0.0:
				ramps += 1
				_look_for_trunks(Vector3(on.x, gen.height(on.x, on.y), on.y), 3.0, tiles, "a ramp", blocked)
	t.check(blocked.is_empty(), "nor before a ramp or after it (%d points) %s" % [ramps, blocked.slice(0, 5)])
	blocked.clear()
	var stand := 0
	for one: Node3D in t.get_tree().get_nodes_in_group("vehicle"):
		if one.key.begins_with("vehicle:") and gen.city_gap(one.global_position.x, one.global_position.z) > 0.0:
			stand += 1
			_look_for_trunks(one.global_position, 2.5, tiles, one.key, blocked)
	t.check(blocked.is_empty(), "nor where a car waits for you (%d) %s" % [stand, blocked])


## Every place out of town that a mission, a find, a game or somebody's day names.
func _where_things_are_set() -> void:
	var places: Array[Dictionary] = []
	for folder: String in ["missions", "leads", "finds", "pastimes", "businesses", "people", "scenarios"]:
		_places_in(Content.kinds(folder), folder, places)
	var tiles := {}
	var blocked: Array[String] = []
	var out_there := 0
	for one in places:
		var spot := Places.find(main, one["where"])
		if not Places.known(spot) or gen.city_gap(spot.origin.x, spot.origin.z) < 0.0 or one["where"].has("site") or one["where"].has("afloat"):
			continue
		out_there += 1
		_look_for_trunks(spot.origin, 2.0 if one["where"].get("road", false) else 0.6, tiles, one["what"], blocked)
	t.check(places.size() > 100 and out_there > 20 and blocked.is_empty(), "nor where a mission, a find or a game is set (%d places named, %d of them out of town) %s" % [places.size(), out_there, blocked])


func _places_in(what: Variant, called: String, places: Array[Dictionary]) -> void:
	if what is Array:
		for one: Variant in what:
			_places_in(one, called, places)
	elif what is Dictionary:
		if PLACED.any(func(key: String) -> bool: return what.get(key) is String) or LAID.any(func(key: String) -> bool: return what.get(key) is Array and what[key].size() == 2) or what.get("coast") is float:
			places.append({"what": called, "where": what})
		for key: Variant in what:
			_places_in(what[key], called + "/" + str(key), places)


func _look_for_trunks(at: Vector3, room: float, tiles: Dictionary, what: String, blocked: Array[String]) -> void:
	var key := Vector2i(floori(at.x / Terrain.TILE), floori(at.z / Terrain.TILE))
	if not tiles.has(key):
		var tile := Tile.new(gen, key, Terrain.TILE, Terrain.NEAR_CELLS, [1], Terrain.NEAR_SKIRT, true)
		tile.advance()
		tiles[key] = tile
	var spot := Vector2(at.x, at.z)
	var reach := ceili(room / Trunks.CELL)
	var home := Vector2i(floori(at.x / Trunks.CELL), floori(at.z / Trunks.CELL))
	for i in range(-reach, reach + 1):
		for j in range(-reach, reach + 1):
			var near: PackedFloat32Array = tiles[key].trunks.get(home + Vector2i(i, j), PackedFloat32Array())
			for k in range(0, near.size(), Trunks.FLOATS):
				if spot.distance_to(Geometry2D.get_closest_point_to_segment(spot, Vector2(near[k], near[k + 1]), Vector2(near[k + 2], near[k + 3]))) < room + near[k + 4]:
					blocked.append("%s at %s" % [what, at])
					return
