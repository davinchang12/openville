extends RigidBody3D
## Street furniture a car can knock over: a bin, a sign post, a hydrant, a planter, a bench,
## a bus shelter. It stands still (frozen) and solid like anything else until a vehicle hits
## it, then tumbles with the hit and settles. Walking into it just bumps you; only vehicles
## knock it loose. Once knocked, it is debris (layer 16) that only collides with the ground.
## Its front (where a bench looks) is -Z.

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const StreetKit := preload("res://core/street_kit.gd")

## "box": how big it is for bumping into, standing on the ground.
const KINDS := {
	"bin": {"mass": 25.0, "box": Vector3(0.55, 0.96, 0.55)},
	"sign": {"mass": 15.0, "box": Vector3(0.6, 2.45, 0.2)},
	"hydrant": {"mass": 45.0, "box": Vector3(0.36, 0.8, 0.36)},
	"planter": {"mass": 90.0, "box": Vector3(1.5, 0.8, 0.6)},
	"bench": {"mass": 40.0, "box": Vector3(1.7, 0.8, 0.55)},
	"shelter": {"mass": 140.0, "box": Vector3(3.0, 2.4, 0.25)},
}
const VISIBLE_UP_TO := 90.0

static var _meshes: Dictionary = {}

var kind := "bin"
var knocked := false


func setup(p_kind: String, pos: Vector3, yaw: float) -> void:
	kind = p_kind
	name = kind.capitalize()
	add_to_group("prop")
	collision_layer = 8
	collision_mask = 1 | 4 | 8
	var looks: Dictionary = KINDS.get(kind, KINDS["bin"])
	mass = float(looks["mass"])
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	can_sleep = true
	position = pos
	rotation.y = yaw
	var visual := MeshInstance3D.new()
	visual.mesh = mesh_of(kind)
	visual.visibility_range_end = VISIBLE_UP_TO
	add_child(visual)
	var shape := BoxShape3D.new()
	shape.size = looks["box"]
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = Vector3(0, shape.size.y * 0.5, 0)
	add_child(collider)


