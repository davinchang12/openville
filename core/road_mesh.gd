extends Node3D
## Draws the roads of a RoadNetwork: an asphalt ribbon with edge lines and a dashed center
## line, laid just above the graded ground (the ground itself carries the collision).
## The network's points are 8 m apart: where they turn, the ribbon is a curve through them.
## Two roads that meet nearly head on are one curve as well. Where they meet at an angle
## the paint of each stops at the other, and the corner outside is rounded (_corner).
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
## Roads that meet head on or turned by no more than this (its cosine) go on as one another:
## turned further, the inner edge of the curve would run back over itself.
const ONWARD := 0.72
## How far each piece of a road's end is cut up where another road's asphalt may stop its paint.
const END_PIECES := 16
## How many pieces of a road from its end on may lie on another that meets it there.
const NEAR := 8
## Paint keeps off another road's asphalt but for this much at its edge (m): two roads that
## leave a village as one have the same edge lines, until they part.
const SHARED := 0.25


func setup(network: RefCounted) -> void:
	var look: Material = Materials.road_material(Color.WHITE)
	var asphalt := Content.color("asphalt")
	var white := Content.color("road_line")
	var yellow := Content.color("yellow")
	var half: float = network.HALF_WIDTH
	var line := half - 0.35
	var index := 0
	var arms := _arms(network)
	for edge in network.edges:
		var points: PackedVector3Array = edge["points"]
		var first: Dictionary = arms[edge["a"]].filter(func(arm: Dictionary) -> bool: return is_same(arm["edge"], edge) and arm["end"] == "a")[0]
		var last: Dictionary = arms[edge["b"]].filter(func(arm: Dictionary) -> bool: return is_same(arm["edge"], edge) and arm["end"] == "b")[0]
		# (With the point before its first and the one after its last in front and behind.)
		var way := PackedVector3Array([_beyond(arms[edge["a"]], first)])
		way.append_array(points)
		way.append(_beyond(arms[edge["b"]], last))
		var headings := _headings(way)
		# The roads whose asphalt this one's paint keeps off, at either end.
		var before := _crossed(arms[edge["a"]], first)
		var after := _crossed(arms[edge["b"]], last)
		var first_before := _crossed(arms[edge["a"]], first, true)
		var first_after := _crossed(arms[edge["b"]], last, true)
		var start := 0
		while start < points.size() - 1:
			var end := mini(start + CHUNK_POINTS, points.size() - 1)
			var surfaces := {asphalt: PackedVector3Array(), white: PackedVector3Array(), yellow: PackedVector3Array()}
			for k in range(start, end):
				var others := (before if k < NEAR else []) + (after if k >= points.size() - 1 - NEAR else [])
				var middles := (first_before if k < NEAR else []) + (first_after if k >= points.size() - 1 - NEAR else [])
				var pieces := END_PIECES
				if not _on_another(others, points[k], half * 3.0) and not _on_another(others, points[k + 1], half * 3.0):
					pieces = _pieces(headings, k)
					others = []
					middles = []
				# Dashes: the first DASH meters of every segment.
				var dash := minf(1.0, DASH / maxf(points[k].distance_to(points[k + 1]), 0.01))
				for n in pieces:
					var t0 := float(n) / pieces
					var t1 := float(n + 1) / pieces
					var a := _on(way, headings, k, t0)
					var b := _on(way, headings, k, t1)
					var side_a := _side(way, headings, k, t0)
					var side_b := _side(way, headings, k, t1)
					_strip(surfaces[asphalt], a, b, side_a, side_b, -half, half, LIFT)
					for s in [-1.0, 1.0]:
						var o: float = s * line
						if _on_another(others, (a + b) * 0.5 + (side_a + side_b) * 0.5 * o, line - SHARED):
							continue
						_strip(surfaces[white], a, b, side_a, side_b, o - EDGE_LINE * 0.5, o + EDGE_LINE * 0.5, LIFT + 0.01)
					if t0 < dash - 0.01 and not _on_another(middles, (a + b) * 0.5, line):
						t1 = minf(t1, dash)
						_strip(surfaces[yellow], a, _on(way, headings, k, t1), side_a, _side(way, headings, k, t1), -CENTER_LINE * 0.5, CENTER_LINE * 0.5, LIFT + 0.01)
			_add(surfaces, asphalt, half, look, index)
			index += 1
			start = end
	for node: int in arms:
		var corner := {asphalt: PackedVector3Array(), white: PackedVector3Array()}
		_corner(corner[asphalt], corner[white], arms[node], half, line)
		if not corner[asphalt].is_empty():
			_add(corner, asphalt, INF, look, index)
			index += 1


