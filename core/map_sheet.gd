extends Node2D
## The map of the region as a sheet of paper laid out in world metres: sea, land and woods
## under, then roads, blocks, parks and houses. The minimap and the phone's map each lay
## one out and only move, turn and scale it (`aim`), which costs nothing: it is drawn once.
##
## The land is a picture of heights, not of colours, so the coast is found in the shader
## and is a smooth line at any scale. Everything else is one mesh. A road in it is its
## middle line; the shader gives it its width, so it can be kept wide enough to see on the
## whole island and its edges soft at any scale.

const WorkedOut := preload("res://core/worked_out.gd")
const ROAD := Color("b3bbb9")
const EDGE := Color("2f3b40")
const BLOCK := Color("98a3a3")
const BUILDING := Color("6d7a80")
const YARD := Color("6a8069")
const PARK := Color("4f7a57")
const PATH := Color("6d9170")
const PIER := Color("b59a72")
const RAIL := Color("3b3440")
const SLEEPER := Color("e8e2d4")
const SAND := Color("b9aa84")

## How a vertex is drawn, kept in its colour's alpha (see the shader).
enum Stroke { ROAD_EDGE = 1, ROAD = 2, PIER_EDGE = 3, PIER = 4, FILL = 10 }

## Everything outside `window` (x, y, width, height on the canvas) is cut off, its corners
## round: with corners of half its size it is a disc.
const CUT := """
uniform vec4 window = vec4(-100000.0, -100000.0, 200000.0, 200000.0);
uniform float corner = 0.0;
varying vec2 at;
float cut(vec2 point) {
	vec2 middle = window.zw * 0.5;
	vec2 out_by = abs(point - window.xy - middle) - middle + corner;
	return clamp(0.5 - (length(max(out_by, 0.0)) + min(max(out_by.x, out_by.y), 0.0) - corner), 0.0, 1.0);
}
"""
const LAND := """shader_type canvas_item;
uniform float light = 1.0;
""" + CUT + """
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy; }
void fragment() {
	vec3 ground = texture(TEXTURE, UV).rgb;
	float up = (ground.r - 0.5) * 32.0;
	float line = max(fwidth(up), 0.02);
	float dry = smoothstep(-line, line, up);
	vec3 sea = mix(vec3(0.098, 0.227, 0.294), vec3(0.173, 0.384, 0.447), smoothstep(-14.0, -0.5, up));
	vec3 land = mix(vec3(0.337, 0.431, 0.373), vec3(0.259, 0.376, 0.314), smoothstep(0.42, 0.58, ground.g));
	land = mix(vec3(0.612, 0.580, 0.471), land, smoothstep(0.25, 0.9, up));
	land *= 1.0 + (ground.b - 0.5) * 0.9;
	COLOR = vec4(mix(sea, land, dry) * light, cut(at));
}
"""
const DRAWN := """shader_type canvas_item;
uniform float zoom = 1.0;
uniform float light = 1.0;
""" + CUT + """
varying vec2 side;
varying float wide;
varying float reach;
void vertex() {
	float stroke = floor(COLOR.a * 10.0 + 0.5);
	wide = 0.0;
	if (stroke < 2.5) { wide = max(4.7, 1.1 / zoom); }
	else if (stroke < 4.5) { wide = max(2.6, 0.7 / zoom); }
	if (stroke == 1.0 || stroke == 3.0) { wide += 1.3 / zoom; }
	reach = stroke > 9.5 ? 1.4 / zoom : wide + 1.0 / zoom;
	side = UV;
	VERTEX += UV * reach;
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}
void fragment() {
	float out_by = length(side);
	float ink = 1.0 - out_by;
	if (wide > 0.0) {
		float from_middle = out_by * reach;
		ink = (wide - from_middle) / max(fwidth(from_middle), 0.0001) + 0.5;
	}
	COLOR = vec4(COLOR.rgb * light, clamp(ink, 0.0, 1.0) * cut(at));
}
"""
## Lines and shapes someone else draws in a window (the way on the minimap).
const CUT_ONLY := "shader_type canvas_item;\n" + CUT + """
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy; }
void fragment() { COLOR.a *= cut(at); }
"""

