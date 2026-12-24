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

const TEXTURE_SIZE := 256
const CITY_LAMP_REACH := 14  # m of ground a street lamp lights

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
## The city's streets: where the city lies, from one street's middle to the next's, width.
var _city := Rect2()
var _pitch := 0.0
var _street_width := 12.0
## A map of what the street lamps light. The low tier has no lamps that shine, and on high
## only the near ones do.
var _lit: Array[ShaderMaterial] = []
var _lamp_spots: Array[Vector2] = []
var _lamps_drawn := 0


func _ready() -> void:
	high_quality = detect_high_quality()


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
## (MeshBatcher.put() packs it).
func kind_material(kind: String) -> Material:
	return _made(kind, Color.WHITE, kind, true)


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
	elif kind == "asphalt":
		made = _road({"pitch": _pitch, "half_width": _street_width * 0.5})
	elif kind == "window":
		made = _shaded("window", defines, {})
	elif kind == "light" and by_vertex:
		made = _shaded("lamp", [], {})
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
	elif kind == "carpaint":
		load("res://core/car_paint.gd").dress(m, high_quality)
		_lamps.append(m)
		_light(m)
	return m


## The windows of a vehicle seen from close by: dark enough to read as glass, clear enough
## to see who is in there.
func car_glass() -> Material:
	if not _cache.has("car_glass"):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.05, 0.08, 0.10, 0.52)
		m.roughness = 0.05
		m.metallic_specular = 0.9
		_cache["car_glass"] = m
	return _cache["car_glass"]


## The asphalt of a road outside the city (and, not `worn`, the paint on it): for a mesh
## whose UV.x is meters from the road's middle. It is lifted where only far terrain is.
func road_material(color: Color, worn := 1.0) -> Material:
	var key := "%s|road|%.1f" % [color.to_html(), worn]
	if not _cache.has(key):
		_cache[key] = _road({"tint": color, "worn": worn, "ribbon": true, "lane": 2.25, "far_lift": 2.0})
	return _cache[key]


## Walls with their windows drawn on them (core/facade.gdshader). far: for what stands in for
## the blocks of a city that are far away.
func face_material(far := false) -> ShaderMaterial:
	var key := "far faces" if far else "faces"
	if not _cache.has(key):
		_cache[key] = _shaded("facade", ["FAR_AWAY"] if far else [], {})
	return _cache[key]


## What a room you walk into is made of, and its light (core/room.gdshader): one for each
## room, for the lamps are its own.
func room_material() -> ShaderMaterial:
	return _shaded("room", [], {})


## A body dressed piece by piece, with prints and tattoos (core/humanoid.gd `dress`).
func dressed_material() -> ShaderMaterial:
	return _shaded("person", ["DRESSED"], {})


## The lamps of a city's traffic lights (core/signal.gdshader).
func signal_material() -> ShaderMaterial:
	if not _cache.has("signals"):
		_cache["signals"] = _shaded("signal", [], {})
	return _cache["signals"]


## The streets of a city whose streets bend: UV.x is meters from the middle of the street.
func street_material() -> ShaderMaterial:
	if not _cache.has("streets"):
		_cache["streets"] = _road({"tint": Content.color("asphalt"), "ribbon": true, "lane": 2.8})
	return _cache["streets"]


func _road(values: Dictionary) -> ShaderMaterial:
	var m := _shaded("road", [], values)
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
	_show_lamps(m)


# --- The streets and their lamps -------------------------------------------------------------

## Tells the asphalt where the city's streets run, before the city is built.
func set_streets(city: Rect2, pitch: float, width: float) -> void:
	_city = city
	_pitch = pitch
	_street_width = width
	_lamp_spots.clear()
	_lamps_drawn = 0
	for key: String in _cache:
		if key.ends_with("asphalt"):
			_cache[key].set_shader_parameter("pitch", pitch)
			_cache[key].set_shader_parameter("half_width", width * 0.5)


## A street lamp stands here.
func add_lamp(at: Vector3) -> void:
	_lamp_spots.append(Vector2(at.x, at.z))


## Is there a street lamp that near (m, along the ground)?
func lamp_near(at: Vector3, reach: float) -> bool:
	var here := Vector2(at.x, at.z)
	for spot in _lamp_spots:
		if spot.distance_squared_to(here) < reach * reach:
			return true
	return false


