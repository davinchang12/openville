extends RefCounted
## core/camera_rig.gd: the ways it looks at who it follows, and that no wall is between.

const Train := preload("res://core/train.gd")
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
	slab.name = "CameraSlab"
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
	await _by_key(t, main, rig, player)
	await _stopped_behind(t, main, rig, player)
	await _goes_by(t, main, rig, player)
	slab.queue_free()


## The key goes through the views, on foot and at the wheel apart; and one looks back.
func _by_key(t: Node, main: Node, rig: Node3D, player: Node3D) -> void:
	var camera: Camera3D = rig._camera
	var shown := []
	for i in 4:
		shown.append(rig.shows())
		var key := InputEventAction.new()
		key.action = "view"
		key.pressed = true
		rig._unhandled_input(key)
	t.check(shown.count(&"follow") == 3 and shown.count(&"first") == 1 and rig.shows() == &"follow", "one key goes through three distances and first person, and round again")
	var car: Node3D = main.spawn_vehicle("base.hatchback", player.global_position + Vector3(3, 0.1, 0), 0.0, "test:car")
	await t.frames(20)
	player.enter_vehicle(car)
	rig.views[true] = 2
	await t.frames(30)
	var at: Vector3 = car.global_transform.affine_inverse() * camera.global_position
	t.check(rig.in_first() and at.y > 0.8 and at.y < 1.5 and absf(at.x) < 0.6 and player.body().headless, "at the wheel it is in the driver's head (%s in the car)" % at)
	t.check(car.find_child("Cockpit", false, false) != null, "with a dashboard before it")
	car.rotation.y += 0.6
	await t.frames(3)
	t.check(absf(wrapf(rig.yaw - car.global_rotation.y, -PI, PI)) < 0.2, "and turns with the car")
	Input.action_press("look_behind")
	await t.frames(4)
	var back: float = (-camera.global_basis.z).dot(-car.global_basis.z)
	Input.action_release("look_behind")
	rig.views[true] = 0
	await t.frames(30)
	t.check(back < -0.9, "held, a key looks out of the back")
	t.check(car.find_child("Cockpit", false, false) == null, "outside again, none of that is drawn")
	player.exit_vehicle()
	await t.frames(2)
	t.check(not player.body().headless, "and the head is on again")
	# (As when a game is loaded from the driver's seat: out of it, and the car gone, at once.)
	player.enter_vehicle(car)
	rig.views[true] = 2
	await t.frames(10)
	var hidden := not _drawn(player.body(), camera)
	player.exit_vehicle()
	car.free()
	await t.frames(5)
	rig.views[true] = 0
	t.check(hidden and _drawn(player.body(), camera), "the car gone from under you, you are still seen afterwards")


