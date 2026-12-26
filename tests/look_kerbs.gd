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
	await _out_of_town()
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


## The roads out of Redcliff and Ashby, as whoever stands on them sees them; and the nearest to
## a town there is of each thing people put beside a road.
func _out_of_town() -> void:
	var gen: RefCounted = _main.world_gen
	var side: Node3D = _main.get("roadside")
	if gen == null or gen.roads == null or side == null:
		return
	_main.day_night.set_time(15.5)
	for town: Dictionary in gen.roads.settlements:
		if not town["name"] in ["Redcliff", "Ashby"]:
			continue
		var number := 0
		for edge: Dictionary in gen.roads.edges:
			var points: PackedVector3Array = edge["points"].duplicate()
			if Vector2(points[-1].x, points[-1].z).distance_to(town["center"]) < Vector2(points[0].x, points[0].z).distance_to(town["center"]):
				points.reverse()
			if Vector2(points[0].x, points[0].z).distance_to(town["center"]) > 40.0 or number == 2:
				continue
			number += 1
			var k := mini(int((float(town["radius"]) + 60.0) / 8.0), points.size() - 8)
			await _look._go(points[k])
			await _look._shot("kerbs_road_%s_%d" % [String(town["name"]).to_lower(), number], points[k] + Vector3(0, 2.0, 0), points[k + 5] + Vector3(0, 0.8, 0), 70)
	if not ResourceLoader.exists("res://core/roadside_things.gd"):
		return
	var missing := ["lay_by", "stall", "bales", "trail", "gate", "culvert", "stone"]
	for piece: Dictionary in side._pieces:
		if missing.is_empty():
			return
		side.settle(piece["middle"])
		# (Going there takes down what is far off: first what there is, then the pictures.)
		var there: Array[Dictionary] = []
		for root: Node3D in side._up.values():
			there.append_array(root.get_meta("beside", []))
		for one in there:
			if not missing.has(one["what"]):
				continue
			missing.erase(one["what"])
			var at: Transform3D = one["at"]
			await _look._go(at.origin)
			if one["what"] == "bales":
				await _look._shot("kerbs_bales", at * Vector3(-9, 2.4, -4), at * Vector3(1, 0.3, 14), 65)
			elif one["what"] == "culvert":
				# (From down there, looking back up at the road.)
				var out: float = one.get("out", 3.0)
				var eye := at * Vector3(-3.0, 0, out + 7.5)
				var mouth := at * Vector3(0, 0, out)
				eye.y = maxf(gen.height(eye.x, eye.z), gen.height(mouth.x, mouth.z) - 1.0) + 1.8
				mouth.y = gen.height(mouth.x, mouth.z) + 0.2
				await _look._shot("kerbs_culvert", eye, mouth, 60)
			elif one["what"] == "stone":
				await _look._shot("kerbs_stone", at * Vector3(-1.3, 0.9, -1.6), at * Vector3(0, 0.3, 1.1), 60)
			elif one["what"] == "trail":
				await _look._shot("kerbs_trail", at * Vector3(-1.6, 1.8, -3.4), at * Vector3(0, 0.9, 1.7), 60)
			else:
				await _look._shot("kerbs_" + one["what"], at * Vector3(-7.5, 2.3, -4.5), at * Vector3(0.6, 0.5, 4.0), 65)
	for what: String in missing:
		_look._not_drawn("kerbs_" + what)
