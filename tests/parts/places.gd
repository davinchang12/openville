extends RefCounted
## Places a chase leads to: the paint shop (core/paint_shop.gd), the zones behind a fence
## (core/zones.gd), and the police station's kerb, where your car is held after an arrest
## (core/impound.gd).

const Around := preload("res://core/around.gd")

var t: Node
var main: Node
var player: Node3D
var wanted: Node
var said: Array[String] = []


func run(p_t: Node) -> void:
	t = p_t
	seed(20261224)
	main = await t.world()
	player = main.player
	wanted = main.wanted
	wanted._backup_check = INF
	main.traffic.set_process(false)
	main.highway.set_process(false)
	for one in t.get_tree().get_nodes_in_group("on_wheels"):
		one.traffic.retire(one)
	for one in t.get_tree().get_nodes_in_group("npc"):
		if not one.posted() and one.role != &"guard":
			one.free()
	GameState.subtitle.connect(_on_said)
	t.quickly()
	_yards()
	await _paint_shop()
	await _warned_off()
	await _driven_in()
	await _busted()
	GameState.subtitle.disconnect(_on_said)


func _on_said(_speaker: String, text: String) -> void:
	said.append(text)


func _clear() -> void:
	wanted.clear()
	for cop in t.get_tree().get_nodes_in_group("police"):
		cop.free()
	GameState.health = GameState.MAX_HEALTH
	said.clear()
	await t.frames(2)


## Everything the region asked for has a place: level, dry, beside a road and off it.
func _yards() -> void:
	var gen: RefCounted = main.world_gen
	var asked: Dictionary = main.region["world"]["yards"]
	var wrong: Array[String] = []
	for id: String in asked:
		if not gen.roads.yards.has(id):
			wrong.append(id + " has no place")
			continue
		var yard: Dictionary = gen.roads.yards[id]
		for u: float in [-0.5, 0.0, 0.5]:
			for v: float in [-0.5, 0.0, 0.5]:
				var at: Vector3 = yard["center"] + yard["forward"] * yard["size"].x * u + yard["side"] * yard["size"].y * v
				if absf(gen.height(at.x, at.z) - yard["center"].y) > 0.1:
					wrong.append("%s is not level (%.1f m)" % [id, gen.height(at.x, at.z) - yard["center"].y])
				if gen.road_distance(at.x, at.z) < 4.5:
					wrong.append("%s lies on a road" % id)
	t.check(wrong.is_empty(), "every yard the region asks for has its place, level and off the road (%s)" % ["; ".join(wrong) if not wrong.is_empty() else ", ".join(asked.keys().map(func(id: String) -> String: return "%s at %s" % [id, gen.roads.yards[id]["center"].round()]))])


# --- The paint shop -------------------------------------------------------------------------

