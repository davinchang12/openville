extends Node3D
## Draws the roads of a RoadNetwork: an asphalt ribbon with edge lines and a dashed center
## line, laid just above the graded ground (the ground itself carries the collision).
## Each road is cut into chunks of about 256 m, so chunks out of view are culled.

const CHUNK_POINTS := 32
const LIFT := 0.08
const EDGE_LINE := 0.15
const CENTER_LINE := 0.14
const DASH := 4.0


func setup(network: RefCounted) -> void:
	var asphalt := _material(Content.color("asphalt"), 1.0)
	var white := _material(Content.color("road_line"), 0.0)
	var yellow := _material(Content.color("yellow"), 0.0)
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
			var mesh := ArrayMesh.new()
			for material in surfaces:
				var verts: PackedVector3Array = surfaces[material]
				var normals := PackedVector3Array()
				normals.resize(verts.size())
				normals.fill(Vector3.UP)
				var arrays := []
				arrays.resize(Mesh.ARRAY_MAX)
				arrays[Mesh.ARRAY_VERTEX] = verts
				arrays[Mesh.ARRAY_NORMAL] = normals
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				mesh.surface_set_material(mesh.get_surface_count() - 1, material)
			var instance := MeshInstance3D.new()
			instance.name = "Road_%d" % index
			instance.mesh = mesh
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.extra_cull_margin = 3.0  # the shader lifts far road pieces
			add_child(instance)
			index += 1
			start = end


static var shader_materials: Array[ShaderMaterial] = []


static func _material(color: Color, grain: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	shader_materials.append(m)
	m.shader = preload("res://core/road.gdshader")
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("grain_amount", grain)
	m.set_shader_parameter("grain", Materials.noise_texture("asphalt", 512, 0.08, false))
	return m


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
