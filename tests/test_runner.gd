extends Node
## Headless smoke test. Run with:
##   godot --headless --path . res://tests/test_runner.tscn
## Exits with code 0 when everything passes, 1 otherwise.

var _failures := 0
var _main: Node


func _ready() -> void:
	_run.call_deferred()


func check(condition: bool, label: String) -> void:
	if condition:
		print("  PASS  ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)


func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _run() -> void:
	print("== Content ==")
	check(Content.errors.is_empty(), "content loads without errors %s" % [Content.errors])
	check(Content.items.size() >= 9, "items loaded (%d)" % Content.items.size())
	check(Content.vehicles.size() >= 2, "vehicles loaded (%d)" % Content.vehicles.size())
	check(Content.regions.has("jakarta"), "jakarta region present")

	print("== World ==")
	_main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(_main)
	await frames(60)
	var player: CharacterBody3D = _main.player
	check(GameState.format_money(300) == "Rp 48.000", "money formats in region currency (%s)" % GameState.format_money(300))
	check(player.is_on_floor(), "player stands on the ground (y=%.2f)" % player.global_position.y)
	check(get_tree().get_nodes_in_group("npc").size() == 24, "24 pedestrians spawned")
	check(get_tree().get_nodes_in_group("vehicle").size() == 2, "2 vehicles spawned")

	print("== Pick up & deliver ==")
	var box := _first_item("base.parcel_box")
	player.global_position = box.global_position + Vector3(-1.0, 0, 0)
	player.update_focus()
	check(player.focus == box, "parcel box is the focused interactable")
	player.focus.interact(player)
	check("base.parcel_box" in GameState.inventory, "parcel box is in the inventory")
	var money_before := GameState.money
	var dropoff := _first_item("base.delivery_point")
	player.global_position = dropoff.global_position + Vector3(-1.0, 0, 0)
	player.update_focus()
	check(player.focus == dropoff, "delivery point is focused")
	player.focus.interact(player)
	check(GameState.money == money_before + 80, "delivery paid 80 credits")
	check(not "base.parcel_box" in GameState.inventory, "parcel left the inventory")

	print("== Buy & eat ==")
	var cart := _first_item("jakarta.gerobak_bakso")
	player.global_position = cart.global_position + Vector3(-1.4, 0, 0)
	player.update_focus()
	check(player.focus == cart, "bakso cart is focused")
	money_before = GameState.money
	player.focus.interact(player)
	check("jakarta.bakso" in GameState.inventory, "bought bakso")
	check(GameState.money == money_before - 100, "bakso cost 100 credits")
	GameState.drain_energy(60.0)
	GameState.select_slot(GameState.inventory.find("jakarta.bakso"))
	player.use_selected()
	check(is_equal_approx(GameState.energy, 80.0), "eating restored 40 energy (%.1f)" % GameState.energy)

	print("== Drive ==")
	var scooter := _first_vehicle("base.scooter")
	var scooter_start := scooter.global_position
	player.global_position = scooter.global_position + Vector3(-1.0, 0, 0)
	player.update_focus()
	check(player.focus == scooter, "scooter is focused")
	player.focus.interact(player)
	check(player.vehicle == scooter, "player rides the scooter")
	Input.action_press("move_forward")
	await frames(120)
	Input.action_release("move_forward")
	var travelled := scooter.global_position.distance_to(scooter_start)
	check(travelled > 8.0, "scooter drove forward (%.1f m)" % travelled)
	player.exit_vehicle()
	check(player.vehicle == null and player.visible, "player got off")

	print("== Drop, save & load ==")
	var bottle := _first_item("base.water_bottle")
	player.global_position = bottle.global_position + Vector3(-1.0, -bottle.global_position.y, 0)
	player.update_focus()
	check(player.focus == bottle, "water bottle is focused")
	player.focus.interact(player)
	GameState.select_slot(GameState.inventory.find("base.water_bottle"))
	player.drop_selected()
	await frames(5)
	var dropped_count := _count_dynamic_items()
	check(dropped_count == 1, "dropped bottle exists in the world")
	var saved_pos := player.global_position
	var saved_money := GameState.money
	check(_main.save_game(), "game saved")
	var save_data := GameState.read_save()
	check(save_data.get("world", {}).get("removed", []).size() == 1, "save records the picked-up bottle spawn")
	check(save_data.get("world", {}).get("added", []).size() == 1, "save records the dropped bottle")
	check(FileAccess.get_file_as_string(GameState.SAVE_PATH).length() < 4000, "save file is small (%d bytes)" % FileAccess.get_file_as_string(GameState.SAVE_PATH).length())

	player.global_position = Vector3(100, 0, 100)
	GameState.earn(9999)
	GameState.inventory.clear()
	check(_main.load_game(), "game loaded")
	await frames(5)
	check(player.global_position.distance_to(saved_pos) < 0.1, "player position restored")
	check(GameState.money == saved_money, "money restored")
	check(_count_dynamic_items() == 1, "dropped bottle restored")
	check(_first_item("base.water_bottle", true) == null, "picked-up bottle stays gone")
	check(_first_vehicle("base.scooter").global_position.distance_to(scooter_start) > 8.0, "scooter stays where it was parked")

	await frames(60)
	print("")
	if _failures == 0:
		print("ALL TESTS PASSED")
	else:
		printerr("%d TEST(S) FAILED" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _first_item(item_id: String, spawned_only := false) -> Node3D:
	for node in get_tree().get_nodes_in_group("world_item"):
		if node.is_queued_for_deletion() or node.item_id != item_id:
			continue
		if spawned_only and not String(node.key).begins_with("spawn:"):
			continue
		return node
	return null


func _first_vehicle(vehicle_id: String) -> Node3D:
	for node in get_tree().get_nodes_in_group("vehicle"):
		if not node.is_queued_for_deletion() and node.vehicle_id == vehicle_id:
			return node
	return null


func _count_dynamic_items() -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group("world_item"):
		if not node.is_queued_for_deletion() and String(node.key).begins_with("dyn:"):
			count += 1
	return count
