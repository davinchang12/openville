extends RefCounted
## What a city's houses end in (core/rooftops.gd): no two side by side are stamped from one die,
## nothing on a roof hangs in the air or stands in another thing, and a house is the same one from
## across the city as from the street before it.

const Buildings := preload("res://core/city_buildings.gd")
const CityBlock := preload("res://core/city_block.gd")
const CityFar := preload("res://core/city_far.gd")
const CityLots := preload("res://core/city_lots.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Rooftops := preload("res://core/rooftops.gd")
const Shophouse := preload("res://core/shophouse.gd")
const Spotter := preload("res://core/spotter.gd")
const StreetKit := preload("res://core/street_kit.gd")
const StreetTrees := preload("res://core/street_trees.gd")

## Between two places on a roof that are looked at (m).
const STEP := 0.5
## So much higher or lower (m) is not the same: more than a parapet, which from afar is as high and has
## no thickness. (A tower's ribs and ledges are a row of these places round every step of it.)
const UNLIKE := 1.1

var _lots: CityLots


func run(t: Node) -> void:
	t.small_bayport(false)
	var from := Time.get_ticks_usec()
	_lots = CityLots.new(Content.regions["bayport"]["city"])
	print("COST Bayport is laid out in %.0f ms" % ((Time.get_ticks_usec() - from) / 1000.0))
	_check_things(t)
	_check_neighbours(t)
	_check_standing(t)
	_check_both(t)
	_check_landing(t)
	_check_over_towers(t)
	_check_gardens(t)
	_check_cost(t)
	_check_shophouses(t)
	_check_trees(t)
	_check_where_trees_stand(t)
	t.small_bayport()


## Each thing as it is drawn stays on the ground it says it takes, and stands on it.
func _check_things(t: Node) -> void:
	var wrong := []
	var dear := []
	for what: String in Rooftops.THINGS:
		var thing: Dictionary = Rooftops.THINGS[what]
		var foot: Vector2 = thing["foot"]
		for tint in (thing["tints"] as Array).size():
			var low := INF
			var points := 0
			for how in 3:
				var made := Rooftops.shape(what, tint, how)
				for p: Vector3 in made[0]:
					low = minf(low, p.y)
					if not what.begins_with("garden") and (absf(p.x) > foot.x * 0.5 + 0.08 or absf(p.z) > foot.y * 0.5 + 0.08):
						wrong.append("%s reaches %s" % [what, p])
				points += made[0].size()
				if how == 0 and made[0].size() > 60 * 3:
					dear.append("%s %d" % [what, made[0].size() / 3])
			if points == 0 or absf(low) > 0.02:
				wrong.append("%s begins at %.2f" % [what, low])
	t.check(wrong.is_empty(), "what stands on roofs stands on its own feet and in its own place (%d kinds; not: %s)" % [Rooftops.THINGS.size(), wrong.slice(0, 4)])
	t.check(dear.is_empty(), "and is a few triangles each from afar (not: %s)" % [dear])
	# Between 75 m and where the far city begins a thing is drawn without its small parts.
	var hanging := []
	for what: String in Rooftops.THINGS:
		hanging.append_array(_hanging(what))
	t.check(hanging.is_empty(), "and nothing on them hangs in the air where its small parts are no longer drawn (not: %s)" % [hanging])


## The parts of a thing, without the small ones, that neither stand on the roof nor touch one that does.
func _hanging(what: String) -> Array:
	# (Washing hangs on lines, too thin to be seen from there.)
	var reach := 0.7 if what == "laundry" else 0.25
	var held: Array[AABB] = []
	var left: Array[AABB] = []
	for part: Array in Rooftops.THINGS[what]["parts"]:
		var size: Vector3 = part[1]
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(float(part[4]) if part.size() > 4 else 0.0))
		var box := Transform3D(tilt, part[2]) * AABB(Vector3(-size.x * 0.5, 0, -size.z * 0.5), size)
		if box.position.y < 0.12:
			held.append(box)
		else:
			left.append(box)
	var before := -1
	while before != left.size():
		before = left.size()
		for box: AABB in left.duplicate():
			if held.any(func(other: AABB) -> bool: return other.grow(reach).intersects(box)):
				held.append(box)
				left.erase(box)
	return left.map(func(box: AABB) -> String: return "%s at %.1f m" % [what, box.position.y])


