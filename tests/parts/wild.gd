extends RefCounted
## Animals (core/wildlife.gd, animal.gd and what they are made of) and going after them
## (core/hunting.gd, ranger_hut.gd, animal_signs.gd), as you would see it: a herd in a field
## that runs when you come too near or the wind tells on you, one that stands its ground, a
## dog at somebody's heel, and what the ranger makes of what you bring. None come out by
## themselves but where that is what is looked at, and the wind stands still.

const AnimalBody := preload("res://core/animal_body.gd")
const Dog := preload("res://core/dog.gd")
const HitVolumes := preload("res://core/hit_volumes.gd")
const Strangers := preload("res://core/strangers.gd")
const TrafficCar := preload("res://core/traffic_car.gd")
const Wind := preload("res://core/wind.gd")

const MORNING := 9.0
## A bit of pavement by a road none of the region's own cars stand in.
const PAVEMENT := Vector3(59.65, 0.15, 26.0)

var _t: Node
var _main: Node
var _wild: Node
var _hunting: Node
var _player: Node3D
var _field := Vector3.INF
var _crimes: Array[String] = []
var _said: Array[String] = []
var _noted: Array[String] = []


func run(t: Node) -> void:
	_t = t
	GameState.crime.connect(_on_crime)
	GameState.subtitle.connect(_hear)
	GameState.notice.connect(_read)
	AnimalBody.at_once = true
	await _world()
	_bodies()  # (after it: the region's own animals come with it)
	await _shy()
	await _by_the_wind()
	await _birds()
	await _stands_its_ground()
	await _each_other()
	await _dogs()
	await _by_car()
	await _by_picture()
	await _by_rifle()
	await _tracks()
	await _kept()
	await _rangers()
	await _come_and_go()
	AnimalBody.at_once = false
	GameState.crime.disconnect(_on_crime)
	GameState.subtitle.disconnect(_hear)
	GameState.notice.disconnect(_read)
	Engine.time_scale = 1.0


func _on_crime(kind: String, _where: Vector3, _by: Node) -> void:
	_crimes.append(kind)


func _hear(_who: String, text: String) -> void:
	_said.append(text)


func _read(text: String) -> void:
	_noted.append(text)


func _until(what: Callable, seconds: float) -> bool:
	for n in ceili(seconds * 20.0 / Engine.time_scale):
		if what.call():
			return true
		await _t.frames(3)
	return what.call()


# --- Bodies ----------------------------------------------------------------------------------

func _bodies() -> void:
	var kinds: Dictionary = Content.kinds("animals")
	_t.check(kinds.size() >= 14, "there are %d kinds of animals" % kinds.size())
	var wrong: Array[String] = []
	var off_ground: Array[String] = []
	var most := 0
	for def: Dictionary in kinds.values():
		var body := AnimalBody.new()
		body.setup(def, true, 0, 50.0)
		var mesh: ArrayMesh = body.skin_node.mesh
		if mesh == null or mesh.get_surface_count() != 1 or mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_BONES == 0:
			wrong.append(def["id"])
			body.free()
			continue
		most = maxi(most, mesh.surface_get_array_index_len(0) / 3)
		# Whatever its gait, on every moment of it a foot is on the ground and none is in it.
		for what: StringName in [&"stand", &"graze", &"walk", &"trot"]:
			if body.shape.legs.is_empty() or (what in [&"walk", &"trot"] and not def["moves"].has(String(what))):
				continue
			for k in 12:
				body._changing = 0.0
				body.doing = what
				body.act(what, 1.0, 0.04, false)
				var lowest := INF
				for leg: Dictionary in body.shape.legs:
					var toe: int = leg["bones"][-1]
					lowest = minf(lowest, (body.get_bone_global_pose(toe) * (leg["points"][-1] - body.shape.at[toe])).y)
				if absf(lowest) > 0.09 * body.shape.height + 0.02:
					off_ground.append("%s %s %.2f" % [def["id"], what, lowest])
					break
		body.free()
	_t.check(wrong.is_empty(), "each has a skin of its own on bones, and is one draw %s" % [wrong])
	_t.check(most < 5000, "none has more than %d triangles from near" % most)
	_t.check(off_ground.is_empty(), "standing, grazing, walking and trotting their feet are on the ground %s" % [off_ground])


