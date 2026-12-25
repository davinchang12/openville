extends "res://core/city_parts.gd"
## Where a city works sitting down: the office blocks, and the tall ones with a block to
## themselves (lots of kind "office" and "skyscraper", core/city_lots.gd). A tower is a foot of
## shops with one of eight shapes on it (TOWERS); masses() has all of a shape that is solid or
## seen from afar, build() its skin, its ledges and fins, and what is on its roofs.

const TOWERS := ["swept", "steps", "slabs", "pair", "drum", "terraces", "crystal", "flats"]
const FLOOR := 3.8
## How high the shops at a tower's foot are, and the hall at an office's (m).
const FOOT := 11.0
const HALL := 4.6
const OFFICE_FLOOR := 3.7


static func masses(lot: Dictionary) -> Array:
	return tower(lot)["all"] if lot["kind"] == "skyscraper" else office(lot)["all"]


static func build(kit: RefCounted, lot: Dictionary) -> void:
	if lot["kind"] == "skyscraper":
		_tower(kit, lot)
	else:
		_office(kit, lot)


static func _floors(tall: float) -> float:
	return maxf(1.0, roundf(tall / FLOOR)) * FLOOR


# --- Towers -----------------------------------------------------------------------------------

## {shape: which of TOWERS, all: its masses, the foot first, tops: those that have a crown}.
static func tower(lot: Dictionary) -> Dictionary:
	var w: float = lot["w"]
	var d: float = lot["d"]
	var tall: float = lot["tall"]
	var color: Color = lot["color"]
	var own := int(lot["own"])
	var dice := dice_of(lot)
	var shape: String = TOWERS[int(lot["look"]) + 4 * ((own >> 6) % 2)]
	var foot := mass(Vector3(w, FOOT, d), Vector3(0, 0, d * 0.5), WHITE.lerp(color, 0.25), PIERS, 3.0, 5.5)
	foot["corners"] = [2.4, 2.4, 2.4, 2.4]
	var all := [foot]
	var tops := []
	var tw := minf(w - 6.0, 27.0)
	var td := minf(d - 6.0, 25.0)
	var z := d * 0.5
	var up := FOOT
	var high := tall - FOOT
	match shape:
		"swept":
			# One shaft with two of its corners swept round, drawn in under the crown.
			var most := _floors(high * 0.84)
			all.append(_shaft(Vector3(tw, most, td), Vector3(0, up, z), color, GLAZED, up, _corners(minf(tw, td) * 0.4, 0.8)))
			all.append(_shaft(Vector3(tw - 4.6, high - most, td - 4.6), Vector3(0, up + most, z), color.lerp(WHITE, 0.15), GLAZED, up + most, _corners(minf(tw, td) * 0.32, 0.8)))
			tops = [all[2]]
		"steps":
			# Stepping in as it goes up, not on both sides alike.
			var lean := 1.0 if dice.randf() < 0.5 else -1.0
			var at := Vector2.ZERO
			for step: Array in [[0.46, 1.0, 0.0], [0.28, 0.78, 0.5], [0.16, 0.6, 0.5], [0.1, 0.4, 0.0]]:
				var rise := _floors(high * float(step[0]))
				var share := float(step[1])
				at += Vector2(lean * tw, td * 0.4) * float(step[2]) * 0.16
				all.append(_shaft(Vector3(tw * share, rise, td * share), Vector3(at.x, up, z + at.y), color, PIERS, up, [1.2, 1.2, 1.2, 1.2], 2.4))
				up += rise
			tops = [all[-1]]
		"slabs":
			# Two slabs with their backs together, their tops cut off slanting, away from each other.
			for k in 2:
				var rise := _floors((high - 9.0) * (1.0 if k == 0 else dice.randf_range(0.7, 0.84)))
				var one := _shaft(Vector3(tw * (1.0 if k == 0 else 0.8), rise, td * 0.5), Vector3(tw * 0.1 * k, up, z + td * (k - 0.5) * 0.5), color if k == 0 else color.darkened(0.12), GLAZED, up, [])
				one["lid"] = {"kind": "up_right" if k == 0 else "up_left", "rise": 8.0 if k == 0 else 6.0, "eaves": 0.0}
				one["roof"] = color.lerp(Color("2f4a5a"), 0.6)
				one["ends"] = color.darkened(0.45)
				one["roof_look"] = SEAMED
				one["own"] = own + k * 17
				all.append(one)
		"pair":
			# One on each end of the block, and a bridge from the one to the other.
			var each := minf(w * 0.5 - 5.0, 18.0)
			var deep := minf(td, 20.0)
			for side: float in [-1.0, 1.0]:
				var rise := _floors(high * (1.0 if side < 0.0 else dice.randf_range(0.66, 0.9)))
				var r := minf(each, deep) * 0.32
				var one := _shaft(Vector3(each, rise, deep), Vector3(side * (w * 0.5 - each * 0.5 - 3.0), up, z), color if side < 0.0 else color.lerp(WHITE, 0.25), GLAZED if side < 0.0 else BANDS, up, [r, r, r, r], 1.8)
				one["own"] = own + int(side > 0.0) * 23
				all.append(one)
			tops = [all[1], all[2]]
			var gap := w - each * 2.0 - 6.0
			var bridge := mass(Vector3(gap + 1.0, 4.4, 5.0), Vector3(0, up + floorf(all[2]["size"].y * 0.58 / FLOOR) * FLOOR, z), WHITE, GLAZED, 1.8, 4.4)
			all.append(bridge)
		"drum":
			var wide := minf(tw, td)
			var lower := _floors(high * 0.72)
			for step: Array in [[lower, wide], [high - lower, wide * 0.74]]:
				var across: float = step[1]
				all.append(_shaft(Vector3(across, step[0], across), Vector3(0, up, z), color, GLAZED, up, [across * 0.5, across * 0.5, across * 0.5, across * 0.5]))
				up += float(step[0])
			tops = [all[2]]
		"terraces":
			# Boxes put down one on the other, each a little to another side: a garden on every one.
			var turn := dice.randi() % 4
			var each := _floors(high / 4.0)
			for k in 4:
				var way := Vector2.from_angle((turn + k) * PI * 0.5 + PI * 0.25)
				var rise := each if k < 3 else maxf(high - each * 3.0, FLOOR)
				var one := _shaft(Vector3(tw * (0.84 - k * 0.04), rise, td * (0.84 - k * 0.04)), Vector3(way.x * tw * 0.09, up, z + way.y * td * 0.09), color.lerp(WHITE, 0.3 * (k % 2)), BANDS if k % 2 == 0 else GLAZED, up, [0.6, 0.6, 0.6, 0.6], 2.4)
				one["own"] = own + k * 11
				all.append(one)
				up += rise
			tops = [all[-1]]
		"crystal":
			# Its corners are cut off, more and more of them.
			for step: Array in [[0.4, 1.0, 1.6], [0.34, 0.94, 4.6], [0.26, 0.86, 7.4]]:
				var rise := _floors(high * float(step[0]))
				var one := _shaft(Vector3(tw * step[1], rise, td * step[1]), Vector3(0, up, z), color, GLAZED, up, [step[2], step[2], step[2], step[2]])
				one["cut"] = true
				all.append(one)
				up += rise
			tops = [all[-1]]
		_:
			# People live in this one: a balcony all round on every floor.
			var one := _shaft(Vector3(tw * 0.86, _floors(high), td * 0.8), Vector3(0, up, z), color.lerp(WHITE, 0.55), BANDS, up, [3.0, 3.0, 3.0, 3.0], 3.0)
			all.append(one)
			tops = [one]
	return {"shape": shape, "all": all, "tops": tops}


