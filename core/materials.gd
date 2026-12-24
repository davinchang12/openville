extends Node
## Autoload "Materials": one shared material per (color, kind), adapted to the quality tier.
##
## A "kind" says what a surface is made of (painted plaster, glass, asphalt...). Content only
## picks colors and kinds; this script decides how they render. That keeps contributed items
## consistent with the semi-realistic look and lets low-end devices use cheaper materials.

const KINDS := ["paint", "concrete", "asphalt", "glass", "window", "light", "metal", "plastic", "wood", "foliage", "cloth", "skin", "rubber", "dark", "sign", "carpaint"]

## Kind used when a part doesn't name one, guessed from its palette color name.
const COLOR_KIND := {
	"glass": "glass", "metal": "metal", "chrome": "metal", "silver": "metal", "rubber": "rubber",
	"asphalt": "asphalt", "leaf": "foliage", "grass": "foliage", "trunk": "wood", "wood": "wood",
	"skin": "skin", "sidewalk": "concrete", "concrete": "concrete", "dark": "dark",
	"headlight": "light", "cardboard": "paint", "tape": "plastic",
}

## High: Forward+/Mobile renderer with normal maps and reflections.
## Low: Compatibility renderer (phones, browser), no normal maps.
var high_quality := true
## 0 = full day, 1 = full night. Drives window and lamp glow.
var night := 0.0

var _cache: Dictionary = {}
## Road surfaces, which turn glossy and darker in the rain (see set_wet()).
var _roads: Array[StandardMaterial3D] = []
var _road_colors: Dictionary = {}  # material -> dry albedo
var wet := 0.0
var _textures: Dictionary = {}
var _windows: Array[StandardMaterial3D] = []
var _lamps: Array[StandardMaterial3D] = []


func _ready() -> void:
	high_quality = detect_high_quality()


static func detect_high_quality() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg == "--quality=low":
			return false
		if arg == "--quality=high":
			return true
	return RenderingServer.get_current_rendering_method() != "gl_compatibility"


func kind_for_color(color_name: String) -> String:
	return COLOR_KIND.get(color_name, "paint")


func get_material(color: Color, kind: String) -> StandardMaterial3D:
	var key := color.to_html() + "|" + kind
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	# World-space triplanar mapping: textures keep the same density on every object,
	# whatever its size, and no UVs are needed (which is what makes mesh batching cheap).
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.4
	m.roughness = 0.85
	match kind:
		"paint", "concrete", "sign":
			m.albedo_texture = noise_texture("grime", 512, 0.012, false)
			_normal(m, "plaster_n", 0.05, 0.35)
			m.roughness = 0.9
		"asphalt":
			m.albedo_texture = noise_texture("asphalt", 512, 0.08, false)
			_normal(m, "asphalt_n", 0.15, 0.6)
			m.roughness = 0.95
			_roads.append(m)
			_road_colors[m] = color
		"glass":
			m.metallic = 0.75 if high_quality else 0.3
			m.roughness = 0.06 if high_quality else 0.25
		"window":
			m.metallic = 0.75 if high_quality else 0.3
			m.roughness = 0.06 if high_quality else 0.25
			m.emission_enabled = true
			m.emission = Color("ffcf8a")
			_windows.append(m)
		"light":
			m.emission_enabled = true
			m.emission = color
			_lamps.append(m)
		"metal":
			m.metallic = 0.75
			m.roughness = 0.38
		"plastic":
			m.roughness = 0.42
		"foliage":
			m.albedo_texture = noise_texture("leaves", 256, 0.09, false)
			_normal(m, "leaves_n", 0.12, 1.0)
			m.roughness = 0.8
		"wood":
			m.albedo_texture = noise_texture("grime", 512, 0.012, false)
			m.roughness = 0.8
		"skin":
			m.roughness = 0.6
		"cloth":
			m.roughness = 1.0
		"rubber", "dark":
			m.roughness = 0.9
		"carpaint":
			load("res://core/car_paint.gd").dress(m, high_quality)
			_lamps.append(m)
	_cache[key] = m
	_apply_night()
	return m


func _normal(m: StandardMaterial3D, texture_name: String, frequency: float, strength: float) -> void:
	if not high_quality:
		return
	m.normal_enabled = true
	m.normal_texture = noise_texture(texture_name, 512, frequency, true)
	m.normal_scale = strength


## Windows glow warmly at night; lamps get brighter.
## Rain on the roads: 0 dry, 1 soaked (darker and glossier).
func set_wet(amount: float) -> void:
	amount = clampf(amount, 0.0, 1.0)
	if absf(amount - wet) < 0.01:
		return
	wet = amount
	for m in _roads:
		m.roughness = lerpf(0.95, 0.35, wet)
		m.albedo_color = (_road_colors[m] as Color).darkened(wet * 0.3)


func set_night(amount: float) -> void:
	night = clampf(amount, 0.0, 1.0)
	_apply_night()


func _apply_night() -> void:
	for m in _windows:
		m.emission_energy_multiplier = night * 1.6
	for m in _lamps:
		m.emission_energy_multiplier = 0.3 + night * 2.5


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