# --- In the country --------------------------------------------------------------------------

func _world() -> void:
	_main = await _t.world()
	_wild = _main.systems["wildlife"]
	_wild.process_mode = Node.PROCESS_MODE_INHERIT
	_wild.closed = true
	_hunting = _main.systems["hunting"]
	_player = _main.player
	_main.weather.forced = "clear"
	_main.weather._rain = 0.0
	_main.day_night.paused = true
	_main.day_night.set_time(MORNING)
	_field = _somewhere(&"field")
	await _put_you(_field)


## The first open place of a kind, well away from towns and water, that is as good all round.
func _somewhere(what: StringName, room := 45.0) -> Vector3:
	for ring in range(8, 110):
		for k in 24:
			var at := Vector3(cos(k * TAU / 24.0), 0.0, sin(k * TAU / 24.0)) * ring * 30.0
			var fits := func(way: Vector3) -> bool: return _wild.habitat(at.x + way.x * room, at.z + way.z * room) == what
			if fits.call(Vector3.ZERO) and _wild.away_from_town(at) and [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK].all(fits):
				at.y = _wild.ground(at.x, at.z)
				return at
	return Vector3.INF


func _put_you(at: Vector3) -> void:
	_main.terrain.build_near_now(at)
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(at.x, _wild.ground(at.x, at.z) + 0.3, at.z)
	await _t.frames(30)


## So many of a kind there and nothing else, none of them about to walk off.
func _herd(id: String, at: Vector3, count := 1) -> Array:
	for one in _wild.animals.duplicate():
		_wild.take_in(one)
	_wild.noises.clear()  # (what the last ones heard is no business of theirs)
	var out: Array = _wild.bring(id, Vector3(at.x, _wild.ground(at.x, at.z), at.z), count)
	for one: Node3D in out:
		one.kept = true
		one._dice.seed = 8  # (the same whims in every run: theirs hang on the number of the node)
	return out


## Which way the wind goes, along the ground.
func _downwind() -> Vector3:
	return Wind.now.normalized()


func _shy() -> void:
	_t.check(_field != Vector3.INF, "there is open country in Bayport (%s)" % _field.round())
	var across := _downwind().rotated(Vector3.UP, PI * 0.5)
	var deer := _herd("base.deer", _field + across * 75.0, 4)
	await _t.frames(90)
	_t.check(deer.all(func(one: Node3D) -> bool: return one.state == &"about"), "deer 75 m off mind their own business")
	var before: float = deer[0].global_position.distance_to(_player.global_position)
	await _put_you(deer[0].global_position - across * 14.0)
	var began: Vector3 = _player.global_position
	var ran: bool = await _until(func() -> bool: return deer.all(func(one: Node3D) -> bool: return one.state == &"flee"), 2.0)
	_t.check(ran, "come within 14 m and all four run (you were %.0f m away)" % before)
	await _t.frames(180)
	var gaps := deer.map(func(one: Node3D) -> float: return one.global_position.distance_to(began))
	_t.check(gaps.min() > 20.0, "away from you: %.0f m off after three seconds" % gaps.min())
	var calm: bool = await _until(func() -> bool: return deer[0].state == &"about", 30.0)
	_t.check(calm, "and far enough off they calm down")


func _by_the_wind() -> void:
	await _put_you(_field)
	var with_wind := _downwind()
	var deer := _herd("base.deer", _field - with_wind * 47.0)
	await _t.frames(120)
	_t.check(deer[0].state == &"about", "standing still with the wind from it, a deer 47 m off knows nothing of you")
	deer = _herd("base.deer", _field + with_wind * 47.0)
	var knows: bool = await _until(func() -> bool: return deer[0].state != &"about", 3.0)
	_t.check(knows, "with the wind from you it has your scent at the same distance (%s)" % deer[0].state)
	deer = _herd("base.deer", _field - with_wind * 62.0)
	await _t.frames(30)
	GameState.report_crime("gunfire", _field, null)
	var heard: bool = await _until(func() -> bool: return deer[0].state == &"flee", 2.0)
	_t.check(heard, "a shot sends one running 62 m off")


