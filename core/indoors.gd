extends Node
## What you do in the rooms you walk into (core/room.gd): sit down and be served, watch a
## film, lift a bar, dance, play, stand before a mirror (core/dressing.gd), take the lift to
## the roof, rent a flat and sleep in it. What there is to use glows as everything does, and
## you do it with the same two keys as at any vendor's: one is asked about the next thing,
## the other takes it. Going anywhere gets you up again.
##
## A drink goes to the head: `head` sways the camera, your step and your hands on a wheel, and
## wears off. It is not kept in a save.

const Dressing := preload("res://core/dressing.gd")
const Rhythm := preload("res://core/rhythm.gd")
const Film := preload("res://core/film.gd")
const HandProps := preload("res://core/hand_props.gd")
const CityPlan := preload("res://core/city_plan.gd")

const LOOK := 0.1
## How near a thing has to be (m), and how much more what you face counts.
const REACH := 1.75
const REACH_OVER := 2.3  # a counter, or a seat in the middle of a row
const FACING := 0.7
## You stay down at least this long: the key that brought you in is still held (s).
const AT_LEAST := 0.35
const HELD := 7.0
const RENTS_FOR := 7
const WAKES := 7.0
## The head clears of all this in so many seconds; under the second it is as good as clear.
const CLEARS := 240.0
const SOBER := 0.05
## What is done in time: seconds between two beats, what it practises and by how much, and
## the energy it takes.
const BEATS := {
	"press": {"seconds": 1.7, "skill": &"strength", "much": 2.4, "takes": 1.6},
	"run": {"seconds": 0.72, "skill": &"stamina", "much": 1.2, "takes": 0.7},
	"bag": {"seconds": 0.95, "skill": &"strength", "much": 1.4, "takes": 0.9},
	"dance": {"seconds": 0.94},
	"play": {"seconds": 1.1},
}
const POSES := {"sit": "sit", "press": "press", "run": "stand", "bag": "stand", "dance": "dance", "play": "play", "mirror": "stand", "chair": "sit"}
const RUNS := 2.8
const LIVES := 3
## The hut a lift comes out in on a roof, in the building's own space, and where you stand.
const HUT := Vector3(0.0, 0.0, 8.0)
const ON_ROOF := Vector3(0.0, 0.0, 6.2)

## The one thing within reach, standing where it is.
class Place extends Node3D:
	var keeper: Node

	func can_interact(_player: Node) -> bool:
		return keeper.can_use()

	func interact(_player: Node) -> void:
		keeper.use()

	func cycle() -> void:
		keeper.next()

	func has_tag(tag: String) -> bool:
		return tag == "vendor" and keeper.has_choice()

	func touch_icon() -> String:
		return "buy" if keeper.has_choice() else "use"

## What you are at: {"kind", "spot", "room", "at" (Transform3D in the world), "from", "time"} and
## "beat" (Rhythm) or "mirror" (Dressing). {}: nothing.
var now := {}
## The place within reach: {"kind", "at" (in the world), "spot", "room"}, or {}.
var spot := {}
var head := 0.0
var _swayed := 0.0  # how long it has made the view sway (s), by the game's time, not the wall's
## Room -> the day its rent runs out; the skills read up on; the best at the cabinets.
var rented := {}
var read: Array[String] = []
var best := 0
var film: Film

var _world: Node
var _player: CharacterBody3D
var _place: Place
var _hint: MeshInstance3D
var _look_in := 0.0
var _asked := {}  # room -> which of its goods was asked about last
var _greeted := ""
var _passes := {}  # room -> the day a ticket was bought
var _held := 0.0
var _swing := 0.0
var _way_down := 0.0  # how long the stick has been held to a side before a mirror
var _began := -1
var _hud: Control
var _shown := 0.0
var _hut: Node3D
var _hut_of := ""


