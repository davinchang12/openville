extends RefCounted
## Bayport as it is played: a city laid out by a plan (core/city_plan.gd) that comes and goes
## around you (core/city_stream.gd), its people and cars with it (core/population.gd).
## (The other parts and the long run play in the three blocks it once was.)

const Buildings := preload("res://core/city_buildings.gd")
const Screen := preload("res://core/screen.gd")
const CityBlock := preload("res://core/city_block.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const CityPlan := preload("res://core/city_plan.gd")
const CityLots := preload("res://core/city_lots.gd")
const Lanes := preload("res://core/lanes.gd")
const Ways := preload("res://core/ways.gd")
const Villas := preload("res://core/villas.gd")
const WorldGen := preload("res://core/world_gen.gd")
const Yards := preload("res://core/yards.gd")
const Population := preload("res://core/population.gd")
const ChangeOver := preload("res://core/change_over.gd")
const ShaderWarmth := preload("res://core/shader_warmth.gd")

## How fast you cross it, driving (m/s).
const FAST := 30.0
const ROLES := ["police_station", "hospital", "bank", "gun_store", "paint_shop", "garage", "dealer"]

var _main: Node
var _city: Node3D
var _plan: CityPlan


func run(t: Node) -> void:
	# (Beside the three blocks it once was: the first picture must not come later for it.)
	var began := Time.get_ticks_msec()
	await t.world()
	var once := Time.get_ticks_msec() - began
	await t._leave_world()
	t.small_bayport(false)
	var before := Performance.get_monitor(Performance.MEMORY_STATIC)
	began = Time.get_ticks_msec()
	_main = await t.world()
	print("COST bayport ready with its first five steps in %d ms, %d ms when it was three blocks" % [Time.get_ticks_msec() - began, once])
	_city = _main.city
	_plan = _city.plan
	_time_the_start()
	_check_places(t)
	_check_streets(t)
	await _check_buildings(t)
	_check_looks(t)
	_check_ways_in(t)
	await _check_roofs(t)
	_check_layers(t)
	await _check_change(t)
	await _check_people(t)
	await _check_names(t)
	_check_offers(t)
	await _check_crossing(t, before)
	await _check_a_stall(t)
	await _check_old_save(t)
	await _check_towns(t)


## What of the start each part of a planned city takes (ms).
func _time_the_start() -> void:
	var cfg: Dictionary = _main.city_cfg
	var parts := {
		"every address": func() -> void: CityLots.new(cfg),
		"lanes": func() -> void: Lanes.on_wheels(cfg, _main.world_gen.roads, 1.0),
		"ways on foot": func() -> void: Ways.on_foot(cfg, _main.world_gen, Vector3.INF, Vector3.INF),
		"the land": func() -> void: WorldGen.new(_main.region["world"], _plan.bounds(), _plan.gates, _plan),
	}
	var took := {}
	for part: String in parts:
		var began := Time.get_ticks_usec()
		(parts[part] as Callable).call()
		took[part] = snappedf((Time.get_ticks_usec() - began) / 1000.0, 0.1)
	print("COST of the start: ", took)


func _put(at: Vector3) -> void:
	if _main.player.vehicle:
		_main.player.exit_vehicle()
	_main.player.global_position = at
	_main.player.velocity = Vector3.ZERO


func _of(kind: Array[Dictionary], key: String, value: String) -> Dictionary:
	for one in kind:
		if one[key] == value:
			return one
	return {}


# --- Work -----------------------------------------------------------------------------------------

## The phone offers deliveries from round the corner, wherever you are.
func _check_offers(t: Node) -> void:
	_put(_plan_at(Vector2i(-8, 7)))
	_main.jobs.look_round()
	var far: Array = _main.jobs.offers.filter(func(o: Dictionary) -> bool: return o["pickup"].distance_to(_main.player.global_position) > 330.0)
	t.check(_main.jobs.offers.size() == 4 and far.is_empty(), "the phone has work from round the corner (%d offers, %d from far off)" % [_main.jobs.offers.size(), far.size()])


func _plan_at(line: Vector2i) -> Vector3:
	return Vector3(_plan.node(line).x, 0.1, _plan.node(line).y)


# --- What there is ------------------------------------------------------------------------------

func _check_places(t: Node) -> void:
	var districts := {}
	for block in _plan.blocks:
		districts[_plan.district(block)] = districts.get(_plan.district(block), 0) + 1
	var size := _plan.bounds().size
	t.check(districts.size() >= 6 and _plan.blocks.size() >= 12 * 12, "%d blocks in %d districts, %.0f by %.0f m: %s" % [_plan.blocks.size(), districts.size(), size.x, size.y, districts])
	t.check(maxf(size.x, size.y) / 4.0 > 300.0, "it takes more than five minutes to cross on foot (%.0f s at a brisk 4 m/s)" % (maxf(size.x, size.y) / 4.0))
	var where := {}
	for role: String in ROLES:
		var mark := _of(_main.landmarks, "role", role)
		if not mark.is_empty():
			where[role] = _main.district_at(mark["pos"])
	t.check(where.size() == ROLES.size(), "somewhere for every role (%s)" % where)
	t.check(where.values().filter(func(d: String) -> bool: return d != "").size() == ROLES.size() and _distinct(where.values()) >= 5, "spread over the districts")
	var walk_in: Dictionary = _main.city_cfg["shops"]
	t.check(_main.shop_counters.size() == walk_in.size(), "every shop that says so can be walked into (%d of %d)" % [_main.shop_counters.size(), walk_in.size()])
	t.check(_main.systems["gun_store"].shop.get("shop", "") == _of(_main.landmarks, "role", "gun_store").get("name", "-"), "the gun store sells where the map has it")
	t.check(_main.home != null and _main.houses.size() == _main.city_cfg["houses"]["blocks"].size(), "your home and the %d others" % _main.houses.size())
	t.check(_main.jobs.shops.size() > 300, "%d addresses to be sent to" % _main.jobs.shops.size())
	var lost := 0
	for shop: Dictionary in _main.jobs.shops:
		if not _plan.in_city(shop["pos"].x, shop["pos"].z):
			lost += 1
	t.check(lost == 0, "all of them in town (%d are not)" % lost)
	# A mission says "in front of the laundromat": there is one, not far from where you start.
	var unknown: Array = _main.city_cfg["buildings"]["shop_names"].filter(func(called: String) -> bool:
		var first := _of(_main.jobs.shops, "name", called)
		return first.is_empty() or first["pos"].length() > 450.0)
	t.check(unknown.is_empty(), "every name in the region's list of shops is over a door near the start (%s are not)" % [unknown])
	var settled: Array = _main.world_gen.roads.settlements
	t.check(settled.size() == 7, "and there are seven towns and villages outside (%s)" % [settled.map(func(s: Dictionary) -> String: return s["name"])])


## Its landmarks, those out in the country not among them.
func _in_town() -> Array:
	return _main.landmarks.filter(func(one: Dictionary) -> bool: return one.has("facade") and _plan.in_city(one["pos"].x, one["pos"].z))


func _distinct(of: Array) -> int:
	var seen := {}
	for one: Variant in of:
		seen[one] = true
	return seen.size()


## Every street can be driven to from every other, every pavement walked to, and the lanes lie
## on the streets.
func _check_streets(t: Node) -> void:
	var lanes: RefCounted = _main.lanes
	var began := Time.get_ticks_usec()
	var from: int = lanes.nearest_lane(Vector3(2.5, 0, 22))
	var start: Vector3 = lanes.point_at(from, 5.0)
	var ways := 0
	var wayless: Array[String] = []
	for landmark: Dictionary in _in_town():
		var line: PackedVector3Array = lanes.route(from, start, landmark["pos"])
		ways += 1
		if line.is_empty() or line[-1].distance_to(landmark["pos"]) > 20.0:
			wayless.append(landmark["name"])
	t.check(wayless.is_empty(), "there is a way to drive to every landmark (%s without; %d ways in %.1f ms)" % [wayless, ways, (Time.get_ticks_usec() - began) / 1000.0])
	var search: RefCounted = lanes._ends_to(from)
	# Who can wait has the way looked for a few lanes at a time.
	var bit_by_bit: RefCounted = lanes.Search.new(lanes, from)
	var goes := 0
	var apart := 0
	for lane in lanes.from.size():
		while bit_by_bit.seek(lane, 5) < 0:
			goes += 1
		if bit_by_bit.far[lane] != search.from_end_of(lane):
			apart += 1
	t.check(goes > 20 and apart == 0, "looked for a few lanes at a time a way is as long as looked for at once (%d goes, %d lanes apart)" % [goes, apart])
	var cut_off := 0
	var off_street := 0
	var streets := 0
	for lane in lanes.from.size():
		if lanes.kinds[lane] != lanes.STREET:
			continue
		streets += 1
		if search.from_end_of(lane) == INF:
			cut_off += 1
		for t_at: float in [0.0, 0.5, 1.0]:
			var on: Vector3 = lanes.point_at(lane, lanes.lengths[lane] * t_at)
			if _plan.block_at(Vector2(on.x, on.z)) != Vector2i.MAX:
				off_street += 1
	t.check(cut_off == 0 and off_street == 0, "the %d lanes of its streets are one net, and none runs over a pavement (%d cut off, %d on one)" % [streets, cut_off, off_street])
	var strayed := 0
	for lane in lanes.from.size():
		if lanes.kinds[lane] != lanes.STREET or lanes.places[lanes.to[lane]] != lanes.CORNER:
			continue
		for next: int in lanes.after(lane):
			for p: Vector3 in lanes.turn(lane, next):
				if _plan.block_at(Vector2(p.x, p.z)) != Vector2i.MAX:
					strayed += 1
	t.check(strayed == 0, "nor does any turn from one to the next (%d points do)" % strayed)
	var closest := INF
	for block in _plan.blocks:
		for corner in 4:
			for one: Array in _plan.crossings_at(block, corner):
				var over: Vector3 = one[2]
				if _plan.block_at(Vector2(over.x, over.z)) != one[0]:
					closest = minf(closest, 0.0)
	t.check(closest == INF, "every crossing ends on the pavement over the street")
	# (A red light is looked for wherever you drive, every frame.)
	var missed := 0
	var between := 0
	var asked := 0
	began = Time.get_ticks_usec()
	for street: Array in _plan.streets():
		var line: Vector2i = street[0]
		var here := _plan.node(line)
		var there := _plan.node(line + (Vector2i(0, 1) if street[1] else Vector2i(1, 0)))
		asked += 2
		missed += int(_plan.next_to(line).size() > 1 and _plan.junction_at(here) != line)
		between += int(here.distance_to(there) > 50.0 and _plan.junction_at((here + there) * 0.5) != Vector2i.MAX)
	t.check(missed == 0 and between == 0, "you are on a crossing where streets meet and not halfway to the next (%d missed, %d between; %.1f us each)" % [missed, between, float(Time.get_ticks_usec() - began) / asked])
	var out := _plan.blocks.filter(func(at: Vector2i) -> bool: return _plan.kind(at) == CityPlan.CITY and _plan.gap(_plan.middle(at).x, _plan.middle(at).y) > -10.0)
	t.check(out.is_empty(), "every block of houses is well inside the city's edge (%s are not)" % [out])


## What stands there: solid where it is drawn, and the ways in open.
func _check_buildings(t: Node) -> void:
	var space: PhysicsDirectSpaceState3D = _main.get_world_3d().direct_space_state
	var shut: Array[String] = []
	var bare: Array[String] = []
	_main.day_night.set_time(13.0)
	_main.update_shops()
	for counter: Dictionary in _main.shop_counters:
		_put((counter["way"][-1] as Vector3) + Vector3.UP * 0.1)
		_city.settle(counter["way"][-1])
		_main.systems["rooms"].settle(counter["way"][-1])
		await t.frames(2)
		var way: Array = counter["way"]
		if not _main.shop_open(counter["hours"], 13.0):
			continue
		for k in way.size() - 1:
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(way[k] + Vector3.UP, way[k + 1] + Vector3.UP, 1)).is_empty():
				shut.append("%s %d" % [counter["shop"], k])
	t.check(shut.is_empty(), "nothing stands in the way in or out of the shops (%s)" % [shut])
	for landmark: Dictionary in _in_town():
		_put(landmark["pos"] + Vector3.UP * 0.1)
		_city.settle(landmark["pos"])
		await t.frames(2)
		var facade: Transform3D = landmark["facade"]
		# (Over whatever door it has, there is a front.)
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(facade * Vector3(1.2, 5.0, -3.0), facade * Vector3(1.2, 5.0, 6.0), 1)).is_empty():
			bare.append(landmark["name"])
	t.check(bare.is_empty(), "every landmark has its house (%s have not)" % [bare])
	_put(Vector3(2.5, 0.1, 22))
	_city.settle(_main.player.global_position)
	await t.frames(10)
	t.check(_main.player.is_on_floor() and absf(_main.player.global_position.y) < 0.2, "you stand in the street where the game starts (%s)" % _main.player.global_position)
	t.check(_city.is_built(Vector2i(0, 0)) and _city.is_built(Vector2i(1, 1)) and not _city.is_built(Vector2i(-11, -10)), "the blocks round you stand there, the far ones do not")


