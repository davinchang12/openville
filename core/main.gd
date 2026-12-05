extends Node3D
## Boots a region: builds the city from data, spawns items, vehicles, NPCs and the player,
## and handles save/load.
##
## Save files store only what differs from the region's starting state (a "delta"):
## removed spawns, items the player dropped, vehicle positions, the player and their stats.
## The city itself is regenerated from region data on load, so saves stay tiny.

const CityBuilder := preload("res://core/city_builder.gd")
const InputSetup := preload("res://core/input_setup.gd")
const PlayerScript := preload("res://core/player.gd")
const VehicleScript := preload("res://core/vehicle.gd")
const WorldItemScript := preload("res://core/world_item.gd")
const NpcScript := preload("res://core/npc.gd")
const CameraRigScript := preload("res://core/camera_rig.gd")
const HudScript := preload("res://core/hud.gd")

const DEFAULT_REGION := "jakarta"
const RESPAWN_SECONDS := 45.0

var region: Dictionary = {}
var player: CharacterBody3D
var camera_rig: Node3D
var hud: CanvasLayer
var dynamic_root: Node3D
var npc_root: Node3D

var _dynamic_counter := 0
var _respawn_queue: Array[Dictionary] = []  # {key, spawn, index, time}


func _ready() -> void:
	add_to_group("world_root")
	InputSetup.ensure_actions()
	_apply_device_profile()

	GameState.region_id = _choose_region()
	region = GameState.region()
	if region.is_empty():
		push_error("No region found in res://content/regions")
		return

	_setup_environment()
	add_child(CityBuilder.build(region.get("city", {})))

	dynamic_root = Node3D.new()
	dynamic_root.name = "Dynamic"
	add_child(dynamic_root)
	npc_root = Node3D.new()
	npc_root.name = "NPCs"
	add_child(npc_root)

	camera_rig = CameraRigScript.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	player = PlayerScript.new()
	player.name = "Player"
	player.camera_rig = camera_rig
	add_child(player)
	camera_rig.target = player

	hud = HudScript.new()
	hud.name = "HUD"
	hud.player = player
	add_child(hud)

	GameState.reset_for_region()
	spawn_region_state()
	_spawn_npcs()
	_place_player_at_start()


func _choose_region() -> String:
	# A region can be picked from the command line: godot -- --region=bangkok
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--region="):
			return arg.trim_prefix("--region=")
	if Content.regions.has(DEFAULT_REGION):
		return DEFAULT_REGION
	return String(Content.regions.keys()[0]) if Content.regions.size() > 0 else ""


## Lighter settings on phones and in the browser; full settings on desktop.
func _apply_device_profile() -> void:
	var low_end := OS.has_feature("mobile") or OS.has_feature("web")
	Engine.max_fps = 30 if low_end else 60
	set_meta("shadows", not low_end)


func _setup_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("5d93c9")
	sky_material.sky_horizon_color = Color("cfe0ee")
	sky_material.ground_bottom_color = Color("6b7a6a")
	sky_material.ground_horizon_color = Color("cfe0ee")
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("aab8c8")
	env.ambient_light_energy = 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# No fog: it washes out the flat colors and costs fill rate on low-end devices.
	env.fog_enabled = false
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 0.75
	sun.shadow_enabled = get_meta("shadows", true)
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)


# --- Spawning ---------------------------------------------------------------------------

## (Re)creates every item and vehicle exactly as the region defines them.
func spawn_region_state() -> void:
	for child in dynamic_root.get_children():
		dynamic_root.remove_child(child)
		child.queue_free()
	_respawn_queue.clear()
	_dynamic_counter = 0
	var spawns: Dictionary = region.get("spawns", {})
	var item_spawns: Array = spawns.get("items", [])
	for i in item_spawns.size():
		_spawn_from_entry(item_spawns[i], i)
	var vehicle_spawns: Array = spawns.get("vehicles", [])
	for i in vehicle_spawns.size():
		var entry: Dictionary = vehicle_spawns[i]
		spawn_vehicle(String(entry.get("vehicle", "")), Content.vec3(entry.get("pos")), deg_to_rad(float(entry.get("rot", 0))), "vehicle:%d" % i)


