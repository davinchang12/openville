extends RefCounted
## Everything else in Bayport as it is played: that the missions find their places in a city
## whose streets come and go, how long their ways are, that who is needed is not taken off
## the street, and that gangs, events, ambulances and the police are where you are, in every
## district. (Each of them has a part of its own that plays in the three blocks it was
## written for.)

const Places := preload("res://core/places.gd")
const CityPlan := preload("res://core/city_plan.gd")
const Roadblock := preload("res://core/roadblock.gd")
const Lanes := preload("res://core/lanes.gd")

## No medal asks for more than this on average, by the way there (m/s): the first in the
## streets, for the first kilometre, where there are lights and something to do at each end;
## the second beyond it, on the open road.
const FAIR := Vector2(8.0, 15.0)

var _t: Node
var _main: Node
var _city: Node3D
var _plan: CityPlan
var _middles: Dictionary = {}


func run(t: Node) -> void:
	_t = t
	_main = await t.world()
	var small := _ways()
	var frame_then := await _frames_of_play()
	t.small_bayport(false)
	_main = await t.world()
	_city = _main.city
	_plan = _city.plan
	_middles = _city.lots.district_middles()
	_main.weather.forced = "clear"
	_names_of_the_story()
	_where_they_stand()
	_how_far(small)
	await _down_the_street()
	await _who_is_kept()
	await _whose_corner()
	await _in_every_district()
	await _on_the_beach()
	_across_every_street()
	await _across_an_avenue()
	await _between_the_towers()
	_out_of_town()
	await _shops_with_a_part()
	await _what_it_costs()
	_beside(frame_then, await _frames_of_play())
	await _played()


func _wake(systems: Array) -> void:
	for system: String in systems:
		_main.systems[system].process_mode = Node.PROCESS_MODE_INHERIT


## You, on a pavement in the middle of a district, and the street filled round you.
func _in(district: String, hour := 13.0) -> Vector3:
	var on := _plan.pavement(_middles[district])
	return await _at(Vector3(on.x, 0.2, on.y), hour)


func _at(at: Vector3, hour := 13.0) -> Vector3:
	_main.day_night.set_time(hour)
	_main.player.global_position = at
	_main.player.velocity = Vector3.ZERO
	_main.camera_rig.snap_to_target()
	_city.settle(at)
	await _t.frames(20)
	return _main.player.global_position


func _still_there(list: Array) -> Array:
	return list.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.is_queued_for_deletion())


# --- The story's places -----------------------------------------------------------------------

## Every {"shop": ...}, {"landmark": ...} and so on that the story's files say anywhere.
func _said(what: Variant, out: Array[Dictionary]) -> void:
	if what is Array:
		for one: Variant in what:
			_said(one, out)
	elif what is Dictionary:
		if ["shop", "counter", "landmark", "town", "pier", "home", "hall"].any(func(key: String) -> bool: return what.get(key) is String):
			out.append(what)
		for key: String in what:
			if key != "model":
				_said(what[key], out)


func _names_of_the_story() -> void:
	var said: Array[Dictionary] = []
	for files: Dictionary in [Content.missions, Content.people, Content.businesses]:
		for id: String in files:
			if id.begins_with("bayport."):
				_said(files[id], said)
	var unknown := {}
	var often := {}
	for where in said:
		if not Places.known(Places.find(_main, where)):
			unknown[str(where)] = true
		if where.has("shop"):
			var of_that_name: int = _main.jobs.shops.filter(func(shop: Dictionary) -> bool: return shop["name"] == where["shop"]).size()
			if of_that_name != 1:
				often[where["shop"]] = of_that_name
	_t.check(said.size() > 100 and unknown.is_empty(), "every place the story names is there (%d times one is named, unknown %s)" % [said.size(), unknown.keys()])
	_t.check(often.is_empty(), "and every shop it names there is one of (%s)" % often)
	# Where a taxi stops for them is in a street.
	var astray: Array = _main.jobs.shops.filter(func(shop: Dictionary) -> bool:
		return _plan.block_at(_plan.curbside(Vector2(shop["pos"].x, shop["pos"].z))) != Vector2i.MAX)
	_t.check(astray.is_empty(), "a taxi stops for each of %d shops in the street, not on its pavement (not for %s)" % [_main.jobs.shops.size(), astray.map(func(shop: Dictionary) -> String: return shop["name"]).slice(0, 5)])