func setup(world: Node) -> void:
	_world = world
	_player = world.player
	_player.movers.push_front(self)
	_place = Place.new()
	_place.keeper = self
	_place.add_to_group("interactable")
	world.add_child(_place)
	_hint = MeshInstance3D.new()
	_hint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var clear := StandardMaterial3D.new()
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear.albedo_color = Color(0, 0, 0, 0)
	clear.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hint.material_override = clear
	_hint.mesh = SphereMesh.new()
	(_hint.mesh as SphereMesh).radial_segments = 16
	(_hint.mesh as SphereMesh).rings = 8
	_place.add_child(_hint)
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.draw.connect(_draw_beat)
	layer.add_child(_hud)
	world.day_night.hour_changed.connect(func(_hour: int) -> void: _asked.clear())


func _rooms() -> Node:
	return _world.systems.get("rooms")


# --- What is within reach ---------------------------------------------------------------------

func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK
		_look()
	_reel(delta)
	if _held > 0.0:
		_held -= delta
		if _held <= 0.0:
			_put_away()
	if _shown > 0.0 or (now.has("beat")):
		_shown -= delta
		_hud.queue_redraw()


func _look() -> void:
	if not now.is_empty():
		return
	var at := _player.global_position
	var on_foot: bool = _player.vehicle == null
	var room: Node3D = _rooms().at(at) if on_foot else null
	if room == null:
		_greeted = ""
		_player.remove_meta(&"room")
		_show_film(null)
		spot = _on_a_roof(at)
	else:
		_player.set_meta(&"room", room.id)
		_show_film(room if room.ready_now else null)
		spot = _nearest(room, at) if room.ready_now else {}
	if spot.is_empty():
		return
	_place.global_transform = spot["at"]
	_hint_at(spot["kind"])
	if spot["kind"] == "till" and _greeted != room.id:
		_greeted = room.id
		_say_offer(room, offers(room))


## The nearest place in a room that is of use to you just now, what you face before the rest.
func _nearest(room: Node3D, at: Vector3) -> Dictionary:
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, _player.facing())
	var found := {}
	var least := INF
	for one: Dictionary in room.spots:
		var where: Transform3D = room.transform * (one["at"] as Transform3D)
		var off := (where.origin - at) * Vector3(1, 0, 1)
		var far := off.length()
		if far > (REACH_OVER if one["kind"] == "till" or one.get("watches", false) else REACH) or not _useful(room, one):
			continue
		var score := far - FACING * (ahead.dot(off / far) if far > 0.2 else 1.0)
		if score < least:
			least = score
			found = {"kind": one["kind"], "at": where, "spot": one, "room": room}
	return found


func _useful(room: Node3D, one: Dictionary) -> bool:
	match one["kind"]:
		"till":
			return not offers(room).is_empty() and _serves(room)
		"sit", "play", "run", "press", "bag", "dance":
			return not one.has("taken")
		"mirror", "chair":
			return rents(room.id) and _world.systems["clothes"].has_choice() if one["of"] == "yours" else _serves(room)
		"lift":
			return true
		"bed":
			return rents(room.id)
	return false


## Somebody is at their place there, and has nothing against you.
func _serves(room: Node3D) -> bool:
	return room.server() != null and not (_world.systems.has("robbery") and _world.systems["robbery"].bars(room.id))


func _hint_at(kind: String) -> void:
	var size := Vector3(0.5, 0.12, 0.5)
	var at := Vector3(0, 0.5, 0)
	match kind:
		"till":
			size = Vector3(0.34, 0.3, 0.3)
			at = Vector3(0, 0.14, 0)
		"play":
			size = Vector3(0.6, 1.0, 0.3)
			at = Vector3(0, 1.3, -0.6)
		"mirror", "lift", "lift_down":
			size = Vector3(0.8, 1.7, 0.1)
			at = Vector3(0, 1.2, -0.62 if kind != "mirror" else -1.0)
		"bag":
			size = Vector3(0.42, 1.2, 0.42)
			at = Vector3(0, 1.2, -0.78)
		"dance":
			at = Vector3(0, 0.05, 0)
		"bed":
			size = Vector3(1.2, 0.3, 1.8)
			at = Vector3(0, 0.6, -1.0)
	_hint.position = at
	_hint.scale = size  # (the ball is 1 m across)


# --- The two keys ----------------------------------------------------------------------------------

func can_use() -> bool:
	return not spot.is_empty() and is_instance_valid(spot.get("room", _world))


