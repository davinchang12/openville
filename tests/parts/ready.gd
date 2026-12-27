extends RefCounted
## What is made ahead of its time (core/made_ready.gd): vehicles' shapes a piece at a time
## (core/recipe.gd), and what the graphics card needs to draw what is in the world
## (core/shader_warmth.gd).

const CarPaint := preload("res://core/car_paint.gd")
const Plants := preload("res://core/plants.gd")
const KeptShapes := preload("res://core/kept_shapes.gd")
const Recipe := preload("res://core/recipe.gd")
const WorkedOut := preload("res://core/worked_out.gd")
const WorldGen := preload("res://core/world_gen.gd")
const CityPlan := preload("res://core/city_plan.gd")
const FarLand := preload("res://core/far_land.gd")
const Tile := preload("res://core/terrain_tile.gd")
const MapSheet := preload("res://core/map_sheet.gd")
const Model := preload("res://core/model.gd")
const ShaderWarmth := preload("res://core/shader_warmth.gd")
const VehicleSecurity := preload("res://core/vehicle_security.gd")


func run(t: Node) -> void:
	_in_pieces(t)
	_kept(t)
	_the_world_kept(t)
	_painted(t)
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


## What was worked out before and is read from a file is what it would have been.
func _kept(t: Node) -> void:
	const FILE := "user://shapes_test.bin"
	var models: Array = ["base.sedan", "base.scooter", "base.bus", "base.trawler"].map(func(id: String) -> Dictionary: return Content.vehicles[id]["model"]) + [Content.items["base.bench"]["model"]]
	var worked_out: Array = models.map(func(model: Dictionary) -> Recipe:
		var recipe := Recipe.new(model)
		recipe.advance()
		return recipe)
	var shapes := {}
	for i in models.size():
		shapes[KeptShapes.number_of(models[i], 1.0)] = worked_out[i].to_keep()
	KeptShapes.write(FILE, shapes)
	KeptShapes.open(FILE)
	for i in models.size():
		var kept := KeptShapes.of(models[i], 1.0)
		var recipe := Recipe.new(models[i], 1.0, kept)
		var longest := 0
		var done := false
		while not done:
			var clock := Time.get_ticks_usec()
			done = recipe.advance(1)
			longest = maxi(longest, Time.get_ticks_usec() - clock)
		var off := _difference(worked_out[i].out, recipe.out)
		var shadow := _shadow_of(worked_out[i].out)
		t.check(_shadow_of(recipe.out) == shadow and (shadow[0] > 0) == (Content.bodywork(models[i]) != ""), "and throws the same shadow where there are any (%s, worked out %s)" % [_shadow_of(recipe.out), shadow])
		t.check(not kept.is_empty() and off == "", "a model that was worked out before is the same read from the file (%d bytes, the longest piece %.1f ms) %s" % [kept.size(), longest / 1000.0, off])
	t.check(KeptShapes.of(Content.vehicles["base.van"]["model"], 1.0).is_empty() and KeptShapes.of(models[0], -1.0).is_empty(), "and nobody is given the shape of another model, or of one with its driver on the other side")
	KeptShapes.open(KeptShapes.FILE)
	DirAccess.remove_absolute(FILE)


