extends MeshInstance3D
## The parachute overhead: a wing of cloth in cells, bulging between its ribs, arched from
## tip to tip, on lines that run together at the shoulders of whoever hangs from it. Its own
## space: the shoulders on 0, -Z the way it flies.

const CELLS := 9
const PER_CELL := 4
## How it is arched: this far over the shoulders (m), this wide (rad).
const RADIUS := 5.6
const SPREAD := 1.62
const CHORD := 2.9
const FRONT := -1.15
const THICK := 0.4
const BULGE := 0.13
const COLORS := ["e8641e", "f6f1e4", "1f8a8c", "f6f1e4", "e8641e", "f6f1e4", "1f8a8c", "f6f1e4", "e8641e"]
## Along the skin, over the top from the back edge to the front one and home underneath:
## [how far back, how high (of THICK)].
const PROFILE := [[1.0, 0.0], [0.82, 0.3], [0.6, 0.66], [0.38, 0.94], [0.2, 1.0], [0.08, 0.82], [0.0, 0.42], [0.03, 0.08], [0.15, -0.06], [0.4, -0.06], [0.7, -0.03], [1.0, 0.0]]

static var _cloth: Shader = preload("res://core/canopy.gdshader")
static var _made: Mesh

var _paint := ShaderMaterial.new()


func _init() -> void:
	name = "Canopy"
	mesh = made()
	_paint.shader = _cloth
	material_override = _paint
	extra_cull_margin = 3.0
	visibility_range_end = 900.0


## The one shape all of them share: asked for ahead of time, opening one takes no longer
## than anything else.
static func made() -> Mesh:
	if _made == null:
		_made = _make()
	return _made


## filled: 0 streaming out, 1 open. Each toggle 0 to 1. folded: 0 flying, 1 stalled.
func shape(filled: float, left: float, right: float, folded: float) -> void:
	_paint.set_shader_parameter(&"filled", filled)
	_paint.set_shader_parameter(&"pull_left", left)
	_paint.set_shader_parameter(&"pull_right", right)
	_paint.set_shader_parameter(&"folded", folded)


## Where the cloth is, across (-1 to 1) and at a point of the PROFILE.
static func _on(across: float, back: float, high: float) -> Vector3:
	var angle := across * SPREAD * 0.5
	var cell := (across * 0.5 + 0.5) * CELLS
	var blown := pow(absf(sin(PI * cell)), 0.6) * BULGE * clampf(absf(high) * 1.6 + 0.25, 0.0, 1.0) * sin(PI * clampf(back * 0.8 + 0.12, 0.0, 1.0))
	var chord := CHORD * (1.0 - 0.16 * pow(absf(across), 3.0))
	var out := RADIUS + high * THICK * (1.0 - 0.3 * pow(absf(across), 4.0)) + (blown if high >= 0.0 else -blown * 0.5)
	return Vector3(sin(angle) * out, cos(angle) * out, FRONT + back * chord)


static func _make() -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns := CELLS * PER_CELL
	for column in columns:
		var tint := Color(COLORS[column / PER_CELL])
		for row in PROFILE.size() - 1:
			var under := row >= 7
			var corners := []
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var across := float(column + c.x) / columns * 2.0 - 1.0
				var at: Array = PROFILE[row + c.y]
				corners.append([_on(across, at[0], at[1]), Vector2(across, at[0])])
			_quad(tool, corners, tint.darkened(0.12) if under else tint, Vector2(1.0, 0.0))
	# The ends are closed with a rib each.
	for across: float in [-1.0, 1.0]:
		for row in 5:
			var over: Array = PROFILE[row]
			var over_next: Array = PROFILE[row + 1]
			var corners := []
			for at: Array in [over, over_next, [over_next[0], 0.0], [over[0], 0.0]]:
				corners.append([_on(across, at[0], at[1]), Vector2(across, at[0])])
			_quad(tool, corners, Color(COLORS[0]).darkened(0.1), Vector2(1.0, 0.0))
	tool.generate_normals()
	# The lines: from every other rib, at three places along it, to a ring over each shoulder.
	for rib in CELLS + 1:
		var across := float(rib) / CELLS * 2.0 - 1.0
		var shoulder := Vector3(0.24 * (1.0 if across > 0.0 else -1.0), 0.35, 0.02)
		for back: float in [0.12, 0.52, 0.97]:
			_line(tool, shoulder + Vector3(across * 0.08, 0.0, (back - 0.5) * 0.12), _on(across, back, -0.02), across, back)
	for side: float in [-1.0, 1.0]:
		_line(tool, Vector3(side * 0.18, -0.05, 0.05), Vector3(side * 0.24, 0.36, 0.02), side, 0.5, 0.05, true)
	return tool.commit()


static func _quad(tool: SurfaceTool, corners: Array, tint: Color, goes: Vector2) -> void:
	for k in [0, 1, 2, 0, 2, 3]:
		tool.set_color(tint)
		tool.set_uv(corners[k][1])
		tool.set_uv2(goes)
		tool.add_vertex(corners[k][0])


## A line, as two thin strips crossed, from the shoulder to the cloth.
static func _line(tool: SurfaceTool, from: Vector3, to: Vector3, across: float, back: float, thick := 0.012, stays := false) -> void:
	var along := (to - from).normalized()
	var aside := along.cross(Vector3.FORWARD).normalized() * thick
	for way: Vector3 in [aside, aside.cross(along)]:
		tool.set_normal(way.cross(along).normalized())
		var corners := [[from - way, 0.0], [from + way, 0.0], [to + way, 1.0], [to - way, 1.0]]
		for k in [0, 1, 2, 0, 2, 3]:
			tool.set_color(Color("2c2f33") if stays else Color("d8d4c8"))
			tool.set_uv(Vector2(across, back))
			tool.set_uv2(Vector2(0.0 if stays else corners[k][1], 1.0))
			tool.add_vertex(corners[k][0])
