extends RefCounted
## Light, sky, water and surfaces: core/day_night.gd, sky.gd, materials.gd, water.gd.

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Leaves := preload("res://core/leaves.gd")
const LIT_BY := ["lamp_light", "lamps_here", "shade_near", "shade_far"]


func run(t: Node) -> void:
	_kinds(t)
	_glow(t)
	_reads(t)
	var main: Node = await t.world()
	var clock: Node = main.day_night
	clock.paused = true
	main.weather.at_once("clear")
	await _sun(t, main)
	await _sky_light(t, main)
	await _weather(t, main)
	_sea(t, main)


## One material for each kind, whatever color the mesh has, and it is the same one each time.
func _kinds(t: Node) -> void:
	var made := {}
	for kind in Materials.KINDS:
		made[Materials.kind_material(kind)] = true
		t.check(Materials.kind_material(kind) == Materials.kind_material(kind), "%s: one material for all its colors" % kind)
	var built := Materials.KINDS.filter(func(kind: String) -> bool: return Materials.BUILT.has(kind)).size()
	t.check(made.size() == Materials.KINDS.size() - built + 1 and made.has(Materials.built_material()),
			"and each kind has its own, but for what a street is built of: that is all one (%d)" % made.size())
	var red := Materials.get_material(Color.RED, "paint")
	t.check(red == Materials.get_material(Color.RED, "paint") and red != Materials.get_material(Color.BLUE, "paint"), "a color of its own is shared by all who ask for it")
	t.check(Materials.color_of(red) == Color.RED, "and knows what color it is")
	var from := Time.get_ticks_usec()
	for texture in ["grain", "fine", "relief", "asphalt", "waves", "clouds"]:
		Materials._textures.erase(texture)
	Materials._grain()
	Materials._relief()
	Materials._asphalt()
	Materials.waves()
	Materials.clouds()
	var leaves_from := Time.get_ticks_usec()
	Leaves._sheet = null
	Leaves._ground = null
	Leaves.sheet()
	var ground_from := Time.get_ticks_usec()
	Leaves.ground()
	print("TEXTURES made in %.0f ms, of leaves in %.0f ms, of the ground in %.0f ms" % [(leaves_from - from) / 1000.0, (ground_from - leaves_from) / 1000.0, (Time.get_ticks_usec() - ground_from) / 1000.0])


## Neon of any color, a lamp brighter than a sign and a dark window, all in one mesh.
func _glow(t: Node) -> void:
	var asked: Array[Color] = [Color("ff4fa8"), Color("2fe6d6"), Color("fff3c4") * 1.25, Color("0a0a12"), Color.BLACK]
	for kind: String in Materials.GLOWING:
		var batch := MeshBatcher.new()
		for color in asked:
			batch.put(MeshBatcher.unit_arrays("box"), Transform3D.IDENTITY, Color.WHITE, kind, MeshBatcher.MAIN, color)
		var node := batch.build("Glow")
		var codes: PackedFloat32Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
		var each := codes.size() / asked.size()
		var wrong := 0
		for i in asked.size():
			# (as glow_of() of core/screen_color.gdshaderinc reads it)
			var code := int(codes[i * each])
			for k in 3:
				if absf(((code >> (k * 8)) & 255) / 127.5 - asked[i][k]) > 0.01:
					wrong += 1
		t.check(node.mesh.get_surface_count() == 1 and wrong == 0, "%s: every part of a mesh shines in its own color (%d wrong)" % [kind, wrong])
		node.free()


## Texture reads a pixel on phones: what a surface may cost (triplanar mapping took three
## for each map, six with relief). At night one of them is the street lamps' light, one
## of the sea's is for each point of its net, and only you are ever DRESSED piece by piece. The road has three,
## and while it is wet the hollows water stands in; what it mirrors of the lamps takes two more where that
## is, and nothing elsewhere. Of the four of
## what has leaves a pixel takes one, if it is of a spray, or two, and the lamps' light. Of the four of a car a pixel takes three: on its plate the signs, elsewhere what a lamp shines with.
## The shade by day is read once, from one of its two maps, and not where the lamps are but for a minute as the sun
## goes down and one as it comes up: of those three (LIT_BY) a pixel takes one. Terrain and a track, which know no lamps, have it on top, and
## so has the sea, but for each point of its net alone.
## Of the two of a person one is the relief of skin, hair and cloth, the other the lamps' light at night or the shade by day.
## Of the three of the night's lights a pixel takes two in an image on a wet street, one in what a wheel throws up, and none in a halo or a pool.
func _reads(t: Node) -> void:
	for budget in [["built", 3], ["surface", 3, "LEAVES"], ["surface", 4], ["road", 4], ["terrain", 3], ["track", 3], ["night_lights", 3], ["window", 0], ["car_paint", 4], ["person", 2], ["water", 6], ["sky", 3]]:
		var code := ""
		for line: String in (load("res://core/%s.gdshader" % budget[0]).code as String).split("\n"):
			code += ((load(line.get_slice("\"", 1)) as ShaderInclude).code if line.begins_with("#include") else line) + "\n"
		var reads := 0
		var lit_by := 0
		var without: Array = ["HIGH", "DRESSED"] + budget.slice(2)
		var within: Array[bool] = []  # (of each #if one is in, whether this is what it takes)
		for line in code.split("\n"):
			if line.begins_with("#if"):
				within.append(not line.contains("CURRENT_RENDERER != RENDERER_COMPATIBILITY") and (line.get_slice(" ", 1) in without) == line.begins_with("#ifndef"))
			elif line.begins_with("#else"):
				within[-1] = not within[-1]
			elif line.begins_with("#endif"):
				within.pop_back()
			elif not false in within:
				reads += line.count("texture(") + line.count("textureLod(")
				lit_by += int(LIT_BY.any(func(map: String) -> bool: return line.contains("(" + map + ",")))
		reads -= maxi(lit_by - 1, 0)
		t.check(reads <= budget[1], "%s reads %d textures a pixel at most on phones" % [budget[0], reads])


