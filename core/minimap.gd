extends Control
## The minimap: a round window on the map (core/map_sheet.gd) that turns with the camera,
## the way to where you are going, and on the rim which way is north and the goals that
## are off it. While you are wanted, the officers with their view cones, and out of their
## sight the search circle round where you were last seen.
##
## It also keeps what the phone's map shows too: the drawn map, the picture of the land
## (`survey`), and the signs on it (`signs`).
## It is drawn again only when you, the camera or something on it has moved.

const Sheet := preload("res://core/map_sheet.gd")
const CityPlan := preload("res://core/city_plan.gd")
const WorkedOut := preload("res://core/worked_out.gd")
const Icons := preload("res://core/map_icons.gd")
const Style := preload("res://core/ui_style.gd")

## The land's pictures: at once, and the sharper one built off the main thread after boot
## (6 m to the pixel).
const FIRST_MAP := 288
const FINE_MAP := 1024
## Pixels to the metre at the window's full size: on foot, and at speed, when the map
## draws back to show what is coming.
const CLOSE := 1.0
const FAR := 0.62
const FAR_SPEED := 26.0
## The window's width those are for.
const FULL := 200.0
## Where you are in the window, down from its top: more of what is ahead than behind.
const YOU := 0.6
const RIM := 3.0
## The city's landmarks that have a sign, by their role.
const LANDMARKS := {"police_station": &"police", "hospital": &"hospital", "bank": &"bank", "garage": &"garage", "dealer": &"dealer", "paint_shop": &"paint", "helipad": &"helipad", "ranger": &"ranger", "airfield": &"airfield", "sea_lab": &"sea", "dive_shop": &"sea"}
## How far apart two signs stand (px at size 1).
const SIGN_ROOM := 19.0
## How often the signs are looked for (s).
const LOOK_EVERY := 0.5
## As far as you get in that time, with room to spare (m).
const GOES_IN_A_LOOK := 50.0
## How often the lines and cones on the land are drawn anew (s). In between they lie where
## the land under them has gone.
const LINES_EVERY := 0.1

## While wanted: what each officer sees, and the search round where you were last seen.
const COLOR_CONE := Color(0.95, 0.42, 0.36, 0.34)
const COLOR_SEARCH := Color(1.0, 0.8, 0.36, 0.9)
const COLOR_SEARCH_FILL := Color(1.0, 0.8, 0.36, 0.16)
const CONE_STEPS := 8

## The land has another picture (the sharper one is ready).
signal redrawn

var world: Node
var map_texture: Texture2D
var map_rect := Rect2()
## Everything drawn on the land (MapSheet.drawing), for each sheet laid out.
var drawing: Array[ArrayMesh]
## Roads outside the city: [{line: PackedVector2Array}].
var _roads: Array[Dictionary] = []
## Town and village buildings: [{center: Vector2, radius, corners}].
var _houses: Array[Dictionary] = []
var _fine_task := -1
var _fine_image: Image

var _sheet: Node2D
var _under: Node2D  # cut to the window: the way, cones, the search
var _under_as := Transform2D()  # the world to the canvas, when those were drawn
var _lines_in := 0.0
var _rim: Control
var _north: Control
var _over: Control  # over the rim: signs, you (all of it meshes that are there already)
var _zoom := CLOSE
var _signs: Array[Dictionary] = []
## Those of them that may come into the window, or are pinned to its rim, before the next look.
var _signs_here: Array[Dictionary] = []
var _signs_now := 0
var _look := 0.0
var _shown := 0