## Everything there is to see and to bump into around a place, as CityStream.settle() has it
## made: how long each piece of the work took (us), by what it was.
func _pieces(at: Vector3) -> Dictionary:
	var out := {}
	var met := {}
	for time in 2:
		_city._look(at, at)
		while true:
			var what := "a block begun or let go"
			if _city._making_solid:
				what = "what is solid on %s" % _city._making_solid.block["at"]
			elif not _city._props.is_empty():
				what = "a prop"
			elif not _city._apart.is_empty():
				what = "taking apart what was solid"
			elif _city._solid_wanted.is_empty() and _city._going.is_empty() and _city._making:
				what = "step %d of %s" % [_city._making._next, _city._making.block["at"]]
			var from := Time.get_ticks_usec()
			if not _city._work():
				break
			met[what] = int(met.get(what, 0)) + 1
			out["%s, %d" % [what, met[what]]] = Time.get_ticks_usec() - from
	return out


## The graphics card is told of what blocks are drawn with before they stand.
func _check_looks(t: Node) -> void:
	var known := {}
	for material: Material in ShaderWarmth._of_a_city():
		known[ShaderWarmth._look(material)] = true
	var unknown := {}
	var surfaces := 0
	for one: MeshInstance3D in _city.find_children("*", "MeshInstance3D", true, false):
		if one.get_parent() is RigidBody3D or not one.mesh:
			continue
		for i in one.mesh.get_surface_count():
			var material: Material = one.mesh.surface_get_material(i)
			surfaces += 1
			if material and not known.has(ShaderWarmth._look(material)):
				unknown[str(ShaderWarmth._look(material))] = one.name
	t.check(surfaces > 50 and unknown.is_empty(), "what a city's blocks are drawn with is known before they stand (%d surfaces; not: %s)" % [surfaces, unknown])


