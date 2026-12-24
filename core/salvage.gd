extends Node3D
## What you bring up from the sea floor and who pays for it: a net at your hip that holds a
## few finds (core/sea_sites.gd), and a dive shop on the pier (region
## "world.harbour.dive_shop") that buys them, all at once, and sells a tank with a lamp and
## fills it. There is no list of what you carry: you see the net, and hear what it is worth.

const Yard := preload("res://core/yard.gd")
const Shapes := preload("res://core/shapes.gd")
const Pieces := preload("res://core/city_pieces.gd")
const PierBuilder := preload("res://core/pier_builder.gd")
const Humanoid := preload("res://core/humanoid.gd")
const Body := preload("res://core/body_mesh.gd")
const Diving := preload("res://core/diving.gd")

const HOLDS := 6
const TANK_PRICE := 650
## What a second of air costs in it.
const AIR_PRICE := 0.15
const HOURS := [7, 21]
## Down where it is this dark the lamp is on (m).
const LAMP_FROM := 9.0
const LOOK := 0.25
const DECK := Vector2(6.4, 5.6)
const TANK := {"parts": [
	{"type": "loft", "color": "yellow", "material": "metal", "corner": 1.0, "points": 14, "rot": [-90, 0, 0], "sections": [[-0.27, 0.05, 0.05, -0.05, 0.05], [-0.24, 0.085, 0.085, -0.085, 0.085], [0.2, 0.085, 0.085, -0.085, 0.085], [0.26, 0.05, 0.05, -0.05, 0.05], [0.29, 0.02, 0.02, -0.02, 0.02]]},
	{"type": "rounded", "size": [0.07, 0.06, 0.07], "radius": 0.02, "offset": [0, 0.31, 0], "color": "gunmetal", "material": "metal"},
	{"type": "rounded", "size": [0.19, 0.03, 0.19], "radius": 0.012, "offset": [0, 0.08, 0], "color": "dark", "material": "rubber"},
	{"type": "rounded", "size": [0.19, 0.03, 0.19], "radius": 0.012, "offset": [0, -0.12, 0], "color": "dark", "material": "rubber"},
	{"type": "cylinder", "size": [0.022, 0.34, 0.022], "offset": [0.1, 0.36, 0.1], "rot": [50, 40, 0], "color": "dark", "material": "rubber"}]}


## The shop's counter.
class Counter extends Node3D:
	var shop: Node

	func _ready() -> void:
		add_to_group("interactable")

	func can_interact(_player: Node) -> bool:
		return shop.open() and shop.offers() != ""

	func has_tag(tag: String) -> bool:
		return tag == "vendor"

	func interact(_player: Node) -> void:
		shop.trade()

	func cycle() -> void:
		shop.offer()


## Item ids in the net.
var net: Array[String] = []
var has_tank := false
var counter: Counter
var _world: Node
var _keeper: Humanoid
var _tank: BoneAttachment3D
var _bag: BoneAttachment3D
var _lamp: SpotLight3D
var _greeted := false
var _look_in := 0.0


func setup(world: Node) -> void:
	_world = world
	var cfg: Dictionary = world.region.get("world", {}).get("harbour", {}).get("dive_shop", {})
	if world.pier and not cfg.is_empty():
		_build_shop(float(cfg["pier"]))


func has_room() -> bool:
	return net.size() < HOLDS


func bring_up(id: String) -> void:
	net.append(id)
	var find: String = Content.display_name(Content.items[id])
	GameState.notify(Content.t("net_find", [find]) if has_room() else Content.t("net_full", [find]))
	Audio.play_ui("sounds/pick_up.wav", -4.0)
	_world.player.done_well.emit(0.1)
	_dress()


## What all of it is worth to the shop.
func worth() -> int:
	var sum := 0
	for id in net:
		sum += int(Content.items[id]["economy"]["price"])
	return sum


# --- Trade -----------------------------------------------------------------------------------

