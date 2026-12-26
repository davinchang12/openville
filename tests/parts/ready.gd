extends RefCounted
## What is made ahead of its time (core/made_ready.gd): vehicles' shapes a piece at a time
## (core/recipe.gd), and what the graphics card needs to draw what is in the world
## (core/shader_warmth.gd).

const Plants := preload("res://core/plants.gd")
const Recipe := preload("res://core/recipe.gd")
const ShaderWarmth := preload("res://core/shader_warmth.gd")
const VehicleSecurity := preload("res://core/vehicle_security.gd")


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
	var loose := [null]
	plain.body.tear_off(["hood", 0], func(mesh: ArrayMesh) -> void: loose[0] = mesh)
	var blow := Time.get_ticks_usec() - clock
	var waited := 0
	while not plain.body._waiting.is_empty() and waited < 60:
		await t.frames(1)
		waited += 1
	t.check(loose[0] != null and waited >= 3 and waited < 60, "a crash is bent into the metal over the next pictures, and the panel comes off (%d of them)" % waited)
	t.check(Recipe.points_of(plain.body._whole) == was and plain.body._skin.multimesh.mesh != plain.body._whole, "and neither that nor a crash changes the shape the others share (at the moment of the crash it took %.2f ms)" % (blow / 1000.0))
	plain.free()
	painted.free()


func _in_the_world(t: Node) -> void:
	var main: Node = await t.world()
	var ready: Node = main.systems["made_ready"]
	var frames := 0
	while not (ready._models.is_empty() and ready._plants.is_empty()) and frames < 3000:
		await t.frames(1)
		frames += 1
	var missing: Array = ready._kinds().filter(func(id: String) -> bool: return not Content._recipes.has([Content.vehicles[id]["model"], "", Content._side()]))
	t.check(missing.is_empty() and ready._kinds().size() > 10, "a while into the game every kind of vehicle here is ready before it comes by (%d kinds, %d frames; not: %s)" % [ready._kinds().size(), frames, missing])
	var ungrown := Plants.kinds().filter(func(kind: Plants.Grower) -> bool: return not Plants._meshes.has(kind.id))
	t.check(ungrown.is_empty() and Plants.kinds().size() > 5, "and every kind of tree has grown before you come to where it stands (%d kinds, %d not)" % [Plants.kinds().size(), ungrown.size()])

	var warmth := ShaderWarmth.new()
	main.add_child(warmth)
	warmth.setup(main)
	var looks: int = warmth._todo.size()
	# (Whoever leaves the title early has at least what a street is drawn with, in every light.)
	var last_of_a_street := -1
	var ways := {}
	for k in looks:
		if is_same(warmth._todo[k][0], Materials.far_material()):
			ways[warmth._todo[k][-1]] = true
			last_of_a_street = k
	t.check(ways.size() == 4 and last_of_a_street < looks / 3, "the houses afar are among the first of it, by day, by lamps and in a searchlight (%d of %d)" % [last_of_a_street, looks])
	var shown := 0
	while warmth.next() and shown < 5000:
		shown += 1
	t.check(looks > 30 and shown == ceili(looks / float(ShaderWarmth.AT_A_TIME)), "everything the world is drawn with is shown to the graphics card in each kind of light (%d)" % looks)
	warmth.free()
	t.check(ShaderWarmth._later(main).has(VehicleSecurity._crumbs().surface_get_material(0)), "and the crumbs of the first car window that breaks")
