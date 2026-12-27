extends RefCounted
## The rooms off the street (core/room.gd) in Bayport as it is played: one can walk into every
## kind and up to what there is to use, and do there what one came for (core/indoors.gd):
## buy and wear, have your hair cut, sit and order, train, watch, rent. (core/clothes.gd,
## core/dressing.gd.)

const Room := preload("res://core/room.gd")
const Plants := preload("res://core/plants.gd")
const Clothes := preload("res://core/clothes.gd")
const Description := preload("res://core/description.gd")
const CityPlan := preload("res://core/city_plan.gd")
const ShaderWarmth := preload("res://core/shader_warmth.gd")

const KINDS := ["clothes_cheap", "clothes_smart", "barber", "tattoo", "bar", "club", "cinema", "arcade", "diner", "coffee", "gym", "supermarket", "pharmacy",
	"records", "books", "hotel_lobby", "police_lobby", "hospital", "office_lobby", "flat",
	"shop_market", "shop_market_dock", "shop_deli", "shop_pizza", "shop_pharmacy", "shop_guns", "shop_thrift", "shop_records", "shop_motel", "shop_hotel"]
## Metres between two places one could stand in, for finding a way through a room.
const STEP := 0.25
const TRIANGLES := 60000
const AFAR := 8000

var _t: Node
var _main: Node
var _player: CharacterBody3D
var _rooms: Node
var _indoors: Node
var _clothes: Node


func run(t: Node) -> void:
	_t = t
	t.small_bayport(false)
	_main = await t.world()
	_main.weather.forced = "clear"
	_main.day_night.paused = true
	_player = _main.player
	_rooms = _main.systems["rooms"]
	_indoors = _main.systems["indoors"]
	_clothes = _main.systems["clothes"]
	GameState.money = 5000
	_places()
	await _ways_in()
	await _behind_the_counter()
	await _shut()
	await _while_you_look()
	await _what_is_near()
	await _new_clothes()
	await _hair_and_ink()
	await _a_drink()
	await _training()
	await _a_film()
	await _a_flat()
	await _up_the_lift()
	await _a_gun()
	_kept()


func _open_hour(place: Dictionary) -> float:
	var hours: Array = Content.kinds("rooms")[place["room"]].get("hours", [])
	for counter: Dictionary in _main.shop_counters if place.has("counter") else []:
		if counter["shop"] == place["id"]:
			hours = counter["hours"]
	return 12.0 if _main.shop_open(hours, 12.0) else fmod(float(hours[0]) + 1.0, 24.0)


## Before the door of a room of that kind, in its hours, and the room there: or null.
func _to(kind: String) -> Node3D:
	var place: Dictionary = _rooms.place("base." + kind)
	return null if place.is_empty() else await _before(place)


func _before(place: Dictionary) -> Node3D:
	_player.get_up()
	var facade: Transform3D = place["facade"]
	_main.day_night.set_time(_open_hour(place))
	_main.update_shops()
	_player.global_position = facade * Vector3(0, 0.1, -1.6)
	_player.velocity = Vector3.ZERO
	_main.city.settle(facade.origin)
	_rooms.settle(facade.origin)
	var room: Node3D = _rooms.named(place["id"])
	room.keep_hours()
	await _t.frames(3)
	return room


## Every place in a room one can get to on foot from its door, in the room's own space.
func _reached(room: Node3D) -> Array[Vector3]:
	var found: Array[Vector3] = []
	var known := {Vector2i(0, -2): true}
	var next: Array[Vector2i] = [Vector2i(0, -2)]
	while not next.is_empty():
		var cell: Vector2i = next.pop_back()
		var at := Vector3(cell.x * STEP, 0.03, cell.y * STEP)
		if not _player.fits(room.transform * at):
			continue
		found.append(at)
		for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var beside := cell + way
			if not known.has(beside) and beside.y >= -2 and beside.y * STEP < room.depth + 0.3 and absf(beside.x * STEP) < room.width * 0.5:
				known[beside] = true
				next.append(beside)
	return found