## The cast on ground they can stand on, the cars on the road, none of them in a house.
func _where_they_stand() -> void:
	var wrong: Array[String] = []
	var looked := 0
	for def: Dictionary in Content.missions.values():
		if not String(def["id"]).begins_with("bayport."):
			continue
		var parts: Dictionary = def.get("cast", {}).merged(def.get("cars", {}))
		for name: String in parts:
			var where: Dictionary = parts[name].get("at", {})
			if where.is_empty() or where.has("who") or where.has("car"):
				continue
			looked += 1
			var at := Places.find(_main, where).origin
			var level := where.has("home") or where.has("hall") or where.has("counter") or where.has("pier")
			var on_street := _plan.block_at(Vector2(at.x, at.z)) == Vector2i.MAX
			if not level and _city.lots.inside_building(at):
				wrong.append("%s's %s is in a house" % [def["id"], name])
			elif where.get("road", false) and not on_street:
				wrong.append("%s's %s is not on the road" % [def["id"], name])
			elif not level and absf(at.y - Places.ground(_main, at)) > 0.3:
				wrong.append("%s's %s is %.1f m off the ground" % [def["id"], name, at.y - Places.ground(_main, at)])
	_t.check(looked > 40 and wrong.is_empty(), "the %d people and cars the story puts there stand on the pavement and on the road %s" % [looked, wrong])


## Mission -> metres from whoever gives it to its last step, by the way there.
func _ways() -> Dictionary:
	var out := {}
	for def: Dictionary in Content.missions.values():
		if not String(def["id"]).begins_with("bayport."):
			continue
		var parts: Dictionary = def.get("cast", {}).merged(def.get("cars", {}))
		var stops: Array[Vector3] = []
		var giver: Dictionary = Content.people.get(def.get("giver", ""), {})
		if giver.has("at"):
			stops.append(Places.find(_main, def.get("at", giver["at"])).origin)
		for step: Dictionary in def["steps"]:
			var who: Variant = step.get("who", step.get("car", ""))
			if who is Array:
				who = who[0]
			var theirs: Dictionary = parts.get(who, {}).get("at", {}) if not step.get("by_phone", false) else {}
			var where: Dictionary = step.get("to", step.get("at", theirs))
			if where.is_empty() or where.has("who") or where.has("car"):
				continue
			stops.append(Places.find(_main, where).origin)
		var metres := 0.0
		for k in range(1, stops.size()):
			metres += _by_road(stops[k - 1], stops[k])
		out[def["id"]] = metres
	return out


func _by_road(from: Vector3, to: Vector3) -> float:
	if Places.flat(from, to) < 40.0:
		return Places.flat(from, to)
	var line: PackedVector3Array = _main.lanes.route(_main.lanes.nearest_lane(from), from, to)
	var metres := 0.0
	for k in range(1, line.size()):
		metres += line[k - 1].distance_to(line[k])
	return maxf(metres, Places.flat(from, to))


func _how_far(small: Dictionary) -> void:
	var now := _ways()
	var unfair := {}
	for id: String in now:
		var under := 0.0
		for extra: Dictionary in Content.missions[id].get("extras", []):
			if extra["kind"] == "under":
				under = float(extra["seconds"])
		var takes: float = minf(now[id], 1000.0) / FAIR.x + maxf(0.0, now[id] - 1000.0) / FAIR.y
		print("COST way of %s: %.0f m, %.0f m when it was three blocks; %.0f s for a medal, %.0f s to get there" % [id, now[id], small[id], under, takes])
		if under > 0.0 and takes > under:
			unfair[id] = roundi(takes)
	_t.check(unfair.is_empty(), "there is time enough for every medal (seconds it takes to get there: %s)" % unfair)


# --- Who is out, and who stays out ------------------------------------------------------------

## The people there are, are where you see them: on the streets you look down, when a street
## fills and after you have walked on for half a minute.
func _down_the_street() -> void:
	var population: Node = _main.systems["population"]
	var you := await _in("glasswater")
	var all := _still_there(population.people)
	var seen := all.filter(func(one: Node3D) -> bool: return population._in_sight(one.global_position, you))
	_t.check(all.size() >= 10 and seen.size() > all.size() * 0.5, "most of those out are on the streets you can see down (%d of %d)" % [seen.size(), all.size()])
	var ring := _plan.ring(_plan.nearest_block(Vector2(you.x, you.z)), 1.5)
	var along := (ring[1] - ring[0]).normalized()
	_main.camera_rig.yaw = atan2(-along.x, -along.z)
	var counts: Array[int] = []
	for n in 60 * 30:
		_main.player.global_position = ring[0] + Vector3.UP * 0.1 + along * n * 4.0 / 60.0
		await _t.get_tree().physics_frame
		if n >= 600 and n % 120 == 0:
			var camera: Camera3D = _t.get_viewport().get_camera_3d()
			var at: Vector3 = _main.player.global_position
			counts.append(_still_there(population.people).filter(func(one: Node3D) -> bool:
				return camera.is_position_in_frustum(one.global_position + Vector3.UP) and Places.flat(one.global_position, at) < 90.0 and population._in_sight(one.global_position, at)).size())
	_t.check(counts.reduce(func(sum: int, one: int) -> int: return sum + one, 0) >= counts.size() * 2, "and there are some before you for as long as you walk on (every two seconds: %s)" % [counts])


