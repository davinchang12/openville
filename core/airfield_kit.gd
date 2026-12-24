extends RefCounted
## What an airfield is built of, each put on a yard (core/yard.gd) at a place on it: the
## runway with its marks and lamps, a hangar you can walk into, the tower, the clubhouse.

const Yard := preload("res://core/yard.gd")
const Shapes := preload("res://core/shapes.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")

const ASPHALT := Color("4c4e52")
const APRON := Color("8d8a83")
const WHITE := Color("f0efe8")
const AMBER := Color("d9a441")
const GLASS := Color("4f6f86")
const LAMP_EVERY := 28.0

const LAMP_WHITE := Color(1.7, 1.55, 1.1)
const LAMP_BLUE := Color(0.25, 0.5, 1.9)
const LAMP_GREEN := Color(0.3, 1.8, 0.6)
const LAMP_RED := Color(1.9, 0.25, 0.2)


## A paved strip: solid, and level with the yard's floor.
static func paved(yard: Yard, middle: Vector2, size: Vector2, color := ASPHALT) -> void:
	yard.slab(Vector3(size.x, 1.0, size.y), Vector3(middle.x, Yard.UP - 0.5, middle.y), color, "concrete")


static func stripe(yard: Yard, middle: Vector2, size: Vector2, color := WHITE) -> void:
	yard.block(Vector3(size.x, 0.012, size.y), Vector3(middle.x, Yard.UP + 0.006, middle.y), color)


## A runway along the yard's X, `z` its middle: its numbers are what a compass says there,
## in tens of degrees.
static func runway(yard: Yard, z: float, size: Vector2) -> void:
	paved(yard, Vector2(0, z), size)
	var half := size.x * 0.5
	for edge: float in [-1.0, 1.0]:
		stripe(yard, Vector2(0, z + edge * (size.y * 0.5 - 0.6)), Vector2(size.x, 0.3))
	var x := -half + 52.0
	while x < half - 50.0:
		stripe(yard, Vector2(x + 6.0, z), Vector2(12.0, 0.4))
		x += 24.0
	for end: float in [-1.0, 1.0]:
		for k in 8:
			stripe(yard, Vector2(end * (half - 8.0), z + (k - 3.5) * 2.2), Vector2(12.0, 1.1))
		for side: float in [-1.0, 1.0]:  # (where to aim for)
			stripe(yard, Vector2(end * (half - 92.0), z + side * 3.6), Vector2(18.0, 1.8))
			for k in 2:
				stripe(yard, Vector2(end * (half - 62.0 - k * 60.0), z + side * 6.4), Vector2(9.0, 0.7))
		var towards := yard.global_basis.x * -end if yard.is_inside_tree() else yard.basis.x * -end
		var tens := posmod(roundi(rad_to_deg(atan2(towards.x, -towards.z)) / 10.0), 36)
		number(yard, "%02d" % (36 if tens == 0 else tens), Vector2(end * (half - 27.0), z), PI * 0.5 * end, 9.0)
	x = -half
	while x <= half + 1.0:
		for side: float in [-1.0, 1.0]:
			lamp(yard, Vector2(x, z + side * (size.y * 0.5 + 0.9)), Color("f2ecd2"), LAMP_WHITE)
		x += (size.x) / roundf(size.x / LAMP_EVERY)
	for end: float in [-1.0, 1.0]:
		for k in 6:
			lamp(yard, Vector2(end * (half + 1.2), z + (k - 2.5) * 3.4), Color("9fd9ae"), LAMP_GREEN)


## A number lying on the ground, read from its foot.
static func number(yard: Yard, text: String, at: Vector2, turn: float, high: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 128
	label.pixel_size = high / 128.0
	label.modulate = WHITE
	label.outline_size = 0
	label.transform = Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -PI * 0.5), Vector3(at.x, Yard.UP + 0.03, at.y))
	label.visibility_range_end = 420.0
	yard.add_child(label)


static func lamp(yard: Yard, at: Vector2, color: Color, glow: Color) -> void:
	yard.batch.put(Shapes.rounded_box(Vector3(0.36, 0.38, 0.36), 0.14), Transform3D(Basis.IDENTITY, Vector3(at.x, 0.17, at.y)), color, "light", MeshBatcher.MAIN, glow)
	yard.light(Vector3(at.x, 0, at.y), Color(color, 0.5), 5.0)


