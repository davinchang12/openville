extends RefCounted
## core/sun_shade.gd: by day houses, trees and awnings throw shade where the picture has no shadow
## map, on the side it should be at that hour; under cloud there is little of it; and it is
## worked out a small piece at a time.

const SunShade := preload("res://core/sun_shade.gd")
const CityFar := preload("res://core/city_far.gd")
const StreetTrees := preload("res://core/street_trees.gd")
const EYES := 1.6


func run(t: Node) -> void:
	var high := Materials.high_quality
	t.small_bayport(false)
	Materials.high_quality = false  # (as in a browser)
	var world: Node = await t.world()
	Materials.high_quality = high
	var by_day: Node = world.quality.get_node_or_null("SunShade")
	t.check(by_day != null, "in a browser the city's shade is kept on maps")
	if by_day == null:
		return
	world.city.settle(world.player.global_position)  # (its masses are told as the city is built from afar)
	_before_play(t, world, by_day)
	_streets(t, world)
	_under_cloud(t, world)
	await _step_by_step(t, world, by_day)
	_under_trees(t, world)
	_beside_a_tower(t, world)
	_on_a_wall(t)
	_behind_a_ridge(t)
	SunShade.begin(false)


## What draws the maps is not among what core/shader_warmth.gd shows under the title: they draw a
## piece of themselves there, in both the ways they ever will, whatever the hour.
func _before_play(t: Node, world: Node, by_day: Node) -> void:
	world.day_night.set_time(23.0)
	by_day._maps[0].drawn.clear()
	by_day._process(0.0)
	t.check(by_day._maps[0].drawn.size() == 1, "in the first picture, even at night, a piece of the map is drawn")
	t.check(by_day._maps[0].shown.all(func(one: MultiMeshInstance3D) -> bool: return one.multimesh != null and one.multimesh.instance_count > 0),
			"both of what is solid and what lets light through, so that neither program is left for sunrise")


func _to_sun(world: Node, hour: float) -> Vector3:
	world.day_night.set_time(hour)
	return world.day_night.sun.global_basis.z


## By itself on a plain.
func _beside_a_tower(t: Node, world: Node) -> void:
	SunShade.begin(true)
	SunShade.add_box(Transform3D(Basis(), Vector3.ZERO), Vector3(20, 60, 20))
	for one: Array in [[9.0, -1.0, "in the morning", "west"], [16.0, 1.0, "in the afternoon", "east"]]:
		var to_sun := _to_sun(world, one[0])
		var way := Vector2(to_sun.x, to_sun.z).normalized()
		var behind := SunShade.reaches(-way * 25.0, to_sun)
		var before := SunShade.reaches(way * 25.0, to_sun)
		t.check(-way.x * one[1] > 0.5, "%s shade falls to the %s" % [one[2], one[3]])
		t.check(behind > EYES and before < 0.0, "behind a tower you stand in it, before it in the sun (%.1f, %.1f m)" % [behind, before])
		t.check(behind < 60.0 and SunShade.reaches(-way * 40.0, to_sun) < behind, "and it reaches less far up the further off (%.1f m)" % SunShade.reaches(-way * 40.0, to_sun))
		var end := 60.0 / SunShade.steepness(to_sun) + 15.0
		t.check(SunShade.reaches(-way * (end + 5.0), to_sun) < 0.0, "until it ends (%.0f m)" % end)