func setup(p_world: Node, cfg: Dictionary) -> void:
	world = p_world
	var blocks: Array[Rect2] = []
	var plan: CityPlan = CityPlan.of(cfg)
	var lots: RefCounted = world.city.lots if plan.streamed else null
	if lots == null:
		for ix in plan.across:
			for iz in plan.down:
				var corners := plan.quad(plan.first + Vector2i(ix, iz))
				blocks.append(Rect2(corners[0], corners[2] - corners[0]))
	var city := plan.bounds()
	var gen = world.get("world_gen")
	if gen and gen.roads:
		for edge in gen.roads.edges:
			_roads.append({"line": _flat_line(edge["points"])})
	var places: Node = world.get("settlements")
	if places:
		_houses.assign(places.get_meta("buildings", []))
	var parks: Array = world.city_parks if world.get("city_parks") != null else []
	var pier: Node3D = world.get("pier")
	drawing = Sheet.drawing(_roads, city, blocks, parks, _houses, _flat_line(PackedVector3Array([pier.get_meta("start"), pier.get_meta("end")])) if pier else PackedVector2Array(), lots, _flat_line(gen.rails.points) if gen and gen.rails else PackedVector2Array())
	map_rect = city.grow(40.0)


## Pictures the land: a first picture now, and a sharper one from a worker thread, swapped
## in when done. (Where threads aren't available, the web build, the first one stays.)
func survey(gen: RefCounted) -> void:
	map_rect = gen.map_rect()
	var land := Sheet.land_kept(gen, FIRST_MAP)
	map_texture = ImageTexture.create_from_image(land)
	world.water.set_depths(land.get_meta("depths"), map_rect)
	if OS.has_feature("web") or OS.get_processor_count() < 2 or WorkedOut.is_exported:
		return
	# (The land notes down what it finds of each place it is asked about: a thread asks one of its own.)
	var own: RefCounted = gen.copy_of(gen)
	_fine_task = WorkerThreadPool.add_task(func() -> void: _fine_image = Sheet.land_picture(own, FINE_MAP), false, "fine minimap")


## Another sheet of the same map (for the phone).
func new_sheet() -> Node2D:
	var sheet := Sheet.new()
	sheet.lay_drawn(drawing)
	sheet.lay_land(map_texture, map_rect)
	redrawn.connect(func() -> void: sheet.lay_land(map_texture, map_rect))
	return sheet


func _exit_tree() -> void:
	if _fine_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_fine_task)
		_fine_task = -1


func _ready() -> void:
	if size.x < 1.0:
		size = Vector2(FULL, FULL)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet = new_sheet()
	add_child(_sheet)
	_under = Node2D.new()
	_under.material = Sheet.material_of(Sheet.CUT_ONLY)
	_under.draw.connect(_draw_under)
	add_child(_under)
	_rim = _layer(_draw_rim)
	_north = _layer(_draw_north)
	_over = _layer(_draw_over)
	item_rect_changed.connect(_fit)
	_fit()


func _layer(drawn: Callable) -> Control:
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.draw.connect(drawn)
	add_child(layer)
	return layer


func _fit() -> void:
	var window := Rect2(get_global_rect().position, size).grow(-RIM)
	_sheet.cut_to(window, window.size.x * 0.5)
	Sheet.cut(_under.material, window, window.size.x * 0.5)
	_shown = 0
	_lines_in = 0.0
	queue_redraw()
	_rim.queue_redraw()


func _process(delta: float) -> void:
	if _fine_task >= 0 and WorkerThreadPool.is_task_completed(_fine_task):
		WorkerThreadPool.wait_for_task_completion(_fine_task)
		_fine_task = -1
		map_texture = ImageTexture.create_from_image(_fine_image)
		world.water.set_depths(_fine_image.get_meta("depths"), map_rect)
		_fine_image = null
		redrawn.emit()
	if world == null or world.player == null or not is_visible_in_tree():
		return
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY
		_signs = signs()
		_signs_now = hash(_signs)
		var you := _origin()
		var reach := size.x / (minf(CLOSE, FAR) * lerpf(1.0, size.x / FULL, 0.6)) + GOES_IN_A_LOOK
		_signs_here = _signs.filter(func(one: Dictionary) -> bool: return one["pin"] != &"" or you.distance_to(one["at"]) < reach)
	_lines_in -= delta
	var car: Node3D = world.player.vehicle
	var full := size.x / FULL
	_zoom = lerpf(_zoom, lerpf(CLOSE, FAR, clampf(absf(car.speed) / FAR_SPEED, 0.0, 1.0)) if car else CLOSE, minf(delta * 1.5, 1.0))
	var origin := _origin()
	var yaw: float = world.camera_rig.yaw
	var search := _search()
	var night: float = Materials.night
	var now := hash([origin.snapped(Vector3.ONE * 0.1), snappedf(yaw, 0.004), snappedf(_heading(), 0.02), snappedf(_zoom, 0.004), snappedf(night, 0.05), full, _signs_now, world.route.ahead.size(), world.route.goal, search != null])
	if now == _shown and search == null:
		return
	_shown = now
	_sheet.aim(Vector2(origin.x, origin.z), _center(), scale_now(), yaw)
	_sheet.light(lerpf(1.0, 0.72, night))
	_north.position = _on_rim(_center() + Vector2(0, -900).rotated(yaw), RIM)
	var as_now := _to_px(origin, yaw)
	if _lines_in <= 0.0:
		_lines_in = LINES_EVERY
		_under_as = as_now
		_under.queue_redraw()
	_under.transform = as_now * _under_as.affine_inverse()
	_over.queue_redraw()