## What stands on the land is drawn by squares this wide (m): a window on a street shows one
## to four of them, not the houses of the whole island.
const SQUARE := 400.0
## Points of the railway to a light dash on it, and to a dark one.
const DASH := 4

static var _shaders: Dictionary = {}

var _land: Node2D
var _drawn: Node2D
var _picture: Texture2D
## The window on the canvas it is cut to: what lies in no part of it is not drawn.
var _window := Rect2(-1e5, -1e5, 2e5, 2e5)
var _rect := Rect2()
## What the shaders were told last.
var _zoom := 1.0
var _light := 1.0


static func material_of(code: String) -> ShaderMaterial:
	if not _shaders.has(code):
		var shader := Shader.new()
		shader.code = code
		_shaders[code] = shader
	var made := ShaderMaterial.new()
	made.shader = _shaders[code]
	return made


func _init() -> void:
	_land = Node2D.new()
	_land.material = material_of(LAND)
	_land.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_land.draw.connect(func() -> void:
		if _picture:
			_land.draw_texture_rect(_picture, _rect, false))
	add_child(_land)
	_drawn = Node2D.new()
	_drawn.material = material_of(DRAWN)
	add_child(_drawn)


## The land's picture and where it lies; again when a sharper one is ready.
func lay_land(picture: Texture2D, rect: Rect2) -> void:
	_picture = picture
	_rect = rect
	_land.queue_redraw()


## What `drawing` made: each piece a draw of its own, in that order.
func lay_drawn(pieces: Array[ArrayMesh]) -> void:
	for piece in pieces:
		var item := Node2D.new()
		item.use_parent_material = true
		item.draw.connect(func() -> void: item.draw_mesh(piece, null))
		var box := piece.get_aabb()
		item.set_meta("rect", Rect2(box.position.x, box.position.y, box.size.x, box.size.y).grow(8.0))
		_drawn.add_child(item)


## Puts the world's point `middle` (x, z) at `spot` of the canvas item it is in, `zoom` px
## to the metre, turned by `yaw`.
func aim(middle: Vector2, spot: Vector2, zoom: float, yaw := 0.0) -> void:
	transform = Transform2D(yaw, Vector2.ONE * zoom, 0.0, spot - (middle * zoom).rotated(yaw))
	if zoom != _zoom:
		_zoom = zoom
		_drawn.material.set_shader_parameter("zoom", zoom)
	_show_in_window()


## Cuts the sheet to a window (on the canvas).
func cut_to(window: Rect2, corner: float) -> void:
	for item: Node2D in [_land, _drawn]:
		cut(item.material, window, corner)
	_window = window
	_show_in_window()


func _show_in_window() -> void:
	var onto := get_global_transform()
	for item: Node2D in _drawn.get_children():
		item.visible = _window.intersects(onto * (item.get_meta("rect") as Rect2))


static func cut(material_: ShaderMaterial, window: Rect2, corner: float) -> void:
	material_.set_shader_parameter("window", Vector4(window.position.x, window.position.y, window.size.x, window.size.y))
	material_.set_shader_parameter("corner", corner)


## 1 by day; less at night, so the map does not glare.
func light(amount: float) -> void:
	if amount == _light:
		return
	_light = amount
	for item: Node2D in [_land, _drawn]:
		item.material.set_shader_parameter("light", amount)


## The same as land_picture(), looked up where it was worked out before (core/worked_out.gd).
static func land_kept(gen: RefCounted, resolution: int) -> Image:
	var kept: Dictionary = WorkedOut.of(&"map", hash([gen.about, resolution]), func() -> Dictionary:
		var made := land_picture(gen, resolution)
		made.clear_mipmaps()
		return {"land": made.save_png_to_buffer(), "depths": (made.get_meta("depths") as Image).save_png_to_buffer()})
	var image := Image.new()
	image.load_png_from_buffer(kept["land"])
	image.convert(Image.FORMAT_RGB8)
	image.generate_mipmaps()
	var depths := Image.new()
	depths.load_png_from_buffer(kept["depths"])
	depths.convert(Image.FORMAT_L8)
	image.set_meta("depths", depths)
	return image


