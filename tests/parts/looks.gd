extends RefCounted
## What the pictures are made of: one material for a street, land drawn by
## regions, a cut of its own for each service.

const Humanoid := preload("res://core/humanoid.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Touch := preload("res://core/touch_controls.gd")
const CityPlan := preload("res://core/city_plan.gd")
const Lanes := preload("res://core/lanes.gd")
const StreetMesh := preload("res://core/street_mesh.gd")

var _t: Node


func run(t: Node) -> void:
	_t = t
	_street_is_one_draw()
	_services()
	_buttons()
	var world: Node = await t.world()
	_land(world)
	_streets(world)
	_night(world)
	_sea(world)
	_parked(world)


## Plaster, metal, lacquer, a lamp and a window of any color: one surface, and each point
## still knows what it is made of.
func _street_is_one_draw() -> void:
	var batch := MeshBatcher.new()
	for kind: String in Materials.BUILT:
		batch.put(MeshBatcher.unit_arrays("box"), Transform3D.IDENTITY, Color.RED, kind)
	batch.put_signal(MeshBatcher.unit_arrays("box"), Transform3D.IDENTITY, Color.GREEN, 4)
	var node := batch.build("Street")
	var marks: PackedVector2Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var each := marks.size() / (Materials.BUILT.size() + 1)
	var told: Array = Materials.BUILT.values() + [Materials.SIGNAL]
	var right := true
	for k in marks.size():
		right = right and floorf(-999.5 - marks[k].x) == float(told[k / each])
	_t.check(node.mesh.get_surface_count() == 1 and right, "all that a street is built of is one draw, and every point knows what it is made of")
	node.free()


func _services() -> void:
	var cuts := {}
	for service: Array in [["officer", "navy", "navy"], ["medic", "wall_white", "blue"], ["firefighter", "mustard", "red"]]:
		var body: Node3D = Humanoid.new()
		body.configure(service[1], "navy", "skin", false)
		body.cap = service[2]
		_t.add_child(body)
		var paint: ShaderMaterial = body.find_children("*", "MeshInstance3D", true, false)[0].material_override
		cuts[service[0]] = (paint.get_shader_parameter(&"looks") as Vector4).x
		body.free()
	_t.check(cuts["officer"] != cuts["medic"] and cuts["medic"] != cuts["firefighter"] and cuts["officer"] != cuts["firefighter"], "an officer, a medic and a firefighter are dressed each in their own way (%s)" % cuts)


func _buttons() -> void:
	var faces := []
	for icon: String in ["jump", "sprint", "phone", "use"]:
		faces.append([Rect2(faces.size() * 80.0, 0, 64, 64), faces.is_empty(), icon == "use", icon])
	var mesh: ArrayMesh = Touch._faces_of(faces, 1.0)
	_t.check(mesh.get_surface_count() == 1 and mesh.get_aabb().size.x > 280.0, "all the buttons under your thumbs are one draw")


## Far land is there once: by its region, or by itself where a near tile took a neighbour's place.
func _land(world: Node) -> void:
	var land: Node3D = world.terrain
	var twice := 0
	var gone := 0
	var regions := 0
	for region: Vector2i in land._regions:
		var whole: bool = land._regions[region].visible
		regions += 1 if whole else 0
		for t: Vector2i in land._tiles_of(region):
			var ways := int(whole) + int(land._far_shown.has(t)) + int(land._near.has(t))
			twice += 1 if ways > 1 else 0
			gone += 1 if ways == 0 else 0
	_t.check(twice == 0 and gone == 0 and regions > 4, "every tile of the land is drawn, and once (%d twice, %d not at all)" % [twice, gone])
	_t.check(regions + land._far_shown.size() < land._far.size() / 4, "in a quarter of the draws or fewer (%d for %d tiles)" % [regions + land._far_shown.size(), land._far.size()])


## A city's streets are one mesh, seen from above, in which every street knows where it leads.
func _streets(world: Node) -> void:
	for id: String in ["bayport", "jakarta"]:
		var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/regions/%s/region.json" % id))["city"]
		var plan: CityPlan = CityPlan.of(cfg)
		var made := StreetMesh.of(plan, cfg)
		var arrays := made.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var codes: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var over := 0
		var ends := {}  # where a street begins -> the codes of what begins there
		for k in range(0, points.size(), 3):
			over += 1 if (points[k + 1] - points[k]).cross(points[k + 2] - points[k]).y > 0.001 else 0
			if codes[k].r8 == StreetMesh.STRIP and k % 6 == 0:
				ends[points[k].snappedf(0.1)] = codes[k].a8
		_t.check(made.mesh.get_surface_count() == 1 and over == 0 and points.size() / 3 < 6000,
				"%s: its streets are one draw of %d triangles, all of them face up (%d do not)" % [id, points.size() / 3, over])
		_t.check(ends.size() >= plan.streets().size(), "%s: every street is there (%d of %d)" % [id, ends.size(), plan.streets().size()])
		made.free()
		if id != "jakarta":
			continue
		# South down the city's west side: at the first corner on or to the left, never right.
		var from := plan.node(Vector2i.ZERO) + Vector2(0, plan.mouth(Vector2i.ZERO, Vector2i(0, 1)))
		var at := Vector3(from.x + plan.width(Vector2i.ZERO, true) * 0.5, 0, from.y).snappedf(0.1)
		_t.check(int(ends.get(at, 0)) >> 4 == StreetMesh.STOPS | StreetMesh.ONWARD | StreetMesh.LEFT, "an arrow points only where a street goes (%s)" % ends.get(at))


## Cars stand in the bays of a wide street: vehicles near you, stand-ins further off, in nobody's
## way, and what you drive off in is yours.
func _parked(world: Node) -> void:
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/regions/bayport/region.json"))["city"]
	var plan: CityPlan = CityPlan.of(cfg)
	var lanes: RefCounted = Lanes.on_wheels(cfg, null, 1.0)
	var bays := StreetMesh.bays(plan, cfg, 1.0)
	var in_the_way := 0
	var wrong_way := 0
	for bay in bays:
		var lane: int = lanes.nearest_lane(bay.origin)
		var along: float = lanes.along(lane, bay.origin)
		# (Half a bus, half a car, and room between them.)
		in_the_way += 1 if lanes.point_at(lane, along).distance_to(bay.origin) < 1.25 + 1.0 + 0.5 else 0
		wrong_way += 1 if (lanes.point_at(lane, along + 1.0) - lanes.point_at(lane, along - 1.0)).dot(-bay.basis.z) < 0.0 else 0
	_t.check(bays.size() > 300 and in_the_way == 0 and wrong_way == 0, "there are bays along the wide streets, none where a bus drives (%d, %d in the way, %d face the wrong way)" % [bays.size(), in_the_way, wrong_way])
	# (The city of the tests has no street that wide: three cars are parked in it.)
	var parked: Node3D = world.systems["parked"]
	parked._laid = true
	parked.forget_bays()
	for k in 3:
		parked.add_bay(Transform3D(Basis(), Vector3(56.95, 0, 18.0 + k * 6.0)), "base.hatchback", "red", "bay:test%d" % k)
	var high := Materials.high_quality
	Materials.high_quality = true  # (where they throw shadows)
	var many := func() -> int:
		return parked._drawn.values().reduce(func(sum: int, one: MultiMeshInstance3D) -> int: return sum + one.multimesh.visible_instance_count, 0)
	while not parked.make_next():
		pass
	_t.check(parked._drawn.size() == 1 and many.call() == 0, "what parked cars look like from afar is made before there are any to be seen (%d, %d to be seen)" % [parked._drawn.size(), many.call()])
	parked.settle(Vector3(56.95, 2.0, 104.0))
	_t.check(parked._real.is_empty() and many.call() == 3 and parked._drawn.size() == 1, "from afar parked cars are one draw (%d in %d)" % [many.call(), parked._drawn.size()])
	var shades: Array = parked._shades.values().map(func(one: MultiMeshInstance3D) -> int: return one.multimesh.visible_instance_count if one.visible else 0)
	_t.check(parked._shades.keys() == ["base.hatchback"] and shades == [3], "and all of a kind throw their shadows in one, also those made before they were to be seen (%s: %s)" % [parked._shades.keys(), shades])
	Materials.high_quality = high
	parked.settle(Vector3(56.95, 2.0, 24.0))
	var cars: Array = parked._real.values()
	_t.check(cars.size() == 3 and many.call() == 0 and cars.all(func(car: Node3D) -> bool: return car.parked_by_owner()), "and near you vehicles, somebody else's (%d, %d still drawn)" % [cars.size(), many.call()])
	if cars.is_empty():
		return
	var car: Node3D = cars[0]
	car.driver = world.player
	parked._given_way()
	car.driver = null
	_t.check(String(car.key).begins_with("taken:") and car.get_parent() == world.dynamic_root and parked._real.size() == 2, "the one you drive off in is kept like any you took (%s)" % car.key)
	car.free()
	for other: Node3D in parked._real.values():
		other.free()
	parked._given_way()  # (it finds them gone)
	parked.forget_bays()
	parked.settle(Vector3.ZERO)


## The sea has a net fine enough for its swell only where there is one to be seen.
func _sea(world: Node) -> void:
	var sea: Node3D = world.water
	var shore := Vector3(world.world_gen.city_rect.end.x, 0.0, 60.0)
	while world.water.over_ground(shore.x, shore.z) < 3.0:
		shore.x += 5.0
	var nets := [sea._swells, sea._flat].map(func(net: ArrayMesh) -> int: return net.surface_get_array_index_len(0) / 3)
	_t.check(sea._is_open(shore) and sea._is_open(shore + Vector3(-60, 0, 0)) and not sea._is_open(Vector3(-1200, 0, 400)) and nets[1] < 200,
			"by the shore the sea is a net that swells, up in the mountains a flat sheet (%d and %d triangles)" % nets)


## How much of the light along the middle of a street comes and goes, one street with another.
func _pools(world: Node, map: Image) -> float:
	var all := 0.0
	var many := 0
	var plan: CityPlan = world._plan()
	for one: Array in plan.streets():
		var a := plan.node(one[0])
		var b := plan.node(one[0] + (Vector2i(0, 1) if one[1] else Vector2i(1, 0)))
		var least := INF
		var most := 0.0
		for k in range(4, 17):
			var texel := Vector2i(((a.lerp(b, k / 20.0) - Materials._city.position) / Materials.LIT_TEXEL).floor())
			var here := map.get_pixelv(texel).get_luminance()
			least = minf(least, here)
			most = maxf(most, here)
		if most > 0.05:
			all += 1.0 - least / most
			many += 1
	return all / maxi(many, 1)


## The light on whoever stands here at night.
func _lit_at(at: Vector2) -> Color:
	var on: Rect2 = Materials._lit_where
	# (Without a screen a texture keeps the picture it was made with: the city's, before any lamp.)
	var map: Image = Materials._lit_map if Materials._lit_by == Materials._textures["lamps"] else Materials._lit_by.get_image()
	return map.get_pixelv(Vector2i(((at - on.position) / Materials.LIT_TEXEL).floor())) if on.has_point(at) else Color.BLACK


## At night the ground under a lamp is lit, warm, and dark away from all of them.
func _night(world: Node) -> void:
	world.day_night.set_time(23.0)
	var map: Image = Materials._lit_map
	var under := Materials._lamp_spots[0]
	var texel := Vector2i(((under - Materials._city.position) / Materials.LIT_TEXEL).floor())
	var light := map.get_pixelv(texel)
	_t.check(light.r > 0.5 and light.r > light.b, "at night a street lamp lights the ground under it, warm (%s)" % light)
	var dark := 0
	for k in 400:
		dark += 1 if map.get_pixel((k * 97) % map.get_width(), (k * 61) % map.get_height()).get_luminance() < 0.02 else 0
	_t.check(dark > 20, "and not the whole city (%d of 400 places are dark)" % dark)
	_t.check(_pools(world, map) > 0.35, "a street has pools of light with dark between them (%.2f of it comes and goes)" % _pools(world, map))
	_t.check(Materials.shines.size() > 200, "and signs and windows that a wet one mirrors (%d)" % Materials.shines.size())
	# Out in a yard with lamps of its own, whoever stands under one is lit by it.
	var before: Camera3D = _t.get_viewport().get_camera_3d()
	var yard: Array = Materials._yards[0]
	var lamp: Vector2 = yard[0][0][0]
	var eye := Camera3D.new()
	_t.add_child(eye)
	eye.global_position = Vector3(lamp.x, 30.0, lamp.y)
	eye.make_current()
	Materials._light_yard()
	var there := _lit_at(lamp)
	_t.check(there.get_luminance() > 0.4, "in a yard out of town at night people are lit by its lamps (%s)" % there)
	# (Another yard is built meanwhile, as they are along the way.)
	Materials.built_lit_by([[Vector2(90000, 90000), Color.WHITE, 8.0]], 0.0)
	eye.global_position = Vector3(under.x, 5.0, under.y)
	Materials._light_yard()
	there = _lit_at(under)
	_t.check(there.get_luminance() > 0.4, "and back in town by the street lamps (%s)" % there)
	Materials._yards.pop_back()
	eye.free()
	if before:
		before.make_current()
	Materials._light_yard()
