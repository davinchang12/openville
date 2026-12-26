extends Node
## Autoload "Materials": what surfaces look like, adapted to the quality tier.
##
## A "kind" says what a surface is made of (painted plaster, glass, asphalt...). Content only
## picks colors and kinds; this script decides how they render. That keeps contributed items
## consistent with the semi-realistic look and lets low-end devices use cheaper materials.
##
## There are two ways to ask, and they look the same:
##   get_material(color, kind)   one color, for a thing with a mesh of its own
##   kind_material(kind)         the color of each vertex, for many colors in one draw

const StreetSheet := preload("res://core/street_sheet.gd")
const Leaves := preload("res://core/leaves.gd")
const Lanes := preload("res://core/lanes.gd")

const KINDS := ["paint", "lacquer", "concrete", "asphalt", "glass", "window", "light", "metal", "plastic", "wood", "foliage", "cloth", "skin", "rubber", "dark", "sign", "carpaint"]

## Kind used when a part doesn't name one, guessed from its palette color name.
const COLOR_KIND := {
	"glass": "glass", "metal": "metal", "chrome": "metal", "silver": "metal", "rubber": "rubber",
	"asphalt": "asphalt", "leaf": "foliage", "grass": "foliage", "trunk": "wood", "wood": "wood",
	"skin": "skin", "sidewalk": "concrete", "concrete": "concrete", "dark": "dark",
	"headlight": "light", "cardboard": "paint", "tape": "plastic",
}

## Matt kinds with a grain (surface.gdshader) and what sets each apart; the shader says
## what the values mean.
const SURFACES := {
	"paint": {"fine_scale": 1.0, "fine_amount": 0.12, "wide_amount": 0.2, "dirt": 0.8, "rough": 0.88},
	"concrete": {"fine_scale": 1.2, "fine_amount": 0.24, "wide_amount": 0.3, "dirt": 0.6, "slab": 1.5, "rough": 0.92},
	"sign": {"fine_scale": 0.5, "fine_amount": 0.05, "wide_amount": 0.1, "rough": 0.6},
	"wood": {"fine_scale": 0.9, "fine_amount": 0.4, "wide_amount": 0.45, "rough": 0.8},
	"foliage": {"fine_scale": 0.8, "fine_amount": 1.1, "wide_amount": 0.5, "rough": 0.8, "see_through": 0.5},
}
## Plain kinds, which need no texture: [metallic, roughness, specular].
const PLAIN := {
	"lacquer": [0.2, 0.24, 0.65], "metal": [0.7, 0.36, 0.5], "plastic": [0.0, 0.42, 0.5],
	"cloth": [0.0, 1.0, 0.15], "skin": [0.0, 0.55, 0.35], "rubber": [0.0, 0.85, 0.3],
	"dark": [0.0, 0.8, 0.4], "light": [0.0, 0.5, 0.5], "glass": [0.4, 0.06, 0.9],
}

## Kinds that shine at night, each part of a mesh with a color of its own (see kind_material).
const GLOWING := ["window", "light"]
## What stands in a street is one material and one draw whatever it is made of: these, as
## core/built.gdshader counts them, SIGNAL for the lamps of traffic lights and FLIES for cloth
## in the wind. Tree trunks and awnings give way to it too, and the shutters of the shops are
## only there in a great storm. (Which of them a point is, is in its UV: see core/mesh_batcher.gd.)
const BUILT := {"paint": 0, "plastic": 1, "lacquer": 2, "light": 3, "window": 4, "trunk": 8, "canvas": 9, "shutter": 10, "parasol": 11}
const SIGNAL := 5
const FLIES := 7

const TEXTURE_SIZE := 256
## m of ground a street lamp lights, and with what.
const LAMP_REACH := 9.5
const LAMP_LIGHT := Color(1.0, 0.66, 0.36)
## A lamp as one sees it, how strong it is beside a sign, and how big (half, m).
const LAMP_SHINES := Color(1.0, 0.78, 0.5)
const LAMP_STRONG := 2.0
const LAMP_SIZE := Vector2(0.21, 0.05)
## The map of what is lit at night: m to a texel.
const LIT_TEXEL := 2.0
## Yards out of town have lamps of their own. People and vehicles are lit by them, not by the
## city's, while the camera is no further than this from such a yard (m); it is looked up every
## so often (s). So far round it the city's lamps are on the yard's map too (m).
const YARD_NEAR := 60.0
const YARD_EVERY := 0.5
const YARD_AROUND := 200.0