## The two corners that face each other, and the other two.
static func _corners(wide: float, small: float) -> Array:
	return [wide, small, wide, small]


## A piece of a tower that begins `from` up: its floors are counted from the ground.
static func _shaft(size: Vector3, at: Vector3, color: Color, look: int, from: float, corners: Array, bay := 1.7) -> Dictionary:
	var out := mass(size, at, color, look, bay, FLOOR)
	out["first"] = roundi(from / FLOOR)
	if not corners.is_empty():
		out["corners"] = corners
	return out


## Glass from the roof of the shops at its foot to the crown. (The tallest take longer than
## a frame has: bit by bit, like the houses.)
static func _tower(kit: RefCounted, lot: Dictionary) -> void:
	var made := tower(lot)
	var all: Array = made["all"]
	var shape: String = made["shape"]
	var own := int(lot["own"])
	var dice := dice_of(lot)
	dice.seed = hash([own, "looks"])
	var foot: Dictionary = all[0]
	var trim: Color = WHITE.lerp(lot["color"], 0.2)
	kit.in_turn(_tower_foot.bind(kit, foot, own, trim))
	# All round at street level: glass between columns, and people's names for the place.
	for side in 4:
		kit.push(_side(foot, side))
		kit.in_turn(_tower_side.bind(kit, lot, side, _long(foot, side), trim))
		kit.pop()
	for i in range(1, all.size()):
		kit.in_turn(_shaft_skin.bind(kit, all[i], int((all[i] as Dictionary).get("own", own)), shape, trim, i))
	for top: Dictionary in made["tops"]:
		kit.in_turn(_crown.bind(kit, top, lot["color"], trim, dice.randi()))
	match shape:
		"terraces", "steps":
			for i in range(1, all.size() - 1):
				kit.in_turn(_terrace.bind(kit, all[i], all[i + 1], dice.randi()))
		"swept", "drum", "crystal":
			kit.in_turn(_terrace.bind(kit, foot, all[1], dice.randi()))
		"slabs":
			_beacon(kit, (all[1]["at"] as Vector3) + Vector3(all[1]["size"].x * 0.5 - 0.6, all[1]["size"].y + 8.0, 0), 6.0)


