extends "res://core/cast_member.gd"
## Someone of a mission's cast who minds a place ("watch" in its file): they stand there, or
## walk to and fro between two places ("beat"), and look. They see as an officer does
## (core/wanted.gd `sees`: a cone, nothing solid in between, less of it by night and in the
## wet, less of you when you crouch), but they are no officer: they have to be sure first.
## The nearer you are the sooner that is, and out of their sight they forget it again. A noise
## or a whistle turns them round (core/stealth.gd), and from behind they can be put to sleep.
##
## Sure of you, that is all they do. What comes of it is the mission's ("fails": {"seen"}).

const LOOKS_EVERY := 0.1
## In sight they are sure of you after so long (s): right before them, and as far as they see.
const SURE_AFTER := Vector2(0.45, 2.8)
const FORGETS := 4.5
## At each end of their beat they stand and look about for so long (s).
const STANDS := 3.4
const LOOKS_ABOUT := 1.1  # (rad, to either side)
## They mind a noise for so long (s).
const MINDS := 3.0

## How sure they are that you are there (0 to 1).
var sure := 0.0

var _beat: Array[Vector3] = []
var _ways: Array[float] = []
var _end := 0
var _stood := 0.0
var _look_left := 0.0
var _noise := Vector3.INF
var _minds := 0.0


## To and fro between where they are and `to`; `to` INF: they stay where they stand.
func keep_watch(to: Transform3D) -> void:
	_beat = [global_position]
	_ways = [rotation.y]
	if to.origin != Vector3.INF:
		_beat.append(to.origin)
		_ways.append(to.basis.get_euler().y)


func hear(where: Vector3, _called := false) -> void:
	if state != "stand" or not order in ["stand", "walk"]:
		return
	_noise = where
	_minds = MINDS


func _process(delta: float) -> void:
	if state == "stand" and not _beat.is_empty() and not riding():
		_look_for_you(delta)
		if order == "stand" or order == "walk":
			_mind_the_place(delta)
			if _minds > 0.0:
				_body.animate(0.0, delta)
				return
	super(delta)


func _look_for_you(delta: float) -> void:
	_look_left -= delta
	if _look_left > 0.0:
		return
	_look_left = LOOKS_EVERY
	var you: Vector3 = _wanted.player_position()
	if _wanted.sees(self, you):
		var far := clampf(_flat(you, global_position) / maxf(_wanted.cone(self).y, 1.0), 0.0, 1.0)
		sure = minf(1.0, sure + LOOKS_EVERY / lerpf(SURE_AFTER.x, SURE_AFTER.y, far))
		if sure > 0.35:
			hear(you)  # (what was that?)
	else:
		sure = maxf(0.0, sure - LOOKS_EVERY / FORGETS)


func _mind_the_place(delta: float) -> void:
	if _minds > 0.0:
		_minds -= delta
		_face_to(_noise, delta)
		return
	if order == "walk":
		return
	_stood += delta
	rotation.y = lerp_angle(rotation.y, _ways[_end] + sin(_stood * TAU / STANDS) * LOOKS_ABOUT, minf(1.0, 3.0 * delta))
	if _beat.size() > 1 and _stood > STANDS:
		_stood = 0.0
		_end = 1 - _end
		walk_to(_beat[_end])
