extends Node3D
## Paint shops. Drive in and stop: the shutter comes down, there is a hissing, and a
## minute's work later (a few seconds of yours) the car is another colour and has other
## plates, and its dents are out. Whoever is looking for the old one is looking for
## something that is not there any more (`Wanted.forget_vehicle`; the description still says
## the old colour).
##
## It only works if nobody saw you go in: with an officer looking at you, or at the bay,
## the shutter stays up. That is the whole price of it, and the money.
##
## The city's own (world.landmark("paint_shop"): "facade", its front on z = 0 looking to
## -Z, and "bay", the middle of the bay's floor) gets its shutter from here; the one out of
## town (region "world.paint_shops") is built here.

const Yard := preload("res://core/yard.gd")
const Shapes := preload("res://core/shapes.gd")
const Around := preload("res://core/around.gd")
const Plates := preload("res://core/plates.gd")

const WIDE := 5.0
const HIGH := 3.3
## The car stands in the bay when its middle is this near the bay's (m), along and across.
const IN_BAY := Vector2(2.3, 1.5)
const SHUTS := 1.3   # s, and as long to open
const WORKS := 3.6

enum {OPEN, SHUTTING, WORKING, OPENING}

var world: Node
var price := 200
## {"facade", "bay", "curtain", "shape"}
var shops: Array[Dictionary] = []
var doing := OPEN
var _at := {}
var _car: Node3D
var _time := 0.0
var _done := false
## Said once for each time you drive in.
var _told := false


func setup(p_world: Node) -> void:
	world = p_world
	price = int(world.region.get("respray_price", price))
	var in_town: Dictionary = world.landmark("paint_shop")
	if in_town.has("bay"):
		_open_shop(in_town["facade"], in_town["bay"])
	var gen: RefCounted = world.world_gen
	for cfg: Dictionary in world.region.get("world", {}).get("paint_shops", []):
		if gen != null and gen.roads != null and gen.roads.yards.has(cfg["yard"]):
			_build(gen.roads.yards[cfg["yard"]])
	set_physics_process(not shops.is_empty())


func _open_shop(facade: Transform3D, bay: Vector3) -> void:
	var front := Node3D.new()
	front.name = "Shutter"
	add_child(front)
	var middle := facade.affine_inverse() * bay
	front.global_transform = facade * Transform3D(Basis.IDENTITY, Vector3(middle.x, 0.0, 0.0))
	front.global_position.y = bay.y
	var curtain := _slats()
	curtain.position.y = HIGH
	front.add_child(curtain)
	var stop := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(WIDE, HIGH, 0.2)
	shape.shape = box
	shape.position.y = HIGH * 0.5
	shape.disabled = true
	stop.add_child(shape)
	front.add_child(stop)
	shops.append({"front": front, "bay": Vector3(0, 0, middle.z), "curtain": curtain, "shape": shape})
	_hang(shops[-1], 0.0)


## A curtain of rounded slats, 1 m long, hanging from 0: `_hang` lets it down.
static func _slats() -> MeshInstance3D:
	var batch := Yard.MeshBatcher.new()
	for k in 14:
		batch.put(Shapes.rounded_box(Vector3(WIDE, 0.98 / 14.0, 0.07), 0.018), Transform3D(Basis.IDENTITY, Vector3(0, -(k + 0.5) / 14.0, 0)), Color("9ea3a8") if k < 13 else Color("e8b923"), "metal")
	var curtain := batch.build("Curtain")
	curtain.visibility_range_end = 160.0
	return curtain


func _hang(shop: Dictionary, down: float) -> void:
	shop["curtain"].scale.y = maxf(HIGH * down, 0.12)
	shop["shape"].disabled = down < 0.6


## Which bay the car stands in, or {}.
func _bay_of(car: Node3D) -> Dictionary:
	for shop in shops:
		var off: Vector3 = shop["front"].global_transform.affine_inverse() * car.global_position - shop["bay"]
		if absf(off.z) < IN_BAY.x and absf(off.x) < IN_BAY.y and absf(off.y) < 1.5:
			return shop
	return {}


## Does an officer see the bay's doorway, or you?
func _watched(shop: Dictionary) -> bool:
	var wanted: Node = world.wanted
	return wanted.seen or wanted.officer_sees(shop["front"].global_transform * (shop["bay"] + Vector3.BACK * 0.1)) or wanted.officer_sees(wanted.player_position())


