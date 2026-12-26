extends RefCounted
## The shape a vehicle seen from a little way off throws its shadow with: a hull of so many rings
## from its nose to its tail, each as high and as wide as the vehicle is there. A street has dozens
## of parked cars, and all those of a kind are drawn into every split of the light's map at once,
## whether or not they stand in it.

const RINGS := 12
## How far within the vehicle it stays (m): it would lie as dark patches on it otherwise.
const WITHIN := 0.05

static var _made := {}  # mesh -> its hull


static func of(mesh: Mesh) -> ArrayMesh:
	if not _made.has(mesh):
		_made[mesh] = _hull(mesh)
	return _made[mesh]


static func _hull(mesh: Mesh) -> ArrayMesh:
	var bounds := mesh.get_aabb().grow(-WITHIN)
	var faces := mesh.get_faces()
	var rings: Array[Array] = []
	for i in RINGS:
		var z := lerpf(bounds.position.z, bounds.end.z, i / float(RINGS - 1))
		var cut := _cut(faces, z)
		if not cut.is_empty():
			rings.append(_ring(cut, z))
	var corners := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for ring in rings:
		var middle := Vector3.ZERO
		for point: Vector3 in ring:
			middle += point / ring.size()
		for point: Vector3 in ring:
			corners.append(point)
			normals.append((point - middle).normalized() if not point.is_equal_approx(middle) else Vector3.UP)
	const ROUND := 6
	for i in rings.size() - 1:
		for k in ROUND:
			var a := i * ROUND + k
			var b := i * ROUND + (k + 1) % ROUND
			indices.append_array([a, b, a + ROUND, b, b + ROUND, a + ROUND])
	for first: int in [0, (rings.size() - 1) * ROUND]:
		for k in range(1, ROUND - 1):
			indices.append_array([first, first + k, first + k + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	if rings.size() > 1:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## Where what it is made of goes through the plane across it at z (x, y).
static func _cut(faces: PackedVector3Array, z: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, faces.size(), 3):
		for k in 3:
			var a := faces[i + k]
			var b := faces[i + (k + 1) % 3]
			if (a.z <= z) != (b.z <= z):
				var there := a.lerp(b, (z - a.z) / (b.z - a.z))
				out.append(Vector2(there.x, there.y))
	return out


## Round that: from the ground up one side to where it is no longer at its widest, over its roof
## and down the other side.
static func _ring(cut: PackedVector2Array, z: float) -> Array[Vector3]:
	var low := INF
	var high := -INF
	var wide := 0.0
	for point in cut:
		low = minf(low, point.y)
		high = maxf(high, point.y)
		wide = maxf(wide, absf(point.x))
	var shoulder := low
	var over := 0.0
	for point in cut:
		if absf(point.x) > wide * 0.88:
			shoulder = maxf(shoulder, point.y)
		if point.y > high - 0.12:
			over = maxf(over, absf(point.x))
	return [Vector3(-wide, low, z), Vector3(-wide, shoulder, z), Vector3(-over, high, z), Vector3(over, high, z), Vector3(wide, shoulder, z), Vector3(wide, low, z)]
