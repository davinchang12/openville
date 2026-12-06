extends Control
## GTA-style minimap: rotates with the camera, shows city blocks, the player's arrow,
## street vendors, parcels to pick up, and the drop-off point while you carry a parcel
## (pinned to the edge when it is off the map).

const MAP_SIZE := Vector2(260, 170)
const PIXELS_PER_METER := 1.0

const COLOR_ROAD := Color(0.16, 0.17, 0.19, 0.88)
const COLOR_BLOCK := Color(0.36, 0.37, 0.35, 0.95)
const COLOR_VENDOR := Color("f39c4a")
const COLOR_PARCEL := Color("c49a6c")
const COLOR_DROPOFF := Color("f2d14c")

var world: Node
var _blocks: Array[PackedVector3Array] = []
## Picture of the whole island (when the region has a generated world).
var map_texture: Texture2D
var map_rect := Rect2()


func setup(p_world: Node, cfg: Dictionary) -> void:
	world = p_world
	custom_minimum_size = MAP_SIZE
	var blocks_x := int(cfg.get("blocks_x", 3))
	var blocks_z := int(cfg.get("blocks_z", 3))
	var block := float(cfg.get("block_size", 40.0))
	var road := float(cfg.get("road_width", 12.0))
	var cell := block + road
	for ix in range(-1, blocks_x + 1):
		for iz in range(-1, blocks_z + 1):
			var x0 := ix * cell + road * 0.5
			var z0 := iz * cell + road * 0.5
			_blocks.append(PackedVector3Array([Vector3(x0, 0, z0), Vector3(x0 + block, 0, z0), Vector3(x0 + block, 0, z0 + block), Vector3(x0, 0, z0 + block)]))


func block_corners() -> Array[PackedVector3Array]:
	return _blocks


func _ready() -> void:
	custom_minimum_size = MAP_SIZE
	size = MAP_SIZE
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _center() -> Vector2:
	return Vector2(MAP_SIZE.x * 0.5, MAP_SIZE.y * 0.62)


## World position -> map pixel. The map turns with the camera so "up" is where you look.
func to_map(p: Vector3, origin: Vector3, yaw: float) -> Vector2:
	return _center() + (Vector2(p.x - origin.x, p.z - origin.z) * PIXELS_PER_METER).rotated(yaw)


