extends Node
## Pictures of how the game looks, small and quick enough for a machine with no graphics
## card: a studio with every vehicle and a row of people, and a few fixed places in the
## world. CI renders them on a branch and on main (.github/workflows/look.yml):
##   godot --path . res://tests/look.tscn -- --out=/tmp/look [--quality=low] [--only=studio]
## Nothing is drawn while the world settles, only the pictures themselves. For each it
## prints what drawing it takes, which does not depend on the machine:
##   LOOK <name> draw_calls=<n> primitives=<n>
## and how much of that is what you see and how much its shadows (OF_WHICH).

const Humanoid := preload("res://core/humanoid.gd")
const PLANTS := "res://core/plants.gd"
## High over the city: its light, none of its streets.
const STUDIO := Vector3(-60, 420, -60)

var _out := "user://look"
var _only := ""
var _main: Node
var _camera: Camera3D


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _wait(steps: int) -> void:
	for i in steps:
		await get_tree().physics_frame


func _shot(shot_name: String, from: Vector3, at: Vector3, fov := 60.0) -> void:
	if _only != "" and not shot_name.begins_with(_only):
		return
	_camera.fov = fov
	_camera.global_position = from
	_camera.look_at(at)
	_camera.make_current()
	await _wait(4)
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	_print_cost(shot_name)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, shot_name])
	# The same view without the city's own meshes: the difference is what the city costs.
	var city := _main.get_node_or_null("City") as Node3D
	if city and shot_name.begins_with("street"):
		city.visible = false
		for i in 3:
			await RenderingServer.frame_post_draw
		_print_cost(shot_name + "_without_city")
		city.visible = true
	RenderingServer.render_loop_enabled = false