## The yellow line a craft follows to where it stands, and the bar it stops at.
static func stand(yard: Yard, from: Vector2, to: Vector2) -> void:
	stripe(yard, (from + to) * 0.5, Vector2(maxf(0.22, absf(to.x - from.x)), maxf(0.22, absf(to.y - from.y))), AMBER)
	stripe(yard, to, Vector2(4.0, 0.22), AMBER)


## An arch from +X over to -X, fuller than a half circle, so that there is room at its sides.
static func _arc(half_wide: float, high: float, z: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for k in 21:
		var a := PI * k / 20.0
		ring.append(Vector3(cos(a) * half_wide, pow(maxf(sin(a), 0.0), 0.75) * high, z))
	return ring


## A hangar, open towards -Z: a shell of curved sheets on ribs, a wall with windows at its
## back, its sliding doors pushed aside, lamps under its roof. `at`: the middle of its floor.
static func hangar(yard: Yard, at: Vector3, wide: float, high: float, long: float, color: Color) -> void:
	# (Its curves close along the ground: a little under it, or the two floors would flicker.)
	var here := Transform3D(Basis.IDENTITY, at + Vector3.DOWN * 0.15)
	var half := wide * 0.5
	var front := -long * 0.5
	var outside: Array[PackedVector3Array] = [_arc(half, high, front), _arc(half, high, -front)]
	yard.batch.put(Shapes.loft(outside, false, true), here, color, "metal")
	var inside: Array[PackedVector3Array] = [_arc(half - 0.3, high - 0.3, -front - 0.2), _arc(half - 0.3, high - 0.3, front)]
	yard.batch.put(Shapes.loft(inside, false, false), here, Color("b9bdb8"), "paint")
	var rim: Array[PackedVector3Array] = [_arc(half - 0.3, high - 0.3, front), _arc(half, high, front)]
	yard.batch.put(Shapes.loft(rim, false, false), here, color.darkened(0.3), "metal")
	var z := front + 1.0
	while z < -front:
		var rib: Array[PackedVector3Array] = [_arc(half + 0.09, high + 0.09, z), _arc(half + 0.09, high + 0.09, z + 0.18)]
		yard.batch.put(Shapes.loft(rib, false, false), here, color.darkened(0.16), "metal")
		z += 2.6
	# Its back wall from within, with a row of windows; the ribs that carry the roof.
	var end_wall: Array[PackedVector3Array] = [_arc(half - 0.3, high - 0.3, -front - 0.35), _arc(half - 0.3, high - 0.3, -front - 0.25)]
	yard.batch.put(Shapes.loft(end_wall, true, false), here, Color("9aa19d"), "paint")
	for k in 5:
		yard.batch.put(Shapes.rounded_box(Vector3(wide * 0.13, 1.3, 0.12), 0.04), Transform3D(Basis.IDENTITY, at + Vector3((k - 2) * wide * 0.155, high * 0.5, -front - 0.42)), GLASS, "window", MeshBatcher.MAIN, Color(1.0, 0.82, 0.5))
	z = front + 3.0
	while z < -front - 1.0:
		var beam: Array[PackedVector3Array] = [_arc(half - 0.42, high - 0.42, z + 0.16), _arc(half - 0.42, high - 0.42, z)]
		yard.batch.put(Shapes.loft(beam, false, false), here, Color("7d8480"), "metal")
		for x: float in [-0.22, 0.22]:
			yard.batch.put(Shapes.rounded_box(Vector3(0.7, 0.16, 0.7), 0.07), Transform3D(Basis.IDENTITY, at + Vector3(x * wide, high * 0.86, z + 0.1)), Color("f4f1e2"), "light", MeshBatcher.MAIN, Color(1.9, 1.75, 1.35))
		z += 5.2
	# (It is light inside, and before its doors.)
	yard.light(at + Vector3(0, 0, front * 0.5), Color(1.0, 0.92, 0.72, 0.9), wide * 0.9)
	# The doors, two leaves either side, and the rail they run on.
	for side: float in [-1.0, 1.0]:
		for leaf in 2:
			var x := side * (half - 1.3 - leaf * 0.9)
			var tall := high * (0.55 + 0.14 * leaf)
			yard.block(Vector3(2.4, tall, 0.12), at + Vector3(x, tall * 0.5, front - 0.18 - leaf * 0.16), color.lightened(0.12), "metal")
			for bar in 3:
				yard.block(Vector3(2.3, 0.1, 0.18), at + Vector3(x, tall * (0.2 + bar * 0.3), front - 0.18 - leaf * 0.16), color.darkened(0.2), "metal")
	# Its walls stand, and its roof: you can walk in and fly over.
	for side: float in [-1.0, 1.0]:
		yard.solid(Vector3(0.5, high * 0.55, long), at + Vector3(side * (half - 0.2), high * 0.27, 0))
		yard.solid(Vector3(3.4, 0.5, 0.6), at + Vector3(side * (half - 1.8), 0.25, front - 0.3))
	yard.solid(Vector3(wide * 0.98, high * 0.7, 0.5), at + Vector3(0, high * 0.35, -front - 0.2))
	yard.solid(Vector3(wide * 0.92, 0.6, long), at + Vector3(0, high * 0.76, 0))
	yard.solid(Vector3(wide * 0.5, 0.6, long), at + Vector3(0, high * 0.95, 0))


## A shape turned on a lathe with flat sides: [height, radius] from the bottom up.
static func _turned(rows: Array, sides: int) -> Array:
	var rings: Array[PackedVector3Array] = []
	for row: Array in rows:
		var ring := PackedVector3Array()
		for k in sides:
			ring.append(Vector3(cos(TAU * k / sides) * row[1], row[0], -sin(TAU * k / sides) * row[1]))
		rings.append(ring)
	return Shapes.loft(rings)


## The tower: a slender shaft that widens to a room of glass, a balcony round it, a hat of a
## roof and a lamp on its mast.
static func tower(yard: Yard, foot: Vector3) -> void:
	var here := Transform3D(Basis.IDENTITY, foot)
	yard.batch.put(_turned([[0.0, 2.9], [0.4, 2.7], [2.5, 2.2], [6.0, 1.95], [9.0, 1.95], [10.4, 2.3], [11.3, 3.1], [11.7, 3.5]], 24), here, Color("e6e1d2"), "concrete")
	yard.batch.put(_turned([[11.7, 4.3], [11.78, 4.36], [11.92, 4.36], [12.0, 4.3]], 24), here, Color("c9c4b4"), "concrete")
	yard.batch.put(_turned([[12.0, 2.9], [12.9, 3.0]], 24), here, Color("e6e1d2"), "paint")
	yard.batch.put(_turned([[12.9, 2.95], [14.9, 3.5]], 24), here, GLASS, "window", MeshBatcher.MAIN, Color(0.75, 0.95, 0.75))
	yard.batch.put(_turned([[14.85, 3.95], [14.95, 4.15], [15.15, 4.15], [15.45, 3.5], [15.7, 2.2], [15.8, 0.2]], 24), here, Color("b5442f"), "metal")
	for k in 12:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 12.0)
		yard.pole(foot + way * 2.97 + Vector3(0, 12.9, 0), foot + way * 3.53 + Vector3(0, 14.9, 0), 0.09, Color("e6e1d2"))
		yard.pole(foot + way * 4.2 + Vector3(0, 12.0, 0), foot + way * 4.2 + Vector3(0, 12.95, 0), 0.05, Color("7b8187"))
		var next := Vector3.RIGHT.rotated(Vector3.UP, TAU * (k + 1) / 12.0)
		yard.pole(foot + way * 4.2 + Vector3(0, 12.95, 0), foot + next * 4.2 + Vector3(0, 12.95, 0), 0.05, Color("7b8187"))
	for level in 3:
		yard.batch.put(Shapes.rounded_box(Vector3(0.7, 1.1, 0.2), 0.06), Transform3D(Basis.IDENTITY, foot + Vector3(0, 3.6 + level * 2.6, -2.12 + level * 0.09)), GLASS, "window", MeshBatcher.MAIN, Color(0.95, 0.8, 0.5))
	yard.rounded(Vector3(1.2, 2.2, 0.3), 0.05, foot + Vector3(0, 1.1, -2.5), Color("1f5f5b"))
	yard.pole(foot + Vector3(0, 15.6, 0), foot + Vector3(0, 19.2, 0), 0.1, Color("e6e1d2"))
	yard.pole(foot + Vector3(1.4, 15.5, 0), foot + Vector3(1.4, 17.4, 0), 0.05, Color("7b8187"))
	yard.batch.put(Shapes.rounded_box(Vector3(0.34, 0.4, 0.34), 0.15), Transform3D(Basis.IDENTITY, foot + Vector3(0, 19.3, 0)), Color("d06a5a"), "light", MeshBatcher.MAIN, LAMP_RED)
	yard.solid(Vector3(4.4, 12.0, 4.4), foot + Vector3(0, 6.0, 0))
	yard.solid(Vector3(8.0, 0.3, 8.0), foot + Vector3(0, 11.85, 0))
	yard.solid(Vector3(6.0, 3.6, 6.0), foot + Vector3(0, 13.9, 0))


