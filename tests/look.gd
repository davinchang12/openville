extends Node
## Pictures of how the game looks, small and quick enough for a machine with no graphics
## card: a studio with every vehicle and a row of people, and a few fixed places in the
## world. CI renders them on a branch and on main (.github/workflows/look.yml):
##   godot --path . res://tests/look.tscn -- --out=/tmp/look [--quality=low] [--only=studio] [--stage=studio]
## Nothing is drawn while the world settles, only the pictures themselves. For each it
## prints what drawing it takes, which does not depend on the machine:
##   LOOK <name> draw_calls=<n> primitives=<n>
## and how much of that is what you see and how much its shadows (OF_WHICH).

const Humanoid := preload("res://core/humanoid.gd")
const Places := preload("res://core/places.gd")
const Plants := preload("res://core/plants.gd")
const Screen := preload("res://core/screen.gd")
## What there is to draw, one after the other, each of which leaves the world as it found it or
## is cleared up after (`_clear_up`): a function here, or a file look_<name>.gd. Beside each,
## how long it takes on "low" and on "high" (s, about: STAGE_TOOK in the log), by which they are
## shared out to so many machines: --share=2/7. Or those you name: --stage=rails,menus.
const STAGES := {
	"studio": [19, 94], "plain": [41, 1], "island": [20, 94], "chase": [82, 148], "buttons": [22, 95], "faces": [45, 129], "people": [30, 52], "likeness": [47, 109],
	"poses": [4, 12], "strides": [11, 44], "falls": [10, 29], "falls_wild": [18, 26], "going_down": [48, 307], "moves": [158, 212], "vehicles": [35, 33], "cars": [92, 120], "places": [26, 118], "screens": [41, 122], "air": [46, 54],
	"weapons_and_arms": [128, 390], "leads": [91, 278], "games": [98, 190], "races": [22, 44], "races_air": [60, 96], "sea": [50, 170], "wild": [52, 60], "country": [32, 53], "districts": [40, 54],
	"rooms": [107, 188], "shops": [16, 42], "rails": [98, 188], "steps": [58, 1], "skies": [28, 54], "work": [114, 152], "menus": [87, 70], "weather": [120, 148], "street_life": [70, 286], "events": [140, 215], "kerbs": [74, 104], "rain": [109, 104], "sunlight": [110, 200], "skyline": [60, 260],
	"jakarta": [24, 25],  # (the last one: it puts another city there, for good)
}
## Frames that only lead up to a picture are this much smaller, on the high tier.
const WARMING_UP := 0.25
## High over the city: its light, none of its streets.
const STUDIO := Vector3(-60, 420, -60)

var _out := "user://look"
var _only := ""
var _main: Node
var _camera: Camera3D
var _pictures := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


## (On the high tier the screen is drawn meanwhile, with nothing of the world on it. With
## nothing drawn at all, whatever changes on a mesh or a map is kept for the next picture and
## gone through again in every step: that took a second or two each, and most of the time.)
func _wait(steps: int) -> void:
	get_viewport().disable_3d = Materials.high_quality
	RenderingServer.render_loop_enabled = Materials.high_quality
	for i in steps:
		await get_tree().physics_frame
	RenderingServer.render_loop_enabled = false
	get_viewport().disable_3d = false


func _shot(shot_name: String, from: Vector3, at: Vector3, fov := 60.0) -> void:
	if _only != "" and not shot_name.begins_with(_only):
		return
	_camera.fov = fov
	_camera.global_position = from
	_camera.look_at(at)
	_camera.make_current()
	_settle(from)
	if _main.weather and "_town_in" in _main.weather:
		_main.weather._town_in = 0.0  # (the city is asked for from here, not from the last picture)
	if not Materials.high_quality:
		_main.systems["up_close"].pick_vehicle()
	await _wait(4)
	var lamps: Node = _main.weather.get_node_or_null("NightLights") if _main.weather else null
	if lamps:
		lamps.settle()
	var by_day := _main.find_child("SunShade", true, false)
	if by_day:
		by_day.settle()
	await _drawn(shot_name)
	# The same view without the city's own meshes: the difference is what the city costs.
	var city := _main.get_node_or_null("City") as Node3D
	if city and shot_name.begins_with("street"):
		city.visible = false
		await _draws(3)
		_print_cost(shot_name + "_without_city")
		city.visible = true


## The picture there is now, and what it takes. frames: what is new needs a few of them (the
## light from the sky follows the hour, a shader is made).
func _drawn(shot_name: String, frames := 4) -> void:
	var from := Time.get_ticks_msec()
	await _draws(frames)
	_print_cost(shot_name)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, shot_name])
	_pictures += 1
	print("TOOK %s %d ms" % [shot_name, Time.get_ticks_msec() - from])


## What a picture is of was not to be had: that is no picture less without a word (look.yml).
func _not_drawn(shot_name: String, why := "") -> void:
	if _only == "" or shot_name.begins_with(_only):
		print(("NOT_DRAWN %s %s" % [shot_name, why]).strip_edges())


## The last of so many frames is the one that counts. Without a graphics card the high tier
## takes seconds for each, nearly all of them for its pixels: those before are drawn small.
func _draws(frames: int) -> void:
	var view := get_viewport()
	var full := view.scaling_3d_scale
	RenderingServer.render_loop_enabled = true
	if Materials.high_quality:
		view.scaling_3d_scale = full * WARMING_UP
	for i in frames - 1:
		await RenderingServer.frame_post_draw
	view.scaling_3d_scale = full
	await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false


## A city that comes and goes around you, all there round a place.
func _settle(at: Vector3) -> void:
	var city := _main.get_node_or_null("City")
	if city and city.has_method("settle"):
		city.settle(at)
	var roadside: Node = _main.get("roadside")
	if roadside:
		roadside.settle(at)
	var rooms: Node = _main.systems.get("rooms")  # (none on a base from before there were any)
	if rooms:
		rooms.settle(at)
	var parked: Node = _main.systems.get("parked")
	if parked:
		parked.settle(at)
	var railway: Node = _main.systems.get("railway")
	if railway and railway.track and railway.track.has_method("settle"):
		railway.track.settle(at)