func has_choice() -> bool:
	if now.has("mirror"):
		return true
	if not now.is_empty():
		return now["kind"] == "sit" and not _to_order(now["room"]).is_empty()
	return can_use() and spot["kind"] == "till"


func _unhandled_input(event: InputEvent) -> void:
	# (The very key that sat you down comes by here too.)
	if now.is_empty() or Engine.get_process_frames() == _began or (_player.phone and _player.phone.has_the_pad()):
		return
	if event.is_action_pressed("interact"):
		_act()
	elif event.is_action_pressed("cycle"):
		next()
	elif event.is_action_pressed("attack") and now.has("beat"):
		_act()


func use() -> void:
	if not can_use() or not now.is_empty():
		return
	var room: Node3D = spot.get("room")
	match spot["kind"]:
		"till":
			_buy(room, offers(room))
		"bed":
			_world.sleep_until(WAKES)
		"lift":
			_go_up(room)
		"lift_down":
			_go_down()
		"mirror", "chair":
			var mirror := Dressing.new(_world.systems["clothes"], spot["spot"]["of"], room.def.get("clothes", []), dear(room))
			if mirror.empty():
				return
			_begin()
			now["mirror"] = mirror
			_swing = _player.camera_rig.yaw
			_says(room, mirror.offer())
		_:
			if spot["kind"] in ["run", "press", "bag"] or spot["spot"].get("watches", false):
				if not _let_by(room):
					return
			if spot["kind"] == "play" and not _coin(room):
				return
			_begin()


## Before the wardrobe at home, which is an item of the world's and no room's.
func dress_at(wardrobe: Node3D) -> void:
	if not now.is_empty():
		return
	var mirror := Dressing.new(_world.systems["clothes"], "yours", [], 1.0)
	if mirror.empty():
		return
	var to_it := (wardrobe.global_position - _player.global_position) * Vector3(1, 0, 1)
	var facing := atan2(to_it.x, to_it.z)  # (your back to it: there is more room for the camera that way)
	spot = {"kind": "mirror", "spot": {"of": "yours"}, "room": wardrobe, "at": Transform3D(Basis(Vector3.UP, facing), _player.global_position)}
	_begin()
	now["mirror"] = mirror
	_swing = _player.camera_rig.yaw
	_say_choice()


## Asked about the next thing.
func next() -> void:
	if now.has("mirror"):
		now["mirror"].next()
		_say_choice()
	elif not now.is_empty():
		if has_choice():
			_ask_on(now["room"], _to_order(now["room"]))
	elif can_use() and spot["kind"] == "till":
		_ask_on(spot["room"], offers(spot["room"]))


## The first key, at whatever you are at.
func _act() -> void:
	if now.has("mirror"):
		var mirror: Dressing = now["mirror"]
		var paid := mirror.price()
		if mirror.take():
			if paid > 0:
				Audio.play_ui("sounds/cash.wav", -10.0)
			GameState.say(_who(now["room"]) if mirror.of != "yours" else "", Content.t("suits_you") if mirror.of != "yours" else mirror.offer())
		else:
			_says(now["room"], Content.t("vendor_short"))
	elif now.has("beat"):
		_on_the_beat()
	elif _to_order(now["room"]).is_empty():
		get_up()
	else:
		_buy(now["room"], _to_order(now["room"]))


# --- Buying ------------------------------------------------------------------------------------------

## What a till has: {"name", "price"} and what it does. The clothes of a clothes shop as they
## come, in their first colour.
func offers(room: Node3D) -> Array:
	var clothes: Node = _world.systems.get("clothes")
	var out: Array = (room.def.get("sells", []) as Array).filter(func(one: Dictionary) -> bool:
		return not (one.get("does", "") == "teach" and one["skill"] in read) and not (one.get("does", "") == "rent" and rents(room.id)))
	for id: String in room.def.get("clothes", []):
		var def: Dictionary = Content.kinds("clothes").get(id, {})
		if not def.is_empty() and clothes:
			out.append({"name": def["name"], "price": def["price"], "piece": clothes.piece(id, def["colors"][0])})
	return out


## What is brought to your seat.
func _to_order(room: Node3D) -> Array:
	return offers(room).filter(func(one: Dictionary) -> bool: return one.has("energy")) if _serves(room) else []


