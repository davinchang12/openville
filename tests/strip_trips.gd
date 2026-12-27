extends SceneTree
## Scout only: a street over time, as strips.
##   godot --path . --fixed-fps 60 -s tests/strip_trips.gd -- --out=dir --do=corner|stories --quality=low

const Screen := preload("res://core/screen.gd")
const SMALL := Vector2i(384, 216)
var main: Node
var camera: Camera3D
var out := "strips"
var lane := -1
var middle := Vector3.ZERO
var way := Vector3.FORWARD
var kerb := Vector3.RIGHT


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var what := "corner"
	var where := "heron_beach"
	var hour := 13.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--do="):
			what = arg.trim_prefix("--do=")
		elif arg.begins_with("--in="):
			where = arg.trim_prefix("--in=")
		elif arg.begins_with("--hour="):
			hour = float(arg.trim_prefix("--hour="))
	DirAccess.make_dir_recursive_absolute(out)
	seed(7)
	Screen.by_the_clock = false
	RenderingServer.render_loop_enabled = false
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.hud.visible = false
	main.weather.forced = "clear"
	main.day_night.paused = true
	main.day_night.set_time(hour)
	camera = Camera3D.new()
	camera.far = 3000.0
	main.add_child(camera)
	main.player.visible = false
	main.player.set_physics_process(false)
	_find(where)
	print("STREET %s lane %d of %.0f m at %s" % [where, lane, main.lanes.lengths[lane], middle])
	await _steps(900)
	if what == "corner":
		await _corner("%s_%02d" % [where, int(hour)])
	else:
		for one: String in what.split(","):
			await _story(one)
	print("DONE")
	quit()


func _steps(count: int) -> void:
	for k in count:
		await physics_frame


## The lane near the middle of the district with most bays at its kerb and a shop.
func _find(where: String) -> void:
	var on: Vector2 = main.city.plan.pavement(main.city.lots.district_middles()[where])
	_stand(Vector3(on.x, 0.2, on.y))
	var parked: Node = main.systems["parked"]
	var shops: Array = main.systems["scenarios"]._shops
	var most := 0
	for one: int in main.lanes.streets_near(main.player.global_position, 200.0):
		var line: PackedVector3Array = main.lanes.lines[one]
		var along := (line[line.size() - 1] - line[0]).normalized()
		var side: Vector3 = Vector3(-along.z, 0, along.x) * main._driving_side()
		var count := 0
		var half: Vector3 = main.lanes.point_at(one, main.lanes.lengths[one] * 0.5)
		for bay: Dictionary in parked._bays:
			var off: Vector3 = bay["at"].origin - half
			if absf(off.dot(along)) < main.lanes.lengths[one] * 0.5 - 8.0 and off.dot(side) > 1.8 and off.dot(side) < 6.5:
				count += 2
		if count < 8:
			continue
		for shop: Dictionary in shops:
			var off: Vector3 = shop["pos"] - half
			if absf(off.dot(along)) < 25.0 and off.dot(side) > 2.0 and off.dot(side) < 12.0:
				count += 3
		if count > most:
			most = count
			lane = one
			middle = half
			way = along
			kerb = side
	_stand(middle - kerb * 9.0)


func _stand(at: Vector3) -> void:
	main.player.global_position = main.on_ground(Vector3(at.x, 0, at.z))
	main.camera_rig.snap_to_target()
	main.city.settle(main.player.global_position)
	main.systems["parked"].settle(main.player.global_position)


func _picture(from: Vector3, at: Vector3, fov := 60.0) -> Image:
	camera.fov = fov
	camera.global_position = from
	camera.look_at(at)
	camera.make_current()
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	image.resize(SMALL.x, SMALL.y, Image.INTERPOLATE_BILINEAR)
	return image


func _sheet(named: String, all: Array[Image], wide := 8) -> void:
	if all.is_empty():
		print("NOTHING for ", named)
		return
	var sheet := Image.create(SMALL.x * wide, SMALL.y * ceili(all.size() / float(wide)), false, Image.FORMAT_RGB8)
	for k in all.size():
		sheet.blit_rect(all[k], Rect2i(Vector2i.ZERO, SMALL), Vector2i(k % wide * SMALL.x, k / wide * SMALL.y))
	sheet.save_jpg("%s/%s.jpg" % [out, named], 0.85)
	print("SHEET %s %d" % [named, all.size()])


