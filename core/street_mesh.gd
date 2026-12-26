extends RefCounted
## The asphalt of a city's streets, all of it one mesh and one draw, whichever way the city is
## laid out (core/city_plan.gd): a strip from corner to corner, what lies between the corners
## where streets meet, and what is cut off the round corners of the pavements. Nothing is
## painted here. The mesh says of every piece what it is, and core/road.gdshader paints it:
## lines, crossings, arrows, bays, lanes for bicycles.
##
## UV      of a strip: metres from its middle (to the right on the way to its far end), and how
##         far that is to its kerb. Where streets meet: metres from the middle of the street
##         that runs north to south, and of the one that runs west to east.
## UV2     of a strip: metres along it, and how long it is. Where streets meet: half the width
##         of the one street and of the other.
## COLOR   (a byte each) what it is, one of the three below; what is along its two kerbs, the
##         left in the low four bits, or how a meeting is laid; its own dice; and what its near
##         end is like, in the low four bits, and its far one (STOPS...), or which ways lead
##         away from a meeting (WAYS).

const CityPlan := preload("res://core/city_plan.gd")

## What a piece is.
const PLAIN := 0
const STRIP := 1
const MEETING := 2
## What is along a kerb: both at once in a wide street.
const BAYS := 1
const BIKES := 2
## At the end of a strip: a line to stop at with a crossing behind it, and which ways one may go
## on from there.
const STOPS := 1
const ONWARD := 2
const LEFT := 4
const RIGHT := 8
## How a meeting of streets is laid: worn asphalt, slabs of concrete, a yellow net nobody may
## stand on, or a picture painted all over it.
const MEETINGS := {"asphalt": 0, "slabs": 1, "net": 2, "mural": 3}
## The ways away from one: east, west, south, north.
const WAYS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

## From this width on (m) a street has room for bays and a lane for bicycles on both sides.
const WIDE := 16.0
## A bay is this long, begins this far (both ends together) from the corners, and a car stands
## in it with its middle this far from the kerb (m). (core/road.gdshader paints them.)
const BAY := 6.0
const BAYS_KEEP_OFF := 16.0
const TO_KERB := 1.05
const TO_KERB_NARROW := 0.98
## How much is cut off the corner of a pavement (m).
const CUT := 2.8
## What a city's "streets" says, where it does not: how often each kind of kerb and meeting.
const KERBS := {"bays": 4, "bays_bikes": 3, "bikes": 2, "bare": 1}
const LAID := {"asphalt": 6, "slabs": 3}

var _plan: CityPlan
var _cfg: Dictionary
var _dice := RandomNumberGenerator.new()
var _v := PackedVector3Array()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _color := PackedColorArray()


## cfg: the region's "city" (its "streets": {"kerbs": how often each of KERBS, "meetings": of
## MEETINGS, "districts": {id: the same for the meetings of a district}}).
static func of(plan: CityPlan, cfg: Dictionary) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.name = "Streets"
	out.mesh = load("res://core/street_mesh.gd").new()._made(plan, cfg)
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


func _made(plan: CityPlan, cfg: Dictionary) -> ArrayMesh:
	_plan = plan
	_cfg = cfg.get("streets", {})
	var corners := {}  # node -> the points round it
	for one: Array in plan.streets():
		_street(one[0], one[1], corners)
	for line: Vector2i in corners:
		_meeting(line, corners[line])
	if not plan.streamed:
		_ways_out()
	for x in range(plan.first.x, plan.first.x + plan.across):
		for z in range(plan.first.y, plan.first.y + plan.down):
			if plan.block_of(Vector2i(x, z)) == Vector2i(x, z):
				_corners(plan.quad(Vector2i(x, z)))
	var n := PackedVector3Array()
	n.resize(_v.size())
	n.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	arrays[Mesh.ARRAY_COLOR] = _color
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, Materials.street_material())
	return mesh


# --- A street from one corner to the next --------------------------------------------------------

func _street(from: Vector2i, upright: bool, corners: Dictionary) -> void:
	var to := from + (Vector2i(0, 1) if upright else Vector2i(1, 0))
	var a := _plan.node(from)
	var b := _plan.node(to)
	var dir := (b - a).normalized()
	var half := _plan.width(from, upright) * 0.5
	var own := _dice_of(from, upright, _dice)
	var kerbs := kerbs_of(_cfg, half * 2.0, _dice)
	a += dir * _plan.mouth(from, to)
	b -= dir * _plan.mouth(to, from)
	# (People cross at its near end whatever it meets there: CityPlan.crossing.)
	_strip(a, b, half, kerbs, _end(from, -dir, to) | STOPS | _end(to, dir, from) << 4, own)
	var side := Vector2(-dir.y, dir.x) * half
	for end: Array in [[from, a], [to, b]]:
		if not corners.has(end[0]):
			corners[end[0]] = PackedVector2Array()
		corners[end[0]].append_array([end[1] - side, end[1] + side])