func _birds() -> void:
	await _put_you(_field)
	var pigeons := _herd("base.pigeon", _field + Vector3(20, 0, 0), 5)
	await _t.frames(60)
	_t.check(pigeons.all(func(one: Node3D) -> bool: return one.state == &"about"), "pigeons feed 20 m off")
	await _put_you(pigeons[0].global_position + Vector3(1.6, 0, 0))
	var up: bool = await _until(func() -> bool: return pigeons.all(func(one: Node3D) -> bool: return one.state == &"fly"), 2.0)
	_t.check(up, "and are all in the air before you are among them")
	await _t.frames(75)
	var high := pigeons.map(func(one: Node3D) -> float: return one.global_position.y - _wild.ground(one.global_position.x, one.global_position.z))
	_t.check(high.min() > 1.0, "%.1f m up a moment later" % high.min())
	Engine.time_scale = 4.0
	var down: bool = await _until(func() -> bool: return pigeons.all(func(one: Node3D) -> bool: return one.state != &"fly"), 60.0)
	Engine.time_scale = 1.0
	_t.check(down and pigeons[0].global_position.distance_to(_player.global_position) > 20.0, "they come down again somewhere else (%s)" % [pigeons.map(func(one: Node3D) -> String: return one.state)])


func _stands_its_ground() -> void:
	await _put_you(_field)
	GameState.health = GameState.MAX_HEALTH
	var beast: Node3D = _herd("bayport.alligator", _field + Vector3(7.5, 0, 0))[0]
	var warned: bool = await _until(func() -> bool: return beast.state == &"warn", 2.0)
	_t.check(warned, "an alligator lets you know you are near enough")
	await _t.frames(90)
	_t.check(beast.state == &"warn" and GameState.health == GameState.MAX_HEALTH, "and does nothing if you come no nearer")
	await _put_you(_field - Vector3(12, 0, 0))
	var calm: bool = await _until(func() -> bool: return beast.state == &"about", 3.0)
	_t.check(calm, "back off and it lets you be")
	beast = _herd("bayport.alligator", _field)[0]
	beast.asleep = false
	await _put_you(_field + Vector3(3, 0, 0))
	var hurt: bool = await _until(func() -> bool: return GameState.health < GameState.MAX_HEALTH, 6.0)
	_t.check(hurt and GameState.health > 0.0, "stand next to it and it goes for you (%.0f health left)" % GameState.health)
	GameState.health = GameState.MAX_HEALTH
	var over: bool = await _until(func() -> bool:
		GameState.health = GameState.MAX_HEALTH
		return not beast.state in [&"attack", &"warn"], 20.0)
	_t.check(over, "and having made its point it leaves you alone")
	# A cat that hunts waits for a back that is turned.
	_wild.take_in(beast)
	await _put_you(_field)
	_player.set_facing(-PI * 0.5)  # (looking to +X)
	var cat: Node3D = _herd("bayport.cougar", _field + Vector3(12, 0, 0))[0]
	await _until(func() -> bool: return cat.state == &"warn", 2.0)
	var left: bool = await _until(func() -> bool: return cat.state == &"flee", 9.0)
	_t.check(left and GameState.health == GameState.MAX_HEALTH, "face a cougar and stand still, and it thinks better of it (%s)" % cat.state)
	await _put_you(_field)
	_player.set_facing(PI * 0.5)
	cat = _herd("bayport.cougar", _field + Vector3(12, 0, 0))[0]
	var sprang: bool = await _until(func() -> bool: return GameState.health < GameState.MAX_HEALTH, 12.0)
	_t.check(sprang, "turn your back on it and it does not")
	GameState.health = GameState.MAX_HEALTH
	_wild.take_in(cat)


