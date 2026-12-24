extends Node3D
## Gas stations on the RoadNetwork's roadside pads (one just outside each town and one
## on the highway out of the city; the ground there is levelled with the road). Each has a forecourt with two pumps
## under a canopy, a kiosk and a price sign. Stop beside a pump and the tank fills by
## itself, paid litre by litre; the attendant tells you the total.

const MeshBatcher := preload("res://core/mesh_batcher.gd")

const PAD := Vector2(16.0, 12.0)   # forecourt, along the road and across it (fits the pad)
const PUMP_REACH := 3.5
## From the middle of a boat to where it takes fuel: it is longer than a car.
const DOCK_REACH := 9.0
const LITRES_PER_SECOND := 10.0

var price := 1.5   # per litre (region "fuel_price")
## World positions of the pumps.
var pumps: Array[Vector3] = []
## And of those for boats.
var docks: Array[Vector3] = []
var refuelling := false
## Damage repair at the pumps, per point of health (region "repair_price").
var repair_price := 1.0
var _told_short := false

var _owed := 0.0
var _paid := 0
var _tick := 0.0


func setup(net: RefCounted, gen: RefCounted, region: Dictionary) -> void:
	name = "GasStations"
	add_to_group("gas_stations")
	price = float(region.get("fuel_price", price))
	repair_price = float(region.get("repair_price", repair_price))
	var body := StaticBody3D.new()
	add_child(body)
	var batch := MeshBatcher.new()
	var labels := Node3D.new()
	add_child(labels)
	var sites: Array = net.pads
	for site in sites:
		_build(site, body, batch, labels)
	add_child(batch.build("Stations"))


func _build(site: Dictionary, body: StaticBody3D, batch: MeshBatcher, labels: Node3D) -> void:
	var forward: Vector3 = site["forward"]
	var side: Vector3 = site["side"]
	var basis := Basis(side, Vector3.UP, -forward)  # local x across (away from the road), -z along
	var xf := Transform3D(basis, site["center"])
	var concrete := Materials.get_material(Color("a7a49c"), "concrete")
	var white := Materials.get_material(Color("eeeeea"), "paint")
	var red := Materials.get_material(Color("c8352b"), "paint")
	var dark := Materials.get_material(Color("2f3236"), "metal")
	var put := func(type: String, size: Vector3, local: Vector3, material: Material, collide: bool) -> void:
		var t := xf * Transform3D(Basis(), local)
		batch.add(type, t * Transform3D(Basis.from_scale(size), Vector3.ZERO), material)
		if collide:
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = size
			shape.shape = box
			shape.transform = t
			body.add_child(shape)
	# Forecourt slab: its top is 5 cm above the road.
	put.call("box", Vector3(PAD.y, 1.0, PAD.x), Vector3(0, -0.45, 0), concrete, true)
	for z in [-3.5, 3.5]:
		put.call("box", Vector3(1.2, 0.15, 3.0), Vector3(0, 0.12, z), white, true)
		put.call("box", Vector3(0.6, 1.6, 0.5), Vector3(0, 0.95, z), red, true)
		put.call("box", Vector3(0.62, 0.35, 0.52), Vector3(0, 1.55, z), dark, false)
		pumps.append(xf * Vector3(0, 0, z))
	# Canopy on four posts.
	put.call("box", Vector3(8.0, 0.4, 11.0), Vector3(0, 4.6, 0), white, false)
	put.call("box", Vector3(8.05, 0.25, 11.05), Vector3(0, 4.3, 0), red, false)
	for cx in [-3.2, 3.2]:
		for cz in [-4.8, 4.8]:
			put.call("box", Vector3(0.3, 4.4, 0.3), Vector3(cx, 2.2, cz), white, true)
	# Kiosk at the back, sign by the road.
	put.call("box", Vector3(3.0, 3.0, 5.0), Vector3(PAD.y * 0.5 - 1.6, 1.5, 0), white, true)
	put.call("box", Vector3(3.05, 0.5, 5.05), Vector3(PAD.y * 0.5 - 1.6, 2.8, 0), red, false)
	put.call("box", Vector3(0.25, 5.0, 0.25), Vector3(-PAD.y * 0.5 + 0.5, 2.5, PAD.x * 0.5 - 0.5), dark, true)
	put.call("box", Vector3(0.2, 1.6, 2.4), Vector3(-PAD.y * 0.5 + 0.5, 5.4, PAD.x * 0.5 - 0.5), red, false)
	for face in [-1.0, 1.0]:
		var label := Label3D.new()
		label.text = "GAS\n$%.2f/L" % price
		label.font_size = 64
		label.pixel_size = 0.008
		label.modulate = Color.WHITE
		label.outline_size = 0
		label.visibility_range_end = 250.0
		labels.add_child(label)
		label.global_transform = xf * Transform3D(Basis(Vector3.UP, PI * 0.5 * face), Vector3(-PAD.y * 0.5 + 0.5 + face * 0.11, 5.4, PAD.x * 0.5 - 0.5))
	_mark(site["center"])


## A pump at the water, where a harbour has one (core/harbour.gd).
func add_dock(at: Vector3) -> void:
	docks.append(at)
	_mark(at)


func _mark(at: Vector3) -> void:
	var marker := Marker3D.new()
	marker.add_to_group("gas_station")
	add_child(marker)
	marker.global_position = at


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.2
	var player := get_tree().get_first_node_in_group("player")
	var v: Node3D = player.vehicle if player else null
	var near := false
	# Any land vehicle: one without a tank (fuel_capacity 0) has nothing to fill, but its
	# dents still get fixed.
	if v and absf(v.speed) < 0.5:
		for p in docks if v.water else pumps:
			if Vector2(p.x - v.global_position.x, p.z - v.global_position.z).length() < (DOCK_REACH if v.water else PUMP_REACH):
				near = true
				break
	if near and v.fuel < v.fuel_capacity - 0.05:
		if not refuelling:
			refuelling = true
			_owed = 0.0
			_paid = 0
		var litres := minf(LITRES_PER_SECOND * 0.2, v.fuel_capacity - v.fuel)
		_owed += litres * price
		var due := int(floor(_owed)) - _paid
		if due > 0:
			if not GameState.try_spend(due):
				_finish(Content.t("vendor_short"))
				return
			_paid += due
		v.fuel += litres
	elif refuelling:
		var rest := int(ceil(_owed)) - _paid
		if rest > 0 and GameState.try_spend(rest):
			_paid += rest
		_finish(Content.t("fuel_done", [GameState.format_money(_paid)]))
	elif near and v.health < 99.5 and not v.wrecked:
		# The tank's full: the attendant fixes the dents too, paid in one go.
		var cost := int(ceil((100.0 - v.health) * repair_price))
		if GameState.try_spend(cost):
			v.repair()
			GameState.say(Content.t("fuel_attendant"), Content.t("repaired", [GameState.format_money(cost)]))
		elif not _told_short:
			_told_short = true
			GameState.say(Content.t("fuel_attendant"), Content.t("vendor_short"))
	if not near:
		_told_short = false


func _finish(line: String) -> void:
	refuelling = false
	GameState.say(Content.t("fuel_attendant"), line)
