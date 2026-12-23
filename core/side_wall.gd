extends RefCounted
## The side of a building above its lower neighbour: left bare, a street is a row of blank
## slabs. Each gets one of a few treatments (region "city.buildings.side_walls"), chosen by
## where it is: "windows", "mural", "creeper" or "bands".

const CityShapes := preload("res://core/city_shapes.gd")
const Facade := preload("res://core/facade.gd")
const Shophouse := preload("res://core/shophouse.gd")
const MAIN := 0
const FINE := 1

const FRAME := Color("f0efe9")
const GLASS := Color("4f7288")
const DARK_ROOM := Color("0a0a12")
## Layers of paint this far apart, or they flicker from afar.
const LIFT := 0.05

const PAINTS := [
	[Color("f7c59f"), Color("ef6f6c"), Color("2ec4b6"), Color("ffe8b6"), Color("35506b")],
	[Color("ffd9e8"), Color("f15bb5"), Color("00a6c0"), Color("fee440"), Color("5b4b9a")],
	[Color("cfe8e4"), Color("ff9f1c"), Color("1f7a8c"), Color("fdf0d5"), Color("e4572e")],
]


## face: the side as a face; it shows from y0 up to y1.
static func dress(face: Facade, y0: float, y1: float, treatments: Array, wall: Color, accent: Color, own: RandomNumberGenerator) -> void:
	var tall := y1 - y0
	var what := String(treatments[own.randi() % treatments.size()])
	if what == "mural" and tall < 3.0:
		what = "bands"
	match what:
		"mural":
			if own.randf() < 0.5:
				_sun_and_sea(face, y0, y1, PAINTS[own.randi() % PAINTS.size()], own)
			else:
				_tiles(face, y0, y1, PAINTS[own.randi() % PAINTS.size()], own)
		"creeper":
			_creeper(face, y0, y1, own)
			_windows(face, y0, y1, own, 2)
		"bands":
			for k in 3:
				var y := y1 - 0.5 - k * 0.42
				face.pane(0.0, face.length, y, y + 0.22, -LIFT, accent.lerp(wall, k * 0.25))
			_windows(face, y0, y1 - 1.3, own, 3)
			_pipe(face, y0, y1)
		_:
			_windows(face, y0, y1, own, 3)
			_pipe(face, y0, y1)


static func _windows(face: Facade, y0: float, y1: float, own: RandomNumberGenerator, across: int) -> void:
	for f in 6:
		var y := f * 3.5 + 1.1
		if y < y0 + 0.4 or y + 1.5 > y1:
			continue
		for k in across:
			var x := face.length * (k + 0.5) / across
			var glow: Color = Shophouse.LIT[0] if own.randf() < 0.35 else DARK_ROOM
			face.box(x - 0.6, x + 0.6, y - 0.08, y + 1.38, -LIFT, 0.0, FRAME)
			face.pane(x - 0.52, x + 0.52, y, y + 1.3, -LIFT * 2.0, GLASS, "window", MAIN, glow)
			face.box(x - 0.7, x + 0.7, y - 0.16, y - 0.06, -0.2, 0.0, FRAME, "paint", FINE)


static func _pipe(face: Facade, y0: float, y1: float) -> void:
	face.box(face.length - 0.9, face.length - 0.8, y0, y1, -0.12, -0.02, Color("8d9297"), "plastic", FINE)


## Leaves up from the foot of the wall, wide below and wandering as they climb.
static func _creeper(face: Facade, y0: float, y1: float, own: RandomNumberGenerator) -> void:
	var tall := minf(y1 - y0 - 0.3, 8.0)
	var x := own.randf_range(3.0, face.length - 3.0)
	for k in 4:
		var share := k / 3.0
		var wide := lerpf(5.2, 1.6, share) * own.randf_range(0.85, 1.1)
		var kind := own.randi() % 4
		var leaves := CityShapes.keep(["crown", kind], func() -> Array: return CityShapes.crown(kind, Color("2c5a2a"), Color("6da545")))
		var at := face.at(clampf(x, wide * 0.5, face.length - wide * 0.5), y0 + tall * (0.12 + share * 0.76), -0.02)
		face.kit.put(leaves, at * Transform3D(Basis(Vector3.FORWARD, own.randf_range(-0.5, 0.5)) * Basis.from_scale(Vector3(wide, tall * 0.5, 0.55)), Vector3.ZERO), Color.WHITE, "foliage")
		x += own.randf_range(-1.1, 1.1)