## What eats and what is eaten, and what people make of one that bites.
func _each_other() -> void:
	await _put_you(_field)
	var rabbit: Node3D = _herd("base.rabbit", _field + Vector3(28, 0, 0))[0]
	var fox: Node3D = _wild.bring("base.fox", rabbit.global_position + Vector3(0, 0, 38), 1)[0]
	fox.kept = true
	fox._dice.seed = 8
	Engine.time_scale = 4.0
	var after: bool = await _until(func() -> bool: return fox.state == &"stalk", 60.0)
	_t.check(after, "a fox goes after a rabbit (%s, %.0f m from it, and it %s)" % [fox.state, fox.global_position.distance_to(rabbit.global_position), rabbit.state])
	# (From close by: if the walk there takes it too long it gives up, and the two of them stand.)
	var near := rabbit.global_position + Vector3(0, 0, 16)
	fox.global_position = Vector3(near.x, _wild.ground(near.x, near.z), near.z)
	var ran: bool = await _until(func() -> bool: return rabbit.state == &"flee", 40.0)
	_t.check(ran, "that runs for it (%s)" % rabbit.state)
	Engine.time_scale = 1.0
	var beast: Node3D = _herd("bayport.alligator", _field + Vector3(25, 0, 0))[0]
	var dice := RandomNumberGenerator.new()
	dice.seed = 8
	var there: Vector3 = beast.global_position + Vector3(0, 0, 4.5)
	there.y = _wild.ground(there.x, there.z)
	var someone := Strangers.make(_main, _main.npc_root, dice, there)
	var off: bool = await _until(func() -> bool: return someone.state == "flee", 4.0)
	_t.check(off, "someone near an alligator that shows its teeth runs (%s, it %s)" % [someone.state, beast.state])
	someone.free()
	_wild.take_in(beast)


# --- In town ---------------------------------------------------------------------------------

func _dogs() -> void:
	await _put_you(PAVEMENT + Vector3(0, 0, 14))
	for one in _wild.animals.duplicate():
		_wild.take_in(one)
	_player.set_facing(0.0)
	var dice := RandomNumberGenerator.new()
	dice.seed = 3
	var whose := Strangers.make(_main, _main.npc_root, dice, PAVEMENT)
	whose.do({"way": [PAVEMENT + Vector3(0, 0, -12)], "seconds": 600.0})
	var dog: Node3D = Dog.new()
	dog.setup(1, whose)
	_main.add_child(dog)
	dog.global_position = PAVEMENT
	await _t.frames(180)
	_t.check(dog.is_in_group("animal") and dog.global_position.distance_to(whose.global_position) < 1.3 and dog._lead.visible, "a dog on a lead walks at heel")
	var sat: bool = await _until(func() -> bool: return dog.body.doing == &"sit", 20.0)
	_t.check(sat, "and sits when its owner stands")
	_wild._said.clear()
	await _put_you(dog.global_position + Vector3(0, 0, 6))
	await _t.frames(60)
	_t.check(not _wild._said.has("sounds/bark.wav"), "it has nothing against someone walking by")
	var tail: int = dog.body.shape.tail[0]
	var wagged := {}
	for n in 20:
		await _t.frames(3)
		wagged[snappedf(dog.body.get_bone_pose_rotation(tail).get_euler().y, 0.05)] = true
	_t.check(wagged.size() > 2, "with a wag of its tail")
	_player.crouching = true
	var barked: bool = await _until(func() -> bool: return _wild._said.has("sounds/bark.wav"), 6.0)
	_t.check(barked and dog.state == &"alert", "but barks at someone who creeps about")
	_player.crouching = false
	whose.free()
	await _t.frames(2)
	_t.check(not is_instance_valid(dog) or dog.is_queued_for_deletion(), "nobody's dog is left behind")