func _who_is_kept() -> void:
	var population: Node = _main.systems["population"]
	await _in("glasswater")
	var some: Array = []
	for n in 60:  # (they come out a few at a time, and not all of them for a walk)
		some = _still_there(population.people).filter(func(one: Node3D) -> bool: return one.state == "walk")
		if some.size() >= 4:
			break
		await _t.frames(10)
	if some.size() < 4:
		_t.check(false, "there are people downtown at one (%d walking)" % some.size())
		return
	var needed: Node3D = some[0]
	needed.needed = true
	var hurt: Node3D = some[1]
	hurt.take_hit(1000.0, null)
	var other: Node3D = some[2]
	var gone: Node3D = some[3]
	gone.taken_away()
	await _t.frames(3)
	_t.check(not is_instance_valid(gone), "whoever is carried off does not turn up at the far end of town")
	await _in("banyan_gardens")
	await _t.frames(60)
	_t.check(is_instance_valid(needed) and is_instance_valid(hurt), "someone who is needed, or lies there, is not taken off the street when you leave it")
	_t.check(not is_instance_valid(other), "anyone else is")
	if is_instance_valid(needed):
		needed.needed = false
	await _t.frames(30)
	_t.check(not is_instance_valid(needed), "and so are they, once nobody needs them")
	if is_instance_valid(hurt):
		hurt.free()
	var clerk: Node3D = null
	_main.update_shops()
	for one: Variant in _main._clerks.values():
		if is_instance_valid(one) and one.posted():
			clerk = one
	if clerk == null:
		_t.check(false, "there is somebody behind a counter at one")
		return
	clerk.take_hit(1000.0, null)
	clerk.taken_away()
	var ring: Array[Vector3] = _plan.ring(clerk._home, 1.5)
	_t.check(ring.any(func(corner: Vector3) -> bool: return Places.flat(corner, clerk.global_position) < 6.0), "a clerk who was hurt is back on their own block, on the way in (%s)" % clerk.global_position)


# --- In every district ----------------------------------------------------------------------------

func _whose_corner() -> void:
	_wake(["scenarios", "gangs"])
	var gangs: Node = _main.systems["gangs"]
	var found := {}
	for gang: String in Content.kinds("gangs"):
		for district: String in Content.kinds("gangs")[gang].get("districts", []):
			var you := await _in(district, 21.0)
			for n in 60:
				gangs._stand_somewhere()
				if not gangs.corners.is_empty():
					break
				await _t.frames(6)
			if gangs.corners.is_empty():
				found[district] = "nobody"
				continue
			var middle: Vector3 = gangs.corners[0].middle
			if gangs.corners[0].gang != gang:
				found[district] = gangs.corners[0].gang
			elif _plan.district_at(middle) != district or _city.lots.inside_building(middle) or Places.flat(middle, you) > gangs.SET_UP.y + 5.0:
				found[district] = "somewhere else"
			else:
				found[district] = "theirs"
			await _in("heron_beach", 21.0)
			await _t.frames(90)
			if not gangs.corners.is_empty():
				found[district] += ", and they stay when you leave"
				for one: Node in _still_there(gangs.corners[0].members):
					one.queue_free()
				gangs.corners.clear()
	_t.check(found.size() >= 3 and found.values().all(func(how: String) -> bool: return how == "theirs"), "a gang has a corner on its own streets, near you, for as long as you are about (%s)" % found)