static func _shape(face: Facade, points: PackedVector2Array, z: float, color: Color) -> void:
	var sheet := CityShapes.Sheet.new()
	var parts := Geometry2D.triangulate_polygon(points)
	for i in range(0, parts.size(), 3):
		var corner: Array[Vector3] = []
		for j in 3:
			corner.append(Vector3(points[parts[i + j]].x, points[parts[i + j]].y, z))
		sheet.triangle(corner[0], corner[1], corner[2], Vector3.FORWARD)
	if not sheet.v.is_empty():
		face.kit.put(sheet.shape(), face.frame, color)


static func _slice(middle: Vector2, radius: float, from: float, to: float, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in steps + 1:
		out.append(middle + Vector2.from_angle(lerpf(from, to, float(k) / steps)) * radius)
	return out


## A low sun cut into bars over a few rolling waves.
static func _sun_and_sea(face: Facade, y0: float, y1: float, paint: Array, own: RandomNumberGenerator) -> void:
	var a := 0.5
	var b := face.length - 0.5
	y0 += 0.3
	y1 -= 0.35
	var tall := y1 - y0
	face.pane(a, b, y0, y1, -LIFT, paint[0])
	face.pane(a, b, y0 + tall * 0.72, y1, -LIFT * 1.6, paint[3])
	var r := minf(tall * 0.42, 3.2)
	var middle := Vector2(lerpf(a, b, own.randf_range(0.35, 0.65)), y0 + tall * 0.42)
	_shape(face, _slice(middle, r, 0.0, PI, 14), -LIFT * 2.2, paint[1])
	for k in 3:
		var y := middle.y + r * (0.12 + k * 0.2)
		var half := sqrt(maxf(r * r - (y - middle.y) * (y - middle.y), 0.0)) + 0.05
		face.pane(middle.x - half, middle.x + half, y, y + r * (0.07 - k * 0.015), -LIFT * 2.9, paint[0])
	for wave in 3:
		var top := y0 + tall * (0.46 - wave * 0.14)
		var points := PackedVector2Array([Vector2(a, y0), Vector2(b, y0)])
		for k in 15:
			var x := lerpf(b, a, k / 14.0)
			points.append(Vector2(x, top + sin(x * 1.1 + wave * 2.1) * tall * 0.045))
		_shape(face, points, -LIFT * (3.5 + wave), [paint[2], paint[4], paint[2].darkened(0.25)][wave])


## Squares, each with a quarter disc, a disc, a half or a slope in it.
static func _tiles(face: Facade, y0: float, y1: float, paint: Array, own: RandomNumberGenerator) -> void:
	var rows := maxi(2, roundi((y1 - y0 - 0.6) / 1.9))
	var side := (y1 - y0 - 0.6) / rows
	var across := int((face.length - 0.8) / side)
	var left := (face.length - across * side) * 0.5
	for i in across:
		for j in rows:
			var low := Vector2(left + i * side, y0 + 0.3 + j * side)
			var ground := own.randi() % 5
			var ink := (ground + 1 + own.randi() % 4) % 5
			face.pane(low.x, low.x + side, low.y, low.y + side, -LIFT, paint[ground])
			var turn := own.randi() % 4
			var corner: Vector2 = low + [Vector2(0, 0), Vector2(side, 0), Vector2(side, side), Vector2(0, side)][turn]
			var points: PackedVector2Array
			match own.randi() % 4:
				0:
					points = _slice(corner, side, turn * PI * 0.5, (turn + 1) * PI * 0.5, 7)
					points.append(corner)
				1:
					points = _slice(low + Vector2.ONE * side * 0.5, side * 0.38, 0.0, TAU * 13.0 / 14.0, 13)
				2:
					points = _slice(low + Vector2.ONE * side * 0.5, side * 0.5, turn * PI * 0.5, turn * PI * 0.5 + PI, 9)
				_:
					points = PackedVector2Array([low, low + Vector2(side, 0), low + Vector2(side if turn % 2 == 0 else 0.0, side)])
			_shape(face, points, -LIFT * 2.0, paint[ink])
