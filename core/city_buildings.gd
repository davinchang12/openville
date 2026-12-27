extends "res://core/city_parts.gd"
## The bigger buildings of a city's districts, and the things you steer by. What a lot of
## the city (core/city_lots.gd) holds is said here twice:
##   masses(lot)     its big boxes: what is solid, what throws the shadow, and all there is
##                   of it from far away (what is in one: core/city_parts.gd)
##   build(kit, lot) what it looks like up close
## A lot's own space is a shophouse's: its front on z = 0 facing -Z, middled on x = 0,
## standing on y = 0, going back along +z.
##
## (`lot["own"]` seeds its dice; what both have to agree on is drawn first, or goes by it.)
##
## Whole families of them have a file of their own: ELSEWHERE.

const Facade := preload("res://core/facade.gd")
const OfficeTowers := preload("res://core/office_towers.gd")
const Posters := preload("res://core/posters.gd")
const Rooftops := preload("res://core/rooftops.gd")
const SideWall := preload("res://core/side_wall.gd")
const Tower := preload("res://core/tower.gd")
const Villas := preload("res://core/villas.gd")
const Yards := preload("res://core/yards.gd")
const ELSEWHERE := {
	"villa": Villas, "office": OfficeTowers, "skyscraper": OfficeTowers,
	"warehouse": Yards, "workshop": Yards, "containers": Yards, "tank": Yards,
}

## How deep a drive-in bay is, how wide its door, and how high (m).
const BAY_DEPTH := 9.0
const BAY_DOOR := 5.0
const BAY_TALL := 3.6


# --- The masses ---------------------------------------------------------------------------

