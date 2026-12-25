extends Node
## A friend who comes along because you asked, not because a job has them in it. Whose number
## you have and who would ("along" in their file: what they carry) can be rung up from the
## phone (core/phone_people.gd). They walk up from round a corner, go where you go, ride with
## you and fire at whoever comes for you (core/cast_member.gd), until you send them home, a
## job begins, or they are hurt: then they are no company for a while.

const CastMember := preload("res://core/cast_member.gd")
const Around := preload("res://core/around.gd")

signal changed

## Those of the two you can be who are asked from across the city need this long at least and
## at most (s), and a second for so many metres.
const ON_THE_WAY := Vector2(5.0, 25.0)
const METRES_A_SECOND := 40.0
## Beside the car they wait for you with (m), and as near as this they have seen you come.
const BESIDE_IT := 1.7
const SEES_YOU := 5.0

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
var _coming := {}  # id -> seconds until they are here
## The car they wait with, and whether you have been away from it since.
var _waits_by: Node3D
var _left_them := false
var _tick := 0.0


func setup(p_world: Node) -> void:
	world = p_world


func restore(_data: Dictionary) -> void:
	if is_instance_valid(friend):
		friend.queue_free()
	_coming.clear()
	_waits_by = null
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
	elif _coming.has(id):
		line = "company_soon"
	elif _leads().is_one(id) and not _busy() and _leads().stars_of(id) == 0 and _far_off(id) > _leads().BESIDE:
		_coming[id] = clampf(_far_off(id) / METRES_A_SECOND, ON_THE_WAY.x, ON_THE_WAY.y)
		line = "company_soon"
	elif _busy() or not _come(id):
		line = "company_no"
	GameState.say(Content.display_name(Content.people[id]), Content.t(line))


func _busy() -> bool:
	var you: Node3D = world.player
	return world.systems["missions"].run != null or world.wanted.stars >= NOT_WITH_STARS or you.swimming or GameState.health <= 0.0


func _come(id: String) -> bool:
	if friend:
		_send_home()
	if _leads().is_one(id):
		return _bring_lead(id)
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


func _leads() -> Node:
	return world.systems["leads"]


func _far_off(id: String) -> float:
	return _leads().whereabouts(id)["at"].origin.distance_to(world.wanted.player_position())


## The other of the two you can be: from where they stand, if that is here, or round the
## corner like anybody.
func _bring_lead(id: String) -> bool:
	if _leads().stars_of(id) > 0:
		return false
	var one: Node3D = _leads().give_body(id)
	if one == null:
		_leads().put_away_body(id)
		one = _leads().body_for(id)
		world.npc_root.add_child(one)
		var spot := _spot(one)
		if spot == Vector3.INF:
			one.queue_free()
			return false
		one.place(Transform3D(Basis.IDENTITY, spot))
	take(id, one)
	one.follow(world.player)
	return true


## Somebody is with you from now on, whatever brought them.
func take(id: String, one: Node3D) -> void:
	who = id
	friend = one
	_waits_by = null
	one.ready_to_talk = false
	if one.fell.is_connected(_leads()._on_fell):
		one.fell.disconnect(_leads()._on_fell)
	one.fell.connect(_on_fell.bind(id))
	changed.emit()


## With you no more, and gone at once: they are somewhere else now (core/leads.gd).
func let_go_of() -> void:
	if is_instance_valid(friend):
		friend.queue_free()
	who = ""
	friend = null
	_waits_by = null
	changed.emit()


## You are off to be somebody else, and whoever was with you stays behind and goes home.
func let_be() -> void:
	_coming.clear()
	if who == "":
		return
	if _leads().is_one(who):
		let_go_of()
	else:
		_send_home()


## They stay by the car you came in, until you are back at it. False: there is none.
func wait_by(car: Node3D) -> bool:
	if not is_instance_valid(friend) or car == null or not is_instance_valid(car) or car.get("water"):
		return false
	_waits_by = car
	_left_them = false
	friend.idle_pose = "lean" if friend._body.has_pose("lean") else "stand"
	var side: float = car.global_basis.x.dot(friend.global_position - car.global_position)
	friend.walk_to(car.global_position + car.global_basis.x * signf(side if side != 0.0 else 1.0) * (car.hull.size.x * 0.5 + BESIDE_IT * 0.5))
	changed.emit()
	return true


func waiting() -> bool:
	return is_instance_valid(_waits_by)


func come_along() -> void:
	_waits_by = null
	if is_instance_valid(friend):
		friend.idle_pose = "stand"
		friend.follow(world.player)
	changed.emit()


func _see_if_you_are_back() -> void:
	if not is_instance_valid(_waits_by) or not is_instance_valid(friend):
		return
	var gap: float = friend.global_position.distance_to(world.wanted.player_position())
	_left_them = _left_them or gap > SEES_YOU * 2.0
	if world.player.vehicle == _waits_by or (_left_them and gap < SEES_YOU):
		come_along()


## Somewhere to stand near by, out of your sight: with no house in between if there is such a
## place, for then they come straight to you.
func _spot(one: Node3D) -> Vector3:
	var you: Vector3 = world.wanted.player_position()
	var round_the_corner := Vector3.INF
	for k in 40:
		var at := you + Vector3.RIGHT.rotated(Vector3.UP, k * 2.4) * lerpf(FROM.x, FROM.y, fposmod(k * 0.618, 1.0))
		at.y = one._footing(at)
		if is_nan(at.y) or absf(at.y - you.y) > 3.0 or Around.in_view(world, at + Vector3.UP, 90.0) or not Around.open_sky(world, at):
			continue
		if Around.open_way(world, at, you):
			return at
		if round_the_corner == Vector3.INF:
			round_the_corner = at
	return round_the_corner


func _on_fell(id: String) -> void:
	_hurt[id] = RESTS
	if _leads().is_one(id):
		_leads().hurt(id)
	if who == id:
		_going.append([friend, 0.0])
		who = ""
		friend = null
		changed.emit()


func _send_home() -> void:
	_waits_by = null
	if is_instance_valid(friend) and _leads().is_one(who):
		var one := friend
		var id := who
		one.fell.disconnect(_on_fell)
		who = ""
		friend = null
		_leads().take_body(id, one)
		changed.emit()
		return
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
	for id: String in _coming.keys():
		_coming[id] -= EVERY
		if _coming[id] <= 0.0:
			_coming.erase(id)
			if who == id or _busy() or GameState.who == id or not _come(id):
				GameState.say(Content.display_name(Content.people[id]), Content.t("company_no"))
	_see_if_you_are_back()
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