static func _tower_foot(kit: RefCounted, foot: Dictionary, own: int, trim: Color) -> void:
	var size: Vector3 = foot["size"]
	var low := foot.duplicate()
	low["size"] = size - Vector3(0, 5.0, 0)
	low["at"] = (foot["at"] as Vector3) + Vector3(0, 5.0, 0)
	low["floor"] = 6.0
	_walls(kit, low, own, trim)
	kit.put(CityShapes.extrude(outline(foot, 0.35), 0.0, 0.3, true, true), _on((foot["at"] as Vector3) + Vector3(0, 4.9, 0)), trim)
	_box(kit, Vector3(size.x - 2.6, 5.0, size.z - 2.6), (foot["at"] as Vector3) + Vector3(0, 2.5, 0), trim.darkened(0.25))


## One side of its shops, at street level.
static func _tower_side(kit: RefCounted, lot: Dictionary, side: int, along: float, trim: Color) -> void:
	_lobby(kit, along - 2.6, 5.0, 1.2, 5.0, trim, Shophouse.LIT[side % Shophouse.LIT.size()])
	if side % 2 == 0:
		kit.put(CityShapes.keep(["tower canopy"], func() -> Array: return CityShapes.extrude(CityShapes.plan(9.0, 4.2, [2.0, 2.0, 0.0, 0.0]), 0.0, 0.3, true, true)), _on(Vector3(0, 3.8, -0.4)), trim)
		_name(kit, lot["name"], Vector3(0, 6.2, -0.14), along * 0.5, 110, WHITE, Color("d9ecff"))
		for s: float in [-1.0, 1.0]:
			_planter(kit, Vector3(s * along * 0.3, 0, -1.0), 3.4, side + int(s))
	else:
		for k in roundi(along / 5.0):  # a blind over every shop
			kit.put(_made(["tower blind", side], func() -> Array: return [_part("box", Vector3(3.6, 0.06, 1.5), Vector3(0, 0, -0.7), Shophouse.GOODS[side], Vector3(-22, 0, 0))]), _on(Vector3(((k + 0.5) / roundi(along / 5.0) - 0.5) * (along - 3.4), 3.6, 0.3)), Color.WHITE)


## Stone with something green in it.
static func _planter(kit: RefCounted, at: Vector3, long: float, which: int) -> void:
	kit.put(CityShapes.keep(["planter", long], func() -> Array: return CityShapes.extrude(CityShapes.plan(long, 1.0, [0.3, 0.3, 0.3, 0.3], 2), 0.0, 0.55)), _on(at), PAVING)
	for k in roundi(long / 1.1):
		kit.put(_shrub(posmod(which + k, 5)), _on(at + Vector3((k + 0.5) * 1.1 - long * 0.5, 0.42, 0)), Color.WHITE, "foliage")