## What needs a place near you finds one, wherever you are.
func _in_every_district() -> void:
	_wake(["scenarios"])
	var events: Node = _main.systems["events"]
	var emergency: Node = _main.systems["emergency"]
	var response: Node = _main.systems["response"]
	var busy := {}
	var set_up := {}
	var nowhere_to_go: Array[String] = []
	var no_ambulance: Array[String] = []
	var no_police: Array[String] = []
	var taken_back: Array[String] = []
	var longest := 0
	for district: String in _middles:
		var you := await _in(district, 14.0)
		await _t.frames(30)
		var people := _still_there(_main.systems["population"].people)
		busy[district] = "%d/%d" % [people.filter(func(one: Node3D) -> bool: return one.state == "busy").size(), people.size()]
		var could := 0
		for id: String in Content.kinds("events"):
			for attempt in 6:
				if not events._find_a_spot(Content.kinds("events")[id]).is_empty():
					could += 1
					break
		set_up[district] = could
		if events._somewhere_to_go(you).is_empty():
			nowhere_to_go.append(district)
		var began := Time.get_ticks_usec()
		var from: Dictionary = emergency._where_from(you)
		longest = maxi(longest, Time.get_ticks_usec() - began)
		if from.is_empty() or _main.lanes.metres_to(from["lane"], from["at"], you) > 900.0:
			no_ambulance.append(district)
		_main.wanted.last_seen = you
		var car: Node3D = response.send_car("cars")
		if car == null or _main.lanes.metres_to(car._lane, car.global_position, you) > 1200.0:
			no_police.append(district)
		await _t.frames(30)
		if car != null and not is_instance_valid(car):
			taken_back.append(district)
		for sent: Array in response.cars:
			if is_instance_valid(sent[0]):
				sent[0].traffic.retire(sent[0])
		response.cars.clear()
	print("COST busy of all people out at two: %s; kinds of events there is a place for, of %d: %s; an ambulance's way in %.1f ms" % [busy, Content.kinds("events").size(), set_up, longest / 1000.0])
	_t.check(set_up.values().all(func(kinds: int) -> bool: return kinds >= 4), "things can happen in every district (%s)" % set_up)
	_t.check(nowhere_to_go.is_empty(), "and somebody lost there has somewhere to go (not in %s)" % [nowhere_to_go])
	_t.check(no_ambulance.is_empty(), "an ambulance has a street to come from in all of them (not in %s)" % [no_ambulance])
	_t.check(no_police.is_empty() and taken_back.is_empty(), "and so has a patrol car, which nobody but the police takes off the road (not in %s, taken in %s)" % [no_police, taken_back])


## A kilometre of beach: there are people on it where you are, not only by the pier.
func _on_the_beach() -> void:
	_wake(["scenarios"])
	var scenarios: Node = _main.systems["scenarios"]
	var start: Vector3 = _main.pier.get_meta("start")
	var way: Array[Vector3] = scenarios._seaward()
	var there := {}
	for along: float in [-330.0, 330.0]:
		var at := start + way[1] * along
		for k in 3:
			at -= way[0] * _main.world_gen.city_gap(at.x, at.z)
		if _plan.edge(at.x + way[0].x, at.z + way[0].z).x < 0.9:
			continue
		at += way[0] * 6.0
		at.y = _main.world_gen.height(at.x, at.z) + 0.3
		_main.terrain.build_near_now(at)
		await _at(at)
		for n in 60 * 14:
			await _t.frames(1)
			if scenarios._visitors.size() >= 4:
				break
		there["%.0f m" % along] = _still_there(scenarios._visitors).filter(func(one: Node3D) -> bool: return Places.flat(one.global_position, at) < 90.0).size()
	_t.check(not there.is_empty() and there.values().all(func(count: int) -> bool: return count >= 3), "there are people on the sand far from the pier (%s)" % there)


# --- The police in it ------------------------------------------------------------------------------

## Half a street's width as a roadblock has it ends at the kerb, however wide the street is.
func _across_every_street() -> void:
	var lanes: RefCounted = _main.lanes
	var wrong := 0
	var widths := {}
	for lane in lanes.kinds.size():
		if lanes.kinds[lane] != Lanes.STREET or lanes.leads_out(lane) or lanes.places[lanes.from[lane]] != Lanes.CORNER:
			continue
		var place: Dictionary = Roadblock._across(_main, lane, lanes.lengths[lane] * 0.5)
		var half: float = place["half"]
		var over: Vector3 = place["along"].cross(Vector3.UP)
		var inside: Vector3 = place["at"] + over * (half - 0.4)
		var outside: Vector3 = place["at"] + over * (half + 0.6)
		widths[snappedf(half * 2.0, 0.5)] = widths.get(snappedf(half * 2.0, 0.5), 0) + 1
		if _plan.block_at(Vector2(inside.x, inside.z)) != Vector2i.MAX or (_plan.block_at(Vector2(outside.x, outside.z)) == Vector2i.MAX and _plan.in_city(outside.x, outside.z)):
			wrong += 1
	_t.check(wrong == 0 and widths.size() >= 2, "a roadblock reaches from kerb to kerb in every street (%s, %d do not)" % [widths, wrong])