## A truck, a bus, a van standing at your back, however you look and on whatever screen: what
## you see is the street, not its paint, and it is never between you and the camera.
func _stopped_behind(t: Node, main: Node, rig: Node3D, player: Node3D) -> void:
	var camera: Camera3D = rig._camera
	var window: Window = t.get_tree().root
	var screen := window.size
	rig.views[false] = 0
	rig.yaw = 0.0
	player.set_facing(0.0)
	for screen_now: Vector2i in [Vector2i(844, 390), Vector2i(390, 844)]:
		window.size = screen_now
		for one: Array in [["base.fire_truck", 1.0, &"follow"], ["base.bus", 2.5, &"follow"], ["base.van", 0.45, &"follow"], ["base.fire_truck", 0.6, &"aim"]]:
			rig.style = one[2]
			var truck := _parked(main, one[0], player.global_position, one[1])
			var worst := 0.0
			var hidden := 0
			var lost := 0
			for pitch: float in [-0.35, -0.28, 0.0, 0.2]:
				rig.pitch = pitch
				await t.frames(60)
				worst = maxf(worst, _share(camera, truck))
				hidden += int(_between(truck, camera.global_position, player.global_position + Vector3.UP * 1.6))
				if one[2] == &"follow":
					# (Head and chest: on a narrow screen it looked past your shoulder, and past you.)
					for high: float in [1.6, 1.2]:
						lost += int(not camera.is_position_in_frustum(player.global_position + Vector3.UP * high))
			t.check(worst < 0.1 and hidden == 0, "%s stopped %.2f m behind you (%s, %d x %d): it takes %.0f%% of the picture at most and never hides you (%d times)" % [one[0], one[1], one[2], screen_now.x, screen_now.y, worst * 100.0, hidden])
			t.check(lost == 0, "and you are in the picture (%d times not)" % lost)
			truck.free()
	# Gone again, it comes back down behind you.
	rig.style = &"follow"
	rig.pitch = -0.1
	await t.frames(150)
	t.check(absf(_off(rig) - 5.0) < 0.3 and absf(camera.global_rotation.x + 0.1) < 0.05, "with nothing behind you it is behind you again (%.1f m, %.2f rad down)" % [_off(rig), camera.global_rotation.x])
	window.size = screen
	rig.pitch = 0.0
	var low := _parked(main, "base.sedan", player.global_position, 0.8)
	await t.frames(60)
	t.check(_share(camera, low) < 0.1, "nor is a car's roof half of it when you look straight ahead (%.0f%%)" % (_share(camera, low) * 100.0))
	low.free()
	# A train at the platform's edge is something solid, and no longer once it rolls.
	var train := Train.Car.new()
	train.sync_to_physics = false
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = train.hull.size
	shape.position = train.hull.get_center()
	train.add_child(shape)
	train.collision_layer = 8
	main.add_child(train)
	train.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), player.global_position + Vector3(0, 0, 2.6))
	await t.frames(60)
	var in_train := _share(camera, train)
	train.collision_layer = 0
	train.going = Vector3(1.0, 0, 0)
	for i in 60:
		train.global_position.x += 1.0 / 60.0
		await t.frames(1)
		in_train = maxf(in_train, _share(camera, train))
	t.check(in_train < 0.1, "nor is a train behind you on a platform, standing or pulling out (%.0f%%)" % (in_train * 100.0))
	train.free()
	rig.pitch = -0.1
	await t.frames(120)
	t.check(absf(_off(rig) - 5.0) < 0.3, "gone again, the camera is back where it was (%.2f m)" % _off(rig))

	var car := _parked(main, "base.hatchback", player.global_position + Vector3(3, 0, 0), 0.0)
	await t.frames(5)
	player.enter_vehicle(car)
	rig.pitch = -0.05
	await t.frames(120)
	var alone := _off(rig)
	var truck := _parked(main, "base.truck", car.global_position + Vector3(0, 0, car.hull.end.z), 1.2)
	await t.frames(90)
	t.check(alone > 7.0 and _share(camera, truck) < 0.1 and not _between(truck, camera.global_position, car.global_position + Vector3.UP * 1.3), "at the wheel with a truck close behind, it is between the two (%.2f m off, %.2f with nobody there)" % [_off(rig), alone])
	# The same truck on your tail, up to 15 m/s: nothing moves, seen from the car.
	for body: Node3D in [car, truck]:
		body.set_physics_process(false)
	var inside := 0
	for i in 120:
		for body: Node3D in [car, truck]:
			body.speed = minf(15.0, i * 0.2)
			body.global_position.z -= body.speed / 60.0
		await t.frames(1)
		inside += int(_within(truck, camera.global_position))
	t.check(inside == 0, "nor is it in one that keeps up with you at 54 km/h (%d of 120 steps)" % inside)
	car.set_physics_process(true)
	truck.queue_free()
	player.exit_vehicle()
	car.queue_free()
	player.global_position = main.get_node(^"CameraSlab").global_position + Vector3(0, 0.6, 0)
	rig.yaw = 0.0
	rig.snap_to_target()
	await t.frames(60)


## Is any of a vehicle, or a body, drawn by the camera?
func _drawn(car: Node3D, camera: Camera3D) -> bool:
	return car.find_children("*", "GeometryInstance3D", true, false).any(func(part: GeometryInstance3D) -> bool: return part.is_visible_in_tree() and part.layers & camera.cull_mask != 0)


