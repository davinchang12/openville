extends RefCounted
## Bridges where roads cross water: a concrete deck under the asphalt, railings along both
## edges, and pairs of piers down to the bed. The deck follows the road segment by segment
## with a matching collision box, so cars drive across the way they drive on land.

const MeshBatcher := preload("res://core/mesh_batcher.gd")

const THICKNESS := 0.8
const RAIL_HEIGHT := 1.0
const PIER_EVERY := 3  # road points between pier pairs


## Returns a node with every bridge, or null if no road crosses water. Its "spans" meta is
## the number of separate bridges, "length" their total length in meters.
static func build(net: RefCounted, gen: RefCounted) -> Node3D:
	var root := Node3D.new()
	root.name = "Bridges"
	var body := StaticBody3D.new()
	root.add_child(body)
	var batch := MeshBatcher.new()
	var deck_mat := Materials.get_material(Color("9c9a94"), "concrete")
	var rail_mat := Materials.get_material(Color("b8bcc2"), "metal")
	var pier_mat := Materials.get_material(Color("8a8780"), "concrete")
	var width: float = net.HALF_WIDTH * 2.0 + 1.0
	var spans := 0
	var length := 0.0
	for edge in net.edges:
		var points: PackedVector3Array = edge["points"]
		var deck: PackedByteArray = edge["deck"]
		var on_span := false
		for k in points.size() - 1:
			if not (deck[k] and deck[k + 1]):
				on_span = false
				continue
			if not on_span:
				spans += 1
				on_span = true
			var a := points[k]
			var b := points[k + 1]
			var along := b - a
			length += along.length()
			var basis := Basis.looking_at(along.normalized(), Vector3.UP)
			var mid := (a + b) * 0.5
			var segment := along.length() + 0.3
			# Deck: its top is the road surface.
			var deck_xf := Transform3D(basis, mid - basis.y * THICKNESS * 0.5)
			batch.add("box", deck_xf * Transform3D(Basis.from_scale(Vector3(width, THICKNESS, segment)), Vector3.ZERO), deck_mat)
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(width, THICKNESS, segment)
			shape.shape = box
			shape.transform = deck_xf
			body.add_child(shape)
			for side in [-1.0, 1.0]:
				var rail_xf := Transform3D(basis, mid + basis.x * side * (width * 0.5 - 0.15) + basis.y * RAIL_HEIGHT * 0.5)
				batch.add("box", rail_xf * Transform3D(Basis.from_scale(Vector3(0.2, RAIL_HEIGHT, segment)), Vector3.ZERO), rail_mat)
				var rail_shape := CollisionShape3D.new()
				var rail_box := BoxShape3D.new()
				rail_box.size = Vector3(0.2, RAIL_HEIGHT, segment)
				rail_shape.shape = rail_box
				rail_shape.transform = rail_xf
				body.add_child(rail_shape)
			if k % PIER_EVERY == 0:
				for side in [-1.0, 1.0]:
					var top: Vector3 = a + basis.x * side * (width * 0.3) - Vector3(0, THICKNESS, 0)
					var bed: float = gen.height(top.x, top.z) - 1.0
					if bed < top.y - 0.5:
						var h: float = top.y - bed
						batch.add("cylinder", Transform3D(Basis.from_scale(Vector3(1.3, h, 1.3)), Vector3(top.x, bed + h * 0.5, top.z)), pier_mat)
	if spans == 0:
		return null
	root.add_child(batch.build("Spans"))
	root.set_meta("spans", spans)
	root.set_meta("length", length)
	return root
