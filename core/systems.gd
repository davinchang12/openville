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
	"wildlife": "res://core/wildlife.gd",
	"scenarios": "res://core/scenarios.gd",
	"reactions": "res://core/reactions.gd",
	"emergency": "res://core/emergency.gd",
	"events": "res://core/random_events.gd",
	"aftermath": "res://core/aftermath.gd",
	"gangs": "res://core/gangs.gd",
	"car_trade": "res://core/car_trade.gd",
	"taxi_ride": "res://core/taxi_ride.gd",
	"railway": "res://core/railway.gd",
	"buses": "res://core/buses.gd",
	"transit": "res://core/transit.gd",
	"parked": "res://core/parked.gd",
	"population": "res://core/population.gd",
	"district_name": "res://core/district_name.gd",
	"old_places": "res://core/old_places.gd",
	"saving": "res://core/saving.gd",
	"pad_look": "res://core/pad_look.gd",
	"menu": "res://core/menu.gd",
	"made_ready": "res://core/made_ready.gd",
	"up_close": "res://core/up_close.gd",
	"climbing": "res://core/climbing.gd",
	"cockpit": "res://core/cockpit.gd",
	"stealth": "res://core/stealth.gd",
	"diving": "res://core/diving.gd",
	"harbour": "res://core/harbour.gd",
	"sea_floor": "res://core/sea_floor.gd",
	"sea_traffic": "res://core/sea_traffic.gd",
	"sea_life": "res://core/sea_life.gd",
	"sea_sites": "res://core/sea_sites.gd",
	"salvage": "res://core/salvage.gd",
	"wakes": "res://core/wakes.gd",
	"skills": "res://core/skills.gd",
	"going_down": "res://core/going_down.gd",
	"radio": "res://core/radio.gd",
	"response": "res://core/response.gd",
	"airfield": "res://core/airfield.gd",
	"hunters": "res://core/hunters.gd",
	"zones": "res://core/zones.gd",
	"parachute": "res://core/parachute.gd",
	"helipads": "res://core/helipads.gd",
	"paint_shop": "res://core/paint_shop.gd",
	"impound": "res://core/impound.gd",
	"shots": "res://core/shots.gd",
	"shooting_range": "res://core/shooting_range.gd",
	"gunplay": "res://core/gunplay.gd",
	"cover": "res://core/cover.gd",
	"brawl": "res://core/brawl.gd",
	"company": "res://core/company.gd",
	"weapon_rack": "res://core/weapon_rack.gd",
	"gun_store": "res://core/gun_store.gd",
	"hunting": "res://core/hunting.gd",
	"interiors": "res://core/interiors.gd",
	"missions": "res://core/missions.gd",
	"leads": "res://core/leads.gd",
	"street_talk": "res://core/street_talk.gd",
	"lead_ride": "res://core/lead_ride.gd",
	"stunt_jumps": "res://core/stunt_jumps.gd",  # (the races go round its ramps)
	"races": "res://core/races.gd",
	"pastimes": "res://core/pastimes.gd",
	"finds": "res://core/finds.gd",
	"completion": "res://core/completion.gd",
	"flight_school": "res://core/flight_school.gd",
	"businesses": "res://core/businesses.gd",
	"rooms": "res://core/rooms.gd",
	"clothes": "res://core/clothes.gd",
	"indoors": "res://core/indoors.gd",
	"robbery": "res://core/robbery.gd",
	"cash_van": "res://core/cash_van.gd",
	"market": "res://core/market.gd",
	"in_turns": "res://core/in_turns.gd",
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
