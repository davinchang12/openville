extends Control
## Where the shots go, in the middle of the picture, while a weapon is up: four marks as far
## apart as the shots stray, a cross for a moment when one lands on someone, the scope's
## rim when there is a scope, and beside it the rounds left in the magazine and in the
## pockets. Nothing of it is there otherwise, but for two things round the middle that you
## have to know at once: where a hit on you came from, and where a grenade lies.

const Style := preload("res://core/ui_style.gd")
const ThrownWeapon := preload("res://core/thrown_weapon.gd")

const MARK := 7.0
const HIT_SECONDS := 0.18
const DOWN_SECONDS := 0.42
## Where you were hit from: how long it stays (s), how far out (px), how wide (radians).
const HURT_SECONDS := 1.1
const HURT_OUT := 96.0
const HURT_WIDE := 0.5
const MOST_HURTS := 4
## A live grenade this near (m) is marked.
const GRENADE_WITHIN := 13.0
## The rounds stay in sight this long after the last thing that happened to them (s).
const ROUNDS_SECONDS := 1.6
## A scope is what narrows the view below this (degrees).
const SCOPED := 30.0

var gunplay: Node
var _hit := 0.0
var _down := false
var _rounds_time := 0.0
var _count: Label
var _gap := 0.0
## [from where, seconds it is still shown], the latest last.
var _hurts: Array[Array] = []
var _bombs: Array[Node] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count = Style.label("", 17, Style.TEXT, true)
	Style.over_game(_count)
	add_child(_count)
	gunplay.player.hurt_by.connect(func(from: Vector3) -> void:
		# (The same one again: the mark that is there, not another.)
		_hurts = _hurts.filter(func(one: Array) -> bool: return absf(angle_difference(_turned_to(one[0]), _turned_to(from))) > HURT_WIDE * 0.5)
		_hurts.append([from, HURT_SECONDS])
		if _hurts.size() > MOST_HURTS:
			_hurts.pop_front())


## Which way that is from you, as the picture is turned: 0 up (before you), clockwise.
func _turned_to(where: Vector3) -> float:
	var to: Vector3 = where - gunplay.player.global_position
	return angle_difference(atan2(-to.x, -to.z), gunplay.world.camera_rig._camera.global_rotation.y)


## Where the camera looks, seen from here: the middle of the whole picture, not of the part
## of it that a phone's notch leaves for the rest of the hud.
func middle() -> Vector2:
	return get_viewport_rect().size * 0.5 - global_position


func on_fired(by: Node3D, _muzzle: Vector3, hits: Array[Dictionary]) -> void:
	if by != gunplay.player:
		return
	for hit in hits:
		var someone: bool = is_instance_valid(hit["who"]) and (hit["who"].is_in_group("npc") or hit["who"].is_in_group("animal"))
		if someone or hit.get("found", false):
			_down = (_down and _hit > 0.0) or hit.get("fell", false) or (someone and hit["who"].get("state") == "down")
			_hit = DOWN_SECONDS if _down else HIT_SECONDS


func _process(delta: float) -> void:
	_hit = maxf(0.0, _hit - delta)
	var one: RefCounted = gunplay.weapon()
	var shown: bool = gunplay.raised or _hit > 0.0
	_rounds_time = ROUNDS_SECONDS if gunplay.raised or (one and one.reloading > 0.0) else maxf(0.0, _rounds_time - delta)
	_count.visible = one != null and _rounds_time > 0.0 and gunplay.can_aim()
	if _count.visible:
		_count.text = str(gunplay.rounds.get(one.id, 0)) if one.kind() == "thrown" else "%d / %d" % [one.loaded, gunplay.rounds.get(one.ammo(), 0)]
		_count.modulate = Color(1, 1, 1, 0.45 if one.reloading > 0.0 else minf(1.0, _rounds_time * 2.0))
		_count.position = middle() + Vector2(44.0, 30.0)
	if shown:
		var camera: Camera3D = gunplay.world.camera_rig._camera
		var strays: float = one.spread(gunplay.steady) if one and one.is_gun() else 0.0
		_gap = lerpf(_gap, tan(strays) / tan(deg_to_rad(camera.fov * 0.5)) * get_viewport_rect().size.y * 0.5, minf(1.0, 20.0 * delta))
	for mark in _hurts:
		mark[1] -= delta
	_hurts = _hurts.filter(func(mark: Array) -> bool: return mark[1] > 0.0)
	_bombs = get_tree().get_nodes_in_group(ThrownWeapon.LIVE).filter(func(bomb: Node3D) -> bool: return bomb.by != gunplay.player and bomb.global_position.distance_to(gunplay.player.global_position) < GRENADE_WITHIN)
	shown = shown or not _hurts.is_empty() or not _bombs.is_empty()
	if shown or visible:
		visible = shown or _count.visible
		queue_redraw()


