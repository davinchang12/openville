extends Node3D
## Where boats lie, from the region's "world.harbour". Each line of its "berths" is one boat
## and its place:
##
##   {"block": [x, z], "pontoon": n, "vehicle"}   across the end of a marina's pontoon
##   ... with "side": -1 or 1                     beside its last posts, bow in
##   {"block": [x, z], "along": 0..1, "vehicle"}  alongside a quay
##   {"pier": metres back from its end, ...}      nose in at a float beside the pier
##
## "fuel" {block, pontoon} is where a marina sells fuel, "lab" {block, along, vehicle} a barge
## the people who study the sea work from, with their submarine under its gantry.
##
## The boats are ordinary vehicles: they are saved where you leave them, and the city takes
## back what you left lying about as it does with cars.

const Yard := preload("res://core/yard.gd")
const Shapes := preload("res://core/shapes.gd")
const Pieces := preload("res://core/city_pieces.gd")
const CityPlan := preload("res://core/city_plan.gd")

const PLANK := Color("a98560")
const STEEL := Color("7b8187")
const HULL := Color("d8612f")
const WHITE := Color("eef0ec")
const GLASS := Color("4f6f86")
## Between a boat and what it lies at (m).
const FENDERS := 0.35
## The barge: along the quay, out from it, and how far its middle is out.
const BARGE := Vector2(13.0, 8.0)
const FLOAT := Vector2(7.0, 2.6)

var world: Node
var _cfg: Dictionary = {}


func setup(p_world: Node) -> void:
	world = p_world
	_cfg = world.region.get("world", {}).get("harbour", {})
	for berth: Dictionary in _cfg.get("berths", []):
		if berth.has("pier") and world.pier:
			_lay_float(float(berth["pier"]))
			break
	if _shore(_cfg.get("fuel", {})) != {}:
		_sell_fuel()
	if _shore(_cfg.get("lab", {})) != {}:
		_moor_the_lab()
	populate()


## A boat at every place there is.
func populate() -> void:
	var berths: Array = _cfg.get("berths", [])
	for i in berths.size():
		_moor(String(berths[i]["vehicle"]), berths[i], "mooring:%d" % i)
	if _cfg.has("lab"):
		_moor(String(_cfg["lab"]["vehicle"]), _cfg["lab"], "mooring:lab")


func _moor(id: String, berth: Dictionary, key: String) -> void:
	var at := _front(berth)
	if at == Transform3D():
		return
	var boat: Node3D = world.spawn_vehicle(id, at.origin, 0.0, key)
	if boat == null:
		return
	var half: Vector2 = boat._half
	var turn := PI * 0.5  # (along the front)
	var off := Vector3(0.0, 0.0, -half.y - FENDERS)
	if berth.has("side"):
		var side := float(berth["side"])
		turn = PI * 0.5 * side
		off = Vector3(side * (1.1 + half.x + FENDERS), 0.0, 2.2)
	elif berth.has("pier"):
		turn = PI
		off = Vector3(float(berth.get("along", 0.0)), 0.0, -half.x - 0.15)
	at = at * Transform3D(Basis(Vector3.UP, turn), off)
	at.origin.y = world.world_gen.sea_level
	boat.global_transform = at
	boat.home = at


## The edge a boat lies at: x along it, -z out over the water. The identity where this world
## has no such place.
func _front(berth: Dictionary) -> Transform3D:
	if berth.has("pier"):
		return _float_at(float(berth["pier"])) if world.pier else Transform3D()
	var shore := _shore(berth)
	if shore.is_empty():
		return Transform3D()
	var frame: Transform3D = shore["at"]
	if berth.has("pontoon"):
		return frame * Transform3D(Basis(), Vector3(Pieces.pontoons(shore["length"])[int(berth["pontoon"])], 0.0, -Pieces.PONTOON))
	var along := float(berth["along"]) * float(shore["length"])
	return frame * Transform3D(Basis(), Vector3(along, 0.0, -BARGE.y - 0.9 if berth == _cfg.get("lab") else -0.3))