## The skin of one shaft, and what stands out of it.
static func _shaft_skin(kit: RefCounted, m: Dictionary, own: int, shape: String, trim: Color, which: int) -> void:
	var size: Vector3 = m["size"]
	var lidded := m.has("lid")
	_walls(kit, m, own, trim, 0.0 if lidded else 1.2)
	match shape:
		"swept":
			_ledges(kit, m, FLOOR * 6.0, 0.14, 0.34, trim)
		"steps":
			_fins(kit, m, 4.8, 0.5, 0.45, trim, 0.9)
			_ledges(kit, m, size.y - 1.2, 0.5, 0.5, trim)
		"slabs":
			_roofed(kit, m, PLAIN, own, trim)
			_fins(kit, m, 3.4, 0.16, 0.5, trim.darkened(0.15), 0.0)
			# Down one end runs a line of light.
			var end := 1 if which == 1 else 3
			kit.put(kit.unit("box"), _side(m, end) * StreetKit.sized(Vector3(0.5, size.y + (7.0 if which == 1 else 5.0), 0.3), Vector3(0, size.y * 0.5 + (3.5 if which == 1 else 2.5), -0.1)), Color("cfe6f4"), "light", MAIN, Color("9fc4e8") * 0.6)
		"pair":
			if m["size"].z < 6.0:
				for y: float in [-0.3, size.y - 0.2]:
					kit.put(CityShapes.extrude(outline(m, 0.3), 0.0, 0.5, true, true), _on((m["at"] as Vector3) + Vector3(0, y, 0)), trim)
			else:
				_ledges(kit, m, FLOOR if which == 2 else FLOOR * 4.0, 0.34 if which == 2 else 0.14, 0.2 if which == 2 else 0.34, trim)
		"drum":
			_ledges(kit, m, FLOOR * 2.0, 0.3, 0.26, trim)
		"terraces":
			# (It stands out over the one below: one sees it from under.)
			kit.put(CityShapes.extrude(outline(m, 0.3), 0.0, 0.5, true, true), _on((m["at"] as Vector3) - Vector3(0, 0.2, 0)), trim)
			if m["look"] == BANDS:
				_ledges(kit, m, FLOOR, 0.3, 0.2, trim)
			else:
				_fins(kit, m, 2.4, 0.12, 0.4, trim, 0.4)
		"crystal":
			_ledges(kit, m, size.y - 1.1, 0.12, 0.5, trim)
		"flats":
			_balconies(kit, m, trim)


## Uprights from the foot of a mass to its top, about every so many metres of each side.
static func _fins(kit: RefCounted, m: Dictionary, every: float, wide: float, out: float, color: Color, over: float) -> void:
	var size: Vector3 = m["size"]
	var rounded := 0.0
	for corner: float in m.get("corners", []):
		rounded = maxf(rounded, corner)
	for side in 4:
		var on := _side(m, side)
		var long := _long(m, side) - rounded * 2.0
		var count := maxi(1, roundi(long / every))
		for k in count + 1:
			kit.put(kit.unit("stud" if over == 0.0 else "flush"), on * StreetKit.sized(Vector3(wide, size.y + over, out), Vector3((float(k) / count - 0.5) * (long - wide), (size.y + over) * 0.5, -out * 0.5 + 0.04)), color)


static func _box_on(kit: RefCounted, on: Transform3D, size: Vector3, at: Vector3, color: Color) -> void:
	kit.put(kit.unit("box"), on * StreetKit.sized(size, at), color)


## A floor's balcony all round it, its edge coming and going like the sea; every other floor
## it goes where the one below comes. With a rail of glass.
static func _balconies(kit: RefCounted, m: Dictionary, trim: Color) -> void:
	var size: Vector3 = m["size"]
	var floors := roundi(size.y / FLOOR)
	for k in range(1, floors):
		var on := _on((m["at"] as Vector3) + Vector3(0, k * FLOOR, 0))
		var key := ["wave", snappedf(size.x, 0.1), snappedf(size.z, 0.1), k % 2]
		kit.put(CityShapes.keep(key, _wave.bind(size.x, size.z, k % 2, -0.12, 0.12, true)), on, trim)
		kit.put(CityShapes.keep(key + ["rail"], _wave.bind(size.x, size.z, k % 2, 0.12, 1.05, false)), on, Color("9fbfc6"), "plastic")


static func _wave(w: float, d: float, turn: int, low: float, high: float, slab: bool) -> Array:
	var round_it: Array = CityShapes.divided(CityShapes.plan(w, d, [3.0, 3.0, 3.0, 3.0], 3), 2.6)
	var points: PackedVector2Array = round_it[0]
	var normals: PackedVector2Array = round_it[1]
	var past := 0.0
	for i in points.size():
		if i > 0:
			past += (round_it[0][i] as Vector2).distance_to(round_it[0][i - 1])
		points[i] += normals[i] * (1.15 + 0.6 * sin(past * TAU / 13.0 + turn * PI))
	return CityShapes.extrude([points, normals], low, high, slab, slab)


