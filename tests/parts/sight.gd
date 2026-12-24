extends RefCounted
## What the houses round you hide of the city (core/city_sight.gd): nothing you could see is
## left out, and down a street of shops some of what is far off is.

const CityLots := preload("res://core/city_lots.gd")
const CityStream := preload("res://core/city_stream.gd")
const CitySight := preload("res://core/city_sight.gd")
const Buildings := preload("res://core/city_buildings.gd")

## As far as a browser's step builds (m).
const FAR := 95.0

var _t: Node
var _lots: CityLots
var _city: Node3D
var _walled_in := Vector3.ZERO  # of all those places, where the most is hidden


func run(t: Node) -> void:
	_t = t
	t.small_bayport(false)
	_lots = CityLots.new(Content.regions["bayport"]["city"])
	_city = CityStream.new()
	t.add_child(_city)
	_city.setup(_lots)
	_check_hidden()
	_check_stand_ins()
	_city.free()


## Where someone stands in the middle of a street, all over the city.
func _in_the_streets() -> Array[Vector3]:
	var out: Array[Vector3] = [Vector3(80.0, 2.0, 52.5)]  # (among the shops of Lantern Row)
	var streets: Array = _lots.plan.streets()
	for k in range(0, streets.size(), 59):
		var from: Vector2i = streets[k][0]
		var to: Vector2i = from + (Vector2i(0, 1) if streets[k][1] else Vector2i(1, 0))
		var on: Vector2 = _lots.plan.node(from).lerp(_lots.plan.node(to), 0.4)
		out.append(Vector3(on.x, 2.4, on.y))
	return out


func _check_hidden() -> void:
	var sight := CitySight.new(_lots)
	var seen_after_all := {}
	var far_off := 0
	var hidden := 0
	var took := 0
	var passes := 0
	var most := 0
	for eye in _in_the_streets():
		var began := Time.get_ticks_usec()
		while not sight.look(eye, _city._off):
			pass
		var not_seen: Array[int] = []
		for number in _lots.by_number.size():
			var off: float = _city._off(number, eye)
			if off < FAR and off >= CitySight.NEAR:
				far_off += 1
				if sight.hides(number, off):
					not_seen.append(number)
		took += Time.get_ticks_usec() - began
		passes += 1
		hidden += not_seen.size()
		print("COST hidden from %s: %d" % [eye, not_seen.size()])
		if not_seen.size() > most:
			most = not_seen.size()
			_walled_in = eye
		for number in not_seen:
			if _can_be_seen(number, eye):
				seen_after_all[_lots.by_number[number]["at"]] = eye
	print("COST what the houses hide: %.2f ms for a pass, %d of %d blocks from %d to %d m off hidden" % [took / 1000.0 / passes, hidden, far_off, CitySight.NEAR, FAR])
	_t.check(seen_after_all.is_empty(), "no block with a roof or a corner you can see counts as hidden (%s)" % seen_after_all)
	_t.check(most >= 2, "down a street of shops they hide some of what is far off (%d blocks at most)" % most)
	while not sight.look(Vector3(0, 80, 0), _city._off):
		pass
	_t.check(range(_lots.by_number.size()).all(func(number: int) -> bool: return not sight.hides(number, 60.0)), "and nothing from above the roofs")


## Whether there is a clear line to the top of a building's front on a block, at a corner or in
## the middle: past the whole of every other building that stands in between.
func _can_be_seen(number: int, eye: Vector3) -> bool:
	for lot: Dictionary in _lots.by_number[number]["lots"]:
		for side: float in [-0.5, 0.0, 0.5]:
			var at: Vector3 = (lot["at"] as Transform3D) * Vector3(float(lot["w"]) * side, float(lot["tall"]), 0.0)
			if not _stands_between(eye, at, lot):
				return true
	return false


func _stands_between(eye: Vector3, at: Vector3, but: Dictionary) -> bool:
	for block: Vector2i in _lots.plan.blocks_near(Vector2(eye.x + at.x, eye.z + at.z) * 0.5, eye.distance_to(at) * 0.5):
		for lot: Dictionary in _lots.blocks[block]["lots"]:
			if is_same(lot, but):
				continue
			var inward := (lot["at"] as Transform3D).affine_inverse()
			for m: Dictionary in Buildings.masses(lot):
				var size: Vector3 = m["size"]
				var from: Vector3 = m["at"] - Vector3(size.x, 0, size.z) * 0.5
				if m["solid"] and AABB(from, size).intersects_segment(inward * eye, inward * at) != null:
					return true
	return false


## In the city as it stands there: what is hidden is not drawn, comes back when you look
## from somewhere else, and all of it is there where a device can take it.
func _check_stand_ins() -> void:
	var eye := _walled_in
	_city.built_to = FAR
	_city.settle(eye)
	var all: int = _city.built_count()
	_city.only_seen = true
	while not _city._sight.look(eye, _city._off):
		pass
	_city._show_seen()
	var shown := _drawn()
	var alike := true
	for number: int in _city._built:
		alike = alike and (_city._flags.get_pixel(number % 32, number / 32).r > 0.5) == _city._built[number].visible
	_t.check(shown < all and alike, "a block that is hidden is not drawn, and its stand-in is there (%d of %d drawn)" % [shown, all])
	while not _city._sight.look(eye + Vector3.UP * 60.0, _city._off):
		pass
	_city._show_seen()
	var above := _drawn()
	_city.only_seen = false
	_t.check(above == all and _drawn() == all, "from above, or on a device that can take it, all of them are (%d and %d of %d)" % [above, _drawn(), all])


func _drawn() -> int:
	return _city._built.values().filter(func(block: Node3D) -> bool: return block.visible).size()