## A piece of road as a node of its own. half: how far the asphalt's edges are from the
## road's middle (INF: no road's in particular, and no tyres have worn it).
func _add(surfaces: Dictionary, asphalt: Color, half: float, look: Material, index: int) -> void:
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
			if color != asphalt:
				across.append(Vector2(0.0, -1.0))
			elif is_inf(half):
				across.append(Vector2(100.0, 0.0))
			else:
				# (_strip's six corners: left, left, right, right, left, right)
				across.append(Vector2(-half if v % 6 in [0, 1, 4] else half, 0.0))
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


# --- Where roads meet -------------------------------------------------------------------------

## node -> the ends of road there: {edge, end ("a" or "b"), points: the first few from there
## on, out: which way it leaves, on: the one it goes on as (null: none)}.
static func _arms(network: RefCounted) -> Dictionary:
	var at := {}
	for edge: Dictionary in network.edges:
		var points: PackedVector3Array = edge["points"]
		for end: String in ["a", "b"]:
			var own := points.slice(0, NEAR + 1) if end == "a" else points.slice(maxi(points.size() - NEAR - 1, 0))
			if end == "b":
				own.reverse()
			var out := (own[1] - own[0]) * Vector3(1, 0, 1)
			if not at.has(edge[end]):
				at[edge[end]] = []
			at[edge[end]].append({"edge": edge, "end": end, "points": own, "out": out.normalized(), "on": null})
	for node: int in at:
		var here: Array = at[node]
		var pairs := []
		for i in here.size():
			for j in i:
				var straight: float = -(here[i]["out"] as Vector3).dot(here[j]["out"])
				if straight > ONWARD and (here[i]["points"][0] as Vector3).distance_to(here[j]["points"][0]) < 0.5:
					pairs.append([straight, i, j])
		pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		for pair: Array in pairs:
			if here[pair[1]]["on"] == null and here[pair[2]]["on"] == null:
				here[pair[1]]["on"] = pair[2]
				here[pair[2]]["on"] = pair[1]
	return at


## Where the road comes from before this end of it: along the one it goes on as, so that the
## two are one curve, or else straight.
static func _beyond(here: Array, arm: Dictionary) -> Vector3:
	return here[arm["on"]]["points"][1] if arm["on"] != null else arm["points"][0] * 2.0 - arm["points"][1]


## The roads that meet this one there without being its way on. middles: only those that
## have the right to a line down their middle before it, which of two that leave together is
## the one built first.
static func _crossed(here: Array, arm: Dictionary, middles := false) -> Array:
	var out := []
	var own := here.find_custom(func(one: Dictionary) -> bool: return is_same(one, arm))
	for k in here.size():
		if middles and k > own and (here[k]["out"] as Vector3).dot(arm["out"]) > 0.9:
			continue
		if not is_same(here[k], arm) and arm["on"] != k and (here[k]["points"][0] as Vector3).distance_to(arm["points"][0]) < 0.5:
			out.append(here[k])
	return out


## Whether a point is less than `reach` from the middle of one of these roads, between where
## it begins and where its first few points end.
static func _on_another(arms: Array, p: Vector3, reach: float) -> bool:
	for arm: Dictionary in arms:
		var points: PackedVector3Array = arm["points"]
		for k in points.size() - 1:
			var along := (points[k + 1] - points[k]) * Vector3(1, 0, 1)
			var from := (p - points[k]) * Vector3(1, 0, 1)
			var t := from.dot(along) / maxf(along.length_squared(), 0.01)
			if (t < 0.0 and k == 0) or (t > 1.0 and k == points.size() - 2):
				continue
			if from.distance_to(along * clampf(t, 0.0, 1.0)) < reach:
				return true
	return false