## Seen from inside a house behind its sunny wall there is no shade but that of others: a wall asks there.
func _on_a_wall(t: Node) -> void:
	var to_sun := Vector3(0, 1, 1).normalized()
	t.check(SunShade.reaches(Vector2(0, 8), to_sun) < 0.0 and SunShade.reaches(Vector2(0, -8), to_sun) > EYES,
			"a house throws none on its own sunny wall, but fully behind the other")
	SunShade.add_box(Transform3D(Basis(), Vector3(0, 0, 40)), Vector3(20, 60, 20))
	t.check(SunShade.reaches(Vector2(0, 8), to_sun) > EYES, "the house over the way does (%.0f m up)" % SunShade.reaches(Vector2(0, 8), to_sun))
	SunShade.add_box(Transform3D(Basis(), Vector3(200, 0, 0)), Vector3(0.3, 9, 0.3))
	t.check(SunShade.reaches(Vector2(200, 0), to_sun) < 0.0 and SunShade.reaches(Vector2(200, -0.3), to_sun) < 0.0, "a pole does not stand in its own shade")
	SunShade.add_mass(Transform3D(Basis(), Vector3(300, 0, 0)), {"at": Vector3.ZERO, "size": Vector3(6.0, 2.5, 2.5), "look": 0, "solid": true, "shape": [], "tall": 10.4})
	var behind := SunShade.reaches(Vector2(300, -4), to_sun)
	t.check(behind > 7.0 and behind < 8.0, "a stack of containers throws the shade of all of it (%.1f m up)" % behind)


## A house with a ridge throws a longer shade than its walls, and one with a flat roof does not.
func _behind_a_ridge(t: Node) -> void:
	var to_sun := Vector3(0, 1, 1).normalized()
	var up := {}
	for lid: String in ["", "gable_x", "gable_z", "hip", "arch", "dome", "saw_z"]:
		SunShade.begin(true)
		var m := {"at": Vector3.ZERO, "size": Vector3(10, 6, 10), "look": 0, "solid": true}
		if lid != "":
			m["lid"] = {"kind": lid, "rise": 4.0, "eaves": 0.4}
		CityFar._throws(Transform3D(), m)
		up[lid] = SunShade.reaches(Vector2(0, -6), to_sun) + 1.0  # (so far behind the wall)
	t.check(absf(up[""] - 6.0) < 0.1, "a flat roof throws the shade of its walls (%.1f m)" % up[""])
	up.erase("")
	t.check(up.values().max() < 10.0, "no roof throws more than it is high (%s)" % up)
	SunShade.begin(true)
	CityFar._throws(Transform3D(), {"at": Vector3.ZERO, "size": Vector3(10, 6, 10), "look": 0, "solid": true, "lid": {"kind": "gable_x", "rise": 6.0, "eaves": 0.4}})
	var low := Vector3(0, 1, 2).normalized()
	t.check(SunShade.reaches(Vector2(0, -15), low) > 2.0, "and one far behind a house stands in the shade of its ridge (%.1f m)" % SunShade.reaches(Vector2(0, -15), low))


## Each tree of the city throws the shade of its own crown, as wide and as high as one sees it.
func _under_trees(t: Node, world: Node) -> void:
	var told := {}
	for all: PackedFloat32Array in SunShade._thin.values():
		for i in range(0, all.size(), SunShade.EACH):
			if int(all[i + 4]) in [SunShade.CROWN, SunShade.PALM]:
				told[Vector2i(Vector2(all[i + 3], all[i + 11]).round())] = [all[i], all[i + 5]]
	var many := 0
	var off: Array[String] = []
	for b: Dictionary in world.city.lots.by_number:
		var style: Dictionary = world.city.lots.style_of(b["district"])
		for tree: Array in b["trees"]:
			var one := StreetTrees.at_place(style, tree[0], tree[1])
			var room := StreetTrees.room_of(one)
			var middle: Vector3 = tree[0] + room.get_center()
			var its: Variant = told.get(Vector2i(Vector2(middle.x, middle.z).round()))
			many += 1
			if its == null or absf(float(its[1]) - room.end.y) > 0.8 or absf(float(its[0]) * 2.0 - room.size.x) > 1.8:
				off.append("%s at %s: %s, not %s" % [one["kind"], tree[0], its, room])
	t.check(many > 2000 and off.size() < many / 100, "each tree of the city throws its own shade (%d, not %d: %s)" % [many, off.size(), off.slice(0, 3)])


