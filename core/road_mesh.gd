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
## A piece of the ribbon turns about this much and no more, or its edge line shows a corner.
const TURN := deg_to_rad(6.0)
## The road is measured in steps of half that, at most so many between two points.
const STEPS := 32
## Roads that meet head on or turned by no more than this (its cosine) go on as one another:
## turned further, the inner edge of the curve would run back over itself.
const ONWARD := 0.72
## In how many steps a stretch is measured where another road's asphalt may stop its paint.
const FINE_STEPS := 16
const CELL := 32.0
## For so many stretches a road and the one it goes on as are one curve, not two in each other's way.
const JOINED := 3
## Paint keeps off another road's asphalt but for this much at its edge (m): two roads that
## share their way have the same edge lines, until they part.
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
	var stretches := _stretches(network)
	# The rounded corners, each drawn with the end of one of its roads: [road, "a" or "b"] ->
	# [asphalt, paint].
	var corners := {}
	for node: int in arms:
		if node < network.nodes.size() - network.settlements.size():
			continue  # (a gate: the city's street goes on from there)
		var corner := _corner(arms[node], half, line)
		if not corner[0].is_empty():
			corners[[arms[node][0]["edge"], arms[node][0]["end"]]] = corner
	for number: int in network.edges.size():
		var edge: Dictionary = network.edges[number]
		var points: PackedVector3Array = edge["points"]
		# (With the point before its first and the one after its last in front and behind.)
		var before := _beyond(arms[edge["a"]], number, "a")
		var after := _beyond(arms[edge["b"]], number, "b")
		var way := PackedVector3Array([before[0]])
		way.append_array(points)
		way.append(after[0])
		var headings := _headings(way)
		var start := 0
		var run := 1.0  # how far along it is (m; 0 is for what has no road of its own)
		while start < points.size() - 1:
			var end := mini(start + CHUNK_POINTS, points.size() - 1)
			var surfaces := {asphalt: PackedVector3Array(), white: PackedVector3Array(), yellow: PackedVector3Array()}
			for k in range(start, end):
				# The roads whose asphalt this one's paint keeps off. (Of two that share their way
				# the first built has the line down the middle.)
				var others := _beside(stretches, points[k], points[k + 1], number, half * 2.0).filter(func(one: Dictionary) -> bool:
					return not (one["edge"] == before[1] and k < JOINED) and not (one["edge"] == after[1] and k > points.size() - 2 - JOINED))
				var here := (points[k + 1] - points[k]).normalized()
				var middles := others.filter(func(one: Dictionary) -> bool: return one["edge"] < number or absf(here.dot(one["way"])) < 0.9)
				# Measured in small steps, drawn in as few pieces as its bend and its paint allow.
				var steps := maxi(_steps(way, headings, k), 1 if others.is_empty() else FINE_STEPS)
				var at := PackedVector3Array()
				var side := PackedVector3Array()
				for n in steps + 1:
					at.append(_on(way, headings, k, float(n) / steps))
					side.append(_side(way, headings, k, float(n) / steps))
				_band(surfaces[asphalt], at, side, 0.0, half, LIFT, [], 0.0)
				for s in [-1.0, 1.0]:
					_band(surfaces[white], at, side, s * line, EDGE_LINE * 0.5, LIFT + 0.01, others, line - SHARED)
				# Dashes: the first DASH meters of every segment.
				var dash := minf(1.0, DASH / maxf(points[k].distance_to(points[k + 1]), 0.01))
				var last := maxi(ceili((dash - 0.01) * steps), 1)
				at.resize(last + 1)
				side.resize(last + 1)
				at[last] = _on(way, headings, k, minf(float(last) / steps, dash))
				side[last] = _side(way, headings, k, minf(float(last) / steps, dash))
				_band(surfaces[yellow], at, side, 0.0, CENTER_LINE * 0.5, LIFT + 0.01, middles, line - SHARED)
			var round_it := PackedVector3Array()
			for tip: String in ["a", "b"]:
				if corners.has([number, tip]) and (start == 0 if tip == "a" else end == points.size() - 1):
					round_it.append_array(corners[[number, tip]][0])
					surfaces[white].append_array(corners[[number, tip]][1])
			run = _add(surfaces, asphalt, round_it, half, look, index, run)
			index += 1
			start = end


