extends Node3D
## A level yard beside a road between towns (RoadNetwork.yards), as something stands on it:
## its own space (the middle on 0, +Z towards the road, +X along it), a paved floor that is
## solid wherever you are, the way in from the road, and what the batch and the body are
## given. `finish` draws it.

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Shapes := preload("res://core/shapes.gd")
const RoadMesh := preload("res://core/road_mesh.gd")

const FLOOR := Color("8d8a83")
## The terrain close by is drawn with a point at every so many metres (core/terrain.gd).
const GRID := 4.0
const LINE := Color("e6dfc6")
## The road is no further than this from a yard's front (m).
const DRIVE_MOST := 36.0
## The floor is this much above the levelled ground (m).
const UP := 0.06

var half := Vector2.ZERO  # along the road, away from it
var batch := MeshBatcher.new()
var body: StaticBody3D

var _lamps: Array[Array] = []  # what lights the floor at night: Materials.built_lit_by()


## `gate`: where along its front the way in is, and how wide (m). `paved`: a floor all over;
## without it, it is the levelled land, and whoever furnishes it paves what they need.
func setup(yard: Dictionary, gate: Vector2, gen: RefCounted, paved := true) -> void:
	var out: Vector3 = -yard["side"]
	transform = Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), yard["center"])
	half = yard["size"] * 0.5
	body = StaticBody3D.new()
	add_child(body)
	if paved:
		slab(Vector3(half.x * 2.0, 1.0, half.y * 2.0), Vector3(0, UP - 0.5, 0), FLOOR, "concrete")
	_drive(gate, gen)


## From the floor's edge to the road's, over whatever rise there is between them.
func _drive(gate: Vector2, gen: RefCounted) -> void:
	const ACROSS := 4
	var points := PackedVector3Array()
	var before := PackedVector3Array()
	var z := half.y - 0.3
	var on_it := 0  # (rows that are on the road from side to side: a little way under its edge)
	while on_it < 3 and z < half.y + DRIVE_MOST:
		var off := 0
		var row := PackedVector3Array()
		for k in ACROSS + 1:
			var at := Vector3(gate.x + gate.y * (0.5 - float(k) / ACROSS), 0.0, z)
			var on := transform * at
			if gen.roads.road_height(on.x, on.z) == INF:
				off += 1
			row.append(Vector3(at.x, _as_drawn(gen, on) - position.y + RoadMesh.LIFT - 0.015, z))
		for k in (ACROSS if not before.is_empty() else 0):
			points.append_array([before[k], row[k + 1], before[k + 1], before[k], row[k], row[k + 1]])
		before = row
		on_it += 1 if off == 0 else 0
		z += 1.0
	var normals := PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.UP)
	batch.put([points, normals], Transform3D(), Color("5f5d59"), "concrete")


## The ground as it is drawn: straight between its points, so over a dip it is higher than
## it is said to be, and anything flat laid on it would go under.
static func _as_drawn(gen: RefCounted, at: Vector3) -> float:
	var x := floorf(at.x / GRID) * GRID
	var z := floorf(at.z / GRID) * GRID
	var u := (at.x - x) / GRID
	var v := (at.z - z) / GRID
	var near := lerpf(gen.height(x, z), gen.height(x + GRID, z), u)
	return maxf(lerpf(near, lerpf(gen.height(x, z + GRID), gen.height(x + GRID, z + GRID), u), v), gen.height(at.x, at.z))


## A box that is drawn and solid.
func slab(size: Vector3, at: Vector3, color: Color, kind := "paint", turn := 0.0) -> void:
	block(size, at, color, kind, turn)
	solid(size, at, turn)


func block(size: Vector3, at: Vector3, color: Color, kind := "paint", turn := 0.0) -> void:
	batch.put(MeshBatcher.unit_arrays("box"), Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(size), at), color, kind)


func rounded(size: Vector3, radius: float, at: Vector3, color: Color, kind := "paint", turn := 0.0) -> void:
	batch.put(Shapes.rounded_box(size, radius), Transform3D(Basis(Vector3.UP, turn), at), color, kind)


func pole(from: Vector3, to: Vector3, thick: float, color: Color, kind := "metal") -> void:
	var along := to - from
	var aside := along.cross(Vector3.RIGHT if absf(along.normalized().x) < 0.9 else Vector3.UP).normalized()
	batch.put(MeshBatcher.unit_arrays("cylinder"), Transform3D(Basis(aside * thick, along, aside.cross(along).normalized() * thick), (from + to) * 0.5), color, kind)


func solid(size: Vector3, at: Vector3, turn := 0.0) -> void:
	solid_at(size, Transform3D(Basis(Vector3.UP, turn), at))


func solid_at(size: Vector3, at: Transform3D) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = at
	body.add_child(shape)