## The land that was worked out before and is read from a file is the land it was: its roads, how high it
## is anywhere, and what is seen of it from afar.
func _the_world_kept(t: Node) -> void:
	const FILE := "user://world_test.bin"
	t.small_bayport(false)
	var region: Dictionary = Content.regions["bayport"]
	var plan: RefCounted = CityPlan.of(region["city"])
	var world := func() -> Array:
		var clock := Time.get_ticks_usec()
		var gen := WorldGen.new(region["world"], plan.bounds(), plan.gates, plan)
		var first := Vector2i(((gen.origin - Vector2.ONE * gen.size * 0.5) / 256.0).floor())
		var land := FarLand.new(gen, first, 24, 256.0, 16, [1, 2, 4], 12.0)
		return [gen, first, land, MapSheet.land_kept(gen, 48), (Time.get_ticks_usec() - clock) / 1000.0]
	KeptShapes.open("user://no_such_file.bin")
	WorkedOut.made.clear()
	WorkedOut.is_exported = true
	var before: Array = world.call()
	WorkedOut.is_exported = false
	KeptShapes.write(FILE, WorkedOut.made)
	KeptShapes.open(FILE)
	WorkedOut.missed.clear()
	var after: Array = world.call()
	t.check(WorkedOut.missed.is_empty() and WorkedOut.made.size() == WorkedOut.ALL.size(), "all that is worked out of the land is found in the file again (%d bytes; %.0f ms instead of %.0f; missing %s)" % [FileAccess.get_file_as_bytes(FILE).size(), after[4], before[4], WorkedOut.missed])
	var roads: Dictionary = WorkedOut.variables_of(before[0].roads)
	var rails: Dictionary = WorkedOut.variables_of(before[0].rails)
	t.check(roads == WorkedOut.variables_of(after[0].roads) and rails == WorkedOut.variables_of(after[0].rails) and roads["edges"].size() > 2 and rails["points"].size() > 50, "its roads and its railway are the same")
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var off := 0
	for i in 400:
		var at: Vector2 = before[0].center + Vector2(dice.randf_range(-2500.0, 2500.0), dice.randf_range(-2500.0, 2500.0))
		off += int(before[0].height(at.x, at.y) != after[0].height(at.x, at.y))
	t.check(off == 0, "and it is as high everywhere (%d places are not)" % off)
	t.check(before[3].get_data() == after[3].get_data() and before[3].get_meta("depths").get_data() == after[3].get_meta("depths").get_data(), "and so is its picture on the map")
	# (Heights are kept in two bytes each, which over 512 m go by steps of half a metre.)
	var worst := [0.0, 0.0, 0.0]
	var others := 0
	var seen := 0
	for k in 24 * 24:
		var key: Vector2i = before[1] + Vector2i(k / 24, k % 24)
		var here: RefCounted = after[2].tile(key)
		if k % 7 != 0 and here == null:
			continue
		var whole := Tile.new(before[0], key, 256.0, 16, [1, 2, 4], 12.0, false)
		whole.advance()
		if whole.indices[0].is_empty() or here == null:
			others += int(not whole.indices[0].is_empty() or here != null)
			continue
		seen += 1
		others += int(whole.indices != here.indices)
		for i in whole.verts.size():
			worst[0] = maxf(worst[0], whole.verts[i].distance_to(here.verts[i]))
			worst[1] = maxf(worst[1], whole.normals[i].distance_to(here.normals[i]))
			var one: Color = whole.colors[i]
			var other: Color = here.colors[i]
			worst[2] = maxf(worst[2], maxf(maxf(absf(one.r - other.r), absf(one.g - other.g)), maxf(absf(one.b - other.b), absf(one.a - other.a))))
	t.check(others == 0 and seen > 100 and worst[0] < 0.3 and worst[1] < 0.03 and worst[2] < 0.01, "from afar it is what it was (%d tiles, %d of them others; at worst %.2f m, normals %.3f, colors %.3f off)" % [seen, others, worst[0], worst[1], worst[2]])
	# (Whoever changes any of it, and has the old file yet, is not given the old land.)
	for what: String in ["hills", "towns", "railway", "gates", "streets"]:
		var settings: Dictionary = region["world"].duplicate(true)
		var city: Dictionary = region["city"].duplicate(true)
		match what:
			"hills": settings["mountain_height"] = float(settings.get("mountain_height", 260.0)) + 5.0
			"towns": settings["settlements"]["changed"] = 1
			"railway": settings["railway"]["changed"] = 1
			"streets": city["sidewalk_width"] = float(city.get("sidewalk_width", 3.0)) + 0.5
		var other: RefCounted = CityPlan.of(city)
		WorkedOut.missed.clear()
		var gen := WorldGen.new(settings, other.bounds(), other.gates.slice(1) if what == "gates" else other.gates, other)
		t.check(gen.about != before[0].about and WorkedOut.missed.has(&"roads") and WorkedOut.missed.has(&"rails"), "with other %s nothing of the old land is taken (%s worked out anew)" % [what, WorkedOut.missed])
	KeptShapes.open(KeptShapes.FILE)
	DirAccess.remove_absolute(FILE)
	t.small_bayport()


## What throws the shadow of a model on the high tier: [how many points it has, up to how far off it is
## there, the box round it, and how many of its other meshes throw one of their own].
func _shadow_of(recipe: Dictionary) -> Array:
	var high := Materials.high_quality
	Materials.high_quality = true
	var model := Model.new()
	model.setup(recipe)
	Materials.high_quality = high
	var out := [0, 0.0, AABB(), 0]
	for one: GeometryInstance3D in model.get_children():
		if one.name == "Shade":
			out[0] = Recipe.points_of(one.mesh)[Mesh.ARRAY_VERTEX].size()
			out[1] = one.visibility_range_end
			out[2] = one.custom_aabb
		elif one.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			out[3] += 1
	model.free()
	return out


