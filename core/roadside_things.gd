extends RefCounted
## What people have put beside a country road: a lay-by with a bench, a stall that sells what
## the farm has, a gate into a field, the mouth of a culvert, bales, a stone that counts the
## kilometres. Where each comes is core/roadside.gd's; here is what they look like.
##
## A thing stands in a frame of its own: 0 is on the road's edge, x along the road, +z away
## from it. All of a piece of road is one mesh with the rail and the poles there.

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const StreetKit := preload("res://core/street_kit.gd")
const Pieces := preload("res://core/city_pieces.gd")
const Yard := preload("res://core/yard.gd")

const WOOD := Color("8c7861")
const DARK_WOOD := Color("665544")
const STONE := Color("a7a194")
const STRAW := Color("cdb26a")
const LEAF := Color("2f6b4a")
const PALE := Color("ede7d8")
## What a stall sells: its board, and which of the city's stripes and fruit it has.
const SELLS := [["HONEY", 2], ["MELONS", 1], ["EGGS", 0], ["CORN", 2], ["ORANGES", 0]]
## How far to either side of its middle each reaches along the road, and how deep it is (m).
const ROOM := {"lay_by": Vector2(12.0, 5.7), "stall": Vector2(7.0, 5.0), "bales": Vector2(11.0, 19.0), "trail": Vector2(2.2, 2.0), "stone": Vector2(1.0, 1.6), "culvert": Vector2(2.0, 5.6)}

var batch: MeshBatcher
var body: StaticBody3D
var gen: RefCounted
var frame := Transform3D()
var dice := RandomNumberGenerator.new()
var _bare := PackedVector3Array()
var _leans := PackedVector3Array()
var _tones := PackedColorArray()


func _init(p_gen: RefCounted, p_batch: MeshBatcher, p_body: StaticBody3D) -> void:
	gen = p_gen
	batch = p_batch
	body = p_body


## Where the ground is drawn there, in the frame.
func _ground(x: float, z: float) -> float:
	return Yard._as_drawn(gen, frame * Vector3(x, 0, z)) - frame.origin.y


func _stand(x: float, z: float, turn := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, turn), Vector3(x, _ground(x, z), z))


func _put(shape: Array, at: Transform3D, color: Color, kind := "wood") -> void:
	batch.put(shape, frame * at, color, kind)


func _solid(size: Vector3, at: Transform3D) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = frame * at
	body.add_child(shape)


## A post with its top rounded off.
func _post(at: Transform3D, high: float, thick := 0.09, color := WOOD) -> void:
	_put(CityShapes.keep(["country post", high, thick], func() -> Array:
		return CityShapes.tube(PackedVector3Array([Vector3(0, -0.3, 0), Vector3(0, high - thick * 0.6, 0), Vector3(0, high, 0)]), PackedFloat32Array([thick, thick * 0.92, thick * 0.45]), 7, true)), at, color)


## A plank with its corners off, lying along x.
static func _plank(long: float, wide: float, thick: float) -> Array:
	return CityShapes.keep(["country plank", long, wide, thick], func() -> Array:
		var r := minf(wide * 0.3, 0.05)
		return CityShapes.extrude(CityShapes.plan(long, wide, [r, r, r, r], 2), -thick * 0.5, thick * 0.5, true, true))