## High: Forward+/Mobile renderer with normal maps and reflections.
## Low: Compatibility renderer (phones, browser), no normal maps.
var high_quality := true
## 0 = full day, 1 = full night. Drives window and lamp glow.
var night := 0.0
## Rain on the roads: 0 dry, 1 soaked (darker and glossier).
var wet := 0.0

var _screen_colors := RenderingServer.get_current_rendering_method() == "gl_compatibility"
var _cache: Dictionary = {}
var _textures: Dictionary = {}
var _shaders: Dictionary = {}
var _lamps: Array[StandardMaterial3D] = []
## Where the city lies, and on which side of its streets people drive (1 right, -1 left).
var _city := Rect2()
var _drives := 1.0
## A map of what the street lamps light. The low tier has no lamps that shine, and on high
## only the near ones do.
var _lit: Array[ShaderMaterial] = []
var _lamp_spots: Array[Vector2] = []
var _glows: Array[Array] = []  # [where, what color, how far] of what else lights the ground
## Every lamp, sign and lit shop window of a street, for core/night_lights.gd: [where its middle is,
## its color and how strong it is, how wide and high (half, m), the way it faces (ZERO: all round), how
## high it is over the road, how much pavement there is before it (m), whose it is: a shop's (1), which
## has its shutters down in a great storm, and off whose awning or slab (SHOP) the rain runs, or a
## traffic light's, along z or x (ALONG_Z, ALONG_X)].
const SHOP := {"slab": 1.25, "awning": 1.4}
const ALONG_Z := 10.0
const ALONG_X := 11.0
var shines: Array[Array] = []
var _lit_map: Image
var _lit_drawn := 0
## [its lamps, where they light the ground, the map of that and of what is round it, how much of
## the city was lit when that was drawn, where the map lies].
var _yards: Array[Array] = []
## The map people and vehicles are lit by now, and where it lies.
var _lit_by: Texture2D
var _lit_where := Rect2()


func _ready() -> void:
	high_quality = detect_high_quality()
	var timer := Timer.new()
	timer.wait_time = YARD_EVERY
	timer.autostart = true
	timer.timeout.connect(_light_yard)
	add_child(timer)


static func detect_high_quality() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg == "--quality=low":
			return false
		if arg == "--quality=high":
			return true
	return RenderingServer.get_current_rendering_method() != "gl_compatibility"


## `painted`: what paint means here, plaster on walls or lacquer on the things people use.
func kind_for_color(color_name: String, painted := "paint") -> String:
	return COLOR_KIND.get(color_name, painted)


func get_material(color: Color, kind: String) -> Material:
	return _made(kind, color, color.to_html() + "|" + kind, false)


## One material for everything of this kind: it takes its color from the mesh, whose vertex
## colors (Mesh.ARRAY_COLOR) are palette colors as they are written there (sRGB). For the
## GLOWING kinds the mesh also says what each part shines with at night, in Mesh.ARRAY_CUSTOM0
## (MeshBatcher.put() packs it). What a street is built of is all one material.
func kind_material(kind: String) -> Material:
	return built_material() if BUILT.has(kind) else _made(kind, Color.WHITE, kind, true)


## Whatever is built in a street (core/built.gdshader): MeshBatcher says of each point what
## it is made of.
func built_material() -> ShaderMaterial:
	if not _cache.has("built"):
		var m := _shaded("built", [], {})
		_textured(m)
		m.set_meta("color", Color.WHITE)
		_cache["built"] = m
	return _cache["built"]


## The same as what a block of the city is made of, as it comes or goes (core/change_over.gd):
## "there" says how much of it. Null for what does so at once.
func dissolving(look: Material) -> ShaderMaterial:
	var made: ShaderMaterial
	if look == _cache.get("built"):
		made = _shaded("built", ["DISSOLVES"], {})
	elif look == _cache.get("foliage"):
		made = _shaded("surface", ["LEAVES", "BY_VERTEX", "DISSOLVES"], {})
	else:
		return null
	for uniform: Dictionary in look.shader.get_shader_uniform_list():
		made.set_shader_parameter(uniform["name"], look.get_shader_parameter(uniform["name"]))
	made.set_shader_parameter("there", 1.0)
	return made