## What stands there bit by bit is what a block is all at once: no layer is made that is not
## asked for, and one that comes later goes with those that are there.
## Gardens, sheds and yards are full of things: none of them is in the way.
func _check_ways_in(t: Node) -> void:
	var houses := 0
	var shut: Array[String] = []
	var kinds := {}
	var lanes := 0
	for b: Dictionary in _city.lots.by_number:
		for lot: Dictionary in b["lots"]:
			if lot["kind"] == "villa":
				houses += 1
				var made := Villas.house(lot)
				kinds[made["kind"]] = kinds.get(made["kind"], 0) + 1
				var front: float = made["front"]
				if _in_the_way(lot, Vector3(made["door"], 0, front * 0.5), Vector3(0.7, 1.8, front - 0.2)):
					shut.append("the door of a %s at %s" % [made["kind"], lot["at"].origin])
			elif lot["kind"] == "warehouse":
				var shed := Yards.shed(lot)
				for k in (shed["doors"] as Array).size():
					var up: float = Yards.DOCK.x if shed["docked"] else 0.0
					if k != shed["office"] and _in_the_way(lot, Vector3(shed["doors"][k], up + 0.1, -0.6), Vector3(3.8, 2.4, 1.0)):
						shut.append("a door of a shed at %s" % [lot["at"].origin])
			elif lot["kind"] == "containers":
				var d: float = lot["d"]
				var z := 7.35  # (between the second row and the third; core/yards.gd)
				while z + 1.5 < d:
					lanes += 1
					if _in_the_way(lot, Vector3(0, 0.1, z), Vector3(lot["w"], 2.0, 2.4)):
						shut.append("a lane at %s" % [(lot["at"] as Transform3D) * Vector3(0, 0, z)])
					z += 9.1
	t.check(houses > 100 and lanes > 5 and shut.is_empty(), "one can walk to the door of every house (%d), into every shed, and drive between the containers (%d lanes): not %s" % [houses, lanes, shut.slice(0, 6)])
	t.check(kinds.size() == Villas.KINDS.size() and kinds.values().min() * 25 > houses, "the houses are of six kinds, none of them rare (%s)" % [kinds])


