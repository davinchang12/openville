extends RefCounted
## What "carpaint" is: one material for all of a vehicle, so that it is drawn in one go.
## The color of each point is in the mesh; what it is made of (paint, glass, rubber, a lamp)
## is a column of a small table of finishes, which the point's UV looks up. What each looks
## like is core/car_paint.gdshader's work.

## [metallic, roughness] of each finish, and in low quality where that differs (no
## reflections worth the name there: a mirror would be a black hole).
const FINISHES := {
	"carpaint": [0.3, 0.38], "plastic": [0.0, 0.5], "metal": [0.45, 0.42], "glass": [0.75, 0.06],
	"rubber": [0.0, 0.9], "dark": [0.0, 0.95], "cloth": [0.0, 1.0], "wood": [0.0, 0.7], "paint": [0.0, 0.85], "lacquer": [0.0, 0.85],
	# The inside of what has its lights on after dark, and its windows as they are from afar
	# (core/recipe.gd, a part's "lining").
	"cabin": [0.0, 1.0], "lit_glass": [0.75, 0.06],
	# Black as a piano, behind the lens of a lamp or between two windows; what lets the air in, in
	# bars and as a net; and a number plate.
	"gloss": [0.0, 0.12], "bars": [0.1, 0.45], "net": [0.1, 0.5], "plate": [0.0, 0.45],
}
const FINISHES_LOW := {"carpaint": [0.1, 0.32], "metal": [0.4, 0.35], "glass": [0.3, 0.2], "lit_glass": [0.3, 0.2]}
## What is over the color (the shader's finishes.r).
const COATS := {"carpaint": 1.0, "glass": 0.5, "light": 0.25, "cabin": 0.07, "lit_glass": 0.62, "gloss": 1.0}
## What the shader draws on it (finishes.a).
const DRAWN := {"bars": 0.35, "net": 0.65, "plate": 1.0}
## A lamp of any palette color has a column of its own, after the finishes.
const LAMP := [0.0, 0.4]


const Plates := preload("res://core/plates.gd")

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


static func dress(m: ShaderMaterial, high_quality: bool) -> void:
	var finish := Image.create(_columns(), 1, false, Image.FORMAT_RGBA8)  # clear coat, glass or lamp, roughness, metallic, what is drawn on it
	var glow := Image.create(_columns(), 1, false, Image.FORMAT_RGB8)
	for i in _columns():
		var looks: Array = LAMP
		var kind := "light"
		if i < FINISHES.size():
			kind = FINISHES.keys()[i]
			looks = FINISHES[kind]
			if not high_quality:
				looks = FINISHES_LOW.get(kind, looks)
		else:
			glow.set_pixel(i, 0, Content.palette.values()[i - FINISHES.size()])
		finish.set_pixel(i, 0, Color(COATS.get(kind, 0.0), looks[1], looks[0], DRAWN.get(kind, 0.0)))
	m.set_shader_parameter("finishes", ImageTexture.create_from_image(finish))
	m.set_shader_parameter("glows", ImageTexture.create_from_image(glow))
	Plates.dress(m)