func _print_cost(shot_name: String) -> void:
	print("LOOK %s draw_calls=%d primitives=%d" % [shot_name,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	var view := get_viewport().get_viewport_rid()
	var parts := []
	for type in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS]:
		parts.append(RenderingServer.viewport_get_render_info(view, type, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		parts.append(RenderingServer.viewport_get_render_info(view, type, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
	print("OF_WHICH %s seen %d draw calls, %d primitives; for shadows %d, %d; on the screen over it %d, %d" % ([shot_name] + parts))
	_print_whose(shot_name)


## Whose the draws and triangles of a picture are, the greatest share first: a guess (no
## levels of detail, nothing hidden behind a house), but it says where to look.
func _print_whose(shot_name: String) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var planes := camera.get_frustum()
	var whose := {}
	for node: GeometryInstance3D in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		if not node.is_visible_in_tree() or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var box := node.global_transform * node.get_aabb()
		var away := camera.global_position.distance_to(box.get_center())
		if away < node.visibility_range_begin or (node.visibility_range_end > 0.0 and away > node.visibility_range_end):
			continue
		if planes.any(func(plane: Plane) -> bool: return plane.is_point_over(box.get_support(-plane.normal))):
			continue
		var many := 1
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = node.mesh
		elif node is MultiMeshInstance3D and node.multimesh:
			mesh = node.multimesh.mesh
			many = node.multimesh.visible_instance_count if node.multimesh.visible_instance_count >= 0 else node.multimesh.instance_count
		var draws := 1
		var triangles := 0
		var made := mesh as ArrayMesh
		if made:
			draws = made.get_surface_count()
			for k in draws:
				var corners := made.surface_get_array_index_len(k)
				triangles += (corners if corners > 0 else made.surface_get_array_len(k)) / 3 * many
		var key := _whose(node)
		var sum: Vector2i = whose.get(key, Vector2i.ZERO)
		whose[key] = sum + Vector2i(draws if many > 0 else 0, triangles)
	var keys := whose.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return whose[a].x * 1500 + whose[a].y > whose[b].x * 1500 + whose[b].y)
	var out := PackedStringArray()
	for key: String in keys.slice(0, 14):
		out.append("%s %d/%dk" % [key, whose[key].x, whose[key].y / 1000])
	print("WHOSE %s %s" % [shot_name, ", ".join(out)])


## The system a thing belongs to, and which part of it, without the numbers in names.
func _whose(node: Node) -> String:
	var named := RegEx.create_from_string("[0-9@_-]+")
	var way: Array[String] = [named.sub(String(node.name), "", true)]
	var up := node.get_parent()
	while up and up != _main and up != get_tree().root:
		for group in ["npc", "vehicle", "player", "prop"]:
			if up.is_in_group(group):
				return group
		way.append(named.sub(String(up.name), "", true))
		up = up.get_parent()
	way.reverse()
	return ">".join(way.slice(0, 1) + way.slice(-2)) if way.size() > 2 else ">".join(way)


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	Screen.by_the_clock = false
	var from := Time.get_ticks_msec()
	_main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(_main)
	print("READY after %d ms" % (Time.get_ticks_msec() - from))
	_main.hud.visible = false
	_main.systems["wildlife"].closed = true  # (no animals but those a picture is of: look_wild.gd)
	if not Materials.high_quality:
		get_viewport().use_occlusion_culling = false  # (a browser has none: what is counted is what it draws)
	_sky_now("clear", 0.0)
	_main.day_night.paused = true
	_main.day_night.set_time(16.0)
	_camera = Camera3D.new()
	_camera.far = 6000.0
	_main.add_child(_camera)
	await _wait(200)
	var share := [1, 1]
	var named := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--share="):
			share = Array(arg.trim_prefix("--share=").split("/")).map(func(one: String) -> int: return int(one))
		elif arg.begins_with("--stage="):
			named = arg.trim_prefix("--stage=").split(",")
	var stages := _share(share[0], share[1])
	if not named.is_empty():
		stages = STAGES.keys().filter(func(one: String) -> bool: return named.has(one))
	for stage in stages:
		print("STAGE %s" % stage)
		from = Time.get_ticks_msec()
		_clear_up()
		await _wait(20)
		if ResourceLoader.exists("res://tests/look_%s.gd" % stage):
			await load("res://tests/look_%s.gd" % stage).new().run(self)
		else:
			await call("_" + stage)
		print("STAGE_TOOK %s %.0f s" % [stage, (Time.get_ticks_msec() - from) / 1000.0])
	# (The workflow looks for this line: without it, pictures are missing.)
	print("DONE %d pictures of %s" % [_pictures, ", ".join(stages)])
	get_tree().quit()


## Which of STAGES are the k-th machine's of so many: the longest first, each to whoever has
## the least to do. Between them the machines have them all.
func _share(k: int, of: int) -> Array:
	var tier := 1 if Materials.high_quality else 0
	var order := STAGES.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return STAGES[a][tier] > STAGES[b][tier] or (STAGES[a][tier] == STAGES[b][tier] and a < b))
	var theirs: Array[Array] = []
	var busy: Array[int] = []
	for i in of:
		theirs.append([])
		busy.append(0)
	for stage: String in order:
		var least := busy.find(busy.min())
		theirs[least].append(stage)
		busy[least] += STAGES[stage][tier]
	return STAGES.keys().filter(func(one: String) -> bool: return theirs[k - 1].has(one))


## As the world is before the first of them, whatever the one before has left.
func _clear_up() -> void:
	get_tree().root.size = Vector2i(1280, 720)
	_main.hud.visible = false
	_main.touch.visible = false
	_main.player.visible = true
	_sky_now("clear", 0.0)
	_main.day_night.paused = true
	_main.day_night.set_time(16.0)
	_main.camera_rig.yaw = 0.0
	_main.camera_rig.pitch = -0.35
	_camera.make_current()


func _weapons_and_arms() -> void:
	await _weapons()
	await _arms()


## The airfield, its planes in the air and on the ground, and someone under a parachute.
func _air() -> void:
	var field: Node3D = _main.systems["airfield"]
	var yard: Node3D = field.yard
	var on := func(x: float, y: float, z: float) -> Vector3: return yard.to_global(Vector3(x, y, z))
	_main.terrain.build_near_now(on.call(0, 0, 0))
	await _wait(60)
	_main.day_night.set_time(9.5)
	await _shot("air_field", on.call(-300, 95, -190), on.call(20, 0, 0), 55.0)
	await _shot("air_club", on.call(-71, 1.8, 31), on.call(-63, 1.9, 44), 65.0)
	await _shot("air_hangars", on.call(80, 2.6, 6), on.call(98, 3.6, 42), 68.0)
	await _shot("air_bridge", on.call(60, 16, -190), on.call(180, 16, -262), 62.0)
	await _shot("air_jetty", on.call(-88, 4.5, -80), on.call(-112, 0.5, -88), 58.0)
	_main.day_night.set_time(21.5)
	await _wait(20)
	await _shot("air_night", on.call(-250, 14, -40), on.call(-60, 0, -20), 60.0)
	_main.day_night.set_time(10.5)
	await _wait(20)
	var stand := 0
	for id: String in ["base.wagtail", "base.dabchick", "base.nightjar"]:
		var craft: Node3D = _main.spawn_vehicle(id, on.call(-120 + stand * 26, 0.2, -40), yard.rotation.y - PI * 0.5, "taken:look%d" % stand)
		await _wait(30)
		var at: Vector3 = craft.global_position
		await _shot("air_" + id.trim_prefix("base."), at + yard.global_basis * Vector3(8.5, 3.4, 7.5), at + Vector3.UP * 1.3, 52.0)
		craft.pilot = self
		craft.global_position = on.call(-140, 60, -230)
		craft._launch(45.0, 0.8)
		await _wait(50)
		at = craft.global_position + craft.velocity * 0.12
		await _shot("air_%s_up" % id.trim_prefix("base."), at + yard.global_basis * Vector3(-13.0, 3.5, 9.0), at + Vector3.UP * 0.6, 55.0)
		craft.queue_free()
		stand += 1
	var player: CharacterBody3D = _main.player
	var chute: Node = _main.systems["parachute"]
	var was := player.global_position
	player.global_position = on.call(-190, 240, -60)
	player.velocity = Vector3(0, -30, -8)
	chute.packed = true
	await _wait(40)
	player.set_physics_process(false)  # (it hangs still for its picture)
	var way: Basis = Basis(Vector3.UP, player.facing())
	await _shot("air_fall", player.global_position + way * Vector3(2.0, 1.9, -2.6), player.global_position + Vector3(0, 0.7, 0), 50.0)
	player.set_physics_process(true)
	chute.open()
	await _wait(200)
	player.set_physics_process(false)
	way = Basis(Vector3.UP, player.facing())
	_camera.near = 0.5  # (as the game's own has it up here)
	await _shot("air_canopy", player.global_position + way * Vector3(3.5, -1.5, -5.5), player.global_position + Vector3(0, 3.6, 0), 68.0)
	await _shot("air_canopy_behind", player.global_position + way * Vector3(1.0, 4.2, 12.0), player.global_position + Vector3(0, 2.2, 0), 62.0)
	_camera.near = 0.05
	player.set_physics_process(true)
	player.get_up()
	player.velocity = Vector3.ZERO
	player.global_position = was
	_main.day_night.set_time(16.0)
	await _wait(20)


## (At the controls of what `_air` photographs.)
func hands(_craft: Node3D) -> Vector3:
	return Vector3(0.45, 0.0, 0.0)


func _studio() -> void:
	var floor_mesh := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(80, 0.2, 80)
	floor_mesh.mesh = slab
	floor_mesh.material_override = Content.material("sidewalk", "concrete")
	_main.add_child(floor_mesh)
	floor_mesh.global_position = STUDIO - Vector3(0, 0.1, 0)
	# (The rest of them are in `_vehicles`.)
	var ids: Array = ["base.boat", "base.coupe", "base.hatchback", "base.pickup", "base.police_car", "base.scooter", "bayport.taxi", "jakarta.angkot"]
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
	var kinds: Array = Plants.trees().keys().filter(func(id: String) -> bool: return Plants.trees()[id].has("outline"))
	for i in kinds.size():
		for row in 2:
			var plant := MeshInstance3D.new()
			plant.mesh = Plants.mesh(kinds[i], row == 0)
			_main.add_child(plant)
			plant.global_position = bed + Vector3((i % 6 - 2.5) * 8.5, 0, (i / 6 * 2 + row) * -10.0)
	var low: Array = Plants.covers()
	for i in low.size():
		var plant := MeshInstance3D.new()
		plant.mesh = Plants.mesh(low[i]["id"], true)
		_main.add_child(plant)
		plant.global_position = bed + Vector3((i - (low.size() - 1) * 0.5) * 1.6, 0, 14)
	await _shot("studio_plants", bed + Vector3(2, 5.2, 24), bed + Vector3(0, 4.2, 0), 70)
	await _shot("studio_plants_low", bed + Vector3(0, 1.6, 19.5), bed + Vector3(0, 0.5, 14), 60)
	await _shot("studio_plants_above", bed + Vector3(-8, 11, 9), bed + Vector3(-1, 3.5, 0), 60)
	floor_mesh.visible = false  # (from over the city it is in the sky)


## Every class of vehicle by day, from close by and in rows; two with their lamps at night,
## one that has been in a crash, and a motorbike in a bend. High over the city, on a slab.
func _vehicles() -> void:
	var here := STUDIO + Vector3(0, 0, 220)
	var slab := MeshInstance3D.new()
	slab.mesh = BoxMesh.new()
	slab.mesh.size = Vector3(120, 0.2, 90)
	slab.material_override = Content.material("asphalt", "asphalt")
	_main.add_child(slab)
	slab.global_position = here - Vector3(0, 0.1, 0)
	var cars := ["base.hatchback", "base.sedan", "base.suv", "base.pickup", "base.coupe", "base.muscle", "base.supercar"]
	var large := ["bayport.taxi", "base.police_car", "jakarta.angkot", "base.van", "base.truck", "base.bus"]
	var two := ["base.bicycle", "base.scooter", "base.motorbike"]
	var rows := [_row(cars, here, 3.7), _row(large, here + Vector3(0, 0, 24), 5.4), _row(two, here + Vector3(-40, 0, 0), 1.9)]
	await _shot("vehicles_cars", here + Vector3(-1, 3.0, -11.5), here + Vector3(0, 0.3, 0), 74)
	await _shot("vehicles_cars_back", here + Vector3(1, 3.0, 11.5), here + Vector3(0, 0.3, 0), 74)
	await _shot("vehicles_large", here + Vector3(-1, 4.4, 10), here + Vector3(0, 0.8, 24), 74)
	await _shot("vehicles_afar", here + Vector3(-1, 4.4, -18), here + Vector3(0, 0.8, 12), 40)
	await _shot("vehicles_two_wheels", here + Vector3(-41.5, 1.5, -4.2), here + Vector3(-40, 0.6, 0), 48)
	for i in cars.size():
		if i > 0 and rows[0][i]:
			var at: Vector3 = rows[0][i].global_position
			await _shot("vehicle_%s" % cars[i].get_slice(".", 1), at + Vector3(-3.4, 1.7, -4.6), at + Vector3(0, 0.55, 0), 42)
	for row in rows:
		for model in row:
			if model:
				model.free()

	# Real ones, that do not drive: with lamps, wear and somebody at the wheel.
	var sedan := _standing("base.sedan", here)
	var bike := _standing("base.motorbike", here + Vector3(3.4, 0, 1.0))
	if sedan and bike:
		_seat(bike)
		bike._model.rotation.z = 0.0
		sedan.lights.beam = true
		bike.lights.beam = true
		_main.day_night.set_time(21.5)
		await _wait(30)
		await _shot("vehicles_night", here + Vector3(-3.4, 1.8, -6.4), here + Vector3(1.4, 0.7, 0), 50)
		sedan.lights.braking = true
		await _shot("vehicles_night_back", here + Vector3(-2.6, 1.9, 7.4), here + Vector3(1.4, 0.7, 0), 50)
		_main.day_night.set_time(16.0)
		await _wait(30)
		bike._model.rotation.z = 0.62
		_seat(bike)
		await _shot("vehicle_leaning", bike.global_position + Vector3(-1.6, 1.0, -3.6), bike.global_position + Vector3(0, 0.75, 0), 45)
		bike.free()
		# Into a wall at 15 m/s, and hit in the door by the next one.
		var nose: Vector3 = sedan.global_position + Vector3(-0.35, 0.6, -2.3).rotated(Vector3.UP, sedan.rotation.y)
		sedan.wear.blow(nose, sedan.global_basis.z, 15.0)
		sedan.wear.blow(sedan.global_position + sedan.global_basis.x * -0.9 + Vector3(0, 0.6, 0), sedan.global_basis.x, 10.0)
		sedan.burst_tyre(0)
		await _wait(40)
		await _shot("vehicle_wrecked", here + Vector3(-3.6, 1.7, -4.8), here + Vector3(0, 0.5, 0), 45)
	if sedan:
		sedan.free()
	slab.free()


func _row(ids: Array, middle: Vector3, apart: float) -> Array:
	var out := []
	for i in ids.size():
		if not Content.vehicles.has(ids[i]):
			out.append(null)  # (not on main yet)
			continue
		var def: Dictionary = Content.vehicles[ids[i]]
		var paints: Array = def.get("paints", [""])
		var model := Content.build_model(def.get("model", {}), String(paints[i % paints.size()]))
		_main.add_child(model)
		model.global_position = middle + Vector3((i - (ids.size() - 1) * 0.5) * apart, 0, 0)
		model.rotation.y = deg_to_rad(-22)
		if model.has_method("sit") and i % 2 == 1:
			model.sit(0, {"shirt": ["red", "white", "teal_dark"][i % 3], "pants": "denim", "skin": "skin_tan"}, 1.0)
		out.append(model)
	return out


func _standing(id: String, at: Vector3) -> Node3D:
	if not Content.vehicles.has(id):
		return null
	var car: Node3D = _main.spawn_vehicle(id, at, deg_to_rad(-20), "")
	car.set_physics_process(false)
	return car


## Somebody in the saddle, leaning as it leans.
func _seat(bike: Node3D) -> void:
	var rider := bike.get_node_or_null("Rider") as Node3D
	if rider == null:
		rider = Humanoid.new()
		rider.name = "Rider"
		rider.configure("brick", "dark", "skin_medium")
		bike.add_child(rider)
		rider.set_pose("ride")
	rider.global_transform = bike.saddle()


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


## A hand on a boat's helm, for its picture.
class Helm:
	var asked := Vector3.ZERO

	func hands(_boat: Node3D) -> Vector3:
		return asked

	func abandon() -> void:
		pass


## Every kind of boat under way and where it lies, the submarine up and down, and what there
## is on the sea floor.
func _sea() -> void:
	if not ResourceLoader.exists("res://core/harbour.gd") or not _main.city.has_method("settle"):
		return
	_main.day_night.set_time(15.0)
	await _under_way()
	await _in_harbour()
	await _on_a_jet_ski()
	await _in_the_submarine()
	await _on_the_floor()
	_main.player.get_up()
	await _go(Vector3(2.5, 0, 22))
	_main.day_night.set_time(16.0)


func _under_way() -> void:
	var off := {"base.skiff": [Vector3(-5, 2.2, -5), 5.0, 0.2], "base.speedboat": [Vector3(-7.5, 2.4, -7), 7.0, 0.35], "base.trawler": [Vector3(-13, 4.5, -13), 6.0, 0.0],
			"base.yacht": [Vector3(-15, 4.0, -13), 7.0, 0.0], "base.jet_ski": [Vector3(-4.2, 1.7, -4.0), 6.0, 0.6]}
	var at := Vector3(380, -1, 20)
	await _go(at)
	for id: String in off:
		var boat: Node3D = _main.systems["sea_traffic"].send(id, at, 0.4)
		boat.pilot.body.free()
		boat.pilot = Helm.new()
		boat.pilot.asked = Vector3(1, 0, 0)
		var rider := Humanoid.new()
		rider.configure("red", "wall_sand", "skin_tan")
		rider.pose = boat.sitting()
		boat.add_child(rider)
		for step in int(float(off[id][1]) * 60.0):
			_camera.global_position = boat.global_position + Vector3(0, 8, 14)
			await _wait(1)
			rider.global_transform = boat.saddle()
			if step == int(float(off[id][1]) * 60.0) - 50:
				boat.pilot.asked = Vector3(1, off[id][2], 0)
		boat.process_mode = Node.PROCESS_MODE_DISABLED
		var eye: Vector3 = boat.global_transform * (off[id][0] as Vector3)
		await _shot("sea_" + id.get_slice(".", 1), eye, boat.global_position + Vector3(0, 0.9 if id != "base.yacht" else 2.6, 0), 55)
		if id == "base.speedboat":
			await _shot("sea_wake", boat.global_transform * Vector3(6, 9, 24), boat.global_position, 60)
		boat.free()
		for child in _main.systems["sea_traffic"].get_children():
			child.free()


func _in_harbour() -> void:
	var boats := {}
	for one: Node3D in _main.dynamic_root.get_children():
		if String(one.get("key")).begins_with("mooring:"):
			boats[one.key] = one
	for view: Array in [["harbour_marina", "mooring:1", Vector3(-9, 5.5, 15), 65], ["harbour_quay", "mooring:6", Vector3(15, 6, -14), 65], ["harbour_lab", "mooring:lab", Vector3(13, 5.5, -13), 65], ["harbour_float", "mooring:8", Vector3(-8, 4.2, 9), 60]]:
		var boat: Node3D = boats[view[1]]
		await _go(boat.global_position)
		await _wait(60)
		await _shot(view[0], boat.global_transform * (view[2] as Vector3), boat.global_position + Vector3(0, 1.0, 0), view[3])
	var dock: Vector3 = _main.gas_stations.docks[0]
	await _go(dock)
	await _shot("harbour_fuel", dock + Vector3(8, 3.2, 7), dock + Vector3(-1, 1.4, 0), 60)
	var shop: Node3D = _main.systems["salvage"].counter
	await _go(shop.global_position)
	_main.player.global_position.x -= 14.0
	await _wait(40)
	await _shot("harbour_dive_shop", shop.to_global(Vector3(-4.6, 1.3, 6.5)), shop.to_global(Vector3(0, 0.6, -1)), 62)


## You on one, in a bend, as you see it.
func _on_a_jet_ski() -> void:
	var player: Node3D = _main.player
	var at := Vector3(340, -1, 40)
	await _go(at)
	var ski: Node3D = _main.spawn_vehicle("base.jet_ski", at, -0.6, "look:ski")
	player.visible = true
	player.enter_vehicle(ski)
	_main.camera_rig.snap_to_target()
	Input.action_press("move_forward")
	await _wait(240)
	Input.action_press("move_left")
	await _wait(55)
	await _screen("jet_ski_riding")
	var fixed: Vector3 = ski.global_transform * Vector3(-3.4, 1.1, -3.4)
	ski.process_mode = Node.PROCESS_MODE_DISABLED
	await _shot("jet_ski_leaning", fixed, ski.global_position + Vector3(0, 0.8, 0), 50)
	ski.process_mode = Node.PROCESS_MODE_INHERIT
	Input.action_release("move_left")
	Input.action_release("move_forward")
	player.exit_vehicle()
	ski.free()


func _in_the_submarine() -> void:
	var player: Node3D = _main.player
	var at := Vector3(330, -1, 118)
	await _go(at)
	var sub: Node3D = _main.spawn_vehicle("base.submarine", at, -1.2, "look:sub")
	player.enter_vehicle(sub)
	await _wait(60)
	await _shot("submarine_up", sub.global_transform * Vector3(-5.5, 2.4, -5), sub.global_position + Vector3(0, 0.5, 0), 55)
	Input.action_press("sink")
	for i in 1500:
		await _wait(1)
		if sub.under > 13.0:
			break
	Input.action_release("sink")
	Input.action_press("move_forward")
	await _wait(150)
	Input.action_release("move_forward")
	_main.camera_rig.snap_to_target()
	await _wait(30)
	await _screen("submarine_below")
	await _shot("submarine_lights", sub.global_transform * Vector3(-5.0, 1.6, -5.6), sub.global_transform * Vector3(0, 0, -1.6), 62)
	var before: int = _main.camera_rig.view if _main.camera_rig.get("view") != null else -1
	print("SUBMARINE under %.1f m, view %d" % [sub.under, before])
	player.exit_vehicle()
	sub.free()
	player.get_up()


## What grows, by kind of floor, the edge of the shelf, and each thing that went down.
func _on_the_floor() -> void:
	var player: CharacterBody3D = _main.player
	var life: Node3D = _main.systems["sea_life"]
	var gen: RefCounted = _main.world_gen
	_main.day_night.set_time(13.0)
	var seen := {}
	for z in range(-300, 300, 12):
		for x in range(246, 330, 12):
			var kind: int = life.kind_at(x, z)
			var deep: float = gen.sea_level - gen.height(x, z)
			if deep > 4.0 and kind in [life.REEF, life.KELP, life.MEADOW] and not seen.has(kind) and life.kind_at(x + 12, z) == kind and life.kind_at(x, z + 12) == kind:
				seen[kind] = Vector3(x, gen.height(x, z), z)
	var names := {life.REEF: "floor_reef", life.KELP: "floor_kelp", life.MEADOW: "floor_meadow"}
	for kind: int in seen:
		await _down_to(player, seen[kind])
		await _shot(names[kind], seen[kind] + Vector3(-5, 2.6, 6), seen[kind] + Vector3(3, 1.0, -3), 72)
	if seen.has(life.REEF):
		await _down_to(player, seen[life.REEF])
		player.visible = true
		await _screen("floor_as_you_see_it")
	var edge := Vector3(306, -14, 140)
	await _down_to(player, edge)
	await _shot("floor_drop", Vector3(302, -11, 150), Vector3(326, -24, 132), 75)
	var sites: Node3D = _main.systems["sea_sites"]
	var eyes := [Vector3(-12, 7, -14), Vector3(-9, 4.0, 10), Vector3(-9, 4.5, -9), Vector3(-4, 2.6, -5)]
	for i in 4:
		sites.build(i)
		var spot: Vector3 = sites.spot(i)
		await _down_to(player, spot + Vector3(6, 2, 6))
		await _shot("floor_" + String(sites._places[i]["site"]).get_slice(".", 1), spot + eyes[i], spot + Vector3(0, 1.6, 0), 70)


func _down_to(player: CharacterBody3D, at: Vector3) -> void:
	_main.terrain.build_near_now(at)
	player.visible = false
	player.global_position = at + Vector3(0, 1.2, 0)
	_main.systems["diving"].start(player)
	_main.camera_rig.snap_to_target()
	for i in 420:
		await _wait(1)
		player.global_position = at + Vector3(0, 1.2, 0)
		_main.systems["diving"]._left = player.global_position
		_main.systems["diving"].breath = 12.0
		GameState.health = 100.0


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


## Weapons from a seat: out of a car's window, on two wheels, in a helicopter's door, by
## whoever rides with you and by those who come after you; what is fitted to them, how they
## are loaded, the bench, and a fight at night.
func _arms() -> void:
	if not ResourceLoader.exists("res://core/drive_by.gd"):
		return  # (a base from before anyone fired from a seat)
	var InHand: GDScript = load("res://core/weapon_in_hand.gd")
	var here := Vector3(2.5, 0.1, 40)
	var player: Node3D = _main.player
	var gunplay: Node = _main.systems["gunplay"]
	var rig: Node3D = _main.camera_rig
	_main.day_night.set_time(16.0)
	# Each with all that fits it, and the same without.
	var place := STUDIO + Vector3(-120, 0, 0)
	var shown: Array[Node3D] = []
	var fits := {"base.pistol": ["base.suppressor", "base.dot_sight", "base.lamp", "base.long_magazine"], "base.smg": ["base.suppressor", "base.dot_sight", "base.grip", "base.long_magazine"],
			"base.rifle": ["base.suppressor", "base.scope", "base.grip", "base.long_magazine"], "base.launcher": ["base.dot_sight"]}
	var row := 0
	for id: String in fits:
		for column in 2:
			var on: Array[String] = []
			if column == 1:
				on.assign(fits[id])
			var model: Node3D = InHand.model_of(id, on)
			_main.add_child(model)
			model.global_position = place + Vector3(0.55 - column * 1.0, 1.9 - row * 0.32, 0)
			model.rotation.y = -PI * 0.5
			shown.append(model)
		row += 1
	await _shot("arms_fitted", place + Vector3(0, 1.45, -1.9), place + Vector3(0, 1.4, 0), 45)
	for model in shown:
		model.free()
	# Loaded: a pistol, a rifle, a shotgun, a third and two thirds of the way.
	var bodies: Array[Node3D] = []
	for i in 6:
		var body := Humanoid.new()
		body.configure(["red", "blue", "mustard"][i % 3], "denim", "skin_tan")
		_main.add_child(body)
		body.global_position = place + Vector3((i % 6 - 2.5) * 1.15, 0, 0)
		body.rotation.y = PI * 0.12
		bodies.append(body)
		var hand: RefCounted = InHand.new(body)
		hand.hold(["base.pistol", "base.rifle", "base.shotgun"][i % 3])
		hand.reload(true)
		body.settle()
		for step in (30 if i < 3 else 52):
			body.animate(0.0, 1.0 / 60.0)
			hand.follow(1.0 / 60.0)
	await _shot("arms_loading", place + Vector3(0, 1.35, -4.2), place + Vector3(0, 1.1, 0), 60)
	for body in bodies:
		body.free()

	# At the wheel, seen from the pavement and as you see it.
	player.visible = true
	_main.terrain.build_near_now(here)
	gunplay.device = &"mouse"
	gunplay.strip()
	gunplay.take("base.pistol")
	gunplay.take("base.smg", -1, ["base.suppressor", "base.dot_sight"])
	gunplay.add_rounds("light", 90)
	gunplay.draw(0)
	var foe: Node3D = load("res://core/person.gd").new()
	foe.setup(&"pedestrian", _main.region.get("city", {}), Vector2i.ZERO, 0, 1, {"shirt": "red", "pants": "dark"})
	_main.npc_root.add_child(foe)
	foe.set_process(false)
	foe.global_position = here + Vector3(-7, 0, -5)
	foe.rotation.y = -2.2
	var car: Node3D = _main.spawn_vehicle("base.hatchback", here + Vector3(0, 0.2, 0), 0.0, "look:arms")
	player.enter_vehicle(car)
	await _aim_from_seat(foe.global_position + Vector3.UP * 1.2)
	await _shot("arms_window", here + Vector3(-3.4, 1.0, -3.2), here + Vector3(-0.4, 1.0, 0.0), 52)
	_main.hud.visible = true
	await _screen("arms_window_yours")
	_main.hud.visible = false

	# Someone beside you, and a car full of them behind.
	var friend: Node3D = load("res://core/cast_member.gd").new()
	friend.cast_as("bayport.teo", Content.people["bayport.teo"])
	friend.weapon = "base.pistol"
	_main.npc_root.add_child(friend)
	friend.place(Transform3D(Basis.IDENTITY, here + Vector3(2, 0, 0)))
	friend.follow(player)
	friend.ride(car)
	gunplay.hold_aim(false)
	foe.global_position = here + Vector3(9, 0, 1)
	foe.state = "fight"
	foe.health = 1000.0
	foe.add_to_group("fair_game")
	await _wait(150)
	await _shot("arms_friend", here + Vector3(4.2, 1.3, -2.6), here + Vector3(0.6, 1.0, 0.0), 55)
	friend.free()
	foe.remove_from_group("fair_game")
	foe.state = "walk"
	var theirs: Node3D = load("res://core/traffic_car.gd").new()
	var lane: int = _main.traffic.lanes.nearest_lane(here)
	theirs.setup(_main.traffic, "base.pickup", Content.vehicles["base.pickup"], lane, _main.traffic.lanes.next_point(lane, here), here, 0.0)
	_main.traffic.add_child(theirs)
	theirs.set_physics_process(false)
	theirs.global_position = here + Vector3(-3.6, 0, 9)
	theirs.rotation = Vector3.ZERO
	theirs.crew.seat(1, {"role": &"gang", "look": {"shirt": "teal_dark", "pants": "navy", "skin": "skin_dark"}, "gun": "base.pistol", "skill": 0.0})
	theirs.crew.show(true)
	for i in 90:
		GameState.health = 100.0
		theirs.crew.step(1.0 / 60.0, player)
		await get_tree().physics_frame
	await _shot("arms_hunters", here + Vector3(-0.6, 1.5, 4.0), here + Vector3(-3.0, 1.1, 9.0), 55)
	_main.traffic.retire(theirs)
	player.exit_vehicle()
	car.free()

	var bike: Node3D = _main.spawn_vehicle("base.motorbike", here + Vector3(0, 0.2, 0), 0.0, "look:arms")
	player.enter_vehicle(bike)
	foe.global_position = here + Vector3(7, 0, -5)
	await _aim_from_seat(foe.global_position + Vector3.UP * 1.2)
	await _shot("arms_bike", here + Vector3(2.9, 1.2, -3.0), here + Vector3(0.0, 0.95, 0.0), 52)
	player.exit_vehicle()
	bike.free()
	var craft: Node3D = _main.spawn_vehicle("base.helicopter", here + Vector3(0, 16, 0), 0.0, "look:arms")
	player.enter_vehicle(craft)
	gunplay.draw(1)
	foe.global_position = here + Vector3(16, 0, -2)
	await _aim_from_seat(foe.global_position + Vector3.UP * 1.2)
	var up := craft.global_position
	await _shot("arms_door", up + Vector3(5.0, 1.6, -3.4), up + Vector3(0.4, 0.7, 0.0), 52)
	player.exit_vehicle()
	craft.free()

	# At night against two of them, held at the moment of the shot.
	_main.day_night.set_time(22.0)
	player.global_position = here
	player.velocity = Vector3.ZERO
	player.set_facing(0.0)
	foe.global_position = here + Vector3(-2.4, 0, -11)
	var other: Node3D = load("res://core/person.gd").new()
	other.setup(&"pedestrian", _main.region.get("city", {}), Vector2i.ZERO, 0, 2, {"shirt": "teal_dark", "pants": "navy"})
	_main.npc_root.add_child(other)
	other.set_process(false)
	other.global_position = here + Vector3(1.6, 0, -13)
	var guns: Array[RefCounted] = []
	for one: Node3D in [foe, other]:
		var gun: RefCounted = load("res://core/gunman.gd").new(one, "base.smg", 0.2)
		gun.dice.seed = 6
		gun.runs = false
		gun.foe = player
		guns.append(gun)
	gunplay.draw(0)
	gunplay.hold_aim(true)
	for i in 100:
		GameState.health = 100.0
		var way: Vector3 = (foe.global_position + Vector3.UP * 1.2 - rig._camera.global_position).normalized()
		rig.yaw = atan2(-way.x, -way.z)
		rig.pitch = asin(way.y)
		if i > 20:
			for gun in guns:
				gun.fight(1.0 / 60.0)
		await get_tree().physics_frame
	gunplay.pull(true)
	await _wait(2)
	gunplay.pull(false)
	_hold_the_flash()
	_main.hud.visible = true
	var eye: Transform3D = rig._camera.global_transform
	await _shot("arms_night", eye.origin, eye.origin - eye.basis.z, rig._camera.fov)
	_main.hud.visible = false
	_hold_the_flash()
	await _shot("arms_night_aside", here + Vector3(6.0, 1.8, -3.0), here + Vector3(-0.5, 1.0, -7.0), 62)
	gunplay.hold_aim(false)
	for one: Node3D in [foe, other]:
		one.free()

	# The bench at the end of the counter.
	var store: Node = _main.systems["gun_store"]
	if not store.shop.is_empty():
		_main.day_night.set_time(12.0)
		_main.update_shops()
		gunplay.strip()
		gunplay.take("base.rifle", -1, ["base.scope"])
		gunplay.draw(0)
		var bench: Node3D = store.bench
		_main.terrain.build_near_now(bench.global_position)
		player.global_position = bench.global_transform * Vector3(0.0, -0.9, -0.7)
		await _wait(40)
		bench.at = bench.options("base.rifle").find("base.suppressor")
		await _wait(20)
		player.visible = false
		await _shot("arms_bench", bench.global_transform * Vector3(-0.15, 0.7, -0.95), bench.global_transform * Vector3(-0.1, 0.05, 0.0), 58)
		await _shot("arms_bench_behind", bench.global_transform * Vector3(0.35, 0.75, 1.0), bench.global_transform * Vector3(-0.2, 0.05, 0.0), 62)
		player.visible = true
	gunplay.strip()


## At the wheel, your weapon up and on `at`.
func _aim_from_seat(at: Vector3) -> void:
	var rig: Node3D = _main.camera_rig
	_main.systems["gunplay"].hold_aim(true)
	for i in 60:
		var way: Vector3 = (at - rig._camera.global_position).normalized()
		rig.yaw = atan2(-way.x, -way.z)
		rig.pitch = asin(way.y)
		await get_tree().physics_frame


func _hold_the_flash() -> void:
	var shots: Node3D = _main.systems["shots"]
	for i in shots._flash_left.size():
		shots._flash_left[i] = 5.0 if shots._flash_left[i] > 0.0 else 0.0
	for i in shots._tracer_left.size():
		shots._tracer_left[i] = 5.0 if shots._tracer_left[i] > 0.0 else 0.0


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
	# (Or the police come for the shot, and take the guns before they are all drawn.)
	_main.wanted.clear()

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


## What there is to win and to find: a race on its grid and under way, the range, each of
## the pastimes, something of each kind that lies about, a ramp, and the list of it all.
func _games() -> void:
	if not _main.systems.has("completion") or (_only != "" and not _only.begins_with("game")):
		return
	var player: CharacterBody3D = _main.player
	var races: Node = _main.systems["races"]
	var pastimes: Node = _main.systems["pastimes"]
	var card: Control = _main.systems["missions"].card
	var high := Materials.high_quality
	player.visible = true
	GameState.money = 5000
	_main.hud.visible = true
	# (Drawn from here on by whatever camera the game itself has. A software renderer takes
	# its time over the high tier: there, one of each kind, and none of what looks the same.)
	var spared: Array[String] = ["game_range_aim", "game_darts", "game_arms", "game_golf", "game_find_part", "game_find_bottle", "game_jump"]
	var drawn := func(shot_name: String) -> bool: return not (high and shot_name in spared)
	var range_: Node3D = _main.systems["shooting_range"]
	if range_._yard:
		_main.day_night.set_time(15.0)
		var stand: Transform3D = range_.stand_of("bayport.range_shotgun")
		await _go(stand.origin)
		player.visible = true
		_main.hud.visible = false
		_camera.make_current()
		await _shot("game_range", stand * Vector3(5.4, 1.9, 6.2), stand * Vector3(-1.5, 1.0, -9.0), 68)
		_main.hud.visible = true
		_main.camera_rig._camera.make_current()
		if drawn.call("game_range_aim") and range_.begin("bayport.range_rifle"):
			await _wait(190)
			player.gunplay.hold_aim(true)
			await _as_it_is("game_range_aim", 330)
			player.gunplay.hold_aim(false)
			range_._stop()
	for one: Array in [["game_darts", 19.5, "bayport.marina_darts", 110], ["game_hoops", 17.0, "bayport.heron_hoops", 105], ["game_arms", 16.0, "bayport.boardwalk_arms", 110], ["game_fishing", 7.5, "bayport.pier_fishing", 110], ["game_golf", 9.0, "bayport.links_golf", 60]]:
		var table: Node3D = pastimes.table(one[2])
		if table == null or high and one[0] in ["game_darts", "game_arms"]:
			continue
		_main.day_night.set_time(one[1])
		await _go(table.global_position)
		player.visible = true
		await _wait(40)
		if not pastimes.begin(one[2], 20):
			continue
		if one[2] == "bayport.links_golf":
			await _wait(100)
			pastimes.game.film(Vector3(-50, 20, -34), Vector3(6, 0, -2), 62.0)
			pastimes.set_physics_process(false)
			await _as_it_is("game_golf_links", 2)
			pastimes.set_physics_process(true)
		if drawn.call(one[0]):
			Input.action_press("attack")
			await _as_it_is(one[0], one[3])
		if one[2] == "bayport.pier_fishing":
			var game: Node3D = pastimes.game
			game.out = 1.0
			game.fish = game.def["fish"][3]
			game.kilos = 4.2
			game._landed()
			await _as_it_is("game_fish", 60)
		Input.action_release("attack")
		pastimes._stop()
	var finds: Node3D = _main.systems["finds"]
	var spots: Array = finds.places()
	_main.day_night.set_time(14.0)
	for one: Array in [["game_find_part", "bayport.radio_parts", Vector3(0.5, 0.9, -1.1), 0.05], ["game_find_box", "bayport.painted_boxes", Vector3(1.4, 1.5, -3.4), 0.8], ["game_find_bottle", "bayport.bottles", Vector3(0.6, 0.8, 1.2), 0.05]]:
		for spot: Dictionary in spots:
			if spot["set"] == one[1] and drawn.call(one[0]):
				await _go(spot["at"].origin)
				_main.hud.visible = false
				await _wait(30)
				finds._time = PI * 0.5 / 2.6
				await _shot(one[0], spot["at"] * (one[2] as Vector3), spot["at"] * Vector3(0, one[3], 0), 50)
				break
	var ramp: Node3D = _main.systems["stunt_jumps"].ramp("bayport.redcliff_edge")
	if ramp:
		await _go(ramp.global_position)
		await _shot("game_ramp", ramp.global_transform * Vector3(8.0, 3.2, 9.0), ramp.global_transform * Vector3(0, 1.4, -6.0), 60)
	if ramp and drawn.call("game_jump"):
		_main.hud.visible = true
		player.visible = true
		var before: Vector3 = ramp.global_transform * Vector3(0, 0, 14.0)
		before.y = Places.ground(_main, before) + 0.6  # (on the slope that is there, not in it)
		var car: Node3D = _main.spawn_taken_vehicle("base.supercar", before, ramp.global_rotation.y)
		await _wait(4)
		player.enter_vehicle(car)
		car.speed = 30.0
		await _as_it_is("game_jump", 60)
		player.exit_vehicle()
	_main.hud.visible = true
	player.visible = true
	player.global_position = Vector3(2.5, 0.1, 40)
	player.set_facing(0.0)
	_main.camera_rig.yaw = 0.0
	_main.camera_rig.pitch = -0.35
	_main.camera_rig.snap_to_target()
	_main.camera_rig._camera.make_current()
	finds.have = {"bayport.radio_parts": range(17), "bayport.bottles": range(12)}
	races.records = {"bayport.port_run": {"place": 1}, "bayport.pier_regatta": {"place": 2}}
	if not high:
		get_tree().root.size = Vector2i(844, 390)
	_main.phone.toggle()
	await _screen("game_phone_home")
	_main.phone._open_app("progress")
	await _screen("game_phone_progress")
	_main.phone.toggle()
	_main.systems["menu"].pause()
	_main.systems["menu"]._go_to("progress")
	await _menu_shot("game_menu_progress")
	_main.systems["menu"].resume()
	get_tree().root.size = Vector2i(1280, 720)
	if card.asking():
		card.pick(1)
	finds.restore({})
	races.restore({})
	_main.hud.visible = false
	_camera.make_current()


## A race at its start, through the streets, across country and on the water.
func _races() -> void:
	if not _main.systems.has("completion") or (_only != "" and not _only.begins_with("game")):
		return
	var player: CharacterBody3D = _main.player
	var races: Node = _main.systems["races"]
	var card: Control = _main.systems["missions"].card
	GameState.money = 5000
	_main.hud.visible = true
	player.visible = true
	for one: Array in [["game_race", 21.0, "bayport.glasswater_loop", 330], ["game_race_country", 16.5, "bayport.ashby_scramble", 300], ["game_race_boats", 10.0, "bayport.pier_regatta", 330]]:
		if Materials.high_quality and one[0] == "game_race_boats":
			continue  # (as with the others that look the same: `_games`)
		_main.day_night.set_time(one[1])
		player.global_position = races.start_of(one[2]).origin
		_main.terrain.build_near_now(player.global_position)
		await _wait(20)
		if card.asking():
			card.pick(1)  # (you stand at the start: they ask, and everything waits for an answer)
		if not races.begin(one[2]):
			continue
		if one[2] == "bayport.glasswater_loop":
			_main.camera_rig._camera.make_current()
			await _as_it_is("game_race_grid", 110)
		await _race_under_way(one[0], one[3])
		races._clear()
		_main.wanted.clear()
		if player.vehicle:
			player.exit_vehicle()
		player.global_position = Vector3(2.5, 0.1, 40)
	_main.hud.visible = false


## A race so many steps on, with your foot down.
func _race_under_way(shot_name: String, steps: int) -> void:
	_main.camera_rig._camera.make_current()
	Input.action_press("move_forward")
	await _as_it_is(shot_name, steps)
	Input.action_release("move_forward")


## So many steps on, through the camera the game has now, with everything over it.
func _as_it_is(shot_name: String, steps: int) -> void:
	_settle(_main.player.global_position)
	await _wait(steps)
	await _drawn(shot_name, 5)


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


## The city's districts, with whoever is out at that hour: from a corner of its streets (or a
## block of its shore) towards another, so many metres up at each.
func _districts() -> void:
	var city := _main.get_node_or_null("City")
	if city == null or not city.has_method("settle"):
		return
	var plan: RefCounted = city.plan
	var node := func(x: int, z: int, up: float) -> Vector3: return Vector3(plan.node(Vector2i(x, z)).x, up, plan.node(Vector2i(x, z)).y)
	var shore := func(z: int, up: float) -> Vector3: return Vector3(plan.middle(Vector2i(3, z)).x, up, plan.middle(Vector2i(3, z)).y)
	for one: Array in [
			["city_beach", 10.0, shore.call(-2, 2.6), shore.call(3, 2.0), 70],
			["city_beach_front", 9.5, shore.call(1, 2.2) + Vector3(5, 0, 0), node.call(3, -2, 9.0), 70],
			["city_downtown", 15.0, node.call(-1, -2, 2.2), node.call(-3, -4, 45.0), 80],
			["city_gardens", 15.0, node.call(-7, 6, 2.4), node.call(-9, 6, 2.0), 70],
			["city_gardens_above", 15.0, node.call(-6, 7, 34.0), node.call(-9, 4, 0.0), 65],
			["city_kiln_yard", 15.0, node.call(-5, -8, 2.2), node.call(-7, -8, 5.0), 70],
			["city_port", 15.0, node.call(2, -9, 14.0), node.call(0, -11, 6.0), 70],
			["city_marina", 15.0, shore.call(9, 3.0), shore.call(12, 6.0), 70],
			["city_wheel", 18.9, node.call(0, 13, 2.2), node.call(1, 12, 20.0), 80],
			["city_strip_dusk", 18.4, node.call(-2, 0, 2.2), node.call(-2, 3, 5.0), 70],
			["city_strip_night", 21.5, node.call(-2, 3, 2.6), node.call(-3, 2, 4.0), 70],
			["city_downtown_night", 21.0, node.call(-1, -2, 2.2), node.call(-3, -4, 45.0), 80],
			["city_above", 16.0, Vector3(520, 230, 560), Vector3(-180, 0, -40), 60],
			["city_above_night", 20.5, Vector3(420, 170, -420), Vector3(-160, 0, 60), 60],
			["city_roofs", 15.0, node.call(-6, 2, 95.0), node.call(-1, -4, 20.0), 65]]:
		# (A machine with no graphics card needs half a minute for each on the high tier.)
		if Materials.high_quality and one[0] in ["city_beach_front", "city_gardens", "city_gardens_above", "city_strip_dusk", "city_above", "city_roofs", "city_kiln_yard", "city_port", "city_marina", "city_wheel"]:
			continue
		_main.day_night.set_time(one[1])
		_camera.global_position = one[2]
		await _go(Vector3(one[2].x, 0.0, one[2].z) if one[2].y < 100.0 else node.call(0, 0, 0.0))
		await _wait(36)  # (who is out looks twice a second whether anyone is there to see them)
		await _shot(one[0], one[2], one[3], one[4])
	_main.day_night.set_time(16.0)
	await _in_the_city(plan)
	await _go(Vector3(2.5, 0, 22))


## What goes on in it: whoever has work for you, a gang on its corner, the police across an
## avenue.
func _in_the_city(plan: RefCounted) -> void:
	var missions: Node = _main.systems["missions"]
	var waiting: Array = missions.waiting()
	if not waiting.is_empty():
		var there: Transform3D = waiting[0]["at"]
		await _go(there * Vector3(0.4, 0.1, -1.6))
		_main.player.set_facing(there.basis.get_euler().y + PI)
		_main.player.visible = true
		await _wait(60)
		await _shot("with_mission_start", there * Vector3(-3.4, 1.9, -5.2), there * Vector3(0.3, 1.3, -0.4), 60)
		_main.player.visible = false
	var gangs: Node = _main.systems["gangs"]
	for block: Vector2i in plan.blocks_near(plan.node(Vector2i(-2, 3)), 160.0):
		if plan.district(block) != "lantern_row" or plan.shore(block) != "":
			continue
		var ring: Array[Vector3] = plan.ring(block, 1.6)
		var at := ring[0].lerp(ring[1], 0.4)
		var houses: Vector3 = _main.systems["scenarios"]._inward(ring, 0)
		_main.day_night.set_time(18.6)
		await _go(at - houses * 7.0)
		_stand(at - houses * 5.2)
		gangs.set_process(false)  # (or they are told to come at whoever takes the picture)
		gangs.stand_at("bayport.lanterns", at, houses)
		await _wait(60)
		await _shot("with_gang", at - houses * 5.2 + houses.cross(Vector3.UP) * 2.0 + Vector3.UP * 1.8, at + Vector3.UP * 1.1, 55)
		gangs.set_process(true)
		break
	_main.day_night.set_time(16.0)
	var Block: Script = load("res://core/roadblock.gd")
	for lane: int in _main.lanes.streets_near(Vector3(-100, 0, -100), 400.0):
		if _main.lanes.street_width(lane) < 16.0 or _main.lanes.lengths[lane] < 45.0:
			continue
		var place: Dictionary = Block._across(_main, lane, _main.lanes.lengths[lane] * 0.5)
		await _go(place["at"] - place["along"] * 12.0)
		var block: Node3D = Block.new()
		_main.systems["response"].add_child(block)
		var cars: Array[String] = ["base.police_car", "base.police_van", "base.police_car"]
		_main.wanted.set_process(false)
		_main.wanted.stars = 3
		block.setup(_main, place, cars)
		await _wait(30)
		await _shot("with_roadblock", block.to_global(Vector3(3.6, 3.0, 24)), block.to_global(Vector3(0, 0.7, 0)), 60)
		_main.wanted.stars = 0
		_main.wanted.set_process(true)
		block.clear_away()
		break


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
class OtherWorld extends Node:
	var city_cfg: Dictionary
	var city: Node3D
	var day_night: Node
	var player: Node3D
	var systems := {}
	var houses: Array = []
	var home: Node3D = null
	var landmarks: Array = []

	func _plan() -> RefCounted:
		return load("res://core/city_plan.gd").of(city_cfg)

	func _driving_side() -> float:
		return -1.0

	func _spawn_points() -> Array[Vector3]:
		return []


func _jakarta() -> void:
	_sky_now("clear", 0.0)
	_main.day_night.set_time(16.0)
	var cfg: Dictionary = Content.regions["jakarta"]["city"].duplicate()
	cfg["standalone"] = false
	if _main.systems.has("parked"):  # (whose bays are the other city's)
		_main.systems["parked"].queue_free()
		_main.systems.erase("parked")
	var here: Node = _main.get_node("City")
	_main.find_child("GroundShade", true, false).process_mode = Node.PROCESS_MODE_DISABLED  # (it knows the blocks of the one that goes)
	_main.remove_child(here)
	here.queue_free()
	Materials.set_streets(Rect2(-46, -46, 248, 248), -1.0, cfg.get("streets", {}))
	var by_day := _main.find_child("SunShade", true, false)
	if by_day:
		by_day.begin(true)  # (before it is built, as core/main.gd: who builds says what throws shade)
	var theirs: Node3D = load("res://core/city_builder.gd").build(cfg)
	_main.add_child(theirs)
	if "city" in _main:
		_main.city = theirs
	if cfg.get("streets", {}).has("parked"):
		var world := OtherWorld.new()
		world.city_cfg = cfg
		world.city = theirs
		world.day_night = _main.day_night
		world.player = _main.player
		_main.add_child(world)
		var parked: Node3D = load("res://core/parked.gd").new()
		parked.setup(world)
		_main.add_child(parked)
		_main.systems["parked"] = parked
	if by_day:
		by_day._solids_of_villages()
	await _shot("street_jakarta", Vector3(1.5, 1.9, 30), Vector3(3.0, 2.6, 0), 70)
	await _shot("street_jakarta_corner", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
	await _shot("street_jakarta_above", Vector3(150, 46, 150), Vector3(60, 0, 60), 60)
	_main.day_night.set_time(12.0)
	await _shot("street_jakarta_noon", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
	_main.day_night.set_time(18.2)
	await _shot("street_jakarta_dusk", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
	_main.day_night.set_time(21.0)
	await _shot("street_jakarta_night", Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)


## The people of the street: what they do of themselves by day and by night, who comes when
## something happens, and whose corner it is. (Nothing of it on a base from before.)
func _street_life() -> void:
	if not _main.systems.has("scenarios") or (_only != "" and not "life".begins_with(_only) and not _only.begins_with("life")):
		return
	var scenarios: Node = _main.systems["scenarios"]
	var events: Node = _main.systems["events"]
	var gangs: Node = _main.systems["gangs"]
	_sky_now("clear", 0.0)
	_main.day_night.paused = true  # (the menu before this lets it run on)
	events._next_in = INF
	gangs._try_in = INF
	for hour: float in [12.0, 21.5]:
		_main.day_night.set_time(hour)
		await _go(Vector3(66, 0, 66))
		await _shot("life_warm_up", Vector3(66, 3, 52), Vector3(80, 1, 52))
		await _wait(400)
		var when := "noon" if hour < 18.0 else "night"
		await _where_they_are("life_pavement_" + when, _busiest())
	_main.day_night.set_time(12.0)
	for what: Array in [["base.wait_for_bus", "stop"], ["base.wait_seated_for_bus", "shelter"], ["base.queue", "stall"], ["base.sit_on_bench", "bench"], ["base.talk_in_company", "corner"], ["base.lean_on_wall", "wall"]]:
		_have_them(scenarios, what[0], what[1])
	for what: Array in [["base.wait_seated_for_bus", "shelter"], ["base.queue", "stall"], ["base.sit_on_bench", "bench"], ["base.lean_on_wall", "wall"]]:
		var one := _at_a(scenarios, what[1])
		if one == null:  # (nobody was by one, or they have gone since: to where the nearest is, then)
			var there := _nearest(scenarios, what[1])
			await _go(there)
			_settle(there)
			scenarios._blocks.clear()  # (looked over before all of it was there)
		for again in 60:
			if one:
				break
			await _wait(20)  # (what stands on a block may not be there yet)
			_have_them(scenarios, what[0], what[1])
			one = _at_a(scenarios, what[1])
		if one == null:
			var people: Array = _main.npc_root.get_children().filter(func(who: Node3D) -> bool: return who.role == &"pedestrian")
			_not_drawn("life_" + what[1], "%d people about, %d of them asked for something else" % [people.size(), people.filter(func(who: Node3D) -> bool: return who.has_meta(&"asked")).size()])
			continue
		var at := one.global_position  # (they may have gone home by then)
		await _wait(30)
		await _where_they_are("life_" + what[1], at, 5.5)
	# A car on fire, those who film it, and who comes to put it out.
	var car: Node3D = _main._find_by_key("vehicle:1")
	await _go(car.global_position + Vector3(20, 0, 0))
	_stand(car.global_position + Vector3(3.0, 1.9, 4.5))
	var crowd := _gather(car.global_position + Vector3(10.6, 0, 0), 7)
	car.set_condition(14.0)
	for one: Node3D in crowd:
		_main.systems["reactions"]._does(one, {"do": "film" if crowd.find(one) % 3 != 2 else "shout", "seconds": [60.0, 60.0]}, "fire", car.global_position, car)
	await _wait(90)
	await _shot("life_crowd_filming", car.global_position + Vector3(3.0, 1.9, 4.5), car.global_position + Vector3(10, 1.0, -2.0), 65)
	var emergency: Node = _main.systems["emergency"]
	await _till(func() -> bool: return emergency.trips.any(func(trip: RefCounted) -> bool: return trip.kind == "fire" and trip.stage == "working"), 90.0)
	await _wait(80)
	await _shot("life_fire_truck", car.global_position + Vector3(9.5, 3.0, 9.5), car.global_position + Vector3(0, 0.8, -2.0), 65)
	# Someone down, and the ambulance.
	var at := Vector3(59.65, 0.15, 82.0)
	await _go(at + Vector3(12, 0, 10))
	_stand(at + Vector3(-3.6, 1.9, -4.2))
	var hurt: Node3D = _gather(at, 1)[0]
	hurt.struck_by_shot(&"torso", 500.0, null, at)
	hurt.health = -100.0
	var theirs := func(stage: String) -> bool: return emergency.trips.any(func(trip: RefCounted) -> bool: return trip.kind == "ambulance" and trip.stage == stage)
	await _till(theirs.bind("working"), 120.0)
	await _wait(100)
	await _shot("life_ambulance", at + Vector3(-3.6, 1.9, -4.2), at + Vector3(0.0, 0.6, 0.4), 60)
	await _till(theirs.bind("loading"), 30.0)
	await _wait(110)
	var carried := hurt.global_position if is_instance_valid(hurt) else at
	await _shot("life_stretcher", carried + Vector3(-1.5, 1.3, 5.0), carried, 60)
	# Whose corner it is.
	var corner := Vector3(59.7, 0.15, 125.0)
	await _go(corner + Vector3(8, 0, 22))
	_stand(corner + Vector3(-4.6, 1.5, 3.2))
	gangs.stand_at("bayport.lanterns", corner, Vector3.RIGHT)
	await _wait(60)
	await _shot("life_gang_corner", corner + Vector3(-4.6, 1.5, 3.2), corner + Vector3(0.6, 1.0, 0), 60)
	# One of them has a gun held on him, and it goes on from there.
	var gunplay: Node = _main.systems.get("gunplay")
	if gunplay:
		var theirs_too: RefCounted = gangs.corners[-1]
		for one: Node3D in theirs_too.members:
			one.arm("base.pistol")
			one.gun.dice.seed = 6
		_main.player.global_position = corner + Vector3(0, 0.1, 9.0)
		gangs._go_for(theirs_too, _main.player)
		for n in 24:
			GameState.health = 100.0
			await _wait(10)
		await _shot("life_gang_guns", corner + Vector3(-5.2, 1.8, 5.5), corner + Vector3(0.2, 0.9, 0.5), 62)
		for one: Node3D in theirs_too.members:
			one.queue_free()
		await _wait(60)
		# Hands up.
		var street := corner
		await _go(street + Vector3(0, 0, 5.0))
		_stand(street + Vector3(-4.6, 1.6, 3.4))
		_gather(street, 1)
		_main.player.visible = true
		gunplay.take("base.pistol")
		gunplay.draw(0)
		gunplay.device = &"mouse"
		_main.camera_rig.yaw = 0.0
		_main.camera_rig.snap_to_target()
		gunplay.hold_aim(true)
		await _wait(70)
		await _shot("life_hands_up", street + Vector3(-4.6, 1.6, 3.4), street + Vector3(0.0, 1.0, 2.4), 66)
		gunplay.hold_aim(false)
		gunplay.strip()
		_main.player.visible = false
		# A robbery, before you have done anything about it.
		street = Vector3(59.65, 0.15, 26.0)
		await _go(street + Vector3(0, 0, 44.0))
		_stand(street + Vector3(-5.0, 1.8, 3.6))
		events.begin(Content.kinds("events")["base.robbery"], {"at": street, "yaw": PI * 0.5})
		await _wait(60)
		await _shot("life_robbery", street + Vector3(-5.0, 1.8, 3.6), street + Vector3(-0.6, 1.0, -0.6), 58)
		events._end("passed")
		GameState.health = 100.0
		_main.wanted.clear()
	# Music in the street.
	await _go(Vector3(70, 0, 40))
	var stage := Vector3.ZERO
	for one: Node3D in _main.npc_root.get_children():
		for spot: Dictionary in scenarios.spots(one) if stage == Vector3.ZERO and one.role == &"pedestrian" else []:
			if spot["place"] == "corner" and spot["side"] == 3 and spot["block"].x > 0:
				stage = spot["at"]  # (on the west side of a block, looking at the street)
	events.begin(Content.kinds("events")["base.busker"], {"at": stage, "yaw": PI * 0.5})
	await _go(stage + Vector3(10, 0, 14))
	_stand(stage + Vector3(-5.0, 1.8, 3.6))
	for one in _gather(stage + Vector3(-1.0, 0, -3.2), 5):
		_main.systems["reactions"]._does(one, {"do": "watch", "seconds": [60.0, 60.0]}, "show", events.where, events.people["busker"])
	await _wait(240)
	await _shot("life_busker", stage + Vector3(-5.0, 1.8, 3.6), stage + Vector3(0.4, 0.9, -0.8), 60)
	# The beach and the pier.
	var start: Vector3 = _main.pier.get_meta("start")
	var out: Vector3 = ((_main.pier.get_meta("end") as Vector3) - start) * Vector3(1, 0, 1)
	_main.day_night.set_time(14.0)
	await _go(start)
	await _shot("life_warm_up", start + Vector3(0, 6, 0) - out.normalized() * 12.0, start + out)
	await _wait(600)
	var onto := start + Vector3(0, 7, 0) - out.normalized() * 6.0
	var middle := onto + out.normalized() * 24.0
	if not scenarios._visitors.is_empty():
		middle = Vector3.ZERO
		for one: Node3D in scenarios._visitors:
			middle += one.global_position / scenarios._visitors.size()
	await _shot("life_beach", onto, middle, 70)
	for one: Variant in scenarios._visitors.duplicate():  # (they come and go meanwhile)
		if is_instance_valid(one) and one.job.get("prop", "") in ["towel", "rod"]:
			await _shot("life_" + String(one.job["prop"]), one.global_position + Vector3(2.4, 1.6, 2.2), one.global_position + Vector3(0, 0.6, 0), 60)


## The camera there ahead of the picture: whoever is asleep far from it hides, and takes
## half a second to be seen again.
func _stand(at: Vector3) -> void:
	_camera.global_position = at
	_camera.make_current()


## Until it is so, or so many seconds have gone by.
func _till(what: Callable, seconds: float) -> void:
	for n in int(seconds * 6.0):
		if what.call():
			return
		await _wait(10)
	print("LOOK gave up waiting")


## So many of those who live here, brought to a stretch of pavement (up and down Z).
func _gather(at: Vector3, count: int) -> Array:
	var some: Array = _main.npc_root.get_children().filter(func(p: Node3D) -> bool: return p.role == &"pedestrian" and p.state in ["walk", "busy"]).slice(0, count)
	for i in some.size():
		some[i].position = Vector3(at.x + 0.7 * (i % 2), 0.15, at.z + (i - (some.size() - 1) * 0.5) * 1.3)
		some[i].visible = true
		some[i]._back_to_walking()
	return some


## The middle of the most people along one stretch of pavement (none of them round a corner),
## those who stay where they are before those who will have walked on by the time the picture
## is taken.
func _busiest() -> Vector3:
	var best := Vector3(60, 0.15, 60)
	var most := 0
	for one: Node3D in _main.npc_root.get_children():
		if one.posted():
			continue
		for side: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
			var score := 0
			var count := 0
			var middle := Vector3.ZERO
			for other: Node3D in Nearby.around(&"npc", one.global_position, 9.0):
				var to := other.global_position - one.global_position
				if other.posted() or to.length() > 9.0 or absf(to.dot(side)) > 1.8:
					continue
				score += 3 if other.state == "busy" else 1
				count += 1
				middle += other.global_position
			if score > most:
				most = score
				best = middle / count
	print("LOOK busiest %d (3 for each who stays, 1 for each who walks) at %s" % [most, best])
	return best


## Somebody has it done: whoever is on a block that has a place for it, or else somebody who
## is put on the nearest one. (Who is about is chance, and where they walk; what a picture is
## of is not.)
func _have_them(scenarios: Node, id: String, place: String) -> void:
	var free: Array = _main.npc_root.get_children().filter(func(one: Node3D) -> bool: return one.role == &"pedestrian" and not one.has_meta(&"asked"))
	for one: Node3D in free:
		if _has_it_done(scenarios, id, place, one):
			return
	free = free.filter(func(one: Node3D) -> bool: return one.state in ["walk", "busy"])
	var plan: RefCounted = load("res://core/city_plan.gd").of(_main.city_cfg)
	var here := Vector2(_main.player.global_position.x, _main.player.global_position.z)
	var near: Array = plan.blocks_near(here, 100.0)
	near.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return plan.distance(a, here) < plan.distance(b, here))
	for block: Vector2i in near:
		for one: Node3D in free:
			var was: Vector2i = one.block
			one.block = block
			if _has_it_done(scenarios, id, place, one):
				print("LOOK nobody was by a %s: somebody is put there, %.0f m off" % [place, plan.distance(block, here)])
				return
			one.block = was


func _has_it_done(scenarios: Node, id: String, place: String, one: Node3D) -> bool:
	for spot: Dictionary in scenarios.spots(one):
		if spot["place"] == place and scenarios._whose(spot["key"]) == null:
			one._back_to_walking()
			one.visible = true
			if scenarios.begin(Content.kinds("scenarios")[id], spot, one, true):
				for other: Node3D in one.company + [one]:
					other.set_meta(&"asked", true)  # (somebody else for the next)
				return true
	return false


func _at_a(scenarios: Node, place: String) -> Node3D:
	for one: Node3D in _main.npc_root.get_children():
		if one.job.has("spot") and one.job["scenario"]["place"] == place:
			return one
	return null


## The nearest shelter, stall or bench on a pavement; a wall there is where this began.
func _nearest(scenarios: Node, place: String) -> Vector3:
	var here: Vector3 = _main.player.global_position
	var plan: RefCounted = load("res://core/city_plan.gd").of(_main.city_cfg)
	var all: Array[Vector3] = []
	for block: Dictionary in _main.city.lots.blocks.values():
		for thing: Dictionary in block.get("props", []):
			if thing["kind"] == place:
				all.append(thing["pos"])
	for item: Node3D in get_tree().get_nodes_in_group("world_item") if place == "stall" else []:
		var at := item.global_position
		var block: Vector2i = plan.block_at(Vector2(at.x, at.z))
		if item.has_tag("vendor") and not String(item.key).begins_with("shop:") and block != Vector2i.MAX and scenarios._side_of(plan.ring(block, 1.5), at, 3.0) >= 0:
			all.append(at)
	var best := Vector3(66, 0, 66)
	var near := INF
	for at in all:
		if here.distance_to(at) < near:
			near = here.distance_to(at)
			best = at
	print("LOOK a %s %.0f m off" % [place, here.distance_to(best)])
	return best


## From the road, a little along it.
func _where_they_are(shot_name: String, at: Vector3, from := 8.0) -> void:
	var beside: Array = Nearby.around(&"npc", at, 30.0)
	var plan: RefCounted = load("res://core/city_plan.gd").of(_main.city_cfg)
	var ring: Array[Vector3] = beside[0]._ring_points(plan.nearest_block(Vector2(at.x, at.z)))
	var scenarios: Node = _main.systems["scenarios"]
	var side: int = maxi(0, scenarios._side_of(ring, at, 20.0))
	var road: Vector3 = -scenarios._inward(ring, side)
	var along := Vector3(-road.z, 0, road.x)
	_stand(at + road * from)
	await _wait(45)
	await _shot(shot_name, at + road * from * 0.75 + along * from * 0.6 + Vector3.UP * 1.9, at + Vector3.UP * 0.9, 65)


## The weather as it is once it has settled, not half a minute from now.
func _sky_now(state: String, wet: float) -> void:
	_main.weather.at_once(state, wet)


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


## What the police send, and the places a chase leads to.
func _chase() -> void:
	var systems: Variant = _main.get("systems")
	if _main.world_gen == null or not systems is Dictionary or not systems.has("response"):
		return
	_main.day_night.set_time(16.0)
	var row := STUDIO + Vector3(0, 0, 60)
	var floor_mesh := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(60, 0.2, 40)
	floor_mesh.mesh = slab
	floor_mesh.material_override = Content.material("sidewalk", "concrete")
	_main.add_child(floor_mesh)
	floor_mesh.global_position = row - Vector3(0, 0.1, 0)
	var ids := ["base.patrol_boat", "base.police_armoured", "base.police_van", "base.helicopter"]
	for i in ids.size():
		var model := Content.build_model(Content.vehicles[ids[i]]["model"])
		_main.add_child(model)
		model.global_position = row + Vector3([-9.0, -4.4, -0.4, 5.6][i], 0, 0)
		model.rotation.y = deg_to_rad(28)
	await _shot("chase_vehicles_front", row + Vector3(-1.5, 3.4, -12), row + Vector3(-1.0, 1.0, 0), 55)
	await _shot("chase_vehicles_back", row + Vector3(1.5, 3.4, 13), row + Vector3(-1.0, 1.0, 0), 55)

	var world: Node = _main
	var wanted: Node = world.wanted
	var response: Node = systems["response"]
	response.set_process(false)
	wanted.set_process(false)
	var lanes: RefCounted = world.lanes
	var road := 0
	for lane in lanes.lengths.size():
		if lanes.lengths[lane] > lanes.lengths[road]:
			road = lane
	var from: Vector3 = lanes.point_at(road, 300.0)
	var way: Vector3 = (lanes.point_at(road, 304.0) - from).normalized()
	var Block: Script = load("res://core/roadblock.gd")
	var spot: Dictionary = Block.ahead_of(world, from, way, 120.0)
	if not spot.is_empty():
		await _go(spot["at"])
		var block: Node3D = Block.new()
		response.add_child(block)
		var cars: Array[String] = ["base.police_car", "base.police_van", "base.police_car"]
		wanted.stars = 3  # (or the officers behind it have nobody to wait for)
		block.setup(world, spot, cars)
		await _wait(30)
		await _shot("chase_roadblock", block.to_global(Vector3(1.4, 2.0, 21)), block.to_global(Vector3(0, 0.7, 0)), 55)
		await _shot("chase_roadblock_close", block.to_global(Vector3(-4, 1.7, 15)), block.to_global(Vector3(1.0, 0.4, 6)), 60)
		wanted.stars = 0
		block.clear_away()
	# The van at the side of the road, its team before it.
	from.y = world.highway.ground(from.x, from.z)
	await _go(from)
	var van: Node3D = world.spawn_vehicle("base.police_van", from + Vector3.UP * 0.1, atan2(-way.x, -way.z), "look:van")
	await _wait(20)
	var here := Transform3D(Basis.looking_at(Vector3(way.x, 0, way.z), Vector3.UP), from)
	for i in 4:
		var cop: Node3D = world.spawn_cop_at(here * Vector3(2.0 + i * 0.3, 0, -3.4 + i * 1.5), &"tactical")
		cop.set_process(false)
		cop.rotation.y = van.rotation.y - 0.9
		for step in (20 if i % 2 == 0 else 0):
			cop.gun.point(0.05, here * Vector3(9.0, 1.2, -9.0))
	await _shot("chase_team", here * Vector3(6.2, 1.9, -6.0), here * Vector3(1.2, 1.1, -0.4), 55)
	await _shot("chase_team_close", here * Vector3(4.4, 1.6, -4.2), here * Vector3(2.2, 1.35, -2.6), 40)
	# A helicopter over it, by day; then over a street at night, its light on somebody.
	await _shot_helicopter("chase_helicopter", from, 16.0, Vector3(3, 9, 3), Vector3(-6, 7.4, -5))
	await _go(Vector3(2.5, 0.2, 40))
	await _shot_helicopter("chase_helicopter_night", Vector3(2.5, 0.2, 40), 22.0, Vector3(-4, 24, -24), Vector3(-1.5, 1.7, 26))

	for place: Array in [["paint_shop", Vector3(7, 2.4, 15), Vector3(0.5, 1.9, -2)], ["helipad", Vector3(-16, 5, 24), Vector3(0, 1.4, -2)],
			["customs", Vector3(-34, 4.0, 42), Vector3(-6, 2.5, 4)], ["base", Vector3(-48, 5.0, 62), Vector3(2, 4, 0)]]:
		var yard: Dictionary = world.world_gen.roads.yards.get(place[0], {})
		if yard.is_empty():
			print("NO YARD ", place[0])
			continue
		var out: Vector3 = -yard["side"]
		var frame := Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), yard["center"])
		_main.day_night.set_time(16.0)
		await _go(frame * Vector3(0, 0.3, yard["size"].y * 0.5 + 6.0))
		await _wait(40)
		await _shot("yard_" + String(place[0]), frame * (place[1] as Vector3), frame * (place[2] as Vector3), 60)
		if place[0] == "base":
			await _shot("yard_base_gate", frame * Vector3(-34, 2.0, 54), frame * Vector3(-26, 1.8, 36), 60)
			await _shot("yard_base_above", frame * Vector3(-50, 45, 85), frame * Vector3(0, 0, 0), 60)
			_main.day_night.set_time(21.5)
			await _shot("yard_base_night", frame * Vector3(-48, 5.0, 62), frame * Vector3(2, 4, 0), 60)
	wanted.set_process(true)


func _shot_helicopter(shot_name: String, over: Vector3, hour: float, off: Vector3, eye: Vector3) -> void:
	_main.day_night.set_time(hour)
	var wanted: Node = _main.wanted
	var one: Node3D = load("res://core/helicopter.gd").new()
	one.paint = "navy"
	one.setup("base.helicopter", Content.vehicles["base.helicopter"], "taken:look")
	_main.add_child(one)
	one.global_position = over + off
	one.rotation.y = 0.7
	one.velocity = -one.global_basis.z * 8.0
	wanted.stars = 3
	wanted.last_seen = over
	wanted.seen = true
	load("res://core/spotter.gd").new().setup(one, wanted)
	one.pilot.looking = over
	one.lean = Vector2(0.14, 0.12)
	one._lean_model()
	one._show_rotors(0.01)
	one.set_physics_process(false)
	await _wait(5)
	await _shot(shot_name, over + eye, over + off * (Vector3(0.6, 0.6, 0.6) if hour > 18.0 else Vector3.ONE) + Vector3.UP * 1.2, 60)
	wanted.stars = 0
	wanted.seen = false
	one.free()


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
	if not Materials.high_quality:
		# Held upright, with the money, the clock and what comes and goes.
		get_tree().root.size = Vector2i(390, 844)
		await _wait(5)
		player.global_position = Vector3(3, 0, 26)
		_main.camera_rig.snap_to_target()
		await _wait(60)
		var hud: Node = _main.hud
		var had := GameState.money
		GameState.money = 12480
		hud._on_money_changed(450)
		hud.show_notice("Message from Mara Okonjo")
		hud.show_subtitle("Mara", "One door, one counter, one vault, and a sergeant's box in the middle of it.")
		await _screen_shot("screen_upright")
		GameState.money = had
		get_tree().root.size = Vector2i(1280, 720)
		await _wait(5)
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


## The first dry sand coming in from the open sea to the beach, or, for a city without one,
## going west from its west side.
func _shore() -> Vector3:
	var gen = _main.world_gen
	for x in range(700, 0, -4) if _main.get("city") != null and _main.city.has_method("settle") else []:
		if gen.height(x, 80.0) > gen.sea_level + 0.3:
			return Vector3(x, gen.height(x, 80.0), 80.0)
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
			GameState.say(Content.t("taxi_passenger"), Content.t("taxi_destination", ["SUNSET DINER"]))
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


## Work: its board at home and somebody with a plan at it, the bank it is about, a hold-up,
## a van, a shop for sale, and what the phone shows of all that. (None of it is on a base
## from before there were missions.)
func _work() -> void:
	if not _main.systems.has("missions"):
		return
	var missions: Node = _main.systems["missions"]
	var player: Node3D = _main.player
	var fixed := _camera
	var screen: Vector2i = get_tree().root.size
	_sky_now("clear", 0.0)
	_main.day_night.set_time(12.0)
	_main.update_shops()
	player.visible = true
	await _bank()
	await _held_up()
	await _for_sale()
	_main.hud.visible = true
	await _phone_apps()
	# A scene as it is played: its bars, its words, its camera.
	missions.restore({})
	missions.start("bayport.first_of_the_month")
	await _wait(100)
	await _scene_shot("work_scene")
	missions.leave()
	missions.restore({"done": {"bayport.pells_account": "gold"}})
	await _wait(40)
	missions.start("bayport.the_board")
	await _wait(100)
	await _scene_shot("work_scene_board")
	if missions.run:
		missions.quick = true
		missions.run.objective.current().finish()
		await _wait(20)
		await _screen("work_choice")
		missions.quick = false
	missions.leave()
	if is_instance_valid(missions._board):
		_main.hud.visible = false
		player.visible = false
		var board: Node3D = missions._board
		await _shot("work_board", board.global_transform * Vector3(0.3, 1.6, -2.0), board.global_transform * Vector3(0, 1.5, 0), 55)
	missions.restore({})
	_camera = fixed
	player.visible = true
	_main.hud.visible = false
	_main.touch.visible = false
	get_tree().root.size = screen


## The bank: its front, its hall, behind the counter, and the vault with its door open.
func _bank() -> void:
	var bank: Node3D = null
	for one: Node3D in get_tree().get_nodes_in_group("interior"):
		bank = one
	if bank == null:
		return
	var here := bank.global_transform
	_main.player.visible = false
	await _go(here * Vector3(0, 0, -6))
	await _shot("work_bank_front", here * Vector3(-7, 2.0, -13), here * Vector3(0, 3.6, 0), 60)
	await _go(here * Vector3(0, 0, 2))
	await _shot("work_bank_hall", here * Vector3(1.6, 1.75, 0.5), here * Vector3(-0.7, 1.1, 6.5), 75)
	bank.open("vault")
	await _wait(200)
	await _shot("work_bank_vault", here * Vector3(0.7, 1.7, maxf(7.8, bank.depth - 6.4)), here * Vector3(-0.1, 1.0, bank.depth - 1.0), 62)
	bank.shut("vault")


## A till with its clerk's hands up, and the van outside a shop with its guard.
func _held_up() -> void:
	var player: Node3D = _main.player
	var c: Dictionary = _main.shop_counters[0]
	var facing := Basis(Vector3.UP, float(c["yaw"]))
	var till: Vector3 = c["counter"]
	player.visible = true
	player.global_position = till - facing.z * 1.4
	player.set_facing(float(c["yaw"]) + PI)
	await _wait(5)
	var robbery: Node = _main.systems["robbery"]
	robbery.begin()
	await _wait(30)
	await _shot("work_hold_up", till - facing.z * 2.6 + facing.x * 1.3 + Vector3.UP * 1.0, till + facing.z * 0.8 + Vector3.UP * 0.5, 65)
	if not robbery.now.is_empty():
		robbery.now["nature"] = "hits"
		robbery.now["time"] = robbery.DRAWS_AFTER
		await _wait(25)
		await _shot("work_clerk_armed", till - facing.z * 2.6 + facing.x * 1.3 + Vector3.UP * 1.0, till + facing.z * 0.8 + Vector3.UP * 0.5, 65)
	robbery.restore({})
	GameState.heal(100.0)
	_main.update_shops()
	_main.wanted.clear()
	_main.systems["missions"].done["bayport.first_of_the_month"] = "gold"
	var rounds: Node = _main.systems["cash_van"]
	var at: Vector3 = _main.jobs.shops.filter(func(shop: Dictionary) -> bool: return shop["name"] == rounds.shop_now())[0]["pos"]
	player.visible = false
	await _go(at)
	await _wait(90)
	if is_instance_valid(rounds.van):
		var van: Transform3D = rounds.van.global_transform
		await _shot("work_van", van * Vector3(-3.4, 1.8, 7.4), van * Vector3(0.5, 1.1, 1.6), 50)
	_main.systems["missions"].done.clear()


## A board on the pavement in front of a shop one can buy.
func _for_sale() -> void:
	var mine: Node = _main.systems["businesses"]
	for id: String in mine._boards:
		var board: Transform3D = mine._boards[id].global_transform
		await _go(board.origin)
		await _shot("work_for_sale", board * Vector3(-1.6, 1.5, -4.2), board * Vector3(0.9, 1.2, 0.5), 60)
		return


## The phone's screens, as the hud of this tier shows them.
func _phone_apps() -> void:
	var player: Node3D = _main.player
	var phone: Control = _main.phone
	var missions: Node = _main.systems["missions"]
	player.visible = true
	player.global_position = Vector3(2.5, 0.1, 40)
	_main.camera_rig.yaw = 0.0
	_main.camera_rig.snap_to_target()
	var on := "wide" if Materials.high_quality else "phone"
	get_tree().root.size = Vector2i(1280, 720) if on == "wide" else Vector2i(844, 390)
	_main.touch.visible = on == "phone"
	missions.restore({"done": {"bayport.first_of_the_month": "gold", "bayport.critics_table": "silver", "bayport.mirrors": "bronze"}, "facts": {"own_arcade": true}})
	for k in 4:
		missions._ring_round(missions.CALLS_AFTER + 1.0)
	GameState.money = 2600
	_main.systems["businesses"].buy(_main.systems["businesses"].all()[0]["id"])
	_main.systems["market"].buy(_main.systems["market"].companies()[0]["id"], 6)
	phone.toggle()
	await _screen("work_%s_home" % on)
	for app: String in ["jobs", "messages", "people", "bank", "market"]:
		phone._open_app(app)
		await _screen("work_%s_%s" % [on, app])
	phone._screens["market"]._open_page(_main.systems["market"].companies()[0]["id"])
	await _screen("work_%s_company" % on)
	phone.toggle()
	player.set_facing(0.0)
	phone.camera.open()
	await _wait(20)
	await _scene_shot("work_%s_camera" % on)
	phone.camera.close()
	_main.systems["businesses"].restore({})
	_main.systems["market"].restore({})


## Whatever camera is looking now, with everything over it.
func _scene_shot(shot_name: String) -> void:
	await _drawn(shot_name, 8)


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
			await _draws(6)
			picture = menu._last_picture()
		_main.systems["saving"].save_in(of[0], picture)
	var screens := {"wide": Vector2i(1280, 720)} if Materials.high_quality else {"phone": Vector2i(844, 390), "upright": Vector2i(390, 844)}
	for on: String in screens:
		get_tree().root.size = screens[on]
		_main.touch.visible = on != "wide"
		menu._by = "keys" if on == "wide" else "finger"
		rows.by_finger = on != "wide"
		_main.hud.visible = true
		if on != "wide":
			_main.hud.show_subtitle("Mara", "One door, one counter, one vault, and a sergeant's box in the middle of it.")
			_main.systems["district_name"]._say("Heron Beach")
			await _screen("menu_%s_buttons" % on)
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
	await _drawn(shot_name, 6)


## A picture through the game's own camera, with everything over it.
func _screen(shot_name: String) -> void:
	_main.camera_rig._camera.make_current()
	_settle(_main.player.global_position)
	await _wait(50)
	await _drawn(shot_name, 10)
