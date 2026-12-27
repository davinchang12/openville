extends RefCounted
## One face of a building, worked on as if it were flat: x along it from its left end (as
## the building has it), y up, what stands out of it at -z. A face may turn a rounded corner
## on the way and go on along the building's side; x just runs on, and everything put on it
## is bent round with it.

const CityShapes := preload("res://core/city_shapes.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const BEND_STEPS := 6

var kit: RefCounted  # StreetKit
var frame: Transform3D
var length := 0.0
## Where along x the corner begins, and how round it is. INF: the face is flat.
var from := INF
var radius := 0.0
## How high the house behind it is: what is no higher has nobody behind it (box()).
var high := INF


func _init(p_kit: RefCounted, p_frame: Transform3D, p_length: float, p_from := INF, p_radius := 0.0) -> void:
	kit = p_kit
	frame = p_frame
	length = p_length
	from = p_from
	radius = p_radius


func arc() -> float:
	return radius * PI * 0.5


## A place on the face, looking out of it.
func at(x: float, y: float, z: float) -> Transform3D:
	var turn := CityShapes.bent(x, from, radius) if x > from else Transform3D(Basis(), Vector3(x, 0, 0))
	return frame * turn * Transform3D(Basis(), Vector3(0, y, z))


## The wall with openings in it (see CityShapes.wall): its surface at z, the sides of the
## openings `depth` deep and in a color of their own.
func wall(x0: float, x1: float, y0: float, y1: float, openings: Array, z: float, depth: float, color: Color, side_color: Color) -> void:
	if not kit.takes(MeshBatcher.MAIN):
		return
	var made := CityShapes.keep(["wall", x0, x1, y0, y1, openings, z, depth, from, radius], func() -> Array:
		var both: Array = CityShapes.wall(x0, x1, y0, y1, openings, depth, _cuts(x0, x1))
		var out := []
		for shape: Array in both:
			shape[0] = Transform3D(Basis(), Vector3(0, 0, z)) * (shape[0] as PackedVector3Array)
			out.append(CityShapes.bend(shape, from, radius) if x1 > from else shape)
		return out)
	kit.put(made[0], frame, color)
	if not openings.is_empty():
		kit.put(made[1], frame, side_color)


## A moulding along the face from x0 to x1 (see CityShapes.sweep).
func moulding(profile: PackedVector2Array, x0: float, x1: float, color: Color, kind := "paint", layer := MeshBatcher.MAIN, smooth := false, stripes := [], glow := Color.BLACK) -> void:
	if not kit.takes(layer):
		return
	var straight := x1 <= from
	var start := x0 if not straight else 0.0
	var key := ["sweep", profile, start, snappedf(x1 - x0 + start, 0.001), smooth, stripes]
	if not straight:
		key.append_array([from, radius])
	var shape := CityShapes.keep(key, func() -> Array:
		var xs := _cuts(start, x1 - x0 + start) if stripes.is_empty() else PackedFloat32Array()
		if not stripes.is_empty():
			var count := maxi(1, roundi((x1 - x0) / 0.38))
			for k in count + 1:
				xs.append(start + (x1 - x0) * k / count)
		var made: Array = CityShapes.sweep(profile, xs, smooth, stripes)
		return made if straight else CityShapes.bend(made, from, radius))
	kit.put(shape, frame * Transform3D(Basis(), Vector3(x0 - start, 0, 0)), color, kind, layer, glow)


func box(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, color: Color, kind := "paint", layer := MeshBatcher.MAIN, glow := Color.BLACK) -> void:
	if not kit.takes(layer) and not kit.takes(MeshBatcher.FINE):
		return
	if x1 <= from or x0 >= from + arc():
		var middle := at((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
		kit.put(kit.unit("flush" if y1 <= high else "box"), middle * Transform3D(Basis.from_scale(Vector3(x1 - x0, y1 - y0, z1 - z0).abs()), Vector3.ZERO), color, kind, layer, glow)
		return
	var near := maxf(z0, z1)
	var out := minf(z0, z1)
	moulding(PackedVector2Array([Vector2(near, y0), Vector2(out, y0), Vector2(out, y1), Vector2(near, y1), Vector2(near, y0)]), x0, x1, color, kind, layer, false, [], glow)


## Where a wall that stands out ends, seen along the face: from z0 to z1, at the left end (side -1) or
## at the right one.
func end(x: float, side: int, y0: float, y1: float, z0: float, z1: float, color: Color) -> void:
	var middle := at(x, (y0 + y1) * 0.5, (z0 + z1) * 0.5) * Transform3D(Basis(Vector3.UP, -side * PI * 0.5), Vector3.ZERO)
	kit.put(kit.unit("pane"), middle * Transform3D(Basis.from_scale(Vector3(absf(z1 - z0), y1 - y0, 1.0)), Vector3.ZERO), color)


## A thin box against the wall (see StreetKit.unit: "stud" upright, "rail" lying), half the
## faces of a whole one.
func bar(what: String, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, color: Color) -> void:
	if not kit.takes(MeshBatcher.FINE):
		return
	if x1 > from and x0 < from + arc():
		box(x0, x1, y0, y1, z0, z1, color, "plastic", MeshBatcher.FINE)
		return
	var middle := at((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	kit.put(kit.unit(what), middle * Transform3D(Basis.from_scale(Vector3(x1 - x0, y1 - y0, z1 - z0).abs()), Vector3.ZERO), color, "plastic", MeshBatcher.FINE)


## A flat piece facing out, with no thickness: a window's glass, a painted stripe.
func pane(x0: float, x1: float, y0: float, y1: float, z: float, color: Color, kind := "paint", layer := MeshBatcher.MAIN, glow := Color.BLACK) -> void:
	if not kit.takes(layer):
		return
	if x1 <= from or x0 >= from + arc():
		var middle := at((x0 + x1) * 0.5, (y0 + y1) * 0.5, z)
		kit.put(kit.unit("pane"), middle * Transform3D(Basis.from_scale(Vector3(x1 - x0, y1 - y0, 1.0)), Vector3.ZERO), color, kind, layer, glow)
		return
	var shape := CityShapes.keep(["pane", x0, x1, y0, y1, z, from, radius], func() -> Array:
		var made: Array = CityShapes.wall(x0, x1, y0, y1, [], 0.0, _cuts(x0, x1))[0]
		made[0] = Transform3D(Basis(), Vector3(0, 0, z)) * (made[0] as PackedVector3Array)
		return CityShapes.bend(made, from, radius))
	kit.put(shape, frame, color, kind, layer, glow)


## x0, x1 and the places between them where the corner turns.
func _cuts(x0: float, x1: float) -> PackedFloat32Array:
	var xs := PackedFloat32Array([x0])
	if x1 > from:
		for k in BEND_STEPS + 1:
			var x := from + arc() * k / BEND_STEPS
			if x > x0 + 0.01 and x < x1 - 0.01:
				xs.append(x)
	xs.append(x1)
	return xs