func _draw() -> void:
	var at := middle()
	for hurt in _hurts:
		var turn := _turned_to(hurt[0]) - PI * 0.5
		var fades := clampf(hurt[1] / HURT_SECONDS * 1.6, 0.0, 1.0)
		draw_arc(at, HURT_OUT, turn - HURT_WIDE * 0.5, turn + HURT_WIDE * 0.5, 20, Color(0, 0, 0, 0.35 * fades), 11.0, true)
		draw_arc(at, HURT_OUT, turn - HURT_WIDE * 0.46, turn + HURT_WIDE * 0.46, 20, Color(Style.LOSS, 0.9 * fades), 6.0, true)
	for bomb in _bombs:
		if is_instance_valid(bomb):
			_draw_grenade(at + Vector2.UP.rotated(_turned_to(bomb.global_position)) * (HURT_OUT + 26.0), bomb.left())
	if not gunplay.raised and _hit <= 0.0:
		return
	var one: RefCounted = gunplay.weapon()
	var color := Color(1, 1, 1, 0.9)
	if gunplay.world.camera_rig._camera.fov < SCOPED and gunplay.aiming:
		_draw_scope(at)
	elif gunplay.player.vehicle and gunplay.raised and not gunplay.seat.open():
		# (Not that way: the roof, a door, or a pane before something to throw.)
		draw_arc(at, 11.0, 0.0, TAU, 32, Color(0, 0, 0, 0.45), 4.0, true)
		draw_arc(at, 11.0, 0.0, TAU, 32, Color(1, 1, 1, 0.55), 2.0, true)
		draw_line(at + Vector2(-7.5, 7.5), at + Vector2(7.5, -7.5), Color(1, 1, 1, 0.55), 2.0, true)
		return
	elif one and one.is_gun():
		var gap := 3.0 + _gap
		for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(at + way * (gap - 1.0), at + way * (gap + MARK + 1.0), Color(0, 0, 0, 0.45), 4.0, true)
			draw_line(at + way * gap, at + way * (gap + MARK), color, 2.0, true)
	elif one:
		draw_arc(at, 9.0, 0.0, TAU, 32, color, 1.8, true)
	draw_circle(at, 1.6, color, true, -1.0, true)
	if _hit > 0.0:
		# White: it found someone. Red, longer and slower to go: they are down.
		var mark := Color(Style.LOSS if _down else Color.WHITE, minf(1.0, _hit / HIT_SECONDS))
		var ends := Vector2(6.0, 17.0 if _down else 12.0)
		for way: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			draw_line(at + way * (ends.x - 0.8), at + way * (ends.y + 0.8), Color(0, 0, 0, 0.4 * mark.a), 5.0, true)
			draw_line(at + way * ends.x, at + way * ends.y, mark, 3.2 if _down else 2.4, true)


## A grenade that is not yours, faster on and off the less is left of it.
func _draw_grenade(at: Vector2, left: float) -> void:
	var on := fmod(left, 0.5 if left > 1.2 else 0.24) > (0.2 if left > 1.2 else 0.1)
	draw_circle(at, 15.0, Color(0, 0, 0, 0.5), true, -1.0, true)
	draw_arc(at, 15.0, 0.0, TAU, 28, Style.LOSS if on else Color(1, 1, 1, 0.7), 2.4, true)
	draw_circle(at + Vector2(0, 2.5), 5.5, Color.WHITE, true, -1.0, true)
	draw_line(at + Vector2(-2.5, -5.5), at + Vector2(3.5, -7.5), Color.WHITE, 2.4, true)


func _draw_scope(at: Vector2) -> void:
	var rim := get_viewport_rect().size.y * 0.44
	var wide := get_viewport_rect().size.length()
	draw_arc(at, rim + wide * 0.5, 0.0, TAU, 96, Color(0.01, 0.01, 0.015, 0.97), wide)
	draw_arc(at, rim, 0.0, TAU, 96, Color(0, 0, 0, 1), 5.0, true)
	for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(at + way * 7.0, at + way * rim, Color(0, 0, 0, 0.8), 1.4, true)
