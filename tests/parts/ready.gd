extends RefCounted
## What is made ahead of its time (core/made_ready.gd): vehicles' shapes a piece at a time
## (core/recipe.gd), and what the graphics card needs to draw what is in the world
## (core/shader_warmth.gd).

const Recipe := preload("res://core/recipe.gd")
const ShaderWarmth := preload("res://core/shader_warmth.gd")


func run(t: Node) -> void:
	_in_pieces(t)
	await _its_own_points(t)
	await _in_the_world(t)


func _in_pieces(t: Node) -> void:
	for id: String in ["base.sedan", "base.bus", "base.scooter"]:
		var model: Dictionary = Content.vehicles[id]["model"]
		var whole := Recipe.new(model)
		var clock := Time.get_ticks_usec()
		whole.advance()
		var at_once := (Time.get_ticks_usec() - clock) / 1000.0
		var pieces := Recipe.new(model)
		var count := 0
		var longest := 0
		var which := ""
		var done := false
		while not done:
			var piece: StringName = pieces._todo[0].get_method()
			clock = Time.get_ticks_usec()
			done = pieces.advance(1)
			var took := Time.get_ticks_usec() - clock
			if took > longest:
				longest = took
				which = piece
			count += 1
		var same: bool = whole.out["drawn"].size() == pieces.out["drawn"].size() and whole.out["roles"].keys() == pieces.out["roles"].keys() \
				and whole.out["bounds"] == pieces.out["bounds"] and whole.out["panels"] == pieces.out["panels"]
		for i in whole.out["drawn"].size():
			same = same and Recipe.points_of(whole.out["drawn"][i]["mesh"]) == Recipe.points_of(pieces.out["drawn"][i]["mesh"])
		t.check(same and count > 20, "%s made in %d pieces is the one made at once (%.1f ms at once, the longest piece %.1f: %s)" % [id, count, at_once, longest / 1000.0, which])


## A car painted another color, or driven into a wall, leaves the others of its kind alone.
func _its_own_points(t: Node) -> void:
	var model: Dictionary = Content.vehicles["base.hatchback"]["model"]
	var plain := Content.build_model(model)
	var was: Array = Recipe.points_of(plain.body._whole).duplicate(true)
	var clock := Time.get_ticks_usec()
	var painted := Content.build_model(model, "yellow")
	var paint := Time.get_ticks_usec() - clock
	t.check(Recipe.points_of(painted.body._whole)[Mesh.ARRAY_COLOR] != was[Mesh.ARRAY_COLOR], "a car in another color has its own colors (made in %.1f ms)" % (paint / 1000.0))
	clock = Time.get_ticks_usec()
	plain.body.hit(Vector3(0, 0.6, -2), Vector3(0, 0, 1), 15.0)
	var blow := Time.get_ticks_usec() - clock
	clock = Time.get_ticks_usec()
	plain.body.take_off(["hood", 0])
	var panel := Time.get_ticks_usec() - clock
	await t.frames(1)
	t.check(Recipe.points_of(plain.body._whole) == was and plain.body._skin.mesh != plain.body._whole, "and neither that nor a crash changes the shape the others share (a blow took %.1f ms, a panel %.1f)" % [blow / 1000.0, panel / 1000.0])
	plain.free()
	painted.free()


func _in_the_world(t: Node) -> void:
	var main: Node = await t.world()
	var ready: Node = main.systems["made_ready"]
	var frames := 0
	while not ready._models.is_empty() and frames < 3000:
		await t.frames(1)
		frames += 1
	var missing: Array = ready._kinds().filter(func(id: String) -> bool: return not Content._recipes.has([Content.vehicles[id]["model"], ""]))
	t.check(missing.is_empty() and ready._kinds().size() > 10, "a while into the game every kind of vehicle here is ready before it comes by (%d kinds, %d frames; not: %s)" % [ready._kinds().size(), frames, missing])

	var known := {}
	for material in ShaderWarmth._of_a_city():
		known[ShaderWarmth._look(material)] = true
	main.city.settle(main.player.global_position)
	var unknown := {}
	var surfaces := 0
	for one: MeshInstance3D in main.city.find_children("*", "MeshInstance3D", true, false):
		if one.get_parent() is RigidBody3D or not one.mesh:
			continue
		for i in one.mesh.get_surface_count():
			var material := one.mesh.surface_get_material(i)
			surfaces += 1
			if material and not known.has(ShaderWarmth._look(material)):
				unknown[material.shader.resource_path if material is ShaderMaterial else str(ShaderWarmth._look(material))] = one.get_parent().name
	t.check(surfaces > 50 and unknown.is_empty(), "what a city's blocks are drawn with is known before they stand (%d surfaces; not: %s)" % [surfaces, unknown])

	var warmth := ShaderWarmth.new()
	main.add_child(warmth)
	warmth.setup(main)
	var looks: int = warmth._todo.size()
	var shown := 0
	while warmth.next() and shown < 5000:
		shown += 1
	t.check(looks > 30 and shown == looks, "everything the world is drawn with is shown to the graphics card in each kind of light (%d)" % looks)
	warmth.free()