## One mesh for all of a kind.
static func mesh_of(what: String) -> Mesh:
	if not _meshes.has(what):
		var batch := MeshBatcher.new()
		var put := func(shape: Array, at: Transform3D, color: String, stuff := "plastic") -> void:
			batch.put(shape, at, Color(color), stuff)
		match what:
			"sign":
				put.call(StreetKit.unit("rod"), StreetKit.sized(Vector3(0.07, 2.4, 0.07), Vector3(0, 1.2, 0)), "c9ccd1")
				var plate := CityShapes.extrude(CityShapes.plan(0.62, 0.62, [0.12, 0.12, 0.12, 0.12], 3), -0.02, 0.02, true, true)
				put.call(plate, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 2.12, 0)), "1f5fa8")
				put.call(CityShapes.letters("P", 72), StreetKit.sized(Vector3.ONE, Vector3(0, 2.12, -0.035)), "f4f4f0")
			"hydrant":
				put.call(_turned([Vector2(0.17, 0.0), Vector2(0.17, 0.06), Vector2(0.115, 0.08), Vector2(0.105, 0.5), Vector2(0.15, 0.53), Vector2(0.15, 0.58), Vector2(0.11, 0.68), Vector2(0.05, 0.75), Vector2(0.05, 0.8), Vector2(0.0, 0.81)]), Transform3D.IDENTITY, "e8b923")
				put.call(StreetKit.unit("drum"), StreetKit.sized(Vector3(0.12, 0.36, 0.12), Vector3(0, 0.42, 0), Vector3(0, 0, 90)), "c8382f")
				put.call(StreetKit.unit("drum"), StreetKit.sized(Vector3(0.15, 0.16, 0.15), Vector3(0, 0.38, -0.13), Vector3(90, 0, 0)), "c8382f")
			"planter":
				put.call(CityShapes.extrude(CityShapes.plan(1.5, 0.6, [0.28, 0.28, 0.28, 0.28], 4), 0.0, 0.48), Transform3D.IDENTITY, "e9e2d2", "paint")
				for k in 5:
					put.call(StreetKit.unit("bush"), StreetKit.sized(Vector3(0.52, 0.46 + 0.16 * (k % 2), 0.5), Vector3(-0.52 + k * 0.26, 0.58, 0.03 * (k % 3 - 1))), ["4c8a3d", "e0567a", "5a9a45", "f2b23c", "4c8a3d"][k], "foliage")
			"bench":
				# Seat and back in one bent sheet of slats, on two hoops.
				var curve := PackedVector2Array([Vector2(-0.26, 0.36), Vector2(-0.24, 0.43), Vector2(0.1, 0.41), Vector2(0.17, 0.46), Vector2(0.27, 0.82), Vector2(0.3, 0.81), Vector2(0.21, 0.42), Vector2(0.12, 0.37), Vector2(-0.22, 0.39)])
				put.call(CityShapes.sweep(curve, PackedFloat32Array([-0.85, 0.85])), Transform3D.IDENTITY, "b07a4b", "paint")
				for x: float in [-0.62, 0.62]:
					var hoop := PackedVector3Array([Vector3(x, 0, -0.24), Vector3(x, 0.3, -0.22), Vector3(x, 0.37, -0.1), Vector3(x, 0.37, 0.12), Vector3(x, 0.3, 0.22), Vector3(x, 0, 0.26)])
					put.call(CityShapes.tube(hoop, PackedFloat32Array([0.03]), 4), Transform3D.IDENTITY, "3a3d42")
			"shelter":
				var roof := PackedVector2Array([Vector2(0.2, 2.28), Vector2(-0.4, 2.4), Vector2(-1.0, 2.36), Vector2(-1.12, 2.4), Vector2(-1.0, 2.44), Vector2(-0.4, 2.48), Vector2(0.2, 2.36), Vector2(0.2, 2.28)])
				put.call(CityShapes.sweep(roof, PackedFloat32Array([-1.6, 1.6])), Transform3D.IDENTITY, "2ea3a0")
				for x: float in [-1.4, 0.0, 1.4]:
					put.call(CityShapes.tube(PackedVector3Array([Vector3(x, 0, 0.1), Vector3(x, 2.0, 0.1), Vector3(x, 2.3, -0.05), Vector3(x, 2.38, -0.4)]), PackedFloat32Array([0.04]), 4), Transform3D.IDENTITY, "dfe3e2")
				put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(2.8, 1.5, 0.03), Vector3(0, 1.2, 0.12)), "8fb7c0", "glass")
				put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(2.2, 0.07, 0.4), Vector3(-0.2, 0.46, -0.14)), "b07a4b", "paint")
				put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(0.08, 1.7, 0.9), Vector3(1.42, 1.15, -0.35)), "f4f0e6", "paint")
				for side: float in [-1.0, 1.0]:
					put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(0.012, 1.5, 0.76), Vector3(1.42 + side * 0.045, 1.15, -0.35)), "2ea3a0", "paint")
					put.call(StreetKit.unit("disc"), StreetKit.sized(Vector3(0.5, 0.5, 1.0), Vector3(1.42 + side * 0.06, 1.3, -0.35), Vector3(0, -90 * side, 0)), "ffb13d", "paint")
			_:
				put.call(_turned([Vector2(0.21, 0.0), Vector2(0.27, 0.1), Vector2(0.275, 0.72), Vector2(0.3, 0.74), Vector2(0.3, 0.8), Vector2(0.22, 0.9), Vector2(0.1, 0.95), Vector2(0.0, 0.96)]), Transform3D.IDENTITY, "2e8b57")
				put.call(StreetKit.unit("drum"), StreetKit.sized(Vector3(0.565, 0.1, 0.565), Vector3(0, 0.52, 0)), "f0ece0")
				put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(0.3, 0.1, 0.06), Vector3(0, 0.77, -0.285)), "1c1c1f")
		_meshes[what] = batch.build().mesh
	return _meshes[what]


## Turned on a lathe: (radius, height) points from the foot up.
static func _turned(outline: Array) -> Array:
	var up := PackedVector3Array()
	var radii := PackedFloat32Array()
	for p: Vector2 in outline:
		up.append(Vector3(0, p.y, 0))
		radii.append(p.x)
	return CityShapes.tube(up, radii, 10)


## Hit by a vehicle moving at `velocity`: off it goes, spinning a little.
func knock(velocity: Vector3, at: Vector3) -> void:
	var flat := Vector3(velocity.x, 0, velocity.z)
	if flat.length() < 1.5:
		return
	if not knocked:
		knocked = true
		freeze = false
		# Debris from now on: it tumbles on the ground but nothing drives into it again.
		# (A car resting on a tumbling bin pushed it, and it the car, up into the sky.)
		collision_layer = 16
		collision_mask = 1
		Audio.play_at("sounds/crash.wav", global_position, -14.0, 1.6)
	apply_impulse(flat * mass * 0.5 + Vector3.UP * mass * 2.0, at - global_position + Vector3.UP * 0.6)