func _nearest(to: Vector3, from: Array[Vector3]) -> Vector3:
	var best := Vector3.INF
	for one in from:
		if best == Vector3.INF or _flat(one, to) < _flat(best, to):
			best = one
	return best


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Up to a free place of that kind in the room, looking at it. False: there is no getting there.
func _up_to(room: Node3D, kind: String) -> bool:
	var ways := _reached(room)
	for spot: Dictionary in room.spots:
		if spot["kind"] != kind or spot.has("taken"):
			continue
		var at: Vector3 = (spot["at"] as Transform3D).origin
		var stand := _nearest(at, ways)
		if _flat(stand, at) > (2.2 if spot.has("watches") else 1.7):
			continue
		_player.global_position = room.transform * stand
		_player.velocity = Vector3.ZERO
		var to: Vector3 = room.transform.basis * (at - stand)
		if Vector2(to.x, to.z).length() > 0.05:
			_player.set_facing(atan2(-to.x, -to.z))
		await _t.frames(14)
		return _indoors.spot.get("kind", "") == kind and _player.focus == _indoors._place
	return false


func _press(action: String) -> void:
	for down in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
	for k in 3:
		await _t.get_tree().process_frame


# --- The rooms themselves ----------------------------------------------------------------------

func _places() -> void:
	var plan: CityPlan = _main.city.plan
	var kinds := {}
	var districts := {}
	for one: Dictionary in _rooms.places:
		kinds[one["room"]] = true
		districts[plan.district(one["block"])] = true
	var missing := KINDS.filter(func(kind: String) -> bool: return not kinds.has("base." + kind))
	_t.check(missing.is_empty() and kinds.size() >= 20, "there are %d kinds of rooms to walk into, %d doors in %d districts (none of %s)" % [kinds.size(), _rooms.places.size(), districts.size(), missing])
	_t.check(districts.size() >= 6, "they are all over town (%d districts)" % districts.size())


## Into each kind of room and up to everything there is to use in it.
func _ways_in() -> void:
	var barred: Array[String] = []
	var heavy: Array[String] = []
	var empty: Array[String] = []
	var seen_through: Array[String] = []
	var most := 0
	var afar: Array[String] = []
	var kinds := {}
	for one: Dictionary in _rooms.places:
		kinds[String(one["room"]).get_slice(".", 1)] = true
	for kind: String in kinds:
		var room: Node3D = await _to(kind)
		if not _player.fits(room.transform * Vector3(0, 0.05, 0)):
			barred.append(kind + " is shut")
			continue
		var ways := _reached(room)
		if ways.size() < 40:
			barred.append("%s: %d steps from the door" % [kind, ways.size()])
		for spot: Dictionary in room.spots:
			var at: Vector3 = (spot["at"] as Transform3D).origin
			if spot["kind"] != "look" and _flat(_nearest(at, ways), at) > (2.2 if spot["kind"] == "till" or spot.get("watches", false) else 1.65):
				barred.append("%s: the %s at (%.1f, %.1f)" % [kind, spot["kind"], at.x, at.z])
		most = maxi(most, room.triangles())
		if room.triangles() > TRIANGLES:
			heavy.append("%s %d" % [kind, room.triangles()])
		afar.append("%s %d (%d close)" % [kind, room.triangles(false), room.triangles()])
		if room.triangles(false) > AFAR:
			heavy.append("%s %d from the street" % [kind, room.triangles(false)])
		if room.def.has("staff") and room.server() == null:
			empty.append(kind)
		var behind: Vector3 = room.transform * Vector3(0, 1.6, room.depth + 6.0)
		if room.seen_from(behind) or room.seen_from(room.transform * Vector3(20, 1.6, -3.0)) or not room.seen_from(room.transform * Vector3(0, 1.6, -3.0)):
			seen_through.append(kind)
	_t.check(barred.is_empty(), "one can walk up to everything there is to use in all %d kinds (%s)" % [kinds.size(), barred])
	_t.check(heavy.is_empty(), "none is more than %d triangles, the largest %d, nor from the street than %d (%s)" % [TRIANGLES, most, AFAR, heavy])
	print("COST rooms from the street, in triangles: ", ", ".join(afar))
	_t.check(empty.is_empty(), "somebody works in each (not in %s)" % [empty])
	_t.check(seen_through.is_empty(), "each is drawn only from where one sees in at its door (%s)" % [seen_through])
	print("COST the longest step of building a room: %d us" % _rooms.longest_step)