## What goes by behind you: a car, right through where the camera stands, does not move it.
## A bus takes a second to pass, and the camera makes room for it without a jolt. And while it
## is in one of them, you do not see that from inside.
func _goes_by(t: Node, main: Node, rig: Node3D, player: Node3D) -> void:
	rig.pitch = 0.15
	await t.frames(120)
	for one: Array in [["base.sedan", 9.0], ["base.van", 10.0], ["base.bus", 9.0], ["base.van", 10.0, 0.0]]:
		rig.pitch = one[2] if one.size() > 2 else 0.15
		await t.frames(30)
		var far := _off(rig)
		var by := _parked(main, one[0], player.global_position, 0.0)
		by.set_physics_process(false)
		by.rotation.y = PI * 0.5
		by.speed = one[1]
		by.global_position = player.global_position + Vector3(16, 0, 4.6)
		var least := far
		var fastest := 0.0
		var met := 0
		var filled := 0
		var last := far
		var from_inside := 0
		for i in 200:
			by.global_position.x -= by.speed / 60.0
			await t.frames(1)
			var now := _off(rig)
			# (Of a few pictures, for a machine that draws fewer than sixty in a second.)
			if i % 6 == 0:
				fastest = maxf(fastest, absf(now - last) / 0.1)
				last = now
			least = minf(least, now)
			met += int(_within(by, rig.global_position + rig._spring.global_basis.z * far))
			var in_it := _within(by, rig._camera.global_position)
			filled += int(in_it)
			from_inside += int(in_it and _drawn(by, rig._camera))
		if one[0] == "base.bus":
			t.check(met > 40 and least < 4.0 and filled <= 12, "a bus passing where the camera stood for %d steps: it comes closer (%.2f m) and is in it for %d" % [met, least, filled])
			t.check(fastest < 14.0, "and that is a move, not a jump (%.1f m/s at most)" % fastest)
		else:
			t.check(met > 5 and far - least < 0.1, "%s at %d km/h goes by through where the camera stands (%d steps) and it does not move (%.2f m)" % [one[0], roundi(one[1] * 3.6), met, far - least])
		t.check((filled > 0 or one[0] == "base.bus") and from_inside == 0 and _drawn(by, rig._camera), "for the %d steps it is in it, it does not see it from inside (%d times), and sees it again after" % [filled, from_inside])
		by.queue_free()
		await t.frames(120)
	t.check(absf(_off(rig) - 5.0) < 0.3, "and after them it stands where it stood (%.2f m)" % _off(rig))
	# Taken off the street while the camera is in it, it is not asked any more where it is.
	var gone := _parked(main, "base.van", player.global_position, 0.0)
	gone.set_physics_process(false)
	gone.global_position = rig._camera.global_position - Vector3.UP
	var hidden := func() -> int: return gone.find_children("*", "GeometryInstance3D", true, false).filter(func(part: GeometryInstance3D) -> bool: return part.layers & rig._camera.cull_mask == 0).size()
	var before: int = hidden.call()
	rig._room._near = {gone: false}
	rig._room.see_past(rig._camera)
	var unseen := not _drawn(gone, rig._camera)
	var asked: int = t._script_errors.out_of_the_world
	gone.get_parent().remove_child(gone)
	rig._room.see_past(rig._camera)
	rig._room.see_past(rig._camera)
	asked = t._script_errors.out_of_the_world - asked
	t.check(unseen and asked == 0 and hidden.call() == before, "a van that is taken away with the camera in it is let go of (not drawn before: %s, asked %d times where it is, %d parts hidden, %d before)" % [unseen, asked, hidden.call(), before])
	gone.free()


## One of them with its nose so far behind a place, heading for it.
func _parked(main: Node, id: String, place: Vector3, gap: float) -> Node3D:
	var car: Node3D = main.spawn_vehicle(id, place + Vector3(0, 0.02, gap - Content.vehicles[id]["model"]["box"][0][2]), 0.0, "test:behind")
	return car


func _off(rig: Node3D) -> float:
	return rig._camera.global_position.distance_to(rig.global_position)


func _within(car: Node3D, at: Vector3) -> bool:
	return car.hull.has_point(car.global_transform.affine_inverse() * at)


func _between(car: Node3D, from: Vector3, to: Vector3) -> bool:
	var into := car.global_transform.affine_inverse()
	return car.hull.intersects_segment(into * from, into * to) != null


## How much of the picture a vehicle takes up (0 to 1).
func _share(camera: Camera3D, car: Node3D) -> float:
	var into := car.global_transform.affine_inverse()
	var size := camera.get_viewport().get_visible_rect().size
	var hits := 0
	for x in 11:
		for y in 11:
			var at := Vector2(x + 0.5, y + 0.5) / 11.0 * size
			hits += int(car.hull.intersects_ray(into * camera.project_ray_origin(at), into.basis * camera.project_ray_normal(at)) != null)
	return hits / 121.0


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
