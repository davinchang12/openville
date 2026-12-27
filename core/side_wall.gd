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


## The ground floor of a big building where it has no front: a base of darker stone, joints between the
## slabs of the wall, and between them what such a floor has: shop windows, a way in under a small roof, a
## door for who works there, and what the machines behind it breathe through. The first bay is the one at
## the street.
static func ground_floor(face: Facade, tall: float, wall: Color, trim: Color, own: RandomNumberGenerator) -> void:
	var bays := maxi(2, roundi(face.length / 3.2))
	var wide := face.length / bays
	var frame := FRAME if wall.get_luminance() < 0.72 else wall.darkened(0.4)
	var dark := wall.darkened(0.34)
	face.box(0.0, face.length, 0.0, 0.42, -0.09, 0.0, dark)
	face.box(0.0, face.length, tall - 0.5, tall - 0.18, -0.12, 0.0, trim)
	for k in range(1, bays):
		face.bar("stud", k * wide - 0.03, k * wide + 0.03, 0.42, tall - 0.5, -0.02, 0.0, dark)
	face.bar("rail", 0.0, face.length, 3.0, 3.05, -0.02, 0.0, dark)
	var kinds: Array[String] = ["window"]
	for k in range(1, bays):
		kinds.append(["window", "window", "vent", "high"][own.randi() % 4])
	kinds[bays - 1 - own.randi() % mini(2, bays - 1)] = "door"
	if bays > 3:
		kinds[1 + own.randi() % (bays - 3)] = "way in"
	for k in bays:
		var x := (k + 0.5) * wide
		match kinds[k]:
			"window":
				var half := wide * 0.5 - 0.42
				face.box(x - half - 0.1, x + half + 0.1, 0.55, 2.85, -LIFT, 0.0, frame)
				face.pane(x - half, x + half, 0.65, 2.75, -LIFT * 2.0, GLASS, "window", MAIN, Shophouse.LIT[own.randi() % Shophouse.LIT.size()] if own.randf() < 0.6 else DARK_ROOM)
				face.bar("stud", x - 0.04, x + 0.04, 0.65, 2.75, -LIFT * 2.0 - 0.03, -LIFT * 2.0, frame)
			"high":
				face.box(x - 1.0, x + 1.0, 1.95, 2.85, -LIFT, 0.0, frame)
				face.pane(x - 0.92, x + 0.92, 2.03, 2.77, -LIFT * 2.0, GLASS, "window", MAIN, DARK_ROOM)
			"vent":
				face.box(x - 0.85, x + 0.85, 1.55, 2.75, -LIFT, 0.0, dark)
				face.pane(x - 0.77, x + 0.77, 1.63, 2.67, -LIFT * 1.6, Color("2f3437"))
				for row in 4:
					face.bar("rail", x - 0.77, x + 0.77, 1.72 + row * 0.25, 1.82 + row * 0.25, -LIFT * 2.4, -LIFT, dark.lightened(0.2))
			"door":
				face.box(x - 0.68, x + 0.68, 0.0, 2.3, -0.12, 0.0, dark)
				face.box(x - 0.56, x + 0.56, 0.05, 2.18, -0.16, 0.0, trim.darkened(0.42))
				face.box(x - 0.8, x + 0.8, 2.42, 2.52, -0.65, 0.0, trim)
				face.bar("rail", x + 0.3, x + 0.42, 1.02, 1.08, -0.22, -0.16, FRAME)
			"way in":
				face.box(x - 1.15, x + 1.15, 0.0, 2.65, -0.12, 0.0, trim)
				face.pane(x - 1.0, x + 1.0, 0.08, 2.5, -0.16, GLASS, "window", MAIN, Shophouse.LIT[0])
				face.bar("stud", x - 0.05, x + 0.05, 0.08, 2.5, -0.2, -0.16, trim.darkened(0.5))
				face.box(x - 1.45, x + 1.45, 2.78, 2.94, -1.1, 0.0, trim)


static func _windows(face: Facade, y0: float, y1: float, own: RandomNumberGenerator, across: int) -> void:
	for f in 6:
		var y := f * 3.5 + 1.1
		if y < y0 + 0.4 or y + 1.5 > y1:
			continue
		for k in across:
			var x := face.length * (k + 0.5) / across
			var glow: Color = Shophouse.LIT[0] if own.randf() < 0.35 else DARK_ROOM
			face.pane(x - 0.6, x + 0.6, y - 0.08, y + 1.38, -LIFT, FRAME)
			face.box(x - 0.6, x + 0.6, y - 0.08, y + 1.38, -LIFT, 0.0, FRAME, "paint", FINE)
			face.pane(x - 0.52, x + 0.52, y, y + 1.3, -LIFT * 2.0, GLASS, "window", MAIN, glow)
			face.box(x - 0.7, x + 0.7, y - 0.16, y - 0.06, -0.2, 0.0, FRAME, "paint", FINE)


static func _pipe(face: Facade, y0: float, y1: float) -> void:
	face.box(face.length - 0.9, face.length - 0.8, y0, y1, -0.12, -0.02, Color("8d9297"), "plastic", FINE)


static func _creeper(face: Facade, y0: float, y1: float, own: RandomNumberGenerator) -> void:
	var kind := own.randi() % 4
	var size := Vector3(own.randf_range(4.5, 6.5), minf((y1 - y0) * own.randf_range(0.75, 0.95), 9.0), 0.5)
	var x := own.randf_range(size.x * 0.6, face.length - size.x * 0.6)
	var on := face.at(x, y0, 0.0) * Transform3D(Basis.from_scale(size), Vector3.ZERO)
	for layer: int in [MAIN, FINE]:
		if face.kit.takes(layer):
			face.kit.put(CityShapes.keep(["ivy", kind, layer], _ivy.bind(kind, layer == FINE)), on, Color.WHITE, "foliage", layer)


## Its stems and half of its leaves, as green from down the street as with the others.
static func _ivy(kind: int, others: bool) -> Array:
	var all := CityShapes.ivy(kind, Color("2c5a2a"), Color("6da545"))
	var points := (all[0] as PackedVector3Array).size()
	var half := points / 12 * 6
	return all.map(func(one: Variant) -> Variant: return one.slice(half, points) if others else one.slice(0, half))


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