## The shops with a counter: someone serves there who can get out from behind it, and you can get to it.
func _behind_the_counter() -> void:
	var bare: Array[String] = []
	var barred: Array[String] = []
	for counter: Dictionary in _main.shop_counters:
		var place: Dictionary = _rooms.place(counter["shop"])
		if place.is_empty():
			bare.append(counter["shop"])
			continue
		var room: Node3D = await _before(place)
		var clerk: Node3D = _main._clerks.get(counter["shop"])
		if clerk == null or clerk.global_position.distance_to(counter["clerk"]) > 0.5:
			barred.append("%s: nobody serves" % counter["shop"])
		var way: Array = counter["way"]
		for k in way.size() - 1:
			for n in 9:
				var at: Vector3 = (way[k] as Vector3).lerp(way[k + 1], n / 8.0)
				if not _player.fits(at + Vector3.UP * 0.05):
					var where: Vector3 = room.transform.affine_inverse() * at
					barred.append("%s: whoever serves, at (%.2f, %.2f)" % [counter["shop"], where.x, where.z])
		var till: Vector3 = room.transform.affine_inverse() * (counter["counter"] as Vector3)
		if _flat(_nearest(till, _reached(room)), till) > 1.2:
			barred.append("%s: its counter" % counter["shop"])
	_t.check(bare.is_empty(), "each of the %d shops with a counter is furnished (not %s)" % [_main.shop_counters.size(), bare])
	_t.check(barred.is_empty(), "in each one can get to the counter, and out from behind it (%s)" % [barred])


func _shut() -> void:
	var room: Node3D = await _to("books")
	var door: Vector3 = room.transform * Vector3(0, 0.05, 0.0)
	_t.check(_player.fits(door) and room.is_open(), "at noon the bookshop's door is open")
	# From inside, looking in: no street, no city. Turned to the door: all of it.
	_player.global_position = room.transform * Vector3(0, 0.05, 5.0)
	_player.camera_rig.style = &"first"
	var seen := []
	for turn: float in [PI, 0.0]:
		_player.camera_rig.yaw = room.transform.basis.get_euler().y + turn
		_player.camera_rig.snap_to_target()
		for k in 6:
			await _t.get_tree().process_frame
		seen.append([_player.camera_rig._camera.far, _main.city.root_of(room.block).visible, _player.camera_rig._camera.get_cull_mask_value(Plants.LAYER)])
	_player.camera_rig.style = &"follow"
	_t.check(seen[0][0] < 30.0 and not seen[0][1] and not seen[0][2], "with the street behind you only the room is drawn (%s)" % [seen[0]])
	_t.check(seen[1][0] > 300.0 and seen[1][1] and seen[1][2], "with the door before you the street is there (%s)" % [seen[1]])
	_player.global_position = room.transform * Vector3(0, 0.1, -1.6)
	await _t.frames(3)
	_main.day_night.set_time(3.0)
	await _t.frames(3)
	_t.check(not _player.fits(door) and room.server() == null, "at three at night it is shut, with nobody there")
	_main.day_night.set_time(12.0)
	await _t.frames(3)
	_t.check(_player.fits(door) and room.server() != null, "and open again the next day")


## Who is in there is there for you to see, and for as long as you can. (An empty room is still
## built, for when you come nearer.)
func _while_you_look() -> void:
	var room: Node3D = await _to("coffee")
	var everyone := _in_there(room)
	for off: float in [14.0, 9.0]:
		_player.global_position = room.transform * Vector3(34, 0.1, -4.0)
		_player.camera_rig.snap_to_target()
		await _until(func() -> bool: return _in_there(room).is_empty())
		_t.check(everyone.size() > 3 and is_instance_valid(room) and _in_there(room).is_empty(), "out of sight of a coffee house its %d people are not there (%d)" % [everyone.size(), _in_there(room).size()])
		_player.global_position = room.transform * Vector3(0, 0.1, -off)
		_player.camera_rig.snap_to_target()
		var most := 0
		var before := 0
		for k in 600:
			await _t.get_tree().process_frame
			most = maxi(most, _in_there(room).size() - before)
			before = _in_there(room).size()
			if before == everyone.size():
				break
		_t.check(_in_there(room) == everyone and room.server() != null and most == 1, "seen from %d m they are the same ones again, come one by one (%d, at most %d at once)" % [off, before, most])
	# Nobody troubles to move behind your back.
	_player.camera_rig.style = &"first"
	var moved := []
	for turn: float in [0.0, PI]:
		_player.camera_rig.yaw = room.transform.basis.get_euler().y + turn
		_player.camera_rig.snap_to_target()
		await _until(func() -> bool: return room.is_processing() == (turn == PI))
		moved.append(room.is_processing())
	# Over the street it is made of few pieces, before its door of all there are.
	var shown := []
	for off: float in [14.5, 3.0]:
		_player.global_position = room.transform * Vector3(0, 0.1, -off)
		_player.camera_rig.snap_to_target()
		await _until(func() -> bool: return room.close == (off < _rooms.CLOSE))
		shown.append(room.close)
	_player.camera_rig.style = &"follow"
	_t.check(shown == [false, true] and room.triangles(false) < room.triangles(), "a room is as it is once you are close, and lighter from over the street (%s, %d triangles and %d)" % [shown, room.triangles(), room.triangles(false)])
	_t.check(moved == [false, true], "they move while you look in, and not behind your back (%s)" % [moved])
	_t.check(ShaderWarmth._of_a_city().any(func(one: Material) -> bool: return one is ShaderMaterial and one.shader == room.material.shader), "what a room is drawn with is made under the title, with what a street is")


