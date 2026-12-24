extends RefCounted
## Someone new on the street, for whoever needs one (a swimmer, a medic, a thief): not one
## of the people who live here, so gone again once they are on their way and nobody can see
## them (Person.backup). Dressed from the region's colours unless `look` says otherwise.

const PersonScript := preload("res://core/person.gd")


static func make(world: Node, under: Node, dice: RandomNumberGenerator, at: Vector3, role := &"pedestrian", look := {}) -> Node3D:
	var colors: Array = world.region.get("npc_colors", ["blue"])
	var skins: Array = world.region.get("npc_skins", ["skin"])
	var person: Node3D = PersonScript.new()
	var theirs := {"shirt": String(colors[dice.randi() % colors.size()]), "skin": String(skins[dice.randi() % skins.size()]),
			"speed": dice.randf_range(1.1, 1.7), "lane": dice.randf_range(1.0, 2.2)}
	person.setup(role, world.region.get("city", {}), Vector2i.ZERO, 0, 1 if dice.randf() < 0.5 else -1, theirs.merged(look, true))
	person.backup = true
	under.add_child(person)
	person.position = at
	person._back_to_walking()
	return person
