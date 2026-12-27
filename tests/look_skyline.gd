extends RefCounted
## The city's outline and what grows in it (tests/look.gd): from a street, over a crossing, from a
## hill, from a helicopter at 60 m and at 200 m, its trees with their shade, and the same roofs
## twice, as they are near by and as what stands in for them from afar.

var _look: Node
var _main: Node
var _city: Node3D


func run(look: Node) -> void:
	_look = look
	_main = look._main
	_city = _main.get_node_or_null("City")
	if _city == null or not _city.has_method("settle") or _main.world_gen == null:
		return
	_main.day_night.set_time(15.0)
	await look._shot("skyline_street_beach", _node(2, -1, 1.8), _node(2, 2, 5.0), 72)
	await look._shot("skyline_street_strip", _node(-1, 4, 1.8), _node(-3, 4, 5.0), 72)
	await look._shot("skyline_street_homes", _node(-7, 4, 1.8), _node(-9, 4, 3.0), 72)
	await look._shot("skyline_street_kiln", _node(-6, -8, 1.8), _node(-8, -8, 5.0), 72)
	await look._shot("skyline_crossing", _node(-3, -1, 2.4) + Vector3(5, 0, 5), _node(-4, -2, 14.0), 80)
	await _under_a_tree()
	await look._shot("skyline_60_strip", _node(0, 3, 60.0), _node(-4, 6, 4.0), 65)
	await look._shot("skyline_60_downtown", _node(1, -1, 60.0), _node(-3, -3, 30.0), 65)
	await look._shot("skyline_60_beach", _node(4, -2, 60.0), _node(1, 2, 6.0), 65)
	await look._shot("skyline_60_homes", _node(-7, 6, 60.0), _node(-10, 4, 0.0), 65)
	await look._shot("skyline_park", _node(-5, 5, 24.0), _node(-4, 4, 0.0), 65)
	await look._shot("skyline_200", Vector3(420, 200, 460), Vector3(-160, 0, -20), 60)
	await look._shot("skyline_200_homes", _node(-4, 9, 200.0), _node(-9, 1, 0.0), 60)
	await look._shot("skyline_hill", _hill(), Vector3(-60, 40, 0), 50)
	_main.day_night.set_time(18.3)
	await look._shot("skyline_hill_dusk", _hill(), Vector3(-60, 40, 0), 50)
	_main.day_night.set_time(15.0)
	await _near_and_far()
	await _in_the_country()


func _node(x: int, z: int, up: float) -> Vector3:
	var at: Vector2 = _city.plan.node(Vector2i(x, z))
	return Vector3(at.x, up, at.y)


## The highest ground at a good distance from the middle, but no mountain: what one sees from there.
func _hill() -> Vector3:
	var best := Vector3(-700, 60, 0)
	var most := -INF
	for k in 48:
		for out: float in [820.0, 900.0, 980.0]:
			var x := cos(k * TAU / 48.0) * out - 160.0
			var z := sin(k * TAU / 48.0) * out
			var high: float = _main.world_gen.height(x, z)
			if high > most and high < 120.0 and not _main.world_gen.in_city(x, z):
				most = high
				best = Vector3(x, high + 14.0, z)
	return best


## A tree of the pavement as one walks by, and the shade under it.
func _under_a_tree() -> void:
	var start := _node(-5, 5, 0.0)
	var best := Vector3.INF
	var lean := Vector3.ZERO
	for block: Vector2i in _city.plan.blocks_near(Vector2(start.x, start.z), 160.0):
		var b: Dictionary = _city.lots.blocks[block]
		if b["district"] != "banyan_gardens" or b["shore"] != "":
			continue
		for tree: Array in b["trees"]:
			if tree[1] != Vector3.ZERO and tree[0].distance_to(start) < best.distance_to(start):
				best = tree[0]
				lean = tree[1]
	if best == Vector3.INF:
		_look._not_drawn("skyline_tree")
		return
	var along := lean.cross(Vector3.UP)
	await _look._shot("skyline_tree", best + lean * 4.5 + along * 6.5 + Vector3.UP * 1.7, best + Vector3.UP * 3.0, 62)
	await _look._shot("skyline_tree_up", best + lean * 2.2 + along * 1.6 + Vector3.UP * 1.5, best + Vector3.UP * 4.4, 72)


## The same blocks from the same place: all there in full, and none of them.
func _near_and_far() -> void:
	var reach: float = _city.reach
	var solid: float = _city.solid
	var shadows: bool = _city.shadows
	var detail: float = _city.fine / 75.0
	for one: Array in [["strip", _node(-1, 6, 48.0), _node(-3, 3, 6.0)], ["downtown", _node(-2, 0, 75.0), _node(-4, -3, 40.0)]]:
		for near in [true, false]:
			_city.fit(260.0 if near else 0.5, solid, detail, shadows)
			await _look._shot("skyline_%s_%s" % [one[0], "near" if near else "far"], one[1], one[2], 60)
	_city.fit(reach, solid, detail, shadows)


func _in_the_country() -> void:
	var town: Dictionary = _main.world_gen.roads.settlements.filter(func(s: Dictionary) -> bool: return String(s["kind"]) == "town")[0]
	var middle := Vector3(town["center"].x, town["height"], town["center"].y)
	await _look._go(middle)
	await _look._shot("skyline_town", middle + Vector3(2, 2.2, 0), middle + Vector3(30, 5, 22), 70)
	await _look._shot("skyline_town_above", middle + Vector3(-70, 48, -60), middle, 60)