func _spawn_from_entry(entry: Dictionary, index: int) -> Node3D:
	var node := spawn_item(String(entry.get("item", "")), Content.vec3(entry.get("pos")), "spawn:%d" % index, deg_to_rad(float(entry.get("rot", 0))))
	if node:
		node.respawn = bool(entry.get("respawn", false))
		node.spawn_data = entry
		node.set_meta("spawn_index", index)
	return node


func spawn_item(item_id: String, pos: Vector3, key: String, rot_y := 0.0) -> Node3D:
	var def: Dictionary = Content.items.get(item_id, {})
	if def.is_empty():
		push_warning("Unknown item '%s'" % item_id)
		return null
	var node: Node3D = WorldItemScript.new()
	node.setup(item_id, def, key)
	node.position = pos
	node.rotation.y = rot_y
	dynamic_root.add_child(node)
	return node


func spawn_dropped_item(item_id: String, pos: Vector3, rot_y := 0.0) -> Node3D:
	_dynamic_counter += 1
	return spawn_item(item_id, pos, "dyn:%d" % _dynamic_counter, rot_y)


func spawn_vehicle(vehicle_id: String, pos: Vector3, rot_y: float, key: String) -> Node3D:
	var def: Dictionary = Content.vehicles.get(vehicle_id, {})
	if def.is_empty():
		push_warning("Unknown vehicle '%s'" % vehicle_id)
		return null
	var node: CharacterBody3D = VehicleScript.new()
	node.setup(vehicle_id, def, key)
	node.position = pos
	node.rotation.y = rot_y
	dynamic_root.add_child(node)
	return node


## Called when the player picks something up.
func remove_item(node: Node3D) -> void:
	if node.respawn:
		_respawn_queue.append({"key": node.key, "spawn": node.spawn_data, "index": node.get_meta("spawn_index", 0), "time": RESPAWN_SECONDS})
	dynamic_root.remove_child(node)
	node.queue_free()


func _process(delta: float) -> void:
	for i in range(_respawn_queue.size() - 1, -1, -1):
		var entry := _respawn_queue[i]
		entry["time"] = float(entry["time"]) - delta
		if entry["time"] <= 0.0:
			_respawn_queue.remove_at(i)
			if _find_by_key(entry["key"]) == null:
				_spawn_from_entry(entry["spawn"], int(entry["index"]))


func _find_by_key(key: String) -> Node3D:
	for child in dynamic_root.get_children():
		if String(child.get("key")) == key:
			return child
	return null


func _spawn_npcs() -> void:
	var cfg: Dictionary = region.get("city", {})
	var blocks_x := int(cfg.get("blocks_x", 3))
	var blocks_z := int(cfg.get("blocks_z", 3))
	var block := float(cfg.get("block_size", 40.0))
	var road := float(cfg.get("road_width", 12.0))
	var walk := float(cfg.get("sidewalk_width", 3.0))
	var cell := block + road
	var colors: Array = region.get("npc_colors", ["blue"])
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 1)) + 7
	for n in int(region.get("npc_count", 20)):
		var bx := rng.randi_range(0, blocks_x - 1)
		var bz := rng.randi_range(0, blocks_z - 1)
		var lane := rng.randf_range(0.6, walk - 0.6)
		var x0 := bx * cell + road * 0.5 + lane
		var z0 := bz * cell + road * 0.5 + lane
		var x1 := (bx + 1) * cell - road * 0.5 - lane
		var z1 := (bz + 1) * cell - road * 0.5 - lane
		var points: Array[Vector3] = [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]
		var npc: Node3D = NpcScript.new()
		npc.setup(points, rng.randi_range(0, 3), rng.randf_range(1.1, 1.8), String(colors[rng.randi() % colors.size()]), 1 if rng.randf() < 0.5 else -1)
		npc_root.add_child(npc)


