extends Node3D
## Draws the roads of a RoadNetwork: an asphalt ribbon with edge lines and a dashed center
## line, laid just above the graded ground (the ground itself carries the collision).
## Each road is cut into chunks of about 256 m, so chunks out of view are culled; a chunk is
## one draw, the paint on it told from the asphalt by its color and its UV.y (road.gdshader).

const CHUNK_POINTS := 32
const LIFT := 0.08
const EDGE_LINE := 0.15
const CENTER_LINE := 0.14
const DASH := 4.0


func setup(network: RefCounted) -> void:
	var look: Material = Materials.road_material(Color.WHITE)
	var asphalt := Content.color("asphalt")
	var white := Content.color("road_line")
	var yellow := Content.color("yellow")
	var half: float = network.HALF_WIDTH
	var index := 0
	for edge in network.edges:
		var points: PackedVector3Array = edge["points"]
		var start := 0
		while start < points.size() - 1:
			var end := mini(start + CHUNK_POINTS, points.size() - 1)
			var surfaces := {asphalt: PackedVector3Array(), white: PackedVector3Array(), yellow: PackedVector3Array()}
			for k in range(start, end):
				var a := points[k]
				var b := points[k + 1]
				var side_a := _side(points, k)
				var side_b := _side(points, k + 1)
				_strip(surfaces[asphalt], a, b, side_a, side_b, -half, half, LIFT)
				for s in [-1.0, 1.0]:
					var o: float = s * (half - 0.35)
					_strip(surfaces[white], a, b, side_a, side_b, o - EDGE_LINE * 0.5, o + EDGE_LINE * 0.5, LIFT + 0.01)
				# Dashes: the first DASH meters of every segment.
				var t := minf(1.0, DASH / maxf(a.distance_to(b), 0.01))
				_strip(surfaces[yellow], a, a.lerp(b, t), side_a, side_a.lerp(side_b, t), -CENTER_LINE * 0.5, CENTER_LINE * 0.5, LIFT + 0.01)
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


## Unit vector across the road at point k (pointing to the right of travel).
static func _side(points: PackedVector3Array, k: int) -> Vector3:
	var before := points[maxi(k - 1, 0)]
	var after := points[mini(k + 1, points.size() - 1)]
	var forward := after - before
	forward.y = 0.0
	forward = forward.normalized()
	return Vector3(-forward.z, 0, forward.x)


## A flat band from offset `left` to `right` across the road, between points a and b.
static func _strip(out: PackedVector3Array, a: Vector3, b: Vector3, side_a: Vector3, side_b: Vector3, left: float, right: float, lift: float) -> void:
	var up := Vector3(0, lift, 0)
	var a0 := a + side_a * left + up
	var a1 := a + side_a * right + up
	var b0 := b + side_b * left + up
	var b1 := b + side_b * right + up
	out.append_array([a0, b0, a1, a1, b0, b1])