func open() -> bool:
	return _world.shop_open(HOURS, _world.day_night.time_of_day)


## What there is to be done at the counter just now: "finds", "tank", "air", or nothing.
func offers() -> String:
	if not net.is_empty():
		return "finds"
	if not has_tank:
		return "tank"
	return "air" if _air_price() > 0 else ""


func _air_price() -> int:
	return ceili((Diving.TANK - _air()) * AIR_PRICE - 0.5)


func _air() -> float:
	return _under().tank


func _under() -> Node:
	return _world.systems["diving"]


func offer() -> void:
	var line := ""
	match offers():
		"finds": line = Content.t("dive_finds", [GameState.format_money(worth())])
		"tank": line = Content.t("dive_tank", [GameState.format_money(TANK_PRICE)])
		"air": line = Content.t("dive_air", [GameState.format_money(_air_price())])
		_: line = Content.t("dive_ready")
	GameState.say(Content.t("dive_keeper"), line)


func trade() -> void:
	match offers():
		"finds":
			GameState.earn(worth())
			net.clear()
			Audio.play_ui("sounds/cash.wav", -6.0)
		"tank":
			if not _pay(TANK_PRICE):
				return
			has_tank = true
			_under().tank = Diving.TANK
		"air":
			if not _pay(_air_price()):
				return
			_under().tank = Diving.TANK
	_dress()
	offer()


func _pay(price: int) -> bool:
	if GameState.try_spend(price):
		return true
	GameState.say(Content.t("dive_keeper"), Content.t("vendor_short"))
	return false


# --- What you see of it ----------------------------------------------------------------------

func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = LOOK
	_dress()
	if counter == null:
		return
	var player: CharacterBody3D = _world.player
	var far := player.global_position.distance_to(counter.global_position)
	if far < 80.0:
		_keeper.visible = open()
	if far < 3.2 and not _greeted and open() and player.vehicle == null:
		_greeted = true
		offer()
	elif far > 7.0:
		_greeted = false


## In the water the tank is on your back and its lamp lit where it is dark; the net is at
## your hip for as long as there is something in it.
func _dress() -> void:
	var player: CharacterBody3D = _world.player
	var wet: bool = player.swimming or player.diving
	if has_tank and wet and _tank == null:
		_tank = _hung(Body.SPINE, Content.build_model(TANK), Vector3(0.0, 0.2, 0.2))
	if _tank:
		_tank.visible = has_tank and wet
	if not net.is_empty() and _bag == null:
		_bag = _hung(Body.HIPS, _net_of_finds(), Vector3(-0.24, -0.16, 0.04))
	if _bag:
		_bag.visible = not net.is_empty() and player.vehicle == null
		_bag.get_child(0).scale = Vector3.ONE * (0.6 + 0.08 * net.size())
	var dark: bool = player.diving and has_tank and (_world.water.level - player.global_position.y > LAMP_FROM or Materials.night > 0.5)
	if dark and _lamp == null:
		_lamp = SpotLight3D.new()
		_lamp.spot_range = 16.0
		_lamp.spot_angle = 32.0
		_lamp.light_energy = 5.0
		_lamp.light_color = Color(1.0, 0.95, 0.84)
		_lamp.position = Vector3(0.0, 1.0, -0.3)
		player.body().add_child(_lamp)
	if _lamp:
		_lamp.visible = dark


func _hung(bone: int, what: Node3D, at: Vector3) -> BoneAttachment3D:
	var strap := BoneAttachment3D.new()
	strap.bone_name = Body.NAMES[bone]
	(_world.player.body()._pelvis as Node3D).add_child(strap)
	what.position = at
	strap.add_child(what)
	return strap