## Two minutes, one picture every two seconds and a half.
func _corner(named: String) -> void:
	var near: Array[Image] = []
	var above: Array[Image] = []
	for k in 48:
		near.append(await _picture(middle - kerb * 7.5 - way * 13.0 + Vector3.UP * 2.0, middle + kerb * 2.0 + way * 6.0 + Vector3.UP * 0.8))
		above.append(await _picture(middle - kerb * 10.0 - way * 4.0 + Vector3.UP * 17.0, middle + way * 3.0 + kerb * 1.0))
		await _steps(148)
	_sheet("corner_%s_pavement" % named, near)
	_sheet("corner_%s_above" % named, above)


func _story(does: String) -> void:
	var trips: Node = main.systems["trips"]
	var what: Dictionary = Content.kinds("trips")["base." + does]
	if what.has("hours"):
		main.day_night.set_time(float(what["hours"][0]) + 1.5 if does == "bins" else 13.0)
	camera.global_position = main.player.global_position + Vector3.UP * 2.0
	camera.look_at(middle + Vector3.UP)
	camera.make_current()
	trips._next_in = INF
	var waited := 0
	var trip: RefCounted = null
	while waited < 14400 and trip == null:
		for one in trips.on.duplicate():
			if one.what == what:
				trip = one
		if trip == null and not trips.begin(what):
			await _steps(15)
			waited += 15
	if trip == null:
		print("NOT_SEEN %s (%d cars, asked for '%s')" % [does, main.traffic.cars().size(), main.systems["population"].asked_for])
		return
	var on: int = trip._lane if trip._lane >= 0 else main.lanes.nearest_lane(trip.stands.global_position)
	var line: PackedVector3Array = main.lanes.lines[on]
	var along := (line[line.size() - 1] - line[0]).normalized()
	var side: Vector3 = Vector3(-along.z, 0, along.x) * main._driving_side()
	var spot: Vector3 = main.lanes.point_at(on, trip._errand._halts_at) if trip._errand else trip.stands.global_position - side * 3.0
	if trip._bay >= 0:
		spot = main.systems["parked"].bay_at(trip._bay).origin - side * 3.0
	spot = main.on_ground(Vector3(spot.x, 0, spot.z))
	print("STORY %s in lane %d after %d steps" % [does, on, waited])
	var from := spot - side * 6.5 - along * 5.0 + Vector3.UP * 2.6
	var to := spot + side * 2.6 + Vector3.UP * 0.7
	var strip: Array[Image] = []
	var high: Array[Image] = []
	var swap: Array[Image] = []
	var after := -1
	for k in 40:
		if trip.over and after < 0:
			after = 3
		if after == 0:
			break
		after = after - 1 if after > 0 else after
		strip.append(await _picture(from, to, 62.0))
		high.append(await _picture(spot - side * 5.0 + Vector3.UP * 12.0, spot + side * 2.0, 60.0))
		if does == "park" and swap.is_empty():
			for s in 90:
				await physics_frame
				if trip._errand.step == trip._errand.STANDS:
					swap = await _swap(trip, spot, side, along)
					break
		else:
			await _steps(90 if does != "goods" and does != "bins" else 120)
	print("STORY %s ended: %s" % [does, trip.how if trip.over else "still on"])
	_sheet("story_%s" % does, strip)
	_sheet("story_%s_above" % does, high)
	if not swap.is_empty():
		_sheet("swap", swap, 6)


## The moment the driven car becomes a parked one: a picture every thirtieth of a second, twelve before it and twelve after.
func _swap(trip: RefCounted, spot: Vector3, side: Vector3, along: Vector3) -> Array[Image]:
	var kept: Array[Image] = []
	var left := 12
	for k in 1200:
		kept.append(await _picture(spot - side * 1.6 - along * 3.0 + Vector3.UP * 1.9, spot + side * 2.4 + Vector3.UP * 0.6, 65.0))
		if trip._at_stands:
			left -= 1
			if left == 0:
				break
		elif kept.size() > 12:
			kept.pop_front()
		await physics_frame
		await physics_frame
	return kept
