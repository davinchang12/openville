extends RefCounted
## Where the camera may be among trees (core/camera_rig.gd). A trunk that stands where it would be it
## slides round, to one side, and begins to before it is there; under a crown it comes down and a
## little closer, and goes up again slowly, so that in a wood it stays under the leaves instead
## of bobbing at every tree. A trunk between it and you does not move it: they are thin, and gone
## at the next step. A bush it would stand in draws in its leaves.

const Trunks := preload("res://core/trunks.gd")

## What stands near is asked this often (s), so much further than a trunk or a bush matters (m).
const LOOK := 0.1
const BEYOND := 4.0
## From the bark to the camera at least (m), and how far before a trunk it begins to give way
## (m, and so many seconds of its way).
const ROOM := 0.35
const BEGINS := 1.4
const BEGINS_FOR := 0.3
const SLIDES := 12.0
## So far under the leaves (m). It looks so far ahead for the next crown (s), comes down and goes
## up again so fast (a second's share), and up only after a wait (s).
const UNDER := 0.3
const AHEAD := [0.0, 0.25, 0.5]
const DOWN := 9.0
const FASTEST := 8.0  # (and down never faster than this, m/s)
const UP := 1.4
const WAIT := 0.4
## No lower than this from where it turns about you (m), and no nearer than this share.
const LOWEST := -0.3
const NEAREST := 0.7
## All of that much nearer once it had to come down so far (m).
const CLOSER_OVER := 2.0
## A bush is drawn in when the camera is this near its leaves (m), and all in this much nearer.
const DRAWS_IN := 1.1
const DRAWN_IN := 0.9

## How far it is moved now, along the ground, and how high over the arm's beginning it may be.
var aside := Vector2.ZERO
var lid := INF

var _look := 0.0
var _free := 0.0
var _was := Vector2.INF
var _going := Vector2.ZERO  # how it moves (m/s)
var _way := Vector2.DOWN  # and which way it moved last
var _trunks := PackedFloat32Array()  # x, z, how thick
var _crowns := PackedFloat32Array()  # x, z, how wide, where it begins
var _bushes: Array[Array] = []  # [tile, cell, index]
var _sides := {}  # trunk -> on which side of it the camera goes by
var _drawn_in := {}  # [tile, cell, index] -> how much


func forget(terrain: Node) -> void:
	_was = Vector2.INF
	_going = Vector2.ZERO
	_sides.clear()
	_look = 0.0
	aside = Vector2.ZERO
	lid = INF
	_draw_in(terrain, Vector3.INF)


## `from`: where the arm begins; `at`: where the camera would be; `rises`: how high it wants to be
## over where the arm begins.
func update(terrain: Node, from: Vector3, at: Vector3, rises: float, delta: float, at_once: bool) -> void:
	var here := Vector2(at.x, at.z)
	if at_once or _was == Vector2.INF or here.distance_to(_was) > 4.0:
		at_once = true
		_going = Vector2.ZERO
		_sides.clear()
		_look = 0.0
	elif delta > 0.0:
		_going = _going.lerp((here - _was) / delta, 1.0 - exp(-10.0 * delta))
	_was = here
	if _going.length() > 0.3:
		_way = _going.normalized()
	_look -= delta
	if _look <= 0.0:
		_look = LOOK
		_ask(at)
	_slide(here, delta, at_once)
	_come_down(from, here, rises, delta, at_once)
	_draw_in(terrain, at)


## How long the arm is, and how it is tilted, so that the camera is under the lid: [long, tilt].
func under(long: float, tilt: float) -> Vector2:
	var rises := -sin(tilt) * long
	if rises <= lid:
		return Vector2(long, tilt)
	var shorter := long * lerpf(1.0, NEAREST, clampf((rises - lid) / CLOSER_OVER, 0.0, 1.0))
	return Vector2(shorter, maxf(tilt, -asin(clampf(lid / shorter, -1.0, 1.0))))