func _paint_shop() -> void:
	var system: Node = main.systems["paint_shop"]
	var place: Dictionary = main.landmark("paint_shop")
	t.check(not place.is_empty() and not system.shops.is_empty(), "there is a paint shop, and the map shows where")
	if system.shops.is_empty():
		return
	var shop: Dictionary = system.shops[-1]
	var bay: Vector3 = shop["front"].to_global(shop["bay"])
	var out: Vector3 = -shop["front"].global_basis.z
	await _clear()
	var car: Node3D = main.spawn_taken_vehicle("base.hatchback", bay + out * 9.0 + Vector3.UP * 0.3, atan2(out.x, out.z), "red")
	var had: String = car.plate
	player.enter_vehicle(car)
	main.camera_rig.snap_to_target()
	await t.frames(30)
	GameState.money = 1000
	# The police know this car, and have lost it.
	wanted.heat = 6.0
	wanted.spotted()
	wanted._set_stars(3)
	var knew: float = wanted.description.fits(load("res://core/description.gd").of(player), 200.0)
	var cop: Node3D = main.spawn_cop_at(bay + out * 16.0)
	cop.set_process(false)
	cop.look_at(cop.global_position - out, Vector3.UP)
	car.global_position = bay + Vector3.UP * 0.1
	car.speed = 0.0
	car.velocity = Vector3.ZERO
	await t.frames(90)
	t.check(system.doing == 0 and player.vehicle == car and GameState.money == 1000 and said.any(func(line: String) -> bool: return line == Content.t("paint_watched", [GameState.format_money(200)])),
			"with an officer looking the shutter stays up, and they say why (%s)" % [said])
	cop.free()
	wanted.seen = false
	wanted._sure = 0.0
	wanted.unseen_time = 0.0
	car.global_position = bay + out * 9.0 + Vector3.UP * 0.1
	await t.frames(10)
	car.global_position = bay + Vector3.UP * 0.1
	car.speed = 0.0
	car.velocity = Vector3.ZERO
	var shut := false
	for step in 60 * 10:
		await t.frames(1)
		shut = shut or not shop["shape"].disabled
		if step > 60 and system.doing == 0:
			break
	var fresh: Node3D = player.vehicle
	var look: RefCounted = load("res://core/description.gd").of(player)
	t.check(shut and fresh != null and fresh.paint != "red" and fresh.vehicle_id == "base.hatchback" and GameState.money == 800, "with nobody looking it comes down, and up again on another colour (%s) for $200" % ["no car" if fresh == null else fresh.paint])
	t.check(fresh != null and had != "" and fresh.plate != had and fresh._model.plate == fresh.plate and fresh.has_meta(&"plated"), "and with another number on its plates (%s, it was %s)" % ["" if fresh == null else fresh.plate, had])
	t.check(knew == 1.0 and wanted.description.fits(look, 200.0) == 0.0, "which is not the car they are after")
	var seconds := 0.0
	while wanted.stars == 3 and seconds < 12.0:
		await t.frames(1)
		seconds += 1.0 / 60.0
	t.check(wanted.stars == 2, "and a star goes for it (%d left after %.0f s)" % [wanted.stars, seconds])
	if fresh:
		player.exit_vehicle()
		fresh.free()
	await _clear()


# --- Behind the fence -----------------------------------------------------------------------

func _warned_off() -> void:
	var system: Node = main.systems["zones"]
	t.check(system.zones.size() == 3, "there are three places you may not be (%d)" % system.zones.size())
	for zone: Dictionary in system.zones:
		await _clear()
		var yard: Node3D = zone["yard"]
		var gate: Vector3 = zone["gate"]
		var out: Vector3 = yard.global_basis.z
		var fenced := _fenced(zone)
		player.global_position = gate + out * 9.0 + Vector3.UP * 0.5
		main.camera_rig.snap_to_target()
		await t.frames(60)
		var warned := said.any(func(line: String) -> bool: return line == Content.t("guard_halt", [Content.display_name(zone["cfg"])]))
		var outside: int = wanted.stars
		player.global_position = gate - out * 8.0 + Vector3.UP * 0.5
		await t.frames(180)
		var told := said.has(Content.t("guard_leave")) or said.any(func(line: String) -> bool: return line == Content.t("zone_leave", [Content.display_name(zone["cfg"])]))
		var in_time: int = wanted.stars
		player.global_position = gate + out * 9.0 + Vector3.UP * 0.5
		await t.frames(60)
		var back_out: int = wanted.stars
		player.global_position = gate - out * 8.0 + Vector3.UP * 0.5
		await t.frames(60 * 8)
		var stayed: int = wanted.stars
		var team: int = t.get_tree().get_nodes_in_group("police").size()
		var due := 3 if zone["cfg"]["look"] == "base" else 2
		t.check(fenced == "" and warned and outside == 0 and told and in_time == 0 and back_out == 0,
				"%s: fenced all round but for its gate (%s); the guard says so at the gate, you are told again inside, and nothing comes of it if you go (%s)" % [Content.display_name(zone["cfg"]), fenced, said])
		t.check(stayed == due and team >= int(zone["cfg"]["team"]["count"]), "stay, and it is %d stars, and %d people come out" % [stayed, team])


## "" if a ray at chest height from outside to inside meets the fence everywhere along its
## four sides but at the gate; otherwise where it does not.
func _fenced(zone: Dictionary) -> String:
	var yard: Node3D = zone["yard"]
	var half: Vector2 = yard.half
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var gate: float = yard.to_local(zone["gate"]).x
	# (An apron's back is open to the field, for its planes.)
	var taxi: float = load("res://core/zones.gd").TAXI_WIDE if zone["cfg"]["look"] == "apron" else 0.0
	var holes: Array[String] = []
	for side in 4:
		var long := half.x if side % 2 == 0 else half.y
		var deep := half.y if side % 2 == 0 else half.x
		var way := Basis(Vector3.UP, side * PI * 0.5)
		for k in 41:
			var along := lerpf(-long + 1.0, long - 1.0, k / 40.0)
			if side == 0 and absf(along - gate) < 4.2:
				continue
			if side == 2 and absf(-along - (half.x - taxi - 1.0)) < taxi + 0.1:
				continue
			var from: Vector3 = yard.to_global(way * Vector3(along, 0, deep + 0.8) + Vector3.UP * 1.3)
			var to: Vector3 = yard.to_global(way * Vector3(along, 0, deep - 2.0) + Vector3.UP * 1.3)
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 8)).is_empty():
				holes.append("side %d at %.0f m" % [side, along])
	return ", ".join(holes)