func _place_player_at_start() -> void:
	var start: Dictionary = region.get("spawns", {}).get("player", {})
	player.global_position = Content.vec3(start.get("pos", [0, 0, 0]))
	var angle := deg_to_rad(float(start.get("rot", 0)))
	player.set_facing(angle)
	camera_rig.yaw = angle
	camera_rig.snap_to_target()


# --- Save / load ------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("save_game"):
		save_game()
	elif event.is_action_pressed("load_game"):
		load_game()


func build_save_data() -> Dictionary:
	var removed: Array[String] = []
	var spawn_count: int = region.get("spawns", {}).get("items", []).size()
	var item_spawns: Array = region.get("spawns", {}).get("items", [])
	for i in spawn_count:
		var spawn_key := "spawn:%d" % i
		# Respawning spawns (like parcel boxes) come back by themselves, so skip them.
		if _find_by_key(spawn_key) == null and not bool(item_spawns[i].get("respawn", false)):
			removed.append(spawn_key)
	var added: Array[Dictionary] = []
	var vehicle_states: Dictionary = {}
	for child in dynamic_root.get_children():
		if child.is_in_group("world_item") and String(child.key).begins_with("dyn:"):
			added.append({"item": child.item_id, "pos": _vec_to_array(child.position), "rot": rad_to_deg(child.rotation.y)})
		elif child.is_in_group("vehicle"):
			vehicle_states[child.key] = {"pos": _vec_to_array(child.global_position), "rot": rad_to_deg(child.rotation.y)}
	return {
		"version": GameState.SAVE_VERSION,
		"region": GameState.region_id,
		"saved_at": Time.get_datetime_string_from_system(true),
		"player": {"pos": _vec_to_array(player.global_position), "rot": rad_to_deg(player.facing())},
		"stats": GameState.stats_to_dict(),
		"world": {"removed": removed, "added": added, "vehicles": vehicle_states},
	}


func save_game() -> bool:
	if player.vehicle:
		player.exit_vehicle()
	var ok := GameState.write_save(build_save_data())
	GameState.notify(Content.t("saved") if ok else "Save failed")
	return ok


func load_game() -> bool:
	var data := GameState.read_save()
	if data.is_empty():
		GameState.notify(Content.t("no_save"))
		return false
	if String(data.get("region", "")) != GameState.region_id:
		push_warning("Save belongs to region '%s'" % data.get("region"))
	if player.vehicle:
		player.exit_vehicle()

	spawn_region_state()
	var world: Dictionary = data.get("world", {})
	for spawn_key in world.get("removed", []):
		var node := _find_by_key(String(spawn_key))
		if node:
			dynamic_root.remove_child(node)
			node.queue_free()
	for entry in world.get("added", []):
		spawn_dropped_item(String(entry.get("item", "")), Content.vec3(entry.get("pos")), deg_to_rad(float(entry.get("rot", 0))))
	var vehicle_states: Dictionary = world.get("vehicles", {})
	for vehicle_key in vehicle_states:
		var vehicle := _find_by_key(String(vehicle_key))
		if vehicle:
			vehicle.global_position = Content.vec3(vehicle_states[vehicle_key].get("pos"))
			vehicle.rotation.y = deg_to_rad(float(vehicle_states[vehicle_key].get("rot", 0)))

	var player_data: Dictionary = data.get("player", {})
	player.global_position = Content.vec3(player_data.get("pos", [0, 0, 0]))
	player.velocity = Vector3.ZERO
	player.set_facing(deg_to_rad(float(player_data.get("rot", 0))))
	camera_rig.yaw = player.facing()
	camera_rig.snap_to_target()
	GameState.stats_from_dict(data.get("stats", {}))
	GameState.notify(Content.t("loaded"))
	return true


static func _vec_to_array(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]