## The clubhouse: low, a roof like a wing over it, all glass towards the field (-Z).
static func clubhouse(yard: Yard, at: Vector3) -> void:
	yard.rounded(Vector3(15.0, 3.3, 7.0), 0.2, at + Vector3(0, 1.65, 0), Color("ece5d3"))
	yard.solid(Vector3(15.0, 3.6, 7.0), at + Vector3(0, 1.8, 0))
	for k in 4:
		yard.batch.put(Shapes.rounded_box(Vector3(2.1, 1.9, 0.14), 0.05), Transform3D(Basis.IDENTITY, at + Vector3(-6.0 + k * 2.4, 1.75, -3.5)), GLASS, "window", MeshBatcher.MAIN, Color(1.05, 0.85, 0.5))
	yard.block(Vector3(1.1, 2.2, 0.14), at + Vector3(3.8, 1.1, -3.5), Color("1f5f5b"))
	for k in 3:
		yard.batch.put(Shapes.rounded_box(Vector3(1.8, 1.2, 0.14), 0.05), Transform3D(Basis.IDENTITY, at + Vector3(-4.6 + k * 3.4, 1.9, 3.5)), GLASS, "window", MeshBatcher.MAIN, Color(1.0, 0.8, 0.5))
	# The roof: thick ahead and thin behind, as a wing is, out over the terrace.
	var roof: Array[PackedVector3Array] = []
	for x: float in [-8.6, -8.3, 8.3, 8.6]:
		var end := absf(x) > 8.4
		var ring := PackedVector3Array()
		for k in 20:
			var a := TAU * k / 20.0
			var thick := (0.12 if end else 0.34) * (1.0 + 0.6 * cos(a))
			ring.append(Vector3(x, 3.75 + sin(a) * thick + (0.25 if sin(a) > 0.0 else 0.0) * sin(a), 0.2 - cos(a) * (6.0 if not end else 5.7)))
		roof.append(ring)
	yard.batch.put(Shapes.loft(roof), Transform3D(Basis.IDENTITY, at), Color("2f7f86"), "metal")
	for x: float in [-7.4, -2.5, 2.5, 7.4]:
		yard.pole(at + Vector3(x, 0, -5.2), at + Vector3(x, 3.6, -5.2), 0.14, Color("e6e1d2"))
	yard.block(Vector3(16.0, 0.02, 2.6), at + Vector3(0, 0.012, -4.8), Color("a9774d"), "wood")
	# A bench to watch from.
	yard.block(Vector3(2.4, 0.07, 0.42), at + Vector3(-4.6, 0.46, -4.4), Color("a9774d"), "wood")
	yard.block(Vector3(2.4, 0.36, 0.06), at + Vector3(-4.6, 0.82, -4.2), Color("a9774d"), "wood")
	for x: float in [-5.5, -3.7]:
		yard.block(Vector3(0.08, 0.44, 0.4), at + Vector3(x, 0.22, -4.4), Color("3c4146"), "metal")


