extends RefCounted
## What something found, jumped or finished brings, as the content says it:
##   "money"    credits
##   "skill"    {"driving": 80}: as much as so much practice (core/skills.gd)
##   "vehicle"  one that is yours, at your front door ("paint": in this colour)
## `give` hands it over and says it in a line.

const Places := preload("res://core/places.gd")


static func give(world: Node, what: Dictionary) -> String:
	var said: Array[String] = []
	var money := int(what.get("money", 0))
	if money > 0:
		GameState.earn(money)
		said.append(GameState.format_money(money))
	var skills: Dictionary = what.get("skill", {})
	for skill: String in skills:
		world.player.did.emit(StringName(skill), float(skills[skill]))
		said.append(Content.t("skill_" + skill))
	if what.has("vehicle") and Content.vehicles.has(what["vehicle"]):
		var door := Places.find(world, {"home": "front", "offset": [0, 0, 5.0]})
		if Places.known(door):
			var car: Node3D = world.spawn_taken_vehicle(what["vehicle"], door.origin + Vector3.UP * 0.1, door.basis.get_euler().y + PI * 0.5, String(what.get("paint", "")))
			car.yours = true
			said.append(Content.t("reward_vehicle", [Content.display_name(Content.vehicles[what["vehicle"]])]))
	return "  ".join(said)