## How long it takes to see which rooms are near, and that none of them is forgotten.
func _what_is_near() -> void:
	var missed: Array[String] = []
	var took := PackedInt32Array()
	var there := 0
	var behind: Array[Dictionary] = []
	for kind: String in ["coffee", "office_lobby", "clothes_beach"]:
		await _to(kind)
		await _t.frames(3)
		var at := _player.global_position
		for k in 40:
			var from := Time.get_ticks_usec()
			_rooms._look(at, _player.camera_rig._camera)
			took.append(Time.get_ticks_usec() - from)
		# (They are begun one a picture.)
		for k in 120:
			if _rooms._coming.is_empty():
				break
			await _t.frames(1)
		for one: Dictionary in _rooms.places:
			if at.distance_to(one["facade"].origin) < _rooms.NEAR:
				if _rooms.named(one["id"]) == null and _rooms.round_the_back(one, at):
					behind.append(one)
					continue
				there += 1
				if _rooms.named(one["id"]) == null:
					missed.append(one["id"])
	took.sort()
	print("COST looking which of %d rooms are near: %d us in the middle, %d at most" % [_rooms.places.size(), took[took.size() / 2], took[-1]])
	_t.check(missed.is_empty() and there > 3, "every room near you is there (%d at three places, not %s)" % [there, missed])
	var late: Array[String] = []
	for one: Dictionary in behind:
		var front: Transform3D = one["facade"]
		_rooms._look(front * Vector3(0, 1.6, _rooms.BACK - 1.0), _player.camera_rig._camera)
		if _rooms.named(one["id"]) == null and not _rooms._coming.any(func(n: int) -> bool: return _rooms.places[n]["id"] == one["id"]):
			late.append(one["id"])
	_t.check(not behind.is_empty() and late.is_empty(), "but for those round the back of which you are, until you come round (%d, too late %s)" % [behind.size(), late])


## Everyone in a room: where they are and what they have on.
func _in_there(room: Node3D) -> Array:
	return (room.staff + room.guests).filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.is_queued_for_deletion()).map(func(one: Node3D) -> Array:
		return [one.position.snapped(Vector3.ONE * 0.01), one._body.shirt])


func _until(what: Callable) -> void:
	for k in 600:
		if what.call():
			return
		await _t.get_tree().process_frame


# --- What you look like --------------------------------------------------------------------------------