## Down a slope to the water, and a float at its end to moor at. From the yard's edge at
## `from`, towards -Z; `deep`: how far under the yard the water is.
static func jetty(yard: Yard, from: Vector3, long: float, deep: float) -> void:
	var wood := Color("9a7c58")
	var foot := from + Vector3(0, 0.05 - deep, -long * 0.55)
	var way := foot - from
	var ramp := Basis.looking_at(way, Vector3.UP)
	yard.batch.put(MeshBatcher.unit_arrays("box"), Transform3D(ramp * Basis.from_scale(Vector3(3.0, 0.2, way.length())), (from + foot) * 0.5 - Vector3(0, 0.04, 0)), wood, "wood")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 0.4, way.length() + 0.6)
	shape.shape = box
	shape.transform = Transform3D(ramp, (from + foot) * 0.5 - Vector3(0, 0.14, 0))
	yard.body.add_child(shape)
	var float_long := long * 0.45
	yard.slab(Vector3(4.0, 0.7, float_long), foot + Vector3(0, -0.3, -float_long * 0.5), wood.lightened(0.08), "wood")
	for z: float in [-0.8, -float_long + 0.8]:
		for x: float in [-2.2, 2.2]:
			yard.pole(foot + Vector3(x, -4.0, z), foot + Vector3(x, 1.5, z), 0.26, wood.darkened(0.25), "wood")
	for side: float in [-1.4, 1.4]:
		for k in 4:
			var post := from.lerp(foot, k / 3.0) + Vector3(side, 0, 0)
			yard.pole(post, post + Vector3(0, 1.0, 0), 0.08, wood.darkened(0.2), "wood")
		yard.pole(from + Vector3(side, 1.0, 0), foot + Vector3(side, 1.0, 0), 0.07, wood.darkened(0.2), "wood")
	yard.batch.put(Shapes.rounded_box(Vector3(0.24, 0.5, 0.24), 0.1), Transform3D(Basis.IDENTITY, foot + Vector3(1.7, 0.3, -float_long + 0.5)), Color("f2ecd2"), "light", MeshBatcher.MAIN, LAMP_WHITE)