## Every street of the city, a step out from its houses.
func _streets(t: Node, world: Node) -> void:
	var doors: Array[Transform3D] = []
	var tall := {}
	for block: Dictionary in world.city.lots.by_number:
		for lot: Dictionary in block["lots"]:
			if lot["kind"] in ["shop", "hall"]:  # (those stand at the pavement)
				doors.append(lot["at"])
				tall[lot["at"]] = float(lot["tall"])
	doors = doors.filter(func(door: Transform3D) -> bool: return doors.find(door) % ceili(doors.size() / 120.0) == 0)
	var dark := {}
	for hour: float in [9.0, 12.3, 16.0]:
		var to_sun := _to_sun(world, hour)
		var wrong := 0
		dark[hour] = []
		for door in doors:
			var out := door * Vector3(0, 0, -2.0)
			var reaches := SunShade.reaches(Vector2(out.x, out.z), to_sun)
			dark[hour].append(reaches > EYES)
			var faces := -door.basis.z.normalized()
			var before := -Vector2(faces.x, faces.z).normalized().dot(Vector2(to_sun.x, to_sun.z).normalized())
			wrong += int(before > 0.8 and tall[door] - 2.0 / before * SunShade.steepness(to_sun) > EYES + 0.5 and reaches < EYES)
		var count: int = dark[hour].count(true)
		print("  at %.1f %d of %d doors in the shade" % [hour, count, doors.size()])
		t.check(wrong == 0, "at %.0f no door is in the sun whose house stands before it (%d)" % [hour, wrong])
	var changed := 0
	for k in doors.size():
		changed += int(dark[9.0][k] != dark[16.0][k])
	var noon: int = dark[12.3].count(true)
	t.check(changed > doors.size() / 5, "the shady side in the morning is another than in the afternoon (%d of %d doors)" % [changed, doors.size()])
	t.check(noon < dark[9.0].count(true) and noon < dark[16.0].count(true), "at noon there is least of it (%d)" % noon)


func _under_cloud(t: Node, world: Node) -> void:
	var gives := {}
	for sky: String in ["clear", "storm"]:
		world.weather.at_once(sky)
		world.day_night.set_time(12.0)
		world.weather._process(0.0)
		gives[sky] = world.day_night.sun.light_energy
	t.check(gives["storm"] < gives["clear"] * 0.4, "under a storm there is little sun to throw any (%.2f, %.2f)" % [gives["storm"], gives["clear"]])
	world.weather.at_once("clear")


func _step_by_step(t: Node, world: Node, by_day: Node) -> void:
	world.player.global_position = Vector3(0, 0.2, 26)
	world.day_night.set_time(10.0)
	await t.frames(5)
	var all: int = SunShade.TILES * SunShade.TILES * 2
	var most := [0]
	var longest := [0.0]
	var redrawn := func(seconds: float) -> int:
		var frames := 0
		for i in int(seconds * 60.0):
			var was := {}
			for map: Object in by_day._maps:
				was[map] = map.drawn.duplicate()
			by_day.set_process(false)
			var began := Time.get_ticks_usec()
			by_day._process(1.0 / 60.0)
			longest[0] = maxf(longest[0], (Time.get_ticks_usec() - began) / 1000.0)
			var now := 0
			var stale := 0
			for map: Object in by_day._maps:
				for tile: Vector2i in map.drawn:
					now += int(not was[map].has(tile) or was[map][tile] != map.drawn[tile])
					stale += int(by_day._to_sun.angle_to(map.drawn[tile]) > deg_to_rad(2.5))
				stale += SunShade.TILES * SunShade.TILES - map.drawn.size()
			most[0] = maxi(most[0], now)
			frames += 1
			if stale == 0:
				break
			await t.frames(1)
		return frames
	var first: int = await redrawn.call(20.0)
	t.check(first < 1200, "all %d pieces of the maps are there after %d pictures" % [all, first])
	world.day_night.set_time(16.0)
	await t.frames(2)
	var again: int = await redrawn.call(30.0)
	t.check(again < 1800, "when time jumps they are drawn anew in %d" % again)
	t.check(most[0] == 1, "never more than one in a picture (%d)" % most[0])
	print("  the longest of them took %.2f ms here" % longest[0])
	by_day.set_process(true)