## What things cost here beside their usual price: the shop's own, and the district's.
func dear(room: Node3D) -> float:
	var plan: CityPlan = CityPlan.of(_world.city_cfg)
	return float(room.def.get("prices", 1.0)) * float(_world.city_cfg.get("districts", {}).get(plan.district(room.block), {}).get("prices", 1.0))


func price_of(room: Node3D, one: Dictionary) -> int:
	return maxi(1, roundi(float(one["price"]) * dear(room)))


func _who(room: Node3D) -> String:
	return Content.display_name(room.def)


## Whoever serves there says it.
func _says(room: Node3D, text: String) -> void:
	GameState.say(_who(room), text, _world.systems["rooms"].server_of(room.id))


func _ask_on(room: Node3D, goods: Array) -> void:
	_asked[room.id] = int(_asked.get(room.id, 0)) + 1
	_say_offer(room, goods)


func _asked_for(room: Node3D, goods: Array) -> Dictionary:
	return {} if goods.is_empty() else goods[int(_asked.get(room.id, 0)) % goods.size()]


func _say_offer(room: Node3D, goods: Array) -> void:
	var one := _asked_for(room, goods)
	if not one.is_empty():
		_says(room, Content.t("vendor_offer", [Content.display_name(one), GameState.format_money(price_of(room, one))]))


func _buy(room: Node3D, goods: Array) -> void:
	var one := _asked_for(room, goods)
	if one.is_empty():
		return
	if one.get("does", "") == "pass" and _has_pass(room):
		_says(room, Content.t("pass_already"))
		return
	if not GameState.try_spend(price_of(room, one)):
		_says(room, Content.t("vendor_short"))
		return
	Audio.play_ui("sounds/cash.wav", -12.0)
	_says(room, Content.t("vendor_thanks"))
	if one.has("piece"):
		_world.systems["clothes"].wear(one["piece"])
	if one.has("energy") or one.has("health"):
		_have(one)
	match one.get("does", ""):
		"pass":
			_passes[room.id] = _world.day_night.day
		"song":
			room.play(one["song"])
		"teach":
			read.append(String(one["skill"]))
			_world.systems["skills"].practise(StringName(one["skill"]), 25.0)
		"night":
			_world.sleep_until(WAKES)
		"rent":
			rented[room.id] = _world.day_night.day + RENTS_FOR
			room.keep_staff()
			_says(room, Content.t("rented", [RENTS_FOR]))


## Eaten or drunk, with it in your hand for a little.
func _have(one: Dictionary) -> void:
	var energy := float(one.get("energy", 0.0))
	GameState.restore_energy(energy)
	GameState.heal(float(one.get("health", energy * 0.5)))
	head = clampf(head + float(one.get("head", 0.0)) - float(one.get("sobers", 0.0)), 0.0, 1.5)
	if GameState.carrying == "" and one.has("prop"):
		HandProps.give(_player.body(), one["prop"])
		_held = HELD
		if now.get("kind", "") == "sit" and not one["prop"] in HandProps.BOTH_HANDS:
			_player.body().set_pose("sip")


func _put_away() -> void:
	_held = 0.0
	HandProps.give(_player.body(), "")
	_player.body().carrying = GameState.carrying != ""
	if now.get("kind", "") == "sit" and _player.body().pose == "sip":
		_player.body().set_pose("sit")


func _has_pass(room: Node3D) -> bool:
	return _passes.get(room.id, -1) == _world.day_night.day


## Past the desk: where a ticket or a day's pass is sold, not without one.
func _let_by(room: Node3D) -> bool:
	var needs := offers(room).any(func(one: Dictionary) -> bool: return one.get("does", "") == "pass")
	if not needs or _has_pass(room):
		return true
	_says(room, Content.t("pass_first"))
	return false


func _coin(room: Node3D) -> bool:
	if GameState.try_spend(int(room.def.get("coin", 1))):
		return true
	GameState.say("", Content.t("no_coin"))
	return false


# --- Down and up again ----------------------------------------------------------------------------------

