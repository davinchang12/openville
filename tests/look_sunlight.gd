extends RefCounted
## The sun by day (tests/look.gd): one street through the day, somebody half in the shade, an awning,
## a park, the beach, the country, the city from above in the morning and before evening, and under cloud.
## Where the shade comes from maps (core/sun_shade.gd) they are held against what they should say.
## With --time it says as well how long drawing a few of them takes here, and the maps by themselves.

const SunShade := preload("res://core/sun_shade.gd")
const TIMES := 9

var _look: Node
var _main: Node


func run(look: Node) -> void:
	_look = look
	_main = look._main
	if _main.city == null or not _main.city.has_method("settle"):
		return
	look._sky_now("clear", 0.0)
	_other_ways()
	await _down_a_street()
	await _elsewhere()
	await _out_of_town()
	look._sky_now("clear", 0.0)
	_main.day_night.set_time(16.0)


## What the shade costs is held against: --cast, the engine's own shadow map as small as it goes and only
## for what is near; --none, no map at all but the shaders as they are.
func _other_ways() -> void:
	var asked := OS.get_cmdline_user_args()
	if asked.has("--cast"):
		var sun: DirectionalLight3D = _main.day_night.sun
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 60.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		RenderingServer.directional_shadow_atlas_set_size(1024, true)
	var by_day := _main.find_child("SunShade", true, false)
	if asked.has("--none") and by_day:
		by_day.free()
		SunShade.begin(false)
		RenderingServer.global_shader_parameter_set("shade_now", Vector4.ZERO)


func _shot(called: String, from: Vector3, to: Vector3, fov: float, timed := false) -> void:
	await _look._shot("sun_" + called, from, to, fov)
	if timed and (_look._only == "" or ("sun_" + called).begins_with(_look._only)) and OS.get_cmdline_user_args().has("--time"):
		await _time(called)


func _down_a_street() -> void:
	var rain: RefCounted = load("res://tests/look_rain.gd").new()
	rain._look = _look
	rain._main = _main
	var street: Array = rain._busiest()
	var a: Vector2 = street[0]
	var dir: Vector2 = street[1]
	var at := func(along: float, across: float, up: float) -> Vector3:
		var p := a + dir * along + Vector2(-dir.y, dir.x) * across
		return Vector3(p.x, up, p.y)
	await _look._go(at.call(14.0, 9.0, 0.2))
	for hour: float in [8.0, 10.0, 12.0, 14.0, 16.0, 17.0, 18.0, 22.0]:
		_main.day_night.set_time(hour)
		await _shot("street_%02d" % int(hour), at.call(1.0, 1.2, 1.7), at.call(30.0, 0.4, 3.6), 65, hour in [12.0, 17.0, 22.0])
		if SunShade.wanted and hour < 20.0:
			_hold_against("%02d" % int(hour))
	_main.day_night.set_time(12.0)
	_look._sky_now("overcast", 0.0)
	await _shot("street_overcast", at.call(1.0, 1.2, 1.7), at.call(30.0, 0.4, 3.6), 65)
	_look._sky_now("clear", 0.0)
	_main.day_night.set_time(10.5)
	await _shot("awning", at.call(20.0, 5.6, 1.6), at.call(30.0, 8.6, 1.5), 65)
	if SunShade.wanted:
		await _half_in_it(at)


## You, where the shade of a house ends about your middle.
func _half_in_it(at: Callable) -> void:
	for hour: float in [15.0, 10.0, 16.0, 9.0]:
		_main.day_night.set_time(hour)
		var to_sun: Vector3 = _main.day_night.sun.global_basis.z
		for along in range(4, 50, 2):
			for step in range(-32, 33):
				var here: Vector3 = at.call(float(along), step * 0.25, 0.15)
				var high := SunShade.reaches(Vector2(here.x, here.z), to_sun)
				if high < 0.8 or high > 1.15 or _main.city.lots.inside_building(here):
					continue
				await _look._go(here)
				_main.player.global_position = here
				_main.player.visible = true
				_look._stand(here + Vector3(0, 2, 5))
				await _look._wait(40)
				here = _main.player.global_position
				var side := to_sun.cross(Vector3.UP).normalized()
				await _shot("half", here + side * 2.4 + Vector3(to_sun.x, 0, to_sun.z).normalized() * 2.8 + Vector3.UP * 1.5, here + Vector3.UP * 0.9, 50)
				_main.player.visible = false
				return
	_look._not_drawn("sun_half", "nobody stands at an edge of the shade")