## A bridge that was given up half built: two towers in the water, the deck between them on
## its cables, and at either end the stump of what should have come next. `middle`: of the
## span, its underside; it runs along Z, `open` between the towers; `sea`: how high that is.
static func unfinished_bridge(yard: Yard, middle: Vector3, open: float, sea: float) -> void:
	var gray := Color("a9a59a")
	var rust := Color("8a4b32")
	var reach := open * 0.5 + 3.0
	var ends := reach + 36.0
	var bed := sea - 9.0
	yard.slab(Vector3(9.0, 1.3, ends * 2.0), middle + Vector3(0, 0.65, 0), gray, "concrete")
	for x: float in [-4.5, 4.5]:
		yard.block(Vector3(0.3, 0.9, ends * 2.0), middle + Vector3(x, 1.5, 0), gray.darkened(0.12), "concrete")
	var beam := -ends + 3.0
	while beam < ends:
		yard.block(Vector3(8.2, 0.7, 0.5), middle + Vector3(0, -0.3, beam), gray.darkened(0.25), "concrete")
		beam += 6.0
	for end: float in [-1.0, 1.0]:
		var z := middle.z + end * reach
		for x: float in [-5.6, 5.6]:
			var foot := Vector3(middle.x + x * 1.12, bed, z)
			var top := Vector3(middle.x + x * 0.72, middle.y + 25.0, z)
			var leg: Array[PackedVector3Array] = []
			for k in 7:
				var share := k / 6.0
				var ring := PackedVector3Array()
				for i in 16:
					var a := TAU * i / 16.0
					var thick := lerpf(1.9, 1.05, share)
					ring.append(foot.lerp(top, share) + Vector3(signf(cos(a)) * pow(absf(cos(a)), 0.6) * thick, 0.0, -signf(sin(a)) * pow(absf(sin(a)), 0.6) * thick * 1.15))
				leg.append(ring)
			yard.batch.put(Shapes.loft(leg), Transform3D(), gray, "concrete")
			yard.solid(Vector3(3.4, top.y - bed, 3.4), (foot + top) * 0.5)
			for k in range(1, 7):  # (its cables, to the span and to the stump)
				var up := top - Vector3(0, 1.0 + k * 1.3, 0)
				var side := Vector3(middle.x + signf(x) * 4.4, middle.y + 1.5, 0)
				yard.pole(up, side + Vector3(0, 0, z - end * k * reach / 6.6), 0.14, Color("5b5f63"))
				yard.pole(up, side + Vector3(0, 0, z + end * k * 5.6), 0.14, Color("5b5f63"))
			yard.pole(Vector3(middle.x + x * 0.5, middle.y + 0.6, middle.z + end * ends), Vector3(middle.x + x * 0.5, middle.y + 0.9, middle.z + end * (ends + 1.9)), 0.09, rust)
		for level: float in [middle.y - 2.0, middle.y + 13.0, middle.y + 23.0]:
			yard.rounded(Vector3(10.4, 1.5, 1.9), 0.3, Vector3(middle.x, level, z), gray)
		yard.rounded(Vector3(17.0, 3.0, 8.0), 0.9, Vector3(middle.x, sea + 0.2, z), gray.darkened(0.15), "concrete")
		yard.solid(Vector3(17.0, 9.0, 8.0), Vector3(middle.x, sea - 2.8, z))
		yard.batch.put(Shapes.rounded_box(Vector3(0.5, 0.5, 0.5), 0.2), Transform3D(Basis.IDENTITY, Vector3(middle.x, middle.y + 26.0, z)), Color("d06a5a"), "light", MeshBatcher.MAIN, LAMP_RED)
		for k in 7:
			yard.pole(middle + Vector3(-3.6 + k * 1.2, 0.5, end * ends), middle + Vector3(-3.6 + k * 1.2, 0.3 + 0.35 * sin(k * 2.1), end * (ends + 1.3 + 0.5 * sin(k * 1.7))), 0.07, rust)


