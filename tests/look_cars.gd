extends "res://tests/look.gd"
## (Temporary.) Every vehicle from close by, on one sheet; signals and brakes lit; night.

func _studio() -> void:
	var slab := BoxMesh.new()
	slab.size = Vector3(120, 0.2, 80)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = slab
	floor_mesh.material_override = Content.material("asphalt", "asphalt")
	_main.add_child(floor_mesh)
	floor_mesh.global_position = STUDIO - Vector3(0, 0.1, 0)
	var ids: Array = Content.vehicles.keys()
	ids.sort()
	var sheet := Image.create(4 * 640, 4 * 360, false, Image.FORMAT_RGB8)
	var far_sheet := Image.create(4 * 640, 2 * 360, false, Image.FORMAT_RGB8)
	for i in ids.size():
		var def: Dictionary = Content.vehicles[ids[i]]
		var at := STUDIO + Vector3((i - 3.5) * 9.0, 0, 0)
		var model := Content.build_model(def["model"], Content.paint_for(def, "look"))
		_main.add_child(model)
		model.global_position = at
		var size: Vector3 = model.get_meta("aabb").size
		var away := maxf(size.z, 2.2) * 1.05
		var look_at_it := at + Vector3(0, size.y * 0.42, 0)
		for k in 2:
			var dir := Vector3(-0.62, 0.32, -0.78) if k == 0 else Vector3(0.66, 0.30, 0.76)
			await _shot("one", look_at_it + dir * away, look_at_it, 45)
			var image := get_viewport().get_texture().get_image()
			image.convert(Image.FORMAT_RGB8)
			image.resize(640, 360, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(image, Rect2i(0, 0, 640, 360), Vector2i((i % 4) * 640, (i / 4 * 2 + k) * 360))
		for node in model.get_children():
			if node is GeometryInstance3D:
				node.visible = node.visibility_range_begin > 0.0
				node.visibility_range_begin = 0.0
		await _shot("one", look_at_it + Vector3(-0.62, 0.32, -0.78) * away, look_at_it, 45)
		var image := get_viewport().get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		image.resize(640, 360, Image.INTERPOLATE_LANCZOS)
		far_sheet.blit_rect(image, Rect2i(0, 0, 640, 360), Vector2i((i % 4) * 640, i / 4 * 360))
	sheet.save_png(_out + "/sheet.png")
	far_sheet.save_png(_out + "/far.png")
	var lit: Node3D = _main.spawn_vehicle("base.hatchback", STUDIO + Vector3(0, 0, 20), 0.0, "test:lit", "red")
	await _wait(10)
	lit.set_physics_process(false)
	lit.lights.braking = true
	lit.lights.reversing = true
	lit.lights.signal_dir = 1
	lit.security.smash()
	for i in 200:
		await get_tree().process_frame
		if lit.lights.signal_lit() != 0:
			break
	var at := lit.global_position
	await _shot("lit_back", at + Vector3(2.6, 1.5, 4.2), at + Vector3(0, 0.6, 0), 45)
	await _shot("lit_front", at + Vector3(-2.6, 1.5, -4.2), at + Vector3(0, 0.6, 0), 45)
	lit.queue_free()


func _places() -> void:
	await _wait(200)
	await _shot("street_corner", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
	var cars: Array = _main.traffic.cars()
	for i in 2:
		var car: Node3D = cars[i * 5]
		var here: Vector3 = car.global_position
		await _shot("traffic_%d" % i, here + car.global_transform.basis * Vector3(-4, 1.7, -8), here + Vector3(0, 0.6, 0), 60)
	_main.day_night.set_time(21.0)
	await _shot("street_night", Vector3(1.5, 1.9, 30), Vector3(3.0, 2.6, 0), 70)