func _elsewhere() -> void:
	var plan: RefCounted = _main.city.plan
	var node := func(x: int, z: int, up: float) -> Vector3: return Vector3(plan.node(Vector2i(x, z)).x, up, plan.node(Vector2i(x, z)).y)
	var shore := func(z: int, up: float) -> Vector3: return Vector3(plan.middle(Vector2i(3, z)).x, up, plan.middle(Vector2i(3, z)).y)
	var park: Rect2 = _main.city.lots.parks[0]
	var green := Vector3(park.get_center().x, 1.7, park.get_center().y)
	for one: Array in [
			["above_09", 9.0, Vector3(-220, 90, 90), Vector3(40, 0, 60), 55],
			["above_17", 17.0, Vector3(-220, 90, 90), Vector3(40, 0, 60), 55],
			["towers_09", 9.0, node.call(2, 4, 260.0), node.call(-3, -4, 20.0), 60],
			["towers_17", 17.0, node.call(2, 4, 260.0), node.call(-3, -4, 20.0), 60],
			["downtown_15", 15.0, node.call(-1, -2, 2.2), node.call(-3, -4, 45.0), 80],
			["corner_10", 10.0, Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70],
			["corner_16", 16.0, Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70],
			["park_11", 11.0, green + Vector3(-park.size.x * 0.4, 0, park.size.y * 0.4), green, 70],
			["beach_16", 16.0, shore.call(4, 3.0) + Vector3(-6, 0, 0), shore.call(6, 1.0), 70],
			["waterfront_10", 10.0, shore.call(9, 3.0), shore.call(12, 6.0), 70]]:
		_main.day_night.set_time(one[1])
		_look._camera.global_position = one[2]
		await _look._go(Vector3(one[2].x, 0.0, one[2].z) if one[2].y < 20.0 else node.call(0, 0, 0.0))
		await _look._wait(36)
		await _shot(one[0], one[2], one[3], one[4], one[0] in ["above_17", "corner_16"])


func _out_of_town() -> void:
	var gen: RefCounted = _main.world_gen
	if gen == null or gen.roads == null:
		return
	var points: PackedVector3Array = gen.roads.edges[0]["points"]
	var k := points.size() / 4
	var way := (points[k + 1] - points[k]).normalized()
	await _look._go(points[k])
	for hour: float in [11.0, 16.5]:
		_main.day_night.set_time(hour)
		var from := points[k] + Vector3.UP * 2.3
		await _shot("country_%02d" % int(hour), from, from + way * 20.0 - Vector3.UP * 2.0, 65, hour > 12.0)
	var village: Vector2 = Vector2(gen.roads._towns[0], gen.roads._towns[1])
	var up: float = gen.height(village.x, village.y)
	await _look._go(Vector3(village.x, up, village.y))
	_main.day_night.set_time(15.5)
	await _shot("village", Vector3(village.x - 30.0, up + 14.0, village.y + 30.0), Vector3(village.x + 8.0, up, village.y - 8.0), 65)


## Do the maps say what they should? At places all over the fine one, on the ground, but for those
## where the edge of a shade is near.
func _hold_against(when: String) -> void:
	var sun: Node = _main.find_child("SunShade", true, false)
	if sun == null:
		_look._not_drawn("sun_map", "no maps")
		return
	var to_sun: Vector3 = _main.day_night.sun.global_basis.z
	for map: Object in sun._maps:
		var drawn: Image = map.view.get_texture().get_image()
		var wide: float = drawn.get_width() * map.texel
		var middle: Vector2 = (Vector2(map.middle) + Vector2.ONE * 0.5) * map.side
		var asked := 0
		var dark := 0
		var wrong := [0, 0]
		for i in 400:
			var spot: Vector2 = middle + Vector2(fposmod(i * 0.754877666, 1.0) - 0.5, fposmod(i * 0.569840291, 1.0) - 0.5) * wide * 0.9
			var should := SunShade.reaches(spot, to_sun)
			var near_edge := false
			for off: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				near_edge = near_edge or (SunShade.reaches(spot + off * map.texel * 2.5, to_sun) > 1.0) != (should > 1.0)
			if near_edge or absf(should) < 1.0:
				continue
			asked += 1
			dark += int(should > 1.0)
			var on := Vector2i((spot / map.texel).floor())
			for way in 2:
				var y := posmod(on.y, drawn.get_height())
				var there := drawn.get_pixel(posmod(on.x, drawn.get_width()), y if way == 0 else drawn.get_height() - 1 - y)
				var reaches := (there.b * 16.0 if there.b < 0.97 else there.g * 260.0) - 4.0
				wrong[way] += int((reaches > 0.0) != (should > 0.0))
		print("SUNMAP %s of %.1f m: %d places, %d in the shade, %d wrong (%d upside down)" % [when, map.texel, asked, dark, wrong[0], wrong[1]])
		drawn.save_png("%s/map_%s_%d.png" % [_look._out, when, int(map.texel * 10.0)])
		if mini(wrong[0], wrong[1]) > asked / 50:
			_look._not_drawn("sun_map", "the map of the shade is wrong at %s" % when)


## How long this machine takes for this picture, over and over: the middle one of so many. It has
## no graphics card, so this is nearly all of it what the pixels cost. Then with a tile of each map to draw.
func _time(called: String) -> void:
	var sun: Node = _main.find_child("SunShade", true, false)
	for what in ["", "with a near tile", "with a far tile"]:
		if what != "" and sun == null:
			break
		var took: Array[float] = []
		for k in TIMES:
			if what != "":
				var map: Object = sun._maps[0 if what.contains("near") else 1]
				sun._draw(map, Rect2i(map.middle + Vector2i(k % 3 - 1, k / 3 - 1), Vector2i.ONE))
			var from := Time.get_ticks_usec()
			RenderingServer.force_draw(false)
			_look.get_viewport().get_texture().get_image()
			took.append((Time.get_ticks_usec() - from) / 1000.0)
		took.sort()
		print("TIMED sun_%s %s %.1f ms a picture (%.1f to %.1f)" % [called, what, took[TIMES / 2], took[0], took[-1]])
