extends RefCounted
## What grows on the sea floor, one mesh a kind, made the first time it is asked for: corals,
## sponges, a tuft of sea grass, a stalk of kelp. All of them are drawn with one material
## (core/sea_plant.gdshader), which bends each point as far as its UV.x says (0: stone) and
## lightens it toward the tips by UV.y; the colour is the instance's.

const Shapes := preload("res://core/shapes.gd")

static var _look: ShaderMaterial


static func look() -> ShaderMaterial:
	if _look == null:
		_look = ShaderMaterial.new()
		_look.shader = preload("res://core/sea_plant.gdshader")
	return _look


## A bush of round-tipped branches, forked twice.
static func branching() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	for i in 5:
		var out := Vector3(cos(TAU * i / 5.0), 1.5, sin(TAU * i / 5.0)).normalized()
		_branch(tool, dice, Vector3.ZERO, out, 0.34, 0.055, 2)
	return tool.commit()


static func _branch(tool: SurfaceTool, dice: RandomNumberGenerator, from: Vector3, way: Vector3, length: float, thick: float, forks: int) -> void:
	var to := from + way * length
	_tube(tool, from, to, thick, thick * 0.78)
	if forks == 0:
		_tube(tool, to, to + way * thick * 0.8, thick * 0.78, 0.0)
		return
	for side: float in [-1.0, 1.0]:
		var aside := way.cross(Vector3(dice.randf_range(-1, 1), 0.3, dice.randf_range(-1, 1))).normalized() * side
		_branch(tool, dice, to, (way + aside * 0.62 + Vector3.UP * 0.18).normalized(), length * dice.randf_range(0.6, 0.8), thick * 0.78, forks - 1)


static func _tube(tool: SurfaceTool, from: Vector3, to: Vector3, wide: float, narrow: float) -> void:
	var turned := Basis.looking_at(to - from, Vector3.RIGHT if absf((to - from).normalized().y) > 0.9 else Vector3.UP)
	for i in 5:
		var a := turned * Vector3(cos(TAU * i / 5.0), sin(TAU * i / 5.0), 0.0)
		var b := turned * Vector3(cos(TAU * (i + 1) / 5.0), sin(TAU * (i + 1) / 5.0), 0.0)
		for corner: Array in [[from + a * wide, a], [to + a * narrow, a], [to + b * narrow, b], [from + a * wide, a], [to + b * narrow, b], [from + b * wide, b]]:
			tool.set_normal(corner[1])
			tool.add_vertex(corner[0])


## Three lumps grown together.
static func boulder() -> ArrayMesh:
	var tool := SurfaceTool.new()
	for lump: Array in [[Vector3(0, 0.12, 0), Vector3(0.75, 0.55, 0.7)], [Vector3(0.36, 0.05, 0.2), Vector3(0.5, 0.36, 0.5)], [Vector3(-0.22, 0.05, 0.34), Vector3(0.42, 0.3, 0.42)]]:
		var ball := SphereMesh.new()
		ball.radius = 0.5
		ball.height = 1.0
		ball.radial_segments = 12
		ball.rings = 5
		tool.append_from(ball, 0, Transform3D(Basis.from_scale(lump[1]), lump[0]))
	return tool.commit()


## A fan of lace, standing across the current.
static func fan() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim: Array[Vector3] = []
	for i in 15:
		var angle := lerpf(deg_to_rad(18.0), deg_to_rad(162.0), i / 14.0)
		var reach := 0.62 + 0.07 * sin(i * 2.6) + (0.05 if i % 2 == 0 else 0.0)
		rim.append(Vector3(cos(angle) * reach, 0.1 + sin(angle) * reach, 0.07 * sin(angle * 3.0)))
	for i in 14:
		for point: Vector3 in [Vector3(0, 0, 0), rim[i + 1], rim[i]]:
			tool.set_normal(Vector3(0.0, 0.25, 1.0).normalized())
			tool.add_vertex(point)
	return tool.commit()


## A plate on a stalk, as wide as a table, the rim a little ragged.
static func plate() -> ArrayMesh:
	var rings: Array[PackedVector3Array] = []
	for ring: Array in [[0.0, 0.14, 0.0], [0.2, 0.09, 0.0], [0.34, 0.2, 0.05], [0.42, 0.72, 0.12], [0.46, 0.74, 0.14], [0.44, 0.1, 0.0]]:
		var out := PackedVector3Array()
		for k in 16:
			var a := -TAU * k / 16.0
			var reach: float = ring[1] + float(ring[2]) * sin(k * 2.4)
			out.append(Vector3(cos(a) * reach, ring[0], sin(a) * reach))
		rings.append(out)
	return Shapes.mesh(Shapes.loft(rings, false))


## A clump of tubes, open at the top.
static func tubes() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var angle := i * 2.4
		var foot := Vector3(cos(angle), 0.0, sin(angle)) * 0.06 * i
		var way := Vector3(cos(angle) * 0.22, 1.0, sin(angle) * 0.22).normalized()
		var tall := 0.34 + 0.32 * fposmod(i * 0.618, 1.0)
		_tube(tool, foot, foot + way * tall, 0.055, 0.085)
		_tube(tool, foot + way * tall, foot + way * tall * 0.8, 0.085, 0.03)
	return tool.commit()


## Seven blades from one root, each bent its own way.
static func grass() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var angle := i * 2.4
		var foot := Vector3(cos(angle), 0.0, sin(angle)) * 0.05 * i
		var lean := Vector3(cos(angle), 0.0, sin(angle)) * (0.1 + 0.03 * i)
		_blade(tool, foot, lean, 0.42 + 0.3 * fposmod(i * 0.618, 1.0), 0.034, angle, 3, 0.0, 1.0)
	return tool.commit()


## One stalk a metre high (each plant is drawn out as tall as the water lets it), with
## leaves all the way up.
static func kelp() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_blade(tool, Vector3.ZERO, Vector3.ZERO, 1.0, 0.035, 0.0, 6, 0.0, 1.0)
	_blade(tool, Vector3.ZERO, Vector3.ZERO, 1.0, 0.035, PI * 0.5, 6, 0.0, 1.0)
	for i in 11:
		var up := 0.1 + 0.08 * i
		var angle := i * 2.4
		var out := Vector3(cos(angle), 0.0, sin(angle))
		_blade(tool, Vector3(0.0, up, 0.0), out * 0.62, 0.07, 0.1, angle + PI * 0.5, 3, up, 0.12)
	return tool.commit()


## A leaf from `foot`, `tall` high and leaning over by `lean` at its tip, `wide` at its
## widest. `from` and `more` are how far its foot sways and how much further its tip does.
static func _blade(tool: SurfaceTool, foot: Vector3, lean: Vector3, tall: float, wide: float, angle: float, steps: int, from: float, more: float) -> void:
	var side := Vector3(cos(angle), 0.0, sin(angle))
	var facing := (side.cross(Vector3.UP) + Vector3.UP * 0.6).normalized()
	var before: Array = []
	for k in steps + 1:
		var u := float(k) / steps
		var middle := foot + Vector3.UP * tall * u + lean * u * u
		var half := side * wide * 0.5 * (0.7 + 0.6 * u) * (1.0 - pow(u, 4.0) * 0.92)
		var row: Array = [middle - half, middle + half, Vector2(from + more * u * u, u)]
		if k > 0:
			for corner: Array in [[before[0], before[2]], [row[0], row[2]], [row[1], row[2]], [before[0], before[2]], [row[1], row[2]], [before[1], before[2]]]:
				tool.set_normal(facing)
				tool.set_uv(corner[1])
				tool.add_vertex(corner[0])
		before = row