func _print_cost(shot_name: String) -> void:
	print("LOOK %s draw_calls=%d primitives=%d" % [shot_name,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	var view := get_viewport().get_viewport_rid()
	var parts := []
	for type in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
		parts.append(RenderingServer.viewport_get_render_info(view, type, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		parts.append(RenderingServer.viewport_get_render_info(view, type, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
	print("OF_WHICH %s seen %d draw calls, %d primitives; for shadows %d, %d" % ([shot_name] + parts))


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	var from := Time.get_ticks_msec()
	_main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(_main)
	print("READY after %d ms" % (Time.get_ticks_msec() - from))
	_main.hud.visible = false
	_sky_now("clear", 0.0)
	_main.day_night.paused = true
	_main.day_night.set_time(16.0)
	_camera = Camera3D.new()
	_camera.far = 6000.0
	_main.add_child(_camera)
	await _wait(200)
	# (CI draws the four parts on four machines.)
	var args := OS.get_cmdline_user_args()
	var part := 0
	for arg in args:
		if arg.begins_with("--part="):
			part = int(arg.trim_prefix("--part="))
	if part in [0, 1]:
		await _studio()
		await _plain()
		await _island()
		await _buttons()
	if part in [0, 2]:
		await _poses()
		await _moves()
		await _places()
		await _screens()
	if part in [0, 4]:
		await _weapons()
	if part in [0, 3]:
		await _steps()
		await _skies()
		await _menus()
		await _jakarta()
	get_tree().quit()


func _studio() -> void:
	var floor_mesh := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(80, 0.2, 80)
	floor_mesh.mesh = slab
	floor_mesh.material_override = Content.material("sidewalk", "concrete")
	_main.add_child(floor_mesh)
	floor_mesh.global_position = STUDIO - Vector3(0, 0.1, 0)
	var ids: Array = Content.vehicles.keys()
	ids.sort()
	for i in ids.size():
		var model := Content.build_model(Content.vehicles[ids[i]].get("model", {}))
		_main.add_child(model)
		model.global_position = STUDIO + Vector3((i - (ids.size() - 1) * 0.5) * 3.4, 0, 0)
		model.rotation.y = deg_to_rad(25)
	await _shot("studio_vehicles_front", STUDIO + Vector3(-3, 3.6, -13), STUDIO + Vector3(0, 0.6, 0), 55)
	await _shot("studio_vehicles_back", STUDIO + Vector3(3, 3.2, 13), STUDIO + Vector3(0, 0.6, 0), 55)
	var hatch := STUDIO + Vector3((ids.find("base.hatchback") - (ids.size() - 1) * 0.5) * 3.4, 0, 0)
	await _shot("studio_car_close", hatch + Vector3(-2.6, 1.7, -4.4), hatch + Vector3(0, 0.6, 0), 45)

	var people := STUDIO + Vector3(0, 0, 25)
	var looks := [["red", "denim", "skin_light"], ["teal_dark", "dark", "skin_dark"], ["white", "navy", "skin_tan"],
		["mustard", "denim", "skin_medium"], ["navy", "dark", "skin_light"], ["wall_sky", "denim", "skin_dark"]]
	for i in looks.size():
		var body := Humanoid.new()
		body.configure(looks[i][0], looks[i][1], looks[i][2], i == 3)
		if i == 4:
			body.cap = "navy"
		_main.add_child(body)
		body.global_position = people + Vector3((i - 2.5) * 1.1, 0, 0)
		if i == 5:
			body.set_pose("sit")
		elif i % 2 == 1:
			for step in 12 + i * 7:
				body.animate(4.0 if i == 1 else 1.6, 1.0 / 60.0)
	await _shot("studio_people", people + Vector3(-1.2, 1.5, -6.2), people + Vector3(0, 0.95, 0), 45)
	await _shot("studio_people_side", people + Vector3(-6.0, 1.6, -3.2), people + Vector3(0, 0.95, 0), 40)
	await _shot("studio_person_close", people + Vector3(-3.1, 1.6, -1.7), people + Vector3(-2.7, 1.35, 0), 40)
	# A walk and a run, seen from the side: moments of a stride next to each other.
	for i in 8:
		var body := Humanoid.new()
		body.configure("blue", "denim", "skin_tan")
		_main.add_child(body)
		body.global_position = people + Vector3((i - 3.5) * 1.15, 0, 9)
		body.rotation.y = PI * 0.5
		for step in 60 + (i % 4) * (9 if i < 4 else 6):
			body.animate(1.4 if i < 4 else 6.0, 1.0 / 60.0)
	for i in 2:
		var caller := Humanoid.new()
		caller.configure(["wall_mint", "mustard"][i], "denim", ["skin_tan", "skin_dark"][i], i == 1)
		_main.add_child(caller)
		caller.global_position = people + Vector3(i * 0.9, 0, 18)
		caller.rotation.y = -0.6 + i * 1.4
		caller.phoning = true
	await _shot("studio_phoning", people + Vector3(0.45, 1.5, 15.6), people + Vector3(0.45, 1.3, 18), 40)
	await _shot("studio_people_moving", people + Vector3(0, 1.3, 2.2), people + Vector3(0, 0.9, 9), 45)

	# What grows on the island, close by and (behind) as it is from afar.
	var bed := STUDIO + Vector3(0, 0, -30)
	var kinds := ["palm", "tree", "mangrove"]
	for i in kinds.size():
		for row in 2:
			var plant := MeshInstance3D.new()
			if ResourceLoader.exists(PLANTS):
				plant.mesh = load(PLANTS).mesh(kinds[i], row == 0)
			else:
				plant.mesh = _main.terrain._tree_mesh(kinds[i])
			_main.add_child(plant)
			plant.global_position = bed + Vector3((i - 1) * 8.5, 0, row * -9.0)
	await _shot("studio_plants", bed + Vector3(2, 3.2, 15), bed + Vector3(0, 3.6, 0), 60)
	await _shot("studio_plants_above", bed + Vector3(-8, 11, 9), bed + Vector3(-1, 3.5, 0), 60)


## Every pose a body has, from the side and from the front, eight to a picture.
func _poses() -> void:
	var place := STUDIO + Vector3(120, 0, 0)
	var floor_mesh := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(60, 0.2, 60)
	floor_mesh.mesh = slab
	floor_mesh.material_override = Content.material("sidewalk", "concrete")
	_main.add_child(floor_mesh)
	floor_mesh.global_position = place - Vector3(0, 0.1, 0)
	# [the pose, how fast they walk in it, crouched or not]
	var row := [["aim_one", 0.0, false], ["aim_two", 0.0, false], ["aim_two", 1.4, false], ["aim_one", 0.0, true], ["crouch", 0.0, false], ["crouch", 1.4, false], ["lean", 0.0, false], ["sit", 0.0, false],
		["phone", 0.0, false], ["film", 0.0, false], ["hands_up", 0.0, false], ["talk", 0.0, false], ["sweep", 0.0, false], ["point", 0.0, false], ["kneel", 0.0, false], ["dance", 0.0, false], ["cheer", 0.0, false]]
	var looks := [["red", "denim", "skin_light"], ["blue", "dark", "skin_tan"], ["mustard", "denim", "skin_dark"], ["white", "navy", "skin_tan"]]
	for turn in 2:
		var bodies: Array[Node3D] = []
		for i in row.size():
			var body := Humanoid.new()
			body.configure(looks[i % 4][0], looks[i % 4][1], looks[i % 4][2])
			_main.add_child(body)
			bodies.append(body)
			body.global_position = place + Vector3((i % 9 - 4) * 1.15, 0, i / 9 * 12.0)
			body.rotation.y = PI * 0.5 if turn == 0 else 0.35
			if body.has_pose(row[i][0]):
				body.low = row[i][2]
				body.set_pose(row[i][0])
				body.settle()
				for step in 90 + i * 5:
					body.animate(row[i][1], 1.0 / 60.0)
		for n in 2:
			var middle := place + Vector3(0, 0.95, n * 12.0)
			await _shot("poses_%s_%d" % [["side", "front"][turn], n + 1], middle + Vector3(0, 0.25, -6.6), middle, 46)
		for body in bodies:
			body.free()


## The body on its way over, up and down things, under water, and out of its own eyes. (A base
## from before it could has none of them.)
func _moves() -> void:
	if _main.get("systems") == null or not _main.systems.has("climbing"):
		return
	_main.day_night.set_time(16.0)
	await _stages()
	await _on_the_way()
	await _under_water()
	await _own_eyes()


## The moments of each move, from the side and from the front.
func _stages() -> void:
	var place := STUDIO + Vector3(120, 0, -60)
	_block(place - Vector3(0, 0.1, 0), Vector3(40, 0.2, 20))
	var row := [["vault", 0.0], ["vault", 0.45], ["vault", 0.78], ["mantle", 0.0], ["mantle", 0.35], ["mantle", 0.6], ["mantle", 0.8], ["climb", 0.0], ["climb", 0.5],
		["slide", 0.0], ["roll", 0.25], ["roll", 0.6], ["leap", 0.0], ["leap", 1.0], ["choke", 0.0], ["swim", 0.0], ["swim", 2.1], ["swim", 2.1]]
	for turn in 2:
		var bodies: Array[Node3D] = []
		for i in row.size():
			var body := Humanoid.new()
			body.configure(["red", "blue", "mustard"][i % 3], ["denim", "dark"][i % 2], ["skin_light", "skin_tan", "skin_dark"][i % 3])
			_main.add_child(body)
			bodies.append(body)
			body.global_position = place + Vector3((i % 9 - 4) * 1.45, 0, i / 9 * 6.0)
			body.rotation.y = PI * 0.5 if turn == 0 else 0.5
			body.set_pose(row[i][0])
			if row[i][0] == "swim":
				for step in 100 + i * 14:
					body.swim_under(row[i][1], 1.0 / 60.0, 0.0)
			elif row[i][0] == "choke":
				body.settle()
				for step in 60:
					body.animate(0.0, 1.0 / 60.0)
			else:
				body.stage(row[i][1])
		for n in 2:
			var middle := place + Vector3(0, 0.95, n * 6.0)
			await _shot("moves_%s_%d" % [["side", "front"][turn], n + 1], middle + Vector3(0, 0.25, -5.6 if n == 0 else -4.6), middle, 62 if n == 0 else 72)
		for body in bodies:
			body.free()


func _block(at: Vector3, size: Vector3, color := "sidewalk") -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var drawn := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	drawn.mesh = mesh
	drawn.material_override = Content.material(color, "concrete")
	body.add_child(drawn)
	_main.add_child(body)
	body.global_position = at


## North as far as that, or as long as that should take.
func _run_to(z: float) -> void:
	for i in 240:
		if _main.player.global_position.z <= z:
			return
		await _wait(1)


## The player, held still in the middle of what they do while the picture is taken.
func _still(shot_name: String, from: Vector3, at: Vector3, fov := 45.0) -> void:
	var player: Node3D = _main.player
	player.process_mode = Node.PROCESS_MODE_DISABLED
	await _shot(shot_name, player.global_position + from, player.global_position + at, fov)
	player.process_mode = Node.PROCESS_MODE_INHERIT


## Really done, by the keys that do it: over a wall at a run, up on a ledge, up a ladder, and
## under a bar on the ground.
func _on_the_way() -> void:
	var place := STUDIO + Vector3(-120, 0, -160)
	var player: CharacterBody3D = _main.player
	_block(place + Vector3(0, -0.5, 0), Vector3(40, 1, 90))
	_block(place + Vector3(0, 0.45, 20), Vector3(5, 0.9, 0.3), "brick")
	_block(place + Vector3(0, 1.55, -4), Vector3(5, 3.1, 4), "brick")
	_block(place + Vector3(12, 2.5, -4), Vector3(5, 5, 4), "brick")
	_main.add_child(load("res://core/ladder.gd").build(place + Vector3(12, 0, -2), place + Vector3(12, 5, -2), Vector3(0, 0, 1)))
	player.visible = true
	_main.camera_rig.yaw = 0.0
	player.get_up()
	player.global_position = place + Vector3(0, 0.05, 28)
	Input.action_press("move_forward")
	Input.action_press("run")
	await _run_to(place.z + 21.7)
	Input.action_press("jump")
	for n in 3:
		await _run_to(place.z + [20.45, 19.85, 19.2][n])
		Input.action_release("jump")
		await _still("vault_%d" % (n + 1), Vector3(-4.2, 1.5, 1.0), Vector3(0, 0.8, 0))
	await _run_to(place.z + 12.0)
	player.crouch()
	await _wait(12)
	await _still("slide", Vector3(-3.4, 1.0, -1.6), Vector3(0, 0.5, 0))
	# Up to a ledge 3.1 m high: a jump, the hands on its edge, and on.
	player.get_up()
	player.global_position = place + Vector3(0, 0.05, -1.2)
	Input.action_release("run")
	await _wait(10)
	Input.action_press("jump")
	for i in 60:
		await _wait(1)
		if player.busy:
			break
	Input.action_release("jump")
	Input.action_release("move_forward")
	await _wait(25)
	await _still("hanging", Vector3(-3.2, 1.6, 2.4), Vector3(0, 1.2, 0))
	await _still("hanging_side", Vector3(-3.6, 1.6, 0.2), Vector3(0, 1.3, 0))
	Input.action_press("move_forward")
	for i in 90:
		await _wait(1)
		if player.global_position.y - place.y > 2.2:
			break
	await _still("climbing_up", Vector3(-3.6, 1.6, 0.6), Vector3(0, 0.9, 0))
	Input.action_release("move_forward")
	await _wait(70)
	player.global_position = place + Vector3(12, 0.05, -1.3)
	Input.action_press("move_forward")
	await _wait(75)
	await _still("ladder", Vector3(-3.2, 1.6, 2.0), Vector3(0, 1.0, 0))
	Input.action_release("move_forward")
	player.get_up()
	player.global_position = Vector3(3, 0.1, 26)
	await _wait(10)


## Down at the wreck, as the player sees it and from where its shape can be seen.
func _under_water() -> void:
	var sea: Node3D = _main.systems["sea_floor"]
	if sea.spot == Vector3.INF:
		return
	var player: Node3D = _main.player
	_main.day_night.set_time(13.0)
	_main.terrain.build_near_now(sea.spot)
	player.get_up()
	player.global_position = sea.spot + Vector3(7.0, 3.0, 9.0)
	_main.camera_rig.yaw = atan2(7.0, 9.0)
	_main.camera_rig.pitch = -0.2
	Input.action_press("crouch")
	Input.action_press("move_forward")
	await _wait(70)
	_main.systems["diving"].breath = 12.0
	await _screen("diving_wreck")
	await _wait(60)
	await _screen("diving_closer")
	Input.action_release("move_forward")
	Input.action_release("crouch")
	# (The sea's own look goes with the camera in use, which `_shot` makes its own.)
	await _shot("diving_reef", sea.spot + Vector3(-9, 4.0, 10), sea.spot + Vector3(0, 0.8, 0), 70)
	await _shot("diving_up", sea.spot + Vector3(6, 1.5, 6), sea.spot + Vector3(0, 9.0, -2), 75)
	player.get_up()
	player.global_position = Vector3(3, 0.1, 26)
	_main.day_night.set_time(16.0)
	await _wait(30)


## On foot and at the wheel, and the four sides the camera at the wheel cuts between.
func _own_eyes() -> void:
	var player: Node3D = _main.player
	var rig: Node3D = _main.camera_rig
	player.global_position = Vector3(3, 0.1, 40)
	player.set_facing(0.0)
	rig.yaw = 0.0
	rig.pitch = -0.1
	rig.views[false] = 2
	await _screen("first_on_foot")
	rig.pitch = -1.0
	await _screen("first_looking_down")
	rig.views[false] = 0
	rig.pitch = -0.12
	for id: String in ["base.hatchback", "base.pickup"]:
		var car: Node3D = _main.spawn_vehicle(id, Vector3(-3, 0.1, 44), 0.0, "look:" + id)
		if car == null:
			continue
		await _wait(20)
		player.enter_vehicle(car)
		rig.views[true] = 2
		await _screen("first_at_the_wheel_%s" % id.get_slice(".", 1))
		if id == "base.hatchback":
			rig.yaw += 0.9
			rig._mouse_idle = -10.0
			await _screen("first_looking_aside")
			rig._mouse_idle = 10.0
			Input.action_press("look_behind")
			await _screen("looking_behind")
			Input.action_release("look_behind")
			rig.views[true] = 3
			for n in 4:
				rig._filming = n * rig.SHOT_SECONDS + 1.0
				await _screen("cinematic_%d" % (n + 1))
		rig.views[true] = 0
		player.exit_vehicle()
		car.queue_free()
		await _wait(5)
## Weapons: each by itself, one of each class in hand from the side, worn, aimed in the
## street as you see it, someone armed behind a car, the store, and what fire looks like.
func _weapons() -> void:
	if not ResourceLoader.exists("res://core/weapon_in_hand.gd"):
		return  # (a base from before there were any)
	var InHand: GDScript = load("res://core/weapon_in_hand.gd")
	var place := STUDIO + Vector3(-120, 0, 0)
	var floor_mesh := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(60, 0.2, 60)
	floor_mesh.mesh = slab
	floor_mesh.material_override = Content.material("sidewalk", "concrete")
	_main.add_child(floor_mesh)
	floor_mesh.global_position = place - Vector3(0, 0.1, 0)
	_main.day_night.set_time(10.0)
	var ids: Array = Content.weapons.keys()
	ids.sort()
	var models: Array[Node3D] = []
	for i in ids.size():
		var model: Node3D = InHand.model_of(ids[i])
		_main.add_child(model)
		models.append(model)
		model.global_position = place + Vector3(0.55 - (i / 5) * 1.05, 2.0 - (i % 5) * 0.34, 0)
		model.rotation.y = -PI * 0.5
	await _shot("guns_all", place + Vector3(0, 1.45, -2.5), place + Vector3(0, 1.3, 0), 45)
	for model in models:
		model.free()
	var bodies: Array[Node3D] = []
	var hands: Array = []
	var looks := [["red", "denim", "skin_light"], ["blue", "dark", "skin_tan"], ["mustard", "denim", "skin_dark"], ["white", "navy", "skin_tan"]]
	for i in ids.size() + 3:
		var body := Humanoid.new()
		body.configure(looks[i % 4][0], looks[i % 4][1], looks[i % 4][2])
		_main.add_child(body)
		body.global_position = place + Vector3((i % 5 - 2) * 1.7, 0, i / 5 * 9.0)
		body.rotation.y = -PI * 0.5
		bodies.append(body)
		var hand: RefCounted = InHand.new(body)
		hands.append(hand)
		if i < ids.size():
			hand.hold(ids[i])
			if Content.weapons[ids[i]]["class"] != "melee":
				hand.aim(Vector3(1, 0, 0))
		else:
			# Lowered, and everything there is room for on the body.
			hand.hold("base.rifle" if i % 2 == 0 else "base.pistol")
			var worn: Array[String] = ["base.pistol", "base.revolver", "base.shotgun", "base.rifle", "base.bat", "base.grenade"]
			hand.wear(worn)
			body.rotation.y = [0.0, PI, -PI * 0.5][i - ids.size()]
		body.settle()
		for step in 60:
			body.animate(0.0, 1.0 / 60.0)
			hand.follow(1.0 / 60.0)
	for n in 2:
		var middle := place + Vector3(0, 1.15, n * 9.0)
		await _shot("guns_in_hand_%d" % (n + 1), middle + Vector3(0, 0.15, -4.6), middle, 62)
	var last := place + Vector3(-1.7, 1.1, 18.0)
	await _shot("guns_worn", last + Vector3(0, 0.2, -3.4), last, 60)
	await _shot("guns_close", place + Vector3(1.0, 1.7, -1.5), place + Vector3(0.3, 1.4, 0), 40)
	for body in bodies:
		body.free()

	# In the street, as you see it: aiming at someone, and the shot at night.
	var player: Node3D = _main.player
	var gunplay: Node = _main.systems["gunplay"]
	var shots: Node3D = _main.systems["shots"]
	var rig: Node3D = _main.camera_rig
	var was_visible := player.visible
	player.visible = true
	_main.day_night.set_time(16.0)
	player.global_position = Vector3(2.5, 0.1, 40)
	rig.yaw = 0.06
	rig.pitch = -0.02
	rig.snap_to_target()
	_main.terrain.build_near_now(player.global_position)
	var foe: Node3D = load("res://core/person.gd").new()
	foe.setup(&"pedestrian", _main.region.get("city", {}), Vector2i.ZERO, 0, 1, {"shirt": "red", "pants": "dark"})
	_main.npc_root.add_child(foe)
	foe.set_process(false)
	foe.global_position = Vector3(1.6, 0.1, 29)
	foe.rotation.y = PI
	gunplay.device = &"mouse"
	for id: String in ["base.pistol", "base.rifle", "base.shotgun", "base.sniper"]:
		gunplay.take(id)
	gunplay.add_rounds("light", 48)
	gunplay.add_rounds("rifle", 90)
	_main.hud.visible = true
	for one: Array in [["pistol", 0], ["rifle", 1]]:
		gunplay.draw(one[1])
		gunplay.hold_aim(true)
		await _screen("guns_aim_%s" % one[0])
	gunplay.hold_aim(false)
	await _screen("guns_carried")
	# At night, held at the moment of the shot.
	_main.day_night.set_time(21.0)
	gunplay.hold_aim(true)
	await _wait(60)
	gunplay.pull(true)
	await _wait(2)
	gunplay.pull(false)
	for i in shots._flash_left.size():
		shots._flash_left[i] = 5.0 if shots._flash_left[i] > 0.0 else 0.0
	for i in shots._tracer_left.size():
		shots._tracer_left[i] = 5.0 if shots._tracer_left[i] > 0.0 else 0.0
	await _shot("guns_fired_at_night", player.global_position + Vector3(2.6, 1.7, -2.2), player.global_position + Vector3(0.3, 1.35, -0.6), 60)
	gunplay.hold_aim(false)
	load("res://core/ground_fire.gd").light(_main, Vector3(1.0, 0.3, 30), 30.0, null)
	await _wait(90)
	await _shot("guns_fire", Vector3(3.6, 1.8, 38), Vector3(1.0, 0.9, 30), 55)
	_main.day_night.set_time(16.0)

	# You, down behind a parked car, and up to aim over it.
	var cover: Node = _main.systems["cover"]
	for one in get_tree().get_nodes_in_group("vehicle"):
		if one.vehicle_id == "base.hatchback":
			player.global_position = one.global_position + one.global_basis.x.normalized() * 1.9 + Vector3.UP * 0.2
			player.set_facing(atan2(one.global_basis.x.x, one.global_basis.x.z))
			rig.yaw = player.facing()
	rig.pitch = -0.05
	rig.snap_to_target()
	_main.hud.visible = true
	await _wait(20)
	cover.take()
	await _screen("guns_you_in_cover")
	gunplay.hold_aim(true)
	await _screen("guns_you_over_it")
	gunplay.hold_aim(false)
	cover.leave()
	_main.hud.visible = false

	# Someone who shoots back, behind a parked car.
	var car: Node3D = null
	for one in get_tree().get_nodes_in_group("vehicle"):
		if one.vehicle_id == "base.hatchback":
			car = one
	var out: Vector3 = car.global_basis.x.normalized()
	player.global_position = car.global_position + out * 13.0 + Vector3.UP * 0.2
	foe.global_position = car.global_position - out * 3.0
	_main.camera_rig.snap_to_target()
	_main.terrain.build_near_now(player.global_position)
	var gun: RefCounted = load("res://core/gunman.gd").new(foe, "base.smg", 0.6)
	gun.dice.seed = 4
	gun.runs = false
	gun.foe = player
	gun.felt(1.0)
	for shot_name: String in ["guns_cover_down", "guns_cover_up"]:
		for i in 900:
			GameState.health = 100.0
			gun.fight(1.0 / 60.0)
			await get_tree().physics_frame
			if gun.doing == &"cover" and foe._body.low == (shot_name == "guns_cover_down") and gun._turn < 0.6:
				break
		var side := (foe.global_position - player.global_position).normalized()
		await _shot(shot_name, foe.global_position + side * 2.4 + side.cross(Vector3.UP) * 2.6 + Vector3.UP * 1.9, foe.global_position + Vector3.UP * 0.7, 62)
	gun.put_away()

	# The store, from its door and from its counter.
	var store: Node = _main.systems["gun_store"]
	if not store.shop.is_empty():
		_main.day_night.set_time(12.0)
		_main.update_shops()
		var way: Array = store.shop["way"]
		_main.terrain.build_near_now(way[4])
		player.global_position = way[4]
		store.at = store.goods.find("base.rifle")
		await _wait(40)
		player.visible = false
		var inward: Vector3 = (way[0] - way[4]).normalized()
		await _shot("guns_store", way[4] + inward * 0.9 + Vector3.UP * 1.7, way[0] + Vector3.UP * 1.45, 68)
		await _shot("guns_store_counter", way[3] - inward * 0.4 + Vector3.UP * 1.75, way[0] + Vector3.UP * 1.3, 62)
		player.visible = true
	foe.free()
	# On a phone, armed.
	if not Materials.high_quality:
		get_tree().root.size = Vector2i(844, 390)
		_main.touch.visible = true
		_main.hud.visible = true
		player.global_position = Vector3(2.5, 0.1, 40)
		rig.snap_to_target()
		gunplay.device = &"touch"
		gunplay.draw(1)
		gunplay.weapon().loaded = 11
		gunplay.hold_aim(true)
		await _screen("guns_phone")
		gunplay.hold_aim(false)
		_main.touch.visible = false
		get_tree().root.size = Vector2i(1280, 720)
	gunplay.strip()
	GameState.health = 100.0
	_main.wanted.clear()
	_main.hud.visible = false
	player.visible = was_visible
	_camera.make_current()
	await _wait(5)


func _places() -> void:
	# (The streets are 12 m wide, 52 m apart: crossings at multiples of 52.)
	await _shot("street", Vector3(1.5, 1.9, 30), Vector3(3.0, 2.6, 0), 70)
	await _shot("street_corner", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
	await _shot("street_shops", Vector3(53.5, 1.7, 36), Vector3(61, 3.6, 24), 65)
	await _shot("street_front", Vector3(80, 1.9, 58), Vector3(77, 5.2, 43), 75)
	await _shot("street_from_above", Vector3(0, 30, 0), Vector3(60, 0, 60), 60)
	await _shot("skyline", Vector3(-220, 60, 90), Vector3(80, 20, 80), 50)
	if _main.world_gen:
		var beach := _shore()
		await _shot("beach", beach + Vector3(0, 3.0, 0), beach + Vector3(-40, 0, 60), 65)
	_main.day_night.set_time(18.2)
	await _shot("street_dusk", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
	_main.day_night.set_time(21.0)
	await _shot("street_night", Vector3(1.5, 1.9, 30), Vector3(3.0, 2.6, 0), 70)
	await _shot("street_neon", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)


## The same places under other skies. The city is on the east shore: the sun comes up over
## the open sea.
func _skies() -> void:
	if _main.world_gen:
		_main.day_night.set_time(6.4)
		await _shot("sea_sunrise", Vector3(228, 3.0, 60), Vector3(330, 4.0, 76), 65)
		_main.day_night.set_time(12.0)
		await _shot("sea_noon", Vector3(212, 9.0, 40), Vector3(262, 0.0, 90), 65)
	_main.day_night.set_time(12.0)
	await _shot("street_noon", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
	_main.day_night.set_time(17.9)
	await _shot("street_sunset", Vector3(80, 2.0, 52.5), Vector3(20, 5.5, 52), 70)
	_main.day_night.set_time(21.0)
	await _shot("skyline_night", Vector3(-220, 60, 90), Vector3(80, 20, 80), 50)
	_sky_now("rain", 1.0)
	await _shot("street_night_rain", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
	_main.day_night.set_time(15.0)
	await _shot("street_rain", Vector3(1.5, 1.9, 30), Vector3(3.0, 2.6, 0), 70)
	_sky_now("cloudy", 0.0)
	await _shot("skyline_cloudy", Vector3(-220, 60, 90), Vector3(80, 20, 80), 50)


## The other region's city, stood in this one's place.
func _jakarta() -> void:
	_sky_now("clear", 0.0)
	_main.day_night.set_time(16.0)
	var cfg: Dictionary = Content.regions["jakarta"]["city"].duplicate()
	cfg["standalone"] = false
	var here: Node = _main.get_node("City")
	_main.remove_child(here)
	here.queue_free()
	_main.add_child(load("res://core/city_builder.gd").build(cfg))
	await _shot("street_jakarta", Vector3(1.5, 1.9, 30), Vector3(3.0, 2.6, 0), 70)
	await _shot("street_jakarta_corner", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
	_main.day_night.set_time(12.0)
	await _shot("street_jakarta_noon", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
	_main.day_night.set_time(18.2)
	await _shot("street_jakarta_dusk", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
	_main.day_night.set_time(21.0)
	await _shot("street_jakarta_night", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)


## The weather as it is once it has settled, not half a minute from now.
func _sky_now(state: String, wet: float) -> void:
	var look: Array = _main.weather.LOOK[state]
	_main.weather.forced = state
	_main.weather._cloud = look[0]
	_main.weather._rain = look[1]
	_main.weather._fog = look[2]
	_main.weather.wet = wet


## Out of town: a wood, the first village and a road between towns, with the ground in
## detail there as it is where you are.
func _island() -> void:
	if _main.world_gen == null:
		return
	_main.day_night.set_time(15.0)
	var gen = _main.world_gen
	var wood := Vector3.INF
	for ring in range(2, 40):
		for k in 24:
			var x := cos(k * TAU / 24) * ring * 40.0 - 100.0
			var z := sin(k * TAU / 24) * ring * 40.0
			if wood == Vector3.INF and gen.vegetation(x, z, gen.height(x, z), 0.1) == "tree" and gen.is_forest(x + 40.0, z) and gen.is_forest(x, z + 40.0) and gen.is_forest(x + 40, z + 40):
				wood = Vector3(x, gen.height(x, z), z)
	await _go(wood)
	await _shot("wood", wood + Vector3(0, 2.2, 0), wood + Vector3(40, gen.height(wood.x + 40, wood.z + 40) - wood.y + 3.0, 40), 70)
	await _shot("wood_from_above", wood + Vector3(-30, 45, -30), wood + Vector3(70, 0, 70), 60)
	var village: Dictionary = gen.roads.settlements.filter(func(s: Dictionary) -> bool: return String(s["kind"]) != "town")[0]
	var middle := Vector3(village["center"].x, village["height"], village["center"].y)
	await _go(middle)
	await _shot("village", middle + Vector3(2, 2.4, 0), middle + Vector3(30, 3, 22), 70)
	var road: PackedVector3Array = gen.roads.edges[0]["points"]
	var here := road[road.size() / 2]
	await _go(here)
	await _shot("road", here + Vector3(0, 2.4, 0), road[road.size() / 2 + 3] + Vector3(0, 2.0, 0), 70)


## The same streets with nothing casting a shadow, on both sides: what is left of the
## difference is what stands there, and how it is drawn.
func _plain() -> void:
	if Materials.high_quality:
		return
	var sun: DirectionalLight3D = _main.find_child("Sun", true, false)
	var shadowed := sun.shadow_enabled
	sun.shadow_enabled = false
	_main.day_night.set_time(16.0)
	await _shot("plain_street", Vector3(1.5, 1.9, 30), Vector3(3.0, 2.6, 0), 70)
	await _shot("plain_street_corner", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
	if _main.world_gen:
		var beach := _shore()
		await _shot("plain_beach", beach + Vector3(0, 3.0, 0), beach + Vector3(-40, 0, 60), 65)
	sun.shadow_enabled = shadowed


func _go(to: Vector3) -> void:
	_main.player.global_position = to + Vector3(0, 1, 0)
	_main.player.visible = false
	_main.terrain.build_near_now(to)
	await _wait(10)


## The screen of a phone: its buttons on foot, by something to buy, and at the wheel.
func _buttons() -> void:
	_main.day_night.set_time(16.0)
	_main.hud.visible = true
	_main.touch.visible = true
	var fixed := _camera
	var player: Node3D = _main.player
	player.visible = true
	player.global_position = Vector3(3, 0, 26)
	_main.terrain.build_near_now(player.global_position)
	await _screen_shot("screen_on_foot")
	for item in get_tree().get_nodes_in_group("world_item"):
		if item.item_id == "bayport.hotdog_cart":
			player.global_position = item.global_position + Vector3(-1.4, 0, 0)
	await _screen_shot("screen_by_a_seller")
	for car in get_tree().get_nodes_in_group("vehicle"):
		if car.vehicle_id == "base.hatchback" and player.vehicle == null:
			player.enter_vehicle(car)
	await _screen_shot("screen_at_the_wheel")
	player.exit_vehicle()
	_camera = fixed
	_main.hud.visible = false


## Through the player's own camera.
func _screen_shot(shot_name: String) -> void:
	await _wait(60)
	_camera = _main.camera_rig._camera
	await _shot(shot_name, _camera.global_position, _camera.global_position - _camera.global_basis.z, 70)


## What each step of core/quality.gd takes in the same two places.
func _steps() -> void:
	if Materials.high_quality or _main.get("quality") == null:
		return
	_main.day_night.set_time(16.0)
	for i in _main.quality.STEPS.size():
		_main.quality.hold(i)
		await _shot("step_%s_corner" % _main.quality.STEPS[i]["name"], Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
		await _shot("step_%s_skyline" % _main.quality.STEPS[i]["name"], Vector3(-220, 60, 90), Vector3(80, 20, 80), 50)
	_main.quality.hold(_main.quality.TIERS["low"])


## The first dry sand going west from the city's west side.
func _shore() -> Vector3:
	var gen = _main.world_gen
	var last := Vector3(-60, 0, 80)
	for x in range(-60, -2400, -4):
		var here := Vector3(x, gen.height(x, 80.0), 80.0)
		if here.y < gen.sea_level + 0.3:
			return last
		last = here
	return last


## What is drawn over the game: the minimap with a way on it by day and by night, and the
## phone: a laptop's screen on the tier a laptop gets, a phone's on a phone's.
func _screens() -> void:
	if _only != "" and not "screen".begins_with(_only) and not _only.begins_with("screen"):
		return
	var player: Node3D = _main.player
	var phone: Control = _main.phone
	_main.hud.visible = true
	player.global_position = Vector3(2.5, 0.1, 40)
	player.set_facing(0.0)
	_main.camera_rig.yaw = 0.0
	_main.camera_rig.snap_to_target()
	var route: Node = _main.get("route")  # (none on a base from before there was one)
	var town: Dictionary = _main.world_gen.roads.settlements[0]
	for screen: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390)]:
		var on := "wide" if screen.x > 1000 else "phone"
		if (on == "wide") != Materials.high_quality:
			continue
		get_tree().root.size = screen
		_main.touch.visible = on == "phone"
		for hour: float in [13.0, 21.5]:
			_main.day_night.set_time(hour)
			if route:
				route.mark(Vector3(150, 0.2, -10))
			_main.hud.flash_status()
			_main.hud.show_notice(Content.t("saved"))
			GameState.say(Content.t("taxi_passenger"), Content.t("taxi_destination", ["LIBERTY DINER"]))
			await _screen("screen_%s_%s" % [on, "day" if hour < 18.0 else "night"])
		_main.day_night.set_time(16.0)
		phone.toggle()
		await _screen("screen_%s_home" % on)
		phone._show("map")
		await _screen("screen_%s_map" % on)
		if route:
			route.mark(_main.surface_at(town["center"].x, town["center"].y))
			phone.map.show_way()
		await _screen("screen_%s_map_far" % on)
		phone._show("jobs")
		await _screen("screen_%s_jobs" % on)
		_main.jobs.accept(1)
		await _screen("screen_%s_job" % on)
		phone.toggle()
		if on == "wide":
			await _drive(route)
		_main.jobs.cancel()
	if route and not Materials.high_quality:  # (the land as a browser keeps it: the first, coarser picture)
		var map: Control = _main.minimap
		map.map_texture = ImageTexture.create_from_image(map.Sheet.land_picture(_main.world_gen, map.FIRST_MAP))
		map.redrawn.emit()
		phone.toggle()
		phone._show("map")
		await _screen("screen_phone_map_browser")
		phone.toggle()
		_main.hud.dots = 1.5
		get_tree().root.size = Vector2i(1266, 585)
		await _screen("screen_phone_sharp")
		_main.hud.dots = 0.0


## At the wheel with a job's way ahead, which the lanes give.
func _drive(route: Node) -> void:
	var player: Node3D = _main.player
	for car in get_tree().get_nodes_in_group("vehicle"):
		if car.vehicle_id == "base.hatchback":
			player.global_position = car.global_position + Vector3(1.5, 0, 0)
			player.enter_vehicle(car)
			car.fuel = car.fuel_capacity * 0.2
			break
	if route:
		await _screen("screen_wide_drive")
	player.exit_vehicle()
	player.global_position = Vector3(2.5, 0.1, 40)


## The title, the pause and the pages behind them: a laptop's on the tier a laptop gets, a
## phone's, sideways and upright, on a phone's. (None on a base from before there was a menu.)
func _menus() -> void:
	if not ResourceLoader.exists("res://core/menu.gd") or (_only != "" and not _only.begins_with("menu")):
		return
	var menu: Node = _main.systems["menu"]
	var files: GDScript = load("res://core/save_file.gd")
	var rows: GDScript = load("res://core/menu_row.gd")
	files.folder = "user://saves/look"
	_sky_now("clear", 0.0)
	_main.player.visible = true
	# Two games to carry on with: one with a picture of it, one with only its sky.
	for of in [[3, Vector3(-3.6, 0.2, 46), 21.4, 1840], [1, Vector3(60, 0.2, 61), 17.6, 320]]:
		_main.player.global_position = of[1]
		_main.camera_rig.snap_to_target()
		_main.day_night.set_time(of[2])
		_main.systems["saving"].played = of[3] * 13.0
		GameState.money = of[3]
		var picture: Image = null
		if of[0] == 1:
			_main.camera_rig._camera.make_current()
			await _wait(30)
			RenderingServer.render_loop_enabled = true
			for i in 6:
				await RenderingServer.frame_post_draw
			picture = menu._last_picture()
			RenderingServer.render_loop_enabled = false
		_main.systems["saving"].save_in(of[0], picture)
	var screens := {"wide": Vector2i(1280, 720)} if Materials.high_quality else {"phone": Vector2i(844, 390), "upright": Vector2i(390, 844)}
	for on: String in screens:
		get_tree().root.size = screens[on]
		_main.touch.visible = on != "wide"
		menu._by = "keys" if on == "wide" else "finger"
		rows.by_finger = on != "wide"
		_main.hud.visible = true
		if on == "upright":
			await _screen("menu_upright_buttons")
		menu.pause()
		await _menu_shot("menu_%s_pause" % on)
		for tab: String in ["game", "sound", "controls"]:
			menu._tab = tab
			menu._go_to("settings")
			if tab != "sound" or on == "wide":
				await _menu_shot("menu_%s_%s" % [on, tab])
			menu.back()
		menu._go_to("save")
		await _menu_shot("menu_%s_save" % on)
		menu._ask("ask_over", "menu_save_game", menu.back)
		await _menu_shot("menu_%s_ask" % on)
		menu.open_title()
		await _menu_shot("menu_%s_title" % on)
		menu._play(func() -> void: pass)
		await _wait(120)
	_main.touch.visible = false
	_main.hud.visible = false
	get_tree().root.size = Vector2i(1280, 720)
	_camera.make_current()


func _menu_shot(shot_name: String) -> void:
	await _wait(40)
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, shot_name])
	print("LOOK %s draw_calls=%d primitives=%d" % [shot_name,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	RenderingServer.render_loop_enabled = false


## A picture through the game's own camera, with everything over it.
func _screen(shot_name: String) -> void:
	_main.camera_rig._camera.make_current()
	await _wait(50)
	RenderingServer.render_loop_enabled = true
	for i in 10:  # (the light from the sky takes a few to follow the hour)
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, shot_name])
	print("LOOK %s draw_calls=%d primitives=%d" % [shot_name,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	RenderingServer.render_loop_enabled = false