## The picture of the land: how high it is over the sea (red, 32 m from black to white,
## the shore in the middle), how much woods (green), and its slope to the light (blue).
## Its "depths" meta is a second picture, for the sea (core/water.gd): black on land, white
## DEPTH_RANGE down, and the square root in between: finest where it is shallow.
static func land_picture(gen: RefCounted, resolution: int) -> Image:
	var data := PackedByteArray()
	data.resize(resolution * resolution * 3)
	var depths := PackedByteArray()
	depths.resize(resolution * resolution)
	var step: float = gen.size / resolution
	var corner: Vector2 = gen.origin - Vector2.ONE * (gen.size * 0.5 - step * 0.5)
	var i := 0
	for row in resolution:
		var z := corner.y + row * step
		var before: float = gen.height(corner.x - step, z)
		for column in resolution:
			var x := corner.x + column * step
			var h: float = gen.height(x, z)
			var up: float = h - gen.sea_level
			if up < 0.0:
				depths[row * resolution + column] = int(sqrt(minf(-up / gen.DEPTH_RANGE, 1.0)) * 255.0)
			data[i] = clampi(roundi(127.5 + up * 7.97), 0, 255)
			data[i + 1] = 0
			data[i + 2] = 128
			if up > -1.0:
				data[i + 1] = clampi(roundi(127.5 + (gen._forest.get_noise_2d(x, z) - 0.12) * 900.0), 0, 255)
				data[i + 2] = clampi(roundi(127.5 + (h - before) / step * 150.0), 0, 255)
			before = h
			i += 3
	var image := Image.create_from_data(resolution, resolution, false, Image.FORMAT_RGB8, data)
	image.generate_mipmaps()
	image.set_meta("depths", Image.create_from_data(resolution, resolution, false, Image.FORMAT_L8, depths))
	return image


## Everything drawn on the land: the roads and the asphalt of the city, then what stands on
## them, a mesh for each SQUARE there is something in.
## roads: [{line}] between towns. blocks, parks: Rect2 in the city, whose streets are
## what is left of `city`; or `lots` (core/city_lots.gd) of a city too big for that. rails: the railway, a dark line
## with light dashes on it. houses: [{corners}] out of town. pier: its two ends, or none.
static func drawing(roads: Array[Dictionary], city: Rect2, blocks: Array[Rect2], parks: Array, houses: Array[Dictionary], pier: PackedVector2Array, lots: RefCounted = null, rails := PackedVector2Array()) -> Array[ArrayMesh]:
	var ground := Pen.new()
	var pen := ground
	if pier.size() > 1:
		pen.stroke(pier, Stroke.PIER_EDGE, EDGE)
		pen.stroke(pier, Stroke.PIER, PIER)
	for one in roads:
		pen.stroke(one["line"], Stroke.ROAD_EDGE, EDGE)
	if lots:
		_ground_of(pen, lots.plan)
	elif city.has_area():
		pen.box(city.grow(1.4), 7.0, EDGE)
		pen.box(city, 6.0, ROAD)
	for one in roads:
		pen.stroke(one["line"], Stroke.ROAD, ROAD)
	if rails.size() > 1:
		pen.stroke(rails, Stroke.PIER_EDGE, RAIL)
		for k in range(0, rails.size() - 2, DASH * 2):
			pen.stroke(rails.slice(k, k + DASH + 1), Stroke.PIER, SLEEPER, false)
	var squares := {}
	if lots:
		for b: Dictionary in lots.by_number:
			_block_of(_pen_at(squares, b["quad"][0]), b)
		parks = []
	for block in blocks:
		_block(_pen_at(squares, block.position), block)
	for park: Rect2 in parks:
		pen = _pen_at(squares, park.position)
		pen.box(park.grow(1.0), 4.0, PARK)
		var middle := park.get_center()
		pen.box(Rect2(middle.x - 1.0, park.position.y, 2.0, park.size.y), 0.9, PATH)
		pen.box(Rect2(park.position.x, middle.y - 1.0, park.size.x, 2.0), 0.9, PATH)
		pen.disc(middle, 5.0, PATH)
	for house in houses:
		var c: Array = house["corners"]
		_pen_at(squares, c[0]).fill(PackedVector2Array([c[0], c[1], c[3], c[2]]), BUILDING)
	var pieces: Array[ArrayMesh] = []
	for one: Pen in [ground] + squares.values():
		var piece := one.mesh()
		if piece.get_surface_count() > 0:
			pieces.append(piece)
	return pieces