## The bays where a parked car is in nobody's way: where the middle of one stands and which way
## it faces. Those of the wide streets, and those of the narrow ones too where the region says
## who parks in them ("city.streets.parked"): everyone drives nearer the middle there, or a bus
## would not get by (Lanes.PAST_PARKED).
static func bays(plan: CityPlan, cfg: Dictionary, drives: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var dice := RandomNumberGenerator.new()
	var streets: Dictionary = cfg.get("streets", {})
	for one: Array in plan.streets():
		var from: Vector2i = one[0]
		var wide := plan.width(from, one[1])
		if wide < WIDE and not streets.has("parked"):
			continue
		_dice_of(from, one[1], dice)
		var kerbs := kerbs_of(streets, wide, dice)
		if kerbs == 0:
			continue
		var to_kerb := TO_KERB if wide >= WIDE else TO_KERB_NARROW
		var to := from + (Vector2i(0, 1) if one[1] else Vector2i(1, 0))
		var a := plan.node(from)
		var dir := (plan.node(to) - a).normalized()
		var long := a.distance_to(plan.node(to)) - plan.mouth(from, to) - plan.mouth(to, from)
		var many := floori((long - BAYS_KEEP_OFF) / BAY)
		for side: float in [1.0, -1.0]:
			if ((kerbs >> 4 if side > 0.0 else kerbs) & BAYS) == 0:
				continue
			var way := dir * side * drives
			for k in many:
				var at := a + dir * (plan.mouth(from, to) + (long - many * BAY) * 0.5 + (k + 0.5) * BAY) + Vector2(-dir.y, dir.x) * side * (wide * 0.5 - to_kerb)
				out.append(Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)), Vector3(at.x, 0, at.y)))
	return out


## The dice of one street, for what is painted on it. Returns a number of its own (0 to 255).
static func _dice_of(from: Vector2i, upright: bool, dice: RandomNumberGenerator) -> int:
	dice.seed = hash([from, upright, "street"])
	return dice.randi() & 255


## What is along the two kerbs of a street this wide.
static func kerbs_of(streets: Dictionary, wide: float, dice: RandomNumberGenerator) -> int:
	if wide >= WIDE:
		return (BAYS | BIKES) * 17
	match _drawn(streets.get("kerbs", KERBS), dice):
		"bays":
			return BAYS * 17
		"bikes":
			return BIKES * 17
		"bays_bikes":
			return BAYS | BIKES << 4 if dice.randf() < 0.5 else BIKES | BAYS << 4
	return 0


## One of the keys, each as often as its number says.
static func _drawn(shares: Dictionary, dice: RandomNumberGenerator) -> String:
	var all := 0.0
	for key: String in shares:
		all += float(shares[key])
	var at := dice.randf() * all
	for key: String in shares:
		at -= float(shares[key])
		if at < 0.0:
			return key
	return String(shares.keys()[0])


## What someone who comes to a corner this way finds there, having left another.
func _end(at: Vector2i, way: Vector2, left: Vector2i) -> int:
	var others := _plan.next_to(at)
	var out := STOPS if others.size() > 2 else 0
	for other in others:
		if other == left:
			continue
		var next := (_plan.node(other) - _plan.node(at)).normalized()
		var right := next.dot(Vector2(-way.y, way.x))
		out |= ONWARD if absf(right) < 0.6 else (RIGHT if right > 0.0 else LEFT)
	return out


func _strip(a: Vector2, b: Vector2, half: float, kerbs: int, ends: int, own: int) -> void:
	var dir := (b - a).normalized()
	var side := Vector2(-dir.y, dir.x) * half
	var long := a.distance_to(b)
	var points := PackedVector2Array([a - side, b - side, b + side, a + side])
	var code := Color8(STRIP, kerbs, own, ends)
	for k: int in [0, 1, 2, 0, 2, 3]:
		_v.append(Vector3(points[k].x, 0, points[k].y))
		_uv.append(Vector2(-half if k < 2 else half, half))
		_uv2.append(Vector2(long if k in [1, 2] else 0.0, long))
		_color.append(code)


# --- Where streets meet ---------------------------------------------------------------------------