## The same for a yard far out of town, lit at night by lamps of its own: [where, what color,
## how far] of each. `stands`: how high the ground is there (m).
func built_lit_by(lamps: Array[Array], stands: float) -> ShaderMaterial:
	var area := Rect2(lamps[0][0], Vector2.ZERO)
	for one in lamps:
		area = area.merge(Rect2(one[0], Vector2.ZERO).grow(one[2] + LIT_TEXEL * 2.0))
	var across := Vector2i((area.size / LIT_TEXEL).ceil())
	area.size = Vector2(across) * LIT_TEXEL
	var m: ShaderMaterial = built_material().duplicate()
	_yards = _yards.filter(func(one: Array) -> bool: return one[1] != area)  # (built once more)
	_yards.append([lamps, area, null, -1, Rect2()])
	_lay_map(m, ImageTexture.create_from_image(_map_of(lamps, area.position, across)), area)
	m.set_shader_parameter("stands", stands)
	m.set_shader_parameter("lamps_near", 1.0)  # (none of these is a light)
	return m


## What is only there to throw a shadow (MeshBatcher.SHADE).
func shade_material() -> Material:
	if not _cache.has("shade"):
		var m := StandardMaterial3D.new()
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_cache["shade"] = m
	return _cache["shade"]


## The same for what throws it in place of something finer: a little inside that, or its corners would
## lie as dark patches on the thing itself.
func shade_within() -> Material:
	if not _cache.has("shade_within"):
		var m := StandardMaterial3D.new()
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.grow = true
		m.grow_amount = -0.05
		_cache["shade_within"] = m
	return _cache["shade_within"]


## The color a material was asked for (white if it goes by vertex).
func color_of(material: Material) -> Color:
	return material.get_meta("color", Color.WHITE)


func _made(kind: String, color: Color, key: String, by_vertex: bool) -> Material:
	if _cache.has(key):
		return _cache[key]
	var made: Material
	var defines := ["BY_VERTEX"] if by_vertex else []
	if SURFACES.has(kind):
		made = _shaded("surface", (["LEAVES"] + defines) if kind == "foliage" else [], SURFACES[kind])
		_textured(made)
		if kind == "foliage":
			made.set_shader_parameter("leaves", Leaves.sheet())
			made.set_shader_parameter("strewn", Leaves.ground())
	elif kind == "asphalt":
		made = _road({})
	elif kind == "window":
		made = _shaded("window", [], {})
	elif kind == "carpaint":
		made = _shaded("car_paint", [], {})
		load("res://core/car_paint.gd").dress(made, high_quality)
	else:
		made = _plain(kind, color, by_vertex)
	if made is ShaderMaterial:
		made.set_shader_parameter("tint", color)
	made.set_meta("color", color)
	_cache[key] = made
	return made


func _plain(kind: String, color: Color, by_vertex: bool) -> StandardMaterial3D:
	var look: Array = PLAIN.get(kind, [0.0, 0.85, 0.5])
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.vertex_color_use_as_albedo = by_vertex
	m.vertex_color_is_srgb = by_vertex
	m.metallic = look[0]
	m.roughness = look[1]
	m.metallic_specular = look[2]
	if kind == "glass":
		m.albedo_color = color.darkened(0.45)  # (what you see in it is the sky)
	elif kind == "lacquer" and high_quality:
		m.clearcoat_enabled = true
		m.clearcoat = 0.6
		m.clearcoat_roughness = 0.08
	elif kind == "cloth" and high_quality:
		m.rim_enabled = true  # (the fuzz of cloth against the light)
		m.rim = 0.25
		m.rim_tint = 0.7
	elif kind == "light":
		m.emission_enabled = true
		m.emission = color
		_lamps.append(m)
		_light(m)
	return m


## The windows of a vehicle seen from close by: dark enough to read as glass, clear enough
## to see who is in there.
func car_glass() -> Material:
	if not _cache.has("car_glass"):
		_cache["car_glass"] = _shaded("car_glass", [], {})
	return _cache["car_glass"]