## A circle standing upright, its middle `up` metres above the ground.
static func _circle(radius: float, up: float, steps: int, z := 0.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in steps + 1:
		out.append(Vector3(cos(TAU * k / steps) * radius, up + sin(TAU * k / steps) * radius, z))
	return out


static func masses(lot: Dictionary) -> Array:
	var w: float = lot["w"]
	var d: float = lot["d"]
	var tall: float = lot["tall"]
	var color: Color = lot["color"]
	var kind := String(lot["kind"])
	if ELSEWHERE.has(kind):
		return ELSEWHERE[kind].masses(lot)
	match kind:
		"shop", "hall":
			var over := over_shop(lot)
			var house := mass(Vector3(w, tall + over["attic"], d), Vector3(0, 0, d * 0.5), color, ROOMS, 2.8, 3.5)
			house["roof"] = over["deck"]
			if over["roof"] in Rooftops.COVERS:
				house["covered"] = true
			var front := String(Shophouse.look_at_place(lot["style"], (lot["at"] as Transform3D).origin)["top"])
			var edge := mass(Vector3(w, 0.0, 0.0), Vector3(0, tall, 0), color)
			edge["shape"] = Rooftops.crest(front, w, lot["corner"])
			edge["solid"] = false
			if front == "tiles":
				edge["color"] = over["masses"][0]["roof"] if over["attic"] > 0.0 else TILES[0]
			return [house, edge] + over["masses"]
		"tower":
			var out := Tower.masses(_tower_look(lot), Vector3(w, tall, d), color)
			for m: Dictionary in out:
				m["at"] = (m["at"] as Vector3) + Vector3(0, 0, d * 0.5)
			return out
		"hotel":
			return _hotel_masses(lot)
		"club":
			var neon: Color = NEON[int(lot["own"]) % NEON.size()]
			var house := mass(Vector3(w, tall, d - 0.4), Vector3(0, 0, d * 0.5 + 0.2), color)
			house["corners"] = [1.4, 1.4, 0.0, 0.0]
			house["parapet"] = 0.5
			return [house, _shine(Vector3(w - 3.0, 0.5, 0.3), Vector3(0, tall - 1.2, 0.1), neon),
				_shine(Vector3(minf(w - 4.0, 8.0), 1.4, 0.3), Vector3(0, 4.2, -0.2), neon)]
		"showroom":
			return [mass(Vector3(w, tall, d), Vector3(0, 0, d * 0.5), color, 2, 3.0, tall)]
		"bay":
			return _bay_masses(lot)
		"crane":
			var out := []
			for x: float in [-8.0, 8.0]:
				for z: float in [1.0, 11.0]:
					out.append(mass(Vector3(1.3, 27, 1.3), Vector3(x, 0, z), color))
			for part: Array in [[Vector3(2.4, 1.6, 58), Vector3(0, 27, -14)], [Vector3(17.4, 1.4, 1.4), Vector3(0, 26, 1)], [Vector3(17.4, 1.4, 1.4), Vector3(0, 26, 11)], [Vector3(1.2, 14, 1.2), Vector3(0, 27, 2)]]:
				var hung := mass(part[0], part[1], color)
				hung["solid"] = false
				out.append(hung)
			out.append(_shine(Vector3.ONE * 0.9, Vector3(0, 29, -42), Color("ff3a2a")))
			return out
		"spire":
			return _spire_masses(lot)
		"lighthouse":
			return [mass(Vector3(5, 26, 5), Vector3(0, 0, 0), WHITE), _shine(Vector3(3, 2.6, 3), Vector3(0, 26, 0), Color("ffe2a0"))]
		"chimney":
			return [mass(Vector3(3.4, 44, 3.4), Vector3(0, 0, 0), color)]
		"wheel":
			var rim := _shine(Vector3(42, 42, 3), Vector3(0, 4, 0), Color("ff9fd0"))
			rim["shape"] = CityShapes.keep(["far wheel"], func() -> Array: return CityShapes.tube(_circle(21.0, 25.0, 32), PackedFloat32Array([0.5])))
			return [mass(Vector3(12, 1.2, 8), Vector3.ZERO, PAVING), mass(Vector3(1.2, 26, 9), Vector3(0, 0, 0), WHITE), rim]
	return []


## Where the middle of a tower stands, which is what it goes by.
static func _tower_at(lot: Dictionary) -> Vector3:
	return (lot["at"] as Transform3D) * Vector3(0, 0, float(lot["d"]) * 0.5)


static func _tower_look(lot: Dictionary) -> String:
	return Tower.look_at_place(lot["style"], _tower_at(lot))


## What a shophouse has over its walls (Rooftops.shop).
static func over_shop(lot: Dictionary) -> Dictionary:
	var at := (lot["at"] as Transform3D).origin
	return Rooftops.shop(Shophouse.look_at_place(lot["style"], at)["top"], at, lot["w"], lot["tall"], lot["corner"], lot["color"])


## How high a lot's building goes for who flies over it: more than its walls are "tall" where a crown
## stands on them (that of any other house is no more than what one clears a roof by).
static func top(lot: Dictionary) -> float:
	var high: float = lot["tall"]
	if lot["kind"] == "skyscraper":
		for m: Dictionary in masses(lot):
			if m["solid"]:
				high = maxf(high, (m["at"] as Vector3).y + float(m["size"].y) + (float(m["lid"]["rise"]) if m.has("lid") else 0.0))
	return high


## The things on the roofs of a lot's building, in its own space (Rooftops.THINGS).
static func atop(lot: Dictionary) -> Array:
	var kind := String(lot["kind"])
	var dice := _dice(hash([int(lot["own"]), "atop"]))
	match kind:
		"shop", "hall":
			return over_shop(lot)["things"]
		"tower":
			var out := Tower.on_top(_tower_look(lot), _tower_at(lot), Vector3(lot["w"], lot["tall"], lot["d"]), lot["color"])
			for thing: Array in out:
				thing[1] = Transform3D(Basis(), Vector3(0, 0, float(lot["d"]) * 0.5)) * (thing[1] as Transform3D)
			return out
		"hotel":
			return Rooftops.over_all(dice, masses(lot), Rooftops.ON["hotel"], 0.75, "stairs", "pool" if int(lot["own"]) % 3 != 0 else "")
		"office", "skyscraper":
			return OfficeTowers.atop(lot, dice)
		"warehouse", "workshop":
			return Yards.atop(lot, dice)
		"club", "showroom", "bay":
			return Rooftops.over_all(dice, masses(lot).slice(0, 1), Rooftops.ON["works"], 0.7, "stairs" if kind != "showroom" else "")
	return []


## Hotels are not one box each: [what stands on the lowest part, by share of its width and depth,
## how high it is (floors) and where from the middle to a side], "low": how many floors the
## lowest part gives up for it.
const HOTELS := [
	{"low": 0, "parts": [[0.46, 0.6, 1, 0.5]]},
	{"low": 2, "parts": [[0.78, 0.76, 1, 0.0], [0.5, 0.56, 2, 0.0]]},
	{"low": 1, "parts": [[0.3, 0.9, 3, 0.0]], "lid": "arch"},
	{"low": 1, "parts": [[0.26, 0.9, 2, -1.0], [0.26, 0.9, 2, 1.0]]},
	{"low": 1, "parts": [[0.62, 0.8, 2, 1.0]]},
	{"low": 1, "drum": 2, "parts": [[0.4, 0.55, 1, -0.6]]},
]
const HOTEL_FLOOR := 3.3


static func _hotel_masses(lot: Dictionary) -> Array:
	var w: float = lot["w"]
	var d: float = lot["d"]
	var color: Color = lot["color"]
	var dice := _dice(hash([int(lot["own"]), "hotel"]))
	var plan: Dictionary = HOTELS[dice.randi() % HOTELS.size()]
	var tall: float = lot["tall"] - float(plan["low"]) * HOTEL_FLOOR
	var trim := _hotel_trim(lot)
	var house := mass(Vector3(w, tall, d - 0.6), Vector3(0, 0, d * 0.5 + 0.3), color, BANDS, 3.2, HOTEL_FLOOR)
	var r := minf(2.6, w * 0.2)
	house["corners"] = [r, r, 0.0, 0.0]
	house["parapet"] = 0.5
	house["roof"] = Rooftops.DECKS[dice.randi() % Rooftops.DECKS.size()]
	var fin := _hotel_fin(lot, tall)
	var blade := mass(Vector3(1.7, fin.y - 4.0, 1.0), Vector3(fin.x, 4.0, 0.1), trim)
	blade["solid"] = false
	blade["bare"] = true
	var out := [house, _shine(Vector3(0.9, fin.y - 5.0, 0.1), Vector3(fin.x, 4.5, -0.44), NEON[int(lot["own"]) % NEON.size()]), blade]
	var foot := tall
	var side := 1.0 if dice.randf() < 0.5 else -1.0
	for part: Array in plan["parts"]:
		var size := Vector3(w * float(part[0]), float(part[2]) * HOTEL_FLOOR, (d - 0.6) * float(part[1]))
		var one := mass(size, Vector3(side * float(part[3]) * (w - size.x) * 0.5, foot, d - size.z * 0.5), color.lerp(WHITE, 0.3) if dice.randf() < 0.5 else color, BANDS if dice.randf() < 0.7 else GLAZED, 1.8, HOTEL_FLOOR)
		one["corners"] = [minf(r, size.x * 0.3), minf(r, size.x * 0.3), 0.0, 0.0]
		one["roof"] = trim if plan.has("lid") else (house["roof"] as Color).lerp(WHITE, 0.3)
		one["over"] = true
		one["trim"] = trim
		if plan.has("lid"):
			one["corners"] = [0.0, 0.0, 0.0, 0.0]
			one["lid"] = {"kind": plan["lid"], "rise": snappedf(size.x * 0.28, 0.02), "eaves": 0.3}
		else:
			one["brim"] = 0.4
		out.append(one)
		if float(part[3]) == 0.0:
			foot += size.y  # (one on the other)
	if plan.has("drum"):
		# A round tower on one of its corners.
		var across := minf(6.0, d * 0.5)
		var one := mass(Vector3(across, float(plan["drum"]) * HOTEL_FLOOR, across), Vector3(side * (w - across) * 0.5, tall, across * 0.5 + 0.35), color.lerp(WHITE, 0.3), BANDS, 1.6, HOTEL_FLOOR)
		var half := across * 0.5
		one["corners"] = [half, half, half, half]
		one["over"] = true
		one["trim"] = trim
		one["brim"] = 0.5
		one["roof"] = trim
		one["lid"] = {"kind": "dome", "rise": snappedf(across * 0.32, 0.02), "eaves": 0.0}
		out.append(one)
	return out


static func _hotel_trim(lot: Dictionary) -> Color:
	return WHITE if (lot["color"] as Color).get_luminance() < 0.8 else Content.color("teal_dark")


## Where along its front a hotel's fin stands, and how high it goes.
static func _hotel_fin(lot: Dictionary, tall: float) -> Vector2:
	var dice := _dice(hash([int(lot["own"]), "fin"]))
	return Vector2(dice.randf_range(-0.12, 0.12) * float(lot["w"]), tall + dice.randf_range(2.6, 4.4))


static func _spire_masses(lot: Dictionary) -> Array:
	var color: Color = lot["color"]
	var out := [mass(Vector3(30, 9, 30), Vector3(0, 0, 0), WHITE, PIERS, 3.0, 4.5)]
	out[0]["corners"] = [6.0, 6.0, 6.0, 6.0]
	var up := 9.0
	for step: Array in [[24.0, 57.0], [20.0, 45.6], [15.5, 34.2], [10.0, 19.0]]:
		var part := mass(Vector3(step[0], step[1], step[0]), Vector3(0, up, 0), color, GLAZED, 1.6, 3.8)
		var r := float(step[0]) * 0.34
		part["corners"] = [r, r, r, r]
		part["first"] = roundi(up / 3.8)
		out.append(part)
		up += step[1]
	var mast := mass(Vector3(0.9, 28, 0.9), Vector3(0, up, 0), WHITE)
	mast["solid"] = false
	out.append(mast)
	out.append(_shine(Vector3.ONE * 1.6, Vector3(0, up + 27.0, 0), Color("ff3a2a")))
	return out


# --- A drive-in bay -------------------------------------------------------------------------

## Which side of the building the bay is on, and where the middle of its floor is.
static func bay_middle(lot: Dictionary) -> Vector3:
	return Vector3(-float(lot["w"]) * 0.5 + 0.4 + (BAY_DOOR + 1.2) * 0.5, 0, 4.4)


static func _bay_masses(lot: Dictionary) -> Array:
	var w: float = lot["w"]
	var d: float = lot["d"]
	var tall: float = lot["tall"]
	var color: Color = lot["color"]
	var middle := bay_middle(lot).x
	var room := BAY_DOOR + 1.2
	var left := middle - room * 0.5
	var out := [
		# Over the bay, behind it, the rest of the house beside it, and the wall on its far side.
		mass(Vector3(w, tall - BAY_TALL, d), Vector3(0, BAY_TALL, d * 0.5), color, PIERS, 2.8, tall - BAY_TALL),
		mass(Vector3(w, BAY_TALL, d - BAY_DEPTH), Vector3(0, 0, BAY_DEPTH + (d - BAY_DEPTH) * 0.5), color),
		mass(Vector3(w * 0.5 - middle - room * 0.5, BAY_TALL, BAY_DEPTH), Vector3((middle + room * 0.5 + w * 0.5) * 0.5, 0, BAY_DEPTH * 0.5), color),
		mass(Vector3(left + w * 0.5, BAY_TALL, BAY_DEPTH), Vector3((left - w * 0.5) * 0.5, 0, BAY_DEPTH * 0.5), color),
	]
	out[0]["parapet"] = 0.5
	for side: float in [-1.0, 1.0]:  # (either side of the door)
		out.append(mass(Vector3(0.6, BAY_TALL, 0.3), Vector3(middle + side * (room * 0.5 - 0.3), 0, 0.15), color))
	return out


# --- Up close -------------------------------------------------------------------------------

static func build(kit: RefCounted, lot: Dictionary) -> void:
	_build(kit, lot)
	for m: Dictionary in masses(lot):
		if m.get("over", false):
			kit.in_turn(Rooftops.raise.bind(kit, m, m.get("trim", WHITE)))
	Rooftops.put(kit, atop(lot))


static func _build(kit: RefCounted, lot: Dictionary) -> void:
	var kind := String(lot["kind"])
	if ELSEWHERE.has(kind):
		ELSEWHERE[kind].build(kit, lot)
		return
	var own := dice_of(lot)
	match kind:
		"hotel": _hotel(kit, lot, own)
		"club": _club(kit, lot, own)
		"showroom": _showroom(kit, lot)
		"bay": _bay(kit, lot, own)
		"crane": _crane(kit, lot)
		"spire": _spire(kit, lot)
		"lighthouse": _lighthouse(kit)
		"chimney": _chimney(kit, lot)
		"wheel": _wheel(kit, own)


## By the sea: a rounded front with a ledge over every floor, a fin up the middle with neon
## in it, its name on the canopy over the door.
static func _hotel(kit: RefCounted, lot: Dictionary, own: RandomNumberGenerator) -> void:
	var body: Dictionary = masses(lot)[0]
	var size: Vector3 = body["size"]
	var trim := _hotel_trim(lot)
	var neon: Color = NEON[int(lot["own"]) % NEON.size()]
	var r := minf(2.6, size.x * 0.2)
	var foot := 4.0
	var above := body.duplicate()
	above["size"] = Vector3(size.x, size.y - foot, size.z)
	above["at"] = (body["at"] as Vector3) + Vector3(0, foot, 0)
	_walls(kit, above, own.randi() % 64, trim)
	_ledges(kit, above, 3.3, 0.05, 0.16, trim)
	var lip := CityShapes.extrude(CityShapes.plan(size.x, 3.6, [r + 0.4, r + 0.4, 0.0, 0.0]), 0.0, 0.18, true, true)
	var y := foot + 3.3
	while y < size.y - 1.0:
		kit.put(lip, _on(Vector3(0, y - 0.2, 1.35)), trim)
		y += 3.3
	# The ground floor: columns, a terrace, the canopy.
	_box(kit, Vector3(size.x, foot, size.z - 1.6), Vector3(0, foot * 0.5, size.z * 0.5 + 1.0), lot["color"])
	_lobby(kit, size.x, foot, 1.15, 3.2, trim, Shophouse.LIT[0])
	_open_sides(kit, lot, size.x, foot, 1.8, size.z + 0.2, trim)
	var canopy := CityShapes.extrude(CityShapes.plan(size.x - 0.3, 3.0, [1.3, 1.3, 0.0, 0.0]), 0.0, 0.34, true, true)
	kit.put(canopy, _on(Vector3(0, foot - 0.34, 0.1)), trim)
	var edge := PackedVector3Array()
	for p: Vector2 in CityShapes.balcony_line(size.x - 0.3, 2.9, 1.3):
		edge.append(Vector3(p.x, 0, p.y))
	kit.put(CityShapes.tube(edge, PackedFloat32Array([0.05])), _on(Vector3(0, foot - 0.36, 1.5)), neon.lerp(Color.WHITE, 0.35), "light", MAIN, neon)
	_name(kit, lot["name"], Vector3(0, foot + 0.45, -1.1), size.x - 2.0, 96, IRON if trim == WHITE else WHITE, neon)
	# The fin, and what it carries over the roof.
	var x := _hotel_fin(lot, size.y).x
	var fin := _hotel_fin(lot, size.y).y
	_box(kit, Vector3(1.7, fin - foot, 1.0), Vector3(x, foot + (fin - foot) * 0.5, 0.1), trim)
	for k in 3:
		_box(kit, Vector3(0.12, fin - foot - 1.0, 0.1), Vector3(x + (k - 1) * 0.5, foot + (fin - foot) * 0.5, -0.44), neon.lerp(Color.WHITE, 0.3), "light", MAIN, neon * (1.0 if k == 1 else 0.6))
	kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3.ONE * 1.1), Vector3(x, fin + 0.5, 0.1)), trim)