## The quay or marina of a block, as core/city_lots.gd laid it out; {} where there is none.
func _shore(berth: Dictionary) -> Dictionary:
	if not berth.has("block") or not CityPlan.of(world.city_cfg).streamed:
		return {}
	var block: Dictionary = world.city.lots.blocks.get(Vector2i(int(berth["block"][0]), int(berth["block"][1])), {})
	for piece: Dictionary in block.get("pieces", []):
		if piece["what"] == "quay" or piece["what"] == "marina":
			return piece
	return {}


# --- What is built there ---------------------------------------------------------------------

## A place of its own to put things on: `at` is where the edge is, y the level of the sea.
func _site(name_of: String, at: Transform3D) -> Yard:
	var site := Yard.new()
	site.name = name_of
	at.origin.y = world.world_gen.sea_level
	site.transform = at
	site.body = StaticBody3D.new()
	site.add_child(site.body)
	add_child(site)
	return site


## Halfway down the pier, on the side its ladder is on: where the small ones are let out.
func _float_at(back: float) -> Transform3D:
	var end: Vector3 = world.pier.get_meta("end")
	var out: Vector3 = end - world.pier.get_meta("start")
	out.y = 0.0
	out = out.normalized()
	var aside := Vector3(out.z, 0.0, -out.x)
	var middle := end - out * back + aside * (1.8 + FLOAT.y)
	return Transform3D(Basis(aside.cross(Vector3.UP), Vector3.UP, -aside), Vector3(middle.x, world.world_gen.sea_level, middle.z))


func _lay_float(back: float) -> void:
	var site := _site("Float", _float_at(back))
	var middle := Vector3(0.0, 0.0, FLOAT.y * 0.5)
	for x: float in [-1.0, 1.0]:
		_drum(site, middle + Vector3(0.0, 0.12, x * (FLOAT.y * 0.5 - 0.35)), FLOAT.x - 0.4, 0.34, Color("2c6e8f"))
	site.slab(Vector3(FLOAT.x, 0.12, FLOAT.y), middle + Vector3(0.0, 0.5, 0.0), PLANK, "wood")
	for x: float in [-1.0, 1.0]:
		site.block(Vector3(0.09, 0.14, 0.42), Vector3(x * 2.6, 0.63, 0.2), Color("3c4146"), "metal")
	# Halfway up to the pier's planks, for whoever comes back.
	site.slab(Vector3(1.6, 0.7, 0.5), Vector3(0.0, 0.62, FLOAT.y - 0.25), PLANK.darkened(0.15), "wood")
	site.finish(260.0)


## A drum along x that floats.
func _drum(site: Yard, at: Vector3, long: float, radius: float, color: Color) -> void:
	var rings: Array[PackedVector3Array] = []
	for ring: Array in [[-0.5, 0.55], [-0.485, 0.92], [-0.46, 1.0], [0.46, 1.0], [0.485, 0.92], [0.5, 0.55]]:
		rings.append(Shapes.ring(ring[0] * long, ring[1] * radius, ring[1] * radius, -radius * ring[1], radius * ring[1], 1.0, 12))
	site.batch.put(Shapes.loft(rings), Transform3D(Basis(Vector3.UP, PI * 0.5), at), color, "plastic")


