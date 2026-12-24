extends RefCounted
## core/camera_rig.gd: the ways it looks at who it follows, and that no wall is between.

const HAND := 0.05  # m


func run(t: Node) -> void:
	var main: Node = await t.world()
	var rig: Node3D = main.camera_rig
	var player: Node3D = main.player
	for style: StringName in [&"follow", &"aim", &"first", &"cinematic"]:
		t.check(rig.STYLES.has(style), "there is a camera called %s" % style)
	# High over the city, where nothing drives by and nothing stands about.
	var place := Vector3(-60, 300, -60)
	var slab := _box(main, place - Vector3(0, 0.5, 0), Vector3(40, 1, 40))
	player.global_position = place + Vector3(0, 0.1, 0)
	rig.yaw = 0.0
	rig.pitch = -0.1
	rig.snap_to_target()
	await t.frames(60)
	var camera: Camera3D = rig._camera
	var eyes := player.global_position + Vector3.UP * 1.64
	t.check(absf(camera.global_position.distance_to(rig.global_position) - 5.0) < 0.3, "following, it is 5 m behind (%.2f)" % camera.global_position.distance_to(rig.global_position))

	rig.style = &"aim"
	await t.frames(60)
	var seen := camera.global_transform.affine_inverse() * eyes
	t.check(seen.x < -0.3 and seen.z > -2.2 and absf(camera.fov - 55.0) < 1.0, "aiming, it is over the right shoulder (%s, %.0f degrees)" % [seen, camera.fov])
	rig.aim_fov = 18.0
	await t.frames(60)
	t.check(absf(camera.fov - 18.0) < 1.0, "a scope narrows it (%.0f degrees)" % camera.fov)
	rig.aim_fov = 55.0

	# With a wall right beside the right shoulder.
	var wall := _box(main, player.global_position + Vector3(0.6, 1.5, 0), Vector3(0.2, 4, 12))
	await t.frames(40)
	t.check(camera.global_position.x < wall.global_position.x - 0.1 - HAND, "beside a wall it stays on this side of it (%.2f m off)" % (wall.global_position.x - 0.1 - camera.global_position.x))
	wall.queue_free()

	rig.style = &"first"
	await t.frames(60)
	t.check(camera.global_position.distance_to(eyes) < 0.3, "in first person it is where the eyes are (%.2f m off)" % camera.global_position.distance_to(eyes))

	rig.style = &"cinematic"
	await t.frames(30)
	var shots := {}
	var lost := 0
	for i in 40:
		await t.frames(45)
		var to := camera.global_transform.affine_inverse() * eyes
		if to.z > 0.0 or absf(to.x / to.z) > 0.8:
			lost += 1
		shots[roundi(rad_to_deg(rig.rotation.y) / 45.0)] = true
	t.check(shots.size() >= 3 and lost <= 2, "the cinematic camera goes from one place to another and never loses you (%d places, lost %d times)" % [shots.size(), lost])
	rig.style = &"follow"
	await t.frames(90)
	t.check(absf(camera.fov - 70.0) < 1.0 and rig.rotation.y == rig.yaw, "and it comes back behind you")
	slab.queue_free()


func _box(main: Node, at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	main.add_child(body)
	body.global_position = at
	return body