## The sun and the moon share one light: it may not jump across the sky while it is on.
func _sun(t: Node, main: Node) -> void:
	var clock: Node = main.day_night
	var turned := 0.0
	var was := Vector3.ZERO
	var was_bright := false
	for step in 24 * 60 + 1:
		clock.set_time(step / 60.0)
		var way: Vector3 = clock.sun.global_basis.z
		var bright: bool = clock.sun.light_energy > 0.03
		if bright and was_bright:
			turned = maxf(turned, rad_to_deg(way.angle_to(was)))
		was = way
		was_bright = bright
	t.check(turned < 1.0, "the light never jumps: %.2f degrees a minute at most, all day and night" % turned)
	clock.set_time(7.5)
	t.check(clock.sun.global_basis.z.x > 0.5, "the sun rises in the east, over the sea")
	clock.set_time(17.5)
	t.check(clock.sun.global_basis.z.x < -0.5 and clock.sun.light_color.b < clock.sun.light_color.r * 0.75, "and goes down warm in the west")
	clock.set_time(18.0)
	var sunset: Color = main.day_night.sky.horizon
	t.check(sunset.r > sunset.b * 1.15, "the horizon is pink and orange at sunset (%s)" % sunset.to_html(false))
	clock.set_time(12.0)
	# What a white wall gets in full shade against what it gets in the sun.
	var env: Environment = main.day_night.environment
	var shade: float = env.ambient_light_color.srgb_to_linear().get_luminance() * env.ambient_light_energy
	var share: float = shade / (shade + clock.sun.light_energy)
	t.check(share > 0.17 and share < 0.45, "shadows at noon are open, not black (%.0f %% of the light)" % (share * 100.0))
	await t.frames(1)


## The engine blurs the sky anew for every change of its light: that has to stay rare.
func _sky_light(t: Node, main: Node) -> void:
	var clock: Node = main.day_night
	var sky: Node = clock.sky
	clock.set_time(13.0)
	await t.frames(3)
	var before: int = sky.light_made
	var second: float = 24.0 / (clock.day_length_minutes * 60.0)  # (in hours of the game)
	for frame in 60 * 60:
		clock.set_time(13.0 + frame / 60.0 * second)
		sky.show_now()
	var by_day: int = sky.light_made - before
	t.check(by_day >= 1 and by_day <= 12, "the sky's light is made %d times in a minute at midday, not 3600" % by_day)
	clock.set_time(17.6)
	sky.show_now()
	before = sky.light_made
	for frame in 60 * 60:
		clock.set_time(17.6 + frame / 60.0 * second)
		sky.show_now()
	var at_sunset: int = sky.light_made - before
	t.check(at_sunset > by_day and at_sunset <= 90, "and %d times in a minute of sunset" % at_sunset)


func _weather(t: Node, main: Node) -> void:
	var clock: Node = main.day_night
	var weather: Node = main.weather
	clock.set_time(12.0)
	await _drawn(t, 3)
	var sun: float = clock.sun.light_energy
	var blue: float = clock.sky.zenith.s
	var clear_air: float = clock.environment.fog_density
	weather.forced = "storm"
	weather._cloud = 1.0
	weather._rain = 1.0
	weather._fog = 0.5
	await _drawn(t, 3)
	while weather._flash > 0.0:  # (but for a moment, by lightning)
		await _drawn(t, 1)
	await _drawn(t, 1)
	t.check(clock.sun.light_energy < sun * 0.5 and clock.sky.cover > 0.9 and clock.sky.zenith.s < blue * 0.5, "a storm hides the sun behind grey cloud")
	t.check(clock.environment.fog_density > clear_air * 2.0, "and you see less far")
	var grey: Color = clock.sky.zenith
	await _drawn(t, 30)
	t.check(clock.sky.zenith.is_equal_approx(grey), "the clouds darken the sky once, not again every frame")
	weather.forced = "clear"
	weather._cloud = 0.0
	weather._rain = 0.0
	weather._fog = 0.0


## The sky follows the picture's frames, and several steps of physics may pass in one.
func _drawn(t: Node, count: int) -> void:
	for i in count:
		await t.get_tree().process_frame


## The sea knows how deep it is: nothing on land, more further out.
func _sea(t: Node, main: Node) -> void:
	var gen: RefCounted = main.world_gen
	var map: Image = preload("res://core/map_sheet.gd").land_picture(gen, 48)
	var depths: Image = map.get_meta("depths")
	var area: Rect2 = gen.map_rect()
	var wrong := 0
	for i in 48 * 48:
		var spot := area.position + (Vector2(i % 48, i / 48) + Vector2.ONE * 0.5) * area.size / 48.0
		var deep: float = clampf((gen.sea_level - gen.height(spot.x, spot.y)) / gen.DEPTH_RANGE, 0.0, 1.0)
		if absf(depths.get_pixel(i % 48, i / 48).r - sqrt(deep)) > 0.01:
			wrong += 1
	t.check(wrong == 0, "the map of the water's depth is right everywhere (%d wrong)" % wrong)
	t.check(is_equal_approx(main.water.global_position.y, main.water.level), "and the surface is where floating things look for it")