## Two pumps and a small roof at the end of a pontoon. core/gas_stations.gd does the selling.
func _sell_fuel() -> void:
	var berth: Dictionary = _cfg["fuel"]
	var site := _site("FuelDock", _front(berth))
	var deck: float = Pieces.PLANKS
	for x: float in [-0.62, 0.62]:
		var at := Vector3(x, deck, 1.5)
		site.rounded(Vector3(0.42, 1.35, 0.36), 0.08, at + Vector3(0, 0.67, 0), Color("c8352b"))
		site.rounded(Vector3(0.3, 0.3, 0.02), 0.008, at + Vector3(0, 1.08, -0.18), Color("dfe8e4"), "light")
		site.rounded(Vector3(0.46, 0.1, 0.4), 0.04, at + Vector3(0, 1.38, 0), WHITE)
		# The hose, in a loop from its side.
		var from := at + Vector3(0.22 * signf(x), 1.0, 0)
		for k in 6:
			var a := PI * k / 6.0
			var b := PI * (k + 1) / 6.0
			site.pole(from + Vector3(0.09 * sin(a) * signf(x), -0.35 + 0.35 * cos(a), -0.1 * a / PI), from + Vector3(0.09 * sin(b) * signf(x), -0.35 + 0.35 * cos(b), -0.1 * b / PI), 0.035, Color("23262a"), "rubber")
		site.solid(Vector3(0.44, 1.4, 0.4), at + Vector3(0, 0.7, 0))
	for x: float in [-0.95, 0.95]:
		site.pole(Vector3(x, deck, 2.3), Vector3(x, deck + 2.6, 2.3), 0.09, STEEL)
	var roof: Array[PackedVector3Array] = []
	for end: Array in [[0.3, 0.1], [0.42, 0.0], [2.9, 0.0], [3.02, 0.1]]:
		var ring := PackedVector3Array()
		for k in 9:
			var u := k / 8.0
			ring.append(Vector3(lerpf(1.45, -1.45, u), 2.62 + deck + sin(PI * u) * 0.34 - float(end[1]) * 0.4, end[0]))
		ring.append(Vector3(-1.45, 2.52 + deck + float(end[1]) * 0.3, end[0]))
		ring.append(Vector3(1.45, 2.52 + deck + float(end[1]) * 0.3, end[0]))
		roof.append(ring)
	site.batch.put(Shapes.loft(roof), Transform3D(), WHITE, "metal")
	site.words("FUEL", Vector3(0, deck + 2.72, 0.27), 0.34, Color("c8352b"), PI)
	site.finish(420.0)
	if world.gas_stations:
		world.gas_stations.add_dock(site.to_global(Vector3(0, 0, -1.5)))