func _begin() -> void:
	_player._let_go()
	now = {"kind": spot["kind"], "spot": spot["spot"], "room": spot["room"], "at": spot["at"], "from": _player.global_position, "time": 0.0}
	_began = Engine.get_process_frames()
	spot["spot"]["taken"] = true
	_player.take_over(POSES[now["kind"]])
	if BEATS.has(now["kind"]):
		now["beat"] = Rhythm.new(BEATS[now["kind"]]["seconds"])
	var at: Transform3D = now["at"]
	if now["kind"] == "mirror" and now["room"].has_method("holds"):
		at.basis = at.basis.rotated(Vector3.UP, PI)  # (your back to the glass: the camera has the room to look from)
		now["at"] = at
	_player.set_facing(at.basis.get_euler().y)
	_player.focus = _place
	if now["kind"] == "press":
		HandProps.give(_player.body(), "bar")
	if now["spot"].get("watches", false) or now["kind"] in ["play", "run"]:
		_player.camera_rig.yaw = at.basis.get_euler().y
		_player.camera_rig.pitch = -0.12
	if now["kind"] == "sit":
		_say_order(now["room"])


func _say_order(room: Node3D) -> void:
	var goods := _to_order(room)
	if not goods.is_empty():
		_say_offer(room, goods)


## One of the player's movers: it has you as long as you are at something.
func move_player(player: CharacterBody3D, delta: float) -> bool:
	if now.is_empty():
		return false
	if not is_instance_valid(now["room"]) or GameState.health <= 0.0:
		get_up()
		return false
	now["time"] += delta
	var asked: Vector3 = player.wish()
	if now["time"] > AT_LEAST and (player.wants_to_jump() or (asked.length() > 0.5 and not _turned_aside(delta))):
		if player.wants_to_jump():
			player.jumped()
		get_up()
		return true
	player.velocity = Vector3.ZERO
	player.global_position = (now["at"] as Transform3D).origin
	_move(delta)
	return true


func _move(delta: float) -> void:
	var body: Node3D = _player.body()
	if now.has("mirror"):
		_before_the_mirror(delta)
	if now.has("beat"):
		var beat: Rhythm = now["beat"]
		if beat.step(delta):
			_missed()
		if now.is_empty():
			return
		if now["kind"] == "press":
			body.stage(0.5 + 0.5 * cos(TAU * beat.phase))
			return
	body.animate(RUNS if now["kind"] == "run" else 0.0, delta)


## Before a mirror the way aside is the next colour, not a way out. (A stick, a key or a thumb:
## once for each push.)
func _turned_aside(delta: float) -> bool:
	if not now.has("mirror"):
		return false
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if absf(input.x) <= absf(input.y):
		return false
	if _way_down <= 0.0:
		now["mirror"].aside(1 if input.x > 0.0 else -1)
		_say_choice()
		_way_down = 0.4
	_way_down -= delta
	return true


func _say_choice() -> void:
	GameState.say(_who(now["room"]) if now["mirror"].of != "yours" else "", now["mirror"].offer())


## The camera goes to where the mirror is, and looks back at you.
func _before_the_mirror(delta: float) -> void:
	var mirror: Dressing = now["mirror"]
	if _player.wish().length() < 0.3:
		_way_down = 0.0
	var rig: Node3D = _player.camera_rig
	rig.style = &"close" if mirror.close() else &"mirror"
	var wanted: float = (now["at"] as Transform3D).basis.get_euler().y + PI + mirror.seen_from()
	rig.yaw = lerp_angle(rig.yaw, wanted, minf(1.0, 7.0 * delta))
	rig.pitch = lerpf(rig.pitch, -0.03, minf(1.0, 7.0 * delta))


func get_up() -> void:
	_leave()
	_player.hand_back(Vector3.ZERO)


## Somebody else has you: a blow, an arrest, a bed in the hospital.
func let_go() -> void:
	if now.is_empty():
		return
	_leave(false)
	_player.body().set_pose("stand")


func _leave(back := true) -> void:
	var was := now
	now = {}
	was["spot"].erase("taken")
	if was.has("mirror"):
		was["mirror"].leave()
		_player.camera_rig.style = &"follow"
		_player.camera_rig.yaw = _swing
	if was["kind"] == "press":
		HandProps.give(_player.body(), "")
	if back:
		_player.global_position = was["from"]
	_shown = 0.6
	_look_in = 0.0
	spot = {}