## Ground that wheels and feet have laid bare, as drawn over a sheet of `long` by 4: lies(u, v),
## each 0 to 1, says where on the ground it is (x, z). It lies as the land does, and runs out into
## the grass at its last row (at its first as well, if `both`) and, if it `ends`, at its far end.
func _worn(long: int, lies: Callable, both := false, ends := false, pale := 1.0) -> void:
	const DOWN := 4
	var rows: Array[PackedVector3Array] = []
	var tones: Array[PackedColorArray] = []
	for i in long + 1:
		var row := PackedVector3Array()
		var tone := PackedColorArray()
		var goes_on := 1.0 - smoothstep(0.6, 1.0, float(i) / long) if ends else 1.0
		for k in DOWN + 1:
			var at: Vector2 = lies.call(float(i) / long, float(k) / DOWN)
			var inside := mini(DOWN - k, k if both else DOWN)
			row.append(frame * Vector3(at.x, _ground(at.x, at.y) + 0.045, at.y))
			tone.append(Color(pale - 0.12 * dice.randf(), 0, 0, minf(inside * 0.6, 1.0) * goes_on))
		rows.append(row)
		tones.append(tone)
	# (It has its light as the slope under it has.)
	var leans: Array[PackedVector3Array] = []
	for i in long + 1:
		var lean := PackedVector3Array()
		for k in DOWN + 1:
			var on := rows[mini(i + 1, long)][k] - rows[maxi(i - 1, 0)][k]
			var out := rows[i][mini(k + 1, DOWN)] - rows[i][maxi(k - 1, 0)]
			var up := on.cross(out)
			up *= signf(up.y)
			lean.append(up.normalized() if up.length() > 0.01 else Vector3.UP)
		leans.append(lean)
	for i in long:
		for k in DOWN:
			for one: Vector2i in [Vector2i(i, k), Vector2i(i + 1, k + 1), Vector2i(i, k + 1), Vector2i(i, k), Vector2i(i + 1, k), Vector2i(i + 1, k + 1)]:
				_bare.append(rows[one.x][one.y])
				_leans.append(leans[one.x][one.y])
				_tones.append(tones[one.x][one.y])


## All of that there is so far, to be drawn over the land; null if there is none.
func worn_ground() -> MeshInstance3D:
	if _bare.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _bare
	arrays[Mesh.ARRAY_NORMAL] = _leans
	arrays[Mesh.ARRAY_COLOR] = _tones
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, Materials.track_material())
	var out := MeshInstance3D.new()
	out.name = "Worn"
	out.mesh = mesh
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## Beside the road, `half` to either side and `deep` in the middle, going in as gently as cars do.
## (Its edge is lost among the grass, so it reaches a little further than that.)
func _pulled_in(half: float, deep: float) -> void:
	_worn(roundi(half * 1.4), func(u: float, v: float) -> Vector2:
		var x := lerpf(-half, half, u)
		return Vector2(x, lerpf(-0.3, (deep + 0.6) * smoothstep(0.0, 0.62, 1.0 - absf(x) / half), v)))


# --- One of each ---------------------------------------------------------------------------

## Room for two cars, a table under the open sky and a board with the map of the island. (Its
## bench and its bin are things of their own, core/roadside.gd: they give way, and one sits on
## the one.)
func lay_by() -> void:
	_pulled_in(12.0, 4.6)
	# Where they stop: stones that say so far and no further.
	for k in 5:
		var x := -5.4 + k * 1.9 + dice.randf_range(-0.3, 0.3)
		_boulder(x, 4.55 + dice.randf_range(-0.1, 0.1), dice.randf_range(0.34, 0.5))
	_table(_stand(6.4, 5.1, dice.randf_range(-0.2, 0.2)))
	_map(_stand(-8.2, 4.7, dice.randf_range(-0.12, 0.12)))


func _boulder(x: float, z: float, wide: float) -> void:
	var at := _stand(x, z, dice.randf() * TAU)
	_put(StreetKit.unit("bush"), at * StreetKit.sized(Vector3(wide * 1.25, wide * 0.85, wide), Vector3(0, wide * 0.16, 0)), STONE.darkened(dice.randf() * 0.15), "paint")
	_solid(Vector3(wide, wide * 1.1, wide), at * Transform3D(Basis(), Vector3(0, wide * 0.4, 0)))


