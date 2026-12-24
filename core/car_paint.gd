extends RefCounted
## What "carpaint" is: one material for all of a vehicle, so that it is drawn in one go.
## The color of each point is in the mesh; what it is made of (paint, glass, rubber, a lamp)
## is a column of a small table of finishes, which the point's UV looks up.

## [metallic, roughness] of each finish, and in low quality where that differs (no
## reflections worth the name there: a mirror would be a black hole).
const FINISHES := {
	"carpaint": [0.3, 0.38], "plastic": [0.0, 0.5], "metal": [0.45, 0.42], "glass": [0.75, 0.06],
	"rubber": [0.0, 0.9], "dark": [0.0, 0.95], "cloth": [0.0, 1.0], "wood": [0.0, 0.7], "paint": [0.0, 0.85], "lacquer": [0.0, 0.85],
}
const FINISHES_LOW := {"carpaint": [0.1, 0.32], "metal": [0.4, 0.35], "glass": [0.3, 0.2]}
## A lamp of any palette color has a column of its own, after the finishes.
const LAMP := [0.0, 0.4]


static var _found := {}


static func uv(kind: String, color_name: String) -> Vector2:
	var key := kind + "|" + color_name if kind == "light" else kind
	if not _found.has(key):
		_found[key] = Vector2((_column(kind, color_name) + 0.5) / _columns(), 0.5)
	return _found[key]


static func _column(kind: String, color_name: String) -> int:
	if kind == "light":
		return FINISHES.size() + Content.palette.keys().find(color_name)
	return FINISHES.keys().find(kind)


static func _columns() -> int:
	return FINISHES.size() + Content.palette.size()


static func dress(m: StandardMaterial3D, high_quality: bool) -> void:
	var finish := Image.create(_columns(), 1, false, Image.FORMAT_RGB8)  # clear coat, roughness, metallic
	var glow := Image.create(_columns(), 1, false, Image.FORMAT_RGB8)
	for i in _columns():
		var looks: Array = LAMP
		if i < FINISHES.size():
			var kind: String = FINISHES.keys()[i]
			looks = FINISHES[kind]
			if not high_quality:
				looks = FINISHES_LOW.get(kind, looks)
		else:
			glow.set_pixel(i, 0, Content.palette.values()[i - FINISHES.size()])
		finish.set_pixel(i, 0, Color(1.0 if i == 0 else 0.0, looks[1], looks[0]))
	var table := ImageTexture.create_from_image(finish)
	m.uv1_triplanar = false
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.texture_repeat = false
	m.albedo_color = Color.WHITE
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.metallic = 1.0
	m.metallic_texture = table
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.roughness = 1.0
	m.roughness_texture = table
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.emission_enabled = true
	m.emission = Color.BLACK
	m.emission_texture = ImageTexture.create_from_image(glow)
	if high_quality:
		m.clearcoat_enabled = true
		m.clearcoat = 1.0
		m.clearcoat_roughness = 0.12
		m.clearcoat_texture = table