func _meeting(line: Vector2i, points: PackedVector2Array) -> void:
	var here := _plan.node(line)
	var ways := _plan.next_to(line)
	if ways.size() == 2 and ways[0].x != ways[1].x and ways[0].y != ways[1].y:
		# (The outer corner of a bend.)
		points.append(here - (_plan.node(ways[0]) - here).normalized() * _plan.mouth(line, ways[1]) - (_plan.node(ways[1]) - here).normalized() * _plan.mouth(line, ways[0]))
	var hull := Geometry2D.convex_hull(points)
	# How the two streets run that cross here: straight through the middle of what there is of each.
	var runs := [Vector2.ZERO, Vector2.ZERO]  # [north to south, west to east]
	var halves := Vector2(_plan.width(line, true), _plan.width(line, false)) * 0.5
	var there := 0
	for k in 4:
		if ways.has(line + WAYS[k]):
			there |= 1 << k
			var way := (_plan.node(line + WAYS[k]) - here).normalized()
			runs[1 if k < 2 else 0] += way if k % 2 == 0 else -way
	var down: Vector2 = runs[0].normalized() if runs[0] != Vector2.ZERO else Vector2(-runs[1].y, runs[1].x).normalized()
	var along: Vector2 = runs[1].normalized() if runs[1] != Vector2.ZERO else Vector2(down.y, -down.x)
	_dice.seed = hash([line, "meeting"])
	var own := _dice.randi() & 255
	var laid := _laid(line, halves, ways.size())
	for k in range(2, hull.size() - 1):
		_triangle([hull[0], hull[k - 1], hull[k]], Color8(MEETING, laid, own, there), func(p: Vector2) -> Array:
			return [Vector2(down.cross(p - here) * -1.0, along.cross(p - here)), halves])


## How it is laid: where two wide streets cross, always a net.
func _laid(line: Vector2i, halves: Vector2, ways: int) -> int:
	if ways < 3:
		return MEETINGS["asphalt"]
	if minf(halves.x, halves.y) * 2.0 >= WIDE:
		return MEETINGS["net"]
	var shares: Dictionary = _cfg.get("meetings", LAID)
	var theirs: Dictionary = _cfg.get("districts", {})
	var here := _plan.district(_plan.block_of(line))
	if theirs.has(here):
		shares = theirs[here]
	return MEETINGS[_drawn(shares, _dice)]


## A plain city goes on past its last corners, between the houses round it: a stretch of street
## to every side, up to where the city ends.
func _ways_out() -> void:
	var city := _plan.bounds()
	for x in range(_plan.first.x, _plan.first.x + _plan.across + 1):
		for z in range(_plan.first.y, _plan.first.y + _plan.down + 1):
			var from := Vector2i(x, z)
			for upright: bool in [true, false]:
				var one := from + (Vector2i(-1, 0) if upright else Vector2i(0, -1))
				if not _plan.has_cell(one) or not _plan.has_cell(from) or _plan.has_street(from, upright):
					continue
				var to := from + (Vector2i(0, 1) if upright else Vector2i(1, 0))
				var a := _plan.node(from)
				var b := _plan.node(to)
				var dir := (b - a).normalized()
				var half := _plan.width(from, upright) * 0.5
				if not _plan.next_to(from).is_empty():
					a += dir * half
				if not _plan.next_to(to).is_empty():
					b -= dir * half
				a = a.clamp(city.position, city.end)
				b = b.clamp(city.position, city.end)
				if a.distance_to(b) > 1.0:
					_strip(a, b, half, 0, 0, 128)


# --- The rest -------------------------------------------------------------------------------------

## Under what is cut off the corners of a pavement.
func _corners(q: PackedVector2Array) -> void:
	for k in 4:
		var at := q[k]
		_triangle([at, at + (q[(k + 1) % 4] - at).normalized() * CUT, at + (q[(k + 3) % 4] - at).normalized() * CUT],
			Color8(PLAIN, 0, 128, 0), func(_p: Vector2) -> Array: return [Vector2(100, 0), Vector2.ZERO])


## Three points on the ground, whichever way round, seen from above. at: the UV and UV2 of one.
func _triangle(p: Array[Vector2], code: Color, at: Callable) -> void:
	var order := [0, 1, 2] if (p[1] - p[0]).cross(p[2] - p[0]) > 0.0 else [0, 2, 1]
	for k: int in order:
		var both: Array = at.call(p[k])
		_v.append(Vector3(p[k].x, 0, p[k].y))
		_uv.append(both[0])
		_uv2.append(both[1])
		_color.append(code)