static func _pen_at(squares: Dictionary, at: Vector2) -> Pen:
	var square := Vector2i((at / SQUARE).floor())
	if not squares.has(square):
		squares[square] = Pen.new()
	return squares[square]


## The asphalt of a city whose streets bend.
static func _ground_of(pen: Pen, plan: RefCounted) -> void:
	for how: Array in [[1.4, EDGE], [0.0, ROAD]]:
		for x in plan.across:
			for z in plan.down:
				var out: float = -how[0]
				pen.fill(plan.inset(plan.cell_ground(plan.first + Vector2i(x, z)), out, out, out, out), how[1])


## A block of such a city: its pavement, then a park, a shore, a row of houses round a yard
## or what else is big enough to know it by from above.
static func _block_of(pen: Pen, b: Dictionary) -> void:
	var inner: PackedVector2Array = b["inner"]
	match String(b["mode"]):
		"shore":
			pen.fill(b["quad"], {"beach": SAND, "verge": PARK}.get(b["shore"], BLOCK))
			return
		"park", "field":
			pen.fill(b["quad"], BLOCK)
			pen.fill(inner, PARK)
			var middle := (inner[0] + inner[1] + inner[2] + inner[3]) * 0.25
			if b["mode"] == "park":
				for k in 2:
					pen.stroke(PackedVector2Array([inner[k].lerp(inner[k + 1], 0.5), inner[k + 2].lerp(inner[(k + 3) % 4], 0.5)]), Stroke.PIER, PATH)
				pen.disc(middle, 9.0, PATH)
			return
	pen.fill(b["quad"], BLOCK)
	var tone := BUILDING.lightened(0.02 * (int(b["number"]) % 6))
	if b["mode"] == "rows":
		pen.fill(inner, tone)
		pen.fill(_shrunk(inner, 0.68), YARD)
	elif b["mode"] in ["villas", "slabs"]:
		pen.fill(inner, YARD)
	for lot: Dictionary in b["lots"]:
		if lot["kind"] in ["shop", "hall", "containers"] or (b["mode"] == "rows" and lot["kind"] != "tower"):
			continue
		var at: Transform3D = lot["at"]
		var half: float = lot["w"] * 0.5
		var deep: float = lot["d"]
		var back := 0.0
		if lot["kind"] == "villa":
			half *= 0.62
			back = 4.0
			deep = 12.0
		elif lot["kind"] in ["spire", "wheel", "lighthouse", "chimney"]:
			back = -deep * 0.5
			deep = deep * 0.5
		var ring := PackedVector2Array()
		for p: Vector3 in [Vector3(-half, 0, back), Vector3(half, 0, back), Vector3(half, 0, deep), Vector3(-half, 0, deep)]:
			var on := at * p
			ring.append(Vector2(on.x, on.z))
		pen.fill(ring, tone.lightened(0.08) if lot["kind"] == "tower" else tone)


## The same piece of ground, each corner drawn in toward the middle by a share.
static func _shrunk(q: PackedVector2Array, by: float) -> PackedVector2Array:
	var middle := (q[0] + q[1] + q[2] + q[3]) * 0.25
	return PackedVector2Array([q[0].lerp(middle, by), q[1].lerp(middle, by), q[2].lerp(middle, by), q[3].lerp(middle, by)])


