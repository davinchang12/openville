extends RefCounted
## Builds the towns and villages of a RoadNetwork: houses along the roads that run
## through them, a row of shops at each town center, street lamps, and a name sign where
## each road comes in. Villages also get a ring of houses around their center.
##
## Buildings stand on the settlement's leveled ground and keep clear of every road.
## Each settlement is one batched mesh with its own collision, so far ones are cheap.

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const StreetKit := preload("res://core/street_kit.gd")

## Facade distance from the road's center line.
const SHOP_SETBACK := 8.2
const HOUSE_SETBACK := 10.0
const SHOP_WIDTH := 6.0
const SHOP_DEPTH := 12.0


## Returns a node holding every settlement (each child has "buildings" and "shops" counts
## as meta). Its "vendor_spots" meta lists
## {item, pos, yaw, key} for the caller to spawn, its "buildings" meta every footprint as
## {center: Vector2, radius, settlement}, its "destinations" meta every delivery spot as
## {name (shop, or "" for a house), place (settlement), pos}.
static func build(net: RefCounted, style: Dictionary, vendors: Array, seed_value: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Settlements"
	var vendor_spots: Array[Dictionary] = []
	var buildings: Array[Dictionary] = []
	# Places a delivery can go: {name, place, pos} in front of a town shop or village house.
	var destinations: Array[Dictionary] = []
	var gate_count: int = net.nodes.size() - net.settlements.size()
	var shop_names: Array = style.get("shop_names", ["SHOP"])
	var name_index := 7
	# Where people walk up and down, in front of the houses: {town, points: four of them}.
	var rounds: Array[Dictionary] = []
	for index in net.settlements.size():
		var town: Dictionary = net.settlements[index]
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value + index * 7919
		var node := Node3D.new()
		node.name = String(town["name"]).replace(" ", "")
		var collision := StaticBody3D.new()
		node.add_child(collision)
		var labels := Node3D.new()
		node.add_child(labels)
		var batch := MeshBatcher.new()
		batch.sorts = true
		var kit := StreetKit.new(batch, collision, labels, rng, style)
		var center: Vector2 = town["center"]
		var h: float = town["height"]
		var radius: float = town["radius"]
		var is_town := String(town["kind"]) == "town"
		var placed: Array[Dictionary] = []
		var shops := 0
		for road in _roads_through(net, gate_count + index):
			var line: Array[Vector3] = road
			# Shops line the first stretch of road out of a town's center.
			var shop_end := radius * 0.5 if is_town else 0.0
			for side in [1.0, -1.0]:
				var along := 10.0
				while along < shop_end:
					var spot := _spot(line, along)
					if spot.is_empty():
						break
					var s: Vector3 = spot["side"] * side
					var facade: Vector3 = spot["pos"] + s * SHOP_SETBACK
					if _fits(net, placed, facade, s, SHOP_WIDTH, SHOP_DEPTH, center, radius):
						kit.push(StreetKit.at(Vector3(facade.x, h, facade.z), rad_to_deg(atan2(s.x, s.z))))
						kit.ruko(SHOP_WIDTH, rng.randi_range(2, 3), String(shop_names[name_index % shop_names.size()]))
						kit.pop()
						var front: Vector3 = spot["pos"] + s * (net.HALF_WIDTH + 2.4)
						destinations.append({"name": String(shop_names[name_index % shop_names.size()]), "place": town["name"], "pos": Vector3(front.x, h + 0.12, front.z)})
						name_index += 1
						shops += 1
						_claim(placed, facade, s, SHOP_WIDTH, SHOP_DEPTH)
						# Sidewalk in front of the shop.
						var walk: Vector3 = spot["pos"] + s * (net.HALF_WIDTH + 1.85)
						kit.push(StreetKit.at(Vector3(walk.x, h, walk.z), rad_to_deg(atan2(s.x, s.z))))
						kit.add("box", Vector3(SHOP_WIDTH, 0.12, 3.3), Vector3(0, 0.06, 0), "sidewalk", "concrete")
						kit.pop()
					along += SHOP_WIDTH
				# Houses further out.
				along = maxf(shop_end + 6.0, 12.0)
				while along < radius:
					var spot := _spot(line, along)
					if spot.is_empty():
						break
					var w := rng.randf_range(7.5, 10.0)
					var d := rng.randf_range(8.0, 10.0)
					var s: Vector3 = spot["side"] * side
					var facade: Vector3 = spot["pos"] + s * HOUSE_SETBACK
					if _fits(net, placed, facade, s, w, d, center, radius):
						kit.push(StreetKit.at(Vector3(facade.x, h, facade.z), rad_to_deg(atan2(s.x, s.z))))
						kit.house(w, d, 1 if rng.randf() < 0.65 else 2)
						kit.pop()
						var door: Vector3 = facade - s * 2.0
						destinations.append({"name": "", "place": town["name"], "pos": Vector3(door.x, h, door.z)})
						_claim(placed, facade, s, w, d)
					along += rng.randf_range(15.0, 19.0)
			rounds.append_array(_rounds(net, line, town, shop_end))
			# Lamps on the right-hand side, and the name sign where the road comes in.
			var lamp_at := 14.0
			while lamp_at < radius:
				var spot := _spot(line, lamp_at)
				if spot.is_empty():
					break
				var s: Vector3 = spot["side"]
				var p: Vector3 = spot["pos"] + s * (net.HALF_WIDTH + 1.2)
				kit.lamp_post(Vector3(p.x, h, p.z), -s)
				lamp_at += 30.0
			var entry := _spot(line, radius + 10.0)
			if not entry.is_empty():
				var outward: Vector3 = entry["forward"]
				var right_in := Vector3(outward.z, 0, -outward.x)  # right of a driver coming in
				var p: Vector3 = entry["pos"] + right_in * (net.HALF_WIDTH + 1.6)
				kit.push(StreetKit.at(p, rad_to_deg(atan2(-outward.x, -outward.z))))
				kit.place_sign(String(town["name"]).to_upper())
				kit.pop()
		if not is_town:
			# A ring of houses facing the village center.
			for k in 9:
				var a := k * TAU / 9.0 + rng.randf() * 0.3
				var p := Vector3(center.x + cos(a) * radius * 0.6, h, center.y + sin(a) * radius * 0.6)
				var s := (p - Vector3(center.x, h, center.y)).normalized()  # away from the center
				var w := rng.randf_range(7.5, 9.5)
				var d := rng.randf_range(8.0, 9.5)
				if _fits(net, placed, p, s, w, d, center, radius):
					kit.push(StreetKit.at(p, rad_to_deg(atan2(s.x, s.z))))
					kit.house(w, d, 1)
					kit.pop()
					_claim(placed, p, s, w, d)
		elif not vendors.is_empty():
			var first: Array[Vector3] = _roads_through(net, gate_count + index)[0]
			var spot := _spot(first, 13.0)
			if not spot.is_empty():
				var s: Vector3 = -spot["side"]
				var p: Vector3 = spot["pos"] + s * (net.HALF_WIDTH + 1.9)
				vendor_spots.append({"item": String(vendors[index % vendors.size()]), "pos": Vector3(p.x, h + 0.12, p.z),
					"yaw": rad_to_deg(atan2(-s.x, -s.z)), "key": "town:%s:vendor" % town["name"]})
		for b in placed:
			b["settlement"] = town["name"]
			buildings.append(b)
		kit.dress_sides()
		node.add_child(batch.build_with_far("Buildings", 400.0))
		var occ := kit.build_occluder()
		if occ:
			node.add_child(occ)
		node.set_meta("buildings", placed.size())
		node.set_meta("shops", shops)
		root.add_child(node)
	root.set_meta("vendor_spots", vendor_spots)
	root.set_meta("destinations", destinations)
	root.set_meta("rounds", rounds)
	root.set_meta("buildings", buildings)
	return root


## Stretches of roadside, short enough that the road's bends do not matter, clear of the
## other roads. In front of the shops that is their pavement.
static func _rounds(net: RefCounted, line: Array[Vector3], town: Dictionary, shop_end: float) -> Array[Dictionary]:
	const LONG := 22.0
	var out: Array[Dictionary] = []
	for side: float in [1.0, -1.0]:
		var along := 12.0
		while along + LONG < float(town["radius"]):
			var from := _spot(line, along)
			var to := _spot(line, along + LONG)
			if from.is_empty() or to.is_empty():
				break
			var points: Array[Vector3] = []
			var clear := true
			for one: Array in [[from, 2.0], [to, 2.0], [to, 2.9], [from, 2.9]]:
				var p: Vector3 = one[0]["pos"] + one[0]["side"] * side * (net.HALF_WIDTH + float(one[1]))
				points.append(Vector3(p.x, float(town["height"]) + (0.12 if along + LONG * 0.5 < shop_end else 0.0), p.z))
				clear = clear and net.distance(p.x, p.z) > net.HALF_WIDTH + 0.8
			if clear:
				out.append({"town": town["name"], "points": points})
			along += LONG + 2.0
	return out


## Every road touching a settlement node, as points ordered from the center outward.
static func _roads_through(net: RefCounted, node_index: int) -> Array:
	var out: Array = []
	for edge in net.edges:
		if edge["a"] != node_index and edge["b"] != node_index:
			continue
		var line: Array[Vector3] = []
		for p in edge["points"]:
			line.append(p)
		if edge["b"] == node_index:
			line.reverse()
		out.append(line)
	return out


## Position, direction of travel (outward) and the unit vector to its right, a given
## distance along a line. {} past its end.
static func _spot(line: Array[Vector3], distance: float) -> Dictionary:
	var walked := 0.0
	for k in line.size() - 1:
		var a := line[k]
		var b := line[k + 1]
		var length := Vector2(b.x - a.x, b.z - a.z).length()
		if walked + length >= distance:
			var t := (distance - walked) / maxf(length, 0.001)
			var forward := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
			return {"pos": a.lerp(b, t), "forward": forward, "side": Vector3(-forward.z, 0, forward.x)}
		walked += length
	return {}


## Corners of a building whose facade is centered at `facade`, extending `depth` along s.
static func _corners(facade: Vector3, s: Vector3, width: float, depth: float) -> Array[Vector2]:
	var along := Vector3(-s.z, 0, s.x)
	var out: Array[Vector2] = []
	for c: Vector2 in [Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(-0.5, 1), Vector2(0.5, 1)]:
		var p := facade + along * width * c.x + s * depth * c.y
		out.append(Vector2(p.x, p.z))
	return out


## True if the building stays on the settlement's level ground, clear of every road and of
## the buildings already placed.
static func _fits(net: RefCounted, placed: Array[Dictionary], facade: Vector3, s: Vector3, width: float, depth: float, center: Vector2, radius: float) -> bool:
	var mid := Vector2(facade.x + s.x * depth * 0.5, facade.z + s.z * depth * 0.5)
	var corners := _corners(facade, s, width, depth)
	for c in corners:
		if c.distance_to(center) > radius - 2.0:
			return false
		if net.distance(c.x, c.y) < net.HALF_WIDTH + 1.5:
			return false
	if net.distance(mid.x, mid.y) < net.HALF_WIDTH + 1.5:
		return false
	# Shrunk a little so a row of shops can stand wall to wall.
	var mine := _shrink(corners, mid, 0.25)
	for b in placed:
		if mid.distance_to(b["center"]) < Vector2(width, depth).length() * 0.5 + b["radius"] and _overlap(mine, _shrink(b["corners"], b["center"], 0.25)):
			return false
	return true


static func _shrink(corners: Array[Vector2], mid: Vector2, amount: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for c in corners:
		out.append(c + (mid - c).normalized() * amount)
	return out


## Separating-axis test for two rectangles given as corners [a, b, c, d] (a-b and a-c edges).
static func _overlap(p: Array[Vector2], q: Array[Vector2]) -> bool:
	for rect in [p, q]:
		for axis in [(rect[1] - rect[0]).normalized(), (rect[2] - rect[0]).normalized()]:
			var p_lo := INF
			var p_hi := -INF
			var q_lo := INF
			var q_hi := -INF
			for c in p:
				p_lo = minf(p_lo, c.dot(axis))
				p_hi = maxf(p_hi, c.dot(axis))
			for c in q:
				q_lo = minf(q_lo, c.dot(axis))
				q_hi = maxf(q_hi, c.dot(axis))
			if p_hi <= q_lo or q_hi <= p_lo:
				return false
	return true


static func _claim(placed: Array[Dictionary], facade: Vector3, s: Vector3, width: float, depth: float) -> void:
	placed.append({
		"center": Vector2(facade.x + s.x * depth * 0.5, facade.z + s.z * depth * 0.5),
		"radius": Vector2(width, depth).length() * 0.5,
		"corners": _corners(facade, s, width, depth),
	})
