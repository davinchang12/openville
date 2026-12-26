extends RigidBody3D
## Street furniture a car can knock over: a bin, a sign post, a hydrant, a planter, a bench,
## a bus shelter. It stands still (frozen) and solid like anything else until a vehicle hits
## it, then tumbles with the hit and settles. Walking into it just bumps you; only vehicles
## knock it loose. Once knocked, it is debris (layer 16) that only collides with the ground.
## Its front (where a bench looks) is -Z.

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const StreetKit := preload("res://core/street_kit.gd")
const Posters := preload("res://core/posters.gd")
const Trunks := preload("res://core/trunks.gd")

## "box": how big it is for bumping into, standing on the ground.
const KINDS := {
	"bin": {"mass": 25.0, "box": Vector3(0.55, 0.96, 0.55)},
	"sign": {"mass": 15.0, "box": Vector3(0.6, 2.45, 0.2)},
	"hydrant": {"mass": 45.0, "box": Vector3(0.36, 0.8, 0.36)},
	"planter": {"mass": 90.0, "box": Vector3(1.5, 0.8, 0.6)},
	"bench": {"mass": 40.0, "box": Vector3(1.7, 0.8, 0.55)},
	"shelter": {"mass": 140.0, "box": Vector3(3.0, 2.4, 0.25)},
	"marker": {"mass": 6.0, "box": Vector3(0.14, 1.0, 0.14)},  # (these four by country roads: roadside.gd)
	"bend_sign": {"mass": 14.0, "box": Vector3(0.7, 2.2, 0.12)},
	"mailbox": {"mass": 9.0, "box": Vector3(0.26, 1.3, 0.5)},
	"rail_fence": {"mass": 45.0, "box": Vector3(4.0, 1.15, 0.14)},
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
	collision_mask = 1 | 4 | 8 | Trunks.LAYER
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
				# A plate either side of its post, and what way to go under it.
				put.call(CityShapes.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 2.46, 0)]), PackedFloat32Array([0.035]), 8, true), Transform3D.IDENTITY, "aeb3b8")
				put.call(_turned([Vector2(0.09, 0.0), Vector2(0.09, 0.03), Vector2(0.045, 0.1)]), Transform3D.IDENTITY, "8a8f94")
				for side: float in [0.0, PI]:
					var turned := Transform3D(Basis(Vector3.UP, side), Vector3.ZERO)
					var plate := func(wide: float, tall: float, round_by: float, at: Vector3, color: String) -> void:
						put.call(CityShapes.extrude(CityShapes.plan(wide, tall, [round_by, round_by, round_by, round_by], 4), -0.006, 0.006, true, true), turned * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), at), color)
					plate.call(0.62, 0.62, 0.1, Vector3(0, 2.12, -0.042), "f4f4f0")
					plate.call(0.56, 0.56, 0.08, Vector3(0, 2.12, -0.05), "1f5fa8")
					put.call(CityShapes.letters("P", 80), turned * StreetKit.sized(Vector3.ONE, Vector3(0, 2.12, -0.066)), "f4f4f0")
					plate.call(0.5, 0.2, 0.05, Vector3(0, 1.66, -0.042), "f4f4f0")
					put.call(StreetKit.unit("pane"), turned * StreetKit.sized(Vector3(0.24, 0.035, 1.0), Vector3(0, 1.66, -0.055)), "1f5fa8")
					for end: float in [-1.0, 1.0]:
						put.call(StreetKit.unit("prism"), turned * StreetKit.sized(Vector3(0.12, 0.08, 0.004), Vector3(end * 0.15, 1.66, -0.055), Vector3(0, 0, -90 * end)), "1f5fa8")
			"hydrant":
				put.call(_turned([Vector2(0.17, 0.0), Vector2(0.17, 0.06), Vector2(0.115, 0.08), Vector2(0.105, 0.5), Vector2(0.15, 0.53), Vector2(0.15, 0.58), Vector2(0.11, 0.68), Vector2(0.05, 0.75), Vector2(0.05, 0.8), Vector2(0.0, 0.81)]), Transform3D.IDENTITY, "e8b923")
				put.call(StreetKit.unit("drum"), StreetKit.sized(Vector3(0.12, 0.36, 0.12), Vector3(0, 0.42, 0), Vector3(0, 0, 90)), "c8382f")
				put.call(StreetKit.unit("drum"), StreetKit.sized(Vector3(0.15, 0.16, 0.15), Vector3(0, 0.38, -0.13), Vector3(90, 0, 0)), "c8382f")
			"planter":
				put.call(CityShapes.extrude(CityShapes.plan(1.5, 0.6, [0.28, 0.28, 0.28, 0.28], 4), 0.0, 0.48), Transform3D.IDENTITY, "e9e2d2", "paint")
				for k in 5:
					put.call(StreetKit.unit("shrub"), StreetKit.sized(Vector3(0.52, 0.46 + 0.16 * (k % 2), 0.5), Vector3(-0.52 + k * 0.26, 0.58, 0.03 * (k % 3 - 1))), ["4c8a3d", "e0567a", "5a9a45", "f2b23c", "4c8a3d"][k], "foliage")
			"bench":
				# Seat and back in one bent sheet of slats, on two hoops.
				var curve := PackedVector2Array([Vector2(-0.26, 0.36), Vector2(-0.24, 0.43), Vector2(0.1, 0.41), Vector2(0.17, 0.46), Vector2(0.27, 0.82), Vector2(0.3, 0.81), Vector2(0.21, 0.42), Vector2(0.12, 0.37), Vector2(-0.22, 0.39)])
				put.call(CityShapes.sweep(curve, PackedFloat32Array([-0.85, 0.85])), Transform3D.IDENTITY, "b07a4b", "paint")
				for x: float in [-0.62, 0.62]:
					var hoop := PackedVector3Array([Vector3(x, 0, -0.24), Vector3(x, 0.3, -0.22), Vector3(x, 0.37, -0.1), Vector3(x, 0.37, 0.12), Vector3(x, 0.3, 0.22), Vector3(x, 0, 0.26)])
					put.call(CityShapes.tube(hoop, PackedFloat32Array([0.03]), 4), Transform3D.IDENTITY, "3a3d42")
			"marker":
				put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(0.12, 1.1, 0.05), Vector3(0, 0.55, 0)), "f1f0ea")
				put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(0.124, 0.2, 0.054), Vector3(0, 0.92, 0)), "26282a")
				for side: float in [-1.0, 1.0]:
					put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(0.07, 0.13, 0.01), Vector3(0, 0.92, side * 0.029)), "ffd27a", "light")
			"bend_sign":
				# A diamond with its corners rounded off, and the road on it as it winds.
				put.call(CityShapes.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 2.3, 0)]), PackedFloat32Array([0.035]), 8, true), Transform3D.IDENTITY, "9aa1a5")
				var turned := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.UP, PI * 0.25), Vector3(0, 1.98, -0.045))
				for plate: Array in [[0.68, 0.0, "2b2a26"], [0.62, 0.006, "eeb72f"]]:
					put.call(CityShapes.extrude(CityShapes.plan(plate[0], plate[0], [0.09, 0.09, 0.09, 0.09], 3), -0.006, 0.006 + plate[1], true, true), turned, plate[2])
				var winds := PackedVector3Array()
				for k in 9:
					winds.append(Vector3(sin(k * 0.95) * 0.085, 1.76 + k * 0.055, -0.058))
				put.call(CityShapes.tube(winds, PackedFloat32Array([0.026]), 4), Transform3D.IDENTITY, "2b2a26")
			"mailbox":
				# A tin tunnel on a post that has leant for years, its flag up.
				var leant := Transform3D(Basis.from_euler(Vector3(0.03, 0, 0.05)), Vector3.ZERO)
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0, 0, 0.04), Vector3(0, 1.08, 0.04)]), PackedFloat32Array([0.055, 0.045]), 6, true), leant, "7d6a54", "wood")
				var tunnel := PackedVector2Array([Vector2(-0.11, 0.0)])
				for k in 9:
					tunnel.append(Vector2(-cos(PI * k / 8.0) * 0.11, 0.13 + sin(PI * k / 8.0) * 0.11))
				tunnel.append_array([Vector2(0.11, 0.0), Vector2(-0.11, 0.0)])
				var toward := leant * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 1.07, 0))
				put.call(CityShapes.sweep(tunnel, PackedFloat32Array([-0.24, 0.24])), toward, "93a09c", "paint")
				put.call(CityShapes.sweep(tunnel, PackedFloat32Array([0.235, 0.255])), toward * Transform3D(Basis.from_scale(Vector3(1.0, 1.05, 1.05)), Vector3.ZERO), "7c8886", "paint")
				put.call(StreetKit.unit("box"), leant * StreetKit.sized(Vector3(0.012, 0.2, 0.03), Vector3(0.12, 1.24, 0.05)), "b8412f", "paint")
				put.call(StreetKit.unit("box"), leant * StreetKit.sized(Vector3(0.014, 0.07, 0.1), Vector3(0.12, 1.32, 0.015)), "b8412f", "paint")
			"rail_fence":
				put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(0.13, 1.3, 0.13), Vector3(-1.95, 0.65, 0)), "7d6a54", "wood")
				for k in 3:
					put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(4.0, 0.12, 0.045), Vector3(0, 0.44 + k * 0.35, 0.08), Vector3(0, 0, [0.8, -0.6, 0.5][k])), ["8c7861", "836f58", "938069"][k], "wood")
			"shelter":
				var roof := PackedVector2Array([Vector2(0.2, 2.28), Vector2(-0.4, 2.4), Vector2(-1.0, 2.36), Vector2(-1.12, 2.4), Vector2(-1.0, 2.44), Vector2(-0.4, 2.48), Vector2(0.2, 2.36), Vector2(0.2, 2.28)])
				put.call(CityShapes.sweep(roof, PackedFloat32Array([-1.6, 1.6])), Transform3D.IDENTITY, "2ea3a0")
				for x: float in [-1.4, 0.0, 1.4]:
					put.call(CityShapes.tube(PackedVector3Array([Vector3(x, 0, 0.1), Vector3(x, 2.0, 0.1), Vector3(x, 2.3, -0.05), Vector3(x, 2.38, -0.4)]), PackedFloat32Array([0.04]), 4), Transform3D.IDENTITY, "dfe3e2")
				put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(2.8, 1.5, 0.03), Vector3(0, 1.2, 0.12)), "8fb7c0", "glass")
				put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(2.2, 0.07, 0.4), Vector3(-0.2, 0.46, -0.14)), "b07a4b", "paint")
				# A film to see on either side of its end.
				put.call(CityShapes.extrude(CityShapes.plan(0.12, 1.06, [0.05, 0.05, 0.05, 0.05], 3), 0.24, 1.98, true, true), StreetKit.sized(Vector3.ONE, Vector3(1.42, 0, -0.35)), "3a3f45")
				for z: float in [-0.75, 0.05]:
					put.call(StreetKit.unit("drum"), StreetKit.sized(Vector3(0.07, 0.26, 0.07), Vector3(1.42, 0.13, z)), "3a3f45")
				for side: float in [-1.0, 1.0]:
					put.call(Posters.sheet(StreetKit, 1 if side < 0.0 else 2), StreetKit.sized(Vector3(1.42, 1.56, 1.0), Vector3(1.42 + side * 0.066, 1.12, -0.35), Vector3(0, -90 * side, 0)), "ffffff", "paint")
			_:
				# A ribbed drum, a dark gap to drop things in, and a lid on three legs over it.
				put.call(_turned([Vector2(0.2, 0.0), Vector2(0.23, 0.04), Vector2(0.255, 0.64), Vector2(0.28, 0.65), Vector2(0.28, 0.69), Vector2(0.22, 0.7)]), Transform3D.IDENTITY, "2a6b4a")
				for k in 10:
					var way := Vector3(cos(TAU * k / 10.0), 0, sin(TAU * k / 10.0))
					put.call(CityShapes.tube(PackedVector3Array([way * 0.235 + Vector3(0, 0.05, 0), way * 0.26 + Vector3(0, 0.64, 0)]), PackedFloat32Array([0.018]), 3), Transform3D.IDENTITY, "3a8a60")
				put.call(_turned([Vector2(0.18, 0.68), Vector2(0.18, 0.84)]), Transform3D.IDENTITY, "15171a")
				for k in 3:
					var way := Vector3(cos(TAU * k / 3.0 + 0.5), 0, sin(TAU * k / 3.0 + 0.5)) * 0.235
					put.call(CityShapes.tube(PackedVector3Array([way + Vector3(0, 0.68, 0), way + Vector3(0, 0.84, 0)]), PackedFloat32Array([0.016]), 4), Transform3D.IDENTITY, "2a6b4a")
				put.call(_turned([Vector2(0.17, 0.82), Vector2(0.285, 0.82), Vector2(0.29, 0.85), Vector2(0.23, 0.92), Vector2(0.12, 0.955), Vector2(0.0, 0.96)]), Transform3D.IDENTITY, "2a6b4a")
				put.call(_turned([Vector2(0.253, 0.4), Vector2(0.274, 0.4), Vector2(0.279, 0.5), Vector2(0.255, 0.5)]), Transform3D.IDENTITY, "e6dfcc")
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
		collision_mask = 1 | Trunks.LAYER
		Audio.play_at("sounds/crash.wav", global_position, -14.0, 1.6)
	apply_impulse(flat * mass * 0.5 + Vector3.UP * mass * 2.0, at - global_position + Vector3.UP * 0.6)