func _new_clothes() -> void:
	var room: Node3D = await _to("clothes_smart")
	_t.check(await _up_to(room, "mirror"), "a mirror in a clothes shop is there to be used")
	var money := GameState.money
	var wore: Dictionary = _clothes.worn.duplicate()
	await _press("interact")
	_t.check(_indoors.now.has("mirror") and _player.busy, "before it you try things on")
	var first: Dictionary = _clothes.trying.duplicate(true)
	await _press("cycle")
	_t.check(_clothes.trying != first and not _clothes.trying.is_empty(), "one after the other")
	await _t.frames(25)
	Input.action_press("jump")
	await _t.frames(30)
	Input.action_release("jump")
	await _t.frames(3)
	_t.check(_indoors.now.is_empty() and _clothes.worn == wore and _clothes.trying.is_empty() and GameState.money == money, "what you do not pay for comes off again")
	_t.check(await _up_to(room, "mirror"), "one can go back to the mirror")
	await _press("interact")
	var mirror: RefCounted = _indoors.now["mirror"]
	for k in mirror.choices.size():
		if Clothes.def_of(mirror.choices[mirror.which]["id"])["part"] == "jacket":
			break
		await _press("cycle")
	var price: int = mirror.price()
	await _press("interact")
	_indoors.get_up()
	_t.check(_clothes.worn.has("jacket") and GameState.money == money - price and price > 0, "a jacket is yours for %d" % price)
	var seen: RefCounted = Description.of(_player)
	_t.check(seen.shirt == Clothes.color_of(_clothes.worn["jacket"]), "and is what they would tell the police (%s)" % seen.words())
	_t.check(_player.body()._paint.get_shader_parameter(&"top_color").is_equal_approx(Content.color(seen.shirt)), "and what one sees")
	_clothes.wear("base.beanie:red" if Clothes.exists("base.beanie:red") else _some("hat"))
	_t.check(GameState.hat != "" and Description.of(_player).words().contains(Content.t("suspect_hat", [Content.t("color_" + GameState.hat)])), "so is a hat (%s)" % Description.of(_player).words())
	# The same thing is dearer where the rich live.
	var dear := {}
	for one: Dictionary in _rooms.places:
		if one["room"] == "base.clothes_smart" or one["room"] == "base.clothes_cheap":
			dear[_main.city.plan.district(one["block"])] = true
	var prices: Array = dear.keys().map(func(id: String) -> float: return float(_main.city_cfg["districts"][id].get("prices", 1.0)))
	_t.check(prices.size() < 2 or prices.max() > prices.min(), "clothes cost more in some districts than in others (%s)" % [prices])


func _some(part: String) -> String:
	for id: String in Content.kinds("clothes"):
		var def: Dictionary = Content.kinds("clothes")[id]
		if def["part"] == part:
			return Clothes.piece(id, def["colors"][0])
	return ""


func _hair_and_ink() -> void:
	var room: Node3D = await _to("barber")
	var place := "chair" if room.spots.any(func(s: Dictionary) -> bool: return s["kind"] == "chair") else "mirror"
	_t.check(await _up_to(room, place), "the barber has a chair for you")
	await _press("interact")
	var cut: String = _clothes.hair["cut"]
	await _press("cycle")
	await _t.frames(25)
	Input.action_press("move_right")
	await _t.frames(6)
	Input.action_release("move_right")
	await _t.frames(3)
	_t.check(not _indoors.now.is_empty(), "a push aside is the next colour, not a way out of the chair")
	await _press("interact")
	_t.check(_clothes.hair["cut"] != cut and _clothes.hair["color"] != "black_brown", "a new cut and a new colour (%s, %s)" % [_clothes.hair["cut"], _clothes.hair["color"]])
	_indoors.get_up()
	room = await _to("tattoo")
	place = "chair" if room.spots.any(func(s: Dictionary) -> bool: return s["kind"] == "chair") else "mirror"
	_t.check(await _up_to(room, place), "so has the tattooist")
	await _press("interact")
	var price: int = _indoors.now["mirror"].price()
	var money := GameState.money
	await _press("interact")
	_indoors.get_up()
	_t.check(_clothes.ink["left_arm"] == 1 and GameState.money == money - price and price > 0, "a drawing stays in your arm, for %d" % price)
	_t.check(_player.body()._paint.get_shader_parameter(&"inked").x == 1.0 and _player.body()._paint.get_shader_parameter(&"motifs") != null, "where one sees it")


# --- What you do there -----------------------------------------------------------------------------------