func _table(at: Transform3D) -> void:
	for k in 4:
		_put(_plank(1.8, 0.17, 0.045), at * Transform3D(Basis(), Vector3(0, 0.74, (k - 1.5) * 0.19)), WOOD.darkened(0.06 * (k % 2)))
	for side: float in [-1.0, 1.0]:
		_put(_plank(1.8, 0.26, 0.045), at * Transform3D(Basis(), Vector3(0, 0.44, side * 0.68)), WOOD.darkened(0.04))
		_put(CityShapes.keep(["table's legs"], func() -> Array:
			return StreetKit.joined([
				[CityShapes.tube(PackedVector3Array([Vector3(0, -0.1, -0.62), Vector3(0, 0.72, -0.2)]), PackedFloat32Array([0.045]), 5), Transform3D(), DARK_WOOD],
				[CityShapes.tube(PackedVector3Array([Vector3(0, -0.1, 0.62), Vector3(0, 0.72, 0.2)]), PackedFloat32Array([0.045]), 5), Transform3D(), DARK_WOOD],
				[CityShapes.tube(PackedVector3Array([Vector3(0, 0.4, -0.76), Vector3(0, 0.4, 0.76)]), PackedFloat32Array([0.04]), 5), Transform3D(), DARK_WOOD]])),
			at * Transform3D(Basis(), Vector3(side * 0.62, 0, 0)), Color.WHITE)
	_solid(Vector3(1.8, 0.78, 1.5), at * Transform3D(Basis(), Vector3(0, 0.39, 0)))


## The island on a board under a small roof: green in blue, with the roads on it.
func _map(at: Transform3D) -> void:
	for x: float in [-0.78, 0.78]:
		_post(at * Transform3D(Basis(), Vector3(x, 0, 0)), 2.15)
	var upright := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 1.32, 0))
	_put(_plank(1.62, 1.06, 0.05), at * upright, DARK_WOOD)
	_put(_plank(1.46, 0.9, 0.02), at * Transform3D(Basis(), Vector3(0, 0, -0.035)) * upright, Color("9cc4cc"), "paint")
	_put(CityShapes.keep(["the island on a map"], func() -> Array:
		var points := PackedVector2Array()
		var out := PackedVector2Array()
		for k in 14:
			var way := Vector2.from_angle(TAU * k / 14.0)
			points.append(way * Vector2(0.52, 0.33) * (1.0 + 0.16 * sin(k * 2.3) + 0.1 * cos(k * 3.7)))
			out.append(way)
		return CityShapes.extrude([points, out], -0.004, 0.004, true, true)), at * Transform3D(Basis(), Vector3(0, 0, -0.05)) * upright, Color("a9b96f"), "paint")
	for road: Array in [[Vector2(-0.4, 0.02), Vector2(0.44, 0.08)], [Vector2(0.05, 0.04), Vector2(-0.12, -0.26)], [Vector2(-0.18, 0.03), Vector2(-0.3, 0.2)]]:
		var a: Vector2 = road[0]
		var b: Vector2 = road[1]
		var line := Transform3D(Basis(Vector3.BACK, (b - a).angle()), Vector3((a.x + b.x) * 0.5, 1.32 + (a.y + b.y) * 0.5, -0.062))
		_put(StreetKit.unit("pane"), at * line * Transform3D(Basis.from_scale(Vector3(a.distance_to(b), 0.022, 1.0)), Vector3.ZERO), PALE, "paint")
	for side: float in [-1.0, 1.0]:
		_put(_plank(2.0, 0.42, 0.04), at * Transform3D(Basis(Vector3.RIGHT, side * 0.55), Vector3(0, 2.17, side * 0.16)), LEAF)
	_solid(Vector3(1.8, 2.2, 0.2), at * Transform3D(Basis(), Vector3(0, 1.1, 0)))