## Draws the map of what the city's lamps light, a texel to the meter.
func _draw_lamps() -> void:
	_lamps_drawn = _lamp_spots.size()
	var area := _city.grow(2.0)
	var map := Image.create(int(area.size.x), int(area.size.y), false, Image.FORMAT_RGBA8)
	map.fill(Color.BLACK)
	var across := CITY_LAMP_REACH * 2
	var pool := Image.create(across, across, false, Image.FORMAT_RGBA8)
	for y in across:
		for x in across:
			var off := Vector2(x + 0.5, y + 0.5).distance_to(Vector2.ONE * CITY_LAMP_REACH) / CITY_LAMP_REACH
			pool.set_pixel(x, y, Color(1, 1, 1, pow(maxf(0.0, 1.0 - off * off), 2.0) * 0.7))
	for spot in _lamp_spots:
		map.blend_rect(pool, Rect2i(0, 0, across, across), Vector2i((spot - area.position).round()) - Vector2i.ONE * CITY_LAMP_REACH)
	map.convert(Image.FORMAT_L8)
	_textures["lamps"] = ImageTexture.create_from_image(map)
	for m in _lit:
		_show_lamps(m)


func _show_lamps(m: ShaderMaterial) -> void:
	if _lamps_drawn > 0:
		var area := _city.grow(2.0)
		m.set_shader_parameter("lamp_light", _textures["lamps"])
		m.set_shader_parameter("lamp_area", Vector4(area.position.x, area.position.y, 1.0 / area.size.x, 1.0 / area.size.y))


# --- Night and rain --------------------------------------------------------------------------

func set_wet(amount: float) -> void:
	amount = clampf(amount, 0.0, 1.0)
	if absf(amount - wet) < 0.01:
		return
	wet = amount
	RenderingServer.global_shader_parameter_set("city_wet", wet)


## Windows glow warmly at night; lamps get brighter.
func set_night(amount: float) -> void:
	night = clampf(amount, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set("city_night", night)
	for m in _lamps:
		_light(m)
	if night > 0.02 and _lamps_drawn != _lamp_spots.size():
		_draw_lamps()


func _light(m: StandardMaterial3D) -> void:
	m.emission_energy_multiplier = lamp_energy()


## How strongly a lamp shines now: by day it is only seen to be on.
func lamp_energy() -> float:
	var energy := 0.3 + night * 4.0
	# (The Compatibility renderer takes this too the way a screen shows it, not as light.)
	return pow(energy, 1.0 / 2.2) if _screen_colors else energy


# --- Textures, made once at start --------------------------------------------------------------

## The grain every surface shares. Red: fine grain. Green: wide soft marks. Blue: cracks.
func _grain() -> Texture2D:
	if not _textures.has("grain"):
		var fine := _fine().get_data()
		var wide := _noise(8, 0.022, 4).get_data()
		var cracks := _noise(9, 0.02, 3, FastNoiseLite.FRACTAL_RIDGED).get_data()
		var mixed := PackedByteArray()
		mixed.resize(fine.size() * 3)
		var k := 0
		for i in fine.size():
			mixed[k] = fine[i]
			mixed[k + 1] = wide[i]
			mixed[k + 2] = cracks[i]
			k += 3
		var image := Image.create_from_data(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGB8, mixed)
		_textures["grain"] = _tiled(image)
	return _textures["grain"]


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
		_textures["clouds"] = _tiled(_noise(12, 0.014, 5))
	return _textures["clouds"]


static func _noise(noise_seed: int, frequency: float, octaves: int, fractal := FastNoiseLite.FRACTAL_FBM) -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_type = fractal
	noise.fractal_octaves = octaves
	return noise.get_seamless_image(TEXTURE_SIZE, TEXTURE_SIZE)


static func _tiled(image: Image) -> ImageTexture:
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## A noise texture made in the background (the terrain's own).
func noise_texture(texture_name: String, size: int, frequency: float, normal_map: bool) -> NoiseTexture2D:
	if _textures.has(texture_name):
		return _textures[texture_name]
	var noise := FastNoiseLite.new()
	noise.seed = texture_name.hash()
	noise.frequency = frequency
	noise.fractal_octaves = 5
	var tex := NoiseTexture2D.new()
	tex.width = size
	tex.height = size
	tex.seamless = true
	tex.noise = noise
	if normal_map:
		tex.as_normal_map = true
		tex.bump_strength = 6.0
	else:
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.72, 0.72, 0.72))
		ramp.set_color(1, Color(1, 1, 1))
		tex.color_ramp = ramp
	_textures[texture_name] = tex
	return tex
