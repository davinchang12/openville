extends RefCounted
## What a tactical team wears over their clothes: a vest with its pouches, on the bone of
## the chest, and a helmet with its visor, on that of the head. Two meshes, made once and
## shared by everyone who wears them.

const Body := preload("res://core/body_mesh.gd")
const Shapes := preload("res://core/shapes.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")

const VEST := Color("33383d")
const POUCH := Color("3f464b")
const HELMET := Color("2a2e33")
const VISOR := Color("5d7484")
const PATCH := Color("d9dde0")

static var _vest: Mesh
static var _helmet: Mesh


## Puts it on someone who is already dressed (a Humanoid that is ready).
static func wear(body: Node3D) -> void:
	if _vest == null:
		_vest = _make_vest()
		_helmet = _make_helmet()
	var joints := Body.joints(false)
	for piece: Array in [[Body.SPINE, _vest], [Body.HEAD, _helmet]]:
		var on := BoneAttachment3D.new()
		on.bone_name = Body.NAMES[piece[0]]
		body._pelvis.add_child(on)
		var shown := MeshInstance3D.new()
		shown.mesh = piece[1]
		shown.position = -joints[piece[0]]
		shown.visibility_range_end = 70.0
		on.add_child(shown)


## Level rings, each [height, half width, half depth, middle z], as a skin.
static func _skin(rows: Array, corner: float) -> Array:
	var rings: Array[PackedVector3Array] = []
	for row: Array in rows:
		var ring := PackedVector3Array()
		for k in 18:
			var a := TAU * k / 18.0
			var x := signf(cos(a)) * pow(absf(cos(a)), corner) * float(row[1])
			var z := signf(sin(a)) * pow(absf(sin(a)), corner) * float(row[2])
			ring.append(Vector3(x, row[0], float(row[3]) - z))
		rings.append(ring)
	return Shapes.loft(rings)


static func _make_vest() -> Mesh:
	var batch := MeshBatcher.new()
	batch.put(_skin([[1.075, 0.158, 0.125, 0.0], [1.095, 0.178, 0.146, 0.0], [1.2, 0.182, 0.153, -0.002], [1.32, 0.186, 0.158, -0.004], [1.385, 0.172, 0.15, -0.002], [1.44, 0.128, 0.118, 0.004], [1.455, 0.112, 0.1, 0.006]], 0.72), Transform3D(), VEST, "cloth")
	# Three pouches across the front, one on the back, and a pale patch on both sides.
	for x: float in [-0.088, 0.0, 0.088]:
		batch.put(Shapes.rounded_box(Vector3(0.074, 0.115, 0.05), 0.014), Transform3D(Basis.IDENTITY, Vector3(x, 1.165, -0.158)), POUCH, "cloth")
	batch.put(Shapes.rounded_box(Vector3(0.22, 0.2, 0.06), 0.02), Transform3D(Basis.IDENTITY, Vector3(0, 1.19, 0.155)), POUCH, "cloth")
	batch.put(Shapes.rounded_box(Vector3(0.17, 0.045, 0.012), 0.005), Transform3D(Basis.IDENTITY, Vector3(0, 1.325, -0.162)), PATCH, "cloth")
	batch.put(Shapes.rounded_box(Vector3(0.23, 0.055, 0.012), 0.005), Transform3D(Basis.IDENTITY, Vector3(0, 1.345, 0.152)), PATCH, "cloth")
	for side: float in [-1.0, 1.0]:
		batch.put(Shapes.rounded_box(Vector3(0.09, 0.05, 0.16), 0.02), Transform3D(Basis(Vector3.BACK, side * -0.35), Vector3(side * 0.165, 1.44, 0.0)), VEST, "cloth")
	return batch.build("Vest").mesh


static func _make_helmet() -> Mesh:
	var batch := MeshBatcher.new()
	batch.put(_skin([[1.655, 0.092, 0.108, 0.022], [1.67, 0.104, 0.122, 0.018], [1.71, 0.110, 0.132, 0.010], [1.755, 0.104, 0.127, 0.006], [1.795, 0.083, 0.103, 0.006], [1.82, 0.05, 0.064, 0.006], [1.829, 0.012, 0.016, 0.006]], 0.95), Transform3D(), HELMET, "plastic")
	for side: float in [-1.0, 1.0]:
		batch.put(Shapes.rounded_box(Vector3(0.026, 0.085, 0.075), 0.012), Transform3D(Basis.IDENTITY, Vector3(side * 0.094, 1.625, 0.012)), HELMET, "plastic")
	# The visor, pushed up onto the brow.
	var rings: Array[PackedVector3Array] = []
	for row: Array in [[1.692, 0.103, 0.0], [1.712, 0.113, 0.012], [1.748, 0.113, 0.008], [1.762, 0.103, -0.004]]:
		var ring := PackedVector3Array()
		for k in 9:
			var a := lerpf(-1.15, 1.15, k / 8.0)
			ring.append(Vector3(sin(a) * float(row[1]), row[0], 0.006 - cos(a) * (0.128 + float(row[2]))))
		for k in range(8, -1, -1):
			var a := lerpf(-1.15, 1.15, k / 8.0)
			ring.append(Vector3(sin(a) * (float(row[1]) - 0.01), row[0], 0.006 - cos(a) * (0.116 + float(row[2]))))
		ring.reverse()  # (round the way a skin going up wants it: see Shapes.loft)
		rings.append(ring)
	batch.put(Shapes.loft(rings), Transform3D(), VISOR, "plastic")
	return batch.build("Helmet").mesh