## Who is after you (core/wanted.gd), or null while nobody is.
func _search() -> Node:
	var wanted := get_tree().get_first_node_in_group("wanted")
	return wanted if wanted and wanted.stars > 0 else null


func _origin() -> Vector3:
	var player: Node3D = world.player
	return player.vehicle.global_position if player.vehicle else player.get_global_position()


func _heading() -> float:
	var player: Node3D = world.player
	return player.vehicle.rotation.y if player.vehicle else player.facing()


func _center() -> Vector2:
	return Vector2(size.x * 0.5, size.y * YOU)


## Pixels to the metre. (A smaller window shows less ground, too, not only smaller.)
func scale_now() -> float:
	return _zoom * lerpf(1.0, size.x / FULL, 0.6)


## World position -> map pixel. The map turns with the camera so "up" is where you look.
func to_map(p: Vector3, origin: Vector3, yaw: float) -> Vector2:
	return _center() + (Vector2(p.x - origin.x, p.z - origin.z) * scale_now()).rotated(yaw)


func _in_window(point: Vector2, margin := 0.0) -> bool:
	return point.distance_to(size * 0.5) < size.x * 0.5 - RIM - margin


## Where on the rim something outside the window is pinned: on the way to it from you.
func _on_rim(point: Vector2, margin: float) -> Vector2:
	var from := _center() - size * 0.5
	var way := (point - _center()).normalized()
	var radius := size.x * 0.5 - margin
	var along := from.dot(way)
	return _center() + way * (sqrt(maxf(along * along - from.length_squared() + radius * radius, 0.0)) - along)


## The signs of what is on the map now, what matters most first: [{sign, at: Vector3,
## pin}]. One with a `pin` is a goal: it stands on its point, and off the minimap it is
## shown on the rim as `pin`.
func signs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var shops: Array[Dictionary] = []
	var hands_full := GameState.carrying != ""
	var parcel: Node3D = world.jobs.parcel_node() if world.get("jobs") else null
	for item in get_tree().get_nodes_in_group("world_item"):
		if item.is_queued_for_deletion():
			continue
		if item.has_tag("vendor"):
			shops.append({"sign": &"shop", "at": item.global_position, "pin": &""})
		elif item.has_tag("deliverable") and not hands_full:
			(out if item == parcel else shops).append({"sign": &"goal" if item == parcel else &"parcel", "at": item.global_position, "pin": &"goal_far" if item == parcel else &""})
		elif item.has_tag("dropoff") and GameState.carrying_tag("deliverable") and bool(item.get_meta("job", false)) == GameState.carrying_job:
			out.append({"sign": &"goal", "at": item.global_position, "pin": &"goal_far"})
	for target in get_tree().get_nodes_in_group("objective"):  # (a taxi caller, a fare's stop)
		out.append({"sign": &"person" if target.is_in_group("npc") else &"goal", "at": target.global_position, "pin": &"goal_far"})
	for event in get_tree().get_nodes_in_group("event_mark"):  # (core/random_events.gd)
		out.append({"sign": StringName("event_" + String(event.get_meta(&"mark"))), "at": event.global_position, "pin": &""})
	for name_: String in ["missions", "races", "pastimes", "shooting_range", "stunt_jumps", "businesses", "railway", "buses", "leads"]:  # (who has work for you, where there is something on, and what is yours)
		if world.systems.has(name_):
			out.append_array(world.systems[name_].signs())
	if world.route.waypoint != Vector3.INF:
		out.append({"sign": &"mark", "at": world.route.waypoint, "pin": &"mark_far"})
	var home: Vector3 = world.systems["leads"].home_at() if world.systems.has("leads") else world.home.global_position if world.get("home") else Vector3.INF
	if home != Vector3.INF:
		out.append({"sign": &"home", "at": home, "pin": &""})
	for place: Dictionary in world.landmarks:
		if LANDMARKS.has(place["role"]):
			out.append({"sign": LANDMARKS[place["role"]], "at": place["pos"], "pin": &""})
	for station in get_tree().get_nodes_in_group("gas_station"):
		out.append({"sign": &"fuel", "at": station.global_position, "pin": &""})
	out.append_array(shops)
	return out