func _clamp_to_edge(point: Vector2, margin: float) -> Vector2:
	var c := _center()
	var d := point - c
	if Rect2(Vector2(margin, margin), MAP_SIZE - Vector2(margin, margin) * 2).has_point(point):
		return point
	var sx := INF if is_zero_approx(d.x) else ((MAP_SIZE.x - margin - c.x) if d.x > 0 else (margin - c.x)) / d.x
	var sy := INF if is_zero_approx(d.y) else ((MAP_SIZE.y - margin - c.y) if d.y > 0 else (margin - c.y)) / d.y
	return c + d * minf(sx, sy)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, MAP_SIZE), COLOR_ROAD)
	if world == null or world.player == null:
		return
	var player: Node3D = world.player
	var subject: Node3D = player.vehicle if player.vehicle else player
	var origin := subject.global_position
	var yaw: float = world.camera_rig.yaw

	if map_texture:
		# Draw the island picture in world space, turned and scaled like the rest of the map.
		draw_set_transform(_center(), yaw, Vector2.ONE * PIXELS_PER_METER)
		draw_texture_rect(map_texture, Rect2(map_rect.position - Vector2(origin.x, origin.z), map_rect.size), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for corners in _blocks:
		var points := PackedVector2Array()
		for c in corners:
			points.append(to_map(c, origin, yaw))
		draw_colored_polygon(points, COLOR_BLOCK)

	var carrying_parcel := GameState.carrying_tag("deliverable")
	var jobs: Node = world.get("jobs")
	var job_active: bool = jobs != null and not jobs.active.is_empty()
	for item in get_tree().get_nodes_in_group("world_item"):
		if item.is_queued_for_deletion():
			continue
		var p := to_map(item.global_position, origin, yaw)
		if item.has_tag("vendor"):
			if Rect2(Vector2.ZERO, MAP_SIZE).has_point(p):
				draw_circle(p, 4.0, COLOR_VENDOR)
		elif item.has_tag("deliverable") and not carrying_parcel and GameState.carrying == "":
			var job_parcel: bool = job_active and item == jobs.parcel_node()
			if job_parcel:
				var edge_p := _clamp_to_edge(p, 8.0)
				draw_rect(Rect2(edge_p - Vector2(5, 5), Vector2(10, 10)), Color(0, 0, 0, 0.6))
				draw_rect(Rect2(edge_p - Vector2(4, 4), Vector2(8, 8)), COLOR_PARCEL)
			elif Rect2(Vector2.ZERO, MAP_SIZE).has_point(p):
				draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), COLOR_PARCEL)
		elif item.has_tag("dropoff") and carrying_parcel and bool(item.get_meta("job", false)) == GameState.carrying_job:
			var edge := _clamp_to_edge(p, 8.0)
			draw_circle(edge, 6.5, Color(0, 0, 0, 0.6))
			draw_circle(edge, 5.0, COLOR_DROPOFF)

	for station in get_tree().get_nodes_in_group("gas_station"):
		var g := to_map(station.global_position, origin, yaw)
		if Rect2(Vector2.ZERO, MAP_SIZE).has_point(g):
			draw_rect(Rect2(g - Vector2(4, 4), Vector2(8, 8)), Color(0, 0, 0, 0.6))
			draw_rect(Rect2(g - Vector2(3, 3), Vector2(6, 6)), Color("e04a3a"))

	# Police station (blue) and hospital (white with a red cross).
	if world.get("landmarks"):
		for l in world.landmarks:
			var m := to_map(l["pos"], origin, yaw)
			if not Rect2(Vector2.ZERO, MAP_SIZE).has_point(m):
				continue
			draw_rect(Rect2(m - Vector2(5, 5), Vector2(10, 10)), Color(0, 0, 0, 0.6))
			if l["role"] == "hospital":
				draw_rect(Rect2(m - Vector2(4, 4), Vector2(8, 8)), Color.WHITE)
				draw_rect(Rect2(m - Vector2(1, 3), Vector2(2, 6)), Color("d94a4a"))
				draw_rect(Rect2(m - Vector2(3, 1), Vector2(6, 2)), Color("d94a4a"))
			else:
				draw_rect(Rect2(m - Vector2(4, 4), Vector2(8, 8)), Color("3a6ee0"))
	# Officers show up while you're wanted.
	var wanted_node := get_tree().get_first_node_in_group("wanted")
	if wanted_node and wanted_node.stars > 0:
		for cop in get_tree().get_nodes_in_group("police"):
			var c := to_map(cop.global_position, origin, yaw)
			if Rect2(Vector2.ZERO, MAP_SIZE).has_point(c):
				draw_circle(c, 4.0, Color(0, 0, 0, 0.6))
				draw_circle(c, 3.0, Color("3a6ee0") if fmod(Time.get_ticks_msec() / 250.0, 2.0) < 1.0 else Color("e04a3a"))

	# Objectives (a taxi caller, a fare's destination), pinned to the edge when far.
	for target in get_tree().get_nodes_in_group("objective"):
		var edge := _clamp_to_edge(to_map(target.global_position, origin, yaw), 8.0)
		draw_circle(edge, 6.5, Color(0, 0, 0, 0.6))
		draw_circle(edge, 5.0, COLOR_DROPOFF)

	# North marker on the edge.
	var north := _clamp_to_edge(_center() + Vector2(0, -400).rotated(yaw), 10.0)
	draw_circle(north, 8.0, Color(0, 0, 0, 0.55))
	draw_string(ThemeDB.fallback_font, north + Vector2(-4.5, 4.5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

	# The player's arrow.
	var facing: float = subject.rotation.y if player.vehicle else player.facing()
	var forward := Vector2(-sin(facing), -cos(facing)).rotated(yaw)
	var right := Vector2(-forward.y, forward.x)
	var c := _center()
	var arrow := PackedVector2Array([c + forward * 9.0, c - forward * 6.0 + right * 6.0, c - forward * 3.0, c - forward * 6.0 - right * 6.0])
	draw_colored_polygon(arrow, Color.WHITE)
	draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]), Color(0, 0, 0, 0.6), 1.5)
	draw_rect(Rect2(Vector2.ZERO, MAP_SIZE), Color(0, 0, 0, 0.6), false, 2.0)
