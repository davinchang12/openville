extends RefCounted
## Saved games (core/save_file.gd, core/saving.gd): older ones brought up to date, broken ones
## that take nothing down with them, slots, and the game keeping itself when it is safe to.

const SaveFile := preload("res://core/save_file.gd")
const Saving := preload("res://core/saving.gd")

## Where the player waits: by the road, not in it. Somebody a car has thrown is in the air.
const PAVEMENT := Vector3(7.5, 0.15, 25)

var _t: Node
var _world: Node
var _saving: Node


func run(t: Node) -> void:
	_t = t
	var folder := SaveFile.folder
	var kept_at := GameState.save_path
	SaveFile.folder = "user://saves/kept_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(SaveFile.folder)
	_world = await t.world()
	_saving = _world.systems["saving"]
	GameState.save_path = SaveFile.path(1)
	_old_ones()
	_broken_ones()
	await _slots()
	await _straight_from_the_title()
	await _by_itself()
	await _at_the_wheel()
	_wanted()
	for slot in SaveFile.SLOTS + 1:
		SaveFile.remove(SaveFile.path(slot))
	DirAccess.remove_absolute(SaveFile.folder)
	SaveFile.folder = folder
	GameState.save_path = kept_at


func _put(text: String, slot := 1) -> void:
	var file := FileAccess.open(SaveFile.path(slot), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _bottle() -> Node3D:
	for item: Node in _t.get_tree().get_nodes_in_group("world_item"):
		if item.item_id == "base.water_bottle" and String(item.key).begins_with("spawn:"):
			return item
	return null


## Word for word what version 1 wrote, after a bottle was drunk and the scooter moved.
const FROM_1 := """{"version": 1, "region": "bayport", "saved_at": "2026-11-02T10:00:00", "player": {"pos": [4.0, 0.2, 30.0], "rot": 90.0},
	"stats": {"money": 321, "energy": 70.0, "health": 100.0, "carrying": "", "outfit": "", "wardrobe": ["blue"]}, "time_of_day": 9.5, "day": 3,
	"world": {"removed": ["spawn:6"], "added": [], "vehicles": {"vehicle:0": {"pos": [12.0, 0.0, 30.0], "rot": 0.0, "fuel": 3.0}}}, "job": {}, "waypoint": []}"""


func _old_ones() -> void:
	_t.check(_bottle() != null, "a new game has the bottle by the bench")
	_put(FROM_1)
	_t.check(_world.load_game() and _bottle() == null and GameState.money == 321 and _world.day_night.day == 3, "a save of version 1 is played on: the bottle you drank then is gone, your money is there")
	_t.check(_world._find_by_key("vehicle:0").global_position.distance_to(Vector3(12, 0, 30)) < 1.0, "and the scooter is where you left it")
	_t.check(_world.save_game() and int(JSON.parse_string(FileAccess.get_file_as_string(SaveFile.path(1)))["version"]) == SaveFile.VERSION, "saved again it is one of this version")
	var region := GameState.region()
	var moved: Array = region["spawns"]["items"].duplicate()
	region["spawns"]["items"].push_front({"item": "base.bench", "pos": [9.0, 0.0, 44.0]})
	_world.load_game()
	_t.check(_bottle() == null, "with something new put first in the region's list, it is still the bottle that is gone")
	region["spawns"]["items"] = moved
	var keys := {}
	for region_id: String in Content.regions:
		var spawns: Dictionary = Content.regions[region_id].get("spawns", {})
		var listed: Array = spawns.get("items", []) + spawns.get("vehicles", [])
		keys.clear()
		for entry: Dictionary in listed:
			keys[_world.spawn_key(entry)] = true
		_t.check(keys.size() == listed.size(), "in %s every spawn has a key of its own (%d)" % [region_id, keys.size()])


func _broken_ones() -> void:
	var before: int = GameState.money
	var played := []
	for text: String in ["", "{", "null", "[1, 2]", "\"save\"", "{\"version\": 2}", "{\"version\": \"two\"}", "{\"version\": 2, \"region\": 4, \"player\": {\"pos\": [1, 2, 3]}}",
			"{\"version\": 2, \"region\": \"bayport\", \"player\": {\"pos\": [1, \"b\", 3]}}", "{\"version\": 2, \"region\": \"bayport\", \"player\": {\"pos\": [1, 2]}}"]:
		DirAccess.remove_absolute(SaveFile.path(1) + ".old")
		_put(text)
		if _world.load_game() or SaveFile.read(SaveFile.path(1))["state"] != "broken" or Saving.card(1)["state"] != "broken":
			played.append(text)
	_t.check(played.is_empty() and GameState.money == before, "what is no save at all is said to be broken, and the game you are in goes on %s" % [played])
	_put("""{"version": 2, "region": "bayport", "saved_at": 5, "player": {"pos": [7.5, 0.15, 25], "rot": "north", "in": "vehicle:99"}, "stats": "lots",
		"world": {"removed": 5, "added": [3, {"item": "no.such", "pos": [0, 0, 0]}, {"item": "base.bench"}], "vehicles": {"vehicle:0": 7, "vehicle:1": {"pos": [1, 2]}, "taken:4": {"pos": [1, 0, 2]}}},
		"job": {"from": 1}, "wanted": {"stars": "many", "looks": 3}, "systems": {"saving": 4}, "waypoint": ["a", "b", "c"], "time_of_day": "noon", "day": null}""")
	_t.check(_world.load_game() and _world.player.global_position.distance_to(PAVEMENT) < 0.5 and _world.wanted.stars == 0, "with only parts of it spoiled, the rest is played")
	_put("{\"version\": %d, \"region\": \"bayport\", \"player\": {\"pos\": [1, 2, 3]}}" % (SaveFile.VERSION + 1))
	_t.check(not _world.load_game() and Saving.card(1)["state"] == "newer" and FileAccess.file_exists(SaveFile.path(1)), "one from a newer game is not played, and left as it is")
	GameState.money = 77
	_world.save_game()
	GameState.money = 88
	_world.save_game()
	var whole := FileAccess.get_file_as_string(SaveFile.path(1))
	_put(whole.left(whole.length() / 2))
	_t.check(_world.load_game() and GameState.money == 77, "one cut off halfway through: the one before it is played")


func _slots() -> void:
	for slot in SaveFile.SLOTS + 1:
		SaveFile.remove(SaveFile.path(slot))
	_t.check(Saving.latest() == -1 and Saving.free_slot() == 1, "with nothing saved every slot is free")
	_saving.start_new(1)
	GameState.money = 1000
	_saving.played = 3700.0
	var picture := Image.create_empty(32, 18, false, Image.FORMAT_RGB8)
	_t.check(_saving.save_in(1, picture) and FileAccess.file_exists(Saving.card(1)["picture"]), "a save has a picture beside it")
	_t.check(Saving.card(1)["played"] == 3700.0 and String(Saving.card(1)["place"]).contains(Content.display_name(GameState.region())), "and how long you have played, and where (%s)" % Saving.card(1)["place"])
	_saving.start_new(Saving.free_slot())
	_t.check(_saving.slot == 2 and GameState.money != 1000 and _saving.played == 0.0 and _bottle() != null, "a new game goes in the next slot and starts from nothing")
	_world.save_game()
	_t.check(_saving.load_from(1) and GameState.money == 1000 and _saving.played == 3700.0, "the first is still what it was")
	GameState.money = 2000
	_t.check(_saving.keep() and not FileAccess.file_exists(SaveFile.path(3)), "what the game keeps by itself takes no slot")
	_saving.load_from(2)
	_t.check(_saving.load_from(SaveFile.AUTO) and GameState.money == 2000 and _saving.slot == 1, "and carrying on from it is carrying on with the game it is of")
	_saving.start_new(3)
	_t.check(_saving.load_from(1) and GameState.money == 2000, "a new game loses nothing of the last one: what only the game had kept is in its own slot")
	await _t.frames(2)


## Whoever starts from the title a start opens with goes into what the start laid out: it is not
## laid out a second time, and is the same as if it were.
func _straight_from_the_title() -> void:
	_saving.start_new(3)
	var anew := _laid_out()
	var car: Variant = _world.dynamic_root.get_children().filter(func(one: Node) -> bool: return one.is_in_group("vehicle"))[0]
	await _t.frames(60)
	_world.untouched = _world.laid_out()
	_saving.start_new(3)
	_t.check(is_instance_valid(car) and car.is_inside_tree() and _world.untouched.is_empty(), "a new game from the title a start opens with goes into what is laid out already")
	var kept := _laid_out()
	var moved := anew.keys().filter(func(key: String) -> bool: return not kept.has(key) or kept[key][0] != anew[key][0] or (kept[key][1] as Vector2).distance_to(anew[key][1]) > 0.1)
	_t.check(kept.size() == anew.size() and anew.size() > 50 and moved.is_empty(), "and all is there, and where it is when it is laid out anew (%d things %s)" % [kept.size(), moved])
	_world.untouched = _world.laid_out()
	car.global_position.x += 1.0
	_saving.start_new(3)
	_t.check(_laid_out() == anew, "after one was pushed under the title everything is laid out anew")
	_world.untouched = _world.laid_out()
	var gone: Node3D = _world.dynamic_root.get_children().filter(func(one: Node) -> bool: return one.is_in_group("vehicle"))[0]
	_world.dynamic_root.remove_child(gone)
	_world.spawn_vehicle(gone.vehicle_id, gone.home.origin, 0.0, "taken:1")
	gone.queue_free()
	_saving.start_new(3)
	_t.check(_laid_out() == anew, "and so it is after one drove off and another came for it")
	_saving.load_from(1)


## What is laid out in the world: what it is known by -> [what it is, where].
func _laid_out() -> Dictionary:
	var out := {}
	for child: Node3D in _world.dynamic_root.get_children():
		out[str(child.get("key"))] = ["%s %s" % [child.get("vehicle_id"), child.get("item_id")], Vector2(child.global_position.x, child.global_position.z)]
	return out


func _by_itself() -> void:
	var player: CharacterBody3D = _world.player
	SaveFile.remove(SaveFile.path(SaveFile.AUTO))
	_world.wanted.clear()
	player.global_position = PAVEMENT
	await _t.frames(30)
	var said := {"standing": _saving.trouble()}
	player.global_position.y = 12.0
	player.velocity = Vector3.ZERO
	await _t.frames(3)
	said["falling"] = _saving.trouble()
	_saving.by_itself = true
	_saving._left = 0.0
	await _t.get_tree().process_frame
	await _t.get_tree().process_frame
	var kept_falling := SaveFile.exists(SaveFile.path(SaveFile.AUTO))
	player.global_position = PAVEMENT
	await _t.frames(30)
	_world.wanted.restore({"stars": 2, "heat": 3.0, "seen_at": [40, 0, 40]})
	said["chased"] = _saving.trouble()
	_world.wanted.clear()
	var sea := Vector3(_world.world_gen.city_rect.end.x, 0.0, 60.0)
	while _world.water.over_ground(sea.x, sea.z) < 3.0:
		sea.x += 5.0
	player.global_position = sea
	await _t.frames(60)
	said["at sea"] = _saving.trouble()
	player.global_position = PAVEMENT
	await _t.frames(60)
	_t.check(said == {"standing": "", "falling": "air", "chased": "chase", "at sea": "water"}, "the game knows when a save would be a poor one %s" % said)
	_saving._left = 0.0
	for i in 4:  # (put together in one picture, written in the next)
		await _t.get_tree().process_frame
	_t.check(not kept_falling and SaveFile.exists(SaveFile.path(SaveFile.AUTO)) and _saving._left > 60.0, "it keeps itself once you are on your feet again, not in mid-air")
	_saving.by_itself = false


func _at_the_wheel() -> void:
	var player: CharacterBody3D = _world.player
	var car: Node3D = _t._first_vehicle("base.hatchback")
	player.enter_vehicle(car)
	await _t.frames(10)
	_t.check(_world.save_game() and player.vehicle == car, "saving at the wheel leaves you there")
	player.exit_vehicle()
	player.global_position = PAVEMENT
	_world.load_game()
	await _t.frames(10)
	_t.check(player.vehicle != null and player.vehicle.vehicle_id == "base.hatchback" and _world.camera_rig.target == player.vehicle, "and so does loading it")
	player.exit_vehicle()


func _wanted() -> void:
	var wanted: Node = _world.wanted
	wanted.restore({"stars": 3, "heat": 5.5, "seen_at": [40, 0, 40], "looks": {"shirt": "red", "ride": "base.hatchback", "paint": "blue", "going": "north"}})
	_world.save_game()
	wanted.clear()
	_world.load_game()
	_t.check(wanted.stars == 3 and is_equal_approx(wanted.heat, 5.5) and wanted.last_seen.distance_to(Vector3(40, 0, 40)) < 0.2 and wanted.description.ride == "base.hatchback" and wanted.description.paint == "blue",
			"a load is no way out of a chase: they want you as badly as before, and know what they knew")
	wanted.clear()