func _physics_process(delta: float) -> void:
	match doing:
		OPEN:
			_wait_for_a_car()
		SHUTTING:
			_time += delta
			_hang(_at, _time / SHUTS)
			if not is_instance_valid(_car) or world.player.vehicle != _car:
				_open_up()
			elif _time < SHUTS * 0.7 and _watched(_at):
				_say("paint_watched")
				_open_up()
			elif _time >= SHUTS:
				doing = WORKING
				_time = 0.0
				Audio.play_at("sounds/spray.wav", _car.global_position + Vector3.UP, 2.0)
		WORKING:
			_time += delta
			if _time >= WORKS:
				_finish()
		OPENING:
			_time += delta
			_hang(_at, 1.0 - _time / SHUTS)
			if _time >= SHUTS:
				doing = OPEN


func _wait_for_a_car() -> void:
	var car: Node3D = world.player.vehicle
	var shop := _bay_of(car) if car and car.handling else {}
	if shop.is_empty():
		_done = false
		_told = false
		return
	if _done or absf(car.speed) > 0.4:
		return
	if car.def.get("paints", []).size() < 2:
		_say("paint_not_this")
	elif _watched(shop):
		_say("paint_watched")
	elif GameState.money < price:
		_say("vendor_short")
	else:
		_at = shop
		_car = car
		_time = 0.0
		doing = SHUTTING
		car.speed = 0.0
		car.velocity = Vector3.ZERO
		car.set_physics_process(false)
		Audio.play_at("sounds/shutter.wav", car.global_position + Vector3.UP * 2.0, -2.0)


func _open_up() -> void:
	if is_instance_valid(_car):
		_car.set_physics_process(true)
	doing = OPENING
	_time = SHUTS - clampf(_time, 0.0, SHUTS)
	_done = true
	Audio.play_at("sounds/shutter.wav", _at["front"].global_position + Vector3.UP * 2.0, -2.0)


## Another colour than it had, and it is a car nobody has a record of.
func _finish() -> void:
	_time = SHUTS
	if is_instance_valid(_car) and world.player.vehicle == _car and GameState.try_spend(price):
		var others: Array = _car.def["paints"].filter(func(one: String) -> bool: return one != _car.paint)
		_car = repaint(_car, others[hash([_car.paint, price, GameState.money]) % others.size()])
		_say("paint_done")
	_open_up()


## The same car in another colour, with you at its wheel if you were. (A model is built in
## its colour: this is a new one in the old one's place.)
func repaint(car: Node3D, paint: String) -> Node3D:
	var player: Node3D = world.player
	var yours: bool = player.vehicle == car
	var spot := car.global_transform
	var fuel: float = car.fuel
	# (Beaten out and painted over: what was broken is not, what was fitted still is.)
	var parts := {"fitted": car.fittings.fitted.duplicate(), "yours": car.yours}
	car.driver = null
	car.get_parent().remove_child(car)
	car.queue_free()
	var fresh: Node3D = world.spawn_taken_vehicle(car.vehicle_id, spot.origin, spot.basis.get_euler().y, paint, Plates.instead_of(car.plate))
	fresh.fuel = fuel
	fresh.state_from_dict(parts)
	if yours:
		player.enter_vehicle(fresh)
	world.wanted.forget_vehicle(fresh)
	return fresh


func _say(key: String) -> void:
	if not _told:
		_told = true
		GameState.say(Content.t("painter"), Content.t(key, [GameState.format_money(price)]))
	if key == "paint_done":
		_told = false


# --- The one out of town --------------------------------------------------------------------