## In what two recipes differ, in words. "": in nothing.
func _difference(one: Dictionary, other: Dictionary) -> String:
	for what: String in ["bounds", "panels", "seats"]:
		if one[what] != other[what]:
			return what
	if one["roles"].keys() != other["roles"].keys():
		return "roles"
	var meshes: Array = one["roles"].values().map(func(mesh: Mesh) -> Array: return [mesh]) + one["drawn"].map(func(drawn: Dictionary) -> Array: return [drawn["mesh"]]) + one["wheels"].map(func(kind: Dictionary) -> Array: return [kind["mesh"]])
	var others: Array = other["roles"].values() + other["drawn"].map(func(drawn: Dictionary) -> Mesh: return drawn["mesh"]) + other["wheels"].map(func(kind: Dictionary) -> Mesh: return kind["mesh"])
	if meshes.size() != others.size():
		return "how many meshes"
	for i in one["drawn"].size():
		for what: String in ["material", "from", "to", "what"]:
			if one["drawn"][i][what] != other["drawn"][i][what]:
				return "%s of what is drawn" % what
		if one["drawn"][i].get("bodywork", PackedInt32Array()) != other["drawn"][i].get("bodywork", PackedInt32Array()):
			return "bodywork"
	for i in one["wheels"].size():
		for what: String in ["material", "centers", "radius", "box", "to"]:
			if one["wheels"][i][what] != other["wheels"][i][what]:
				return "%s of the wheels" % what
	for i in meshes.size():
		var mine: Array = Recipe.points_of(meshes[i][0])
		var its: Array = Recipe.points_of(others[i])
		for what: int in [Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
			if mine[what] != its[what]:
				return "array %d of mesh %d" % [what, i]
		if Recipe.further_of(meshes[i][0]) != Recipe.further_of(others[i]):
			return "what is drawn further off"
		for k in mine[Mesh.ARRAY_VERTEX].size():
			if mine[Mesh.ARRAY_VERTEX][k].distance_to(its[Mesh.ARRAY_VERTEX][k]) > 0.00005 or mine[Mesh.ARRAY_NORMAL][k].angle_to(its[Mesh.ARRAY_NORMAL][k]) > 0.005:
				return "point %d of mesh %d" % [k, i]
	return ""


## Another paint is on all of the bodywork and on nothing else.
func _painted(t: Node) -> void:
	for id: String in ["base.sedan", "base.motorbike", "base.van"]:
		var model: Dictionary = Content.vehicles[id]["model"]
		var plain := Content.recipe(model)
		var yellow := Content.recipe(model, "yellow")
		var own := Content.color(Content.bodywork(model))
		var finish := CarPaint.uv("carpaint", "")
		var painted := 0
		var wrong := 0
		for i in plain["drawn"].size():
			var was: Array = Recipe.points_of(plain["drawn"][i]["mesh"])
			var now: Array = Recipe.points_of(yellow["drawn"][i]["mesh"])
			if was[Mesh.ARRAY_COLOR] == null or was[Mesh.ARRAY_COLOR].is_empty():
				continue
			for k in was[Mesh.ARRAY_COLOR].size():
				var bodywork: bool = was[Mesh.ARRAY_COLOR][k].is_equal_approx(own) and is_equal_approx(was[Mesh.ARRAY_TEX_UV][k].x, finish.x)
				painted += 1 if bodywork else 0
				wrong += 0 if now[Mesh.ARRAY_COLOR][k].is_equal_approx(Content.color("yellow") if bodywork else was[Mesh.ARRAY_COLOR][k]) else 1
		t.check(painted > 100 and wrong == 0, "%s in another paint: all of its bodywork and nothing else (%d points, %d wrong)" % [id, painted, wrong])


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
	var missing: Array = ready.kinds(main.region).filter(func(id: String) -> bool: return not Content._recipes.has([Content.vehicles[id]["model"], "", Content._side()]))
	t.check(missing.is_empty() and ready.kinds(main.region).size() > 10, "a while into the game every kind of vehicle here is ready before it comes by (%d kinds, %d frames; not: %s)" % [ready.kinds(main.region).size(), frames, missing])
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