func _across_an_avenue() -> void:
	var lanes: RefCounted = _main.lanes
	for lane: int in lanes.streets_near(Vector3(_middles["glasswater"].x, 0, _middles["glasswater"].y), 400.0):
		if lanes.street_width(lane) < 16.0 or lanes.lengths[lane] < 40.0:
			continue
		var place: Dictionary = Roadblock._across(_main, lane, lanes.lengths[lane] * 0.5)
		await _at(place["at"] - place["along"] * 55.0 + place["along"].cross(Vector3.UP) * 11.0)
		var block := Roadblock.new()
		_main.systems["response"].add_child(block)
		var ids: Array[String] = ["base.police_car", "base.police_van", "base.police_car"]
		_main.wanted.stars = 3
		_main.wanted.set_process(false)
		_who_is_at(place["at"], "before")
		block.setup(_main, place, ids)
		_who_is_at(place["at"], "after", block)
		var stood := block.cars.map(func(car: Node3D) -> Vector3: return car.global_position)
		for car in block.cars:
			car.set_physics_process(true)
		await _watch_them(block)
		var moved := 0.0
		var nearest := INF
		for k in block.cars.size():
			moved = maxf(moved, Places.flat(block.cars[k].global_position, stood[k]))
			nearest = minf(nearest, Places.flat(block.cars[k].global_position, block.gap))
		_t.check(block.cars.size() == 3 and moved < 0.5 and nearest > 2.6, "three cars bar an avenue, clear of its palms, with the gap free (%d cars, moved %.2f m, the nearest %.1f m from the gap)" % [block.cars.size(), moved, nearest])
		_main.wanted.stars = 0
		_main.wanted.set_process(true)
		block.clear_away()
		_main.wanted.set_process(false)
		await _try_it(place, lane, ids)
		_main.wanted.set_process(true)
		return
	_t.check(false, "there is an avenue downtown")


## One car of the traffic, so far before the line and so fast, when the block is put down.
func _try_it(place: Dictionary, lane: int, ids: Array[String]) -> void:
	var lanes: RefCounted = _main.lanes
	var traffic: Node = _main.traffic
	traffic.set_process(false)
	for way: int in [lane, lanes.back(lane)]:
		for fast: float in [11.0, 8.0]:
			for off: float in [4.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 14.0, 17.0, 20.0]:
				for car: Node in _t.get_tree().get_nodes_in_group(&"on_wheels"):
					car.queue_free()
				await _t.frames(3)
				var at: Vector3 = lanes.point_at(way, lanes.along(way, place["at"]) - off)
				var car: Node3D = traffic._put("base.sedan", way, at)
				car.cruise = fast
				car.speed = fast
				await _t.get_tree().physics_frame
				if not is_instance_valid(car):
					print("TRY lane %d, %.0f m/s, %.0f m before: the car was gone" % [way, fast, off])
					continue
				var taken: bool = car.global_position.distance_to(place["at"]) < 10.0
				var fits: bool = Roadblock.room(place)
				var block := Roadblock.new()
				_main.systems["response"].add_child(block)
				block.setup(_main, place, ids)
				var stood := block.cars.map(func(one: Node3D) -> Vector3: return one.global_position)
				for one in block.cars:
					one.set_physics_process(true)
				await _t.frames(90)
				var moved := 0.0
				var nearest := INF
				for k in block.cars.size():
					if not is_instance_valid(block.cars[k]):
						print("TRY   a police car is gone")
						continue
					moved = maxf(moved, Places.flat(block.cars[k].global_position, stood[k]))
					nearest = minf(nearest, Places.flat(block.cars[k].global_position, block.gap))
				print("TRY lane %d, %.0f m/s, %.0f m before: moved %.2f, gap %.1f | refused today %s, by room() %s%s" % [way, fast, off, moved, nearest, taken, not fits, "   <-- LAID ON IT" if moved > 0.02 and fits else ""])
				block.clear_away()
				await _t.frames(2)


func _named(thing: Object) -> String:
	if thing == null:
		return "nothing"
	var script: Script = thing.get_script()
	return "%s (%s, %s) key %s at %s, %s m/s" % [thing.name, thing.get_class(), script.resource_path.get_file() if script else "-", thing.get("key"), thing.global_position, thing.get("speed")]