## A block of the city: houses along its four streets, some wider and deeper than others,
## and the green yards behind them, here and there open to the street. (Its own dice, so
## a block looks the same every time and the city's are left alone.)
static func _block(pen: Pen, block: Rect2) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(Vector2i(block.position))
	pen.box(block, 5.0, BLOCK)
	var lots := block.grow(-2.6)
	pen.box(lots, 2.0, YARD)
	var deep := lots.size.x * 0.36
	var turned := dice.randf() < 0.5
	for side in 4:
		# (Two rows from corner to corner, across or down, then the other two between them.)
		var beside := side > 1
		var from := deep + 0.5 if beside else 0.0
		var end := lots.size.x - from
		var open := beside and dice.randf() < 0.4
		while from < end - 1.0:
			var wide := dice.randf_range(0.18, 0.34) * lots.size.x
			if end - from - wide < 0.18 * lots.size.x:
				wide = end - from
			var depth := deep * dice.randf_range(0.6, 1.0)
			var tone := BUILDING.lightened(dice.randf_range(0.0, 0.14))
			if not open:
				var back := 0.0 if side % 2 == 0 else lots.size.x - depth
				var house := Rect2(from, back, wide - 0.5, depth)
				if beside != turned:
					house = Rect2(back, from, depth, wide - 0.5)
				house.position += lots.position
				pen.fill(PackedVector2Array([house.position, Vector2(house.end.x, house.position.y), house.end, Vector2(house.position.x, house.end.y)]), tone)
			open = false
			from += wide


## Puts shapes in the mesh. A vertex is where it is in the world; its UV is which way the
## shader moves it out, for the width of a line or the soft edge of a shape.
class Pen:
	var _points := PackedVector3Array()
	var _outward := PackedVector2Array()
	var _colors := PackedColorArray()
	var _indices := PackedInt32Array()

	func _put(at: Vector2, outward: Vector2, color: Color, stroke: Stroke) -> void:
		_points.append(Vector3(at.x, at.y, 0))
		_outward.append(outward)
		_colors.append(Color(color, stroke / 10.0))

	func stroke(line: PackedVector2Array, how: Stroke, color: Color, round_ends := true) -> void:
		var first := _points.size()
		var last := line.size() - 1
		for k in line.size():
			var along := (line[mini(k + 1, last)] - line[maxi(k - 1, 0)]).normalized()
			_put(line[k], along.orthogonal(), color, how)
			_put(line[k], -along.orthogonal(), color, how)
			if k > 0:
				var i := first + k * 2
				_indices.append_array(PackedInt32Array([i - 2, i - 1, i, i - 1, i + 1, i]))
		if not round_ends:
			return
		# Round ends: discs the shader opens.
		for end in [line[0], line[last]]:
			var middle := _points.size()
			_put(end, Vector2.ZERO, color, how)
			for k in 16:
				_put(end, Vector2.RIGHT.rotated(TAU * k / 16.0), color, how)
				_indices.append_array(PackedInt32Array([middle, middle + 1 + k, middle + 1 + (k + 1) % 16]))

	func fill(ring: PackedVector2Array, color: Color) -> void:
		var count := ring.size()
		var first := _points.size()
		var area := 0.0
		for k in count:
			area += ring[k].cross(ring[(k + 1) % count])
		for k in count:
			_put(ring[k], Vector2.ZERO, color, Stroke.FILL)
			if k > 1:
				_indices.append_array(PackedInt32Array([first, first + k - 1, first + k]))
		for k in count:
			var out := ((ring[k] - ring[k - 1]).normalized().orthogonal() + (ring[(k + 1) % count] - ring[k]).normalized().orthogonal()).normalized()
			_put(ring[k], out * signf(area), color, Stroke.FILL)
			var next := (k + 1) % count
			_indices.append_array(PackedInt32Array([first + k, first + next, first + count + next, first + k, first + count + next, first + count + k]))

	func box(rect: Rect2, corner: float, color: Color) -> void:
		var inner := rect.grow(-corner)
		var ring := PackedVector2Array()
		var middles := [inner.end, Vector2(inner.position.x, inner.end.y), inner.position, Vector2(inner.end.x, inner.position.y)]
		for side in 4:
			for k in 5:
				ring.append(middles[side] + Vector2(corner, 0).rotated(PI * 0.5 * (side + k / 4.0)))
		fill(ring, color)

	func disc(center: Vector2, radius: float, color: Color) -> void:
		var ring := PackedVector2Array()
		for k in 24:
			ring.append(center + Vector2(radius, 0).rotated(TAU * k / 24.0))
		fill(ring, color)

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _points
		arrays[Mesh.ARRAY_TEX_UV] = _outward
		arrays[Mesh.ARRAY_COLOR] = _colors
		arrays[Mesh.ARRAY_INDEX] = _indices
		var made := ArrayMesh.new()
		if not _points.is_empty():
			made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return made