## The ground floor at the sides that no neighbour hides (from z0 back to z1), and behind where nothing
## stands there either.
static func _open_sides(kit: RefCounted, lot: Dictionary, wide: float, tall: float, z0: float, z1: float, trim: Color) -> void:
	var corner := int(lot.get("corner", 0))
	var free: bool = lot.get("free", false)
	var wall: Color = lot["color"]
	var dice := int(lot["own"])
	if free or corner > 0:
		var right := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(wide * 0.5, 0, z0))
		kit.in_turn(SideWall.ground_floor.bind(Facade.new(kit, right, z1 - z0), tall, wall, trim, _dice(hash([dice, "right"]))))
	if free or corner < 0:
		var left := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-wide * 0.5, 0, z1))
		kit.in_turn(SideWall.ground_floor.bind(Facade.new(kit, left, z1 - z0), tall, wall, trim, _dice(hash([dice, "left"]))))
	if free:
		kit.in_turn(SideWall.ground_floor.bind(Facade.new(kit, Transform3D(Basis(Vector3.UP, PI), Vector3(wide * 0.5, 0, z1)), wide), tall, wall, trim, _dice(hash([dice, "back"]))))


## Music behind a dark front: its name in a frame of neon, a marquee of bulbs over the door,
## slits of colored light.
## Where the front of a club stands, behind the line of the row (m).
const CLUB_FRONT := 0.4


