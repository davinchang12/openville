extends Node3D
## Where the railway crosses a road on the level: planks between the rails, and on either
## side a mast with two red lamps, a bell and a barrier across the lane that comes towards
## the track. Shut, the drivers wait before it (core/driver_mind.gd `BARRED`), and the
## player may see for themselves.

const RailLine := preload("res://core/rail_line.gd")
const RoadNetwork := preload("res://core/road_network.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const StreetKit := preload("res://core/street_kit.gd")
const Shapes := preload("res://core/shapes.gd")
const GateBoom := preload("res://core/gate_boom.gd")
const DriverMind := preload("res://core/driver_mind.gd")

const SEEN := 320.0
## The barrier's nearest point to the middle of the nearer track (m).
const CLEAR := 4.4
const BLINK := 0.5
const RINGS_EVERY := 0.62
const RED := Color("ff3b30")

## Metres along the line.
var s := 0.0
var shut := false
var _booms: Array[Node3D] = []
var _bars: Array[Node3D] = []
var _lamps: Array[MeshInstance3D] = []
var _time := 0.0
var _rung := 0.0


class Bar extends Node3D:
	var hull := AABB(Vector3(-2.2, 0.0, -0.2), Vector3(4.4, 1.2, 0.4))

	func moving() -> Vector3:
		return Vector3.ZERO


## side: +1 where they drive on the right.
func setup(line: RefCounted, crossing: Dictionary, side: float) -> void:
	s = crossing["s"]
	name = "LevelCrossing_%d" % roundi(s)
	position = crossing["at"]
	var road: Vector3 = crossing["road"]
	var frame: Transform3D = line.frame(s)
	var batch := MeshBatcher.new()
	_planks(batch, road, frame.basis.x)
	# How far along the road the barrier has to stand for all of it to be clear.
	var square := absf(road.dot(frame.basis.x))
	var lean := sqrt(maxf(0.0, 1.0 - square * square))
	var off := (RailLine.TRACK + CLEAR + lean * RoadNetwork.HALF_WIDTH) / square
	for way: Vector3 in [road, -road]:
		var right := Vector3(-way.z, 0, way.x) * side
		var foot := -way * off + right * (RoadNetwork.HALF_WIDTH + 0.9)
		_mast(batch, foot, way, right)
		var boom := GateBoom.new()
		add_child(boom)
		boom.setup(RoadNetwork.HALF_WIDTH + 0.7)
		boom.transform = Transform3D(Basis(-right, Vector3.UP, (-right).cross(Vector3.UP)), foot - way * 0.1 - right * 0.35)
		boom.lift(true, true)
		_booms.append(boom)
		var bar := Bar.new()
		add_child(bar)
		bar.transform = Transform3D(Basis.looking_at(way, Vector3.UP), -way * (off + 0.3) + right * RoadNetwork.HALF_WIDTH * 0.5)
		_bars.append(bar)
	var drawn := batch.build("Crossing")
	drawn.visibility_range_end = SEEN
	add_child(drawn)
	set_process(false)


## Between and beside the rails, along the road as it lies.
func _planks(batch: MeshBatcher, road: Vector3, across: Vector3) -> void:
	var beside := Vector3(-road.z, 0, road.x)
	var by := road.dot(across)
	var tilt := beside.dot(across)
	var spot := func(u: float, w: float) -> Vector3:  # u across the track, w from the road's middle
		return road * ((u - w * tilt) / by) + beside * w
	var sheet := CityShapes.Sheet.new()
	var half := RailLine.GAUGE * 0.5
	var up: Array[Vector3] = [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]
	for t: float in [-RailLine.TRACK, RailLine.TRACK]:
		for piece: Array in [[t - half - 0.62, t - half - 0.06], [t - half + 0.09, t], [t, t + half - 0.09], [t + half + 0.06, t + half + 0.62]]:
			for k in 6:
				var a := lerpf(-4.7, 4.7, k / 6.0) + 0.02
				var b := lerpf(-4.7, 4.7, (k + 1) / 6.0) - 0.02
				sheet.quad([spot.call(piece[0], a), spot.call(piece[1], a), spot.call(piece[1], b), spot.call(piece[0], b)], up)
	batch.put(sheet.shape(), Transform3D(Basis(), Vector3(0, 0.125, 0)), Color("4a4744"), "paint")


## The mast: a cross of white boards, and two lamps that take turns.
func _mast(batch: MeshBatcher, foot: Vector3, way: Vector3, right: Vector3) -> void:
	var at := Transform3D(Basis.looking_at(way, Vector3.UP), foot + right * 0.35)  # (seen by who comes along `way`: its face is +Z)
	batch.put(CityShapes.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 0.25, 0), Vector3(0, 3.5, 0)]), PackedFloat32Array([0.14, 0.07, 0.06]), 8), at, Color("e9e6dc"), "paint")
	for tilt: float in [-0.7, 0.7]:
		var board := Shapes.rounded_box(Vector3(1.35, 0.19, 0.05), 0.03)
		batch.put(board, at * Transform3D(Basis(Vector3.BACK, tilt), Vector3(0, 3.25, 0.09)), Color("f7f4ea"), "paint")
		for tip: float in [-1.0, 1.0]:
			batch.put(Shapes.rounded_box(Vector3(0.3, 0.2, 0.056), 0.03), at * Transform3D(Basis(Vector3.BACK, tilt), Vector3(0, 3.25, 0.09)) * Transform3D(Basis(), Vector3(tip * 0.54, 0, 0)), Color("c8382f"), "paint")
	batch.put(Shapes.rounded_box(Vector3(1.0, 0.42, 0.1), 0.09), at * Transform3D(Basis(), Vector3(0, 2.45, 0.08)), Color("22262a"), "paint")
	for x: float in [-0.27, 0.27]:
		batch.put(StreetKit.unit("drum"), at * StreetKit.sized(Vector3(0.3, 0.06, 0.3), Vector3(x, 2.45, 0.14), Vector3(90, 0, 0)), Color("5a1613"), "paint")
		var lamp := MeshInstance3D.new()
		lamp.mesh = _lamp_mesh()
		lamp.transform = at * Transform3D(Basis(), Vector3(x, 2.45, 0.18))
		lamp.visibility_range_end = SEEN
		lamp.visible = false
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lamp)
		_lamps.append(lamp)


static var _lit: Mesh

static func _lamp_mesh() -> Mesh:
	if _lit == null:
		var ball := SphereMesh.new()
		ball.radius = 0.15
		ball.height = 0.14
		ball.radial_segments = 12
		ball.rings = 4
		var red := StandardMaterial3D.new()
		red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		red.albedo_color = RED
		ball.material = red
		_lit = ball
	return _lit


## Shut for a train, or open again.
func close(p_shut: bool) -> void:
	if shut == p_shut:
		return
	shut = p_shut
	for boom in _booms:
		boom.lift(not shut)
	for bar in _bars:
		if shut:
			bar.add_to_group(DriverMind.BARRED)
		else:
			bar.remove_from_group(DriverMind.BARRED)
	_time = 0.0
	_rung = 0.0
	for lamp in _lamps:
		lamp.visible = false
	set_process(shut)


func _process(delta: float) -> void:
	_time += delta
	for k in _lamps.size():
		_lamps[k].visible = (int(_time / BLINK) + k) % 2 == 0
	_rung -= delta
	if _rung <= 0.0:
		_rung = RINGS_EVERY
		Audio.play_at("sounds/bell.wav", global_position + Vector3(0, 3, 0), -9.0, 1.35)