## Along a row of shops: how high each is, what its roof is, how that is covered and what is on it.
func _check_neighbours(t: Node) -> void:
	var pairs := 0
	var same := 0
	var roofs := {}
	var hotels := {}
	var pools := Vector2i.ZERO
	for b: Dictionary in _lots.by_number:
		var before := []
		for lot: Dictionary in b["lots"]:
			if lot["kind"] == "hotel":
				hotels[Buildings.masses(lot).size() * 100 + int(lot["floors"])] = true
				pools += Vector2i(int(Buildings.atop(lot).any(func(thing: Array) -> bool: return thing[0] == "pool")), 1)
			if not lot["kind"] in ["shop", "hall"]:
				before = []
				continue
			var over := Buildings.over_shop(lot)
			roofs[over["roof"]] = roofs.get(over["roof"], 0) + 1
			var now := [lot["floors"], over["roof"], over["deck"], (over["things"] as Array).map(func(thing: Array) -> String: return thing[0])]
			if not before.is_empty():
				pairs += 1
				same += int(now == before)
			before = now
	print("  roofs of Bayport's shops: %s" % [roofs])
	t.check(pairs > 500 and same * 100 < pairs, "no two shops side by side have the same roof (%d pairs, %d alike)" % [pairs, same])
	var known := {}
	for front: String in Rooftops.OVER:
		known.merge(Rooftops.OVER[front])
		known.merge(Rooftops.CORNER[front])
	known.erase("ridge")  # (Jakarta's)
	t.check(known.keys().all(func(roof: String) -> bool: return roofs.get(roof, 0) > 10), "and every kind of roof there is, is there")
	t.check(hotels.size() >= 6, "hotels come in several shapes (%d)" % hotels.size())
	t.check(pools.x * 8 > pools.y and pools.x < pools.y, "some have a pool on the roof (%d of %d)" % [pools.x, pools.y])


## Every thing on every roof of the city: on something flat, clear of its edge, of what rises
## there and of each other.
func _check_standing(t: Node) -> void:
	var hangs: Array[String] = []
	var in_another: Array[String] = []
	var many := 0
	for b: Dictionary in _lots.by_number:
		for lot: Dictionary in b["lots"]:
			var masses := Buildings.masses(lot)
			var grounds: Array[Rect2] = []
			var heights: Array[float] = []
			for thing: Array in Buildings.atop(lot):
				if String(thing[0]) in ["stack", "flue"] or String(thing[0]).begins_with("garden"):
					continue  # (these stand in a roof, or are a garden's)
				many += 1
				var at: Vector3 = (thing[1] as Transform3D).origin
				var foot := Rooftops._foot(thing[0], roundi((thing[1] as Transform3D).basis.get_euler().y / (PI * 0.5)))
				var on := Rect2(Vector2(at.x, at.z) - foot * 0.5, foot)
				var stands := false
				for m: Dictionary in masses:
					var size: Vector3 = m["size"]
					var ground := Rooftops.ground_of(m, 0.0)
					var top: float = (m["at"] as Vector3).y + size.y
					if m.has("shape") or m["look"] == Buildings.SHINES:
						continue
					if absf(at.y - top) < 0.45 and not m.has("lid") and ground.grow(0.01).encloses(on):
						stands = true
					elif (m["at"] as Vector3).y < at.y + 0.5 and top > at.y + 0.5 and ground.grow(-0.05).intersects(on):
						in_another.append("%s of a %s in a wall" % [thing[0], lot["kind"]])
				if not stands:
					hangs.append("%s of a %s, %s" % [thing[0], lot["kind"], at])
				for k in grounds.size():
					if absf(heights[k] - at.y) < 1.0 and grounds[k].grow(-0.05).intersects(on):
						in_another.append("%s of a %s" % [thing[0], lot["kind"]])
				grounds.append(on)
				heights.append(at.y)
	t.check(many > 2000 and hangs.is_empty(), "all %d things on the city's roofs stand on one (not %d: %s)" % [many, hangs.size(), hangs.slice(0, 4)])
	t.check(in_another.is_empty(), "and none in a wall or in another (%d: %s)" % [in_another.size(), in_another.slice(0, 4)])