## Does anything solid of a lot reach into this box (in the lot's own space, from `foot` up)?
func _in_the_way(lot: Dictionary, foot: Vector3, size: Vector3) -> bool:
	var room := AABB(foot - Vector3(size.x * 0.5, 0, size.z * 0.5), size)
	for m: Dictionary in Buildings.masses(lot):
		var there: Vector3 = m["size"]
		if m["solid"] and AABB(m["at"] - Vector3(there.x * 0.5, 0, there.z * 0.5), there).grow(-0.01).intersects(room):
			return true
	return false


## Whoever comes down on a roof stands on what he sees: one lot of each kind of roof, from above.
func _check_roofs(t: Node) -> void:
	var one_of := {}
	for b: Dictionary in _city.lots.by_number:
		for lot: Dictionary in b["lots"]:
			if lot["kind"] in ["shop", "hall", "tower"] or lot.has("room"):
				continue
			for m: Dictionary in Buildings.masses(lot):
				if m["solid"] and m.has("lid") and float(m["lid"]["rise"]) >= 1.2 and not one_of.has(m["lid"]["kind"]):
					one_of[m["lid"]["kind"]] = [lot, m]
	var space: PhysicsDirectSpaceState3D = _main.get_world_3d().direct_space_state
	var off: Array[String] = []
	var tried := 0
	for kind: String in one_of:
		var lot: Dictionary = one_of[kind][0]
		var m: Dictionary = one_of[kind][1]
		var on: Transform3D = lot["at"]
		_put(on * Vector3(0, 0.1, -2.5))
		_city.settle(on * Vector3(0, 0, -2.5))
		await t.frames(2)
		for share: Vector2 in [Vector2(-0.3, -0.2), Vector2(0.3, 0.2), Vector2(-0.1, 0.3), Vector2(0.15, -0.3)]:
			var over: Vector3 = m["at"] + Vector3(m["size"].x * share.x, 0, m["size"].z * share.y)
			var seen := _roof_over(lot, over)
			# (From just over it: something else may stand higher up.)
			var from := Vector3(over.x, seen + 0.6, over.z)
			var met := space.intersect_ray(PhysicsRayQueryParameters3D.create(on * from, on * (from + Vector3.DOWN * 1.2), 1))
			tried += 1
			if met.is_empty() or absf((on.affine_inverse() * (met["position"] as Vector3)).y - seen) > 0.45:
				off.append("%s at %s" % [kind, share])
	t.check(one_of.size() >= 5 and off.is_empty(), "one stands on a roof where one sees it (%s, %d places; not: %s)" % [one_of.keys(), tried, off])


## How high the highest of a lot's roofs is drawn over a place on it (both in the lot's own
## space): the roof of a gable at the front runs on under that of the house.
func _roof_over(lot: Dictionary, place: Vector3) -> float:
	var high := -INF
	for m: Dictionary in Buildings.masses(lot):
		if not m["solid"] or not m.has("lid"):
			continue
		var foot: Vector3 = m["at"] + Vector3(0, m["size"].y, 0)
		var from := Vector3(place.x, 500.0, place.z) - foot
		var slopes: PackedVector3Array = Buildings.lid_of(m, true)[0][0]
		for k in range(0, slopes.size(), 3):
			var there: Variant = Geometry3D.ray_intersects_triangle(from, Vector3.DOWN, slopes[k], slopes[k + 1], slopes[k + 2])
			if there != null:
				high = maxf(high, (there as Vector3).y + foot.y)
	return high