## A net bag, lumpy with what is in it.
static func _net_of_finds() -> Node3D:
	return Content.build_model({"parts": [
		{"type": "loft", "color": "olive", "material": "cloth", "corner": 1.0, "points": 12, "rot": [-90, 0, 0], "sections": [[-0.3, 0.04, 0.05, -0.05, 0.04], [-0.24, 0.13, 0.12, -0.1, 0.11], [-0.1, 0.16, 0.15, -0.13, 0.12], [0.04, 0.1, 0.09, -0.08, 0.08], [0.1, 0.04, 0.04, -0.04, 0.04], [0.13, 0.055, 0.055, -0.05, 0.05]]},
		{"type": "sphere", "size": [0.17, 0.15, 0.17], "offset": [0.07, -0.17, 0.06], "color": "brass", "material": "metal"},
		{"type": "rounded", "size": [0.17, 0.12, 0.13], "radius": 0.03, "offset": [-0.07, -0.12, -0.06], "rot": [20, 30, 12], "color": "wall_terracotta", "material": "concrete"}]})


func save() -> Dictionary:
	var out := {}
	if not net.is_empty():
		out["net"] = net.duplicate()
	if has_tank:
		out["air"] = roundi(_air())
	return out


func restore(data: Dictionary) -> void:
	net.clear()
	for id: Variant in data.get("net", []):
		if Content.items.has(String(id)):
			net.append(String(id))
	has_tank = data.has("air")
	_under().tank = clampf(float(data.get("air", 0.0)), 0.0, Diving.TANK)
	_dress()


# --- The shop --------------------------------------------------------------------------------