## A few of each kind of house, seen straight from above: as high up close as from afar.
func _check_both(t: Node) -> void:
	var some := {}
	for b: Dictionary in _lots.by_number:
		for lot: Dictionary in b["lots"]:
			var kind := String(lot["kind"])
			if kind in ["shop", "hall"]:
				kind = "shop, " + String(Buildings.over_shop(lot)["roof"])
			elif kind == "skyscraper":
				kind = "skyscraper, " + String(Buildings.OfficeTowers.tower(lot)["crowns"][0]["kind"]) if not Buildings.OfficeTowers.tower(lot)["crowns"].is_empty() else "skyscraper"
			elif not kind in ["hotel", "tower", "office", "club", "warehouse", "workshop"]:
				continue
			var those: Array = some.get_or_add(kind, [])
			if those.size() < 5:
				those.append([lot, b])
	var kinds := some.keys()
	kinds.sort()
	for kind: String in kinds:
		var off := 0.0
		var tallest := 0.0
		var where := ""
		for one: Array in some[kind]:
			var lot: Dictionary = one[0]
			var near := _heights(lot, _near(lot, one[1]))
			var far := _heights(lot, _far(lot))
			var differ := 0
			var high := Vector2.ZERO
			for k in near.size():
				differ += int(absf(near[k] - far[k]) > UNLIKE)
				high = high.max(Vector2(near[k], far[k]))
			if float(differ) / near.size() > off:
				off = float(differ) / near.size()
				where = _where(lot, near, far)
			tallest = maxf(tallest, absf(high.x - high.y))
		print("  %s: up to %.0f %% of its roof is not as high from afar, its top %.1f m%s" % [kind, off * 100.0, tallest, where])
		# (A fifth: ribs and ledges a hand wide go round the steps and screens of a tower's crown, and are
		# left out from afar. They are up to 16 % of the places on it, and less than a pixel from there.)
		t.check(off < 0.2 and tallest < 1.5, "a %s is the same one from near and from far (%.0f %%, %.1f m)" % [kind, off * 100.0, tallest])


## A few of each roof that covers a shop: who comes down on it stands on what one sees of it.
func _check_landing(t: Node) -> void:
	var some := {}
	for b: Dictionary in _lots.by_number:
		for lot: Dictionary in b["lots"]:
			if lot["kind"] != "shop" or lot.has("room"):
				continue
			var roof := String(Buildings.over_shop(lot)["roof"])
			var those: Array = some.get_or_add(roof, [])
			if not roof in Rooftops.COVERS or those.size() >= 5:
				continue
			those.append(lot)
			var seen := _heights(lot, _near(lot, b))
			var firm := _heights(lot, _solid(lot, b))
			var across := int(float(lot["w"]) / STEP)
			var down := int(float(lot["d"]) / STEP)
			var places := 0
			var sinks := 0
			var most := 0.0
			for k in seen.size():
				# (Clear of its edge: what stands along the front is no roof.)
				if k % across in [0, 1, across - 2, across - 1] or k / across < 3 or k / across > down - 3:
					continue
				places += 1
				sinks += int(absf(seen[k] - firm[k]) > 0.7)
				most = maxf(most, seen[k] - firm[k])
			print("  %s, %.1f m wide: %d of %d places are not where one stands, %.1f m at the most" % [roof, lot["w"], sinks, places, most])
			t.check(sinks * 100 < places * 15, "one stands on a %s roof and not in it (%d of %d places)" % [roof, sinks, places])