func _check_layers(t: Node) -> void:
	var at := Vector2i(0, 0)
	var middle := _plan.middle(at)
	var far := Vector3(middle.x + 150.0, 0.2, middle.y)
	_city.fit(185.0, 130.0, 1.0, false)
	_put(far)
	_city.settle(Vector3(middle.x + 900.0, 0.2, middle.y))
	_city.settle(far)
	var parts := func() -> Array: return _city.root_of(at).get_children().filter(func(part: Node) -> bool: return part is MeshInstance3D).map(func(part: Node) -> String: return String(part.name)) if _city.is_built(at) else []
	var from_afar: Array = parts.call()
	_city.settle(Vector3(middle.x + 45.0, 0.2, middle.y))
	var near: Array = parts.call()
	var points := func(root: Node3D) -> int:
		var mesh: ArrayMesh = (root.get_node("Fine") as MeshInstance3D).mesh
		return range(mesh.get_surface_count()).reduce(func(sum: int, k: int) -> int: return sum + mesh.surface_get_array_len(k), 0)
	var alone := CityBlock.new(_city.lots, _city.lots.blocks[at], _city.ground_at, 1 << MeshBatcher.FINE)
	while not alone.step():
		pass
	t.check(points.call(_city.root_of(at)) == points.call(alone.root) and points.call(alone.root) > 1000, "the small things that were kept with its walls are all there are (%d points, %d made by themselves)" % [points.call(_city.root_of(at)), points.call(alone.root)])
	alone.drop()
	_city.fit(185.0, 130.0, 1.0, true)
	_city.settle(Vector3(middle.x + 45.0, 0.2, middle.y))
	var shaded: Array = parts.call()
	t.check(from_afar == ["Detail"] and near == ["Detail", "Fine"] and shaded == ["Detail", "Fine", "Shade"], "a block has its small things once they can be seen and its shadows where there are any (%s, %s, %s)" % [from_afar, near, shaded])
	# A phone: less of it, and never long at it.
	_city.fit(75.0, 95.0, 0.6, false)
	_city.settle(Vector3(middle.x + 900.0, 0.2, middle.y))
	_city.unhurried = true  # (what is solid round you too is a piece at a time then)
	var pieces := _pieces(Vector3(middle.x, 0.2, middle.y))
	_city.settle(Vector3(middle.x + 900.0, 0.2, middle.y))
	var again := _pieces(Vector3(middle.x, 0.2, middle.y))
	# (Twice, and the shorter time of each: a machine that is held up is so at another one.)
	var all := 0
	var longest := ""
	for piece: String in pieces:
		pieces[piece] = mini(pieces[piece], again.get(piece, pieces[piece]))
		all += pieces[piece]
		if longest == "" or pieces[piece] > pieces[longest]:
			longest = piece
	print("COST a street on a phone's step: %d blocks in %.0f ms, %d pieces, longest %.1f ms: %s" % [_city.built_count(), all / 1000.0, pieces.size(), pieces[longest] / 1000.0, longest])
	t.check(pieces.size() > 100 and pieces.keys() == again.keys() and pieces[longest] < 8000, "on a phone's step no piece of building is a long one (%.1f ms: %s)" % [pieces[longest] / 1000.0, longest])
	# Put down there with nothing round you: all the houses in front first, then their small things.
	_city.settle(Vector3(middle.x + 900.0, 0.2, middle.y))
	var here := Vector3(middle.x, 0.2, middle.y)
	var houses := range(_city._middles.size()).filter(func(number: int) -> bool: return _city._off(number, here) < _city.FRONT)
	var dressed := func() -> int: return houses.filter(func(number: int) -> bool: return _city._built.has(number) and _city._built[number].has_node("Fine")).size()
	_city._look(here, here)
	while dressed.call() == 0 and _city._work():
		pass
	var without := houses.filter(func(number: int) -> bool: return not _city._built.has(number))
	var waits: bool = _city.wanting()
	while _city._work():
		pass
	t.check(houses.size() > 3 and without.is_empty() and waits and dressed.call() > 1 and not _city.wanting(), "the houses in front of you all stand before the small things on them, and it is not all there until those are (%d blocks, %d not yet, %d with small things in the end)" % [houses.size(), without.size(), dressed.call()])
	_city.unhurried = false
	var clock := Screen.by_the_clock
	Screen.by_the_clock = true
	_city._waited = 0
	Screen._begun = Time.get_ticks_usec()
	var on_time: float = _city._allowance()
	Screen._begun -= 70000
	var late: Array[float] = []
	Screen._made_in = -1  # (nor is anything else in this picture)
	Screen._anyway_in = -1
	for n in Screen.WAITS + 1:
		_city._waited = n
		late.append(_city._allowance())
	t.check(late.slice(0, -1).max() == 0.0 and late[-1] > 0.0 and late[-1] / late.size() < on_time * 0.3, "in a picture that is much too late as it is nothing is built, but never for long (%s ms, %.1f on time)" % [late.map(func(one: float) -> float: return snappedf(one / 1000.0, 0.1)), on_time / 1000.0])
	t.check(not Screen.has_room(Screen.WAITS), "and nobody else who has waited as long builds in that picture too")
	_city._waited = 0
	_city.unhurried = true
	_city._held = true
	var dark: float = _city._allowance()
	var missing: float = _city._nearest_missing
	_city.unseen = true
	_city._nearest_missing = 0.0
	var waited_for: float = _city._allowance()
	_city._nearest_missing = missing
	_city.unseen = false
	_city.unhurried = false
	_city._held = false
	t.check(dark > on_time and _city._allowance() == 0.0, "in the dark after you are put down it takes all the time there is, and in the light no more than before (%.1f ms)" % (dark / 1000.0))
	t.check(waited_for > dark * 2.0, "and far more while the game waits for it (%.1f ms)" % (waited_for / 1000.0))
	Screen.by_the_clock = clock
	_main.quality.apply()
	_city.settle(_main.player.global_position)