## Through the barrier at speed: it gives, and lies aside.
func _driven_in() -> void:
	await _clear()
	var zone: Dictionary = main.systems["zones"].zones[-1]
	var yard: Node3D = zone["yard"]
	var out: Vector3 = yard.global_basis.z
	var boom: Node3D = yard.find_child("Boom", true, false)
	var car: Node3D = main.spawn_taken_vehicle("base.hatchback", boom.to_global(Vector3(3.6, 0.2, 12.0)), yard.global_rotation.y, "red")
	player.enter_vehicle(car)
	main.camera_rig.snap_to_target()
	await t.frames(20)
	car.speed = 14.0
	var broke := false
	for step in 120:
		await t.frames(1)
		broke = broke or boom.broken
	var inside: float = (car.global_position - zone["gate"]).dot(-out)
	t.check(broke and inside > 3.0 and not car.wrecked, "a car goes through the barrier (%.0f m inside; it is bent aside: %s)" % [inside, broke])
	player.exit_vehicle()
	car.free()
	await _clear()


# --- After an arrest ------------------------------------------------------------------------

func _busted() -> void:
	await _clear()
	var impound: Node = main.systems["impound"]
	var station: Vector3 = main.landmark("police_station")["pos"]
	var car: Node3D = main.spawn_taken_vehicle("base.coupe", Vector3(-3, 0.3, 40), 0.0, "")
	player.enter_vehicle(car)
	await t.frames(10)
	GameState.money = 1000
	var gunplay: Node = main.systems["gunplay"]
	gunplay.take("base.pistol")
	gunplay.add_rounds("light", 24)
	GameState.armour = 50.0
	wanted.heat = 3.0
	wanted.spotted()
	wanted._set_stars(2)
	main.busted()
	await t.frames(1)
	var health := GameState.health
	var put := player.global_position
	player.struck(Vector3(9, 0, 0), null)
	player.take_hit(30.0, null)
	Input.action_press("move_forward")
	await t.frames(1)
	t.check(player.away and GameState.health == health and not player.thrown and player.global_position == put and put.distance_to(station) < 3.0,
			"while it is dark nobody can hurt you, nor do you move (%.0f of %.0f health, %.2f m)" % [GameState.health, health, player.global_position.distance_to(put)])
	Input.action_release("move_forward")
	await t.frames(28)
	t.check(not player.away, "and then you are yourself again")
	t.check(player.vehicle == null and wanted.stars == 0 and GameState.money == 800 and impound.held() == [car] and car.global_position.distance_to(station) < 40.0 and car.global_position.distance_to(Vector3(-3, 0.3, 40)) > 5.0,
			"arrested in a car, it is towed to the kerb by the station (%.0f m from its door)" % car.global_position.distance_to(station))
	t.check(gunplay.carried.is_empty() and gunplay.rounds.is_empty() and GameState.armour == 0.0 and gunplay.busted(null) == "", "they keep your weapons, your rounds and your armour, and say so only if you had any")
	var kept: Dictionary = impound.save()
	impound.restore(kept)
	t.check(kept.get("cars", []).size() == 1 and JSON.stringify(kept).length() < 100 and int(car.get_meta(&"impounded")) == impound.fee, "a save says which car they hold (%s)" % [kept])
	GameState.money = 100
	var refused: bool = car.door_tried(player)
	GameState.money = 400
	var opened: bool = car.door_tried(player)
	t.check(not refused and opened and GameState.money == 400 - impound.fee and impound.held().is_empty(), "short of the fee its door stays shut; paid, it opens and is yours ($%d left)" % GameState.money)
	# In a police car, on foot: nothing to hold.
	t.check(impound.busted(null) == "", "on foot there is nothing to tow")
