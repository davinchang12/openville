extends Node3D
## Draws the roads of a RoadNetwork: an asphalt ribbon with edge lines and a dashed center
## line, laid just above the graded ground (the ground itself carries the collision).
## The network's points are 8 m apart: where they turn, the ribbon is a curve through them.
## Each road is cut into chunks of about 256 m, so chunks out of view are culled; a chunk is
## one draw, the paint on it told from the asphalt by its color and its UV.y (road.gdshader).

const CHUNK_POINTS := 32
const LIFT := 0.08
const EDGE_LINE := 0.15
const CENTER_LINE := 0.14
const DASH := 4.0
## A piece of the ribbon turns no more than this, or its edge line shows a corner.
const TURN := deg_to_rad(4.0)
const PIECES := 6


func setup(network: RefCounted) -> void:
	var look: Material = Materials.road_material(Color.WHITE)
	var asphalt := Content.color("asphalt")
	var white := Content.color("road_line")
	var yellow := Content.color("yellow")
	var half: float = network.HALF_WIDTH
	var index := 0
	for edge in network.edges:
		var points: PackedVector3Array = edge["points"]
		# (With the point before its first and the one after its last in front and behind.)
		var way := PackedVector3Array([_beyond(network, edge, "a")])
		way.append_array(points)
		way.append(_beyond(network, edge, "b"))
		var start := 0
		while start < points.size() - 1:
			var end := mini(start + CHUNK_POINTS, points.size() - 1)
			var surfaces := {asphalt: PackedVector3Array(), white: PackedVector3Array(), yellow: PackedVector3Array()}
			for k in range(start, end):
				var pieces := _pieces(way, k)
				# Dashes: the first DASH meters of every segment.
				var dash := minf(1.0, DASH / maxf(points[k].distance_to(points[k + 1]), 0.01))
				for n in pieces:
					var t0 := float(n) / pieces
					var t1 := float(n + 1) / pieces
					var a := _on(way, k, t0)
					var b := _on(way, k, t1)
					var side_a := _side(way, k, t0)
					var side_b := _side(way, k, t1)
					_strip(surfaces[asphalt], a, b, side_a, side_b, -half, half, LIFT)
					for s in [-1.0, 1.0]:
						var o: float = s * (half - 0.35)
						_strip(surfaces[white], a, b, side_a, side_b, o - EDGE_LINE * 0.5, o + EDGE_LINE * 0.5, LIFT + 0.01)
					if t0 < dash - 0.01:
						t1 = minf(t1, dash)
						_strip(surfaces[yellow], a, _on(way, k, t1), side_a, _side(way, k, t1), -CENTER_LINE * 0.5, CENTER_LINE * 0.5, LIFT + 0.01)
			var verts := PackedVector3Array()
			var across := PackedVector2Array()
			var colors := PackedColorArray()
			for color: Color in surfaces:
				var theirs: PackedVector3Array = surfaces[color]
				verts.append_array(theirs)
				var same := PackedColorArray()
				same.resize(theirs.size())
				same.fill(color)
				colors.append_array(same)
				for v in theirs.size():
					# (_strip's six corners: left, left, right, right, left, right)
					across.append(Vector2(-half if v % 6 in [0, 1, 4] else half, 0.0) if color == asphalt else Vector2(0.0, -1.0))
			var normals := PackedVector3Array()
			normals.resize(verts.size())
			normals.fill(Vector3.UP)
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_COLOR] = colors
			arrays[Mesh.ARRAY_TEX_UV] = across
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(0, look)
			var instance := MeshInstance3D.new()
			instance.name = "Road_%d" % index
			instance.mesh = mesh
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.extra_cull_margin = 3.0  # the shader lifts far road pieces
			add_child(instance)
			index += 1
			start = end


## Where the road comes from before its first point (end "a") or goes to after its last: on
## along the road that meets it there most nearly head on, so that the two are one curve.
static func _beyond(network: RefCounted, edge: Dictionary, end: String) -> Vector3:
	var own: PackedVector3Array = edge["points"]
	var here := own[0] if end == "a" else own[-1]
	var on := own[1] if end == "a" else own[-2]
	var best := here * 2.0 - on
	var most := 0.5
	for other: Dictionary in network.edges:
		var points: PackedVector3Array = other["points"]
		for pair: Array in [[points[0], points[1], other["a"]], [points[-1], points[-2], other["b"]]]:
			if is_same(other, edge) or pair[2] != edge[end] or here.distance_to(pair[0]) > 0.5:
				continue
			var ahead := (here - on).normalized().dot(((pair[1] as Vector3) - here).normalized())
			if ahead > most:
				most = ahead
				best = pair[1]
	return best


## The road between its points k and k + 1 (which `way` has one further on), t of the way:
## curved as seen from above, straight up or down, as the ground under it is.
static func _on(way: PackedVector3Array, k: int, t: float) -> Vector3:
	var at := way[k + 1].cubic_interpolate(way[k + 2], way[k], way[k + 3], t)
	at.y = lerpf(way[k + 1].y, way[k + 2].y, t)
	return at


## Unit vector across the road there (pointing to the right of travel).
static func _side(way: PackedVector3Array, k: int, t: float) -> Vector3:
	var p := way[k]
	var q := way[k + 1]
	var r := way[k + 2]
	var s := way[k + 3]
	# (How cubic_interpolate() goes on at t.)
	var forward := (r - p) + (p * 2.0 - q * 5.0 + r * 4.0 - s) * 2.0 * t + (q * 3.0 - p - r * 3.0 + s) * 3.0 * t * t
	forward.y = 0.0
	forward = forward.normalized()
	return Vector3(-forward.z, 0, forward.x)


## How many pieces the road is drawn in from point k to the next.
static func _pieces(way: PackedVector3Array, k: int) -> int:
	return clampi(ceili(_side(way, k, 0.0).angle_to(_side(way, k, 1.0)) / TURN), 1, PIECES)


## A flat band from offset `left` to `right` across the road, between points a and b.
static func _strip(out: PackedVector3Array, a: Vector3, b: Vector3, side_a: Vector3, side_b: Vector3, left: float, right: float, lift: float) -> void:
	var up := Vector3(0, lift, 0)
	var a0 := a + side_a * left + up
	var a1 := a + side_a * right + up
	var b0 := b + side_b * left + up
	var b1 := b + side_b * right + up
	out.append_array([a0, b0, a1, a1, b0, b1])
