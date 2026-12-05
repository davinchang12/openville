extends RefCounted
## Builds a low-poly city grid from a region's "city" settings.
##
## The layout is deterministic (seeded), so every player with the same region data gets the
## same city. That is what lets save files store only *changes* instead of the whole world.
##
## Grid: roads are centered on x/z = i * cell (cell = block_size + road_width). Block (i, j)
## spans [i * cell + road/2, (i + 1) * cell - road/2] on each axis.


static func build(cfg: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "City"
	var collision := StaticBody3D.new()
	collision.name = "CityCollision"
	root.add_child(collision)

	var blocks_x := int(cfg.get("blocks_x", 3))
	var blocks_z := int(cfg.get("blocks_z", 3))
	var block := float(cfg.get("block_size", 40.0))
	var road := float(cfg.get("road_width", 12.0))
	var walk := float(cfg.get("sidewalk_width", 3.0))
	var cell := block + road
	var heights: Array = cfg.get("building_height", [5, 25])
	var colors: Array = cfg.get("building_colors", ["wall_cream"])
	var park_chance := float(cfg.get("park_chance", 0.15))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 1))

	# Ground: asphalt under the whole grid, grass beyond it. One collider for everything.
	var min_xz := -road * 0.5
	var max_x := blocks_x * cell + road * 0.5
	var max_z := blocks_z * cell + road * 0.5
	var margin := 40.0
	var size_x := max_x - min_xz
	var size_z := max_z - min_xz
	var center := Vector3((min_xz + max_x) * 0.5, -0.05, (min_xz + max_z) * 0.5)
	_box(root, center + Vector3(0, -0.01, 0), Vector3(size_x + margin * 2, 0.1, size_z + margin * 2), "grass")
	_box(root, center, Vector3(size_x, 0.1, size_z), "asphalt")
	_collider(collision, center + Vector3(0, -0.45, 0), Vector3(size_x + margin * 2, 1.0, size_z + margin * 2))
	# Invisible walls at the edge of the grass so nobody falls off the world.
	var wall_h := 6.0
	var outer_x := size_x + margin * 2
	var outer_z := size_z + margin * 2
	_collider(collision, center + Vector3(0, wall_h * 0.5, outer_z * 0.5), Vector3(outer_x, wall_h, 1))
	_collider(collision, center + Vector3(0, wall_h * 0.5, -outer_z * 0.5), Vector3(outer_x, wall_h, 1))
	_collider(collision, center + Vector3(outer_x * 0.5, wall_h * 0.5, 0), Vector3(1, wall_h, outer_z))
	_collider(collision, center + Vector3(-outer_x * 0.5, wall_h * 0.5, 0), Vector3(1, wall_h, outer_z))

	for ix in blocks_x:
		for iz in blocks_z:
			var x0 := ix * cell + road * 0.5
			var z0 := iz * cell + road * 0.5
			# Sidewalk: a thin visual slab. It has no collider of its own, so walking and
			# driving onto it is seamless (no curb to get stuck on).
			_box(root, Vector3(x0 + block * 0.5, 0.03, z0 + block * 0.5), Vector3(block, 0.06, block), "sidewalk")
			var inner := block - walk * 2.0
			var ix0 := x0 + walk
			var iz0 := z0 + walk
			if rng.randf() < park_chance:
				_box(root, Vector3(ix0 + inner * 0.5, 0.07, iz0 + inner * 0.5), Vector3(inner, 0.04, inner), "grass")
				for t in 6:
					var pos := Vector3(ix0 + rng.randf_range(3, inner - 3), 0, iz0 + rng.randf_range(3, inner - 3))
					_tree(root, collision, pos, rng.randf_range(0.8, 1.3))
				continue
			# Split the block into lots, each with one building.
			var lots_x := rng.randi_range(2, 3)
			var lots_z := rng.randi_range(2, 3)
			var lot_w := inner / lots_x
			var lot_d := inner / lots_z
			for lx in lots_x:
				for lz in lots_z:
					var gap := 0.6
					var w := lot_w - gap
					var d := lot_d - gap
					var h := rng.randf_range(float(heights[0]), float(heights[1]))
					var base := Vector3(ix0 + lot_w * (lx + 0.5), 0, iz0 + lot_d * (lz + 0.5))
					var wall := String(colors[rng.randi() % colors.size()])
					_box(root, base + Vector3(0, h * 0.5, 0), Vector3(w, h, d), wall)
					_box(root, base + Vector3(0, h + 0.15, 0), Vector3(w + 0.3, 0.3, d + 0.3), "roof")
					# A dark band at street level reads as shop fronts from a distance.
					_box(root, base + Vector3(0, 1.4, 0), Vector3(w + 0.02, 1.6, d + 0.02), "glass")
					_collider(collision, base + Vector3(0, h * 0.5, 0), Vector3(w, h, d))

	_road_markings(root, blocks_x, blocks_z, cell, road)
	return root


static func _box(parent: Node3D, pos: Vector3, size: Vector3, color_name: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = Content.material(color_name)
	instance.position = pos
	parent.add_child(instance)
	return instance


static func _collider(body: StaticBody3D, pos: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = pos
	body.add_child(node)


static func _tree(parent: Node3D, collision: StaticBody3D, pos: Vector3, scale_factor: float) -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.15 * scale_factor
	trunk.bottom_radius = 0.2 * scale_factor
	trunk.height = 2.2 * scale_factor
	trunk.radial_segments = 6
	var trunk_node := MeshInstance3D.new()
	trunk_node.mesh = trunk
	trunk_node.material_override = Content.material("trunk")
	trunk_node.position = pos + Vector3(0, trunk.height * 0.5, 0)
	parent.add_child(trunk_node)
	var crown := SphereMesh.new()
	crown.radius = 1.4 * scale_factor
	crown.height = 2.4 * scale_factor
	crown.radial_segments = 8
	crown.rings = 4
	var crown_node := MeshInstance3D.new()
	crown_node.mesh = crown
	crown_node.material_override = Content.material("leaf")
	crown_node.position = pos + Vector3(0, trunk.height + 0.8 * scale_factor, 0)
	parent.add_child(crown_node)
	_collider(collision, pos + Vector3(0, 1.0, 0), Vector3(0.4, 2.0, 0.4) * scale_factor)


## Dashed center lines drawn with one MultiMesh: thousands of dashes, a single draw call.
static func _road_markings(root: Node3D, blocks_x: int, blocks_z: int, cell: float, road: float) -> void:
	var dash := BoxMesh.new()
	dash.size = Vector3(0.15, 0.02, 2.0)
	var spacing := 5.0
	var transforms: Array[Transform3D] = []
	var length_x := blocks_x * cell
	var length_z := blocks_z * cell
	for i in blocks_x + 1:
		var z := road * 0.5
		while z < length_z - road * 0.5:
			if fposmod(z, cell) > road * 0.5 and fposmod(z, cell) < cell - road * 0.5:
				transforms.append(Transform3D(Basis(), Vector3(i * cell, 0.01, z)))
			z += spacing
	for j in blocks_z + 1:
		var x := road * 0.5
		while x < length_x - road * 0.5:
			if fposmod(x, cell) > road * 0.5 and fposmod(x, cell) < cell - road * 0.5:
				transforms.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, 0.01, j * cell)))
			x += spacing
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = dash
	multimesh.instance_count = transforms.size()
	for k in transforms.size():
		multimesh.set_instance_transform(k, transforms[k])
	var node := MultiMeshInstance3D.new()
	node.name = "RoadMarkings"
	node.multimesh = multimesh
	node.material_override = Content.material("road_line")
	root.add_child(node)