## A block and what stands in for it change places over a moment in which both are there.
func _check_change(t: Node) -> void:
	var at := Vector2i(0, 0)
	var middle := _plan.middle(at)
	var near := Vector3(middle.x + 45.0, 0.2, middle.y)
	var far := Vector3(middle.x + 900.0, 0.2, middle.y)
	var number: int = _city.lots.blocks[at]["number"]
	var away := func() -> float: return _city._flags.get_pixel(number % 32, number / 32).r
	var running: bool = _city.is_processing()
	_city.set_process(false)
	_city.settle(far)
	var before: float = away.call()
	_city.settle(near)
	t.check(before < 0.1 and away.call() > 0.9 and not ChangeOver.is_on(_city.root_of(at)), "a block you are put down at is there at once")
	var block: Node3D = _city.root_of(at)
	_city._look(far, far)
	t.check(block.visible and away.call() > 0.3 and away.call() < 0.7, "one you leave goes while what stands in for it is there already")
	await _changed(t, block)
	t.check(not block.visible and away.call() < 0.1, "and is gone after that")
	_city._look(near, near)
	var coming: bool = block.visible and away.call() > 0.3 and away.call() < 0.7
	await _changed(t, block)
	var bare := true
	for part: MeshInstance3D in block.find_children("*", "MeshInstance3D", true, false):
		for i in part.get_surface_override_material_count():
			bare = bare and part.get_surface_override_material(i) == null
	t.check(coming and block.visible and away.call() > 0.9 and bare, "one that comes back does so the same way, and is as it was")
	_city._look(far, far)
	_city.settle(far)
	t.check(not _city.is_built(at) and away.call() < 0.1, "put down elsewhere meanwhile, nothing of it is left")
	# Seen from high over another part of town: what is round you is there, but not drawn.
	_city._sudden = true
	for again in 2:
		_city._look(far + Vector3.UP * 300.0, near)
		while _city._work():
			pass
	_city._sudden = false
	t.check(_city.is_built(at) and not _city.root_of(at).visible and away.call() < 0.1, "a block out of the picture is not drawn")
	_city.set_process(running)
	_city.settle(_main.player.global_position)


func _changed(t: Node, block: Node3D) -> void:
	for i in 2000:
		if not ChangeOver.is_on(block):
			return
		await t.get_tree().process_frame


# --- Who is out ---------------------------------------------------------------------------------

func _awake(role: StringName) -> int:
	return _main.npc_root.get_children().filter(func(p: Node3D) -> bool: return p.role == role and not p.is_queued_for_deletion()).size()