## A piece of road as a node of its own. half: how far the asphalt's edges are from the
## road's middle. corner: asphalt that is no road's in particular, and that no tyres have worn.
## run: how far along its road it begins. Returns how far along it ends.
func _add(surfaces: Dictionary, asphalt: Color, corner: PackedVector3Array, half: float, look: Material, index: int, run: float) -> float:
	var verts := PackedVector3Array()
	var across := PackedVector2Array()
	var colors := PackedColorArray()
	var parts := [[surfaces[asphalt], asphalt, Vector2.ZERO], [corner, asphalt, Vector2(100.0, 0.0)]]
	for color: Color in surfaces:
		if color != asphalt:
			parts.append([surfaces[color], color, Vector2(0.0, -1.0)])
	for part: Array in parts:
		var theirs: PackedVector3Array = part[0]
		verts.append_array(theirs)
		var same := PackedColorArray()
		same.resize(theirs.size())
		same.fill(part[1])
		colors.append_array(same)
		var flat := PackedVector2Array()
		flat.resize(theirs.size())
		flat.fill(part[2])
		across.append_array(flat)
	for v in range(0, (surfaces[asphalt] as PackedVector3Array).size(), 6):
		# (_strip's six corners: left, left, right, right, left, right, the second and the last two further on)
		var on := run + ((verts[v] + verts[v + 2]) * 0.5).distance_to((verts[v + 1] + verts[v + 5]) * 0.5)
		for k in 6:
			across[v + k] = Vector2(-half if k in [0, 1, 4] else half, on if k in [1, 4, 5] else run)
		run = on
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
	return run


# --- Where roads meet -------------------------------------------------------------------------

## node -> the ends of road there: {edge: its road's number, end ("a" or "b"), at, next: its
## first two points from there, out: which way it leaves, on: which of these it goes on as
## (-1: none)}.
static func _arms(network: RefCounted) -> Dictionary:
	var at := {}
	for number: int in network.edges.size():
		var edge: Dictionary = network.edges[number]
		var points: PackedVector3Array = edge["points"]
		for one: Array in [["a", points[0], points[1]], ["b", points[-1], points[-2]]]:
			var node: int = edge[one[0]]
			if not at.has(node):
				at[node] = []
			var out: Vector3 = (one[2] - one[1]) * Vector3(1, 0, 1)
			at[node].append({"edge": number, "end": one[0], "at": one[1], "next": one[2], "out": out.normalized(), "on": -1})
	for node: int in at:
		var here: Array = at[node]
		var pairs := []
		for i in here.size():
			for j in i:
				var straight: float = -(here[i]["out"] as Vector3).dot(here[j]["out"])
				if straight > ONWARD and (here[i]["at"] as Vector3).distance_to(here[j]["at"]) < 0.5:
					pairs.append([straight, i, j])
		pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		for pair: Array in pairs:
			if here[pair[1]]["on"] < 0 and here[pair[2]]["on"] < 0:
				here[pair[1]]["on"] = pair[2]
				here[pair[2]]["on"] = pair[1]
	return at


## Where a road comes from before one of its ends: along the one it goes on as, so that the
## two are one curve, or else straight; and that one's number (-1: none).
static func _beyond(here: Array, number: int, end: String) -> Array:
	for arm: Dictionary in here:
		if arm["edge"] == number and arm["end"] == end:
			if arm["on"] >= 0:
				return [here[arm["on"]]["next"], here[arm["on"]]["edge"]]
			return [arm["at"] * 2.0 - arm["next"], -1]
	return []


## Every stretch of road by where it is: cell -> [{a, b, way: its direction, edge: its road's
## number, k: which of its stretches, last: whether it is the road's last}].
static func _stretches(network: RefCounted) -> Dictionary:
	var out := {}
	for number: int in network.edges.size():
		var points: PackedVector3Array = network.edges[number]["points"]
		for k in points.size() - 1:
			var a := points[k] * Vector3(1, 0, 1)
			var b := points[k + 1] * Vector3(1, 0, 1)
			var cell := Vector2i(floori((a.x + b.x) * 0.5 / CELL), floori((a.z + b.z) * 0.5 / CELL))
			if not out.has(cell):
				out[cell] = []
			out[cell].append({"a": a, "b": b, "way": (b - a).normalized(), "edge": number, "k": k, "last": k == points.size() - 2})
	return out


## The stretches of other roads whose asphalt may lie under the one from a to b.
static func _beside(all: Dictionary, a: Vector3, b: Vector3, number: int, reach: float) -> Array:
	var out := []
	var middle := (a + b) * Vector3(0.5, 0, 0.5)
	var cell := Vector2i(floori(middle.x / CELL), floori(middle.z / CELL))
	for x in range(-1, 2):
		for z in range(-1, 2):
			for one: Dictionary in all.get(cell + Vector2i(x, z), []):
				if one["edge"] != number and Geometry3D.get_closest_point_to_segment(middle, one["a"], one["b"]).distance_to(middle) < reach + a.distance_to(b) * 0.5:
					out.append(one)
	return out


