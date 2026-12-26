extends RefCounted
## The city by night and in the wet (tests/look.gd): one street dry, wet, in the rain, at dusk,
## after it and in the small hours, with cars standing in it whose lamps are on; a corner with
## its neon, the towers, the waterfront, a road out of town, and all of it from afar.
## With --time it says as well how long drawing a few of them takes here (TIMED, ms a picture).

const TIMES := 5

var _look: Node
var _main: Node
var _cars: Array[Node3D] = []


func run(look: Node) -> void:
	_look = look
	_main = look._main
	if _main.city == null or not _main.city.has_method("settle"):
		return
	await _down_a_street()
	await _elsewhere()
	await _out_of_town()
	look._sky_now("clear", 0.0)
	_main.day_night.set_time(16.0)


## [picture, hour, weather, how wet the ground is].
func _down_a_street() -> void:
	var street := _busiest()
	var a: Vector2 = street[0]
	var dir: Vector2 = street[1]
	var at := func(along: float, across: float, up: float) -> Vector3:
		var p := a + dir * along + Vector2(-dir.y, dir.x) * across
		return Vector3(p.x, up, p.y)
	await _look._go(at.call(14.0, 9.0, 0.2))
	_stand_cars(at, atan2(-dir.x, -dir.y))
	for one: Array in [
			["street_dry", 22.0, "clear", 0.0], ["street_wet", 22.0, "clear", 0.9], ["street_rain", 21.0, "rain", 1.0],
			["street_dusk", 18.6, "clear", 0.0], ["street_day_rain", 15.0, "rain", 1.0], ["street_after", 17.3, "clear", 0.5],
			["street_late", 3.0, "clear", 0.0]]:
		_main.day_night.set_time(one[1])
		_look._sky_now(one[2], one[3])
		await _shot(one[0], at.call(1.0, 1.2, 1.7), at.call(30.0, 0.4, 1.6), 65, one[0] in ["street_dry", "street_wet", "street_rain"])
	_main.day_night.set_time(21.5)
	_look._sky_now("clear", 0.8)
	await _shot("pavement", at.call(16.0, 7.3, 1.6), at.call(40.0, 6.4, 1.8), 65)
	for car in _cars:
		car.queue_free()
	_cars.clear()


## Of the streets that are long enough the one with the most shops along it, those with neon
## counted twice: [where it leaves its first corner, its way].
func _busiest() -> Array:
	var plan: RefCounted = _main.city.plan
	var most := -1
	var out := []
	var where := []
	for one: Array in plan.streets():
		var from: Vector2i = one[0]
		var to: Vector2i = from + (Vector2i(0, 1) if one[1] else Vector2i(1, 0))
		var a: Vector2 = plan.node(from)
		var b: Vector2 = plan.node(to)
		if a.distance_to(b) < 60.0 or plan.width(from, one[1]) > 16.0:
			continue
		var shops := 0
		for block: Dictionary in _main.city.lots.by_number:
			if plan.middle(block["at"]).distance_to((a + b) * 0.5) > 120.0:
				continue
			for lot: Dictionary in block["lots"]:
				var at: Vector3 = lot["at"].origin
				var here := Vector2(at.x, at.z)
				if lot["kind"] in ["shop", "hotel", "club"] and here.distance_to(Geometry2D.get_closest_point_to_segment(here, a, b)) < 14.0:
					var style: Dictionary = _main.city.lots.style_of(block["district"])
					shops += 1 if style.get("neon_colors", []).is_empty() else 2
		if shops > most:
			most = shops
			where = one
			out = [a + (b - a).normalized() * plan.mouth(from, to), (b - a).normalized()]
	print("BUSIEST %s with %d" % [where, most])
	return out


func _shot(called: String, from: Vector3, to: Vector3, fov: float, timed := false) -> void:
	await _look._shot("rain_" + called, from, to, fov)
	if timed and _look._only in ["", "rain", "rain_street"] and OS.get_cmdline_user_args().has("--time"):
		await _time(called)


## Ahead of you one that brakes and one that drives on, and two that come toward you.
func _stand_cars(at: Callable, yaw: float) -> void:
	for one: Array in [["base.sedan", "silver", 15.0, 2.6, 0.0, true], ["base.hatchback", "red", 33.0, 2.6, 0.0, false],
			["base.suv", "white", 22.0, -2.6, PI, false], ["base.pickup", "navy", 44.0, -2.6, PI, false]]:
		var car: Node3D = _main.spawn_vehicle(one[0], at.call(one[2], one[3], 0.05), yaw + one[4], "taken:rain%d" % _cars.size(), one[1])
		car.set_physics_process(false)
		car.lights.braking = one[5]
		car.lights.set_process(true)
		if "lit" in car.lights:
			car.lights.lit = true
		_cars.append(car)