## The asphalt of a road outside the city (and, not `worn`, the paint on it): for a mesh
## whose UV.x is meters from the road's middle and UV.y meters along it. It is lifted where only
## far terrain is.
func road_material(color: Color, worn := 1.0) -> Material:
	var key := "%s|road|%.1f" % [color.to_html(), worn]
	if not _cache.has(key):
		_cache[key] = _road({"tint": color, "worn": worn, "ribbon": true, "lane": 2.25, "far_lift": 2.0})
	return _cache[key]


## What stands in for the blocks of a city that are far away: walls with their windows drawn
## on them (core/facade.gdshader).
func far_material() -> ShaderMaterial:
	if not _cache.has("far"):
		_cache["far"] = _shaded("facade", [], {})
	return _cache["far"]


## The land round the city (core/terrain.gdshader), with the sea this high.
func land_material(sea: float) -> ShaderMaterial:
	if not _cache.has("land"):
		_cache["land"] = _shaded("terrain", [], {})
		_cache["land"].set_shader_parameter("grain", _grain())
		_cache["land"].set_shader_parameter("strewn", Leaves.ground())
		if high_quality:
			_cache["land"].set_shader_parameter("relief", _relief())
	_cache["land"].set_shader_parameter("sea", sea)
	return _cache["land"]


## Ground that wheels and feet have laid bare, on the land and of its gravel (core/track.gdshader).
func track_material() -> ShaderMaterial:
	if not _cache.has("track"):
		_cache["track"] = _shaded("track", [], {"grain": _grain(), "strewn": Leaves.ground()})
	return _cache["track"]


## What a room you walk into is made of, and its light (core/room.gdshader): one for each
## room, for the lamps are its own.
func room_material() -> ShaderMaterial:
	return _shaded("room", [], {})


## The haze round lamps, their images in a wet street, and what a car's throw on it
## (core/night_lights.gd).
func night_lights_material(cars: bool) -> ShaderMaterial:
	var key := "night_lights_of_cars" if cars else "night_lights"
	if not _cache.has(key):
		_cache[key] = _shaded("night_lights", ["CARS"] if cars else [], {"grain": _grain()})
	return _cache[key]


## Which color the traffic lights show, along z and along x, for their images in the street.
func show_signals(along_z: Color, along_x: Color) -> void:
	var both := PackedVector3Array()
	for one: Color in [along_z.srgb_to_linear(), along_x.srgb_to_linear()]:
		both.append(Vector3(one.r, one.g, one.b))
	night_lights_material(false).set_shader_parameter("signals", both)


## A body dressed piece by piece, with prints and tattoos (core/humanoid.gd `dress`).
func dressed_material() -> ShaderMaterial:
	return _shaded("person", ["DRESSED"], {})


## The streets of a city (core/street_mesh.gd).
func street_material() -> ShaderMaterial:
	if not _cache.has("streets"):
		_cache["streets"] = _road({"tint": Color("6a6864")}, ["STREET"])
		_dress_streets()
	return _cache["streets"]


## What a city's streets are painted with: its "streets" ({"middle": the color of the line down
## the middle, "bike_lane": of a lane for bicycles, "waiting": how deep the red box is where
## riders wait before the cars (m)}).
var _paints := {}


func _dress_streets() -> void:
	var m: ShaderMaterial = _cache["streets"]
	m.set_shader_parameter("middle_line", Color(String(_paints.get("middle", "#e0a92a"))))
	m.set_shader_parameter("bike_lane", Color(String(_paints.get("bike_lane", "#3f8571"))))
	m.set_shader_parameter("waiting", float(_paints.get("waiting", 0.0)))
	m.set_shader_parameter("in_by", Lanes.PAST_PARKED if _paints.has("parked") else 0.0)
	m.set_shader_parameter("drives", _drives)


func _road(values: Dictionary, defines: Array = []) -> ShaderMaterial:
	var m := _shaded("road", defines, values)
	m.set_shader_parameter("sheet", _asphalt(values.get("ribbon", false)))
	_textured(m)
	return m