## Whether a point is less than `reach` from the middle of one of these stretches (and not
## out past the end of its road).
static func _on_another(others: Array, p: Vector3, reach: float) -> bool:
	for one: Dictionary in others:
		var along: Vector3 = one["b"] - one["a"]
		var from: Vector3 = p * Vector3(1, 0, 1) - one["a"]
		var t := from.dot(along) / maxf(along.length_squared(), 0.01)
		if (t < 0.0 and one["k"] == 0) or (t > 1.0 and one["last"]):
			continue
		if from.distance_to(along * clampf(t, 0.0, 1.0)) < reach:
			return true
	return false


## The outside of the corner where roads meet at an angle: round, with the edge line going on
## round it from the one road to the other. (Where two of them go on as one, their curve is
## the outside.) [asphalt, paint]
static func _corner(here: Array, half: float, line: float) -> Array:
	var ground := PackedVector3Array()
	var paint := PackedVector3Array()
	if here.size() < 2 or here.any(func(arm: Dictionary) -> bool: return arm["on"] >= 0):
		return [ground, paint]
	var middle: Vector3 = here[0]["at"]
	var steps := 60
	var up := Vector3(0, LIFT - 0.02, 0)
	var over := Vector3(0, LIFT + 0.01, 0)
	for k in steps:
		var a := Vector3(cos(TAU * k / steps), 0, sin(TAU * k / steps))
		var b := Vector3(cos(TAU * (k + 1) / steps), 0, sin(TAU * (k + 1) / steps))
		if here.any(func(arm: Dictionary) -> bool: return (a + b).dot(arm["out"]) > 0.0):
			continue
		ground.append_array([middle + up, middle + a * half + up, middle + b * half + up])
		var near := line - EDGE_LINE * 0.5
		var far := line + EDGE_LINE * 0.5
		paint.append_array([middle + a * far + over, middle + b * far + over, middle + a * near + over,
			middle + a * near + over, middle + b * far + over, middle + b * near + over])
	return [ground, paint]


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


## In how many steps the road is measured from point k to the next, by how far it turns
## there: as much at both ends in an even bend, and where it leaves one end straight it first
## swings the other way, so the larger of the two counts double.
static func _steps(way: PackedVector3Array, headings: PackedVector3Array, k: int) -> int:
	var straight := (way[k + 2] - way[k + 1]) * Vector3(1, 0, 1)
	return clampi(ceili(4.0 * maxf(headings[k + 1].angle_to(straight), headings[k + 2].angle_to(straight)) / TURN), 1, STEPS)


## A band along the steps `at` (`side` is the way across at each), `middle` off the road's
## middle and `reach` to either side of that, but not within `clear` of the
## middle of `others`: in even pieces that turn about TURN each at most.
static func _band(out: PackedVector3Array, at: PackedVector3Array, side: PackedVector3Array, middle: float, reach: float, lift: float, others: Array, clear: float) -> void:
	var steps := at.size() - 1
	var turns := PackedFloat32Array()
	var all := 0.0
	for n in steps:
		turns.append(side[n].angle_to(side[n + 1]) if steps > 1 else 0.0)
		all += turns[n]
	var each := all / maxf(ceilf(all / TURN - 0.01), 1.0) + 0.001
	var from := -1
	var turned := 0.0
	for n in steps:
		if not others.is_empty() and _on_another(others, (at[n] + at[n + 1]) * 0.5 + (side[n] + side[n + 1]) * 0.5 * middle, clear):
			if from >= 0:
				_strip(out, at[from], at[n], side[from], side[n], middle - reach, middle + reach, lift)
			from = -1
			continue
		if from >= 0 and turned + turns[n] * 0.5 > each:
			_strip(out, at[from], at[n], side[from], side[n], middle - reach, middle + reach, lift)
			from = -1
		if from < 0:
			from = n
			turned = 0.0
		turned += turns[n]
	if from >= 0:
		_strip(out, at[from], at[steps], side[from], side[steps], middle - reach, middle + reach, lift)


## A flat band from offset `left` to `right` across the road, between points a and b.
static func _strip(out: PackedVector3Array, a: Vector3, b: Vector3, side_a: Vector3, side_b: Vector3, left: float, right: float, lift: float) -> void:
	var up := Vector3(0, lift, 0)
	var a0 := a + side_a * left + up
	var a1 := a + side_a * right + up
	var b0 := b + side_b * left + up
	var b1 := b + side_b * right + up
	out.append_array([a0, b0, a1, a1, b0, b1])