## Fuel: a tank on its cradles and the pump beside it.
static func fuel(yard: Yard, at: Vector3) -> void:
	var tank: Array[PackedVector3Array] = []
	for ring: Array in [[-2.4, 0.15], [-2.2, 0.72], [-1.8, 0.95], [1.8, 0.95], [2.2, 0.72], [2.4, 0.15]]:
		tank.append(Shapes.ring(ring[0], ring[1], ring[1], 1.4 - ring[1], 1.4 + ring[1], 1.0, 20))
	yard.batch.put(Shapes.loft(tank), Transform3D(Basis(Vector3.UP, PI * 0.5), at), Color("e9e6dc"), "metal")
	yard.block(Vector3(3.2, 0.3, 0.02), at + Vector3(0, 1.5, -0.96), Color("b5442f"))
	for x: float in [-1.4, 1.4]:
		yard.block(Vector3(0.3, 0.8, 1.7), at + Vector3(x, 0.4, 0), Color("6d7479"))
	yard.rounded(Vector3(0.8, 1.5, 0.5), 0.1, at + Vector3(3.4, 0.75, 0), Color("b5442f"))
	yard.rounded(Vector3(0.6, 0.4, 0.06), 0.02, at + Vector3(3.4, 1.15, -0.25), Color("e9e6dc"))
	yard.solid(Vector3(5.0, 2.4, 1.9), at + Vector3(0, 1.2, 0))


## What stands on the apron nobody may be on (core/zones.gd): two hangars with their doors
## to the field, and where the craft before them stand. Returns the doors people come out of.
static func apron(yard: Yard, half: Vector2) -> Array:
	var colors := [Color("b9c0c2"), Color("7f9aa3")]
	var doors := []
	for k in 2:
		var at := Vector3(4.0 + k * 38.0, Yard.UP, half.y - 21.0)
		hangar(yard, at, 30.0, 10.5, 26.0, colors[k])
		var label := "%d" % (k + 1)
		yard.words(label, at + Vector3(0, 9.0, -13.5), 1.7, Color("3c4146"), PI)
		doors.append(Vector3(at.x, 0, at.z - 8.0))
		stand(yard, Vector2(at.x, -half.y), Vector2(at.x, -half.y + 15.0))
	tower(yard, Vector3(-half.x + 9.0, 0, -half.y + 14.0))
	fuel(yard, Vector3(-half.x + 22.0, Yard.UP, -half.y + 26.0))
	yard.floodlight(Vector3(-half.x + 20.0, 0, -half.y + 4.0), 11.0, Vector3(1, 0, 0.4))
	yard.floodlight(Vector3(half.x - 2.0, 0, -half.y + 4.0), 11.0, Vector3(-1, 0, 0.4))
	return doors