## Somebody's own, with an awning and what grew this week, and the board you see from the road.
func stall() -> void:
	var kit: RefCounted = load("res://core/street_kit.gd")
	var sells: Array = SELLS[dice.randi() % SELLS.size()]
	var which: int = sells[1]
	_pulled_in(7.0, 4.0)
	var at := _stand(1.2, 3.4, dice.randf_range(-0.08, 0.08))
	at.origin.y -= 0.05
	_put(CityShapes.keep(["stall", which], func() -> Array: return Pieces._stall_shape(kit, which)), at, Color.WHITE)
	_put(CityShapes.keep(["stall's fruit", which], func() -> Array: return Pieces._stall_fruit(kit, which)), at, Color.WHITE, "paint")
	_put(CityShapes.keep(["stall's awning", which], func() -> Array: return Pieces._awning(Pieces.STRIPES[which])), at, Color.WHITE, "canvas")
	_solid(Vector3(3.1, 1.2, 1.5), at * Transform3D(Basis(), Vector3(0, 0.6, 0)))
	# Its board leans by the road, a little askew, and says it to both sides.
	for side: float in [-1.0, 1.0]:
		var board := _stand(-3.6, 1.5) * Transform3D(Basis(Vector3.UP, side * (PI * 0.5 - 0.25)), Vector3(-side * 0.13, 0, 0)) * Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(0, 0.5, 0))
		_put(_plank(1.25, 0.86, 0.035), board * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO), PALE, "paint")
		_put(CityShapes.letters(String(sells[0]), 44), board * Transform3D(Basis.from_scale(Vector3.ONE * minf(1.0, 1.08 / CityShapes.letters_wide(String(sells[0]), 44))), Vector3(0, 0.06, -0.024)), Pieces.STRIPES[which].darkened(0.35), "paint")
	# Crates, and a chair for whoever minds it.
	for k in 3:
		_put(_plank(0.56, 0.4, 0.3), at * Transform3D(Basis(Vector3.UP, 0.2 * k), Vector3(2.1 + 0.1 * (k % 2), 0.16 + 0.31 * (k / 2), -0.3 + 0.52 * (k % 2))), WOOD.lightened(0.08 * k))


## Where a path begins: a post that points to the towns, and a log to sit on. There is
## room for it in a wood as well.
func trail() -> void:
	var post := _stand(-1.3, 1.7, dice.randf_range(-0.12, 0.12))
	_post(post, 2.05, 0.1, DARK_WOOD)
	_solid(Vector3(0.24, 2.0, 0.24), post * Transform3D(Basis(), Vector3(0, 1.0, 0)))
	# A finger for the nearest town either way, and none where there is no town.
	var fingers: Array[Dictionary] = []
	for goes: float in [1.0, -1.0]:
		var nearest := {"off": INF}
		for town: Dictionary in gen.roads.settlements:
			var there := frame.affine_inverse() * Vector3(town["center"].x, frame.origin.y, town["center"].y)
			if there.x * goes > 0.0 and there.length() < nearest["off"]:
				nearest = {"off": there.length(), "goes": goes, "name": String(town["name"]).to_upper()}
		if nearest.has("name"):
			fingers.append(nearest)
	fingers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["off"] < b["off"])
	var upright := Basis(Vector3.RIGHT, -PI * 0.5)
	for n in fingers.size():
		var goes: float = fingers[n]["goes"]
		var text: String = fingers[n]["name"]
		var finger := CityShapes.letters_wide(text, 20) + 0.34
		var at := post * Transform3D(Basis(Vector3.UP, dice.randf_range(-0.2, 0.2)), Vector3(0, 1.78 - 0.32 * n, -0.1))
		_put(CityShapes.keep(["finger", snappedf(finger, 0.01), goes], func() -> Array:
			var points := PackedVector2Array()
			var out := PackedVector2Array()
			for p: Vector2 in [Vector2(-0.12, -0.09), Vector2(finger - 0.12, -0.09), Vector2(finger, 0.0), Vector2(finger - 0.12, 0.09), Vector2(-0.12, 0.09)]:
				points.append(p * Vector2(goes, 1))
				out.append((p - Vector2(finger * 0.5, 0)).normalized() * Vector2(goes, 1))
			if goes < 0.0:
				points.reverse()
				out.reverse()
			return CityShapes.extrude([points, out], -0.018, 0.018, true, true)), at * Transform3D(upright, Vector3.ZERO), WOOD.lightened(0.12))
		_put(CityShapes.letters(text, 20), at * Transform3D(Basis(), Vector3(goes * (finger * 0.5 - 0.1), 0, -0.024)), PALE, "paint")
	var log_ := _stand(0.75, 1.65, dice.randf_range(-0.15, 0.15))
	var lies := log_ * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, 0.27, 0))
	# It tapers and bulges, with the stump of a branch, and was sawn by hand: neither end is round.
	_put(CityShapes.keep(["a log"], func() -> Array: return CityShapes.tube(PackedVector3Array([Vector3(0, -0.95, 0), Vector3(0.015, -0.7, 0), Vector3(0.03, -0.15, 0.02), Vector3(0.0, 0.4, 0.03), Vector3(-0.02, 0.95, 0)]), PackedFloat32Array([0.29, 0.25, 0.225, 0.235, 0.185]), 11)), lies, DARK_WOOD)
	_put(CityShapes.keep(["a log's branch"], func() -> Array: return CityShapes.tube(PackedVector3Array([Vector3(0.1, 0.3, 0), Vector3(0.33, 0.42, -0.05)]), PackedFloat32Array([0.075, 0.05]), 6, true)), lies, DARK_WOOD.lightened(0.06))
	for end: float in [-1.0, 1.0]:
		_put(CityShapes.keep(["a log's end", end], func() -> Array:
			var sawn := CityShapes.circle(1.0, 11)
			var points: PackedVector2Array = sawn[0]
			for k in points.size():
				points[k] *= (0.555 if end < 0.0 else 0.35) * (1.0 + 0.06 * sin(k * 2.6 + end))
			return CityShapes.extrude([points, sawn[1]], 0.94 * end - 0.025, 0.94 * end + 0.025, true, true)), lies * Transform3D(Basis(Vector3.BACK, 0.05 * end), Vector3.ZERO), STRAW.lerp(WOOD, 0.45))
	_solid(Vector3(1.9, 0.5, 0.46), log_ * Transform3D(Basis(), Vector3(0, 0.25, 0)))