## The ground floor of a building of this kind that one can walk into (core/room.gd): walls
## round an empty room, a front with a way in, and the floors above. What is solid too.
static func ground_floor(kit: RefCounted, lot: Dictionary) -> void:
	var size: Vector3 = masses(lot)[0]["size"]
	var room_h: float = kit.SHOP_ROOM_HEIGHT
	var wall: Color = lot["color"]
	kit.push(_on(Vector3(0, 0, CLUB_FRONT)))
	kit._hall_room(size.x, size.z, size.y, wall, false)
	var beside: float = (size.x - kit.SHOP_DOOR_WIDTH) * 0.5
	for side: float in [-1.0, 1.0]:
		kit.add("box", Vector3(beside, room_h, 0.22), Vector3(side * (size.x - beside) * 0.5, room_h * 0.5, 0.09), wall)  # (before the ends of the room's ceiling and walls)
		kit.add("box", Vector3(0.02, room_h, size.z), Vector3(side * size.x * 0.5, room_h * 0.5, size.z * 0.5), wall)  # (the room's own walls are lighter)
	kit.add("box", Vector3(kit.SHOP_DOOR_WIDTH, room_h - 2.65, 0.2), Vector3(0, (room_h + 2.65) * 0.5, 0.1), wall)
	var above := Vector3(size.x, size.y - room_h, size.z)
	kit.occluder(above, Vector3(0, room_h + above.y * 0.5, size.z * 0.5), 0.6)
	kit.put(kit.unit("box"), kit.sized(above * Vector3(0.98, 1.0, 0.98), Vector3(0, room_h + above.y * 0.5, size.z * 0.5)), Color.WHITE, "paint", kit.SHADE)
	kit.pop()