## What is solid of a lot's building, as faces: the tops of its boxes, and its roofs.
func _solid(lot: Dictionary, b: Dictionary) -> PackedVector3Array:
	var body := StaticBody3D.new()
	var labels := Node3D.new()
	var kit := CityBlock.kit_for(_lots, b, MeshBatcher.new(), body, labels, Callable())
	kit.with_looks = false
	CityBlock.put_lot(kit, lot)
	var out := PackedVector3Array()
	for one: Node in body.get_children():
		var held := one as CollisionShape3D
		if held == null:
			continue
		if held.shape is BoxShape3D:
			var half: Vector3 = (held.shape as BoxShape3D).size * 0.5
			var corners: Array[Vector3] = [Vector3(-half.x, half.y, -half.z), Vector3(half.x, half.y, -half.z), Vector3(half.x, half.y, half.z), Vector3(-half.x, half.y, half.z)]
			for k: int in [0, 1, 2, 0, 2, 3]:
				out.append(held.transform * corners[k])
		elif held.shape is ConvexPolygonShape3D:
			var points := (held.shape as ConvexPolygonShape3D).points
			var apart: Array[Vector3] = []
			for p in points:
				if not apart.has(p):
					apart.append(p)
			if apart.size() > 8:
				out.append_array(held.transform * points)
				continue
			# (A tooth of a saw is told by its upright sides alone: what goes from the one to the other
			# is solid as well. The highest of all there can be between its corners is its top.)
			for i in apart.size():
				for j in i:
					for k in j:
						out.append_array([held.transform * apart[i], held.transform * apart[j], held.transform * apart[k]])
	labels.free()
	body.free()
	return out


## Whoever flies over the towers by how high they are said to be flies over their masts too.
func _check_over_towers(t: Node) -> void:
	var many := 0
	var worst := 0.0
	var hidden := 0.0
	for b: Dictionary in _lots.by_number:
		for lot: Dictionary in b["lots"]:
			if lot["kind"] != "skyscraper":
				continue
			many += 1
			var top := (lot["at"] as Transform3D).origin.y + Buildings.top(lot)
			for p in _far(lot):
				worst = maxf(worst, p.y - top)
			for p in _solid(lot, b):
				hidden = maxf(hidden, p.y - top)
	t.check(many > 5 and worst < Spotter.OVER_ROOFS - 3.0, "a helicopter clears the masts of the %d towers (they end %.1f m over them)" % [many, worst])
	t.check(hidden < 0.5, "and nothing solid is higher than they are said to be (%.1f m)" % hidden)


## The lawn of every house goes from the pavement to its hedge, once, and what is paved lies in the garden.
func _check_gardens(t: Node) -> void:
	var many := 0
	var shallow := INF
	var wrong: Array[String] = []
	for b: Dictionary in _lots.by_number:
		for lot: Dictionary in b["lots"]:
			if lot["kind"] != "villa":
				continue
			many += 1
			var d: float = lot["d"]
			shallow = minf(shallow, d)
			var to := 0.0
			for one: Array in Buildings.Villas.garden_from_afar(lot):
				if one[0] != "mat":
					continue
				var on: Transform3D = one[1]
				var from := on.origin.z - on.basis.z.z * 0.5
				if one[3]:
					if on.basis.z.z <= 0.0 or absf(from - to) > 0.01:
						wrong.append("a lawn from %.1f after %.1f, %.1f m deep" % [from, to, d])
					to = from + on.basis.z.z
				elif from + on.basis.z.z > d - 0.5:
					wrong.append("paving to %.1f of %.1f m" % [from + on.basis.z.z, d])
			if absf(to - d) > 0.01:
				wrong.append("a lawn to %.1f of %.1f m" % [to, d])
	print("  the shallowest of %d gardens is %.1f m deep, house and all" % [many, shallow])
	t.check(many > 100 and wrong.is_empty(), "the ground of every garden lies there once and ends at its hedge (%d not: %s)" % [wrong.size(), wrong.slice(0, 4)])