## The barge the sea is studied from: a hull, a cabin with instruments on its roof, and a
## gantry over the water its submarine hangs from when it is out of it.
func _moor_the_lab() -> void:
	var front := _front(_cfg["lab"])
	var site := _site("ResearchBarge", front * Transform3D(Basis(), Vector3(0, 0, BARGE.y * 0.5 + 0.2)))
	var deck: float = Pieces.PLANKS + 0.06
	var hull: Array[PackedVector3Array] = []
	for ring: Array in [[-0.5, 0.86, 0.1], [-0.47, 0.97, -0.3], [-0.4, 1.0, -0.62], [0.4, 1.0, -0.62], [0.47, 0.97, -0.3], [0.5, 0.86, 0.1]]:
		hull.append(Shapes.ring(ring[0] * BARGE.x, ring[1] * BARGE.y * 0.46, ring[1] * BARGE.y * 0.5, ring[2], deck, 0.12, 16))
	site.batch.put(Shapes.loft(hull), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO), HULL, "metal")
	site.block(Vector3(BARGE.x - 0.5, 0.03, BARGE.y - 0.5), Vector3(0, deck + 0.005, 0), Color("6f7a7c"), "concrete")
	site.solid(Vector3(BARGE.x, 2.0, BARGE.y), Vector3(0, deck - 1.0, 0))
	# The way down to it from the quay: planks on a slope.
	var quay: float = CityPlan.CURB_HEIGHT - world.world_gen.sea_level
	var high := Vector3(-4.4, quay, BARGE.y * 0.5 + 0.9)
	var low := Vector3(-4.4, deck + 0.04, BARGE.y * 0.5 - 1.7)
	var way := Transform3D(Basis(Vector3.RIGHT, -atan2(high.y - low.y, high.z - low.z)), (high + low) * 0.5 - Vector3(0, 0.05, 0))
	site.batch.put(Yard.MeshBatcher.unit_arrays("box"), way * Transform3D(Basis.from_scale(Vector3(1.4, 0.1, high.distance_to(low))), Vector3.ZERO), PLANK, "wood")
	site.solid_at(Vector3(1.4, 0.1, high.distance_to(low)), way)
	_cabin(site, Vector3(2.6, deck, 1.0))
	_gantry(site, deck)
	# Bottles, a winch and boxes, where they are out of the way.
	var bottle: Array[PackedVector3Array] = [Shapes.ring(0.0, 0.11, 0.11, -0.11, 0.11, 1.0, 10), Shapes.ring(1.05, 0.11, 0.11, -0.11, 0.11, 1.0, 10), Shapes.ring(1.2, 0.04, 0.04, -0.04, 0.04, 1.0, 10)]
	for k in 5:
		site.batch.put(Shapes.loft(bottle), Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(-1.9 + k * 0.3, deck, 3.2)), Color("f0b429") if k % 2 == 0 else Color("2ea3a0"), "metal")
	site.solid(Vector3(1.5, 1.2, 0.3), Vector3(-1.3, deck + 0.6, 3.2))
	for box: Array in [[Vector3(-5.6, 0.32, -1.2), Vector3(0.9, 0.64, 0.7), 0.2, "f0b429"], [Vector3(-5.5, 0.27, 0.0), Vector3(0.8, 0.54, 0.6), -0.3, "eef0ec"], [Vector3(-5.6, 0.86, -1.2), Vector3(0.6, 0.42, 0.5), 0.5, "2ea3a0"]]:
		site.rounded(box[1], 0.06, box[0] + Vector3(0, deck, 0), Color(box[3]), "plastic", box[2])
	site.solid(Vector3(1.0, 1.0, 2.0), Vector3(-5.6, deck + 0.5, -0.6))
	# A rail on the three sides that have no work done over them.
	for run: Array in [[Vector3(-6.2, 0, -3.6), Vector3(-6.2, 0, 3.6)], [Vector3(6.2, 0, -3.6), Vector3(6.2, 0, 3.6)], [Vector3(-3.2, 0, 3.7), Vector3(6.2, 0, 3.7)]]:
		var from: Vector3 = run[0] + Vector3(0, deck, 0)
		var to: Vector3 = run[1] + Vector3(0, deck, 0)
		for up: float in [0.5, 1.0]:
			site.pole(from + Vector3(0, up, 0), to + Vector3(0, up, 0), 0.045, WHITE)
		var posts := roundi(from.distance_to(to) / 1.8)
		for k in posts + 1:
			var foot := from.lerp(to, float(k) / posts)
			site.pole(foot, foot + Vector3(0, 1.0, 0), 0.05, WHITE)
		var along := to - from
		site.solid(Vector3(maxf(absf(along.x), 0.1), 1.0, maxf(absf(along.z), 0.1)), (from + to) * 0.5 + Vector3(0, 0.5, 0))
	site.floodlight(Vector3(5.6, deck, -3.3), 4.6, Vector3(-0.6, 0, -1))
	site.finish(520.0)
	world.landmarks.append({"name": "TIDEWATER LAB", "role": "sea_lab", "pos": front * Vector3(-4.4, 0.0, BARGE.y + 2.5), "yaw": front.basis.get_euler().y})