static func _club(kit: RefCounted, lot: Dictionary, own: RandomNumberGenerator) -> void:
	var body: Dictionary = masses(lot)[0]
	var size: Vector3 = body["size"]
	if lot.has("room"):
		body = body.duplicate()
		body["at"] = body["at"] + Vector3(0, kit.SHOP_ROOM_HEIGHT, 0)
		body["size"] = size - Vector3(0, kit.SHOP_ROOM_HEIGHT, 0)
	var neon: Color = NEON[int(lot["own"]) % NEON.size()]
	var other: Color = NEON[(NEON.find(neon) + 1 + own.randi() % 3) % NEON.size()]
	_walls(kit, body, 0, (lot["color"] as Color).lightened(0.15))
	var tube := func(from: Vector3, to: Vector3, color: Color) -> void:
		_box(kit, (to - from).abs() + Vector3.ONE * 0.09, (from + to) * 0.5, color.lerp(Color.WHITE, 0.3), "light", MAIN, color)
	# Lines of light round the front, floor by floor.
	for k in 3:
		var y := size.y - 0.55 - k * 0.32
		tube.call(Vector3(-size.x * 0.5 + 1.5, y, 0.12), Vector3(size.x * 0.5 - 1.5, y, 0.12), neon if k != 1 else other)
		if lot.get("corner", 0) != 0:
			var side := float(lot["corner"]) * (size.x * 0.5 + 0.04)
			tube.call(Vector3(side, y, 1.5), Vector3(side, y, size.z - 0.5), neon if k != 1 else other)
	if lot.get("corner", 0) != 0:
		_mural(kit, float(lot["corner"]), size, neon.lerp(Color("ff8a4a"), 0.35), other, own)
	var slits := roundi(size.x / 1.5)
	for k in slits:
		var x := lerpf(-size.x * 0.5 + 1.8, size.x * 0.5 - 1.8, (k + 0.5) / slits)
		if absf(x) > 2.6:
			_box(kit, Vector3(0.34, size.y * 0.32, 0.1), Vector3(x, size.y * 0.62, 0.16), other.darkened(0.4), "light", MAIN, other * (0.25 + 0.5 * own.randf()))
	# The name, framed.
	var board := Vector3(minf(size.x - 3.0, 9.0), 2.1, 0.35)
	var at := Vector3(0, 5.0, -0.25)
	_box(kit, board, at, Color("15131c"))
	for y: float in [-1.0, 1.0]:
		tube.call(at + Vector3(-board.x * 0.5, y * board.y * 0.5, -0.2), at + Vector3(board.x * 0.5, y * board.y * 0.5, -0.2), neon)
	for x: float in [-1.0, 1.0]:
		tube.call(at + Vector3(x * board.x * 0.5, -board.y * 0.5, -0.2), at + Vector3(x * board.x * 0.5, board.y * 0.5, -0.2), neon)
	_name(kit, lot["name"], at + Vector3(0, 0, -0.24), board.x - 0.8, 150, other.lerp(Color.WHITE, 0.4), other)
	# The marquee and the doors under it.
	kit.put(CityShapes.extrude(CityShapes.plan(6.4, 2.4, [0.9, 0.9, 0.0, 0.0]), 0.0, 0.4, true, true), _on(Vector3(0, 3.1, -0.9)), Color("23202c"))
	for k in 13:
		kit.put(kit.unit("bead"), Transform3D(Basis.from_scale(Vector3.ONE * 0.14), Vector3(lerpf(-2.9, 2.9, k / 12.0), 3.05, -1.95)), Color("ffe2a8"), "light", FINE, Color("ffd08a"))
	if lot.has("room"):
		for x: float in [-0.88, 0.88]:
			_box(kit, Vector3(0.14, 2.8, 0.5), Vector3(x, 1.4, 0.2), IRON, "plastic")
			tube.call(Vector3(x * 1.12, 0.1, -0.02), Vector3(x * 1.12, 2.8, -0.02), other)
	else:
		_box(kit, Vector3(3.2, 2.7, 0.12), Vector3(0, 1.35, 0.12), other.darkened(0.5), "light", MAIN, other * 0.5)
		for x: float in [-1.65, 0.0, 1.65]:
			_box(kit, Vector3(0.14, 2.8, 0.16), Vector3(x, 1.4, 0.06), IRON, "plastic")
	# What is on, and the rope for the queue.
	var films := String(lot.get("room", "")).contains("cinema") or String(lot["name"]).contains("PICTURES")
	var first := own.randi() % Posters.FILMS
	for side: float in [-1.0, 1.0]:
		var here := Vector3(side * (size.x * 0.5 - 2.4), 1.65, 0.0)
		_box(kit, Vector3(1.36, 2.02, 0.1), here + Vector3(0, 0, CLUB_FRONT - 0.05), IRON, "plastic", FINE)
		_box(kit, Vector3(1.0, 0.06, 0.2), here + Vector3(0, 1.08, CLUB_FRONT - 0.12), Color("ffe2a8"), "light", FINE, Color("ffd08a"))
		var bill := first + int(side > 0.0) if films else Posters.FILMS + (first + int(side > 0.0)) % (Posters.PRINTS.size() - Posters.FILMS)
		kit.put(Posters.sheet(kit, bill), _on(here + Vector3(0, 0, CLUB_FRONT - 0.11)) * Transform3D(Basis.from_scale(Vector3(1.9, 1.9, 1.0)), Vector3.ZERO), Color.WHITE, "light", FINE, Color("3a342c"))
		for z: float in [-0.7, -2.1]:
			kit.segment(Vector3(side * 2.4, 0, z), Vector3(side * 2.4, 0.95, z), 0.06, Color("c9b27a"), "plastic", FINE)
		kit.cable(Vector3(side * 2.4, 0.9, -0.7), Vector3(side * 2.4, 0.9, -2.1), 0.2, 0.05)


