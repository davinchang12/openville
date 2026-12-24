extends Control
## Where the shots go, in the middle of the picture, while a weapon is up: four marks as far
## apart as the shots stray, a cross for a moment when one lands on someone, the scope's
## rim when there is a scope, and beside it the rounds left in the magazine and in the
## pockets. Nothing of it is there otherwise.

const Style := preload("res://core/ui_style.gd")
const HitVolumes := preload("res://core/hit_volumes.gd")

const MARK := 7.0
const HIT_SECONDS := 0.18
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


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count = Style.label("", 17, Style.TEXT, true)
	Style.over_game(_count)
	add_child(_count)


## Where the camera looks, seen from here: the middle of the whole picture, not of the part
## of it that a phone's notch leaves for the rest of the hud.
func middle() -> Vector2:
	return get_viewport_rect().size * 0.5 - global_position


func on_fired(by: Node3D, _muzzle: Vector3, hits: Array[Dictionary]) -> void:
	if by != gunplay.player:
		return
	for hit in hits:
		if is_instance_valid(hit["who"]) and (hit["who"].is_in_group("npc") or hit["who"].is_in_group("animal")):
			_hit = HIT_SECONDS
			_down = hit["who"].get("state") == "down"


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
	if shown or visible:
		visible = shown or _count.visible
		queue_redraw()


func _draw() -> void:
	if not gunplay.raised and _hit <= 0.0:
		return
	var at := middle()
	var one: RefCounted = gunplay.weapon()
	var color := Color(1, 1, 1, 0.9)
	if gunplay.world.camera_rig._camera.fov < SCOPED and gunplay.aiming:
		_draw_scope(at)
	elif one and one.is_gun():
		var gap := 3.0 + _gap
		for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(at + way * (gap - 1.0), at + way * (gap + MARK + 1.0), Color(0, 0, 0, 0.45), 4.0, true)
			draw_line(at + way * gap, at + way * (gap + MARK), color, 2.0, true)
	elif one:
		draw_arc(at, 9.0, 0.0, TAU, 32, color, 1.8, true)
	draw_circle(at, 1.6, color, true, -1.0, true)
	if _hit > 0.0:
		var mark := Color(Style.LOSS if _down else Color.WHITE, _hit / HIT_SECONDS)
		for way: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			draw_line(at + way * 6.0, at + way * 12.0, mark, 2.4, true)


func _draw_scope(at: Vector2) -> void:
	var rim := get_viewport_rect().size.y * 0.44
	var wide := get_viewport_rect().size.length()
	draw_arc(at, rim + wide * 0.5, 0.0, TAU, 96, Color(0.01, 0.01, 0.015, 0.97), wide)
	draw_arc(at, rim, 0.0, TAU, 96, Color(0, 0, 0, 1), 5.0, true)
	for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(at + way * 7.0, at + way * rim, Color(0, 0, 0, 0.8), 1.4, true)