## A deck beside the pier, level with it, near where it leaves the beach: a hut, a counter
## toward the planks, tanks and boards along its wall.
func _build_shop(from_start: float) -> void:
	var start: Vector3 = _world.pier.get_meta("start")
	var out: Vector3 = _world.pier.get_meta("end") - start
	out.y = 0.0
	out = out.normalized()
	var aside := Vector3(-out.z, 0.0, out.x)  # (the side the boat is on: the ladder has the other)
	var site := Yard.new()
	site.name = "DiveShop"
	site.transform = Transform3D(Basis(aside.cross(Vector3.UP), Vector3.UP, -aside), start + out * from_start + aside * (PierBuilder.WIDTH * 0.5 + DECK.y * 0.5))
	# (+Z is toward the pier: the counter looks that way.)
	site.body = StaticBody3D.new()
	site.add_child(site.body)
	add_child(site)
	var wood := Color("a98560")
	site.slab(Vector3(DECK.x, 0.3, DECK.y), Vector3(0, -0.15, 0), wood, "wood")
	site.solid(Vector3(DECK.x, 3.0, DECK.y), Vector3(0, -1.6, 0))
	for x: float in [-1.0, 0.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			site.pole(Vector3(x * (DECK.x * 0.5 - 0.3), -4.0, z * (DECK.y * 0.5 - 0.3)), Vector3(x * (DECK.x * 0.5 - 0.3), -0.2, z * (DECK.y * 0.5 - 0.3)), 0.28, Color("5e4630"), "wood")
	# The hut: walls on three sides, open over the counter.
	var wall := Color("2f7fb8")
	var trim := Color("f6f3ea")
	for side: float in [-1.0, 1.0]:
		site.rounded(Vector3(0.14, 2.7, 3.2), 0.05, Vector3(side * 2.4, 1.35, -0.9), wall, "wood")
		site.solid(Vector3(0.14, 2.7, 3.2), Vector3(side * 2.4, 1.35, -0.9))
	site.rounded(Vector3(4.9, 2.7, 0.14), 0.05, Vector3(0, 1.35, -2.45), wall, "wood")
	site.solid(Vector3(4.9, 2.7, 0.14), Vector3(0, 1.35, -2.45))
	site.rounded(Vector3(4.8, 1.0, 0.16), 0.05, Vector3(0, 0.5, 0.6), trim, "wood")
	site.rounded(Vector3(5.1, 0.08, 0.62), 0.03, Vector3(0, 1.03, 0.66), wood.darkened(0.2), "wood")
	site.solid(Vector3(4.9, 1.06, 0.6), Vector3(0, 0.53, 0.66))
	# A roof bowed like an upturned hull, and an awning in stripes over the counter.
	var roof: Array[PackedVector3Array] = []
	for z: float in [-2.75, 0.95]:
		var ring := PackedVector3Array()
		for k in 11:
			var u := k / 10.0
			ring.append(Vector3(lerpf(2.8, -2.8, u), 2.72 + sin(PI * u) * 0.62, z))
		ring.append(Vector3(-2.8, 2.6, z))
		ring.append(Vector3(2.8, 2.6, z))
		roof.append(ring)
	site.batch.put(Shapes.loft(roof), Transform3D(), trim, "metal")
	for k in 8:
		var x := -2.45 + 0.7 * k
		var strip: Array[PackedVector3Array] = []
		for step: Array in [[0.9, 2.62], [1.35, 2.52], [1.8, 2.3], [1.86, 2.12]]:
			strip.append(PackedVector3Array([Vector3(x + 0.35, step[1], step[0]), Vector3(x + 0.35, step[1] + 0.03, step[0]), Vector3(x - 0.35, step[1] + 0.03, step[0]), Vector3(x - 0.35, step[1], step[0])]))
		site.batch.put(Shapes.loft(strip), Transform3D(), Color("e8574f") if k % 2 == 0 else trim, "cloth")
	site.words("LOW TIDE DIVE", Vector3(0, 2.86, 0.97), 0.36, Color("1f4f78"))
	# Tanks in a rack, boards against the wall, a lifebelt.
	for k in 5:
		var tank: Array[PackedVector3Array] = [Shapes.ring(0.0, 0.1, 0.1, -0.1, 0.1, 1.0, 10), Shapes.ring(0.62, 0.1, 0.1, -0.1, 0.1, 1.0, 10), Shapes.ring(0.74, 0.03, 0.03, -0.03, 0.03, 1.0, 10)]
		site.batch.put(Shapes.loft(tank), Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(-1.9 + 0.3 * k, 0.0, -2.1)), [Color("f0b429"), Color("e8574f"), Color("2ea3a0")][k % 3], "metal")
	for k in 3:
		var board: Array[PackedVector3Array] = []
		for ring: Array in [[0.0, 0.05], [0.12, 0.16], [0.7, 0.26], [1.4, 0.24], [1.95, 0.1], [2.05, 0.02]]:
			board.append(Shapes.ring(ring[0], ring[1], ring[1], -0.03, 0.03, 0.9, 12))
		site.batch.put(Shapes.loft(board), Transform3D(Basis(Vector3.FORWARD, -0.1) * Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5), Vector3(2.62, 0.02, -2.0 + 0.62 * k)), [Color("ef7fa8"), Color("f0b429"), Color("4fc4dc")][k], "plastic")
	site.finish(240.0)
	counter = Counter.new()
	counter.shop = self
	counter.position = Vector3(0.6, 1.0, 0.7)
	counter.add_child(Content.build_model({"parts": [
		{"type": "rounded", "size": [0.34, 0.09, 0.2], "radius": 0.04, "offset": [0, 0.12, 0], "color": "teal_dark", "material": "rubber"},
		{"type": "rounded", "size": [0.3, 0.07, 0.02], "radius": 0.008, "offset": [0, 0.13, 0.1], "color": "wall_sky", "material": "glass"},
		{"type": "rounded", "size": [0.5, 0.012, 0.34], "radius": 0.005, "offset": [-0.1, 0.075, 0], "color": "navy", "material": "cloth"}]}))
	site.add_child(counter)
	_keeper = Humanoid.new()
	_keeper.configure("teal_dark", "wall_sand", "skin_medium")
	_keeper.position = Vector3(0.4, 0.0, -0.5)
	_keeper.rotation.y = PI
	site.add_child(_keeper)
	_world.landmarks.append({"name": "LOW TIDE DIVE", "role": "dive_shop", "pos": site.to_global(Vector3(0, 0, DECK.y * 0.5 + 1.0)), "yaw": site.rotation.y})