func _cabin(site: Yard, at: Vector3) -> void:
	site.rounded(Vector3(6.2, 2.6, 3.6), 0.32, at + Vector3(0, 1.3, 0), WHITE)
	site.solid(Vector3(6.2, 2.7, 3.6), at + Vector3(0, 1.35, 0))
	site.rounded(Vector3(6.3, 0.34, 3.7), 0.14, at + Vector3(0, 0.62, 0), Color("2ea3a0"))
	for face: float in [-1.0, 1.0]:
		site.batch.put(Shapes.rounded_box(Vector3(3.6, 0.85, 0.08), 0.035), Transform3D(Basis(), at + Vector3(0.9, 1.6, face * 1.79)), GLASS, "window", Yard.MeshBatcher.MAIN, Color(0.7, 0.95, 0.9))
	site.rounded(Vector3(0.95, 2.0, 0.08), 0.03, at + Vector3(-2.1, 1.05, -1.79), Color("d8612f"))
	site.rounded(Vector3(0.34, 0.34, 0.1), 0.05, at + Vector3(-2.1, 1.5, -1.8), GLASS, "window")
	site.rounded(Vector3(6.6, 0.16, 4.0), 0.07, at + Vector3(0, 2.66, 0), Color("c9d2cf"))
	# On the roof: a dome, a dish, a mast that says how the wind blows.
	var dome: Array[PackedVector3Array] = []
	for k in 6:
		var a := PI * 0.5 * k / 5.0
		dome.append(Shapes.ring(sin(a) * 0.62, maxf(cos(a), 0.05) * 0.62, maxf(cos(a), 0.05) * 0.62, -maxf(cos(a), 0.05) * 0.62, maxf(cos(a), 0.05) * 0.62, 1.0, 14))
	site.batch.put(Shapes.loft(dome), Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), at + Vector3(2.0, 2.72, 0.4)), Color("f6f6f2"), "plastic")
	var mast := at + Vector3(-1.9, 2.7, 0.9)
	site.pole(mast, mast + Vector3(0, 2.6, 0), 0.07, STEEL)
	site.pole(mast + Vector3(-0.5, 2.1, 0), mast + Vector3(0.5, 2.1, 0), 0.045, STEEL)
	site.batch.put_cloth(Yard.WindCloth.flag(0.7, 0.36), mast + Vector3(0, 2.38, 0), Color("e8574f"))
	for x: float in [-0.5, 0.5]:
		site.rounded(Vector3(0.14, 0.14, 0.14), 0.06, mast + Vector3(x, 2.2, 0), Color("e8574f"), "plastic")
	site.words("TIDEWATER LAB", at + Vector3(0.4, 2.28, 1.83), 0.32, Color("1f5f5b"))


## Two bent legs over the edge and a beam between them, with the hook.
func _gantry(site: Yard, deck: float) -> void:
	for x: float in [-3.4, -0.4]:
		var foot := Vector3(x, deck, -2.7)
		var knee := Vector3(x, deck + 2.7, -3.5)
		var top := Vector3(x, deck + 3.5, -5.4)
		site.pole(foot, knee, 0.2, Color("f0b429"), "metal")
		site.pole(knee, top, 0.18, Color("f0b429"), "metal")
		site.pole(foot + Vector3(0, 0.1, 1.4), knee, 0.1, Color("f0b429"), "metal")
		site.solid(Vector3(0.24, 2.6, 0.5), foot + Vector3(0, 1.3, -0.3))
	site.pole(Vector3(-3.5, deck + 3.5, -5.4), Vector3(-0.3, deck + 3.5, -5.4), 0.2, Color("f0b429"), "metal")
	site.pole(Vector3(-1.9, deck + 3.5, -5.4), Vector3(-1.9, deck + 2.5, -5.4), 0.03, Color("2f3236"), "metal")
	site.rounded(Vector3(0.2, 0.3, 0.14), 0.05, Vector3(-1.9, deck + 2.4, -5.4), Color("c8352b"), "metal")
	_drum(site, Vector3(-1.9, deck + 0.42, -1.6), 1.1, 0.34, Color("4a5056"))
	site.solid(Vector3(1.2, 0.8, 0.8), Vector3(-1.9, deck + 0.4, -1.6))