func _who_is_at(at: Vector3, when: String, block: Node3D = null) -> void:
	print("BLOCK %s, at %s, gap %s" % [when, at, block.gap if block else at])
	for group: StringName in [&"vehicle", &"on_wheels", &"npc", &"police"]:
		for one: Node in _t.get_tree().get_nodes_in_group(group):
			if one is Node3D and Places.flat(one.global_position, at) < 16.0:
				print("BLOCK   %s %s, turned %.2f, hull %s" % [group, _named(one), one.global_rotation.y, one.get("hull")])
	var ask := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(26, 1.6, 26)
	ask.shape = box
	ask.transform = Transform3D(Basis(), at + Vector3(0, 1.3, 0))
	for hit in _main.get_world_3d().direct_space_state.intersect_shape(ask, 64):
		var body: Node3D = hit["collider"]
		var shape: Variant = null
		if body is CollisionObject3D:
			var owner_of: int = body.shape_find_owner(hit["shape"])
			shape = body.shape_owner_get_transform(owner_of)
		print("BLOCK   solid %s shape %d %s" % [_named(body), hit["shape"], shape])


func _watch_them(block: Node3D) -> void:
	var Contact := preload("res://core/vehicle_contact.gd")
	var last: Array = block.cars.map(func(car: Node3D) -> Vector3: return car.global_position)
	for k in last.size():
		print("BLOCK car %d %s turned %.3f set down at %s" % [k, block.cars[k].vehicle_id, block.cars[k].global_rotation.y, last[k]])
	var said := 0
	var step := 0
	var until := Engine.get_process_frames() + 60
	while Engine.get_process_frames() < until:
		await _t.get_tree().physics_frame
		step += 1
		for k in block.cars.size():
			var car: Node3D = block.cars[k]
			if car.global_position.distance_to(last[k]) < 0.002 or said > 200:
				continue
			said += 1
			print("BLOCK step %d car %d from %s to %s, speed %s, velocity %s" % [step, k, last[k], car.global_position, car.speed, car.velocity])
			last[k] = car.global_position
			for i in car.get_slide_collision_count():
				var hit: KinematicCollision3D = car.get_slide_collision(i)
				print("BLOCK     slides on %s, normal %s, deep %.3f" % [_named(hit.get_collider()), hit.get_normal(), hit.get_depth()])
			for group: StringName in [&"vehicle", &"on_wheels"]:
				for other: Node3D in _t.get_tree().get_nodes_in_group(group):
					if other != car and other.global_position.distance_to(car.global_position) < 12.0:
						var touch: Dictionary = Contact.touch(car.global_transform, car.hull, other.global_transform, other.hull)
						print("BLOCK     near %s: %s" % [_named(other), touch])


## Their helicopter goes round you between the towers and over them, not into them.
func _between_the_towers() -> void:
	var response: Node = _main.systems["response"]
	var population: Node = _main.systems["population"]
	var wanted: Node = _main.wanted
	var you := await _in("glasswater")
	var high: float = _city.roof_near(you, 120.0)
	population.process_mode = Node.PROCESS_MODE_DISABLED
	for one: Node in _still_there(population.officers):
		one.queue_free()
	response.set_process(false)
	wanted.set_process(false)
	wanted.stars = 3
	wanted.last_seen = you
	wanted.seen = true
	var helicopter: Node3D = response.send_helicopter()
	_t.quickly()
	var nearest := INF
	var most := 0.0
	for n in 60 * 45:
		await _t.frames(1)
		if not is_instance_valid(helicopter) or helicopter.wrecked:
			break
		nearest = minf(nearest, Places.flat(helicopter.global_position, you))
		most = maxf(most, helicopter.global_position.y)
	_t.quickly(false)
	var whole: bool = is_instance_valid(helicopter) and not helicopter.wrecked and helicopter.health > 95.0
	_t.check(high > 46.0 and whole and nearest < 70.0, "the police helicopter circles you among towers of %.0f m and stays whole (%.0f m near, up to %.0f m high)" % [high, nearest, most])
	wanted.stars = 0
	wanted.seen = false
	wanted.set_process(true)
	response.set_process(true)
	if is_instance_valid(helicopter):
		helicopter.queue_free()
	response.helicopters.clear()
	population.process_mode = Node.PROCESS_MODE_INHERIT


