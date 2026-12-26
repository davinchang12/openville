extends RefCounted
## The streets and roads as they are used (tests/look.gd): what is on number plates, who has
## parked in the narrow streets of each district, by day and by night, the asphalt under your
## feet, and what stands by the roads out of town.

const StreetMesh := preload("res://core/street_mesh.gd")
const CityPlan := preload("res://core/city_plan.gd")

## [district, hour]: a narrow street with bays along it, as you walk down it.
const STREETS := [["banyan_gardens", 21.5], ["glasswater", 11.0], ["lantern_row", 19.5], ["heron_beach", 14.0], ["kiln_yard", 10.0]]
const ROW := [["base.sedan", "silver"], ["base.hatchback", "red"], ["base.pickup", "navy"]]

var _look: Node
var _main: Node


func run(look: Node) -> void:
	_look = look
	_main = look._main
	await _plates()
	if _main.city == null or not _main.city.has_method("settle"):
		return
	for one: Array in STREETS:
		await _street(one[0], one[1])
	await _asphalt()
	_main.day_night.set_time(16.0)


## Three cars side by side from behind, near enough to read them; and as they are in the
## other city.
func _plates() -> void:
	var here: Vector3 = _look.STUDIO + Vector3(0, 0, 460)
	var slab := MeshInstance3D.new()
	slab.mesh = BoxMesh.new()
	slab.mesh.size = Vector3(80, 0.2, 80)
	slab.material_override = Content.material("asphalt", "asphalt")
	_main.add_child(slab)
	slab.global_position = here - Vector3(0, 0.1, 0)
	var region := GameState.region_id
	for city: String in ["bayport", "jakarta"]:
		if GameState.region_id != city and not ResourceLoader.exists("res://core/plates.gd"):
			continue
		GameState.region_id = city
		if ResourceLoader.exists("res://core/plates.gd"):
			load("res://core/plates.gd").dress(Content.material("white", "carpaint"))
		var there: Array[Node3D] = []
		for k in ROW.size():
			var model := Content.build_model(Content.vehicles[ROW[k][0]]["model"], ROW[k][1])
			_main.add_child(model)
			model.global_position = here + Vector3((k - 1) * 2.3, 0, 0)
			if ResourceLoader.exists("res://core/plates.gd"):
				model.plate = load("res://core/plates.gd").of("look:%d" % k)
			there.append(model)
		await _look._shot("kerbs_plates_" + city, here + Vector3(0.7, 1.15, 5.6), here + Vector3(0, 0.62, 2.0), 50)
		await _look._shot("kerbs_plate_near_" + city, here + Vector3(0.25, 0.85, 3.5), here + Vector3(0, 0.62, 2.0), 45)
		for model in there:
			model.free()
	GameState.region_id = region
	if ResourceLoader.exists("res://core/plates.gd"):
		load("res://core/plates.gd").dress(Content.material("white", "carpaint"))
	slab.free()


func _street(district: String, hour: float) -> void:
	var found := _with_bays(district)
	if found.is_empty():
		_look._not_drawn("kerbs_" + district)
		return
	var a: Vector2 = found[0]
	var dir: Vector2 = found[1]
	var at := func(along: float, across: float, up: float) -> Vector3:
		var p := a + dir * along + Vector2(-dir.y, dir.x) * across
		return Vector3(p.x, up, p.y)
	_main.day_night.set_time(hour)
	await _look._go(at.call(14.0, 7.4, 0.2))
	await _look._wait(36)
	await _look._shot("kerbs_" + district, at.call(1.0, 1.0, 1.75), at.call(26.0, 0.0, 0.9), 70)
	if district == "banyan_gardens":
		_main.day_night.set_time(12.0)
		await _look._wait(36)
		await _look._shot("kerbs_from_above", at.call(-3.0, 0.0, 15.0), at.call(20.0, 0.0, 0.0), 65)


## Of the narrow streets of a district with bays along both sides the one nearest its middle:
## [where it leaves its first corner, its way].
func _with_bays(district: String) -> Array:
	var cfg: Dictionary = _main.city_cfg
	var plan: CityPlan = _main.city.plan
	var middle: Vector2 = _main.city.lots.district_middles().get(district, Vector2.INF)
	var dice := RandomNumberGenerator.new()
	var least := INF
	var out := []
	for one: Array in plan.streets():
		var from: Vector2i = one[0]
		var to := from + (Vector2i(0, 1) if one[1] else Vector2i(1, 0))
		var a := plan.node(from)
		var b := plan.node(to)
		if plan.width(from, one[1]) > 13.0 or a.distance_to(b) < 50.0:
			continue
		dice.seed = hash([from, one[1], "street"])
		dice.randi()
		if StreetMesh.kerbs_of(cfg.get("streets", {}), 12.0, dice) != StreetMesh.BAYS * 17:
			continue
		var far := middle.distance_to((a + b) * 0.5)
		if far < least and plan.district_at(Vector3((a.x + b.x) * 0.5, 0, (a.y + b.y) * 0.5)) == district:
			least = far
			var dir := (b - a).normalized()
			out = [a + dir * plan.mouth(from, to), dir]
	return out


## What the years have done to it: along a street from low over it, and straight down.
func _asphalt() -> void:
	var found := _with_bays("lantern_row")
	if found.is_empty():
		_look._not_drawn("kerbs_asphalt")
		return
	_main.day_night.set_time(13.0)
	var a := Vector3(found[0].x, 0, found[0].y)
	var dir := Vector3(found[1].x, 0, found[1].y)
	await _look._go(a + dir * 20.0 + Vector3.UP * 0.2)
	await _look._shot("kerbs_asphalt", a + dir * 14.0 + Vector3.UP * 2.2, a + dir * 24.0, 65)
	await _look._shot("kerbs_asphalt_down", a + dir * 20.0 + Vector3.UP * 7.0, a + dir * 21.0, 70)