## Where on a lot the one is not as high as the other, and by how much, for whoever has to mend it.
func _where(lot: Dictionary, near: PackedFloat32Array, far: PackedFloat32Array) -> String:
	var across := int(float(lot["w"]) / STEP)
	var box := Rect2()
	var sums := Vector2.ZERO
	var many := 0
	for k in near.size():
		if absf(near[k] - far[k]) > UNLIKE:
			var at := Vector2(k % across, k / across) * STEP
			box = box.expand(at) if many > 0 else Rect2(at, Vector2.ZERO)
			sums += Vector2(near[k], far[k])
			many += 1
	return ", in %s of %.0f by %.0f m, about %s high; on it %s" % [box, lot["w"], lot["d"], sums / maxi(many, 1), Buildings.atop(lot).map(func(thing: Array) -> String: return thing[0])]


func _near(lot: Dictionary, b: Dictionary) -> PackedVector3Array:
	var batch := MeshBatcher.new()
	var body := StaticBody3D.new()
	var labels := Node3D.new()
	body.add_child(labels)
	var kit := CityBlock.kit_for(_lots, b, batch, body, labels, Callable())
	kit.with_solids = false
	CityBlock.put_lot(kit, lot)
	var node: MeshInstance3D = batch.build("Near", MeshBatcher.MAIN)
	var faces := node.mesh.get_faces()
	node.free()
	body.free()
	return faces


func _far(lot: Dictionary) -> PackedVector3Array:
	var far := CityFar.new(_lots, [] as Array[Dictionary])
	far._add_lot(lot, 0)
	return far._houses.v + far._trees.v


## How high it is over each place of a lot (0: open), every STEP across it and back.
func _heights(lot: Dictionary, faces: PackedVector3Array) -> PackedFloat32Array:
	var local: PackedVector3Array = (lot["at"] as Transform3D).affine_inverse() * faces
	var across := int(float(lot["w"]) / STEP)
	var down := int(float(lot["d"]) / STEP)
	var out := PackedFloat32Array()
	out.resize(across * down)
	var from := Vector2(-across * 0.5, 0.0) * STEP + Vector2.ONE * STEP * 0.47
	for k in range(0, local.size(), 3):
		var a := Vector2(local[k].x, local[k].z) - from
		var b := Vector2(local[k + 1].x, local[k + 1].z) - from
		var c := Vector2(local[k + 2].x, local[k + 2].z) - from
		var twice := (b - a).cross(c - a)
		if absf(twice) < 0.0001:
			continue
		var low := (a.min(b).min(c) / STEP).ceil()
		var high := (a.max(b).max(c) / STEP).floor()
		for j in range(maxi(int(low.y), 0), mini(int(high.y), down - 1) + 1):
			for i in range(maxi(int(low.x), 0), mini(int(high.x), across - 1) + 1):
				var p := Vector2(i, j) * STEP
				var u := (p - a).cross(c - a) / twice
				var v := (b - a).cross(p - a) / twice
				if u >= 0.0 and v >= 0.0 and u + v <= 1.0:
					var y := local[k].y + (local[k + 1].y - local[k].y) * u + (local[k + 2].y - local[k].y) * v
					out[j * across + i] = maxf(out[j * across + i], y)
	return out