func _build(place: Dictionary) -> void:
	var yard := Yard.new()
	yard.name = "PaintShop"
	yard.setup(place, Vector2(0.0, 9.0), world.world_gen)
	add_child(yard)
	var wall := Color("e9dcc0")
	var trim := Color("1f7d7a")
	var z := -yard.half.y + 5.6  # (its middle; the front looks to the road)
	var base := Yard.UP
	for side: float in [-1.0, 1.0]:
		yard.slab(Vector3(0.3, 4.2, 9.0), Vector3(side * (WIDE * 0.5 + 0.15), base + 2.1, z), wall)
	yard.slab(Vector3(WIDE + 0.6, 4.2, 0.3), Vector3(0, base + 2.1, z - 4.65), wall)
	yard.slab(Vector3(WIDE + 0.6, 4.2 - HIGH, 0.3), Vector3(0, base + HIGH + (4.2 - HIGH) * 0.5, z + 4.35), trim)
	yard.solid(Vector3(WIDE + 0.6, 0.3, 9.3), Vector3(0, base + 4.3, z))
	# The office beside it, with a window, and one curved roof over both.
	var office := Vector3(WIDE * 0.5 + 0.3 + 2.6, base, z - 0.4)
	yard.rounded(Vector3(5.2, 3.4, 8.2), 0.2, office + Vector3(0, 1.7, 0), wall.lightened(0.2))
	yard.solid(Vector3(5.2, 3.4, 8.2), office + Vector3(0, 1.7, 0))
	yard.batch.put(Shapes.rounded_box(Vector3(2.4, 1.3, 0.1), 0.05), Transform3D(Basis.IDENTITY, office + Vector3(-0.7, 1.7, 4.1)), Color("4f6f86"), "window", Yard.MeshBatcher.MAIN, Color(1.0, 0.82, 0.5))
	yard.block(Vector3(1.0, 2.1, 0.1), office + Vector3(1.5, 1.05, 4.1), trim)
	var roof: Array[PackedVector3Array] = []
	for end: float in [z - 5.2, z + 5.5]:
		var ring := PackedVector3Array()
		for k in 13:
			var u := k / 12.0
			ring.append(Vector3(lerpf(8.6, -3.4, u), base + lerpf(3.55, 4.35, smoothstep(0.35, 0.65, u)) + 0.16, end))
		for k in range(12, -1, -1):
			var u := k / 12.0
			ring.append(Vector3(lerpf(8.6, -3.4, u), base + lerpf(3.55, 4.35, smoothstep(0.35, 0.65, u)), end))
		roof.append(ring)
	yard.batch.put(Shapes.loft(roof), Transform3D(), Color("d0673c"), "metal")
	# Drums of paint by the wall, and a splash of each on the front.
	var tints := ["c8382f", "e8b923", "2f6db5", "2e8b57", "e07fa8"]
	for k in tints.size():
		var tint := Color(String(tints[k]))
		var drum := Vector3(-WIDE * 0.5 - 1.1 - (k % 2) * 0.75, base, z + 2.6 - k * 0.8)
		yard.pole(drum, drum + Vector3(0, 0.9, 0), 0.6, tint)
		yard.batch.put(_splash(k), Transform3D(Basis.IDENTITY, Vector3(-1.9 + k * 0.95, base + 3.78, z + 4.52)), tint, "paint")
		# (What went past the cars it was meant for, on the bay's walls; and the tins it came in.)
		for side: float in [-1.0, 1.0]:
			var past := Transform3D(Basis(Vector3.UP, -side * PI * 0.5) * Basis.from_scale(Vector3(2.6, 1.7, 1.0)), Vector3(side * (WIDE * 0.5 - 0.02), base + 1.1 + (k % 3) * 0.5, z - 3.0 + k * 1.45))
			yard.batch.put(_splash(k + 3), past, wall.lerp(tint, 0.45), "paint")
		yard.pole(Vector3(-1.6 + k * 0.8, base + 1.0, z - 4.2), Vector3(-1.6 + k * 0.8, base + 1.32, z - 4.2), 0.3, tint)
	yard.block(Vector3(WIDE - 0.4, 0.06, 0.1), Vector3(0, base + 4.05, z + 4.0), Color("fff3d8"), "paint")
	yard.rounded(Vector3(WIDE - 1.2, 0.12, 0.6), 0.04, Vector3(0, base + 0.94, z - 4.2), Color("8a6a48"), "wood")
	yard.rounded(Vector3(WIDE - 1.6, 0.86, 0.5), 0.05, Vector3(0, base + 0.43, z - 4.2), trim)
	yard.words("RESPRAY & PLATES", office + Vector3(0, 2.85, 4.16), 0.44, Color("1f5f5b"))
	yard.floodlight(Vector3(-yard.half.x + 1.5, 0, yard.half.y - 1.5), 6.0, Vector3(1, 0, -1))
	yard.finish()
	# The bay's own light.
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, base + 3.3, z)
	lamp.omni_range = 7.0
	lamp.light_energy = 1.6
	lamp.light_color = Color("fff1d6")
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 50.0
	yard.add_child(lamp)
	var facade := yard.global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, z + 4.35))
	var bay := yard.to_global(Vector3(0, base, z))
	_open_shop(facade, bay)
	world.landmarks.append({"name": "RESPRAY", "role": "paint_shop", "pos": yard.to_global(Vector3(0, base, z + 8.0)), "yaw": yard.rotation.y,
			"facade": facade, "width": WIDE, "bay": bay})


## A blot, flat, as thick as paint: rounder and longer by turns.
static func _splash(which: int) -> Array:
	var rings: Array[PackedVector3Array] = []
	for z: float in [0.0, 0.02]:
		var ring := PackedVector3Array()
		for k in 40:
			var a := TAU * k / 40.0
			var far := 0.27 + 0.045 * sin(a * 3.0 + which * 1.7) + 0.035 * sin(a * 4.0 + which * 2.3) + 0.025 * sin(a * 9.0 + which * 3.1)
			ring.append(Vector3(cos(a) * far, sin(a) * far, z))
		rings.append(ring)
	return Shapes.loft(rings)