func _by_car() -> void:
	var lanes: RefCounted = _main.traffic.lanes
	for car: Node in _main.traffic.get_children():
		if car is TrafficCar:
			car.queue_free()
	_main.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	await _t.frames(3)
	var lane := 0
	for other: int in lanes.lengths.size():
		if lanes.kinds[other] == load("res://core/lanes.gd").STREET and lanes.lengths[other] > lanes.lengths[lane]:
			lane = other
	await _put_you(lanes.point_at(lane, 30.0) + Vector3(40, 0, 40))
	var at: Vector3 = lanes.point_at(lane, 2.0)
	var car: Node3D = TrafficCar.new()
	car.setup(_main.traffic, "base.hatchback", Content.vehicles["base.hatchback"], lane, lanes.next_point(lane, at), at, 9.0)
	car.runs_reds = true
	_main.add_child(car)
	var deer: Node3D = _herd("base.deer", lanes.point_at(lane, lanes.lengths[lane] - 6.0))[0]
	deer.set_process(false)
	_wild.process_mode = Node.PROCESS_MODE_DISABLED  # (it stays there, whatever comes)
	deer._on_road = _wild.on_road(deer.global_position)
	# (Having waited a while it may go round it: what counts is that it stood before it.)
	var nearest := INF
	var stood := false
	for n in 600:
		await _t.get_tree().physics_frame
		nearest = minf(nearest, car.global_position.distance_to(deer.global_position))
		stood = car.speed < 0.3 and nearest < 12.0
		if stood:
			break
	_t.check(deer._on_road and stood and nearest > 2.0, "a driver stops for a deer in the road (on it: %s, stood: %s, %.1f m from it, now at %.1f m/s)" % [deer._on_road, stood, nearest, car.speed])
	car.free()
	_main.traffic.process_mode = Node.PROCESS_MODE_INHERIT
	_wild.process_mode = Node.PROCESS_MODE_INHERIT
	_crimes.clear()
	deer.struck(Vector3(0, 0, -15), _player)
	_t.check(deer.state == &"thrown", "hit by a car it goes off its feet")
	var lies: bool = await _until(func() -> bool: return deer.state == &"down", 5.0)
	_t.check(lies and _crimes.is_empty(), "and does not get up at 54 km/h; that is no crime")
	_t.check(_hunting.bag.is_empty() and not deer.can_interact(_player), "nor anything to put a tag on")
	_wild.take_in(deer)


# --- Pictures --------------------------------------------------------------------------------

## Which way from an animal someone can stand `far` off with nothing in between, and as well on
## the other side of it; it is turned to face there.
func _in_the_open(one: Node3D, far: float) -> Vector3:
	for k in 32:
		var way := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 32.0)
		if HitVolumes.clear(_main, _eye(one, way * far), one.middle()) and HitVolumes.clear(_main, _eye(one, way * -far), one.middle()):
			one._heading = atan2(-way.x, -way.z)
			one.rotation.y = one._heading
			return way
	return Vector3.INF


## The eye of someone standing so far from it, on the ground that is there.
func _eye(one: Node3D, off: Vector3) -> Vector3:
	var at: Vector3 = one.global_position + off
	return Vector3(at.x, _wild.ground(at.x, at.z) + 1.6, at.z)


func _picture(of: Node3D, eye: Vector3, fov: float) -> void:
	_hunting.picture_taken(Transform3D(Basis.IDENTITY, eye).looking_at(of.middle()), fov, 16.0 / 9.0)


func _by_picture() -> void:
	await _put_you(_field)
	_hunting.restore({})
	var deer: Node3D = _herd("base.deer", _field + _downwind() * -40.0)[0]
	var face := _in_the_open(deer, 24.0)
	_t.check(face != Vector3.INF, "there is a place to stand before a deer in a field, and one behind it")
	if face == Vector3.INF:
		return
	_picture(deer, deer.middle() + Vector3(0, 60, 0) + face * 200.0, 62.0)
	_t.check(_hunting.book.is_empty(), "a dot in the distance is no picture of a deer")
	_picture(deer, _eye(deer, face * 24.0), 62.0)
	var small: int = _hunting.book.get("base.deer", {}).get("photo", 0)
	_picture(deer, _eye(deer, face * 24.0), 18.0)
	var large: int = _hunting.book.get("base.deer", {}).get("photo", 0)
	_t.check(small > 0 and large > small + 20 and _hunting.stars(large) >= 3, "through the long lens it is a better one (%d, then %d of 100)" % [small, large])
	_picture(deer, _eye(deer, face * -24.0), 18.0)
	_t.check(_hunting.book["base.deer"]["photo"] == large and _noted[-1].contains("out of 5"), "one from behind does not beat it, and you are told so (%s)" % _noted[-1])
	var worth: int = _hunting.pictures_worth()
	GameState.money = 0
	_hunting.deal("pictures")
	_t.check(worth > 0 and GameState.money == worth and _hunting.pictures_worth() == 0, "the ranger pays %d for it, once" % worth)
	var phone: Control = _main.phone
	phone.toggle()
	phone._open_app("journal")
	await _t.frames(4)
	var said := PackedStringArray()
	for label: Label in phone._screens["journal"].find_children("*", "Label", true, false):
		said.append(label.text)
	_t.check("Deer" in said and "?" in said and not "Hill cougar" in said, "the journal on the phone has it by name, and not what you have never met")
	phone._screens["journal"]._open_page("base.deer")
	await _t.frames(4)
	_t.check(phone._screens["journal"]._list.get_child_count() >= 5, "and a page about it")
	phone.toggle()


