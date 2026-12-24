extends RefCounted
## The parts of the game that hang on the world and are not built into core/main.gd. Each is
## one script, a Node, and one line in ALL. main.gd starts them in this order once everything
## else stands, and other scripts find one as `world.systems["name"]`.
##
##   func setup(world: Node) -> void     what it needs is on the world (player, hud, touch...)
##   func save() -> Dictionary           optional: what of it is kept. {} is not written.
##   func restore(data: Dictionary)      optional: always called on a load, {} if none was kept
##   func may_save() -> bool             optional: false while a save made now would be no use
##                                       (halfway up a wall, in the middle of a mission)
##
## A system that moves the player adds itself to `player.movers`, one that has a button on a
## touch screen adds it to `touch.buttons`.

const ALL := {
	"scenarios": "res://core/scenarios.gd",
	"reactions": "res://core/reactions.gd",
	"emergency": "res://core/emergency.gd",
	"events": "res://core/random_events.gd",
	"gangs": "res://core/gangs.gd",
	"car_trade": "res://core/car_trade.gd",
	"taxi_ride": "res://core/taxi_ride.gd",
	"saving": "res://core/saving.gd",
	"pad_look": "res://core/pad_look.gd",
	"menu": "res://core/menu.gd",
	"climbing": "res://core/climbing.gd",
	"cockpit": "res://core/cockpit.gd",
	"stealth": "res://core/stealth.gd",
	"diving": "res://core/diving.gd",
	"sea_floor": "res://core/sea_floor.gd",
	"skills": "res://core/skills.gd",
	"radio": "res://core/radio.gd",
	"shots": "res://core/shots.gd",
	"gunplay": "res://core/gunplay.gd",
	"cover": "res://core/cover.gd",
	"weapon_rack": "res://core/weapon_rack.gd",
	"gun_store": "res://core/gun_store.gd",
	"interiors": "res://core/interiors.gd",
	"missions": "res://core/missions.gd",
	"businesses": "res://core/businesses.gd",
	"robbery": "res://core/robbery.gd",
	"cash_van": "res://core/cash_van.gd",
	"market": "res://core/market.gd",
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
