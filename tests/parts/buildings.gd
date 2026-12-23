extends RefCounted
## The city's buildings and streets (core/street_kit.gd, core/city_builder.gd): what they
## take to draw, by kind.

const CityBuilder := preload("res://core/city_builder.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const StreetKit := preload("res://core/street_kit.gd")


func run(t: Node) -> void:
	for region_id in ["bayport", "jakarta"]:
		var cfg: Dictionary = Content.regions[region_id]["city"].duplicate()
		cfg["standalone"] = false
		_print_kinds(region_id, cfg)
		var start := Time.get_ticks_msec()
		var city: Node3D = CityBuilder.build(cfg)
		var took := Time.get_ticks_msec() - start
		var whole := Vector2i.ZERO
		for part in city.get_children():
			whole += _cost(part)
		print("COST %s whole city: %d surfaces, %d triangles, %d signs, built in %d ms" % [region_id, whole.x, whole.y,
				city.find_children("*", "Label3D", true, false).size(), took])
		print("KEPT %s %s" % [region_id, _digest(city)])
		city.free()
	var main: Node = await t.world()
	print("KEPT settlements %s" % _solids(main.settlements).md5_text())
	print("KEPT dice %s" % [_dice()])
	t.check(true, "counted")


## Everything about a city that play stands on, in one word: what is solid and where, the
## shops, the ways in, the homes, the parks and the things to knock over.
func _digest(city: Node3D) -> String:
	var out := PackedStringArray([_solids(city)])
	for what in ["shops", "counters", "parks", "landmarks", "home", "houses"]:
		out.append(var_to_str(city.get_meta(what)))
	for prop: Dictionary in city.get_meta("props"):
		if prop["kind"] in ["bin", "sign"]:
			out.append(var_to_str(prop))
	return "\n".join(out).md5_text()


func _solids(node: Node) -> String:
	var out := PackedStringArray()
	for one: CollisionShape3D in node.find_children("*", "CollisionShape3D", true, false):
		var size: Variant = one.shape.size if one.shape is BoxShape3D else one.shape.points
		out.append("%s %s" % [(one.transform * Vector3(0.1, 0.2, 0.3)).snapped(Vector3.ONE * 0.001), size])
	out.sort()
	return "\n".join(out)


## Where the shared dice are left after one of each thing.
func _dice() -> Array:
	var out := []
	for region_id in ["bayport", "jakarta"]:
		var style: Dictionary = Content.regions[region_id]["city"]["buildings"]
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		var kit := StreetKit.new(null, null, null, rng, style)
		kit.dry = true
		for make: Callable in [
				func() -> void: kit.ruko(5.7, 4, "SHOP"), func() -> void: kit.ruko(7.0, 3, "SHOP", true),
				func() -> void: kit.ruko(5.7, 2, "SHOP", false, true, true), func() -> void: kit.ruko(5.7, 3, "SHOP", false, false, true),
				func() -> void: kit.home(5.7, 3, "SHOP", 2), func() -> void: kit.other_home(5.7, 4, "SHOP", 2),
				func() -> void: kit.tower(Vector3(9.5, 24, 9.5)), func() -> void: kit.house(8.0, 9.0, 2),
				func() -> void: kit.tree(Vector3.ZERO), func() -> void: kit.parked_scooter(Vector3.ZERO, 0.0)]:
			make.call()
			out.append(rng.state)
	return out


## What one of each thing takes, on its own.
func _print_kinds(region_id: String, cfg: Dictionary) -> void:
	var make := {
		"shophouse of 3 floors": func(kit: StreetKit) -> void: kit.ruko(5.7, 3, "SHOP"),
		"corner shophouse of 3 floors": func(kit: StreetKit) -> void: kit.ruko(5.7, 3, "SHOP", true),
		"tower 24 m high": func(kit: StreetKit) -> void: kit.tower(Vector3(9.5, 24, 9.5)),
		"tree": func(kit: StreetKit) -> void: kit.tree(Vector3.ZERO),
		"power pole": func(kit: StreetKit) -> void: kit.power_pole(Vector3.ZERO),
		"cables of one span": func(kit: StreetKit) -> void: kit.pole_cables(Vector3.ZERO, Vector3(17, 0, 0), Vector3(0, 0, 1)),
		"parked scooter": func(kit: StreetKit) -> void: kit.parked_scooter(Vector3.ZERO, 0.0),
		"kerb of one block": func(kit: StreetKit) -> void: CityBuilder._painted_curb(kit, 0, 0, 40, false),
		"road markings": func(kit: StreetKit) -> void: CityBuilder._road_markings(kit, 3, 3, 52.0, 12.0),
	}
	for what: String in make:
		var batch := MeshBatcher.new()
		var body := StaticBody3D.new()
		var labels := Node3D.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		make[what].call(StreetKit.new(batch, body, labels, rng, cfg.get("buildings", {})))
		var node := batch.build()
		var cost := _cost(node)
		print("COST %s one %s: %d surfaces, %d triangles" % [region_id, what, cost.x, cost.y])
		for made in [node, body, labels]:
			made.free()


## Surfaces and triangles of a node and everything under it.
func _cost(node: Node) -> Vector2i:
	var out := Vector2i.ZERO
	for part in [node] + node.find_children("*", "MeshInstance3D", true, false):
		if part is MeshInstance3D and part.mesh:
			for i in part.mesh.get_surface_count():
				var points: int = part.mesh.surface_get_array_index_len(i)
				out += Vector2i(1, (points if points > 0 else part.mesh.surface_get_array_len(i)) / 3)
	return out