## What stands out in the country is outside the city as it is now, on level land.
func _out_of_town() -> void:
	var gen: RefCounted = _main.world_gen
	var wrong: Array[String] = []
	for id: String in gen.roads.yards:
		var yard: Dictionary = gen.roads.yards[id]
		var middle: Vector3 = yard["center"]
		var half: float = yard["size"].length() * 0.5
		if gen.city_gap(middle.x, middle.z) < half or absf(gen.height(middle.x, middle.z) - middle.y) > 0.6 or middle.y < gen.sea_level:
			wrong.append(id)
	_t.check(gen.roads.yards.size() == 4 and wrong.is_empty(), "the helipad, the respray, the customs yard and the base are out of town on level land (%d, wrong: %s)" % [gen.roads.yards.size(), wrong])


# --- Shops with a part -------------------------------------------------------------------------------

func _shops_with_a_part() -> void:
	# The bank: its hall is open by day, with somebody at the counter.
	var hall := Places.hall(_main, "bank")
	if hall == null:
		_t.check(false, "the bank has a hall")
		return
	var before := hall.global_transform * Vector3(0, 0.2, -2.0)
	await _at(before, 11.0)
	hall.keep_hours()
	await _t.frames(2)
	var space: PhysicsDirectSpaceState3D = _main.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(hall.global_transform * Vector3(0, 1.0, -2.0), hall.global_transform * Vector3(0, 1.0, 3.0), 1))
	_t.check(hit.is_empty(), "you can walk into the bank by day (%s)" % hit.get("position", "nothing in the way"))
	_t.check(is_instance_valid(hall._clerk) and _plan.distance(hall._clerk.block, Vector2(before.x, before.z)) < 1.0, "and there is a clerk of that block in it")
	var counter: Vector3 = hall.spot("counter").origin
	await _at(counter + Vector3(0, 0.3, 0), 11.0)
	await _t.frames(30)
	var stands: Vector3 = _main.player.global_position
	_t.check(Places.flat(stands, counter) < 1.0 and absf(stands.y - counter.y) < 0.5, "up to its counter, on its floor (%s, %s)" % [stands, counter])
	# Both paint shops take a car.
	var paint: Node = _main.systems["paint_shop"]
	var takes := 0
	for shop: Dictionary in paint.shops:
		var front: Node3D = shop["front"]
		var bay: Vector3 = front.to_global(shop["bay"])
		_main.terrain.build_near_now(bay)
		await _at(front.to_global(Vector3(0, 0.3, -7.0)))
		var car: Node3D = _main.spawn_vehicle("base.hatchback", bay + Vector3.UP * 0.3, front.global_rotation.y + PI, "test:paint%d" % takes)
		await _t.frames(60)
		if Places.flat(car.global_position, bay) < 1.0 and not paint._bay_of(car).is_empty():
			takes += 1
		car.queue_free()
	_t.check(paint.shops.size() == 2 and takes == 2, "a car fits in both paint shops, the one in town and the one outside (%d of %d)" % [takes, paint.shops.size()])
	# The van that fetches the money goes round the bank, and stands at a kerb.
	var rounds: Node = _main.systems["cash_van"]
	_main.systems["missions"].done["bayport.first_of_the_month"] = ""
	_main.day_night.set_time(11.0)
	var called: String = rounds.shop_now()
	var at := Places.find(_main, {"shop": called, "road": true})
	_t.check(called != "" and Places.known(at) and Places.flat(at.origin, before) < 500.0, "the cash van goes round the shops nearest the bank (%s, %.0f m from it)" % [called, Places.flat(at.origin, before)])
	if Places.known(at):
		await _at(Places.find(_main, {"shop": called}).origin + Vector3.UP * 0.2, 11.0)
		await _t.frames(60)
		_t.check(is_instance_valid(rounds.van) and _plan.block_at(Vector2(rounds.van.global_position.x, rounds.van.global_position.z)) == Vector2i.MAX, "and stands in the street before it, where you see it")
		rounds._drive_off()
	_main.systems["missions"].done.clear()
	var boards: Dictionary = _main.systems["businesses"]._boards
	_t.check(boards.size() == _main.systems["businesses"].all().size() and boards.size() >= 7, "every business for sale has its board (%d)" % boards.size())


# --- What it costs ---------------------------------------------------------------------------------