## Into a field, between the two ends of its fence, `half` to either side: the gate stands open.
func gate(half: float, deep: float) -> void:
	# (Wide where they turn in, and two wheels wide where they are through.)
	_worn(9, func(u: float, v: float) -> Vector2:
		var z := lerpf(-0.3, deep + 4.5, u)
		var wide := 1.85 + 2.3 * exp(-maxf(z, 0.0) / 1.5)
		return Vector2(lerpf(wide, -wide, v), z), true, true)
	const OPEN := 1.75
	for side: float in [-1.0, 1.0]:
		var post := _stand(side * OPEN, deep)
		_post(post, 1.45, 0.13, DARK_WOOD)
		_solid(Vector3(0.24, 1.4, 0.24), post * Transform3D(Basis(), Vector3(0, 0.7, 0)))
		# From the post to where the fence begins.
		var wing := half - OPEN
		if wing > 0.4:
			for k in 3:
				var a := Vector3(side * OPEN, _ground(side * OPEN, deep) + 0.44 + k * 0.35, deep)
				var b := Vector3(side * half, _ground(side * half, deep) + 0.44 + k * 0.35, deep)
				var tilt := atan2(b.y - a.y, absf(b.x - a.x)) * side
				_put(_plank(a.distance_to(b), 0.05, 0.12), Transform3D(Basis(Vector3.BACK, tilt), (a + b) * 0.5), WOOD.darkened(0.05 * k))
	# Five bars and a brace, swung into the field.
	var hung := _stand(OPEN, deep) * Transform3D(Basis(Vector3.UP, dice.randf_range(1.0, 1.5)), Vector3(0, 0, 0.1))
	for k in 5:
		_put(_plank(3.2, 0.035, 0.085), hung * Transform3D(Basis(), Vector3(-1.7, 0.3 + k * 0.2 + k * k * 0.006, 0)), WOOD.lightened(0.05 * (k % 2)))
	_put(_plank(3.2, 0.03, 0.08), hung * Transform3D(Basis(Vector3.BACK, 0.27), Vector3(-1.7, 0.72, 0.035)), WOOD.darkened(0.12))
	for x: float in [-0.12, -3.28]:
		_put(_plank(1.05, 0.045, 0.1), hung * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, 0.76, 0)), WOOD.darkened(0.12))