## What the whole city is from afar, and how long the longest step of it takes.
func _check_cost(t: Node) -> void:
	var houses := 0
	var small := 0
	var green := 0
	var longest := 0
	var steps := 0
	var all := 0
	for square: Array in CityFar.squares(_lots):
		var far := CityFar.new(_lots, square)
		while true:
			var from := Time.get_ticks_usec()
			var done := far.step()
			var took := Time.get_ticks_usec() - from
			longest = maxi(longest, took)
			all += took
			steps += 1
			if done:
				break
		houses += far._houses.v.size() / 3
		small += far._trees.v.size() / 3
		green += far._green.v.size() / 3
	print("COST Bayport from afar: %d triangles of houses, %d of trees and what is on roofs, or %d of those from very far, in %d steps of %.2f ms, the longest %.1f ms" % [houses, small, green, steps, all / 1000.0 / steps, longest / 1000.0])
	t.check(houses < 105000 and small < 150000 and green < 45000, "all of the city from afar is light enough (%d and %d triangles, or %d in place of those)" % [houses, small, green])


## A row of Jakarta's: roofs of tiles and of tin, tanks and washing, and no two the same.
func _check_shophouses(t: Node) -> void:
	var style: Dictionary = Content.regions["jakarta"]["city"]["buildings"]
	var roofs := {}
	var looks := {}
	for k in 60:
		var at := Vector3(k * 5.7, 0.15, 40.0)
		var over := Rooftops.shop(Shophouse.look_at_place(style, at)["top"], at, 5.7, 11.0, 0)
		roofs[over["roof"]] = roofs.get(over["roof"], 0) + 1
		looks[hash(over)] = true
	t.check(roofs.get("ridge", 0) + roofs.get("tiled", 0) > 15 and roofs.get("lean", 0) > 3 and roofs.get("flat", 0) > 5 and looks.size() > 55, "a street of shophouses has roofs of tiles, of tin and flat ones, and hardly two alike (%s, %d of 60)" % [roofs, looks.size()])


## A tree of every kind: up close, from afar and its shade are of one size, it has its foot on the
## ground, and one walks under it.
func _check_trees(t: Node) -> void:
	var seen := {}
	var off: Array[String] = []
	var low: Array[String] = []
	var bare: Array[String] = []
	var longest := 0
	for k in 400:
		var foot := Vector3(k * 37.3, 0.15, k * 11.9)
		var lean := Vector3.RIGHT if k % 2 == 0 else Vector3.ZERO
		var style := {"street_trees": ["shade", "palm"], "park_trees": ["shade"]}
		var one := StreetTrees.at_place(style, foot, lean)
		var called := "%s %d" % [one["kind"], one["which"]]
		if seen.has([called, lean]):
			continue
		seen[[called, lean]] = true
		var batch := MeshBatcher.new()
		var kit := StreetKit.new(batch, null, null, RandomNumberGenerator.new(), style)
		var from := Time.get_ticks_usec()
		kit.push(StreetKit.at(foot))
		kit.grow(lean)
		kit.pop()
		longest = maxi(longest, Time.get_ticks_usec() - from)
		var boxes := {}
		for layer: int in [MeshBatcher.MAIN, MeshBatcher.SHADE]:
			var node: MeshInstance3D = batch.build("Tree", layer)
			boxes[layer] = Transform3D(Basis(), -foot) * _bounds(node.mesh.get_faces(), foot.y + 1.9)
			if layer == MeshBatcher.SHADE and node.mesh.get_faces().size() / 3 < 150:
				bare.append(called)
			node.free()
		var far := CityFar.new(_lots, [] as Array[Dictionary])
		far._tree(style, foot, lean, 0.0)
		var away: AABB = Transform3D(Basis(), -foot) * _bounds(far._houses.v + far._trees.v, foot.y + 1.9)
		for box: AABB in [away, boxes[MeshBatcher.SHADE], StreetTrees.room_of(one)]:
			var near: AABB = boxes[MeshBatcher.MAIN]
			if absf(box.end.y - near.end.y) > 1.3 or absf(box.size.x - near.size.x) > 1.8 or absf(box.size.z - near.size.z) > 1.8 or (box.get_center() - near.get_center()).slide(Vector3.UP).length() > 0.9:
				off.append("%s: %s, not %s" % [called, box, near])
		if StreetTrees.room_of(one).position.y < 2.3:
			low.append("%s %.1f m" % [called, StreetTrees.room_of(one).position.y])
	print("COST the first tree of a kind takes %.1f ms at the most" % (longest / 1000.0))
	t.check(seen.size() >= 18, "the trees of a city are of many kinds (%d)" % seen.size())
	t.check(off.is_empty(), "each is as big from afar, and so is its shade (%d not: %s)" % [off.size(), off.slice(0, 3)])
	t.check(low.is_empty(), "and one walks under its leaves (not: %s)" % [low])
	t.check(bare.is_empty(), "its shade is that of leaves, and no plain lump (not: %s)" % [bare])