## The longest turn of each of the systems of the street, going through downtown at noon
## with all of them awake.
func _what_it_costs() -> void:
	var systems := ["population", "scenarios", "reactions", "emergency", "events", "gangs", "response"]
	_wake(systems)
	var you := await _in("glasswater")
	var worst := {}
	for system: String in systems:
		_main.systems[system].set_process(false)  # (their turns are taken here)
	for n in 480:
		you += Vector3(0, 0, 0.25)
		_main.player.global_position = you
		await _t.get_tree().process_frame
		for system: String in systems:
			var began := Time.get_ticks_usec()
			_main.systems[system]._process(1.0 / 60.0)
			worst[system] = maxi(worst.get(system, 0), Time.get_ticks_usec() - began)
	for system: String in systems:
		_main.systems[system].set_process(true)
	var in_ms := {}
	for system: String in worst:
		in_ms[system] = snappedf(worst[system] / 1000.0, 0.1)
	print("COST longest turn of the street's systems downtown at noon (ms): %s" % in_ms)
	_t.check(worst.values().max() < 25000, "none of them holds up a frame (%s ms)" % in_ms)


## Comes last of all nodes, in the step and in the frame: from the engine's signal before
## them all to here is what the scripts took. (As tests/pace.gd does it in a browser.)
class Last extends Node:
	var began := 0
	var steps := 0
	var turns := PackedInt32Array()

	func _ready() -> void:
		process_priority = 1 << 20
		process_physics_priority = 1 << 20
		get_tree().physics_frame.connect(_begin)
		get_tree().process_frame.connect(_begin)

	func _begin() -> void:
		began = Time.get_ticks_usec()

	func _physics_process(_delta: float) -> void:
		if began > 0:
			steps += Time.get_ticks_usec() - began

	func _process(_delta: float) -> void:
		if began > 0:  # (it may have come in the middle of a frame)
			turns.append(steps + Time.get_ticks_usec() - began)
		steps = 0


## What the scripts take of a frame (ms) at noon with everything awake and as many out as a
## phone or a browser has: standing about, and going up and down a street at 14 m/s. The
## engine's own work is not in it.
func _frames_of_play() -> Dictionary:
	_main = await _t.world(true)
	_main.weather.forced = "clear"
	_main.day_night.set_time(12.5)
	_main.quality.hold(2)
	var high: bool = Materials.high_quality
	Materials.high_quality = false  # (from here on only for how many come out)
	var plan: CityPlan = CityPlan.of(_main.city_cfg)
	var middle: Vector2 = _main.city.lots.district_middles()["glasswater"] if plan.streamed else Vector2(80, 80)
	var block := plan.nearest_block(middle)
	var ring := plan.ring(block, 1.5)
	var from := ring[0] + Vector3.UP * 0.1
	var to := ring[3] + Vector3.UP * 0.1
	_main.player.global_position = from
	_main.camera_rig.snap_to_target()
	if plan.streamed:
		_main.city.settle(from)
	await _t.frames(300)
	var last := Last.new()
	_main.add_child(last)
	var out := {}
	for how: String in ["standing", "going"]:
		last.turns.clear()
		for n in 600:
			if how == "going":
				_main.player.global_position = from.lerp(to, pingpong(n * 14.0 / 60.0 / from.distance_to(to), 1.0))
			await _t.get_tree().physics_frame
		var turns := Array(last.turns)
		turns.sort()
		out[how] = snappedf(turns.reduce(func(sum: int, one: int) -> int: return sum + one, 0) / 1000.0 / turns.size(), 0.01)
		out[how + ", 1 in 100"] = snappedf(turns[turns.size() * 99 / 100] / 1000.0, 0.01)
	out["people"] = _t.get_tree().get_node_count_in_group(&"npc")
	out["cars"] = _t.get_tree().get_node_count_in_group(&"on_wheels")
	out["nodes"] = _t.get_tree().get_node_count()
	Materials.high_quality = high
	return out


func _beside(then: Dictionary, now: Dictionary) -> void:
	print("COST scripts of a frame (ms) in three blocks: %s" % then)
	print("COST scripts of a frame (ms) downtown in the whole city: %s" % now)
	_t.check(now["standing"] < then["standing"] * 1.6 + 1.0, "a frame downtown takes the scripts about as long as one in the three blocks did (%.2f ms, %.2f then)" % [now["standing"], then["standing"]])


# --- Played ------------------------------------------------------------------------------------------

## The first two missions and the bank, step by step, by the player of tests/parts/missions.gd.
func _played() -> void:
	var robot: RefCounted = load("res://tests/parts/missions.gd").new()
	await robot.in_a_world(_t)
	var story: Array = robot._missions.all()
	for def: Dictionary in [story[0], story[1], Content.missions["bayport.box_212"]]:
		for way: Array in robot.WAYS.get(def["id"], [[{}, []]]):
			await robot._play(def, way[0], way[1])
