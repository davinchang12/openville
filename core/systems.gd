extends RefCounted
## The parts of the game that hang on the world and are not built into core/main.gd. Each is
## one script, a Node, and one line in ALL. main.gd starts them in this order once everything
## else stands, and other scripts find one as `world.systems["name"]`.
##
##   func setup(world: Node) -> void     what it needs is on the world (player, hud, touch...)
##   func save() -> Dictionary           optional: what of it is kept. {} is not written.
##   func restore(data: Dictionary)      optional: always called on a load, {} if none was kept
##   func populate() -> void             optional: puts what it has in the world's dynamic_root
##                                       back there, when a load has emptied it (its own setup
##                                       does it the first time)
##   func busted(car: Node3D) -> String  optional: what an arrest costs you here, and what to
##                                       say of it ("": nothing); car: what you drove, or null
##   func may_save() -> bool             optional: false while a save made now would be no use
##                                       (halfway up a wall, in the middle of a mission)
##
## A system that moves the player adds itself to `player.movers`, one that has a button on a
## touch screen adds it to `touch.buttons`.

const ALL := {
	"saving": "res://core/saving.gd",
	"pad_look": "res://core/pad_look.gd",
	"menu": "res://core/menu.gd",
	"response": "res://core/response.gd",
	"zones": "res://core/zones.gd",
	"helipads": "res://core/helipads.gd",
	"paint_shop": "res://core/paint_shop.gd",
	"impound": "res://core/impound.gd",
	"shots": "res://core/shots.gd",
	"gunplay": "res://core/gunplay.gd",
	"cover": "res://core/cover.gd",
	"weapon_rack": "res://core/weapon_rack.gd",
	"gun_store": "res://core/gun_store.gd",
}


static func start(world: Node, all: Dictionary = ALL) -> Dictionary:
	var started := {}
	for name: String in all:
		var system: Node = load(all[name]).new()
		system.name = name.to_pascal_case()
		world.add_child(system)
		system.setup(world)
		started[name] = system
	return started


static func populate(systems: Dictionary) -> void:
	for system: Node in systems.values():
		if system.has_method("populate"):
			system.populate()


static func busted(systems: Dictionary, car: Node3D) -> Array[String]:
	var said: Array[String] = []
	for system: Node in systems.values():
		if system.has_method("busted"):
			var line: String = system.busted(car)
			if line != "":
				said.append(line)
	return said


static func save(systems: Dictionary) -> Dictionary:
	var kept := {}
	for name: String in systems:
		if systems[name].has_method("save"):
			var data: Dictionary = systems[name].save()
			if not data.is_empty():
				kept[name] = data
	return kept


static func restore(systems: Dictionary, kept: Dictionary) -> void:
	for name: String in systems:
		if systems[name].has_method("restore"):
			systems[name].restore(kept.get(name, {}))