## A sun going down over the sea by night, painted on the wall round the corner of a club: it
## has no windows there, and half a street would look at bare plaster.
static func _mural(kit: RefCounted, side: float, size: Vector3, sun: Color, sea: Color, own: RandomNumberGenerator) -> void:
	var frame := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(size.x * 0.5, 0, CLUB_FRONT)) if side > 0.0 else Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-size.x * 0.5, 0, CLUB_FRONT + size.z))
	var night := Color("2b2350")
	SideWall._sun_and_sea(Facade.new(kit, frame, size.z), 0.3, size.y - 1.5, [night, sun, sea.lerp(night, 0.35), Color("4a2f6b"), sea.lerp(night, 0.65)], own)


static func _showroom(kit: RefCounted, lot: Dictionary) -> void:
	var w: float = lot["w"]
	var tall: float = lot["tall"]
	var d: float = lot["d"]
	var trim := WHITE
	_box(kit, Vector3(w, tall - 1.4, d - 2.2), Vector3(0, (tall - 1.4) * 0.5, d * 0.5 + 1.1), (lot["color"] as Color))
	_lobby(kit, w, tall - 1.2, 1.4, 4.2, trim, Color("f2e6c8"))
	_open_sides(kit, lot, w, tall - 1.4, 2.2, d, Color("8d9297"))
	kit.put(CityShapes.extrude(CityShapes.plan(w, d + 1.6, [2.4, 2.4, 0.0, 0.0]), 0.0, 1.3, true, true), _on(Vector3(0, tall - 1.3, d * 0.5 - 0.8)), trim)
	_box(kit, Vector3(w - 4.0, 0.14, 0.12), Vector3(0, tall - 1.15, -1.62), Color("9fd8ff"), "light", MAIN, Color("6fc4ff"))
	_name(kit, lot["name"], Vector3(0, tall - 0.62, -1.66), w * 0.7, 130, IRON, Color("bfe6ff"))
	# What it sells, turning its good side to the street.
	for k in 3:
		var x := (k - 1) * w * 0.3
		kit.put(CityShapes.extrude(CityShapes.circle(4.4, 20), 0.0, 0.12), _on(Vector3(x, 0, -0.1 + 1.0)), Color("d9d5ca"))


static func _bay(kit: RefCounted, lot: Dictionary, own: RandomNumberGenerator) -> void:
	var w: float = lot["w"]
	var d: float = lot["d"]
	var tall: float = lot["tall"]
	var color: Color = lot["color"]
	var middle := bay_middle(lot).x
	var room := BAY_DOOR + 1.2
	var accent: Color = kit.color_of(kit.pick_own(own, "awning_colors", ["awning_orange"]))
	for m: Dictionary in masses(lot):
		var size: Vector3 = m["size"]
		if int(m["look"]) > 0:
			_walls(kit, m, own.randi() % 64, WHITE)
		else:
			_box(kit, size, (m["at"] as Vector3) + Vector3(0, size.y * 0.5, 0), color)
	# Over the door: a shutter rolled up, a stripe, the name.
	_box(kit, Vector3(BAY_DOOR, 0.5, 0.5), Vector3(middle, BAY_TALL - 0.2, 0.35), Color("9ea3a8"), "plastic")
	_box(kit, Vector3(w, 0.9, 0.3), Vector3(0, BAY_TALL + 0.3, -0.1), accent)
	_name(kit, lot["name"], Vector3(0, BAY_TALL + 0.3, -0.27), w * 0.8, 105, WHITE, Color("ffe9c4"))
	# Inside: a clean floor with a pit's edge painted on it, lamps, shelves on the back wall.
	_box(kit, Vector3(room, 0.02, BAY_DEPTH), Vector3(middle, 0.01, BAY_DEPTH * 0.5), Color("8f8d88"))
	for side: float in [-1.0, 1.0]:
		_box(kit, Vector3(0.14, 0.012, 6.0), Vector3(middle + side * 1.5, 0.026, 4.4), Color("e8b923"))
		_box(kit, Vector3(0.18, 0.08, 5.0), Vector3(middle + side * 1.6, BAY_TALL - 0.08, 4.4), Color("f4f6ff"), "light", MAIN, Color("e6edff"))
	for k in 6:
		var x := middle + (k - 2.5) * 0.85
		kit.put(kit.unit("drum"), Transform3D(Basis.from_scale(Vector3(0.5, 0.75, 0.5)), Vector3(x, 0.4, BAY_DEPTH - 0.45)), BOXES[own.randi() % BOXES.size()], "plastic", FINE)
		kit.put(kit.unit("jar"), Transform3D(Basis.from_scale(Vector3(0.3, 0.36, 0.3)), Vector3(x, 1.75, BAY_DEPTH - 0.35)), NEON[own.randi() % NEON.size()], "plastic", FINE)
	_box(kit, Vector3(room - 0.6, 0.06, 0.5), Vector3(middle, 1.55, BAY_DEPTH - 0.3), Color("8a6f52"), "paint", FINE)
	# The office beside it.
	var x0 := middle + room * 0.5
	var wide := w * 0.5 - x0
	kit.put(kit.unit("pane"), Transform3D(Basis.from_scale(Vector3(wide - 1.6, 1.7, 1)), Vector3(x0 + wide * 0.5 - 0.35, 1.75, -0.06)), GLASS, "window", MAIN, Shophouse.LIT[0])
	_box(kit, Vector3(0.95, 2.2, 0.1), Vector3(w * 0.5 - 0.75, 1.1, -0.05), accent.darkened(0.2))