## Draws signs, [{sign, at: Vector2, pin}] in the canvas's pixels, what matters most first.
## One that would lie on another that matters more is left out, but never a goal.
static func draw_signs(canvas: CanvasItem, list: Array[Dictionary], sign_size: float) -> void:
	var kept: Array[Dictionary] = []
	for one in list:
		if one["pin"] != &"" or not kept.any(func(other: Dictionary) -> bool: return other["pin"] == &"" and other["at"].distance_to(one["at"]) < SIGN_ROOM * sign_size):
			kept.append(one)
	kept.reverse()
	for one in kept:
		Icons.draw(canvas, one["sign"], one["at"], sign_size)


## Looks again at once: something has just been taken on, marked or done.
func look_again() -> void:
	_look = 0.0


## An officer's view cone as a fan on the map: their place, then the arc at its reach.
func _cone_points(cop: Node3D, view: Vector2, origin: Vector3, yaw: float) -> PackedVector2Array:
	var forward := -cop.global_transform.basis.z
	var ahead := atan2(forward.z, forward.x)
	var points := PackedVector2Array([to_map(cop.global_position, origin, yaw)])
	for k in CONE_STEPS + 1:
		var turn := ahead - view.x + 2.0 * view.x * k / CONE_STEPS
		points.append(to_map(cop.global_position + Vector3(cos(turn), 0.0, sin(turn)) * view.y, origin, yaw))
	return points


## The way on a map: a bright line on a dark one, dashed where it is as the crow flies.
## to_px: world metres (x, z) to the canvas.
static func draw_way(canvas: CanvasItem, route: Node, to_px: Transform2D, width: float) -> void:
	if route.ahead.is_empty():
		return
	var color := Style.MARK if route.kind == route.Kind.WAYPOINT else Style.WORK
	var line := to_px * _flat_line(route.ahead)
	var goal := to_px * Vector2(route.goal.x, route.goal.z)
	var last := line[line.size() - 1]
	if route.direct:
		canvas.draw_dashed_line(line[0], goal, color, width, width * 2.4, true, true)
		return
	# (Points closer than a pixel or two would make a jagged ribbon.)
	var kept := PackedVector2Array([line[0]])
	for point in line:
		if point.distance_squared_to(kept[kept.size() - 1]) > 2.0:
			kept.append(point)
	if kept.size() > 1:
		canvas.draw_polyline(kept, Color("10202b"), width + 3.0, true)
		canvas.draw_polyline(kept, color, width, true)
	if last.distance_to(goal) > width * 3.0:
		canvas.draw_dashed_line(last, goal, color, width * 0.6, width * 1.6, true, true)


