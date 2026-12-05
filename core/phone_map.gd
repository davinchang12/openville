extends Control
## Full city map for the phone: north is up, the whole district fits on screen.
## Shows the player, street vendors and the current job's pickup and drop-off.

var world: Node
var jobs: Node


func _ready() -> void:
	clip_contents = true


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.13, 0.14, 0.16))
	if world == null or world.minimap == null:
		return
	var blocks: Array = world.minimap.block_corners()
	if blocks.is_empty():
		return
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var texture: Texture2D = world.minimap.map_texture
	if texture:
		# Whole island; trim the empty sea around it a little.
		var r: Rect2 = world.minimap.map_rect.grow(-world.minimap.map_rect.size.x * 0.12)
		lo = r.position
		hi = r.end
	else:
		for corners in blocks:
			for c in corners:
				lo = Vector2(minf(lo.x, c.x), minf(lo.y, c.z))
				hi = Vector2(maxf(hi.x, c.x), maxf(hi.y, c.z))
	var scale := minf((size.x - 16) / (hi.x - lo.x), (size.y - 16) / (hi.y - lo.y))
	var offset := (size - (hi - lo) * scale) * 0.5
	var to_map := func(p: Vector3) -> Vector2: return offset + (Vector2(p.x, p.z) - lo) * scale
	if texture:
		var full: Rect2 = world.minimap.map_rect
		draw_texture_rect(texture, Rect2(offset + (full.position - lo) * scale, full.size * scale), false)

	for corners in blocks:
		var points := PackedVector2Array()
		for c in corners:
			points.append(to_map.call(c))
		draw_colored_polygon(points, Color(0.36, 0.37, 0.35))
	for item in get_tree().get_nodes_in_group("world_item"):
		if not item.is_queued_for_deletion() and item.has_tag("vendor"):
			draw_circle(to_map.call(item.global_position), 3.5, Color("f39c4a"))
	if jobs and not jobs.active.is_empty():
		var pickup: Node3D = jobs.parcel_node()
		if pickup:
			var p: Vector2 = to_map.call(pickup.global_position)
			draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), Color("c49a6c"))
		var drop: Node3D = jobs.dropoff_node()
		if drop:
			var d: Vector2 = to_map.call(drop.global_position)
			draw_circle(d, 7.0, Color(0, 0, 0, 0.6))
			draw_circle(d, 5.5, Color("f2d14c"))
	var player: Node3D = world.player
	var subject: Node3D = player.vehicle if player.vehicle else player
	var c: Vector2 = to_map.call(subject.global_position)
	var facing: float = subject.rotation.y if player.vehicle else player.facing()
	var forward := Vector2(-sin(facing), -cos(facing))
	var right := Vector2(-forward.y, forward.x)
	draw_colored_polygon(PackedVector2Array([c + forward * 9, c - forward * 6 + right * 6, c - forward * 3, c - forward * 6 - right * 6]), Color.WHITE)