# --- By rifle --------------------------------------------------------------------------------

## A shot from `from` at a part of it, as the gun's own line would have it.
func _shoot(at: Node3D, from: Vector3, aim: Vector3, damage: float) -> Dictionary:
	var hit := HitVolumes.ray(_main, from, from + (aim - from) * 1.5, [_player])
	if not hit.is_empty() and hit["who"] == at:
		_main.systems["shots"].hurt(at, hit["part"], damage * (3.0 if hit["part"] == &"head" else 1.0), _player, hit["at"])
	return hit


func _by_rifle() -> void:
	await _put_you(_field)
	_hunting.restore({})
	_main.wanted.stars = 0
	_wild.process_mode = Node.PROCESS_MODE_DISABLED
	var spot := _field + Vector3(24, 0, 0)
	var deer: Node3D = _herd("base.deer", spot)[0]
	deer._heading = 0.0  # (side on: facing away, it has its body between you and its head)
	deer.rotation.y = 0.0
	_crimes.clear()
	var from: Vector3 = _player.global_position + Vector3.UP * 1.6
	var hit := _shoot(deer, from, deer.body.mouth().lerp(deer.body.place(deer.body.shape.bone(&"head"), deer.body.shape.at[deer.body.shape.bone(&"head")]), 0.5), 40.0)
	_t.check(hit.get("who") == deer and hit["part"] == &"head", "a rifle's line meets the head it is aimed at (%s)" % hit.get("part", "nothing"))
	_t.check(deer.state == &"down" and _crimes == ["poaching"] and _hunting.bag.is_empty(), "shot without a licence: down, and poaching (%s)" % [_crimes])
	_t.check(not deer.can_interact(_player), "with nothing to be had from it")
	# The hut.
	GameState.money = 1000
	_hunting.wrongs = 1
	_t.check(_hunting.offers()[0][0] == "fine" and _hunting.offers().size() == 1, "a ranger who heard it talks of nothing but the fine")
	_hunting.deal("fine")
	_t.check(GameState.money == 1000 - _hunting.FINE and _hunting.offers().any(func(one: Array) -> bool: return one[0] == "licence"), "that paid, there is a licence to be had")
	_hunting.deal("licence")
	_t.check(_hunting.licensed(), "and you have one")
	_crimes.clear()
	deer = _herd("base.deer", spot)[0]
	hit = _shoot(deer, from, deer.middle(), 200.0)
	_t.check(hit.get("who") == deer, "nothing but the deer is in the way, whatever lay there before (%s)" % [hit.get("who", "nothing")])
	_t.check(deer.state == &"down" and _crimes.is_empty(), "with it, in June, a deer is yours to shoot (%s)" % [_crimes])
	for i in 400:  # (first it falls)
		if not deer.body.falls():
			break
		deer.step(1.0 / 60.0, true)
	var yours: bool = deer.is_in_group("interactable") and deer.can_interact(_player)
	_t.check(yours, "and to put your tag on")
	if yours:
		deer.interact(_player)
	_t.check(not deer.can_interact(_player), "once")
	var clean: int = _hunting.bag[0]["worth"] if not _hunting.bag.is_empty() else 0
	deer = _herd("base.deer", spot)[0]
	deer.size = 1.0
	for n in 4:
		_main.systems["shots"].hurt(deer, &"limb", 25.0, _player, deer.middle())
	_t.check(deer.prize != null and deer.prize.quality < 0.6, "four shots where one would do spoil it (%.2f)" % (deer.prize.quality if deer.prize else 0.0))
	var cat: Node3D = _herd("bayport.cougar", spot)[0]
	_shoot(cat, from, cat.middle(), 500.0)
	_t.check(_crimes == ["poaching"], "a cougar is protected, licence or not")
	_crimes.clear()
	var duck: Node3D = _herd("base.duck", spot)[0]
	_main.systems["shots"].hurt(duck, &"torso", 50.0, _player, duck.middle())
	_t.check(_crimes == ["poaching"], "and ducks are out of season in June")
	_crimes.clear()
	var beast: Node3D = _herd("bayport.cougar", spot)[0]
	beast._threat = _player
	beast._attack()
	_main.systems["shots"].hurt(beast, &"torso", 500.0, _player, beast.middle())
	_t.check(_crimes.is_empty(), "one that was coming for you is another matter")
	GameState.money = 0
	_hunting.deal("bag")
	_t.check(clean > 100 and GameState.money == clean and _hunting.bag.is_empty(), "the hut pays %d for the first" % clean)
	var hut: Node3D = _hunting.hut
	_t.check(hut.trophies.has("base.deer"), "and its head is on the wall")
	_t.check(hut.yard != null and hut.open(), "where a ranger stands at the counter")
	if hut.yard:
		_said.clear()
		await _put_you(hut.counter.global_position + hut.yard.global_basis.z * 1.6)
		var spoke: bool = await _until(func() -> bool: return not _said.is_empty(), 3.0)
		_t.check(spoke and _player.focus == hut.counter, "comes up to you with something to say (%s)" % [_said])
	for one in _wild.animals.duplicate():
		_wild.take_in(one)
	_wild.process_mode = Node.PROCESS_MODE_INHERIT