# --- In time ------------------------------------------------------------------------------------------------

func _on_the_beat() -> void:
	var beat: Rhythm = now["beat"]
	var how: Dictionary = BEATS[now["kind"]]
	if now["kind"] == "bag":
		_player.body().punch()
	if not beat.hit():
		_missed()
		return
	Audio.play_at("sounds/punch.wav" if now["kind"] == "bag" else "sounds/tap.wav", _player.global_position + Vector3.UP, -12.0, 0.8 + 0.03 * minf(beat.streak, 12.0))
	if how.has("skill"):
		_player.did.emit(how["skill"], how["much"])
		GameState.drain_energy(how["takes"])
		if GameState.energy <= 1.0:
			GameState.say("", Content.t("worn_out"))
			get_up()
	elif now["kind"] == "dance":
		if beat.streak % 8 == 0:
			_player.done_well.emit(0.12)
	else:
		beat.period = maxf(0.42, beat.period * 0.965)


func _missed() -> void:
	if now["kind"] != "play" or now["beat"].misses < LIVES:
		return
	var score: int = now["beat"].hits * 100
	best = maxi(best, score)
	GameState.say("", Content.t("arcade_score", [score, best]))
	_player.done_well.emit(minf(0.3, score / 6000.0))
	get_up()


## Two marks that close on the middle, which is the moment. Nothing else is said about it.
func _draw_beat() -> void:
	if not now.has("beat"):
		return
	var beat: Rhythm = now["beat"]
	var middle: Vector2 = _world.hud.foot(46.0)
	var wide := minf(_hud.size.x * 0.16, 130.0)
	var near := beat.off() < Rhythm.NEAR
	var color := Color(1.0, 0.86, 0.5, 0.95) if near else Color(1, 1, 1, 0.6)
	_hud.draw_circle(middle, 7.0 + minf(beat.streak, 10.0) * 0.5, Color(0.04, 0.06, 0.08, 0.5))
	_hud.draw_circle(middle, 4.0 + minf(beat.streak, 10.0) * 0.5, color)
	for side: float in [-1.0, 1.0]:
		var at := middle + Vector2(side * (12.0 + wide * beat.off() * 2.0), 0)
		_hud.draw_line(at - Vector2(0, 9), at + Vector2(0, 9), Color(0.04, 0.06, 0.08, 0.5), 6.0, true)
		_hud.draw_line(at - Vector2(0, 8), at + Vector2(0, 8), color, 3.0, true)


# --- To the head --------------------------------------------------------------------------------------------------

func _reel(delta: float) -> void:
	if head <= 0.0:
		return
	head = maxf(0.0, head - delta / CLEARS)
	var much := smoothstep(SOBER, 1.1, head)
	_swayed += delta
	_player.sway = much * (sin(_swayed * 0.9) * 0.7 + sin(_swayed * 2.3 + 1.0) * 0.3)
	_player.camera_rig.sway = Vector3(0.16 * sin(_swayed * 0.7), 0.09 * sin(_swayed * 1.1 + 2.0), 0.085 * sin(_swayed * 0.55)) * much


# --- The film -------------------------------------------------------------------------------------------------------

func _show_film(room: Node3D) -> void:
	var shows: bool = room != null and room.spots.any(func(one: Dictionary) -> bool: return one.get("watches", false))
	if shows and film == null:
		film = Film.new()
		add_child(film)
	if film:
		film.roll(shows)
	if shows and room.material.get_shader_parameter(&"film") == null:
		room.material.set_shader_parameter(&"film", film.get_texture())


# --- Up and down ----------------------------------------------------------------------------------------------------

func _go_up(room: Node3D) -> void:
	var over: Vector3 = room.transform * ON_ROOF
	var down := PhysicsRayQueryParameters3D.create(over + Vector3.UP * 120.0, over + Vector3.UP * 3.0, 1)
	var roof := _player.get_world_3d().direct_space_state.intersect_ray(down)
	if roof.is_empty():
		return
	var y: float = roof["position"].y
	_build_hut(room.id, room.transform, y)
	_put(Vector3(over.x, y + 0.05, over.z), room.transform.basis.get_euler().y)


