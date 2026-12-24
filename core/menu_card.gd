extends "res://core/menu_row.gd"
## The card of a saved game (core/saving.gd, `card`): a picture of it, where it was, when
## in the game and how long it has been played. Where nobody took a picture there is the
## sky of the hour it was saved at.

const DayNight := preload("res://core/day_night.gd")
const CORNER := 14.0

var _picture: Texture2D


func _init(p_row: Dictionary, p_type: int) -> void:
	super(p_row, p_type)
	if row["card"]["state"] == "fine" and FileAccess.file_exists(row["card"]["picture"]):
		var image := Image.new()
		if image.load_jpg_from_buffer(FileAccess.get_file_as_bytes(row["card"]["picture"])) == OK:
			_picture = ImageTexture.create_from_image(image)
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


## As wide as its column, and as high as that makes it.
func fit(width: float) -> void:
	custom_minimum_size = Vector2(width, (width - 10.0) * 9.0 / 16.0 + type * 1.55 + _small() * 3.2 + 5.0)


func _frame() -> Rect2:
	return Rect2(5.0, 5.0, size.x - 10.0, (size.x - 10.0) * 9.0 / 16.0)


func _draw() -> void:
	var card: Dictionary = row["card"]
	var frame := _frame()
	var ink := Color(Style.CREAM, 0.45) if row.get("off", false) else Style.CREAM
	var edge := _rounded(frame)
	match card["state"]:
		"fine", "elsewhere":
			if _picture:
				_fill(edge, frame, _picture)
			else:
				_draw_sky(edge, frame, card["hour"])
		_:
			draw_colored_polygon(edge, Color(Style.CREAM, 0.09))
			if card["state"] == "empty" and not row.get("off", false):
				var middle := frame.get_center()
				_line([middle - Vector2(12, 0), middle + Vector2(12, 0)], Color(Style.CREAM, 0.7))
				_line([middle - Vector2(0, 12), middle + Vector2(0, 12)], Color(Style.CREAM, 0.7))
	if lit():
		edge.append(edge[0])
		draw_polyline(edge, Style.SUN, 5.0, true)
	var foot := frame.end.y + type * 1.25
	var room := size.x - 14.0
	_say(row["text"], Vector2(7.0, foot), room, type, Style.SUN if lit() else ink)
	_say(row["lines"][0], Vector2(7.0, foot + _small() * 1.45), room, _small(), Color(ink, ink.a * 0.85), false)
	_say(row["lines"][1], Vector2(7.0, foot + _small() * 2.75), room, _small(), Color(ink, ink.a * 0.65), false)


static func _rounded(box: Rect2) -> PackedVector2Array:
	var points := PackedVector2Array()
	var inner := box.grow(-CORNER)
	for corner in 4:
		var at := [inner.end, Vector2(inner.position.x, inner.end.y), inner.position, Vector2(inner.end.x, inner.position.y)][corner] as Vector2
		for k in 7:
			points.append(at + Vector2.RIGHT.rotated(PI * 0.5 * (corner + k / 6.0)) * CORNER)
	return points


func _fill(edge: PackedVector2Array, frame: Rect2, texture: Texture2D) -> void:
	var over := PackedVector2Array()
	for point in edge:
		over.append((point - frame.position) / frame.size)
	draw_colored_polygon(edge, Color.WHITE, over, texture)


## The sky as the game has it at that hour, and a few roofs against it.
func _draw_sky(edge: PackedVector2Array, frame: Rect2, hour: float) -> void:
	var sky: Array = DayNight._sample(clampf(hour, 0.0, 24.0))
	var colors := PackedColorArray()
	for point in edge:
		colors.append((sky[0] as Color).lerp(sky[1], (point.y - frame.position.y) / frame.size.y))
	draw_polygon(edge, colors)
	var roofs := (sky[0] as Color).lerp(Style.DUSK, 0.7)
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(row["card"]["place"])
	var x := frame.position.x + CORNER
	while x < frame.end.x - CORNER - 12.0:
		var width := minf(dice.randf_range(0.05, 0.12) * frame.size.x, frame.end.x - CORNER - x)
		var high := dice.randf_range(0.12, 0.5) * frame.size.y
		draw_rect(Rect2(x, frame.end.y - high, width, high), roofs)
		x += width + dice.randf_range(0.0, 0.02) * frame.size.x