func _a_drink() -> void:
	var room: Node3D = await _to("bar")
	_t.check(await _up_to(room, "sit"), "there is a free seat at the bar")
	var stood := _player.global_position
	GameState.energy = 40.0
	await _press("interact")
	await _t.frames(3)
	_t.check(_indoors.now.get("kind", "") == "sit" and _player.body().pose == "sit", "you sit down")
	var money := GameState.money
	_t.check(_camera_roll() == 0.0, "with a clear head the view is level")
	for k in 3:
		await _press("interact")
	_t.check(GameState.energy > 40.0 and GameState.money < money, "you order from there (%d energy for $%d)" % [GameState.energy - 40.0, money - GameState.money])
	_t.check(_indoors.head > 0.4, "three lagers go to the head (%.2f)" % _indoors.head)
	var most := 0.0
	var astray := 0.0
	for k in 120:
		await _t.frames(1)
		most = maxf(most, absf(_camera_roll()))
		astray = maxf(astray, absf(_player.sway))
	_t.check(most > 0.005 and astray > 0.1, "the view sways with it, and your step (%.3f rad, %.2f)" % [most, astray])
	Input.action_press("jump")
	await _t.frames(30)
	Input.action_release("jump")
	await _t.frames(2)
	_t.check(_indoors.now.is_empty() and not _player.busy and _flat(_player.global_position, stood) < 0.6, "and up again, where you stood before")
	_indoors.head = 0.0001
	await _t.frames(10)
	_t.check(_indoors.head == 0.0 and _player.sway == 0.0, "it wears off")


func _camera_roll() -> float:
	return _player.camera_rig._camera.rotation.z


func _training() -> void:
	var room: Node3D = await _to("gym")
	GameState.energy = 100.0
	_t.check(await _up_to(room, "press"), "a bench is free at the gym")
	await _press("interact")
	_t.check(_indoors.now.is_empty(), "but not without a day pass")
	_t.check(await _up_to(room, "till"), "which is sold at the counter")
	for k in _indoors.offers(room).size():
		if _indoors._asked_for(room, _indoors.offers(room)).get("does", "") == "pass":
			break
		await _press("cycle")
	await _press("interact")
	_t.check(await _up_to(room, "press"), "back to the bench")
	var before: float = _main.systems["skills"].practice[&"strength"]
	await _press("interact")
	_t.check(_indoors.now.get("kind", "") == "press", "with a pass you lie down to it")
	await _in_time(6)
	_t.check(_indoors.now.has("beat") and _indoors.now["beat"].hits >= 5, "lifting in time (%d of 6)" % (_indoors.now["beat"].hits if _indoors.now.has("beat") else 0))
	var after: float = _main.systems["skills"].practice[&"strength"]
	_t.check(after > before and GameState.energy < 100.0, "makes you stronger and tired (%.1f more practice, %d energy left)" % [after - before, GameState.energy])
	var hits: int = _indoors.now["beat"].hits
	while _indoors.now["beat"].off() < 0.35:
		await _t.frames(1)
	await _press("interact")
	_t.check(_indoors.now["beat"].hits == hits and _main.systems["skills"].practice[&"strength"] == after, "out of time it does nothing")
	_indoors.get_up()


## So many times on the beat.
func _in_time(times: int) -> void:
	for k in times:
		var beat: RefCounted = _indoors.now["beat"]
		for n in 400:
			if beat.phase > 0.9 or beat.phase < 0.03:
				break
			await _t.frames(1)
		await _press("interact")
		await _t.frames(30)


func _a_film() -> void:
	var room: Node3D = await _to("cinema")
	_t.check(await _up_to(room, "till"), "the cinema has somebody at the counter")
	for k in _indoors.offers(room).size():
		if _indoors._asked_for(room, _indoors.offers(room)).get("does", "") == "pass":
			break
		await _press("cycle")
	await _press("interact")
	_t.check(await _up_to(room, "sit"), "and a free seat")
	await _press("interact")
	await _t.frames(5)
	_t.check(_indoors.now.get("kind", "") == "sit", "with a ticket you sit down")
	var film: SubViewport = _indoors.film
	_t.check(film != null and film.render_target_update_mode == SubViewport.UPDATE_ALWAYS and room.material.get_shader_parameter(&"film") != null, "a film is on (%s)" % (film.title() if film else ""))
	_indoors.get_up()
	await _to("books")
	await _t.frames(14)
	_t.check(film.render_target_update_mode == SubViewport.UPDATE_DISABLED, "with nobody there it costs nothing")