func _go_down() -> void:
	var one: Dictionary = spot["place"]
	_rooms().settle((one["facade"] as Transform3D).origin)
	var room: Node3D = _rooms().named(one["id"])
	if room == null:
		return
	for lift: Dictionary in room.spots:
		if lift["kind"] == "lift":
			var at: Transform3D = room.transform * (lift["at"] as Transform3D)
			_put(at.origin + at.basis.z * -0.5, at.basis.get_euler().y)
			return


func _put(at: Vector3, facing: float) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.set_facing(facing)
	_player.camera_rig.yaw = facing
	_player.camera_rig.snap_to_target()
	Audio.play_ui("sounds/bell.wav", -18.0)
	spot = {}


## On the roof of a building with a lift: the way down again.
func _on_a_roof(at: Vector3) -> Dictionary:
	if at.y > 5.0 and _player.vehicle == null and _player.is_on_floor():
		for one: Dictionary in _rooms().with_lift():
			var facade: Transform3D = one["facade"]
			var local := facade.affine_inverse() * at
			if absf(local.x) < float(one["width"]) * 0.5 and local.z > 0.0 and local.z < float(one["depth"]) + 0.6:
				_build_hut(one["id"], facade, at.y)
				var before := local.distance_to(Vector3(ON_ROOF.x, local.y, ON_ROOF.z)) < REACH
				return {"kind": "lift_down", "at": Transform3D(facade.basis * Basis(Vector3.UP, PI), facade * Vector3(ON_ROOF.x, 0, ON_ROOF.z) * Vector3(1, 0, 1) + Vector3.UP * at.y), "place": one} if before else {}
	if _hut and _hut.global_position.distance_to(at) > 90.0:
		_hut.queue_free()
		_hut = null
		_hut_of = ""
	return {}


func _build_hut(id: String, facade: Transform3D, y: float) -> void:
	if _hut_of == id:
		return
	if _hut:
		_hut.queue_free()
	_hut_of = id
	_hut = Content.build_model({"parts": [
		{"type": "rounded", "size": [2.2, 2.5, 1.8], "radius": 0.08, "offset": [0, 1.25, 0], "color": "concrete", "material": "concrete"},
		{"type": "rounded", "size": [2.5, 0.12, 2.1], "radius": 0.05, "offset": [0, 2.55, 0], "color": "dark", "material": "paint"},
		{"type": "box", "size": [0.52, 2.05, 0.06], "offset": [-0.27, 1.05, -0.9], "color": "metal", "material": "metal"},
		{"type": "box", "size": [0.52, 2.05, 0.06], "offset": [0.27, 1.05, -0.9], "color": "metal", "material": "metal"},
		{"type": "box", "size": [0.3, 0.09, 0.05], "offset": [0, 2.25, -0.91], "color": "headlight", "material": "light"}]})
	var solid := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 2.6, 1.8)
	shape.shape = box
	shape.position.y = 1.3
	solid.add_child(shape)
	_hut.add_child(solid)
	_world.add_child(_hut)
	_hut.global_transform = Transform3D(facade.basis, facade * Vector3(HUT.x, 0, HUT.z) * Vector3(1, 0, 1) + Vector3.UP * y)


# --- Yours for a while ----------------------------------------------------------------------------------------------

func rents(id: String) -> bool:
	return int(rented.get(id, -1)) > _world.day_night.day


func save() -> Dictionary:
	var kept := {}
	if not rented.is_empty():
		kept["rented"] = rented.duplicate()
	if not read.is_empty():
		kept["read"] = Array(read)
	if best > 0:
		kept["best"] = best
	return kept


func restore(data: Dictionary) -> void:
	let_go()
	head = 0.0
	_player.sway = 0.0
	_player.camera_rig.sway = Vector3.ZERO
	_passes.clear()
	rented.clear()
	read.clear()
	var flats: Variant = data.get("rented", {})
	if flats is Dictionary:
		for id: String in flats:
			rented[id] = int(flats[id])
	var books: Variant = data.get("read", [])
	if books is Array:
		for one: Variant in books:
			read.append(String(one))
	best = int(data.get("best", 0))
