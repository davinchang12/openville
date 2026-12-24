extends Node
## Pictures of how the game looks, small and quick enough for a machine with no graphics
## card: a studio with every vehicle and a row of people, and a few fixed places in the
## world. CI renders them on a branch and on main (.github/workflows/look.yml):
##   godot --path . res://tests/look.tscn -- --out=/tmp/look [--quality=low] [--only=studio]
## Nothing is drawn while the world settles, only the pictures themselves. For each it
## prints what drawing it takes, which does not depend on the machine:
##   LOOK <name> draw_calls=<n> primitives=<n>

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
	print("LOOK %s draw_calls=%d primitives=%d" % [shot_name,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, shot_name])
	RenderingServer.render_loop_enabled = false


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	_main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(_main)
	_main.hud.visible = false
	_main.weather.forced = "clear"
	_main.day_night.paused = true
	_main.day_night.set_time(16.0)
	_camera = Camera3D.new()
	_camera.far = 6000.0
	_main.add_child(_camera)
	await _wait(200)
	await _studio()
	await _places()
	await _plain()
	await _island()
	await _buttons()
	await _steps()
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

	# What grows on the island, close by and (behind) as it is from afar.
	var bed := STUDIO + Vector3(0, 0, 30)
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


func _places() -> void:
	# (The streets are 12 m wide, 52 m apart: crossings at multiples of 52.)
	await _shot("street", Vector3(1.5, 1.9, 30), Vector3(3.0, 2.6, 0), 70)
	await _shot("street_corner", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
	await _shot("street_from_above", Vector3(-20, 34, -20), Vector3(60, 0, 60), 60)
	await _shot("skyline", Vector3(-220, 60, 90), Vector3(80, 20, 80), 50)
	if _main.world_gen:
		var beach := _shore()
		await _shot("beach", beach + Vector3(0, 3.0, 0), beach + Vector3(-40, 0, 60), 65)
	_main.day_night.set_time(18.2)
	await _shot("street_dusk", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
	_main.day_night.set_time(21.0)
	await _shot("street_night", Vector3(1.5, 1.9, 30), Vector3(3.0, 2.6, 0), 70)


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


## The browser's step with a short shadow map in place of the soft patches: what that costs.
func _short_shadow() -> void:
	_main.quality.hold(2)
	for shadowed in [false, true]:
		var sun: DirectionalLight3D = _main.find_child("Sun", true, false)
		sun.shadow_enabled = shadowed
		sun.directional_shadow_max_distance = 28.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		RenderingServer.directional_shadow_atlas_set_size(1024, true)
		for shade in get_tree().get_nodes_in_group("ground_shade"):
			shade.visible = not shadowed
		var view := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(view, true)
		for place in [["street", Vector3(1.5, 1.9, 30), Vector3(3.0, 2.6, 0)], ["corner", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40)]]:
			await _shot("browser_%s_%s" % ["shadow" if shadowed else "patches", place[0]], place[1], place[2], 70)
			print("TIME browser_%s_%s %.1f ms" % ["shadow" if shadowed else "patches", place[0], RenderingServer.viewport_get_measured_render_time_cpu(view)])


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
	_camera = Camera3D.new()
	_camera.far = 6000.0
	_main.add_child(_camera)
	_main.day_night.set_time(16.0)
	for i in _main.quality.STEPS.size():
		_main.quality.hold(i)
		await _shot("step_%s_corner" % _main.quality.STEPS[i]["name"], Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
		await _shot("step_%s_skyline" % _main.quality.STEPS[i]["name"], Vector3(-220, 60, 90), Vector3(80, 20, 80), 50)
	await _short_shadow()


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