func _check_people(t: Node) -> void:
	var population: Node = _main.systems["population"]
	t.check(is_equal_approx(Population.at_hour([0, 10], 6.0), 0.0) and is_equal_approx(Population.at_hour([0, 10], 12.0), 5.0) and is_equal_approx(Population.at_hour([0, 10], 0.0), 5.0), "between two numbers of a table is between them")
	var middle: Dictionary = _city.lots.district_middles()
	# However the dice fall, a street is full once you are put down in it: one car that finds no
	# place is not the last.
	var downtown := _plan.pavement(middle["glasswater"])
	_main.day_night.set_time(13.0)
	_put(Vector3(downtown.x, 0.2, downtown.y))
	var full: Array[Vector2i] = []
	for throw in 40:
		for one in population.people:
			if is_instance_valid(one):
				one.queue_free()
		for car: Node3D in _main.traffic.cars():
			_main.traffic.retire(car)
		await t.frames(2)
		population._dice.seed = throw
		_main.traffic.rng.seed = throw
		population._fill(_main.player.global_position)
		full.append(Vector2i(population.people.size() + t.get_tree().get_node_count_in_group(&"passengers"), _main.traffic.cars().size()))
	var should := Vector2i(population.wanted("people", _main.player.global_position), population.wanted("cars", _main.player.global_position))
	t.check(full.all(func(many: Vector2i) -> bool: return many.x >= should.x and many.y >= should.y), "downtown at noon is as full as it should be every time (%s, of %s)" % [full, should])
	# A car comes half a look after the people. Were you put down somewhere else in between, none
	# comes where you were: it might stand right before whoever is still there.
	for car: Node3D in _main.traffic.cars():
		_main.traffic.retire(car)
	await t.frames(2)
	var here: Vector3 = _main.player.global_position
	var late: Array[int] = []
	for off: float in [Population.JUMP + 40.0, 0.0]:
		_main.player.global_position = here + Vector3(off, 0, 0)
		var before: int = _main.traffic.cars().size()
		for throw in 40:
			_main.traffic.rng.seed = throw
			population._at = here
			population._cars_due = true
			population._look_in = Population.LOOK * 0.5
			Screen._made_in = -1 - Screen.WAITS  # (nobody has had a turn for long, so this is one however late the picture is)
			population._process(0.0)
		late.append(_main.traffic.cars().size() - before)
	_put(here)
	t.check(late[0] == 0 and late[1] > 0, "put down elsewhere between a look and its car, none comes to where you were (%d in 40 goes; where you still are, %d)" % late)
	var out := {}
	for district: String in ["glasswater", "lantern_row", "banyan_gardens"]:
		var on := _plan.pavement(middle[district])
		for hour: float in [3.0, 13.0, 22.0]:
			_main.day_night.set_time(hour)
			_put(Vector3(on.x, 0.2, on.y))
			for one in population.people:
				if is_instance_valid(one):
					one.queue_free()
			for car: Node3D in _main.traffic.cars():
				_main.traffic.retire(car)
			await t.frames(2)
			population._fill(_main.player.global_position)
			out["%s %d" % [district, hour]] = Vector2i(population.people.size(), _main.traffic.cars().size())
	print("COST people and cars about: %s" % out)
	t.check(out["glasswater 13"].x > 3 * out["glasswater 3"].x and out["glasswater 13"].x > out["glasswater 22"].x, "the offices are busy at noon and empty at night")
	t.check(out["lantern_row 22"].x > out["lantern_row 13"].x and out["lantern_row 22"].x > out["glasswater 22"].x, "the strip fills at night")
	t.check(out["banyan_gardens 13"].x < out["glasswater 13"].x and out["banyan_gardens 13"].y < out["glasswater 13"].y, "a street of houses is quieter than downtown")
	_main.quality.hold(1)
	var fewer: int = population.wanted("people", _main.player.global_position)
	_main.quality.hold(4)
	t.check(fewer < population.wanted("people", _main.player.global_position), "and a phone has fewer of them")
	# Walking on for a while: whoever comes out does it where you do not see it.
	_main.day_night.set_time(13.0)
	var known := {}
	for one: Node in _main.npc_root.get_children() + _main.traffic.cars():
		known[one] = true
	var came := 0
	var seen_to := 0
	var from := _plan.pavement(middle["glasswater"])
	_put(Vector3(from.x, 0.2, from.y))
	await t.frames(5)
	for n in 240:
		_main.player.global_position.x += 0.25
		await t.frames(1)
		for one: Node3D in _main.npc_root.get_children() + _main.traffic.cars():
			if not known.has(one):
				known[one] = true
				came += 1
				if n > 10 and not population._unseen(one.global_position, population.CARS if one.is_in_group("on_wheels") else population.PEOPLE):
					seen_to += 1
	t.check(came > 0 and seen_to <= came / 20, "people and cars come out where you do not see it (%d came, %d in plain sight)" % [came, seen_to])


func _check_names(t: Node) -> void:
	var name_of: Node = _main.systems["district_name"]
	var middle: Dictionary = _city.lots.district_middles()
	var told: Array[String] = []
	for district: String in ["port_callan", "kiln_yard"]:
		var on := _plan.pavement(middle[district])
		_put(Vector3(on.x, 0.2, on.y))
		for n in 180:
			await t.frames(1)
			if name_of._label.modulate.a > 0.5 and not told.has(name_of._label.text):
				told.append(name_of._label.text)
	t.check(told.has("Port Callan") and told.has("Kiln Yard"), "coming into a district its name is said (%s)" % [told])
	await t.frames(400)
	t.check(name_of._label.modulate.a == 0.0, "once, and then it is gone")


# --- Crossing it -------------------------------------------------------------------------------

## From the north end to the south at 30 m/s: how long the longest work of a frame is, how much
## is kept, and that there is always something in front of you.
func _check_crossing(t: Node, before: float) -> void:
	var box := _plan.bounds()
	_main.day_night.set_time(13.0)
	_main.player.set_physics_process(false)
	var x := _plan.node(Vector2i(-3, 0)).x
	_put(Vector3(x, 0.3, box.position.y + 40.0))
	await t.frames(120)
	_city.longest_step = 0
	var most := 0
	var missing := 0
	var looks := 0
	var longest := 0
	var times: Array[int] = []
	var metres := 0.0
	while metres < box.size.y - 80.0:
		metres += FAST / 60.0
		_main.player.global_position = Vector3(x, 0.3, box.position.y + 40.0 + metres)
		_main.camera_rig.yaw = PI
		var from := Time.get_ticks_usec()
		await t.get_tree().process_frame
		_city._process(1.0 / 60.0)  # (its own work once more, timed by itself)
		var took := Time.get_ticks_usec() - from
		times.append(took)
		longest = maxi(longest, took)
		most = maxi(most, _city.built_count())
		if looks % 30 == 0:
			for block in _plan.blocks_near(Vector2(x, _main.player.global_position.z), 45.0):
				if not _city.is_built(block):
					missing += 1
		looks += 1
	times.sort()
	print("COST crossing at %d m/s: longest single step of building %.1f ms, longest frame %.1f ms, 99th of a hundred %.1f ms, middle %.1f ms; at most %d blocks at once" % [FAST, _city.longest_step / 1000.0, longest / 1000.0, times[int(times.size() * 0.99)] / 1000.0, times[times.size() / 2] / 1000.0, most])
	t.check(missing == 0, "driving through at %d m/s every block beside you is there in time (%d were not)" % [FAST, missing])
	t.check(most < 140, "and those behind you are gone again (%d at most of %d)" % [most, _plan.blocks.size()])
	t.check(_city.longest_step < 25000, "no piece of the work is a long one (%.1f ms)" % (_city.longest_step / 1000.0))
	# Kept in memory: what a street in the middle has loaded.
	var loaded := Performance.get_monitor(Performance.MEMORY_STATIC)
	print("COST memory: %.0f MB for the world, %d blocks loaded" % [(loaded - before) / 1048576.0, _city.built_count()])
	_main.player.set_physics_process(true)