## A half-round hall: `wide` across X, `high`, `long` along Z, its middle at `at`.
func arched_hall(wide: float, high: float, long: float, at: Vector3, color: Color) -> void:
	batch.put(_arch(wide * 0.5, high, long, 18), Transform3D(Basis.IDENTITY, at), color, "metal")
	# The ribs of its sheets.
	var z := -long * 0.5 + 1.2
	while z < long * 0.5:
		batch.put(_arch(wide * 0.5 + 0.07, high + 0.07, 0.16, 18), Transform3D(Basis.IDENTITY, at + Vector3(0, 0, z)), color.darkened(0.16), "metal")
		z += 2.4
	solid(Vector3(wide * 0.96, high * 0.5, long), at + Vector3(0, high * 0.25, 0))
	solid(Vector3(wide * 0.7, high * 0.44, long), at + Vector3(0, high * 0.7, 0))


static func _arch(half_wide: float, high: float, long: float, steps: int) -> Array:
	var rings: Array[PackedVector3Array] = []
	for end: float in [-0.5, 0.5]:
		var ring := PackedVector3Array()
		for k in steps + 1:
			var a := PI * k / steps
			# (Fuller than a half circle, so that there is room at its sides.)
			ring.append(Vector3(cos(a) * half_wide, pow(sin(a), 0.8) * high, long * end))
		rings.append(ring)
	return Shapes.loft(rings)


## A lamp on a tall mast, lit at night.
func floodlight(at: Vector3, high: float, face: Vector3) -> void:
	pole(at, at + Vector3(0, high, 0), 0.16, Color("7b8187"))
	var aim := Basis.looking_at(face.normalized() + Vector3.DOWN * 0.8, Vector3.UP)
	for side: float in [-0.5, 0.5]:
		var head := at + Vector3(0, high, 0) + aim.x * side
		batch.put(Shapes.rounded_box(Vector3(0.7, 0.45, 0.22), 0.06), Transform3D(aim, head), Color("3c4146"), "paint")
		batch.put(Shapes.rounded_box(Vector3(0.6, 0.36, 0.03), 0.01), Transform3D(aim, head - aim.z * 0.115), Color("f4f1e2"), "light", MeshBatcher.MAIN, Color(1.6, 1.5, 1.2))
	# (Brightest where it is aimed, and thrown on past that.)
	var out := face.normalized() * high
	light(at + out * 1.1, Color(1.0, 0.93, 0.76), high * 2.4)
	light(at + out * 3.0, Color(1.0, 0.93, 0.76, 0.6), high * 2.8)


## At night the floor is lit round here, this far.
func light(at: Vector3, color: Color, reach: float) -> void:
	var there := transform * at
	_lamps.append([Vector2(there.x, there.z), color, reach])


## A windsock on its pole: rings of orange and white, a little limp.
func windsock(foot: Vector3, high: float) -> void:
	pole(foot, foot + Vector3(0, high, 0), 0.1, Color("e9e6dc"))
	for k in 5:
		var piece: Array[PackedVector3Array] = []
		for end in 2:
			var along := k + end
			var ring := PackedVector3Array()
			for i in 12:
				ring.append(foot + Vector3(0.1 + along * 0.5, high - 0.1 - along * along * 0.035, 0) + Vector3(0, cos(TAU * i / 12.0), sin(TAU * i / 12.0)) * (0.34 - along * 0.035))
			piece.append(ring)
		batch.put(Shapes.loft(piece), Transform3D(), Color("e8641e") if k % 2 == 0 else Color("f4f4f0"), "cloth")


## A ring painted on the floor.
func ring_on_floor(at: Vector3, radius: float, wide: float, color: Color) -> void:
	const AROUND := 40
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for k in AROUND:
		var a := TAU * k / AROUND
		var b := TAU * (k + 1) / AROUND
		var one := Vector3(cos(a), 0, sin(a))
		var two := Vector3(cos(b), 0, sin(b))
		points.append_array([one * radius, one * (radius + wide), two * (radius + wide), one * radius, two * (radius + wide), two * radius])
		for i in 6:
			normals.append(Vector3.UP)
	batch.put([points, normals], Transform3D(Basis.IDENTITY, at + Vector3(0, UP + 0.012, 0)), color, "paint")


## The landing pad: a ring and an H, on the floor.
func landing_mark(at: Vector3, radius: float) -> void:
	ring_on_floor(at, radius, 0.45, LINE)
	for x: float in [-1.4, 1.4]:
		block(Vector3(0.6, 0.012, 5.0), at + Vector3(x, UP + 0.006, 0), LINE)
	block(Vector3(2.4, 0.012, 0.6), at + Vector3(0, UP + 0.006, 0), LINE)


func finish(seen_from := 650.0) -> void:
	var drawn := batch.build("Drawn")
	if not _lamps.is_empty():
		var lit := Materials.built_lit_by(_lamps, position.y)
		for part: MeshInstance3D in [drawn] + drawn.get_children():
			for k in part.mesh.get_surface_count():
				if part.mesh.surface_get_material(k) == Materials.built_material():
					part.mesh.surface_set_material(k, lit)
	drawn.visibility_range_end = seen_from
	for more in drawn.get_children():
		(more as MeshInstance3D).visibility_range_end = seen_from
	add_child(drawn)


## Words on a wall.
func words(text: String, at: Vector3, high: float, color: Color, turn := 0.0) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 72
	label.pixel_size = high / 72.0
	label.modulate = color
	label.outline_size = 0
	label.position = at
	label.rotation.y = turn
	label.visibility_range_end = 160.0
	add_child(label)
