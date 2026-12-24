extends Node3D
## Where the helicopters you may fly stand (region "world.helipads"): a levelled yard with a
## landing mark, a hut, a windsock and lamps, and the helicopter on it (core/helicopter.gd).
## And the two buttons a touch screen needs to fly one: up and down.

const Yard := preload("res://core/yard.gd")
const Shapes := preload("res://core/shapes.gd")

var world: Node
var pads: Array[Dictionary] = []


func setup(p_world: Node) -> void:
	world = p_world
	var gen: RefCounted = world.world_gen
	for cfg: Dictionary in world.region.get("world", {}).get("helipads", []):
		if gen == null or gen.roads == null or not gen.roads.yards.has(cfg["yard"]):
			continue
		var yard := Yard.new()
		yard.name = "Helipad"
		yard.setup(gen.roads.yards[cfg["yard"]], Vector2(-gen.roads.yards[cfg["yard"]]["size"].x * 0.5 + 5.0, 7.0), gen)
		add_child(yard)
		_furnish(yard)
		pads.append({"cfg": cfg, "yard": yard})
		world.landmarks.append({"name": "HELIPAD", "role": "helipad", "pos": yard.global_position, "yaw": yard.rotation.y})
	populate()
	var never := func() -> bool: return false
	for button: Array in [["rise", "faster", Vector2(-64, -68), 88.0], ["sink", "slower", Vector2(-158, -54), 68.0]]:
		world.touch.buttons.append({"action": button[0], "icon": button[1], "at": button[2], "size": button[3], "when": never,
				"wheel": {"action": button[0], "icon": button[1], "at": button[2], "size": button[3], "hold": true, "rank": 0, "when": _flying}})


func _flying() -> bool:
	var craft: Node3D = world.player.vehicle
	return craft != null and (craft.def.get("air", false) or craft.def.has("submarine"))


func populate() -> void:
	for k in pads.size():
		var yard: Node3D = pads[k]["yard"]
		world.spawn_vehicle(pads[k]["cfg"]["vehicle"], yard.to_global(Vector3(3.0, Yard.UP, -1.0)), yard.rotation.y + PI * 0.5, "helipad:%d" % k)


func _furnish(yard: Yard) -> void:
	var half := yard.half
	yard.landing_mark(Vector3(3.0, 0, -1.0), 7.0)
	for k in 12:
		var lamp := Vector3(3.0, 0, -1.0) + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 12.0) * 8.1
		yard.batch.put(Shapes.rounded_box(Vector3(0.24, 0.12, 0.24), 0.05), Transform3D(Basis.IDENTITY, lamp + Vector3(0, 0.11, 0)), Color("f2e6b0"), "light", Yard.MeshBatcher.MAIN, Color(1.5, 1.25, 0.6))
	# The hut: rounded walls, a wide window towards the pad, a roof that curves.
	var hut := Vector3(-half.x + 4.4, Yard.UP, -half.y + 4.0)
	yard.rounded(Vector3(6.0, 2.8, 4.4), 0.25, hut + Vector3(0, 1.4, 0), Color("ece5d3"))
	yard.solid(Vector3(6.0, 2.9, 4.4), hut + Vector3(0, 1.45, 0))
	yard.batch.put(Shapes.rounded_box(Vector3(3.2, 1.2, 0.1), 0.04), Transform3D(Basis.IDENTITY, hut + Vector3(-0.8, 1.7, 2.2)), Color("4f6f86"), "window", Yard.MeshBatcher.MAIN, Color(0.95, 0.75, 0.45))
	yard.block(Vector3(1.0, 2.1, 0.1), hut + Vector3(1.9, 1.05, 2.2), Color("1f5f5b"))
	var roof: Array[PackedVector3Array] = []
	for z: float in [-2.7, 3.3]:
		var ring := PackedVector3Array()
		for k in 9:
			var u := k / 8.0
			ring.append(Vector3(lerpf(3.5, -3.5, u), 2.85 + sin(PI * u) * 0.55, z))
		ring.append(Vector3(-3.5, 2.72, z))
		ring.append(Vector3(3.5, 2.72, z))
		roof.append(ring)
	yard.batch.put(Shapes.loft(roof), Transform3D(Basis.IDENTITY, hut), Color("d0673c"), "metal")
	# Fuel: a tank lying on its cradles.
	var tank: Array[PackedVector3Array] = []
	for ring: Array in [[-1.9, 0.15], [-1.75, 0.62], [-1.45, 0.8], [1.45, 0.8], [1.75, 0.62], [1.9, 0.15]]:
		tank.append(Shapes.ring(ring[0], ring[1], ring[1], 1.2 - ring[1], 1.2 + ring[1], 1.0, 18))
	yard.batch.put(Shapes.loft(tank), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(half.x - 4.0, Yard.UP, -half.y + 2.4)), Color("e9e6dc"), "metal")
	for x: float in [-1.1, 1.1]:
		yard.block(Vector3(0.3, 0.7, 1.5), Vector3(half.x - 4.0 + x, 0.4, -half.y + 2.4), Color("6d7479"))
	yard.solid(Vector3(3.9, 2.1, 1.7), Vector3(half.x - 4.0, 1.05, -half.y + 2.4))
	# The windsock: rings of orange and white, a little limp.
	var foot := Vector3(-half.x + 1.6, 0, half.y - 2.0)
	yard.pole(foot, foot + Vector3(0, 5.6, 0), 0.1, Color("e9e6dc"))
	for k in 5:
		var one := foot + Vector3(0.1 + k * 0.5, 5.5 - k * k * 0.035, 0)
		var two := foot + Vector3(0.6 + k * 0.5, 5.5 - (k + 1) * (k + 1) * 0.035, 0)
		var piece: Array[PackedVector3Array] = [_hoop(one, 0.34 - k * 0.035), _hoop(two, 0.34 - (k + 1) * 0.035)]
		yard.batch.put(Shapes.loft(piece), Transform3D(), Color("e8641e") if k % 2 == 0 else Color("f4f4f0"), "cloth")
	yard.floodlight(Vector3(half.x - 1.5, 0, half.y - 1.5), 6.5, Vector3(-1, 0, -1))
	yard.finish()


## A ring round the X axis.
static func _hoop(middle: Vector3, radius: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for k in 12:
		ring.append(middle + Vector3(0, cos(TAU * k / 12.0), sin(TAU * k / 12.0)) * radius)
	return ring
