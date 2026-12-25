extends RefCounted
## core/ground_shade.gd: on the steps with no shadow map, whatever stands on the ground has
## a soft dark patch under it; on the others there is none.

const GroundShade := preload("res://core/ground_shade.gd")


func run(t: Node) -> void:
	var world: Node = await t.world()
	var player: CharacterBody3D = world.player
	world.quality.hold(2)
	player.global_position = Vector3(0, 0.2, 26)
	await t.frames(40)
	var feet := _darkness(t, player.global_position)
	t.check(feet > 0.3, "on a browser's step it is darker under your feet (%.2f)" % feet)
	t.check(_darkness(t, player.global_position + Vector3(1.5, 0, 0)) < 0.05, "and not two steps further on")
	var began := Time.get_ticks_usec()
	for i in 50:
		world.quality.get_node("GroundShade").lay()
	print("  laying the patches of %d things: %.0f us" % [world.quality.get_node("GroundShade")._close.size(), (Time.get_ticks_usec() - began) / 50.0])

	player.global_position.y += 2.5
	player.velocity = Vector3.ZERO
	await t.frames(3)
	var under := _patches(t, player.global_position)
	var aloft := _darkness(t, player.global_position)
	t.check(not under.is_empty() and under.all(func(p: Dictionary) -> bool: return p["at"].y < 0.4) and aloft > 0.0 and aloft < feet,
			"in the air it stays on the ground, and is fainter (%.2f)" % aloft)
	await t.frames(60)

	var car: Node3D = null
	for one: Node3D in t.get_tree().get_nodes_in_group("vehicle"):
		if one.vehicle_id == "base.hatchback" and one.is_visible_in_tree():
			car = one
			break
	player.global_position = car.global_position + car.global_basis.x * 3.0 + Vector3.UP * 0.3
	await t.frames(60)
	var forward := -car.global_basis.z
	var middle := _darkness(t, car.global_position)
	var nose := _darkness(t, car.global_position + forward * 1.5)
	t.check(middle > 0.4 and nose > 0.4, "it is dark under a car from end to end (%.2f, %.2f)" % [middle, nose])

	var walls := 0
	var dark := 0
	for node in world.get_node("City/CityCollision").get_children():
		if node is CollisionShape3D and node.shape is BoxShape3D and node.shape.size.x > 4.0 and node.shape.size.x < 30.0 and node.shape.size.y > 5.0 and absf(node.global_position.y - node.shape.size.y * 0.5) < 0.5:
			walls += 1
			var front: Vector3 = node.global_transform * Vector3(0, -node.shape.size.y * 0.5, -node.shape.size.z * 0.5 - 0.2)
			dark += 1 if _darkness(t, front) > 0.3 else 0
	t.check(walls > 10 and dark == walls, "and along the foot of every house in the city (%d of %d)" % [dark, walls])

	# (The ground comes a piece at a time: what grows on a tile a moment after its shade.)
	for i in 1200:
		if world.terrain._left.is_empty() and world.terrain._queue.is_empty() and world.terrain._tile == null:
			break
		await t.frames(1)
	var plants := 0
	var shaded := 0
	for many: MultiMeshInstance3D in world.terrain.find_children("*", "MultiMeshInstance3D", true, false):
		if many.is_in_group(GroundShade.SHADES):
			shaded += many.multimesh.instance_count if many.visible else 0
		elif many.visibility_range_begin == 0.0:
			plants += many.multimesh.instance_count
	t.check(plants > 100 and shaded == plants, "and under every tree and palm (%d of %d)" % [shaded, plants])

	world.quality.hold(4)
	await t.frames(5)
	t.check(t.get_tree().get_nodes_in_group(GroundShade.SHADES).all(func(s: Node3D) -> bool: return not s.visible), "with real shadows there are none of these")
	await _put_down(t)


## Put down in another street of the whole city: the walls round you have their shade as soon as
## they stand there, wherever else there are walls without.
func _put_down(t: Node) -> void:
	t.small_bayport(false)
	var world: Node = await t.world()
	world.quality.hold(1)
	var city: Node3D = world.city
	var shade: Node = world.quality.get_node("GroundShade")
	var middles: Dictionary = city.lots.district_middles()
	var latest := 0
	var walls := 0
	for district: String in middles:
		var on: Vector2 = city.plan.pavement(middles[district])
		world.player.global_position = Vector3(on.x, 0.2, on.y)
		world.player.velocity = Vector3.ZERO
		world.camera_rig.snap_to_target()
		var late := 0
		for i in 400:
			await t.get_tree().process_frame
			var near: Array = city.plan.blocks.filter(func(block: Vector2i) -> bool: return city.solids_of(block) != null and city.metres_to(block, shade._eye) < 40.0)
			late = late + 1 if near.any(func(block: Vector2i) -> bool: return shade._unshaded.has(block)) else 0
			latest = maxi(latest, late)
			if late == 0 and not city.wanting():
				walls += near.size()
				break
	t.check(middles.size() > 3 and walls > middles.size() and latest < 6, "put down in another street, the walls round you have their shade at once (%d blocks in %d places, %d pictures late at most)" % [walls, middles.size(), latest])


## Every patch that reaches over or under a place: {at, dark (there)}.
func _patches(t: Node, at: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for many: MultiMeshInstance3D in t.get_tree().get_nodes_in_group(GroundShade.SHADES):
		if not many.is_visible_in_tree():
			continue
		var buffer := many.multimesh.buffer
		var count := many.multimesh.visible_instance_count
		for i in (count if count >= 0 else many.multimesh.instance_count):
			var b := buffer.slice(i * 16, i * 16 + 16)
			var from := Vector2(at.x - b[3], at.z - b[11])
			# Where that is in the patch, 1 being its edge, and the shader's own way from there.
			var in_it := Vector2(from.dot(Vector2(b[0], b[8])) / Vector2(b[0], b[8]).length_squared(), from.dot(Vector2(b[2], b[10])) / Vector2(b[2], b[10]).length_squared()) * 2.0
			var out_from := Vector2(maxf(absf(in_it.x) - b[12], 0.0) / (1.0 - b[12]), maxf(absf(in_it.y) - b[13], 0.0) / (1.0 - b[13]))
			var edge := 1.0 - minf(out_from.length(), 1.0)
			if edge > 0.0:
				out.append({"at": Vector3(b[3], b[7], b[11]), "dark": b[15] * edge * edge * (3.0 - 2.0 * edge)})
	return out


func _darkness(t: Node, at: Vector3) -> float:
	var most := 0.0
	for patch in _patches(t, at):
		most = maxf(most, patch["dark"])
	return most
