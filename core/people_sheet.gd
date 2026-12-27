extends RefCounted
## The relief of people's skin, hair and clothes: eight pictures on one sheet, drawn by
## tools/make_people_sheet.py (which says what is on each) and shown by core/person.gdshader at the
## price of one look into it for each pixel. Read once, when the first body is dressed.

const FILE := "res://content/base/people.sheet"
const LAYERS := 8

static var _texture: Texture2DArray


static func texture() -> Texture2DArray:
	if _texture == null:
		var all := Image.new()
		all.load_webp_from_buffer(FileAccess.get_file_as_bytes(FILE))
		all.convert(Image.FORMAT_RGBA8)
		var size := Vector2i(all.get_width(), all.get_height() / LAYERS)
		var pictures: Array[Image] = []
		for k in LAYERS:
			var one := all.get_region(Rect2i(Vector2i(0, k * size.y), size))
			one.generate_mipmaps()
			pictures.append(one)
		_texture = Texture2DArray.new()
		_texture.create_from_images(pictures)
	return _texture