## What a tower ends in: a screen round the machines lit from below at night, a place for
## helicopters, a garden, or fins that go on past the roof.
static func _crown(kit: RefCounted, top: Dictionary, color: Color, trim: Color, dice: int) -> void:
	var own := _dice(dice)
	var size: Vector3 = top["size"]
	var on := _on((top["at"] as Vector3) + Vector3(0, size.y, 0))
	var small := top.duplicate()
	small["size"] = Vector3(size.x * 0.72, size.y, size.z * 0.72)
	if top.has("corners"):
		small["corners"] = (top["corners"] as Array).map(func(r: float) -> float: return r * 0.72)
	var high := 0.0
	match own.randi() % 4:
		0:
			high = 4.6
			kit.put(CityShapes.extrude(outline(small), 0.0, 4.2), on, color, "light", MAIN, Color("9fc4e8") * 0.35)
			kit.put(CityShapes.extrude(outline(small, 0.3), 4.2, 4.7, true, true), on, trim)
		1:  # (no mast here, in the way of whoever lands)
			var across := minf(size.x, size.z) * 0.82
			kit.put(CityShapes.extrude(outline(small, -1.0), 0.0, 2.6, false), on, trim.darkened(0.3))
			kit.put(CityShapes.extrude(CityShapes.circle(across, 20), 2.6, 3.0, true, true), on, Color("6f7a80"))
			kit.put(CityShapes.extrude(CityShapes.circle(across * 0.78, 20), 3.0, 3.02), on, WHITE)
			kit.put(CityShapes.extrude(CityShapes.circle(across * 0.7, 20), 3.0, 3.04), on, Color("6f7a80"))
			kit.put(CityShapes.letters("H", 900), on * Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3.ONE * across / 15.0), Vector3(0, 3.07, 0)), WHITE)
			for k in 10:
				var out := Vector3(cos(TAU * k / 10.0), 0, sin(TAU * k / 10.0)) * across * 0.48
				kit.put(kit.unit("bead"), on * StreetKit.sized(Vector3.ONE * 0.45, out + Vector3(0, 3.1, 0)), Color("8fe08a"), "light", MAIN, Color("4fd06a"))
		2:
			_garden(kit, top, Vector3.ZERO, Vector2.ZERO, own)
			_box(kit, Vector3(size.x * 0.34, 3.4, size.z * 0.3), on * Vector3(size.x * 0.1, 1.7, size.z * 0.12), trim)
			kit.put(_made(["machines"], _machines), on * _on(Vector3(size.x * 0.1, 3.4, size.z * 0.12)), Color.WHITE, "plastic")
			high = 3.4
		_:
			high = 3.0
			_box(kit, Vector3(size.x * 0.5, 3.0, size.z * 0.5), on * Vector3(0, 1.5, 0), trim.darkened(0.2))
			for side in 4:
				var line := _side(top, side)
				var long := _long(top, side) * 0.62
				for k in 5:
					var tall := 4.6 + 1.6 * sin(PI * (k + 0.5) / 5.0)
					kit.put(kit.unit("box"), line * StreetKit.sized(Vector3(0.3, tall, 0.9), Vector3((k - 2) * long * 0.25, size.y + tall * 0.5 - 0.6, 0.35)), trim)
				kit.put(kit.unit("box"), line * StreetKit.sized(Vector3(long, 0.16, 0.16), Vector3(0, size.y + 1.4, 0.9)), Color("cfe6f4"), "light", MAIN, Color("9fc4e8") * 0.8)
	if high > 0.0:
		_beacon(kit, on * Vector3(0, high, 0), 5.0 + own.randf() * 7.0)


static func _beacon(kit: RefCounted, at: Vector3, tall: float) -> void:
	kit.segment(at, at + Vector3(0, tall, 0), 0.35, WHITE, "plastic")
	kit.segment(at + Vector3(0, tall * 0.55, 0), at + Vector3(0.9, tall * 0.55, 0), 0.14, WHITE, "plastic")
	kit.put(kit.unit("ball"), StreetKit.sized(Vector3.ONE * 0.9, at + Vector3(0, tall, 0)), Color("ff4a3a"), "light", MAIN, Color("ff2a1a"))


## The roof of `under` round the foot of what stands on it: somebody has planted it.
static func _terrace(kit: RefCounted, under: Dictionary, over: Dictionary, dice: int) -> void:
	_garden(kit, under, (over["at"] as Vector3) - (under["at"] as Vector3), Vector2(over["size"].x, over["size"].z), _dice(dice))