func _tracks() -> void:
	await _put_you(_field)
	var signs: Node3D = _hunting.signs
	signs.clear()
	var deer := _herd("base.deer", _field + _downwind() * -60.0)
	var prints: Array = signs.prints
	await _until(func() -> bool: return signs._to_lay.is_empty(), 3.0)
	_t.check(prints.size() > 12, "a deer has left a trail of %d prints" % prints.size())
	if prints.is_empty():
		return
	var first: Vector3 = prints[0]["at"]
	var last: Vector3 = prints[-1]["at"]
	_t.check(last.distance_to(deer[0].global_position) < 6.0 and first.distance_to(deer[0].global_position) > 12.0, "that leads to it, from %.0f m away" % first.distance_to(deer[0].global_position))
	_t.check((prints[0]["way"] as Vector3).dot((prints[4]["at"] - first).normalized()) > 0.3, "each points the way it went")
	await _put_you(first)
	_noted.clear()
	await _t.frames(30)
	_t.check(_noted.is_empty(), "walking over them you see nothing")
	_player.crouching = true
	var read: bool = await _until(func() -> bool: return not _noted.is_empty(), 2.0)
	_player.crouching = false
	_t.check(read and _noted[0].begins_with("Deer"), "crouching down you read whose they are (%s)" % ["".join(_noted)])


func _kept() -> void:
	_hunting.restore({"licence": 12, "wrongs": 1, "bag": [{"kind": "base.boar", "worth": 90}, {"kind": "base.unicorn", "worth": 9}], "book": {"base.fox": {"photo": 61, "paid": 20, "shot": 0, "best": 0}}})
	var kept: Dictionary = JSON.parse_string(JSON.stringify(_hunting.save()))
	_hunting.restore({})
	_t.check(_hunting.book.is_empty() and not _hunting.licensed(), "an old save knows nothing of hunting, and loads")
	_hunting.restore(kept)
	_t.check(_hunting.licence == 12 and _hunting.wrongs == 1 and _hunting.bag.size() == 1 and _hunting.book["base.fox"]["photo"] == 61, "licence, fine, bag and journal are kept")
	_hunting.restore({})


# --- The rangers come ------------------------------------------------------------------------