func _ask(at: Vector3) -> void:
	_trunks.clear()
	_crowns.clear()
	_bushes.clear()
	var ahead := at + Vector3(_going.x, 0.0, _going.y) * LOOK
	for one: Array in Trunks.cells(ahead, BEYOND + 5.0 + minf(_going.length() * AHEAD[-1], 10.0)):
		var all: PackedFloat32Array = one[0].standing[one[1]]
		for i in range(0, all.size(), Trunks.PLANT):
			var big := all[i + 3]
			if big <= 0.0:
				continue
			var kind: RefCounted = one[0].kind_of(int(all[i + 6]))
			var foot := all[i + 2]
			var tall := big * all[i + 4]
			if kind.gives.x > 0.0:
				_bushes.append([one[0], one[1], i])
				continue
			if kind.solid.x > 0.0 and kind.lies == Vector2.ZERO and at.y < foot + kind.solid.y * tall + ROOM + 1.0:
				_trunks.append_array([all[i], all[i + 1], kind.solid.x * big])
			if kind.under.x > 0.6 and at.y < foot + tall * 9.0:
				_crowns.append_array([all[i], all[i + 1], kind.under.x * big, foot + kind.under.y * tall])


func _slide(here: Vector2, delta: float, at_once: bool) -> void:
	var want := Vector2.ZERO
	var begins := BEGINS + _going.length() * BEGINS_FOR
	var across := _way.orthogonal()
	var by := {}
	for i in range(0, _trunks.size(), 3):
		var middle := Vector2(_trunks[i], _trunks[i + 1])
		var room := _trunks[i + 2] + ROOM
		var off: Vector2 = here - middle
		var along := absf(off.dot(_way))
		var beside := off.dot(across)
		if along > room + begins or absf(beside) > room + 0.3:
			continue
		var side: float = _sides.get(middle, signf(beside) if beside != 0.0 else 1.0)
		by[middle] = side
		if beside * side < room:
			want += across * side * (room - beside * side) * (1.0 - smoothstep(room * 0.8, room + begins, along))
	_sides = by
	aside = want if at_once else aside.lerp(want, 1.0 - exp(-(SLIDES + _going.length()) * delta))
	# (However that came out: never in the wood itself.)
	for i in range(0, _trunks.size(), 3):
		var off: Vector2 = here + aside - Vector2(_trunks[i], _trunks[i + 1])
		var least := _trunks[i + 2] + ROOM * 0.5
		if off.length() < least:
			aside += (off.normalized() if off.length() > 0.01 else across) * (least - off.length())


func _come_down(from: Vector3, here: Vector2, rises: float, delta: float, at_once: bool) -> void:
	var most := maxf(rises, LOWEST)
	var least := most
	for i in range(0, _crowns.size(), 4):
		var wide := _crowns[i + 2]
		for later: float in AHEAD:
			var off: float = (here + _going * later).distance_to(Vector2(_crowns[i], _crowns[i + 1]))
			var out := (off - wide * 0.9) / (wide * 0.35 + 0.3)
			if out < 1.0:
				least = minf(least, _crowns[i + 3] - UNDER - from.y + maxf(out, 0.0) * 4.0)
	least = maxf(least, LOWEST)
	var now := minf(lid, most)
	if at_once:
		lid = least
	elif least < now:
		_free = 0.0
		lid = maxf(lerpf(now, least, 1.0 - exp(-DOWN * delta)), now - FASTEST * delta)
	else:
		_free += delta
		lid = now if _free < WAIT else lerpf(now, least, 1.0 - exp(-UP * delta))
	if least >= most and most - lid < 0.02:
		lid = INF


## The bushes and saplings it stands in, or nearly.
func _draw_in(terrain: Node, at: Vector3) -> void:
	var now := {}
	if at != Vector3.INF:
		for one in _bushes:
			var all: PackedFloat32Array = one[0].standing[one[1]]
			var i: int = one[2]
			var big := all[i + 3]
			var kind: RefCounted = one[0].kind_of(int(all[i + 6]))
			if big <= 0.0 or at.y > all[i + 2] + big * 4.5:
				continue
			var off: float = Vector2(at.x - all[i], at.z - all[i + 1]).length() - kind.under.x * big
			var much := snappedf(1.0 - smoothstep(DRAWS_IN - DRAWN_IN, DRAWS_IN, off), 0.05)
			if much > 0.0:
				now[one] = much
	for one: Array in _drawn_in:
		if not now.has(one) and terrain:
			terrain.draw_in(one[0], one[1], one[2], 0.0)
	for one: Array in now:
		if terrain and now[one] != _drawn_in.get(one, 0.0):
			terrain.draw_in(one[0], one[1], one[2], now[one])
	_drawn_in = now
