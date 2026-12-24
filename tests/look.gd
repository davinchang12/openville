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
	await _studio()
	await _places()
	await _skies()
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