func _elsewhere() -> void:
	var plan: RefCounted = _main.city.plan
	var node := func(x: int, z: int, up: float) -> Vector3: return Vector3(plan.node(Vector2i(x, z)).x, up, plan.node(Vector2i(x, z)).y)
	var shore := func(z: int, up: float) -> Vector3: return Vector3(plan.middle(Vector2i(3, z)).x, up, plan.middle(Vector2i(3, z)).y)
	for one: Array in [
			["neon_wet", 21.5, "clear", 0.85, Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70],
			["neon_rain", 21.5, "rain", 1.0, Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70],
			["neon_storm", 21.0, "storm", 1.0, Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70],
			["downtown", 21.0, "clear", 0.8, node.call(-1, -2, 2.2), node.call(-3, -4, 45.0), 80],
			["waterfront", 20.0, "clear", 0.7, shore.call(9, 3.0), shore.call(12, 6.0), 70],
			["skyline_night", 21.0, "clear", 0.0, Vector3(-220, 60, 90), Vector3(80, 20, 80), 50],
			["skyline_cloud", 21.0, "overcast", 0.0, Vector3(-220, 60, 90), Vector3(80, 20, 80), 50],
			["skyline_dawn", 6.1, "clear", 0.0, Vector3(-220, 60, 90), Vector3(80, 20, 80), 50],
			["skyline_dusk", 18.6, "clear", 0.0, Vector3(420, 40, -420), Vector3(-160, 20, 60), 60]]:
		_main.day_night.set_time(one[1])
		_look._sky_now(one[2], one[3])
		_look._camera.global_position = one[4]
		await _look._go(Vector3(one[4].x, 0.0, one[4].z) if one[4].y < 20.0 else node.call(0, 0, 0.0))
		await _look._wait(36)
		await _shot(one[0], one[4], one[5], one[6])


## At the wheel on a road between two towns, with your lamps on.
func _out_of_town() -> void:
	var gen: RefCounted = _main.world_gen
	if gen == null or gen.roads == null:
		return
	var points: PackedVector3Array = gen.roads.edges[0]["points"]
	var k := points.size() / 4
	var way := points[k + 1] - points[k]
	await _look._go(points[k])
	var right := way.normalized().cross(Vector3.UP)
	var car: Node3D = _main.spawn_vehicle("base.sedan", points[k] + right * 1.8 + Vector3.UP * 0.1, atan2(-way.x, -way.z), "taken:rain_out", "silver")
	car.set_physics_process(false)
	car.global_basis = Basis.looking_at(way.normalized())
	car.lights.beam = true
	if "lit" in car.lights:
		car.lights.lit = true
	for one: Array in [["country_night", "clear", 0.0], ["country_rain", "rain", 1.0]]:
		_main.day_night.set_time(21.5)
		_look._sky_now(one[1], one[2])
		car.lights._update_beam()
		var from := car.global_position - way.normalized() * 6.5 + Vector3.UP * 2.3
		await _shot(one[0], from, from + way.normalized() * 20.0 - Vector3.UP * 2.0, 65)
		from = car.global_position + way.normalized() * 9.0 - right * 1.2 + Vector3.UP * 1.6
		await _shot(one[0] + "_ahead", from, car.global_position + Vector3.UP * 0.6, 50)
	car.lights.braking = true
	_look._sky_now("clear", 0.0)
	var behind := car.global_position - way.normalized() * 6.5 + Vector3.UP * 2.3
	await _shot("country_brakes", behind, behind + way.normalized() * 20.0 - Vector3.UP * 2.0, 65)
	print("TOWN %.0f m off" % gen.city_gap(points[k].x, points[k].z))
	car.queue_free()


## How long this machine takes for this picture, over and over: the middle one of so many. It has
## no graphics card, so this is nearly all of it what the pixels cost.
func _time(called: String) -> void:
	RenderingServer.render_loop_enabled = true
	var took: Array[float] = []
	for k in TIMES:
		var from := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		_look.get_viewport().get_texture().get_image()
		took.append((Time.get_ticks_usec() - from) / 1000.0)
	RenderingServer.render_loop_enabled = false
	took.sort()
	print("TIMED rain_%s %.0f ms a picture (%.0f to %.0f)" % [called, took[TIMES / 2], took[0], took[-1]])