## A gantry on rails, its boom out over the water.
static func _crane(kit: RefCounted, lot: Dictionary) -> void:
	var color: Color = lot["color"]
	var far := WHITE
	for x: float in [-8.0, 8.0]:
		for z: float in [1.0, 11.0]:
			_box(kit, Vector3(1.1, 27, 1.1), Vector3(x, 13.5, z), color)
			_box(kit, Vector3(1.7, 1.2, 3.0), Vector3(x, 0.7, z), IRON, "plastic")
		kit.segment(Vector3(x, 4, 1), Vector3(x, 25, 11), 0.6, color, "paint")
		_box(kit, Vector3(0.9, 0.9, 10), Vector3(x, 4, 6), color)
		_box(kit, Vector3(1.0, 1.2, 12), Vector3(x, 26.5, 6), color)
	for z: float in [1.0, 11.0]:
		_box(kit, Vector3(17, 1.4, 1.1), Vector3(0, 26.7, z), color)
	# The boom: two beams with a lattice between, stayed from a mast.
	for x: float in [-1.5, 1.5]:
		_box(kit, Vector3(0.5, 1.4, 58), Vector3(x, 28, -14), color)
	for k in 15:
		var z := 14.0 - k * 4.0
		kit.segment(Vector3(-1.5, 28.5, z), Vector3(1.5, 28.5, z - 4.0), 0.22, far, "paint")
	kit.segment(Vector3(0, 27, 2), Vector3(0, 41, 2), 1.0, color, "paint")
	for z: float in [-40.0, -20.0, 14.0]:
		kit.segment(Vector3(0, 40.5, 2), Vector3(0, 28.6, z), 0.18, far, "paint")
	_box(kit, Vector3(2.4, 2.2, 2.6), Vector3(0, 26, -9), far)
	kit.put(kit.unit("pane"), Transform3D(Basis.from_scale(Vector3(2.0, 1.2, 1)), Vector3(0, 26, -10.36)), GLASS, "window", MAIN, Shophouse.LIT[0])
	for z: float in [-42.0, 2.0]:
		kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3.ONE * 0.7), Vector3(0, 29.4 if z < 0.0 else 41.4, z)), Color("ff4a3a"), "light", MAIN, Color("ff2a1a"))


## The tallest thing in the city: it narrows to a mast you can see from any street.
static func _spire(kit: RefCounted, lot: Dictionary) -> void:
	var all := masses(lot)
	for i in all.size() - 2:  # (the last two are what it comes down to from afar)
		var m: Dictionary = all[i]
		var size: Vector3 = m["size"]
		var r := size.x * (0.2 if i == 0 else 0.34)
		kit.in_turn(_walls.bind(kit, m, int(lot["own"]), WHITE, 1.0))
		if i > 0:
			kit.in_turn(_ledges.bind(kit, m, 19.0, 0.16, 0.35, WHITE))
			for side in 4:  # ribs up its rounded corners, lit at night
				var a := (side + 0.5) * PI * 0.5
				var p: Vector3 = (m["at"] as Vector3) + Vector3(cos(a), 0, sin(a)) * (sqrt(2.0) * (size.x * 0.5 - r) + r)
				_box(kit, Vector3(0.5, size.y, 0.5), p + Vector3(0, size.y * 0.5, 0), WHITE, "light", MAIN, Color("bfe0ff") * 0.5)
	for side in 4:
		kit.push(Transform3D(Basis(Vector3.UP, -side * PI * 0.5), Vector3.ZERO) * _on(Vector3(0, 0, -15)))
		_box(kit, Vector3(8, 0.4, 3.2), Vector3(0, 4.4, -1.2), WHITE)
		_box(kit, Vector3(5.0, 4.0, 0.2), Vector3(0, 2.0, -0.05), Color("b89a5e"), "light", MAIN, Color("ffd9a0") * 0.7)
		_name(kit, lot["name"], Vector3(0, 6.6, -0.12), 14.0, 130, IRON, Color("ffe9c4"))
		kit.pop()
	var top: Vector3 = all[-2]["at"]
	kit.put(CityShapes.tube(PackedVector3Array([top, top + Vector3(0, 4, 0), top + Vector3(0, 28, 0)]), PackedFloat32Array([2.4, 0.8, 0.12]), 8), Transform3D.IDENTITY, WHITE, "plastic")
	for y: float in [9.0, 18.0, 28.0]:
		kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3.ONE * 1.1), top + Vector3(0, y, 0)), Color("ff4a3a"), "light", MAIN, Color("ff2a1a"))