func _a_flat() -> void:
	var room: Node3D = await _to("flat")
	_t.check(not await _up_to(room, "bed"), "somebody else's bed is not yours to sleep in")
	_t.check(await _up_to(room, "till"), "the flat is let by whoever stands there")
	var money := GameState.money
	await _press("interact")
	await _t.frames(3)
	_t.check(_indoors.rents(room.id) and GameState.money < money and room.server() == null, "it is yours for a week, and they leave you to it")
	_main.day_night.set_time(23.0)
	await _t.frames(3)
	_player.global_position = room.transform * Vector3(0, 0.05, -1.6)
	room.keep_hours()
	await _t.frames(2)
	_t.check(_player.fits(room.transform * Vector3(0, 0.05, 0.0)), "you get in at night")
	_t.check(await _up_to(room, "bed"), "the bed is yours")
	var day: int = _main.day_night.day
	await _press("interact")
	_t.check(_main.day_night.day == day + 1 and absf(_main.day_night.time_of_day - 7.0) < 0.1, "and you sleep in it till morning")
	_main.day_night.day += 7
	_t.check(not _indoors.rents(room.id), "for as long as you have paid")


func _up_the_lift() -> void:
	var room: Node3D = await _to("office_lobby")
	_t.check(await _up_to(room, "lift"), "an office has a lift")
	await _press("interact")
	await _t.frames(30)
	var roof := _player.global_position.y
	_t.check(roof > 5.0 and _player.is_on_floor(), "it takes you up to the roof (%.1f m)" % roof)
	_t.check(_indoors.spot.get("kind", "") == "lift_down", "where it waits for you")
	await _press("interact")
	await _t.frames(14)
	_t.check(_rooms.at(_player.global_position) != null and _player.global_position.y < 2.0, "and back down into the lobby")


## A gun drawn in a room full of people.
func _a_gun() -> void:
	var room: Node3D = await _to("coffee")
	for day in range(_main.day_night.day, _main.day_night.day + 60):
		_main.day_night.day = day
		if _main.systems["robbery"].nature_of(room.id) == "gives" and not _main.systems["robbery"].bars(room.id):
			break
	_t.check(await _up_to(room, "till"), "a coffee house has a till")
	var guests: Array = room.guests.filter(func(one: Variant) -> bool: return is_instance_valid(one))
	var money := GameState.money
	GameState.report_crime("brandish", _player.global_position, _player)
	await _t.frames(6)
	var up := guests.filter(func(one: Node3D) -> bool: return one._body.pose == "hands_up").size()
	var off := guests.filter(func(one: Node3D) -> bool: return one.state != "stand").size()
	_t.check(guests.size() > 1 and up + off == guests.size() and up > 0, "at the sight of a gun %d of %d guests put their hands up and %d run" % [up, guests.size(), off])
	_t.check(not _main.systems["robbery"].now.is_empty(), "and at the counter it is a robbery")
	await _t.frames(400)
	_t.check(GameState.money > money, "the till pays ($%d)" % (GameState.money - money))
	_t.check(_main.systems["robbery"].bars(room.id), "and they do not serve you after that")
	_main.wanted.clear()


# --- Kept ---------------------------------------------------------------------------------------------------

func _kept() -> void:
	_player.get_up()
	var worn: Dictionary = _clothes.worn.duplicate()
	var hair: Dictionary = _clothes.hair.duplicate()
	var ink: Dictionary = _clothes.ink.duplicate()
	var data: Dictionary = JSON.parse_string(JSON.stringify(_main.build_save_data()))
	_main.apply({})
	_t.check(_clothes.worn == Clothes.START and _clothes.ink["left_arm"] == 0, "a new game starts in a shirt and jeans")
	_main.apply(data)
	_t.check(_clothes.worn == worn and _clothes.hair == hair and _clothes.ink == ink, "a saved one has what you wore, your hair and your ink")
	# A save from when a shirt was all there was.
	data["systems"].erase("clothes")
	data["systems"].erase("indoors")
	data["stats"]["outfit"] = "red"
	data["stats"]["wardrobe"] = ["blue", "red", "olive"]
	_main.apply(data)
	_t.check(_clothes.color_of(_clothes.worn["top"]) == "red" and GameState.seen_in() == "red", "an old save has its shirt on")
	var shirts: Array = _clothes.owned.filter(func(one: String) -> bool: return Clothes.def_of(one)["part"] == "top").map(func(one: String) -> String: return Clothes.color_of(one))
	_t.check("blue" in shirts and "red" in shirts and "olive" in shirts, "and all of them in the wardrobe (%s)" % [shirts])