## The box round what is higher than that.
func _bounds(faces: PackedVector3Array, from: float) -> AABB:
	var box := AABB()
	var begun := false
	for p in faces:
		if p.y > from:
			box = box.expand(p) if begun else AABB(p, Vector3.ZERO)
			begun = true
	return box


## Every tree of the city: on its block, in no house and before no door, and more of them than
## there are blocks.
func _check_where_trees_stand(t: Node) -> void:
	var many := 0
	var wrong: Array[String] = []
	var bare := 0
	var in_gardens := 0
	for b: Dictionary in _lots.by_number:
		var trees: Array = b["trees"]
		many += trees.size()
		bare += int(trees.is_empty())
		for tree: Array in trees:
			var at: Vector3 = tree[0]
			if not Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), b["quad"]):
				wrong.append("in the road at %s" % at)
			for door: Vector3 in b["doors"]:
				if Vector2(door.x - at.x, door.z - at.z).length() < 2.2:
					wrong.append("in a door at %s" % at)
			for lot: Dictionary in b["lots"]:
				if lot["kind"] in ["containers", "spire", "wheel", "crane", "lighthouse"]:
					continue
				var local: Vector3 = (lot["at"] as Transform3D).affine_inverse() * at
				if lot["kind"] == "villa":
					if absf(local.x) > float(lot["w"]) * 0.5 or local.z < 0.0 or local.z > float(lot["d"]):
						continue
					in_gardens += 1
					for m: Dictionary in Buildings.masses(lot):
						if Rooftops.ground_of(m, 0.2).has_point(Vector2(local.x, local.z)):
							wrong.append("in a house or what is solid of its garden at %s" % at)
					if in_gardens % 15 == 0:
						# (Every so many of them the garden as it is up close: a pool, a swing, beds, a hedge.)
						var over := _heights(lot, _near(lot, b))
						var across := int(float(lot["w"]) / STEP)
						var i := clampi(roundi(local.x / STEP + across * 0.5 - 0.47), 0, across - 1)
						var j := clampi(roundi(local.z / STEP - 0.47), 0, over.size() / across - 1)
						if over[j * across + i] > 0.3:
							wrong.append("in something %.1f m high of a garden at %s" % [over[j * across + i], at])
				elif absf(local.x) < float(lot["w"]) * 0.5 and local.z > 0.0 and local.z < float(lot["d"]):
					wrong.append("in a %s at %s" % [lot["kind"], at])
	print("COST Bayport has %d trees on %d blocks, %d of them without" % [many, _lots.by_number.size(), bare])
	t.check(wrong.is_empty(), "no tree stands in the road, in a house, in a door or in what is in a garden (%d, %d of them in gardens: %s)" % [wrong.size(), in_gardens, wrong.slice(0, 4)])
	t.check(in_gardens > 300, "and most gardens have one (%d)" % in_gardens)
	t.check(many > _lots.by_number.size() * 6, "and there are trees all over the city (%d)" % many)
