extends RefCounted
## (Scout only.) The same view with the plants themselves and with their stand-ins, and one run down.

const Plants := preload("res://core/plants.gd")
const LookCountry := preload("res://tests/look_country.gd")


func run(look: Node) -> void:
	var main: Node = look._main
	var gen: RefCounted = main.world_gen
	_times()
	main.day_night.set_time(15.0)
	look._sky_now("clear", 0.0)
	var country := LookCountry.new()
	country._look = look
	country._main = main
	country._gen = gen
	var swap: float = main.terrain._swap
	var spots := {
		"wood": country._best(func(at: Vector2, over: float) -> float: return gen.wood(at.x, at.y, over) if over > 3.0 and over < 60.0 else 0.0, 45.0),
		"marsh": country._best(func(at: Vector2, over: float) -> float: return gen.marsh_was if over < 1.0 else 0.0, 45.0)}
	for called: String in spots:
		var at: Vector3 = spots[called]
		await look._go(at)
		at = country._out_of_the_trees(at)
		for way in 2:
			var to := Vector3(1, 0, 0.6).normalized().rotated(Vector3.UP, way * 2.2)
			for near: bool in [true, false]:
				for one: ShaderMaterial in [Plants.near_material(), Plants.stand_in_material()]:
					one.set_shader_parameter("swap_at", swap * (1.1 if near else 0.62))
				await look._shot("swap_%s_%d_%s" % [called, way, "near" if near else "far"], country._over(at, 13.0), country._over(at + to * 62.0, 3.0), 36)
		for one: ShaderMaterial in [Plants.near_material(), Plants.stand_in_material()]:
			one.set_shader_parameter("swap_at", swap)
		if RenderingServer.get_current_rendering_method() == "gl_compatibility":
			for way in 2:
				var to := Vector3(1, 0, 0).rotated(Vector3.UP, way * 2.5)
				look._camera.fov = 70
				look._camera.global_position = country._over(at, 1.7)
				look._camera.look_at(country._over(at, 1.7) + to * 10.0 + Vector3(0, 1.5, 0))
				look._camera.make_current()
				look._settle(look._camera.global_position)
				await look._wait(6)
				var with := await _takes(look)
				Plants.near_material().set_shader_parameter("swap_at", 0.0)
				Plants.stand_in_material().set_shader_parameter("swap_at", 0.0)
				Plants.stand_in_material().set_shader_parameter("reach", 0.01)
				var without := await _takes(look)
				Plants.near_material().set_shader_parameter("swap_at", swap)
				Plants.stand_in_material().set_shader_parameter("swap_at", swap)
				Plants.stand_in_material().set_shader_parameter("reach", main.terrain._reach)
				print("GREEN pixels %s %d: a picture %.1f ms, without what grows %.1f ms" % [called, way, with, without])
	# Bushes and saplings, standing and run down, themselves and as they are from afar.
	for id: String in ["base.wax_myrtle", "base.sapling"]:
		await _run_down(look, main, country, id)
	# A window broken, and where a parcel goes.
	await look._go(Vector3(2.0, 0, 34))
	var car: Node3D = main.spawn_vehicle("base.hatchback", Vector3(3.2, 0.4, 34), 0.0, "green:car")
	await look._wait(60)
	car.security.scatter_glass()
	var side: Vector3 = -car.global_basis.x * main._driving_side()
	await look._shot("glass", car.global_position + side * 3.2 + Vector3(0, 1.3, 1.2), car.global_position + side * 1.2, 45)
	for item: Node in look.get_tree().get_nodes_in_group("world_item"):
		if item.item_id == "base.delivery_point":
			await look._go(item.global_position)
			await look._shot("ring", item.global_position + Vector3(-3.6, 1.8, 3.4), item.global_position + Vector3(0, 0.6, 0), 60)
			break


func _run_down(look: Node, main: Node, country: RefCounted, id: String) -> void:
	var terrain: Node = main.terrain
	for tile: RefCounted in terrain._kept.values():
		if not terrain._near.has(tile.key):
			continue
		for cell: Vector2i in tile.standing:
			var all: PackedFloat32Array = tile.standing[cell]
			for i in range(0, all.size(), 9):
				if tile.kind_of(int(all[i + 6])).id != id or all[i + 3] <= 0.0:
					continue
				var at := Vector3(all[i], all[i + 2], all[i + 1])
				var eye := at + Vector3(4.5, 0, 2.5)
				eye.y = maxf(country._gen.height(eye.x, eye.z), at.y) + 1.7
				await look._go(at + Vector3(4, 0, 4))
				var short := id.get_slice(".", 1)
				await look._shot("down_%s_0" % short, eye, at + Vector3(0, 0.6, 0), 55)
				terrain.run_down(tile, cell, i, Vector3(1, 0, -1).normalized())
				await look._wait(60)
				await look._shot("down_%s_1" % short, eye, at + Vector3(0, 0.6, 0), 55)
				for one: ShaderMaterial in [Plants.near_material(), Plants.stand_in_material()]:
					one.set_shader_parameter("swap_at", 0.5)
				await look._shot("down_%s_2" % short, eye, at + Vector3(0, 0.6, 0), 55)
				for one: ShaderMaterial in [Plants.near_material(), Plants.stand_in_material()]:
					one.set_shader_parameter("swap_at", terrain._swap)
				return


## A picture's time (ms), the middle one of many.
func _takes(look: Node) -> float:
	RenderingServer.render_loop_enabled = true
	for k in 4:
		await RenderingServer.frame_post_draw
	var all: Array[float] = []
	var from := Time.get_ticks_usec()
	for k in 13:
		await RenderingServer.frame_post_draw
		all.append((Time.get_ticks_usec() - from) / 1000.0)
		from = Time.get_ticks_usec()
	RenderingServer.render_loop_enabled = false
	all.sort()
	return all[6]


func _times() -> void:
	var CityShapes: GDScript = load("res://core/city_shapes.gd")
	var all := 0.0
	var worst := 0.0
	for id: String in Plants.trees():
		for near: bool in [true, false]:
			var least := INF
			for again in 3:
				Plants._meshes.erase(id + ("" if near else "_far"))
				var from := Time.get_ticks_usec()
				Plants.mesh(id, near)
				least = minf(least, (Time.get_ticks_usec() - from) / 1000.0)
			if near:
				all += least
				worst = maxf(worst, least)
	Plants._meshes.erase("stand_in")
	var from := Time.get_ticks_usec()
	Plants.stand_in()
	var one := (Time.get_ticks_usec() - from) / 1000.0
	from = Time.get_ticks_usec()
	var args: Array = [1, Color.DARK_GREEN, Color.GREEN]
	if Callable(CityShapes, "crown").get_argument_count() > 4:
		CityShapes.callv("crown", args + [4.5])
	else:
		CityShapes.callv("crown", args)
		CityShapes.callv("crown", args + [true])
	print("GREEN near meshes %.1f ms, the slowest %.1f ms; stand-in %.1f ms; a street tree's crown %.1f ms" % [all, worst, one, (Time.get_ticks_usec() - from) / 1000.0])