## Beds and trees along the edges of a roof where there is room for them, `taken` (m) round
## `middle` being built on.
static func _garden(kit: RefCounted, roof: Dictionary, middle: Vector3, taken: Vector2, own: RandomNumberGenerator) -> void:
	var size: Vector3 = roof["size"]
	var on := _on((roof["at"] as Vector3) + Vector3(0, size.y + 0.05, 0))
	for side in 4:
		var along_x := side % 2 == 0
		var s := -1.0 if side == 0 or side == 3 else 1.0
		var free := (size.z * 0.5 - s * middle.z - taken.y * 0.5) if along_x else (size.x * 0.5 - s * middle.x - taken.x * 0.5)
		if free < 2.0:
			continue
		var out := (size.z if along_x else size.x) * 0.5 - 1.25
		var room := (size.x if along_x else size.z) * 0.5 - 2.6
		var long := snappedf(minf(room * 1.5, 12.0), 1.0)
		var at := Vector3(own.randf_range(-0.2, 0.2) * room, 0, s * out) if along_x else Vector3(s * out, 0, own.randf_range(-0.2, 0.2) * room)
		kit.put(_made(["roof bed", long], _bed.bind(long)), on * Transform3D(Basis(Vector3.UP, 0.0 if along_x else PI * 0.5), at), Color.WHITE)
		if free > 3.4:
			var which := own.randi() % 4
			var crown := CityShapes.keep(["crown", which], func() -> Array: return StreetKit.sways(CityShapes.crown(which, StreetKit.LEAF_DARK, StreetKit.LEAF_LIGHT)))
			for k in 2:
				var t := at + (Vector3((k - 0.5) * long * 0.7, 0, 0) if along_x else Vector3(0, 0, (k - 0.5) * long * 0.7))
				kit.segment(on * t, on * (t + Vector3(0, 2.2, 0)), 0.18, Color("7a5c42"), "trunk")
				kit.put(crown, on * _on(t + Vector3(0, 2.7, 0)) * Transform3D(Basis.from_scale(Vector3(2.4, 2.6, 2.4)), Vector3.ZERO), StreetKit.LEAF_LIGHT, "foliage")


static func _bed(long: float) -> Array:
	var own := _dice(roundi(long) * 31)
	var parts := [_part("box", Vector3(long, 0.6, 1.3), Vector3(0, 0.3, 0), PAVING.darkened(0.1))]
	for k in roundi(long / 0.95):
		parts.append(_part("bloom", Vector3(1.2, own.randf_range(0.7, 1.3), 1.2), Vector3((k + 0.5) * 0.95 - long * 0.5, 0.75, own.randf_range(-0.12, 0.12)), LEAF.lerp([Color("6da545"), Color("35652f"), PETALS[k % PETALS.size()]][k % 3], 0.5)))
	return parts


# --- Offices ----------------------------------------------------------------------------------

## {shape: "row" where it has neighbours on either side, and else "terrace", "stairs",
## "halves" or "bow"; hall: its ground floor; up: what stands on that; all: both}.
static func office(lot: Dictionary) -> Dictionary:
	var w: float = lot["w"]
	var d: float = lot["d"]
	var tall: float = lot["tall"]
	var color: Color = lot["color"]
	var own := int(lot["own"])
	var look := int(lot["look"])
	var side := 1.0 if (own >> 8) % 2 == 0 else -1.0
	var shape: String = ["terrace", "stairs", "halves", "bow"][(own >> 6) % 4] if lot.get("free", false) else "row"
	var trim := WHITE.lerp(color, 0.3)
	var hall := mass(Vector3(w, HALL, d - 0.5), Vector3(0, 0, d * 0.5 + 0.25), trim.darkened(0.2), PIERS, 4.0, HALL)
	var up := []
	var from := Vector3(0, HALL, d * 0.5 + 0.25)
	var high := tall - HALL
	match shape:
		"terrace":
			var set_back := OFFICE_FLOOR * (2.0 if high > 30.0 else 1.0)
			up.append(_storeys(Vector3(w, high - set_back, d - 0.5), from, color, look, 1))
			up.append(_storeys(Vector3(w - 5.0, set_back, d - 5.0), from + Vector3(side * 1.4, high - set_back, 1.2), color.lerp(WHITE, 0.35), GLAZED, 1 + roundi((high - set_back) / OFFICE_FLOOR)))
		"stairs":
			# The stairs have a tower to themselves, that goes on over the roof.
			up.append(_storeys(Vector3(w - 3.6, high, d - 0.5), from - Vector3(side * 1.8, 0, 0), color, look, 1))
			var well := _storeys(Vector3(3.6, high + 4.0, d - 3.0), from + Vector3(side * (w * 0.5 - 1.8), 0, 0.4), trim.lerp(color.darkened(0.35), 0.5), PLAIN, 1)
			well["corners"] = [1.2, 1.2, 1.2, 1.2]
			up.append(well)
		"halves":
			var wide := roundf(w * 0.58)
			var lower := maxf(2.0, roundf(high * 0.66 / OFFICE_FLOOR)) * OFFICE_FLOOR
			up.append(_storeys(Vector3(wide, high, d - 0.5), from - Vector3(side * (w - wide) * 0.5, 0, 0), color, look, 1))
			up.append(_storeys(Vector3(w - wide, lower, d - 2.5), from + Vector3(side * wide * 0.5, 0, 0.6), color.lerp(WHITE, 0.4), BANDS if look != BANDS else ROOMS, 1))
		"bow":
			var one := _storeys(Vector3(w, high, d - 0.5), from, color, look, 1)
			one["corners"] = [4.6, 1.0, 0.6, 0.6] if side > 0.0 else [1.0, 4.6, 0.6, 0.6]
			up.append(one)
		_:
			up.append(_storeys(Vector3(w, high, d - 0.5), from, color, look, 1))
	for k in up.size():
		up[k]["own"] = own + k * 29
	return {"shape": shape, "hall": hall, "up": up, "all": [hall] + up, "side": side}


