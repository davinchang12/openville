extends RefCounted
## What the pictures are made of: one material for a street, land drawn by
## regions, a cut of its own for each service.

const Humanoid := preload("res://core/humanoid.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Touch := preload("res://core/touch_controls.gd")

var _t: Node


func run(t: Node) -> void:
	_t = t
	_street_is_one_draw()
	_services()
	_buttons()
	var world: Node = await t.world()
	_land(world)
	_night(world)
	_sea(world)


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


## The sea has a net fine enough for its swell only where there is one to be seen.
func _sea(world: Node) -> void:
	var sea: Node3D = world.water
	var shore := Vector3(world.world_gen.city_rect.end.x, 0.0, 60.0)
	while world.water.over_ground(shore.x, shore.z) < 3.0:
		shore.x += 5.0
	var nets := [sea._swells, sea._flat].map(func(net: ArrayMesh) -> int: return net.surface_get_array_index_len(0) / 3)
	_t.check(sea._is_open(shore) and sea._is_open(shore + Vector3(-60, 0, 0)) and not sea._is_open(Vector3(-1200, 0, 400)) and nets[1] < 200,
			"by the shore the sea is a net that swells, up in the mountains a flat sheet (%d and %d triangles)" % nets)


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
