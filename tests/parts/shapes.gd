extends RefCounted
## core/shapes.gd: closed, facing outward, no bigger than asked for.

const Shapes := preload("res://core/shapes.gd")


func run(t: Node) -> void:
	var box: Array = Shapes.rounded_box(Vector3(2, 1, 3), 0.2)
	_is_solid(t, "a rounded box", box, 2.0 * 1.0 * 3.0 * 0.9, 2.0 * 1.0 * 3.0)
	t.check(_bounds(box).size.is_equal_approx(Vector3(2, 1, 3)), "a rounded box is as big as asked for")
	var rings: Array[PackedVector3Array] = []
	for z in [-1.0, 0.0, 1.0]:
		rings.append(Shapes.ring(z, 0.5, 0.5, 0.0, 1.0, 1.0, 24))
	_is_solid(t, "a skin over round rings", Shapes.loft(rings), PI * 0.25 * 2.0 * 0.95, PI * 0.25 * 2.0)
	# A round bar's sides are smooth: beside the ends, no normal leans along it.
	var bar: Array = Shapes.loft(rings, false, false)
	var leans := 0.0
	for n: Vector3 in bar[1]:
		leans = maxf(leans, absf(n.z))
	t.check(leans < 0.001, "a straight skin's normals point straight out (lean %.4f)" % leans)
	for places in [1, 2]:
		_seat(t, places)
	var box_mesh: ArrayMesh = Shapes.mesh(box)
	t.check(box_mesh.surface_get_array_len(0) < box[0].size() / 2, "as a mesh its points are shared (%d for %d)" % [box_mesh.surface_get_array_len(0), box[0].size()])


## A seat is made for whoever sits in it: it leans, has a head's height over each place and
## stays in the box asked for.
func _seat(t: Node, places: int) -> void:
	var size := Vector3(0.48 * places, 1.05, 0.55)
	var made: Array = Shapes.seat(size, places)
	var whole := [made[0][0] + made[1][0], made[0][1] + made[1][1]]
	var bounds := _bounds(whole)
	var triangles: int = whole[0].size() / 3
	t.check(AABB(size * -0.5, size).grow(0.002).encloses(bounds) and bounds.size.y > size.y * 0.95 and triangles <= 200, "a seat for %d fits its box (%s of %s) in %d triangles" % [places, bounds.size, size, triangles])
	var inward := 0
	for i in range(0, whole[0].size(), 3):
		var outward: Vector3 = (whole[0][i + 2] - whole[0][i]).cross(whole[0][i + 1] - whole[0][i])
		for k in 3:
			inward += 1 if outward.dot(whole[1][i + k]) < -0.000001 else 0
	t.check(inward == 0, "and looks outward all over (%d corners do not)" % inward)
	# The top of its back at one place: high over a head, lower at the sides.
	var head := -INF
	var side := -INF
	for p: Vector3 in whole[0]:
		var from_middle := absf(absf(p.x) - size.x * 0.25 * (places - 1))
		if from_middle < 0.08:
			head = maxf(head, p.y)
		elif absf(p.x) > size.x * 0.5 - 0.03:
			side = maxf(side, p.y)
	t.check(head > side + 0.15, "with room for a head (%.2f m, %.2f at its side)" % [head, side])


## Its volume by its own triangles (positive only when they face outward) is as expected,
## and every normal is on the outer side of its triangle.
func _is_solid(t: Node, what: String, shape: Array, least: float, most: float) -> void:
	var volume := 0.0
	var inward := 0
	var v: PackedVector3Array = shape[0]
	for i in range(0, v.size(), 3):
		volume += v[i].dot(v[i + 2].cross(v[i + 1])) / 6.0
		var outward := (v[i + 2] - v[i]).cross(v[i + 1] - v[i])
		for k in 3:
			if outward.dot(shape[1][i + k]) < 0.0:
				inward += 1
	t.check(volume > least and volume < most, "%s is closed and faces outward (%.2f m³)" % [what, volume])
	t.check(inward == 0, "%s's normals point out of it (%d don't)" % [what, inward])


func _bounds(shape: Array) -> AABB:
	var out := AABB(shape[0][0], Vector3.ZERO)
	for p: Vector3 in shape[0]:
		out = out.expand(p)
	return out
