extends RefCounted
## Cloth that flies in the wind (core/wind.gd): flags and windsocks, as shapes for
## MeshBatcher.put_cloth(). They go into the one mesh and the one draw of the yard they stand in,
## and core/built.gdshader hoists, streams and flutters them: limp on a still day, straight out in
## a storm, always the way the wind blows.
##
## A shape is [points, normals, how far out, how far to the side]. A point lies where it is
## made fast to the pole; out and side are what the shader then moves it by (m).


## A flag so long and so high (m), its middle at the pole's 0.
static func flag(long: float, high: float) -> Array:
	const COLUMNS := 7
	var out := _nothing()
	for column in COLUMNS:
		var near := long * column / COLUMNS
		var far := long * (column + 1) / COLUMNS
		var corners := [[near, -0.5], [far, -0.5], [far, 0.5], [near, 0.5]]
		for side: Array in [[[0, 1, 2, 0, 2, 3], -1.0], [[0, 2, 1, 0, 3, 2], 1.0]]:
			for k: int in side[0]:
				_point(out, Vector3(0.0, float(corners[k][1]) * high, 0.0), Vector3(0, 0, side[1]), corners[k][0], 0.0)
	return out


## One ring of a windsock, from so far out to so far out, and how wide it is at both ends (its
## radius, m).
static func sock(near: float, far: float, wide: Vector2) -> Array:
	const AROUND := 10
	var out := _nothing()
	for k in AROUND:
		var a := TAU * k / AROUND
		var b := TAU * (k + 1) / AROUND
		var corners := [[near, a, wide.x], [far, a, wide.y], [far, b, wide.y], [near, b, wide.x]]
		for side: Array in [[[0, 1, 2, 0, 2, 3], 1.0], [[0, 2, 1, 0, 3, 2], -1.0]]:
			for n: int in side[0]:
				var turn: float = corners[n][1]
				var radius: float = corners[n][2]
				_point(out, Vector3(0.0, cos(turn) * radius, 0.0), Vector3(0.0, cos(turn), sin(turn)) * float(side[1]), corners[n][0], sin(turn) * radius)
	return out


static func _nothing() -> Array:
	return [PackedVector3Array(), PackedVector3Array(), PackedFloat32Array(), PackedFloat32Array()]


static func _point(out: Array, at: Vector3, normal: Vector3, along: float, aside: float) -> void:
	out[0].append(at)
	out[1].append(normal)
	out[2].append(along)
	out[3].append(aside)