static func _lighthouse(kit: RefCounted) -> void:
	var red := Color("c8382f")
	var foot := 0.0
	for k in 5:
		var low := lerpf(2.9, 1.9, k / 5.0)
		var high := lerpf(2.9, 1.9, (k + 1) / 5.0)
		kit.put(CityShapes.tube(PackedVector3Array([Vector3(0, foot, 0), Vector3(0, foot + 5.2, 0)]), PackedFloat32Array([low, high]), 16), Transform3D.IDENTITY, WHITE if k % 2 == 0 else red)
		foot += 5.2
	kit.put(CityShapes.extrude(CityShapes.circle(6.0, 16), 0.0, 0.3, true, true), _on(Vector3(0, 26, 0)), WHITE)
	var rail := PackedVector3Array()
	for k in 17:
		rail.append(Vector3(cos(TAU * k / 16.0) * 2.8, 27.3, sin(TAU * k / 16.0) * 2.8))
	kit.put(CityShapes.tube(rail, PackedFloat32Array([0.05])), Transform3D.IDENTITY, IRON, "plastic")
	kit.put(CityShapes.extrude(CityShapes.circle(3.2, 12), 0.0, 2.6), _on(Vector3(0, 26.3, 0)), Color("ffe9b0"), "light", MAIN, Color("ffe2a0") * 1.8)
	kit.put(kit.unit("cone"), Transform3D(Basis.from_scale(Vector3(4.4, 2.0, 4.4)), Vector3(0, 29.9, 0)), red)
	_box(kit, Vector3(1.2, 2.3, 0.3), Vector3(0, 1.15, -2.85), red)


static func _chimney(kit: RefCounted, lot: Dictionary) -> void:
	var color: Color = lot["color"]
	kit.put(CityShapes.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 4, 0), Vector3(0, 41, 0), Vector3(0, 42, 0), Vector3(0, 44, 0)]), PackedFloat32Array([2.4, 2.1, 1.3, 1.65, 1.6]), 14, true), Transform3D.IDENTITY, color)
	for y: float in [30.0, 34.0]:
		kit.put(CityShapes.extrude(CityShapes.circle(3.4 - (y - 30.0) * 0.06, 14), 0.0, 1.4, false), _on(Vector3(0, y, 0)), WHITE)
	# The name of the yard, down its side.
	for side: float in [-1.0, 1.0]:
		var turned := Basis(Vector3.UP, 0.0 if side < 0.0 else PI) * Basis(Vector3.FORWARD, PI * 0.5)
		kit.put(CityShapes.letters(lot["name"], 220), Transform3D(turned, Vector3(0, 19, side * 1.98)), WHITE)
	kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3.ONE * 0.7), Vector3(0, 44.6, 0)), Color("ff4a3a"), "light", MAIN, Color("ff2a1a"))


## The big wheel: a rim, spokes, cabins in every color, bulbs all the way round.
static func _wheel(kit: RefCounted, own: RandomNumberGenerator) -> void:
	const RADIUS := 21.0
	const HUB := 25.0
	const CABINS := 20
	kit.put(CityShapes.extrude(CityShapes.plan(12, 8, [1.5, 1.5, 1.5, 1.5]), 0.0, 1.2), Transform3D.IDENTITY, PAVING.lightened(0.15))
	for z: float in [-3.4, 3.4]:
		for x: float in [-7.0, 7.0]:
			kit.segment(Vector3(x, 0, z * 1.4), Vector3(0, HUB, z * 0.55), 0.9, WHITE, "plastic")
	kit.segment(Vector3(0, HUB, -2.4), Vector3(0, HUB, 2.4), 1.8, Color("2ea3a0"), "plastic")
	var turn := own.randf() * TAU
	for z: float in [-1.5, 1.5]:
		kit.put(CityShapes.tube(_circle(RADIUS, HUB, 48, z), PackedFloat32Array([0.22]), 5), Transform3D.IDENTITY, WHITE, "plastic")
		kit.put(CityShapes.tube(_circle(RADIUS - 0.5, HUB, 48, z), PackedFloat32Array([0.09])), Transform3D.IDENTITY, Color("ffd6ee"), "light", MAIN, Color("ff6fc0"))
	for k in CABINS:
		var a := turn + TAU * k / CABINS
		var out := Vector3(cos(a), sin(a), 0)
		var at := Vector3(0, HUB, 0) + out * RADIUS
		for z: float in [-1.5, 1.5]:
			kit.segment(Vector3(0, HUB, z), at + Vector3(0, 0, z), 0.1, WHITE, "plastic")
		kit.segment(at + Vector3(0, 0, -1.5), at + Vector3(0, 0, 1.5), 0.2, IRON, "plastic")
		var color: Color = Shophouse.GOODS[k % Shophouse.GOODS.size()]
		kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3(2.4, 2.5, 2.2)), at + Vector3(0, -1.6, 0)), color)
		kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3(2.48, 1.1, 2.28)), at + Vector3(0, -1.35, 0)), GLASS, "window", MAIN, Shophouse.LIT[k % 4])
