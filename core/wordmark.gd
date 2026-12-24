extends Control
## The game's name, drawn: heavy letters with round ends, and the first of them the sun
## going down. Strokes, so it is as sharp on a phone as on a television.

const Style := preload("res://core/ui_style.gd")

## How thick a stroke is, for letters 1 high from the middle of the top stroke to the
## middle of the bottom one.
const THICK := 0.25
## [the room it takes, the space after it, its strokes]
const LETTERS := [
	[1.0, 0.42, []],  # the sun
	[0.62, 0.32, [[[0, 1], [0, 0], [0.33, 0], "bowl"], [[0, 0.6], [0.33, 0.6]]]],
	[0.52, 0.36, [[[0.52, 0], [0, 0], [0, 1], [0.52, 1]], [[0, 0.5], [0.44, 0.5]]]],
	[0.7, 0.33, [[[0, 1], [0, 0], [0.7, 1], [0.7, 0]]]],
	[0.8, 0.33, [[[0, 0], [0.4, 1], [0.8, 0]]]],
	[0.0, 0.42, [[[0, 0], [0, 1]]]],
	[0.46, 0.32, [[[0, 0], [0, 1], [0.46, 1]]]],
	[0.46, 0.36, [[[0, 0], [0, 1], [0.46, 1]]]],
	[0.52, 0.0, [[[0.52, 0], [0, 0], [0, 1], [0.52, 1]], [[0, 0.5], [0.44, 0.5]]]],
]
## What the water leaves of the sun: from, to (its top is -1, its foot 1).
const BANDS := [[-1.0, 0.16], [0.26, 0.46], [0.56, 0.72], [0.82, 1.0]]


static func room() -> Vector2:
	var across := THICK
	for letter: Array in LETTERS:
		across += letter[0] + letter[1]
	return Vector2(across, 1.0 + THICK)


## Its height when it is this wide.
static func height_at(width: float) -> float:
	return width * room().y / room().x


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var unit := size.x / room().x
	var pen := Vector2.ONE * THICK * 0.5
	_sun((pen + Vector2.ONE * 0.5) * unit, (0.5 + THICK * 0.5) * unit)
	for letter: Array in LETTERS:
		for stroke: Array in letter[2]:
			_stroke(stroke, pen, unit)
		pen.x += letter[0] + letter[1]


func _stroke(stroke: Array, pen: Vector2, unit: float) -> void:
	var points := PackedVector2Array()
	for at: Variant in stroke:
		if at is String:  # the P's bowl, from the top stroke round to the middle one
			for k in range(1, 17):
				points.append((pen + Vector2(0.33, 0.3) + Vector2.UP.rotated(PI * k / 16.0) * Vector2(0.29, 0.3)) * unit)
		else:
			points.append((pen + Vector2(at[0], at[1])) * unit)
	for i in points.size() - 1:
		draw_line(points[i], points[i + 1], Style.CREAM, THICK * unit, true)
	for point in points:
		draw_circle(point, THICK * unit * 0.5, Style.CREAM, true, -1.0, true)


func _sun(middle: Vector2, radius: float) -> void:
	for band: Array in BANDS:
		var points := PackedVector2Array()
		var from := asin(band[0])
		var to := asin(band[1])
		for side in [1.0, -1.0]:
			for k in 25:
				var up := lerpf(from, to, k / 24.0 if side > 0.0 else 1.0 - k / 24.0)
				if side > 0.0 or cos(up) > 0.01:  # (the very top and foot once, not from both sides)
					points.append(middle + Vector2(cos(up) * side, sin(up)) * radius)
		var colors := PackedColorArray()
		for point in points:
			colors.append(Style.SUN.lerp(Style.EMBER, clampf((point.y - middle.y) / radius * 0.5 + 0.5, 0.0, 1.0)))
		draw_polygon(points, colors)
		points.append(points[0])
		colors.append(colors[0])
		draw_polyline_colors(points, colors, 1.0, true)