## Where water goes under the road: a wall of stone with a pipe through it at the foot of the
## bank, so far `out`, two lower walls that hold the bank to either side, and what it washed out.
func culvert(out: float) -> void:
	var top := _ground(0.0, out - 0.9) + 0.12
	var foot := _ground(0.0, out + 0.7)
	var tall := snappedf(clampf(top - foot, 0.9, 2.6), 0.2)
	_put(CityShapes.keep(["culvert", tall], func() -> Array:
		return CityShapes.extrude(CityShapes.plan(2.2, 0.42, [0.1, 0.1, 0.1, 0.1], 2), -tall - 0.5, 0.0)), Transform3D(Basis(), Vector3(0, top, out)), STONE, "paint")
	_put(_plank(2.4, 0.56, 0.13), Transform3D(Basis(), Vector3(0, top + 0.03, out)), STONE.lightened(0.1), "paint")
	for side: float in [-1.0, 1.0]:
		var wing := Transform3D(Basis(Vector3.UP, -side * 0.75) * Basis(Vector3.BACK, -side * 0.3), Vector3(side * 1.5, top - 0.32, out + 0.5))
		_put(CityShapes.keep(["culvert's wing", tall], func() -> Array:
			return CityShapes.extrude(CityShapes.plan(1.5, 0.3, [0.1, 0.1, 0.1, 0.1], 2), -tall - 0.3, 0.0)), wing, STONE.darkened(0.06), "paint")
	var pipe := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, foot + 0.36, out + 0.2))
	_put(StreetKit.unit("drum"), pipe * StreetKit.sized(Vector3(0.84, 0.16, 0.84), Vector3.ZERO), STONE.darkened(0.12), "paint")
	_put(StreetKit.unit("drum"), pipe * StreetKit.sized(Vector3(0.62, 0.18, 0.62), Vector3(0, 0.02, 0)), Color("191a18"), "paint")
	_worn(5, func(u: float, v: float) -> Vector2:
		var wide := 0.95 + 0.3 * sin(u * 5.0)
		return Vector2(lerpf(wide, -wide, v) + 0.35 * sin(u * 4.0), out + 0.2 + u * 5.0), true, true, 0.82)
	for k in 5:
		var at := _stand((-1.0 if k % 2 else 1.0) * dice.randf_range(0.45, 0.95), out + 0.9 + k * 0.55, dice.randf() * TAU)
		var wide := dice.randf_range(0.2, 0.42)
		_put(StreetKit.unit("bush"), at * StreetKit.sized(Vector3(wide * 1.25, wide * 0.7, wide), Vector3(0, wide * 0.1, 0)), STONE.darkened(dice.randf() * 0.2), "paint")
	_solid(Vector3(2.4, tall + 0.3, 0.5), Transform3D(Basis(), Vector3(0, top - tall * 0.5, out)))


## Rolled up and left to dry, a few of them, the field they were cut from round them.
func bales() -> void:
	for k in dice.randi_range(3, 5):
		var at := _stand(dice.randf_range(-2.0, 2.0) + (k - 2) * 4.6, dice.randf_range(10.5, 17.0), dice.randf() * TAU)
		var rolled := at * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, 0.68, 0))
		var dry := STRAW.darkened(dice.randf() * 0.12)
		for step: Array in [[1.42, 0.52, 0.0], [1.26, 0.6, 0.06]]:
			_put(CityShapes.keep(["bale", step[0]], func() -> Array: return CityShapes.extrude(CityShapes.circle(step[0], 16), -step[1], step[1], true, true)), rolled, dry.darkened(step[2]))
		_solid(Vector3(1.2, 1.35, 1.3), at * Transform3D(Basis(), Vector3(0, 0.67, 0)))


## So many kilometres from where the road begins.
func stone(kilometres: int) -> void:
	var at := _stand(0.0, 1.15)
	_put(CityShapes.keep(["a stone by the road"], func() -> Array:
		var line := PackedVector2Array([Vector2(-0.2, -0.2)])
		for k in 7:
			line.append(Vector2(-cos(PI * k / 6.0) * 0.2, 0.52 + sin(PI * k / 6.0) * 0.16))
		line.append_array([Vector2(0.2, -0.2), Vector2(-0.2, -0.2)])
		var made := CityShapes.sweep(line, PackedFloat32Array([-0.08, 0.08]))
		return [Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO) * (made[0] as PackedVector3Array), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO) * (made[1] as PackedVector3Array)]), at, PALE, "paint")
	_put(CityShapes.letters(str(kilometres), 34), at * Transform3D(Basis(), Vector3(0, 0.42, -0.085)), Color("2b2d2c"), "paint")
	_solid(Vector3(0.4, 0.68, 0.18), at * Transform3D(Basis(), Vector3(0, 0.34, 0)))