static func _storeys(size: Vector3, at: Vector3, color: Color, look: int, first: int) -> Dictionary:
	var out := mass(size, at, color, look, 1.6 if look == GLAZED else 2.6, OFFICE_FLOOR)
	out["first"] = first
	return out


static func _office(kit: RefCounted, lot: Dictionary) -> void:
	var made := office(lot)
	var own := dice_of(lot)
	own.seed = hash([int(lot["own"]), "looks"])
	var trim: Color = WHITE.lerp(lot["color"], 0.3)
	var accent: Color = kit.color_of(kit.pick_own(own, "awning_colors", ["teal_dark"]))
	kit.in_turn(_office_hall.bind(kit, lot, made["hall"], trim, accent))
	for m: Dictionary in made["up"]:
		kit.in_turn(_office_skin.bind(kit, m, trim, accent, made["shape"], own.randi()))
	var up: Array = made["up"]
	var top: Dictionary = up[-1] if made["shape"] == "terrace" else up[0]
	kit.in_turn(_office_roof.bind(kit, top, trim, own.randi()))
	match String(made["shape"]):
		"terrace":
			kit.in_turn(_terrace.bind(kit, up[0], up[1], own.randi()))
		"halves":
			kit.in_turn(_garden.bind(kit, up[1], Vector3.ZERO, Vector2.ZERO, _dice(own.randi())))


## The way in: glass between columns under what stands on them, its name over a canopy.
static func _office_hall(kit: RefCounted, lot: Dictionary, hall: Dictionary, trim: Color, accent: Color) -> void:
	var size: Vector3 = hall["size"]
	_box(kit, Vector3(size.x, HALL, size.z - 1.2), Vector3(0, HALL * 0.5, size.z * 0.5 + 0.85), hall["color"])
	_lobby(kit, size.x, HALL, 1.2, 4.0, trim, Shophouse.LIT[3])
	kit.put(CityShapes.keep(["office soffit", size.x], func() -> Array: return CityShapes.extrude(CityShapes.plan(size.x + 0.2, 2.0, [0.3, 0.3, 0.0, 0.0], 2), 0.0, 0.34, true, true)), _on(Vector3(0, HALL - 0.2, 1.0)), trim)
	kit.put(CityShapes.keep(["office canopy"], func() -> Array: return CityShapes.extrude(CityShapes.plan(5.0, 2.8, [1.2, 1.2, 0.0, 0.0]), 0.0, 0.2, true, true)), _on(Vector3(0, 3.0, -0.2)), accent)
	_box(kit, Vector3(4.0, 0.05, 0.1), Vector3(0, 2.98, -1.2), Color("fff2d8"), "light", MAIN, Color("ffe2b0"))
	_name(kit, lot["name"], Vector3(0, HALL + 0.55, -0.14), size.x * 0.7, 72, WHITE, Color("cfe4ff"))
	for s: float in [-1.0, 1.0]:
		_planter(kit, Vector3(s * size.x * 0.33, 0, 0.55), 2.2, int(lot["own"]) % 5 + int(s))