func _shaded(file: String, defines: Array, values: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(file, defines + (["HIGH"] if high_quality else []))
	for value in values:
		m.set_shader_parameter(value, values[value])
	return m


func _shader(file: String, defines: Array) -> Shader:
	var key := file + "|" + ",".join(defines)
	if not _shaders.has(key):
		var plain: Shader = load("res://core/%s.gdshader" % file)
		var made := plain
		if not defines.is_empty():
			made = Shader.new()
			made.code = plain.code.replace("shader_type spatial;", "shader_type spatial;\n#define " + "\n#define ".join(defines))
		_shaders[key] = made
	return _shaders[key]


func _textured(m: ShaderMaterial) -> void:
	m.set_shader_parameter("grain", _grain())
	if high_quality:
		m.set_shader_parameter("relief", _relief())
	_lit.append(m)
	light_by_lamps(m)


# --- The streets and their lamps -------------------------------------------------------------

## Before a city is built: where it lies, for an empty map of its lamps; on which side its
## people drive (1 right, -1 left), and what its streets are painted with (see _paints).
func set_streets(city: Rect2, drives := 1.0, paints := {}) -> void:
	var across := Vector2i((city.size / LIT_TEXEL).ceil()) + Vector2i.ONE * 4
	_city = Rect2(city.position - Vector2.ONE * LIT_TEXEL * 2.0, Vector2(across) * LIT_TEXEL)
	_drives = drives
	_paints = paints
	_lamp_spots.clear()
	_glows.clear()
	shines = []
	_lit_drawn = 0
	_yards.clear()
	_lit_map = Image.create(across.x, across.y, false, Image.FORMAT_RGB8)
	_textures["lamps"] = ImageTexture.create_from_image(_lit_map)
	_light_whoever(_textures["lamps"], _city, false)
	for m in _lit:
		light_by_lamps(m)
	if _cache.has("streets"):
		_dress_streets()


## A street lamp is here, so high over the road.
func add_lamp(at: Vector3, high: float) -> void:
	_lamp_spots.append(Vector2(at.x, at.z))
	add_shine(at, Color(LAMP_SHINES, LAMP_STRONG), LAMP_SIZE, Vector3.ZERO, high)


## A shopfront or a sign lights the ground here at night.
func add_glow(at: Vector3, color: Color, reach: float) -> void:
	_glows.append([Vector2(at.x, at.z), color, reach])


## A sign or a lit window is here, that has a haze round it and that a wet street mirrors (see
## `shines`).
func add_shine(at: Vector3, color: Color, size: Vector2, faces: Vector3, high: float, walk := 0.0, whose := 0.0) -> void:
	shines.append([at, color, size, faces, high, walk, whose])


## Is there a street lamp that near (m, along the ground)?
func lamp_near(at: Vector3, reach: float) -> bool:
	var here := Vector2(at.x, at.z)
	for spot in _lamp_spots:
		if spot.distance_squared_to(here) < reach * reach:
			return true
	return false


## Draws the map of what is lit at night: the same picture for every surface, so a wall, the
## road and whoever stands on it are in the same pool of light.
func _draw_lamps() -> void:
	_lit_drawn = _lamp_spots.size() + _glows.size()
	var lamps: Array[Array] = _glows.duplicate()
	for spot in _lamp_spots:
		lamps.append([spot, LAMP_LIGHT, LAMP_REACH])
	_lit_map = _map_of(lamps, _city.position, _lit_map.get_size())
	(_textures["lamps"] as ImageTexture).update(_lit_map)


## `under`: another map with what is lit already, whose texel `at` is the first of this one.
static func _map_of(lamps: Array[Array], corner: Vector2, across: Vector2i, under: Image = null, at := Vector2i.ZERO) -> Image:
	var map := Image.create(across.x, across.y, false, Image.FORMAT_RGBA8)
	map.fill(Color.BLACK)
	var shared := Rect2i(at, across).intersection(Rect2i(Vector2i.ZERO, under.get_size())) if under else Rect2i()
	if shared.has_area():
		var laid := under.get_region(shared)
		laid.convert(Image.FORMAT_RGBA8)
		map.blit_rect(laid, Rect2i(Vector2i.ZERO, shared.size), shared.position - at)
	var pools := {}
	for one in lamps:
		_pool(map, pools, (one[0] - corner) / LIT_TEXEL, one[1], one[2])
	map.convert(Image.FORMAT_RGB8)
	return map


## Four stamps for each color and size, a half texel apart: laid by whole texels alone, the
## pools of a row of lamps would stand unevenly.
static func _pool(map: Image, pools: Dictionary, spot: Vector2, color: Color, reach: float) -> void:
	var part := Vector2i(int(fposmod(spot.x, 1.0) * 2.0), int(fposmod(spot.y, 1.0) * 2.0))
	var wide := ceili(reach / LIT_TEXEL) + 1
	var key := [color, reach, part]
	if not pools.has(key):
		var pool := Image.create(wide * 2, wide * 2, false, Image.FORMAT_RGBA8)
		var middle := Vector2.ONE * wide + (Vector2(part) + Vector2.ONE * 0.5) * 0.5
		for y in wide * 2:
			for x in wide * 2:
				var off := (Vector2(x + 0.5, y + 0.5) - middle).length() * LIT_TEXEL / reach
				pool.set_pixel(x, y, Color(color, pow(maxf(0.0, 1.0 - off * off), 2.0) * 0.9 * color.a))
		pools[key] = pool
	map.blend_rect(pools[key], Rect2i(0, 0, wide * 2, wide * 2), Vector2i(spot.floor()) - Vector2i.ONE * wide)


## Any material with core/lamps.gdshaderinc in it.
func light_by_lamps(m: ShaderMaterial) -> void:
	if _lit_map:
		_lay_map(m, _textures["lamps"], _city)


static func _lay_map(m: ShaderMaterial, map: Texture2D, area: Rect2) -> void:
	m.set_shader_parameter("lamp_light", map)
	m.set_shader_parameter("lamp_area", _lies(area))


static func _lies(area: Rect2) -> Vector4:
	return Vector4(area.position.x, area.position.y, 1.0 / area.size.x, 1.0 / area.size.y)


## The lamps people and vehicles are lit by (core/after_dark.gdshaderinc).
func _light_whoever(map: Texture2D, area: Rect2, of_yard: bool) -> void:
	if map == _lit_by:
		return
	_lit_by = map
	_lit_where = area
	RenderingServer.global_shader_parameter_set("lamps_here", map.get_rid())
	RenderingServer.global_shader_parameter_set("lamps_here_area", _lies(area))
	RenderingServer.global_shader_parameter_set("lamps_of_yard", 1.0 if of_yard else 0.0)


## Has them lit by the yard the camera is in or beside, or by the city.
func _light_yard() -> void:
	var camera := get_viewport().get_camera_3d()
	if night <= 0.02 or _yards.is_empty() or camera == null or _lit_map == null:
		return
	var here := Vector2(camera.global_position.x, camera.global_position.z)
	var nearest := -1
	var least := YARD_NEAR
	for k in _yards.size():
		var area: Rect2 = _yards[k][1]
		var off := here.distance_to(here.clamp(area.position, area.end))
		if off < least:
			least = off
			nearest = k
	if nearest < 0:
		_light_whoever(_textures["lamps"], _city, false)
		return
	var yard: Array = _yards[nearest]
	if yard[3] != _lit_drawn:
		# (Texel on texel with the city's map, which is laid under the yard's lamps.)
		var corner: Vector2 = ((yard[1].position - _city.position) / LIT_TEXEL - Vector2.ONE * YARD_AROUND / LIT_TEXEL).floor()
		var across := Vector2i((yard[1].size / LIT_TEXEL).ceil()) + Vector2i.ONE * int(YARD_AROUND / LIT_TEXEL * 2.0)
		yard[3] = _lit_drawn
		yard[4] = Rect2(_city.position + corner * LIT_TEXEL, Vector2(across) * LIT_TEXEL)
		yard[2] = ImageTexture.create_from_image(_map_of(yard[0], yard[4].position, across, _lit_map, Vector2i(corner)))
	_light_whoever(yard[2], yard[4], true)


# --- Night and rain --------------------------------------------------------------------------

func set_wet(amount: float) -> void:
	amount = clampf(amount, 0.0, 1.0)
	if absf(amount - wet) < 0.01:
		return
	wet = amount
	RenderingServer.global_shader_parameter_set("city_wet", wet)


## How bad it is to see in, in rain and fog (0 to 1): drivers have their lamps on, and go slower
## (core/weather.gd sets it).
var gloom := 0.0


## Windows glow warmly at night; lamps get brighter.
func set_night(amount: float) -> void:
	night = clampf(amount, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set("city_night", night)
	for m in _lamps:
		_light(m)
	if night > 0.02 and _lit_map and _lit_drawn != _lamp_spots.size() + _glows.size():
		_draw_lamps()


## How late it is for those who go to bed: 0 all evening, 1 in the small hours.
var late := 0.0


func set_late(amount: float) -> void:
	if absf(amount - late) < 0.004 and amount != 0.0:
		return
	late = amount
	RenderingServer.global_shader_parameter_set("city_late", late)


func _light(m: StandardMaterial3D) -> void:
	m.emission_energy_multiplier = lamp_energy()


## How strongly a lamp shines now: by day it is only seen to be on.
func lamp_energy(dark := night) -> float:
	var energy := 0.3 + dark * 4.0
	# (The Compatibility renderer takes this too the way a screen shows it, not as light.)
	return pow(energy, 1.0 / 2.2) if _screen_colors else energy


# --- Textures, made once at start --------------------------------------------------------------

## The grain every surface shares. Red: fine grain. Green: wide soft marks. Blue: cracks.
func _grain() -> Texture2D:
	if not _textures.has("grain"):
		var image := Leaves.three(_fine(), _soft(8, 0.022, 4), _soft(9, 0.02, 3, FastNoiseLite.FRACTAL_RIDGED))
		_textures["grain"] = _tiled(image)
	return _textures["grain"]


## What years of wheels, diggers and tar have made of the asphalt (core/street_sheet.gd), in a
## city or in the `country`.
func _asphalt(country := false) -> Texture2D:
	var key := "country asphalt" if country else "asphalt"
	if not _textures.has(key):
		_textures[key] = _tiled(StreetSheet.new().draw(_soft(8, 0.03, 4), country))
	return _textures[key]


func _fine() -> Image:
	if not _textures.has("fine"):
		_textures["fine"] = _noise(7, 0.11, 4)
	return _textures["fine"].duplicate()


## The same grain as a normal map.
func _relief() -> Texture2D:
	if not _textures.has("relief"):
		var image := _fine()
		image.bump_map_to_normal_map(5.0)
		_textures["relief"] = _tiled(image)
	return _textures["relief"]


## Small waves on water, as a normal map.
func waves() -> Texture2D:
	if not _textures.has("waves"):
		var image := _noise(11, 0.035, 4)
		image.bump_map_to_normal_map(9.0)
		_textures["waves"] = _tiled(image)
	return _textures["waves"]


func clouds() -> Texture2D:
	if not _textures.has("clouds"):
		_textures["clouds"] = _tiled(_soft(12, 0.014, 5))
	return _textures["clouds"]


static func _noise(noise_seed: int, frequency: float, octaves: int, fractal := FastNoiseLite.FRACTAL_FBM, size := TEXTURE_SIZE) -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_type = fractal
	noise.fractal_octaves = octaves
	return noise.get_seamless_image(size, size)


## The same where nothing in it is fine: a quarter of the points, drawn out. (With a margin of what
## comes in at the other side, or there would be a seam.)
static func _soft(noise_seed: int, frequency: float, octaves: int, fractal := FastNoiseLite.FRACTAL_FBM) -> Image:
	const MARGIN := 4
	var half := TEXTURE_SIZE / 2
	var small := _noise(noise_seed, frequency * 2.0, octaves, fractal, half)
	var wide := Image.create_empty(half + MARGIN * 2, half + MARGIN * 2, false, small.get_format())
	for x: int in [-half, 0, half]:
		for y: int in [-half, 0, half]:
			wide.blit_rect(small, Rect2i(0, 0, half, half), Vector2i(x + MARGIN, y + MARGIN))
	wide.resize(wide.get_width() * 2, wide.get_height() * 2, Image.INTERPOLATE_CUBIC)
	return wide.get_region(Rect2i(MARGIN * 2, MARGIN * 2, TEXTURE_SIZE, TEXTURE_SIZE))


static func _tiled(image: Image) -> ImageTexture:
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