## The device stops for a second while a block is being finished (a page making its scripts
## faster does that once, soon after it opens): the city goes on with the next picture.
func _check_a_stall(t: Node) -> void:
	_main.player.set_physics_process(false)
	var box := _plan.bounds()
	_put(Vector3(_plan.node(Vector2i(-3, 0)).x, 0.3, box.position.y + 40.0))
	for k in 5:  # (what is made at once, being put there, is owed by nobody)
		await t.get_tree().process_frame
	var stalled := [0]
	var stall := func(_block: Vector2i) -> void:
		OS.delay_msec(1000)
		stalled[0] += 1
	_city.block_built.connect(stall, CONNECT_ONE_SHOT)
	for k in 600:
		if stalled[0] > 0:
			break
		await t.get_tree().process_frame
	var left: int = _city._wanted.size()
	var stands: int = _city.built_count()
	var pictures := 0
	while _city.built_count() == stands and pictures < 900:  # (pictures, not steps: of those there are many at once after it)
		await t.get_tree().process_frame
		pictures += 1
	t.check(stalled[0] == 1 and left > 0 and pictures < 900, "when the device stands still for a second in the middle of it, the city does not owe that second (the next block stands %d pictures later, %d to go)" % [pictures, left])
	_main.player.set_physics_process(true)


# --- What was kept before it grew ---------------------------------------------------------------

func _check_old_save(t: Node) -> void:
	var data: Dictionary = _main.build_save_data()
	data["systems"] = {}  # (as from before there were any)
	# In the middle of what is now a building, and in the country that is now a district, up
	# where its ground was.
	var lot: Dictionary = {}
	for b: Dictionary in _city.lots.by_number:
		for one: Dictionary in b["lots"]:
			if one["kind"] == "skyscraper":
				lot = one
	var inside: Vector3 = (lot["at"] as Transform3D) * Vector3(0, 0.1, float(lot["d"]) * 0.5)
	data["player"]["pos"] = [inside.x, 9.0, inside.z]
	var parked: Dictionary = data["world"]["vehicles"]["vehicle:1"]
	parked["pos"] = [inside.x, 0.2, inside.z]
	data["world"]["vehicles"]["taken:1"] = {"vehicle": "base.hatchback", "pos": [inside.x + 2.0, 9.0, inside.z], "rot": 0.0}
	GameState.write_save(data)
	t.check(_main.load_game(), "a save from before the city grew loads")
	await t.frames(30)
	var player: Vector3 = _main.player.global_position
	t.check(not _city.lots.inside_building(player) and absf(player.y - CityPlan.CURB_HEIGHT) < 0.2 and _plan.block_at(Vector2(player.x, player.z)) != Vector2i.MAX, "you were where there is a tower now: you stand on the pavement beside it (%s from %s)" % [player, inside])
	var cars: Array[Vector3] = []
	for key: String in ["vehicle:1", "taken:1"]:
		cars.append(_main._find_by_key(key).global_position)
	var on_street := cars.filter(func(at: Vector3) -> bool: return _plan.block_at(Vector2(at.x, at.z)) == Vector2i.MAX and absf(at.y) < 0.3)
	t.check(on_street.size() == 2 and cars[0].distance_to(cars[1]) > 4.0, "and both cars are on the street, not on one another (%s)" % [cars])
	# From now on where you are is where you stay.
	var here := (lot["at"] as Transform3D) * Vector3(0, 0.1, -3.0)
	_put(here)
	_main.save_game()
	_put(Vector3(2.5, 0.1, 22))
	_main.load_game()
	await t.frames(5)
	t.check(Vector2(_main.player.global_position.x - here.x, _main.player.global_position.z - here.z).length() < 0.5, "a save of today has you where you were")
	DirAccess.remove_absolute(GameState.save_path)


func _check_towns(t: Node) -> void:
	_main.day_night.set_time(13.0)
	for kind: String in ["town", "village"]:
		var town: Dictionary = _main.world_gen.roads.settlements.filter(func(s: Dictionary) -> bool: return s["kind"] == kind)[0]
		_put(Vector3(town["center"].x, float(town["height"]) + 0.5, town["center"].y))
		await t.frames(60)
		var there: Array = _main.systems["population"].people.filter(func(one: Variant) -> bool: return is_instance_valid(one) and one.is_inside_tree() \
				and Vector2(one.global_position.x, one.global_position.z).distance_to(town["center"]) < float(town["radius"]) + 10.0)
		var sunk := there.filter(func(one: Node3D) -> bool: return absf(one.global_position.y - float(town["height"])) > 0.4)
		t.check(there.size() >= (10 if kind == "town" else 4) and sunk.is_empty(), "there are people in a %s, on its ground (%d in %s of %d out, %d off it)" % [kind, there.size(), town["name"], _main.systems["population"].people.size(), sunk.size()])