## The outside of the corner where roads meet at an angle: round, with the edge line going on
## round it from the one road to the other. (Where two of them go on as one, their curve is
## the outside.)
static func _corner(ground: PackedVector3Array, paint: PackedVector3Array, here: Array, half: float, line: float) -> void:
	if here.size() < 2 or here.any(func(arm: Dictionary) -> bool: return arm["on"] != null):
		return
	var middle: Vector3 = here[0]["points"][0]
	var steps := 60
	var up := Vector3(0, LIFT - 0.02, 0)
	var over := Vector3(0, LIFT + 0.01, 0)
	for k in steps:
		var a := Vector3(cos(TAU * k / steps), 0, sin(TAU * k / steps))
		var b := Vector3(cos(TAU * (k + 1) / steps), 0, sin(TAU * (k + 1) / steps))
		if _on_another(here, middle + (a + b) * 0.5 * line, half):
			continue
		ground.append_array([middle + up, middle + a * half + up, middle + b * half + up])
		var near := line - EDGE_LINE * 0.5
		var far := line + EDGE_LINE * 0.5
		paint.append_array([middle + a * far + over, middle + b * far + over, middle + a * near + over,
			middle + a * near + over, middle + b * far + over, middle + b * near + over])


# --- The curve --------------------------------------------------------------------------------

## Which way the road goes at each point of `way` but its first and last (flat, 1 long): as
## the circle through that point and its neighbors, however far off each of them is.
static func _headings(way: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array([Vector3.ZERO])
	for k in range(1, way.size() - 1):
		var from := (way[k] - way[k - 1]) * Vector3(1, 0, 1)
		var to := (way[k + 1] - way[k]) * Vector3(1, 0, 1)
		out.append((from.normalized() * to.length() + to.normalized() * from.length()).normalized())
	return out


## The road between its points k and k + 1 (which `way` has one further on), t of the way:
## curved as seen from above, straight up or down, as the ground under it is.
static func _on(way: PackedVector3Array, headings: PackedVector3Array, k: int, t: float) -> Vector3:
	var a := way[k + 1]
	var b := way[k + 2]
	var reach := Vector2(b.x - a.x, b.z - a.z).length() / 3.0
	var at := a.bezier_interpolate(a + headings[k + 1] * reach, b - headings[k + 2] * reach, b, t)
	at.y = lerpf(a.y, b.y, t)
	return at


## Unit vector across the road there (pointing to the right of travel).
static func _side(way: PackedVector3Array, headings: PackedVector3Array, k: int, t: float) -> Vector3:
	var a := way[k + 1] * Vector3(1, 0, 1)
	var b := way[k + 2] * Vector3(1, 0, 1)
	var reach := a.distance_to(b) / 3.0
	var forward := a.bezier_derivative(a + headings[k + 1] * reach, b - headings[k + 2] * reach, b, t).normalized()
	return Vector3(-forward.z, 0, forward.x)


## How many pieces the road is drawn in from point k to the next.
static func _pieces(headings: PackedVector3Array, k: int) -> int:
	return clampi(ceili(headings[k + 1].angle_to(headings[k + 2]) / TURN), 1, PIECES)


## A flat band from offset `left` to `right` across the road, between points a and b.
static func _strip(out: PackedVector3Array, a: Vector3, b: Vector3, side_a: Vector3, side_b: Vector3, left: float, right: float, lift: float) -> void:
	var up := Vector3(0, lift, 0)
	var a0 := a + side_a * left + up
	var a1 := a + side_a * right + up
	var b0 := b + side_b * left + up
	var b1 := b + side_b * right + up
	out.append_array([a0, b0, a1, a1, b0, b1])