## Its walls, and what keeps the sun off them.
static func _office_skin(kit: RefCounted, m: Dictionary, trim: Color, accent: Color, shape: String, dice: int) -> void:
	var own := _dice(dice)
	var size: Vector3 = m["size"]
	_walls(kit, m, m["own"], trim, 1.1)
	var front := _side(m, 0)
	match int(m["look"]):
		PLAIN:
			# (The stairs: a slit of glass from top to bottom, lit all night.)
			for side: int in [0, 2]:
				kit.put(kit.unit("pane"), _side(m, side) * StreetKit.sized(Vector3(0.9, size.y - 3.0, 1), Vector3(0, size.y * 0.5, -0.06)), GLASS, "window", MAIN, Color("d9e4c8") * 0.7)
				for k in int((size.y - 3.0) / OFFICE_FLOOR):
					_box_on(kit, _side(m, side), Vector3(1.0, 0.24, 0.1), Vector3(0, 2.6 + k * OFFICE_FLOOR, -0.08), m["color"])
		ROOMS:
			_fins(kit, m, 5.2, 0.45, 0.24, trim, 0.0)
			# Half of the rooms at the front have a balcony, in whatever order they were let.
			var many := maxi(1, roundi(size.x / 5.2))
			var each := size.x / many
			for f in range(1, roundi(size.y / OFFICE_FLOOR)):
				for k in many:
					if own.randf() < 0.42:
						kit.put(_made(["office balcony", snappedf(each, 0.2), accent], _balcony.bind(snappedf(each, 0.2) - 1.3, accent)), front * _on(Vector3((k + 0.5) * each - size.x * 0.5, f * OFFICE_FLOOR, 0)), Color.WHITE)
		GLAZED:
			_fins(kit, m, 3.2, 0.14, 0.42, trim, 0.0)
			_ledges(kit, m, OFFICE_FLOOR * 3.0, 0.1, 0.22, trim)
		BANDS:
			_ledges(kit, m, OFFICE_FLOOR, 0.5 if shape != "row" else 0.05, 0.14, trim)
		_:
			_fins(kit, m, 5.2, 0.5, 0.36, trim, 0.5)
			_ledges(kit, m, size.y - 1.1, 0.45 if shape != "row" else 0.05, 0.4, trim)


static func _balcony(wide: float, accent: Color) -> Array:
	var parts := [_part("box", Vector3(wide, 0.14, 1.1), Vector3(0, 0.0, -0.55), WHITE), _part("box", Vector3(wide, 0.85, 0.05), Vector3(0, 0.5, -1.06), accent.lerp(Color("9fbfc6"), 0.45))]
	for s: float in [-0.5, 0.5]:
		parts.append(_part("box", Vector3(0.05, 0.85, 1.05), Vector3(s * (wide - 0.05), 0.5, -0.53), accent.lerp(Color("9fbfc6"), 0.45)))
	return parts


static func _office_roof(kit: RefCounted, top: Dictionary, trim: Color, dice: int) -> void:
	var own := _dice(dice)
	var size: Vector3 = top["size"]
	var on := _on((top["at"] as Vector3) + Vector3(0, size.y, 0))
	_box(kit, Vector3(size.x * 0.3, 2.8, size.z * 0.34), on * Vector3(-size.x * 0.16, 1.4, size.z * 0.12), trim.darkened(0.1))
	kit.put(_made(["machines"], _machines), on * _on(Vector3(size.x * 0.16, 0, -size.z * 0.1)), Color.WHITE, "plastic")
	match own.randi() % 3:
		0:
			kit.put(_made(["roof tank"], _roof_tank), on * _on(Vector3(size.x * 0.32, 0, size.z * 0.22)), Color.WHITE)
		1:
			kit.put(_made(["masts"], func() -> Array:
				var parts := []
				for k in 3:
					parts.append(_part("jar", Vector3(0.09, 4.0 + k * 1.3, 0.09), Vector3(k * 0.7, 2.0 + k * 0.65, 0), Color("c8cdd0")))
					parts.append(_part("disc", Vector3(0.9, 0.9, 1), Vector3(k * 0.7, 2.0 + k, -0.1), Color("d9d9d4"), Vector3(-15, 0, 0)))
				return parts), on * _on(Vector3(-size.x * 0.24, 2.8, size.z * 0.12)), Color.WHITE, "plastic")
		_:
			for k in 3:
				kit.put(_made(["sun panels"], _sun_panels), on * _on(Vector3(size.x * 0.2 + (k - 1) * 2.2, 0, size.z * 0.25)), Color.WHITE, "plastic")
