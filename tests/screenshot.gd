extends Node
## Captures screenshots for docs and PRs. Needs a real renderer (not --headless):
##   godot --path . res://tests/screenshot.tscn -- --out=/tmp/shots [--quality=low]
var _out := "user://screenshots"
var _prefix := ""
var _only := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=")
		elif arg == "--quality=low":
			_prefix = "low_"
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _shot(shot_name: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	print("RENDER %s draw_calls=%d primitives=%d objects=%d" % [shot_name,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
	get_viewport().get_texture().get_image().save_png(_out + "/" + _prefix + shot_name + ".png")
	print("saved ", _prefix, shot_name)


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	var player = main.player
	var rig = main.camera_rig
	var clock = main.day_night
	clock.paused = true
	clock.set_time(17.0)
	await _wait(240)
	if _only == "world":
		await _world_shots(main)
		get_tree().quit()
		return

	# 1: street level near the start, golden hour.
	player.global_position = Vector3(1.5, 0, 24)
	player.set_facing(0.0)
	rig.yaw = deg_to_rad(-8)
	rig.pitch = -0.12
	rig.snap_to_target()
	await _wait(30)
	await _shot("01_street")

	# 2: at the bakso cart: it glows softly and the seller calls out.
	player.global_position = Vector3(6.2, 0.15, 17.2)
	player.set_facing(deg_to_rad(-90))
	rig.yaw = deg_to_rad(-130)
	rig.pitch = -0.25
	rig.snap_to_target()
	await _wait(25)
	player.update_focus()
	await _wait(5)
	await _shot("02_bakso_cart")

	# 2b: carrying a parcel.
	var box
	for item in get_tree().get_nodes_in_group("world_item"):
		if item.item_id == "base.parcel_box":
			box = item
	player.global_position = box.global_position + Vector3(-1, 0, 0)
	player.update_focus()
	player.focus.interact(player)
	player.global_position = Vector3(5.4, 0.15, 33.0)
	player.set_facing(deg_to_rad(180))
	rig.yaw = deg_to_rad(150)
	rig.pitch = -0.2
	rig.snap_to_target()
	await _wait(25)
	await _shot("02b_carrying")
	player.drop_carried()

	# 2c: the phone: jobs app with offers, then the map with an active job.
	main.phone.toggle()
	main.phone._show("jobs")
	await _wait(10)
	await _shot("02c_phone_jobs")
	main.jobs.accept(0)
	main.phone._show("map")
	await _wait(10)
	await _shot("02d_phone_map")
	main.phone.toggle()
	main.jobs.cancel()
	if _prefix != "":
		get_tree().quit()
		return

	# 3: riding the scooter.
	var scooter
	for v in get_tree().get_nodes_in_group("vehicle"):
		if v.vehicle_id == "base.scooter":
			scooter = v
	GameState.earn(15)  # shows the money corner, like after a delivery
	player.global_position = scooter.global_position + Vector3(-1, 0, 0)
	player.enter_vehicle(scooter)
	Input.action_press("move_forward")
	await _wait(50)
	Input.action_release("move_forward")
	await _wait(25)
	await _shot("03_riding")
	player.exit_vehicle()

	# 4: the same street at night.
	clock.set_time(20.5)
	player.global_position = Vector3(1.5, 0, 24)
	player.set_facing(0.0)
	rig.yaw = deg_to_rad(-8)
	rig.pitch = -0.12
	rig.snap_to_target()
	await _wait(30)
	await _shot("04_night")

	# 5: aerial overview in the afternoon.
	clock.set_time(16.0)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.global_position = Vector3(-35, 70, -35)
	cam.look_at(Vector3(70, 0, 70))
	cam.far = 500.0
	cam.make_current()
	await _wait(10)
	await _shot("05_overview")

	if main.terrain:
		# 6: the island from the air, looking inland from above the city.
		clock.set_time(16.5)
		cam.global_position = Vector3(380, 260, 300)
		cam.look_at(Vector3(-1500, 60, -100))
		cam.far = 6000.0
		await _wait(10)
		await _shot("06_island")
		# 7: on the ground among the hills and forest, west of the city.
		var spot := Vector3(-520, 0, 120)
		spot.y = main.world_gen.height(spot.x, spot.z)
		main.terrain.build_near_now(spot)
		cam.global_position = spot + Vector3(0, 3.0, 0)
		cam.look_at(Vector3(-1600, 120, 60))
		await _wait(10)
		await _shot("07_countryside")
		# 8: a beach, looking out to sea.
		var beach := _find_beach(main.world_gen)
		main.terrain.build_near_now(beach)
		cam.global_position = beach + Vector3(0, 2.2, 0)
		var out := (Vector3(beach.x, 0, beach.z) - Vector3(main.world_gen.center.x, 0, main.world_gen.center.y)).normalized()
		cam.look_at(beach + out * 40.0 + Vector3(0, 1.0, 0) + out.cross(Vector3.UP) * 25.0)
		await _wait(10)
		await _shot("08_beach")
	get_tree().quit()


## Towns, villages and the roads between them (run alone with --only=world).
func _world_shots(main: Node) -> void:
	var gen = main.world_gen
	var net = gen.roads
	# 08r: a rainy afternoon in Bayport, wet streets.
	if main.get("weather"):
		main.weather.forced = "rain"
		main.weather.wet = 1.0
		main.weather._cloud = 0.8
		main.weather._rain = 0.7
		main.weather._fog = 0.35
		main.day_night.set_time(15.0)
		await _wait(30)
		await _shot("08r_rain")
		main.weather.forced = ""
		main.weather.wet = 0.0
		main.day_night.set_time(17.0)
		await _wait(5)
	# 08s: inside the corner deli at noon.
	if main.get("shop_counters"):
		for c in main.shop_counters:
			if c["shop"] == "CORNER DELI":
				main.day_night.set_time(12.0)
				main.update_shops()
				var door: Transform3D = c["door"]
				main.player.global_position = door.origin - door.basis.z * 4.0 - Vector3(0, 1.1, 0)
				var cam0 := Camera3D.new()
				main.add_child(cam0)
				cam0.global_position = door.origin + door.basis.z * 0.6 + Vector3(0, 0.3, 0)
				cam0.look_at(c["clerk"] + Vector3(0, 1.2, 0))
				cam0.make_current()
				await _wait(15)
				await _shot("08s_shop_inside")
				# 08t: the clerk, hit, runs out round the end of the counter and down the
				# aisle to the door; there is nobody at the till.
				var clerk: Node3D = main._clerks.get("CORNER DELI")
				if clerk:
					clerk.take_hit(10.0, main.player)
					for i in 240:
						await get_tree().physics_frame
						if clerk._path.size() <= 2:
							break
					await _wait(6)
					await _shot("08t_clerk_runs")
				cam0.queue_free()
				main.camera_rig.get_child(0).get_child(0).make_current()
				main.day_night.set_time(17.0)
				main.update_shops()
	# 08f: a street fight: one pedestrian knocked down, another squaring up.
	var walkers := get_tree().get_nodes_in_group("npc")
	if walkers.size() >= 2 and walkers[0].has_method("take_hit"):
		var down_one: Node3D = walkers[0]
		var spot: Vector3 = down_one.global_position
		main.player.global_position = spot + Vector3(1.2, 0.2, 0)
		main.player.set_facing(PI * 0.5)
		down_one.take_hit(200.0, main.player)
		var tough: Node3D = walkers[1]
		tough.global_position = spot + Vector3(2.6, 0, 0)
		tough.fighter = true
		tough.take_hit(10.0, main.player)
		if main.get("weather"):
			main.weather.forced = "clear"
			main.weather.wet = 0.0
			main.weather._rain = 0.0
			main.weather._cloud = 0.1
			main.weather._fog = 0.0
		var cam1 := Camera3D.new()
		main.add_child(cam1)
		cam1.global_position = spot + Vector3(1.6, 2.2, 5.5)
		cam1.look_at(spot + Vector3(1.6, 0.8, 0))
		cam1.make_current()
		await _wait(20)
		main.player._punch_cool = 0.0
		main.player.punch()
		await _wait(4)
		await _shot("08f_fight")
		cam1.queue_free()
		main.camera_rig.get_child(0).get_child(0).make_current()
		tough._state_time = 0.0
		down_one._state_time = 0.0
		if main.get("weather"):
			main.weather.forced = ""
		await _wait(3)
	# 08k: at a car's door in the street, pulling its driver out; 08j: out, and running off.
	if main.get("traffic") and main.traffic.has_method("cars"):
		var cars: Array = main.traffic.cars().filter(func(car: Node) -> bool: return not car.police and not car.def.get("rider_visible", false))
		if not cars.is_empty():
			var jacked: Node3D = cars[0]
			jacked.driver["fighter"] = false
			jacked.driver["locks"] = false
			var at: Transform3D = jacked.global_transform
			var side: float = main._driving_side()
			main.player.global_position = at.origin + at.basis.x * 1.6
			jacked.interact(main.player)
			var cam2 := Camera3D.new()
			main.add_child(cam2)
			cam2.global_position = at.origin - at.basis.x * 6.0 * side + at.basis.z * 5.0 + Vector3(0, 2.2, 0)
			cam2.look_at(at.origin - at.basis.x * 1.5 * side + Vector3(0, 0.9, 0))
			cam2.make_current()
			main.traffic.set_process(false)
			await _wait(40)
			await _shot("08k_at_the_door")
			await _wait(70)
			await _shot("08j_driver_out")
			cam2.queue_free()
			main.camera_rig.get_child(0).get_child(0).make_current()
			main.traffic.set_process(true)
			main.player.exit_vehicle()
			await _wait(3)
	# 08l: breaking into a locked parked car: the window broken, glass on the road, the
	# alarm going off (the hazard lights), you at the door reaching in.
	var parked: Node3D = null
	for v in get_tree().get_nodes_in_group("vehicle"):
		if parked == null and v.vehicle_id == "base.hatchback" and not String(v.key).begins_with("taken:") and v.driver == null:
			parked = v
	if parked:
		parked.security._locks = true
		parked.security.has_alarm = true
		parked.security.set_window(false)
		var p_at: Transform3D = parked.global_transform
		var p_side: float = main._driving_side()
		main.player.global_position = p_at.origin - p_at.basis.x * 1.9 * p_side
		parked.interact(main.player)
		main.wanted.clear()
		var cam3 := Camera3D.new()
		main.add_child(cam3)
		cam3.global_position = p_at.origin - p_at.basis.x * 5.5 * p_side - p_at.basis.z * 3.5 + Vector3(0, 1.9, 0)
		cam3.look_at(p_at.origin - p_at.basis.x * 1.2 * p_side + Vector3(0, 0.7, 0))
		cam3.make_current()
		main.hud._subtitle_time = 0.0  # (what the last driver said, a shot ago)
		await _wait(30)
		for i in 40:  # (a frame with the hazard lights lit)
			if parked.lights.signal_lit() != 0:
				break
			await _wait(1)
		await _shot("08l_broken_window")
		cam3.queue_free()
		main.camera_rig.get_child(0).get_child(0).make_current()
		if main.player.vehicle:
			main.player.exit_vehicle()
		parked.security.quiet()
		main.wanted.clear()
		await _wait(3)
	# 08m: your home from the street, the shutter up and a car in the garage; 08o: the
	# room behind it, the bed and the wardrobe.
	if main.home:
		main.player.getting_in = {}  # (no longer at the door of the car above)
		if main.player.vehicle:
			main.player.exit_vehicle()
		var hx: Transform3D = main.home.global_transform
		var mine: Node3D = main.spawn_taken_vehicle("base.hatchback", hx * Vector3(0, 0.3, 3.4), hx.basis.get_euler().y + PI)
		main.player.global_position = hx * Vector3(1.6, 0.3, -1.4)
		main.player.set_facing(hx.basis.get_euler().y + PI)
		var cam4 := Camera3D.new()
		main.add_child(cam4)
		cam4.global_position = hx * Vector3(-3.0, 2.3, -11.0)
		cam4.look_at(hx * Vector3(0.3, 1.5, 2.0))
		cam4.make_current()
		main.hud._subtitle_time = 0.0
		for i in 120:  # (until the shutter is all the way up)
			if main.home.open >= 1.0:
				break
			await _wait(1)
		await _wait(10)
		await _shot("08m_home")
		main.player.global_position = hx * Vector3(1.2, 0.3, 9.6)
		cam4.global_position = hx * Vector3(1.9, 2.4, 6.75)
		cam4.look_at(hx * Vector3(-0.6, 0.6, 10.8))
		await _wait(10)
		await _shot("08o_home_room")
		cam4.queue_free()
		main.camera_rig.get_child(0).get_child(0).make_current()
		mine.queue_free()
		main.player.global_position = hx * Vector3(-12.0, 0.3, -1.5)
		await _wait(3)
	# 08q: someone else's home, its door just forced in, the alarm's lamp blinking over it;
	# 08u: the front room inside, the cash on the sideboard.
	var house: Node3D = null
	for h in main.houses:
		if house == null and h.has_alarm:
			house = h
	if house:
		var police: Array = get_tree().get_nodes_in_group("police")
		for one in police:
			one.remove_from_group("police")  # (no arrest in the middle of the picture)
		var bx: Transform3D = house.global_transform  # (outside its door, +Z into the house)
		house.force_open()
		house.sound_alarm()
		main.player.global_position = bx * Vector3(0.0, 0.3, 0.9)
		main.player.set_facing(bx.basis.get_euler().y + PI)
		var cam5 := Camera3D.new()
		main.add_child(cam5)
		cam5.global_position = bx * Vector3(2.8, 2.0, -5.5)
		cam5.look_at(bx * Vector3(1.2, 1.6, 0.6))
		cam5.make_current()
		main.hud._subtitle_time = 0.0
		for i in 40:  # (a frame with the lamp lit)
			await _wait(1)
			if house._lamp.visible:
				break
		await _shot("08q_break_in")
		# (Inside, +X is to the left as you look in; the sideboard is along there, at the back.)
		var stash_at: Vector3 = bx.affine_inverse() * house.stash_position()
		main.player.global_position = bx * Vector3(stash_at.x - 1.25, 0.3, stash_at.z - 0.6)
		main.player.set_facing(bx.basis.get_euler().y + PI * 0.6)
		cam5.global_position = bx * Vector3(stash_at.x - 1.2, 1.9, stash_at.z - 3.0)
		cam5.look_at(house.stash_position() + Vector3.DOWN * 0.2)
		await _wait(10)
		main.player.update_focus()  # (the cash glows: within reach)
		await _shot("08u_house_inside")
		cam5.queue_free()
		main.camera_rig.get_child(0).get_child(0).make_current()
		house.mend()
		for one in police:
			one.add_to_group("police")
		main.wanted.clear()
		main.player.global_position = bx * Vector3(0.0, 0.3, -3.0)
		await _wait(3)
	# 08w: wanted, two stars: an officer runs after you; stars blink when they lose sight.
	if main.get("wanted"):
		var beat: Node3D = get_tree().get_nodes_in_group("police")[0]
		main.player.global_position = beat.global_position + Vector3(0, 0.3, -9)
		main.player.set_facing(0.0)
		main.camera_rig.yaw = PI
		main.camera_rig.snap_to_target()
		main.wanted.heat = 3.0
		main.wanted._set_stars(2)
		main.wanted.last_seen = main.player.global_position
		await _wait(25)
		await _shot("08w_wanted")
		main.wanted.clear()
		main.camera_rig.yaw = 0.0
		await _wait(5)
	# 08x: out of their sight. Two officers search round where you were last seen (the
	# yellow circle and diamond on the minimap), each with their view cone; you are 45 m
	# behind the nearer one, down the street.
	if main.get("wanted"):
		main.wanted._backup_check = 100000.0
		# (The beat and the patrol cars sit this one out: any of them might be down this street.)
		var others: Array = get_tree().get_nodes_in_group("police")
		var ran: Array = others.map(func(one: Node) -> Array: return [one.is_processing(), one.is_physics_processing()])
		for one in others:
			one.remove_from_group("police")
			one.set_process(false)
			one.set_physics_process(false)
		var seekers: Array[Node3D] = [main.spawn_cop_at(Vector3(2.5, 0, 60)), main.spawn_cop_at(Vector3(24.0, 0, 52))]
		seekers[0].look_at(seekers[0].global_position + Vector3.FORWARD, Vector3.UP)
		seekers[1].look_at(seekers[1].global_position + Vector3.RIGHT, Vector3.UP)
		main.player.global_position = Vector3(2.5, 0.3, 105)
		main.player.set_facing(0.0)
		main.camera_rig.yaw = 0.0
		main.camera_rig.snap_to_target()
		main.wanted.heat = 3.0
		main.wanted._set_stars(2)
		main.wanted.last_seen = Vector3(2.5, 0, 45)
		main.wanted.unseen_time = 0.0
		await _wait(420)  # seven seconds: there, a look round, and off to a spot each
		print("08x: seen %s, search radius %.0f m, officers %.0f and %.0f m from the last-seen point" % [main.wanted.seen, main.wanted.search_radius(),
				seekers[0].global_position.distance_to(main.wanted.last_seen), seekers[1].global_position.distance_to(main.wanted.last_seen)])
		await _shot("08x_search")
		main.wanted.clear()
		main.wanted._backup_check = 1.0
		for one in seekers:
			if is_instance_valid(one):
				one.queue_free()
		for k in others.size():
			others[k].add_to_group("police")
			others[k].set_process(ran[k][0])
			others[k].set_physics_process(ran[k][1])
		await _wait(5)
	# 08p: a patrol car on a chase, lights flashing, officers getting out.
	if main.get("traffic") and main.traffic.has_method("patrol_cars") and not main.traffic.patrol_cars().is_empty():
		var unit: Node3D = main.traffic.patrol_cars()[0]
		var fwd: Vector3 = -unit.global_transform.basis.z
		main.player.global_position = unit.global_position + fwd * 14.0 + unit.global_transform.basis.x * 4.0 + Vector3(0, 0.3, 0)
		main.wanted.heat = 3.0
		main.wanted._set_stars(2)
		main.wanted.last_seen = main.player.global_position
		var cam2 := Camera3D.new()
		main.add_child(cam2)
		await _wait(50)
		var side: Vector3 = unit.global_transform.basis.x
		var ahead: Vector3 = -unit.global_transform.basis.z
		cam2.global_position = unit.global_position + ahead * 9.0 - side * 7.0 + Vector3(0, 2.4, 0)
		cam2.look_at(unit.global_position + ahead * 3.0 + Vector3.UP)
		cam2.make_current()
		await _wait(5)
		await _shot("08p_patrol_chase")
		cam2.queue_free()
		main.camera_rig.get_child(0).get_child(0).make_current()
		main.wanted.clear()
		await _wait(5)
	# 08n: night drive: brake lights and the left signal on, the headlight beam ahead.
	var night_car: Node3D = null
	for v in get_tree().get_nodes_in_group("vehicle"):
		if v.vehicle_id == "base.hatchback":
			night_car = v
	if night_car and night_car.get("lights"):
		main.day_night.set_time(22.5)
		for other in get_tree().get_nodes_in_group("vehicle"):
			if other != night_car and other.global_position.distance_to(Vector3(2.8, 0, 30)) < 25.0:
				other.global_position += Vector3(30, 0, 0)
		for other in get_tree().get_nodes_in_group("traffic"):
			if other.global_position.distance_to(Vector3(2.8, 0, 30)) < 40.0:
				other.remove_from_group("traffic")
				other.queue_free()
		# Physics learns of the moves above at its next step: put the car down only then, or
		# it lands in the scooter that "was" there and is thrown aside.
		await _wait(2)
		night_car.speed = 0.0
		night_car.global_position = Vector3(2.8, 0.0, 30)
		night_car.rotation.y = 0.0
		main.player.global_position = night_car.global_position + Vector3(1.5, 0, 0)
		main.player.enter_vehicle(night_car)
		main.camera_rig.yaw = 0.0
		main.camera_rig.snap_to_target()
		Input.action_press("move_forward")
		await _wait(100)
		Input.action_release("move_forward")
		Input.action_press("move_back")
		Input.action_press("move_left")
		await _wait(2)
		var night_cam := Camera3D.new()
		main.add_child(night_cam)
		night_cam.global_position = night_car.global_transform * Vector3(-2.0, 1.5, 5.5)
		night_cam.look_at(night_car.global_transform * Vector3(0, 0.6, -3.0))
		night_cam.make_current()
		await _wait(1)
		# Freeze the lights on the signal's lit half of the blink (software rendering is slow
		# enough that the real blink could land on either half).
		night_car.lights.set_process(false)
		for lamp in night_car.lights._left:
			lamp.visible = true
		for m in night_car.lights._brake_materials:
			m.emission_energy_multiplier = night_car.lights.BRAKE_GLOW
		await _shot("08n_night_lights")
		Input.action_release("move_back")
		Input.action_release("move_left")
		night_car.lights.set_process(true)
		night_cam.queue_free()
		main.camera_rig.get_child(0).get_child(0).make_current()
		main.player.exit_vehicle()
		main.day_night.set_time(17.0)
		await _wait(5)
	# 08c: after a crash: a smoking car, a burnt-out wreck behind it, a bin knocked over.
	var hurt_car: Node3D = null
	var burnt: Node3D = null
	for v in get_tree().get_nodes_in_group("vehicle"):
		if v.vehicle_id == "base.hatchback":
			hurt_car = v
		elif v.vehicle_id == "bayport.taxi":
			burnt = v
	if hurt_car and burnt and hurt_car.get("damage"):
		main.day_night.set_time(16.0)
		# Everything moved for this shot goes back after it, so the shots that follow (the
		# taxi's, the phone's) are taken from where they always were.
		var hurt_car_was: Transform3D = hurt_car.global_transform
		var burnt_was: Transform3D = burnt.global_transform
		var player_was: Vector3 = main.player.global_position
		var spot := Vector3(2.8, 0.6, 34)
		for other in get_tree().get_nodes_in_group("traffic"):
			if other.global_position.distance_to(spot) < 45.0:
				other.remove_from_group("traffic")
				other.queue_free()
		# The hatchback is still rolling from the night drive above (you got out at speed):
		# stop it, or it coasts out of the frame. Both cars go straight onto the road: a
		# parked car does no physics, so one put down in the air would hang there.
		hurt_car.speed = 0.0
		hurt_car.velocity = Vector3.ZERO
		var on_road := Vector3(spot.x, 0.0, spot.z)
		hurt_car.global_position = on_road
		hurt_car.rotation.y = 0.3
		hurt_car.set_condition(25.0)
		burnt.global_position = on_road + Vector3(-1.5, 0, 9)
		burnt.rotation.y = 2.4
		burnt.set_condition(0.0)
		var tipped: Node3D = get_tree().get_nodes_in_group("prop")[0]
		tipped.global_position = spot + Vector3(2.2, -0.3, -2.5)
		tipped.knock(Vector3(4, 0, -2), tipped.global_position)
		main.player.global_position = spot + Vector3(4.0, 0.2, 3.0)
		var crash_cam := Camera3D.new()
		main.add_child(crash_cam)
		crash_cam.global_position = spot + Vector3(-4.5, 2.6, -8.0)
		crash_cam.look_at(spot + Vector3(-0.5, 0.5, 3.5))
		crash_cam.make_current()
		await _wait(240)  # a few seconds: the smoke needs time to rise into a column
		await _shot("08c_crash_damage")
		crash_cam.queue_free()
		main.camera_rig.get_child(0).get_child(0).make_current()
		hurt_car.repair()
		burnt.repair()
		hurt_car.global_transform = hurt_car_was
		burnt.global_transform = burnt_was
		main.player.global_position = player_was
		main.day_night.set_time(17.0)
		await _wait(5)
	# 08d: parked half on the curb: the body leans, every wheel stands on its own ground.
	if hurt_car and hurt_car.get("suspension"):
		# The next block's west curb (its edge at x = 58, the ramp up to 58.35), between a
		# power pole and a bin.
		var curb_spot := Vector3(58.55, 0.4, 30.0)
		for other in get_tree().get_nodes_in_group("traffic"):
			if other.global_position.distance_to(curb_spot) < 45.0:
				other.remove_from_group("traffic")
				other.queue_free()
		var curb_car: Node3D = main.spawn_vehicle("base.hatchback", curb_spot, 0.1, "shot:curb")
		var stood: Vector3 = main.player.global_position
		main.player.global_position = curb_spot + Vector3(-8.0, 0.0, 16.0)
		main.day_night.set_time(16.0)
		var curb_cam := Camera3D.new()
		main.add_child(curb_cam)
		curb_cam.fov = 38.0
		curb_cam.global_position = curb_spot + Vector3(-1.9, 0.3, 5.6)
		curb_cam.look_at(curb_spot + Vector3(-0.1, 0.1, 0.0))
		curb_cam.make_current()
		await _wait(90)
		await _shot("08d_suspension_curb")
		curb_cam.queue_free()
		main.camera_rig.get_child(0).get_child(0).make_current()
		curb_car.queue_free()
		main.player.global_position = stood
		main.day_night.set_time(17.0)
		await _wait(5)
	# 08h: a handbrake turn: at 14 m/s the rear wheels lock and the back steps out; the car
	# goes on the way it was going while its nose points into the turn.
	if hurt_car and hurt_car.get("handling"):
		var slide_from := Vector3(2.8, 0.6, 58.0)
		for other in get_tree().get_nodes_in_group("traffic"):
			if other.global_position.distance_to(slide_from + Vector3(0, 0, -20)) < 45.0:
				other.remove_from_group("traffic")
				other.queue_free()
		var slider: Node3D = main.spawn_vehicle("base.hatchback", slide_from, 0.0, "shot:slide")
		var stood: Vector3 = main.player.global_position
		main.day_night.set_time(16.0)
		await _wait(30)
		main.player.global_position = slider.global_position + Vector3(-1.5, 0, 0)
		main.player.enter_vehicle(slider)
		slider.speed = 14.0
		await _wait(2)
		Input.action_press("handbrake")
		Input.action_press("move_left")
		await _wait(32)
		Input.action_release("handbrake")
		Input.action_release("move_left")
		slider.set_physics_process(false)  # (held where it is for the picture)
		print("slide: %.0f deg at %.1f m/s" % [rad_to_deg(slider.handling.angle(slider.speed)), slider.speed])
		var slide_cam := Camera3D.new()
		main.add_child(slide_cam)
		var at: Vector3 = slider.global_position
		slide_cam.global_position = at + Vector3(3.0, 4.2, 12.0)
		slide_cam.look_at(at + Vector3(0.0, 0.0, 1.0))
		slide_cam.make_current()
		await _shot("08h_handbrake_slide")
		slide_cam.queue_free()
		main.camera_rig.get_child(0).get_child(0).make_current()
		main.player.exit_vehicle()
		slider.queue_free()
		get_tree().get_first_node_in_group("skid_marks").queue_free()  # (no rubber in later shots)
		main.player.global_position = stood
		main.day_night.set_time(17.0)
		await _wait(5)
	# 08e: swimming out past the pier, the boat moored on its far side.
	if main.pier:
		var pier_end: Vector3 = main.pier.get_meta("end")
		var pier_yaw: float = main.pier.get_meta("mooring")["yaw"]
		var seaward := Vector3(-sin(pier_yaw), 0, -cos(pier_yaw))
		var boat_side := Vector3(-seaward.z, 0, seaward.x)
		var dry: Vector3 = main.player.global_position
		var rig_yaw: float = main.camera_rig.yaw
		var energy := GameState.energy
		var swim_from := pier_end - seaward * 14.0 - boat_side * 6.0
		main.terrain.build_near_now(pier_end)
		main.player.global_position = Vector3(swim_from.x, main.water.level - main.player.FLOAT_DEPTH, swim_from.z)
		main.player.velocity = Vector3.ZERO
		main.camera_rig.yaw = atan2(-seaward.x, -seaward.z)
		main.day_night.set_time(16.0)
		await _wait(2)
		Input.action_press("move_forward")
		await _wait(100)
		var swimmer: Vector3 = main.player.global_position
		var swim_cam := Camera3D.new()
		main.add_child(swim_cam)
		swim_cam.fov = 46.0
		swim_cam.global_position = Vector3(swimmer.x, main.water.level + 1.0, swimmer.z) + seaward * 1.2 - boat_side * 4.2
		swim_cam.look_at(Vector3(swimmer.x, main.water.level + 0.2, swimmer.z) + seaward * 1.6 + boat_side * 1.0)
		swim_cam.make_current()
		await _shot("08e_swimming")
		Input.action_release("move_forward")
		swim_cam.queue_free()
		main.camera_rig.get_child(0).get_child(0).make_current()
		main.player.global_position = dry
		main.player.velocity = Vector3.ZERO
		main.camera_rig.yaw = rig_yaw
		GameState.energy = energy
		main.day_night.set_time(17.0)
		main.terrain.build_near_now(dry)
		await _wait(170)  # the energy bar shows for 2.5 s after a swim: keep it out of the next shots
	# 08f: a car that went off the pier, going under nose first while you watch from the deck.
	if main.pier:
		var sunk_end: Vector3 = main.pier.get_meta("end")
		var sunk_yaw: float = main.pier.get_meta("mooring")["yaw"]
		var sunk_out := Vector3(-sin(sunk_yaw), 0, -cos(sunk_yaw))
		var sunk_side := Vector3(-sunk_out.z, 0, sunk_out.x)
		var watcher_was: Transform3D = main.player.global_transform
		var watcher_faced: float = main.player.facing()
		# The far side from the moored boat, 6 m off the deck, in about 3 m of water.
		var sunk_spot := sunk_end - sunk_out * 13.0 - sunk_side * 6.5
		sunk_spot.y = main.water.level + 0.3
		main.player.global_position = sunk_end - sunk_out * 15.5 - sunk_side * 1.0 + Vector3(0, 0.1, 0)
		main.player.velocity = Vector3.ZERO
		main.terrain.build_near_now(sunk_end)
		main.day_night.set_time(16.0)
		await _wait(2)
		var to_car: Vector3 = sunk_spot - main.player.global_position
		main.player.set_facing(atan2(-to_car.x, -to_car.z))
		var sunk_car: Node3D = main.spawn_vehicle("base.hatchback", sunk_spot, sunk_yaw - 0.35, "shot:sunk")
		var sunk_cam := Camera3D.new()
		main.add_child(sunk_cam)
		sunk_cam.fov = 42.0
		sunk_cam.global_position = sunk_end - sunk_out * 20.5 + sunk_side * 0.6 + Vector3(0, 2.4, 0)
		sunk_cam.look_at(sunk_spot + Vector3(0, -0.2, 0) + sunk_side * 1.5)
		sunk_cam.make_current()
		for i in 240:
			await get_tree().physics_frame
			# Flooded, and far enough down that the bonnet is under and the tail still shows.
			if sunk_car.sunk and main.water.depth(sunk_car.global_position) > 0.85:
				break
		await _shot("08f_sunk_car")
		sunk_cam.queue_free()
		main.camera_rig.get_child(0).get_child(0).make_current()
		sunk_car.queue_free()
		main.player.global_transform = watcher_was
		main.player.set_facing(watcher_faced)
		main.player.velocity = Vector3.ZERO
		await _wait(2)
		main.day_night.set_time(17.0)
		await _wait(5)
	# 08g: run down in the street. The car is yours; the walker is in the air.
	if true:
		var hit_was: Transform3D = main.player.global_transform
		var hit_faced: float = main.player.facing()
		# Traffic in this stretch waits out of sight for the second it takes.
		var hit_paused: Array = []
		for hit_other in get_tree().get_nodes_in_group("traffic"):
			var hit_at: Vector3 = hit_other.global_position
			if hit_at.x > -13.0 and hit_at.x < 1.0 and hit_at.z > -30.0 and hit_at.z < 80.0:
				hit_paused.append(hit_other)
				hit_other.visible = false
				hit_other.set_physics_process(false)
				hit_other.set_process(false)
		main.day_night.set_time(16.0)
		var hit_car: Node3D = main.spawn_vehicle("base.hatchback", Vector3(-3, 0.3, 46), 0.0, "shot:hit")
		var hit_walker: Node3D = load("res://core/person.gd").new()
		hit_walker.setup(&"pedestrian", main.region.get("city", {}), Vector2i.ZERO, 0, 1, {"shirt": "red"})
		main.npc_root.add_child(hit_walker)
		hit_walker.set_process(false)
		hit_walker.global_position = Vector3(-3, 0, 30)
		hit_walker.rotation.y = PI * 0.5
		await _wait(30)
		main.player.enter_vehicle(hit_car)
		var hit_cam := Camera3D.new()
		main.add_child(hit_cam)
		hit_cam.fov = 55.0
		# On the sidewalk: a camera inside the building line is behind its occluder.
		hit_cam.global_position = Vector3(1.6, 1.5, 21.0)
		hit_cam.look_at(Vector3(-3, 0.9, 27.5))
		hit_cam.make_current()
		var hit_frames := 0
		for i in 240:
			hit_car.speed = 12.0
			await get_tree().physics_frame
			if hit_walker.state == "thrown":
				hit_frames += 1
				if hit_frames >= 9:
					break
		await _shot("08g_run_over")
		hit_cam.queue_free()
		main.camera_rig.get_child(0).get_child(0).make_current()
		main.player.exit_vehicle()
		hit_car.queue_free()
		hit_walker.queue_free()
		main.wanted.clear()
		for hit_other in hit_paused:
			if is_instance_valid(hit_other):
				hit_other.visible = true
				hit_other.set_physics_process(true)
				hit_other.set_process(true)
		main.player.global_transform = hit_was
		main.player.set_facing(hit_faced)
		main.player.velocity = Vector3.ZERO
		main.day_night.set_time(17.0)
		await _wait(5)
	main.phone.toggle()
	main.phone._show("map")
	await _wait(10)
	await _shot("09_roads_map")
	# 09f: driving the taxi, someone hails it.
	var cab: Node3D = null
	for v in get_tree().get_nodes_in_group("vehicle"):
		if v.vehicle_id == "bayport.taxi":
			cab = v
	if cab and main.get("taxi_fares"):
		main.phone.toggle()
		main.player.global_position = cab.global_position + Vector3(-1, 0, 0)
		main.player.enter_vehicle(cab)
		main.taxi_fares.cooldown = 0.0
		for i in 240:
			await get_tree().physics_frame
			if main.taxi_fares.caller:
				break
		var who: Node3D = main.taxi_fares.caller
		if who:
			var to_npc: Vector3 = who.global_position - cab.global_position
			to_npc.y = 0.0
			cab.rotation.y = atan2(-to_npc.x, -to_npc.z)
			main.camera_rig.yaw = cab.rotation.y
			main.camera_rig.snap_to_target()
			await _wait(40)
			await _shot("09f_taxi_hail")
		main.player.exit_vehicle()
		main.phone.toggle()
	main.phone._show("jobs")
	await _wait(10)
	await _shot("09d_phone_jobs")
	main.phone.toggle()
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.far = 6000.0
	cam.make_current()
	# 10a: Bayport from 900 m out (blocks this far are drawn as one plain surface each).
	cam.global_position = Vector3(-820, 60, 420)
	cam.look_at(Vector3(80, 10, 80))
	await _wait(10)
	await _shot("10a_city_from_afar")
	# 10s: a gas station by the road.
	if not net.pads.is_empty():
		var pad: Dictionary = net.pads[0]
		var pc: Vector3 = pad["center"]
		main.terrain.build_near_now(pc)
		cam.global_position = pc - pad["side"] * 16.0 - pad["forward"] * 18.0 + Vector3(0, 4.0, 0)
		cam.look_at(pc + Vector3(0, 2.0, 0))
		await _wait(10)
		await _shot("10s_gas_station")
	# 10: a road climbing out across the country, seen from just above it.
	var points: PackedVector3Array = net.edges[0]["points"]
	var at: Vector3 = points[mini(60, points.size() - 2)]
	var ahead: Vector3 = points[mini(75, points.size() - 1)]
	main.terrain.build_near_now(at)
	var back := (at - ahead).normalized()
	cam.global_position = at + back * 14.0 + Vector3(0, 5.0, 0)
	cam.look_at(ahead + Vector3(0, 1.0, 0))
	await _wait(10)
	await _shot("10_road_country")
	# 10b: leaving Bayport: the city street runs out onto the highway.
	var exit: PackedVector3Array = net.edges[0]["points"]
	var gate: Vector3 = exit[0]
	# From the middle of the street that runs to the gate. (The road bends as soon as it is
	# out of the city: back along the road's own line is inside the buildings, behind
	# their occluders, where the street and the ground are not drawn.)
	var middle: Vector2 = gen.city_rect.get_center()
	var out_dir := Vector3(gate.x - middle.x, 0, gate.z - middle.y)
	out_dir = (Vector3(signf(out_dir.x), 0, 0) if absf(out_dir.x) > absf(out_dir.z) else Vector3(0, 0, signf(out_dir.z)))
	main.terrain.build_near_now(gate)
	cam.global_position = gate - out_dir * 30.0 + Vector3(0, 6.0, 0)
	cam.look_at(gate + out_dir * 80.0)
	await _wait(10)
	await _shot("10b_city_exit")
	# 10d: traffic on the highway, seen from the roadside.
	if main.highway:
		var lane: PackedVector3Array = main.lanes.lines[main.lanes.along_road(1, true)]
		var stand: Vector3 = lane[mini(40, lane.size() - 1)]
		main.player.global_position = stand + Vector3(0, 1, 0)
		main.terrain.build_near_now(stand)
		for i in 2400:
			await get_tree().physics_frame
			var close := 0
			for car in main.highway.cars():
				if car.global_position.distance_to(stand) < 45.0:
					close += 1
			if close >= 1 and i > 120:
				break
		var nearest: Node3D = null
		for car in main.highway.cars():
			if nearest == null or car.global_position.distance_to(stand) < nearest.global_position.distance_to(stand):
				nearest = car
		if nearest:
			var dir: Vector3 = (nearest.global_position - stand)
			dir.y = 0.0
			dir = dir.normalized()
			cam.global_position = stand + Vector3(-dir.z, 0, dir.x) * 9.0 + Vector3(0, 2.5, 0)
			cam.look_at(nearest.global_position + Vector3(0, 1.0, 0))
			await _wait(2)
			await _shot("10d_highway_traffic")
	# 10e: a car parked on a climbing road leans with it.
	var climb := _climb(net)
	if not climb.is_empty():
		main.terrain.build_near_now(climb["pos"])
		var hill_car: Node3D = main.spawn_vehicle("bayport.taxi", climb["pos"] + Vector3(0, 0.8, 0), atan2(-climb["dir"].x, -climb["dir"].z), "shot:slope")
		await _wait(90)
		var across: Vector3 = Vector3(-climb["dir"].z, 0, climb["dir"].x)
		cam.global_position = climb["pos"] + across * 11.0 + Vector3(0, 1.8, 0)
		cam.look_at(climb["pos"] + Vector3(0, 0.8, 0))
		if main.world_gen.height(cam.global_position.x, cam.global_position.z) > cam.global_position.y - 1.0:
			cam.global_position = climb["pos"] - across * 11.0 + Vector3(0, 1.8, 0)
			cam.look_at(climb["pos"] + Vector3(0, 0.8, 0))
		await _wait(2)
		await _shot("10e_car_on_slope")
		hill_car.queue_free()
	# 10f: the longest bridge, from the bank.
	if main.bridges:
		var best_len := 0
		var span: Array = []
		for e in net.edges:
			var pts: PackedVector3Array = e["points"]
			var k := 0
			while k < pts.size():
				if not e["deck"][k]:
					k += 1
					continue
				var first := k
				while k + 1 < pts.size() and e["deck"][k + 1]:
					k += 1
				if k - first > best_len:
					best_len = k - first
					span = [pts[first], pts[(first + k) / 2], pts[k]]
				k += 1
		if not span.is_empty():
			var mid: Vector3 = span[1]
			var along: Vector3 = (span[2] - span[0]).normalized()
			var across := Vector3(-along.z, 0, along.x)
			main.terrain.build_near_now(mid)
			cam.global_position = mid + across * 45.0 - along * 25.0 + Vector3(0, 6.0, 0)
			if main.world_gen.height(cam.global_position.x, cam.global_position.z) > cam.global_position.y - 2.0:
				cam.global_position = mid - across * 45.0 - along * 25.0 + Vector3(0, 6.0, 0)
			cam.look_at(mid)
			await _wait(10)
			await _shot("10f_bridge")
	# 10j: officers on foot come round the river by the bridge (the ways on foot).
	if main.bridges and main.get("wanted") and main.get("ways_on_foot"):
		var road: Dictionary = net.edges[0]
		var line: PackedVector3Array = road["points"]
		var decks: Array[int] = []
		for k in line.size():
			if road["deck"][k] == 1:
				decks.append(k)
		if not decks.is_empty() and decks[0] > 0 and decks[-1] + 1 < line.size():
			var near_end: Vector3 = line[decks[0] - 1]
			var far_end: Vector3 = line[decks[-1] + 1]
			var over := ((far_end - near_end) * Vector3(1, 0, 1)).normalized()
			var side := Vector3(-over.z, 0, over.x)
			var you: Vector3 = far_end + side * 14.0
			you.y = gen.height(you.x, you.z)
			var before: Vector3 = main.player.global_position
			main.player.global_position = you + Vector3(0, 0.3, 0)
			main.player.velocity = Vector3.ZERO
			main.terrain.build_near_now(you)
			await _wait(10)
			# They start on the other bank, beside the water: straight at you is the river.
			# (Nobody else comes: an arrest would end the chase before the picture.)
			var others: Array = get_tree().get_nodes_in_group("police").filter(func(one: Node) -> bool: return one.get("backup") != null)
			for one in others:
				one.set_process(false)
			main.wanted._backup_check = 100000.0
			var officers: Array[Node3D] = []
			for n in 3:
				var bank: Vector3 = near_end + side * (14.0 - n * 2.0) - over * (n * 2.0)
				bank.y = gen.height(bank.x, bank.z)
				var officer: Node3D = main.spawn_cop_at(bank)
				officer.global_position = bank
				officers.append(officer)
			main.wanted.heat = 3.0
			main.wanted._set_stars(2)
			for i in 2400:
				await get_tree().physics_frame
				if main.wanted.stars == 0 or not is_instance_valid(officers[0]):
					print("10j: the chase ended after %d frames (stars %d, health %.0f)" % [i, main.wanted.stars, GameState.health])
					break
				main.wanted.unseen_time = 0.0
				main.wanted.last_seen = you
				var nearest := INF
				for officer in officers:
					nearest = minf(nearest, Vector2(officer.global_position.x - you.x, officer.global_position.z - you.z).length())
				if nearest < 8.0:
					break
			# From further up the road, looking back at the bridge: they come from the left.
			cam.global_position = you + over * 9.0 + side * 1.0 + Vector3(0, 2.6, 0)
			cam.look_at(you - side * 7.0 - over * 6.0 + Vector3(0, 1.0, 0))
			await _wait(2)
			await _shot("10j_officers_bridge")
			main.wanted.clear()
			main.wanted._backup_check = 1.0
			for officer in officers:
				if is_instance_valid(officer):
					officer.queue_free()
			for one in others:
				if is_instance_valid(one):
					one.set_process(true)
			main.player.global_position = before
			main.player.velocity = Vector3.ZERO
			await _wait(5)
	# 10k: the lanes, drawn on the ground from straight above the west gate: the streets'
	# lanes with the turns out of one of them, the street out to the gate, and the lanes of
	# the road it meets there.
	if main.lanes:
		var lanes: RefCounted = main.lanes
		var drawn := Node3D.new()
		main.add_child(drawn)
		# (The gate a road reaches: where that road's lane into the city ends.)
		var gate_at: Vector3 = lanes.junctions[lanes.to[lanes.along_road(0, false)]]
		for lane in lanes.from.size():
			# (One colour for each way along a road.)
			var there: bool = lane < lanes.back(lane)
			drawn.add_child(_ribbon(lanes.lines[lane], 0.7, Color("ff9d2e") if there else Color("35d6ff"), true))
		var arriving: int = lanes.between(lanes.corner(0, 1), lanes.corner(0, 2))
		for next in lanes.after(arriving):
			var through := PackedVector3Array([lanes.lines[arriving][1]])
			through.append_array(lanes.turn(arriving, next))
			drawn.add_child(_ribbon(through, 0.35, Color.WHITE, false))
		main.terrain.build_near_now(gate_at)
		cam.global_position = Vector3(-10.0, 92.0, gate_at.z)
		cam.look_at(Vector3(-10.0, 0.0, gate_at.z), Vector3(0, 0, -1))
		await _wait(10)
		await _shot("10k_lanes")
		drawn.queue_free()
	# 10l: through the gate, from the sidewalk inside it: a car of the streets on its way
	# out, one that has just come in, and one of the roads about to.
	if main.lanes and main.highway:
		var lanes: RefCounted = main.lanes
		var way_out := -1
		for lane in lanes.from.size():
			if lanes.leads_out(lane):
				way_out = lane
		if way_out >= 0:
			var way_in: int = lanes.back(way_out)
			var gate_at: Vector3 = lanes.junctions[lanes.to[way_out]]
			var outward: Vector3 = (gate_at - lanes.junctions[lanes.from[way_out]]).normalized()
			var road_in: int = lanes.back(lanes.after(way_out)[0])
			var road_line: PackedVector3Array = lanes.lines[road_in]
			main.traffic.set_process(false)
			main.highway.set_process(false)
			for car in get_tree().get_nodes_in_group("on_wheels"):
				if car.global_position.distance_to(gate_at) < 120.0 and not car.police:
					car.traffic.retire(car)
			var ids: Array = main.region["traffic"]["vehicles"]
			var car_script: GDScript = load("res://core/traffic_car.gd")
			var staged: Array = []
			for k in 3:
				var id := String(ids[k % ids.size()])
				var car: Node3D = car_script.new()
				if k == 0:
					car.setup(main.traffic, id, Content.vehicles[id], way_out, 1, lanes.lines[way_out][1] - outward * 7.0, 9.0)
				elif k == 1:
					car.setup(main.traffic, id, Content.vehicles[id], way_in, 1, lanes.lines[way_in][0] - outward * 5.0, 9.0)
				else:
					car.setup(main.highway, id, Content.vehicles[id], road_in, road_line.size() - 2, road_line[road_line.size() - 3], 15.0)
				car.traffic.add_child(car)
				staged.append(car)
			main.terrain.build_near_now(gate_at)
			cam.global_position = gate_at - outward * 16.0 - outward.cross(Vector3.UP) * 5.2 + Vector3(0, 2.2, 0)
			cam.look_at(gate_at + outward * 12.0 + outward.cross(Vector3.UP) * 1.0 + Vector3(0, 0.6, 0))
			await _wait(6)
			await _shot("10l_through_the_gate")
			for car in staged:
				if is_instance_valid(car) and not car.is_queued_for_deletion():
					car.traffic.retire(car)
			main.traffic.set_process(true)
			main.highway.set_process(true)
	# 10m: a patrol car out of town. You are 40 points up the road with three stars; a
	# patrol car has come out through the gate after you, and where it stops two officers
	# get out. (Nobody else comes: an arrest would end the chase before the picture.)
	if main.lanes and main.highway and main.get("wanted"):
		var road: PackedVector3Array = net.edges[0]["points"]
		var you: Vector3 = road[40] + (road[41] - road[39]).normalized().cross(Vector3.UP) * 5.0
		you.y = gen.height(you.x, you.z)
		var before: Vector3 = main.player.global_position
		main.player.global_position = you + Vector3(0, 0.3, 0)
		main.player.velocity = Vector3.ZERO
		main.terrain.build_near_now(you)
		await _wait(10)
		var others: Array = get_tree().get_nodes_in_group("police").filter(func(one: Node) -> bool: return one.get("backup") != null)
		for one in others:
			one.set_process(false)
		main.wanted._backup_check = 100000.0
		main.wanted.heat = 6.0
		main.wanted._set_stars(3)
		var stopped: Node3D = null
		for i in 5400:
			await get_tree().physics_frame
			main.wanted.unseen_time = 0.0
			main.wanted.last_seen = you
			for car in main.traffic.patrol_cars():
				if car._deploy_cool > 0.0:
					stopped = car
			if stopped:
				print("10m: a patrol car stopped %.0f m from you after %.0f s" % [stopped.global_position.distance_to(you), i / 60.0])
				break
		if stopped:
			await _wait(18)
			var to_car := ((stopped.global_position - you) * Vector3(1, 0, 1)).normalized()
			cam.global_position = you + to_car * 4.5 + to_car.cross(Vector3.UP) * 4.0 + Vector3(0, 2.0, 0)
			cam.look_at(stopped.global_position + Vector3(0, 0.7, 0))
			await _wait(2)
			await _shot("10m_patrol_car_out_of_town")
		else:
			print("10m: no patrol car came")
		main.wanted.clear()
		main.wanted._backup_check = 1.0
		for one in get_tree().get_nodes_in_group("police"):
			if one.get("backup") == true and not others.has(one):
				one.queue_free()
		for one in others:
			if is_instance_valid(one):
				one.set_process(true)
		main.player.global_position = before
		main.player.velocity = Vector3.ZERO
		await _wait(5)
	# 10g-h: the boat at the pier, then out on the sea.
	if main.pier:
		var boat: Node3D = null
		for v in get_tree().get_nodes_in_group("vehicle"):
			if v.vehicle_id == "base.boat":
				boat = v
		var end: Vector3 = main.pier.get_meta("end")
		var mooring: Dictionary = main.pier.get_meta("mooring")
		main.terrain.build_near_now(end)
		var out := Vector3(-sin(mooring["yaw"]), 0, -cos(mooring["yaw"]))
		var side := Vector3(-out.z, 0, out.x)
		cam.global_position = end - out * 22.0 - side * 9.0 + Vector3(0, 5.0, 0)
		cam.look_at(boat.global_position)
		await _wait(20)
		await _shot("10g_boat_pier")
		var ashore: Vector3 = main.player.global_position
		main.player.global_position = boat.global_position + Vector3(0, 1, 0)
		main.player.enter_vehicle(boat)
		Input.action_press("move_forward")
		Input.action_press("move_left")
		await _wait(150)
		Input.action_release("move_left")
		await _wait(60)
		Input.action_release("move_forward")
		var heading := -boat.global_transform.basis.z
		cam.global_position = boat.global_position - heading * 11.0 + Vector3(0, 4.0, 0) + Vector3(-heading.z, 0, heading.x) * 4.0
		cam.look_at(boat.global_position + heading * 6.0)
		await _wait(2)
		await _shot("10h_boat_sea")
		# Back ashore: left out here the player would be swimming through the shots that follow.
		main.player.exit_vehicle()
		main.player.global_position = ashore
		main.player.velocity = Vector3.ZERO
	# 11-12: each town from the air and from its main street; 13: a village.
	var shots := 0
	for town in net.settlements:
		var c := Vector3(town["center"].x, town["height"], town["center"].y)
		var tag := "town" if town["kind"] == "town" else "village"
		if tag == "village" and shots >= 3:
			continue
		main.terrain.build_near_now(c)
		cam.global_position = c + Vector3(110, 75, 110)
		cam.look_at(c)
		await _wait(10)
		await _shot("11_%s_%s_air" % [tag, String(town["name"]).to_lower().replace(" ", "_")])
		shots += 1
		if tag == "village":
			continue
		var line: Array = []
		for e in net.edges:
			if net.nodes[e["a"]] == town["center"] or net.nodes[e["b"]] == town["center"]:
				line = Array(e["points"])
				if net.nodes[e["b"]] == town["center"]:
					line.reverse()
				break
		if line.size() > 12:
			var street: Vector3 = line[11]
			var heading: Vector3 = (street - line[10]).normalized()
			cam.global_position = street + Vector3(0, 2.2, 0) + Vector3(heading.z, 0, -heading.x) * 2.0
			cam.look_at(line[1] + Vector3(0, 2.0, 0))
			await _wait(10)
			await _shot("12_town_%s_street" % String(town["name"]).to_lower().replace(" ", "_"))
			if OS.get_environment("OPENVILLE_COUNT") != "":
				var counts := {}
				for g in main.find_children("*", "GeometryInstance3D", true, false):
					if not g.is_visible_in_tree():
						continue
					var aabb: AABB = g.global_transform * g.get_aabb()
					var dist := cam.global_position.distance_to(aabb.get_center())
					if g.visibility_range_end > 0.0 and dist > g.visibility_range_end:
						continue
					if not cam.is_position_in_frustum(aabb.get_center()) and aabb.size.length() < 50.0:
						continue
					var surfaces: int = g.mesh.get_surface_count() if g is MeshInstance3D and g.mesh else 1
					var path := str(g.get_path()).split("/")
					var key := "%s/%s" % [path[3] if path.size() > 3 else "?", g.get_class()]
					counts[key] = counts.get(key, 0) + surfaces
				var keys := counts.keys()
				keys.sort_custom(func(a, b): return counts[a] > counts[b])
				for k in keys.slice(0, 12):
					print("COUNT ", k, " ", counts[k])


## The middle of a steady, straight climb.
func _climb(net) -> Dictionary:
	for e in net.edges:
		var pts: PackedVector3Array = e["points"]
		for k in range(3, pts.size() - 4):
			var a := pts[k - 3]
			var b := pts[k + 3]
			var grade := (b.y - a.y) / Vector2(b.x - a.x, b.z - a.z).length()
			var heading := Vector2(pts[k + 1].x - pts[k].x, pts[k + 1].z - pts[k].z).normalized()
			if absf(grade) > 0.075 and Vector2(b.x - a.x, b.z - a.z).normalized().dot(heading) > 0.998:
				return {"pos": pts[k], "dir": Vector3(b.x - a.x, 0, b.z - a.z).normalized() * signf(grade), "grade": absf(grade)}
	return {}


func _find_beach(gen) -> Vector3:
	# Walk outward from the island center to the south-west until the ground meets the sea.
	var dir := Vector2(-0.6, 0.8).normalized()
	var p: Vector2 = gen.center
	var last := p
	for i in 4000:
		p = gen.center + dir * i
		if gen.height(p.x, p.y) < gen.sea_level + 0.5:
			break
		last = p
	return Vector3(last.x, gen.height(last.x, last.y), last.y)


## A line of points as a flat strip just above the ground, with an arrowhead at its end.
func _ribbon(points: PackedVector3Array, width: float, colour: Color, arrow: bool) -> MeshInstance3D:
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = colour
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	var lift := Vector3(0, 0.3, 0)
	var along := Vector3.FORWARD
	for k in points.size() - 1:
		along = ((points[k + 1] - points[k]) * Vector3(1, 0, 1)).normalized()
		var half := along.cross(Vector3.UP) * width * 0.5
		for corner: Vector3 in [points[k] - half, points[k] + half, points[k + 1] + half, points[k] - half, points[k + 1] + half, points[k + 1] - half]:
			mesh.surface_add_vertex(corner + lift)
	if arrow:
		var tip: Vector3 = points[points.size() - 1]
		var barb := along.cross(Vector3.UP) * width * 1.6
		for corner: Vector3 in [tip + along * width * 3.0, tip + barb, tip - barb]:
			mesh.surface_add_vertex(corner + lift)
	mesh.surface_end()
	var strip := MeshInstance3D.new()
	strip.mesh = mesh
	return strip
