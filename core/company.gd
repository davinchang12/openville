extends Node
## A friend who comes along because you asked, not because a job has them in it. Whose number
## you have and who would ("along" in their file: what they carry) can be rung up from the
## phone (core/phone_people.gd). They walk up from round a corner, go where you go, ride with
## you and fire at whoever comes for you (core/cast_member.gd), until you send them home, a
## job begins, or they are hurt: then they are no company for a while.

const CastMember := preload("res://core/cast_member.gd")
const Around := preload("res://core/around.gd")

signal changed

const EVERY := 0.5
## They come from this far off (m), where you do not see it.
const FROM := Vector2(22.0, 46.0)
## Sent home they are gone once they are this far off and out of sight, or after so long (s).
const GONE_FROM := 24.0
const GONE_AFTER := 40.0
const RESTS := 600.0
## With the police at you like this nobody comes.
const NOT_WITH_STARS := 2

var world: Node
## Who is with you, and their body. "": nobody.
var who := ""
var friend: Node3D
## Those on their way home or down: [their body, seconds].
var _going: Array[Array] = []
var _hurt := {}  # id -> seconds until they are well again
var _tick := 0.0


func setup(p_world: Node) -> void:
	world = p_world


func restore(_data: Dictionary) -> void:
	who = ""
	friend = null
	_going.clear()
	_hurt.clear()
	changed.emit()


func would(id: String) -> bool:
	return Content.people.get(id, {}).has("along")


## Rung up about it: they come, go home, or say why not.
func ask(id: String) -> void:
	var line := "company_yes"
	if who == id:
		line = "company_bye"
		_send_home()
	elif float(_hurt.get(id, 0.0)) > 0.0:
		line = "company_hurt"
	elif _busy() or not _come(id):
		line = "company_no"
	GameState.say(Content.display_name(Content.people[id]), Content.t(line))


func _busy() -> bool:
	var you: Node3D = world.player
	return world.systems["missions"].run != null or world.wanted.stars >= NOT_WITH_STARS or you.swimming or GameState.health <= 0.0


func _come(id: String) -> bool:
	if friend:
		_send_home()
	var def: Dictionary = Content.people[id]
	var one: Node3D = CastMember.new()
	one.cast_as(id, def)
	one.weapon = String(def["along"].get("weapon", ""))
	world.npc_root.add_child(one)
	var spot := _spot(one)
	if spot == Vector3.INF:
		one.queue_free()
		return false
	one.place(Transform3D(Basis.IDENTITY, spot))
	one.follow(world.player)
	one.fell.connect(_on_fell.bind(id))
	who = id
	friend = one
	changed.emit()
	return true


## Somewhere to stand near by, out of your sight.
func _spot(one: Node3D) -> Vector3:
	var you: Vector3 = world.wanted.player_position()
	for k in 40:
		var at := you + Vector3.RIGHT.rotated(Vector3.UP, k * 2.4) * lerpf(FROM.x, FROM.y, fposmod(k * 0.618, 1.0))
		var y: float = one._footing(at)
		if not is_nan(y) and absf(y - you.y) < 3.0 and not Around.in_view(world, Vector3(at.x, y + 1.0, at.z), 90.0):
			return Vector3(at.x, y, at.z)
	return Vector3.INF


func _on_fell(id: String) -> void:
	_hurt[id] = RESTS
	if who == id:
		_going.append([friend, 0.0])
		who = ""
		friend = null
		changed.emit()


func _send_home() -> void:
	if is_instance_valid(friend):
		var away: Vector3 = (friend.global_position - world.player.global_position) * Vector3(1, 0, 1)
		friend.run_from(friend.global_position - (away.normalized() if away.length() > 0.5 else Vector3.RIGHT))
		_going.append([friend, 0.0])
	who = ""
	friend = null
	changed.emit()


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = EVERY
	for id: String in _hurt.keys():
		_hurt[id] -= EVERY
	if who != "" and (not is_instance_valid(friend) or world.systems["missions"].run != null):
		_send_home()
	for i in range(_going.size() - 1, -1, -1):
		var one: Variant = _going[i][0]
		_going[i][1] += EVERY
		if not is_instance_valid(one):
			_going.remove_at(i)
		elif _going[i][1] > GONE_AFTER or (one.global_position.distance_to(world.wanted.player_position()) > GONE_FROM and not Around.in_view(world, one.global_position + Vector3.UP, 90.0)):
			one.queue_free()
			_going.remove_at(i)