func _rangers() -> void:
	var emergency: Node = _main.systems["emergency"]
	emergency.process_mode = Node.PROCESS_MODE_INHERIT
	await _put_you(PAVEMENT + Vector3(0, 0, 16))
	var boar: Node3D = _herd("base.boar", PAVEMENT)[0]
	boar.def = boar.def.duplicate()
	boar.def["does"] = {"stand": 1.0}
	boar.def["keeps_off"] = 0.0
	boar.def.erase("attack")
	Engine.time_scale = 4.0
	var sent: bool = await _until(func() -> bool: return emergency.send("warden", boar), 10.0)
	_t.check(sent and emergency.trips[0].car.vehicle_id == "base.pickup", "a wild boar in the street: the rangers send their truck")
	if sent:
		var slept: bool = await _until(func() -> bool: return is_instance_valid(boar) and boar.asleep, 120.0)
		_t.check(slept, "one of them puts it to sleep from a way off")
		var loaded: bool = await _until(func() -> bool: return not is_instance_valid(boar) or boar.is_queued_for_deletion(), 90.0)
		_t.check(loaded, "and they carry it to the truck")
	Engine.time_scale = 1.0
	emergency.process_mode = Node.PROCESS_MODE_DISABLED


# --- Around you ------------------------------------------------------------------------------

## A walk through open country with all of them about: what comes and what goes, and what a
## frame of it costs.
func _come_and_go() -> void:
	for one in _wild.animals.duplicate():
		_wild.take_in(one)
	_main.day_night.set_time(17.5)
	_wild.closed = false
	_wild._was_at = Vector3.INF
	await _put_you(_field)
	await _t.frames(30)
	var room: int = _wild.room()
	_t.check(not _wild.animals.is_empty(), "there are animals about you out there (%d, room for %d)" % [_wild.animals.size(), room])
	# (The walk ends too near where it began for any to be left behind for sure: with all there
	# is room for about you from the start, whether one more may come would be chance.)
	while _wild.animals.size() > room / 2:
		_wild.take_in(_wild.animals[-1])
	var there := {}
	for one: Node3D in _wild.animals:
		there[one] = one.global_position
	var seen_coming: Array[String] = []
	var seen_going: Array[String] = []
	var came := 0
	var at := _field
	var way := Vector3.RIGHT
	var most := 0
	for n in 1500:
		if n % 300 == 299:
			way = way.rotated(Vector3.UP, 1.1)
			_main.camera_rig.yaw += 1.1
		at += way * 0.12
		at.y = _wild.ground(at.x, at.z)
		_player.velocity = Vector3.ZERO
		_player.global_position = at + Vector3.UP * 0.1
		await _t.get_tree().process_frame
		most = maxi(most, _wild.animals.size())
		for one: Node3D in _wild.animals:
			if not there.has(one):
				came += 1
				if _in_sight(one, one.global_position):
					seen_coming.append(one.kind)
		for one: Variant in there.keys():
			if not is_instance_valid(one) or one.is_queued_for_deletion():
				there.erase(one)
			elif not one in _wild.animals:
				if _in_sight(one, there[one]):
					seen_going.append(one.kind)
				there.erase(one)
		for one: Node3D in _wild.animals:
			there[one] = one.global_position
	_t.check(came > 0 and seen_coming.is_empty(), "%d came out as you went, none before your eyes %s" % [came, seen_coming])
	_t.check(seen_going.is_empty(), "and none went before your eyes %s" % [seen_going])
	_t.check(most <= room + 12, "never more than there is room for (%d, room for %d)" % [most, room])
	_wild.closed = true
	for id: String in ["base.deer", "base.rabbit", "base.boar", "base.cow", "base.horse"]:
		_wild.bring(id, _field + Vector3(30, 0, 0).rotated(Vector3.UP, _wild.herds.size() * 1.3), 5)
	while _wild.animals.size() > room:
		_wild.take_in(_wild.animals[-1])
	await _t.frames(400)
	print("WILD %d animals: %.0f us a frame" % [_wild.animals.size(), _wild.spent])
	_t.check(_wild.spent < 400.0, "%d of them about you take %.0f us a frame" % [_wild.animals.size(), _wild.spent])


func _in_sight(one: Node3D, at: Vector3) -> bool:
	var camera: Camera3D = _t.get_viewport().get_camera_3d()
	var middle := at + Vector3.UP * 0.4
	if camera == null or not camera.is_position_in_frustum(middle) or camera.global_position.distance_to(middle) > float(one.def["seen"]):
		return false
	return HitVolumes.clear(_main, camera.global_position, middle)