static func _flat_line(points: PackedVector3Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(points.size())
	for k in points.size():
		out[k] = Vector2(points[k].x, points[k].z)
	return out


## The world's metres (x, z) to this control's pixels.
func _to_px(origin: Vector3, yaw: float) -> Transform2D:
	var zoom := scale_now()
	return Transform2D(yaw, Vector2.ONE * zoom, 0.0, _center() - (Vector2(origin.x, origin.z) * zoom).rotated(yaw))


func _draw() -> void:
	# What it stands on: a soft shadow, and the sea where there is no map.
	var ground := Style.panel(Color("193a4b"), size.x * 0.5)
	ground.corner_detail = 24
	ground.shadow_color = Color(0, 0, 0, 0.35)
	ground.shadow_size = 9
	ground.shadow_offset = Vector2(0, 2)
	draw_style_box(ground, Rect2(Vector2.ONE * RIM, size - Vector2.ONE * RIM * 2.0))


func _draw_under() -> void:
	if world == null or world.player == null:
		return
	var origin := _origin()
	var yaw: float = world.camera_rig.yaw
	draw_way(_under, world.route, _to_px(origin, yaw), 5.0 * size.x / FULL)
	var search := _search()
	if search == null:
		return
	# Out of their sight: the circle they are searching, round where you were last seen.
	# Every officer near enough, with what they can see.
	if not search.seen:
		var middle := to_map(search.last_seen, origin, yaw)
		var radius: float = search.search_radius() * scale_now()
		_under.draw_circle(middle, radius, COLOR_SEARCH_FILL)
		_under.draw_arc(middle, radius, 0.0, TAU, 48, COLOR_SEARCH, 1.6, true)
	for cop in get_tree().get_nodes_in_group("police"):
		var sight: Vector2 = search.cone(cop)
		if search._can_tell(cop) and _in_window(to_map(cop.global_position, origin, yaw), -sight.y * scale_now()):
			_under.draw_colored_polygon(_cone_points(cop, sight, origin, yaw), COLOR_CONE)


func _draw_rim() -> void:
	var half := size.x * 0.5
	_rim.draw_arc(size * 0.5, half - RIM * 0.5, 0.0, TAU, 72, Color("0f171c"), RIM + 1.0, true)
	_rim.draw_arc(size * 0.5, half - RIM - 0.5, 0.0, TAU, 72, Color(1, 1, 1, 0.22), 1.0, true)


func _draw_north() -> void:
	_north.draw_circle(Vector2.ZERO, 9.0, Color("0f171c"), true, -1.0, true)
	_north.draw_string(Style.font(true), Vector2(-10, 4.6), "N", HORIZONTAL_ALIGNMENT_CENTER, 20, 12, Style.TEXT)


## (Drawn in every picture while you move: a circle or a line would be worked out and handed
## to the graphics card anew each time, a sign is there already.)
func _draw_over() -> void:
	if world == null or world.player == null:
		return
	var origin := _origin()
	var yaw: float = world.camera_rig.yaw
	var full := size.x / FULL

	var search := _search()
	if search:
		var flash := fmod(Time.get_ticks_msec() / 250.0, 2.0) < 1.0
		for cop in get_tree().get_nodes_in_group("police"):
			var at := to_map(cop.global_position, origin, yaw)
			if _in_window(at, 4.0):
				Icons.draw(_over, &"officer_blue" if flash else &"officer_red", at)
		if not search.seen:
			var last := to_map(search.last_seen, origin, yaw)
			if not _in_window(last, 6.0):
				last = _on_rim(last, RIM)
			Icons.draw(_over, &"last_seen", last)

	var inside: Array[Dictionary] = []
	var to_px := _to_px(origin, yaw)
	for one in _signs_here:
		var at := to_px * Vector2(one["at"].x, one["at"].z)
		if _in_window(at, 9.0):
			inside.append({"sign": one["sign"], "at": at, "pin": one["pin"]})
		elif one["pin"] != &"":
			Icons.draw(_over, one["pin"], _on_rim(at, RIM + 1.0), 1.0)
	draw_signs(_over, inside, 0.82 * lerpf(1.0, full, 0.4))

	Icons.draw(_over, &"me", _center(), lerpf(1.0, full, 0.5), yaw - _heading())
