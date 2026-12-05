extends Node
## Captures screenshots for docs/PRs. Needs a real renderer (not --headless):
##   godot --path . res://tests/screenshot.tscn -- --out=/tmp/shots
var _out := "user://screenshots"

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out + "/" + name + ".png")
	print("saved ", name)

func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	var player = main.player
	var rig = main.camera_rig
	for i in 30: await get_tree().process_frame
	# 1: start position, looking down the street toward the bakso cart.
	rig.yaw = 0.0
	rig.pitch = -0.25
	for i in 30: await get_tree().process_frame
	await _shot("01_start")
	# 2: at the bakso cart with the buy prompt.
	player.global_position = Vector3(5.6, 0, 17.5)
	player.set_facing(deg_to_rad(-60))
	rig.yaw = deg_to_rad(-120)
	rig.pitch = -0.3
	rig.snap_to_target()
	for i in 20: await get_tree().physics_frame
	await _shot("02_bakso_cart")
	# 3: riding the scooter.
	var scooter
	for v in get_tree().get_nodes_in_group("vehicle"):
		if v.vehicle_id == "base.scooter": scooter = v
	player.global_position = scooter.global_position + Vector3(-1, 0, 0)
	player.enter_vehicle(scooter)
	Input.action_press("move_forward")
	for i in 70: await get_tree().physics_frame
	Input.action_release("move_forward")
	for i in 10: await get_tree().physics_frame
	await _shot("03_riding")
	# 4: overview from above with a free camera.
	player.exit_vehicle()
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.global_position = Vector3(-30, 55, -30)
	cam.look_at(Vector3(60, 0, 60))
	cam.far = 400.0
	cam.make_current()
	for i in 10: await get_tree().process_frame
	await _shot("04_overview")
	get_tree().quit()
