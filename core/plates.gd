extends RefCounted
## What is on the number plate of a vehicle: a number of its own, worked out from what the
## vehicle is (its key) and not by the dice, in the form of its region ("plates" in region.json:
## "AA*0000" is two letters, a sun and four digits).
##
## It costs a car nothing to have its own: its bodywork is drawn as one of one (a MultiMesh),
## the number goes along with that as the instance's data, two signs in each of the four, and
## core/car_paint.gdshader looks the signs up in one small picture of all there are.

## Every sign there is, by its number: none of them one that is taken for another, and no
## vowels (nobody wants a word on theirs). The last two are a sun and a leaf.
const SIGNS := " 0123456789BCDFGHJKLMNPRTVWXYZ*#"
const DIGITS := "0123456789"
const LETTERS := "BCDFGHJKLMNPRTVWXYZ"
const MOST := 7
const USUAL := {"form": "AA*0000", "ink": "#24505a", "field": "#fbf6ea", "band": "#e8836a"}

## The picture: eight signs in a row, a sign seven dots wide and ten high with the empty ones
## round it, and a dot so many pixels.
const ACROSS := 8
const CELL := Vector2i(7, 10)
const DOT := 4
## Five dots by seven, a row a number, its highest bit the leftmost dot.
const DOTS := {
	"0": [14, 17, 17, 17, 17, 17, 14], "1": [4, 12, 4, 4, 4, 4, 14], "2": [14, 17, 1, 6, 8, 16, 31], "3": [14, 17, 1, 6, 1, 17, 14],
	"4": [2, 6, 10, 18, 31, 2, 2], "5": [31, 16, 30, 1, 1, 17, 14], "6": [14, 16, 16, 30, 17, 17, 14], "7": [31, 1, 2, 4, 4, 8, 8],
	"8": [14, 17, 17, 14, 17, 17, 14], "9": [14, 17, 17, 15, 1, 1, 14],
	"B": [30, 17, 17, 30, 17, 17, 30], "C": [14, 17, 16, 16, 16, 17, 14], "D": [30, 17, 17, 17, 17, 17, 30], "F": [31, 16, 16, 30, 16, 16, 16],
	"G": [14, 17, 16, 23, 17, 17, 14], "H": [17, 17, 17, 31, 17, 17, 17], "J": [7, 2, 2, 2, 2, 18, 12], "K": [17, 18, 20, 24, 20, 18, 17],
	"L": [16, 16, 16, 16, 16, 16, 31], "M": [17, 27, 21, 21, 17, 17, 17], "N": [17, 25, 21, 21, 19, 17, 17], "P": [30, 17, 17, 30, 16, 16, 16],
	"R": [30, 17, 17, 30, 20, 18, 17], "T": [31, 4, 4, 4, 4, 4, 4], "V": [17, 17, 17, 17, 17, 10, 4], "W": [17, 17, 17, 21, 21, 27, 17],
	"X": [17, 17, 10, 4, 10, 17, 17], "Y": [17, 17, 10, 4, 4, 4, 4], "Z": [31, 1, 2, 4, 8, 16, 31],
	"*": [0, 21, 14, 31, 14, 21, 0], "#": [0, 4, 14, 14, 14, 4, 4],
}

static var _on_the_road := 0


## The number of the vehicle with this key, always the same.
static func of(key: String) -> String:
	var form := String(_look()["form"])
	var luck := absi(hash(key + "/plate"))
	var out := ""
	for sign_ in form:
		var from: String = {"A": LETTERS, "0": DIGITS}.get(sign_, sign_)
		out += from[luck % from.length()]
		luck /= from.length()
	return out


## For a car nobody will ask for again by its key, one of the traffic: the next there is.
static func next() -> String:
	_on_the_road += 1
	return of("road:%d" % _on_the_road)


## Another than this one, for a car that is to be known by it no more.
static func instead_of(plate: String) -> String:
	var out := of(plate)
	while out == plate:
		out = of(out + "/again")
	return out


## As one says it over the radio: "KT 4829".
static func said(plate: String) -> String:
	return plate.replace("*", " ").replace("#", " ")


static func _look() -> Dictionary:
	return USUAL.merged(Content.regions.get(GameState.region_id, {}).get("plates", {}), true)


## What is added to the last of the four where nobody is at the wheel, and the lamps are off
## (core/car_paint.gdshader).
const DARK := 64.0


## As a MultiMesh's instance has it: exact in half a float each.
static func packed(plate: String, dark := false) -> Color:
	var out := Color(0, 0, 0, DARK if dark else 0.0)
	for k in mini(plate.length(), MOST):
		out[k / 2] += maxi(SIGNS.find(plate[k]), 0) * (1 if k % 2 == 0 else SIGNS.length())
	return out


## A mesh finished with core/car_paint.gd, with this on its plates: one of one.
static func instance(mesh: Mesh, plate := "") -> MultiMeshInstance3D:
	var one := MultiMesh.new()
	one.transform_format = MultiMesh.TRANSFORM_3D
	one.use_colors = true  # (white: in a browser one with data and no colour is drawn black)
	one.use_custom_data = true
	one.mesh = mesh
	one.custom_aabb = mesh.get_aabb()  # (or it is asked of the renderer, and without a screen there is none)
	one.instance_count = 1
	one.set_instance_transform(0, Transform3D())
	one.set_instance_color(0, Color.WHITE)
	one.set_instance_custom_data(0, packed(plate))
	var out := MultiMeshInstance3D.new()
	out.multimesh = one
	return out


# --- How they look --------------------------------------------------------------------------

static func dress(m: ShaderMaterial) -> void:
	var look := _look()
	for what: String in ["ink", "field", "band"]:
		var tint := Color(String(look[what])).srgb_to_linear()
		m.set_shader_parameter("plate_" + what, Vector3(tint.r, tint.g, tint.b))
	m.set_shader_parameter("signs", _signs())


static var _picture: ImageTexture

## Drawn dot by dot, and then large and round.
static func _signs() -> ImageTexture:
	if _picture == null:
		var image := Image.create_empty(ACROSS * CELL.x, SIGNS.length() / ACROSS * CELL.y, false, Image.FORMAT_L8)
		for k in SIGNS.length():
			var rows: Array = DOTS.get(SIGNS[k], [])
			for y in rows.size():
				for x in 5:
					if int(rows[y]) >> (4 - x) & 1:
						image.set_pixel(k % ACROSS * CELL.x + 1 + x, k / ACROSS * CELL.y + 1 + y, Color.WHITE)
		image.resize(image.get_width() * DOT, image.get_height() * DOT, Image.INTERPOLATE_CUBIC)
		image.adjust_bcs(1.0, 2.4, 1.0)
		image.generate_mipmaps()
		_picture = ImageTexture.create_from_image(image)
	return _picture
