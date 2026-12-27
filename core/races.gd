extends Node
## Races: the courses (content/regions/<region>/races/), where and when each begins, and the
## one that is on.
##
## A ring of light stands where one starts, at its hours. Stop in it and they ask; pay, and
## you are on the grid with the others, in what you came in if it is the right kind of thing
## and in what they lend you if not. Then it is the lights, the gates one after the other
## (core/race_gate.gd), the laps, and your place. The others drive or run it themselves
## (core/racer.gd, core/race_boat.gd, core/race_runner.gd). The police mind a race through their streets.
##
## A race through the air (core/race_pilot.gd) has rings for gates (core/race_ring.gd) and begins in
## the air: everyone is held in formation until the start. Nobody flies back for a ring: each one
## missed is some seconds to wait at the end, for you and for them.
##
## What is kept: your best time and your best place on each course, and how often you won.

const Course := preload("res://core/race_course.gd")
const Racer := preload("res://core/racer.gd")
const RaceBoat := preload("res://core/race_boat.gd")
const Runner := preload("res://core/race_runner.gd")
const Gate := preload("res://core/race_gate.gd")
const RacePlane := preload("res://core/race_plane.gd")
const RaceHelicopter := preload("res://core/race_helicopter.gd")
const Pilot := preload("res://core/race_pilot.gd")
const Ring := preload("res://core/race_ring.gd")
const Board := preload("res://core/score_board.gd")
const Places := preload("res://core/places.gd")
const MissionMarker := preload("res://core/mission_marker.gd")
const Style := preload("res://core/ui_style.gd")

## Something about your records, or whether one is on, has changed.
signal changed
## A race is over for you: your place, or 0 for not having come in.
signal ended(id: String, place: int)

enum {IDLE, COUNTING, RACING, OVER}

const MEDALS := ["gold", "silver", "bronze"]
## What the first, the second and the third get of the prize.
const SHARES := [1.0, 0.4, 0.15]
## Stopped this long in the ring (s), and no faster than this (m/s), you are asked.
const WAITS := 0.7
const STOPPED := 1.0
const SEEN_FROM := 160.0
const LOOK_EVERY := 0.4
## The grid: rows of two, so far apart, the last row this side of the line (m).
const ROW := 9.0
const GRID := 27.0
const AFOOT_ROW := 2.0
## In the air: rows so far apart, and so far to either side.
const FORMATION := {"plane": Vector2(28.0, 13.0), "helicopter": Vector2(20.0, 10.0)}
## How far to the side of a gate you may be and still have gone through it (m), and how far
## out its flags stand.
const REACH := {"car": 13.0, "motorbike": 13.0, "bicycle": 9.0, "boat": 16.0, "foot": 7.0, "swim": 8.0}
const FLAGS := {"car": 7.2, "motorbike": 7.2, "bicycle": 5.0, "boat": 9.0, "foot": 3.2, "swim": 4.5, "plane": 14.0, "helicopter": 10.0}
## Something to drink at the gate, where you go by your own strength (energy).
const DRINKS := {"foot": 26.0, "bicycle": 24.0, "swim": 13.0}
## Off the line by more than this (m), or not in what the leg is done in, for this long (s),
## and it goes on without you.
const ASTRAY := 70.0
const ASTRAY_ALOFT := 280.0
const ASTRAY_FOR := 20.0
## Once the last of the others is home you have this long (s).
const TOO_LATE := 60.0
const OUT_LATE := 0.25
## So often (s) whoever has strayed onto the lanes of the course is sent off it, where nobody
## sees them go: out of the picture, or this far off (m).
const MARSHALS := 1.0
const OUT_OF_SIGHT := 110.0
## In somebody's wind shadow: from how near and how far behind (m), going how fast (m/s),
## and what it is worth.
const SHADOW := Vector2(4.0, 19.0)
const SHADOW_FROM := 13.0
const SHADOW_GIVES := 1.07
## How often someone minds a race going by (s).
const MINDED := 20.0

var world: Node
var state := IDLE
## The course you are on, and what is known of the race.
var def: Dictionary = {}
var course: RefCounted
var time := 0.0
var along := 0.0
## How many gates of the whole race you have been through.
var passed := 0
var rivals: Array[Node3D] = []
## race id -> {"best": seconds, "place": the best one, "won": how often}
var records := {}

var _starts := {}  # race id -> Transform3D
var _courses := {}  # race id -> the line of it, once it has been laid
var _felled := {}  # race id -> true: its trees are gone
var _marker: Node3D
var _gates: Array[Node3D] = []
var _rings: Array[Node3D] = []
var _board: Control
var _look := 0.0
var _waited := 0.0
var _asked := ""  # the ring you are in and have answered in
var _lent: Array[Node3D] = []
var _on_the_roads := -1  # cars, when no race is on
var _count := 0.0
var _home := 0  # how many of them are in
var _astray := 0.0
var _late := 0.0
var _minds := 0.0
var _sweeps := 0.0
var _waved := []  # cars that go through the red for it
var _place := 0
var _after := 0.0
var _went_wrong := ""
var _holds: RefCounted  # who flies your craft until the start (core/race_pilot.gd)
var _was := Vector3.ZERO
var _owed := 0.0  # for the rings you missed (s)
## A mission has you run this one (core/mission_steps.gd): it says what comes of it.
var _hosted := false


func setup(p_world: Node) -> void:
	world = p_world
	_marker = MissionMarker.new()
	_marker.visible = false
	add_child(_marker)
	for k in 2:
		_gates.append(Gate.new())
		add_child(_gates[k])
		_rings.append(Ring.new())
		add_child(_rings[k])
	_board = Board.of(world)
	world.player.movers.append(self)
	GameState.taken_out.connect(func(_how: String) -> void:
		if state == COUNTING or state == RACING:
			_lose("taken"))


## The world stands, ramps and all: what is put up along the roads leaves the races their room.
func populate() -> void:
	for race: Dictionary in all():
		if world.roadside and not _courses.has(race["id"]) and race["legs"].any(func(leg: Dictionary) -> bool: return leg["way"] == "country"):
			var course := _lay(race["id"])
			if course:
				world.roadside.keep_off(course.strips())


func save() -> Dictionary:
	return {"records": records.duplicate(true)} if not records.is_empty() else {}


func restore(data: Dictionary) -> void:
	_clear()
	records = (data.get("records", {}) as Dictionary).duplicate(true)
	changed.emit()


func may_save() -> bool:
	return state == IDLE


# --- Which there are ------------------------------------------------------------------------

func all() -> Array:
	var out := Content.kinds("races").values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("order", 99)) < int(b.get("order", 99)))
	return out


## Where one starts (Places.NOWHERE where it cannot).
func start_of(id: String) -> Transform3D:
	if not _starts.has(id):
		_starts[id] = Places.find(world, Content.kinds("races")[id]["start"])
	return _starts[id]


func is_on(race: Dictionary) -> bool:
	return not race.has("hours") or world.open_now(race["hours"])


## The line of a course, and no tree on it from the first time it is asked for. Null: it cannot be.
func course_of(id: String) -> RefCounted:
	var course := _lay(id)
	if course and world.terrain and not _felled.has(id):
		_felled[id] = true
		world.terrain.cut(course.strips())
	return course


func _lay(id: String) -> RefCounted:
	if not _courses.has(id):
		var made := Course.new()
		_courses[id] = made if made.lay(world, Content.kinds("races")[id]) else null
	return _courses[id]


## Signs for the maps: where the races start, or the next gate of the one that is on.
func signs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state != IDLE:
		if goal() != Vector3.INF:
			out.append({"sign": &"goal", "at": goal(), "pin": &"goal_far"})
		for one in rivals:
			out.append({"sign": &"rival", "at": one.global_position, "pin": &""})
		return out
	for race: Dictionary in all():
		var at := start_of(race["id"])
		if Places.known(at) and is_on(race):
			out.append({"sign": &"race", "at": at.origin, "pin": &""})
	return out


## The next gate, for the maps (Vector3.INF: none).
func goal() -> Vector3:
	return course.at(_gate_at(passed)) if (state == COUNTING or state == RACING) and not _through_all() else Vector3.INF


## The course from here to the next gate but one, for the way on the maps.
func way_ahead() -> PackedVector3Array:
	var out := PackedVector3Array()
	var to := _gate_at(passed)
	var m := along
	while m < to:
		out.append(course.at(m))
		m += 12.0
	out.append(course.at(to))
	return out


## How it stands with them (core/completion.gd).
func tally() -> Array[Dictionary]:
	var won := 0
	var golds := 0
	for race: Dictionary in all():
		var place := int(records.get(race["id"], {}).get("place", 0))
		won += int(place > 0 and place <= MEDALS.size())
		golds += int(place == 1)
	return [
		{"name": "tally_races", "sign": &"race", "done": won, "of": all().size(), "weight": 8.0},
		{"name": "tally_golds", "sign": &"race", "done": golds, "of": all().size(), "weight": 4.0},
	]


# --- Being asked ----------------------------------------------------------------------------

func _process(delta: float) -> void:
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK_EVERY
	if state != IDLE:
		return
	if not _lent.is_empty() or not rivals.is_empty():
		_sweep()
	var near := _nearest_start()
	var there: bool = near != "" and world.systems["missions"].run == null and not _in_a_lesson()
	_marker.show_at(start_of(near).origin if there else Vector3.INF, _ring(near) if there else 1.0)
	if not there or not _in_ring(near):
		_asked = ""
		_waited = 0.0
		return
	var car: Node3D = world.player.vehicle
	# (Come to a stop, that is: not on the way past it through the air or in a train, or down
	# in the water.)
	var still: bool = absf(car.speed) < STOPPED and (car.water or car.on_ground) and not car.sunk if car else world.player.velocity.length() < STOPPED and world.player.is_on_floor() and not world.player.busy
	_waited = _waited + LOOK_EVERY if still else 0.0
	if _waited >= WAITS and _asked != near and not world.systems["missions"].card.asking() and world.wanted.stars == 0:
		_ask(near)


## (The rings of the flying school hang over the same field.)
func _in_a_lesson() -> bool:
	var school: Node = world.systems.get("flight_school")
	return school != null and not school.lesson.is_empty()


func _nearest_start() -> String:
	var you: Vector3 = world.player.global_position
	var best := ""
	var least := SEEN_FROM
	for race: Dictionary in all():
		var far := Places.flat(start_of(race["id"]).origin, you) if Places.known(start_of(race["id"])) else INF
		if far < least and is_on(race):
			least = far
			best = race["id"]
	return best


func _ring(id: String) -> float:
	return 2.4 if String(Content.kinds("races")[id]["legs"][0]["by"]) in ["foot", "swim", "bicycle"] else 4.2


func _in_ring(id: String) -> bool:
	var car: Node3D = world.player.vehicle
	return Places.flat(start_of(id).origin, car.global_position if car else world.player.global_position) < _ring(id) + 0.6


func _ask(id: String) -> void:
	_asked = id
	var race: Dictionary = Content.kinds("races")[id]
	var said := Content.t("race_terms", [race["rivals"].size(), GameState.format_money(int(race["prize"]))])
	if int(race.get("laps", 1)) > 1:
		said += "  " + Content.t("race_laps", [int(race["laps"])])
	var record: Dictionary = records.get(id, {})
	if record.has("best"):
		said += "  " + Content.t("race_record", [clock(record["best"])])
	if _yours_will_do(race) or not race.has("lends"):
		said += "\n" + Content.words(race["about"])
	else:
		said += "\n" + Content.t("race_lent", [Content.display_name(Content.vehicles[race["lends"]])])
	world.systems["missions"].card.ask(Content.words(race["name"]), [
		{"text": {"en": Content.t("race_enter", [GameState.format_money(int(race.get("fee", 0)))])}, "detail": {"en": said}},
		{"text": {"en": Content.t("game_no")}},
	], func(k: int) -> void:
		if k == 0:
			begin(id))


## Did you come in something the race is run in?
func _yours_will_do(race: Dictionary) -> bool:
	return not race.get("only", false) and kind_of(world.player.vehicle) == String(race["legs"][0]["by"])


static func kind_of(vehicle: Node3D) -> String:
	if vehicle == null:
		return "foot"
	if vehicle.def.get("air", false):
		return "plane" if vehicle.def.has("plane") else "helicopter"
	if vehicle.water:
		return "boat"
	var wheels: Dictionary = vehicle.def.get("two_wheels", {})
	return "car" if wheels.is_empty() else "bicycle" if wheels.has("pedal") else "motorbike"


# --- Onto the grid --------------------------------------------------------------------------

## False: you cannot pay, or the course cannot be laid here. `hosted`: for a mission, which
## has paid.
func begin(id: String, hosted := false) -> bool:
	var race: Dictionary = Content.kinds("races")[id]
	var line := course_of(id)
	if line == null:
		return false
	if not hosted and not GameState.try_spend(int(race.get("fee", 0))):
		GameState.notify(Content.t("game_no_money"))
		return false
	world.systems["missions"].card.blink()
	# (What they lent you last time goes back, even with you in it.)
	var own: bool = _yours_will_do(race) and not world.player.vehicle in _lent
	_clear()
	_hosted = hosted
	def = race
	course = line
	time = 0.0
	passed = 0
	_home = 0
	_astray = 0.0
	_late = 0.0
	_place = 0
	_owed = 0.0
	_went_wrong = ""
	var spots: int = race["rivals"].size() + 1
	_make_room()
	_put_you(own, _slot(spots - 1, spots))
	for k in spots - 1:
		_bring(race["rivals"][k], k, _slot(k, spots))
	along = _slot(spots - 1, spots).x
	if _aloft():
		_know_each_other()
	state = COUNTING
	_count = 3.99
	_marker.show_at(Vector3.INF, 1.0)
	_stand_gates()
	changed.emit()
	return true


## The mission that had it run is over, or goes back.
func call_off() -> void:
	if state == COUNTING or state == RACING:
		_clear()
		changed.emit()


func _on_foot() -> bool:
	return String(course.legs[0]["by"]) in ["foot", "swim"]


func _aloft() -> bool:
	return course != null and String(course.legs[0]["way"]) == "air"


## They keep apart as well as they can, and make room for you. Where there is none, at a ring, nobody
## knocks anybody out of the sky: that would be the end of the race for you, and not of your doing.
func _know_each_other() -> void:
	var all_: Array[Node3D] = rivals.duplicate()
	if world.player.vehicle:
		all_.append(world.player.vehicle)
	for one in rivals:
		one.hand.others = all_
		for other in all_:
			if other != one:
				one.add_collision_exception_with(other)
				other.add_collision_exception_with(one)


## Where on the grid the k-th of so many stands: metres along, and to the side.
func _slot(k: int, of: int) -> Vector2:
	if _aloft():
		var apart_: Vector2 = FORMATION[course.legs[0]["by"]]
		return Vector2(4.0 + apart_.x * ((of - 1) / 2 - k / 2), apart_.y if k % 2 == 1 else -apart_.y)
	var room: Vector2 = course.room(0.0, GRID)
	var middle := (room.x + room.y) * 0.5
	if _on_foot():
		return Vector2(AFOOT_ROW * 2.0 - AFOOT_ROW * (k / 3), middle + (k % 3 - 1) * 1.6)
	var apart := 4.5 if String(course.legs[0]["by"]) == "boat" else 1.9
	return Vector2(GRID - ROW * (k / 2), middle + (apart if k % 2 == 1 else -apart))


## Nothing of the street's stands on the grid, and on the way there is less of it: a race
## the police look for is run between those who are up late, any other on a closed course.
## (It is dark for a moment, as the grid is made: nobody sees them go.)
func _make_room() -> void:
	if course.legs.any(func(leg: Dictionary) -> bool: return leg["by"] in ["car", "motorbike", "bicycle"]):
		var share := OUT_LATE if def.get("police", false) else 0.0
		_open_streets(share)
		_send_off(func(_car: Node3D) -> bool: return randf() >= share)
	for car: Node3D in Nearby.around(&"on_wheels", course.at(GRID * 0.5), 45.0):
		if car.get("traffic") != null and (world.wanted.stars == 0 or not car.get("police")):
			car.traffic.retire(car)


## A queue at a light on the course would decide the race for whoever comes to it first: who
## is in sight there is waved through the red.
func _marshal() -> void:
	var camera := get_viewport().get_camera_3d()
	_send_off(func(car: Node3D) -> bool:
		if not course.lanes_used.has(car._under):
			return false
		if not car.runs_reds:
			car.runs_reds = true
			_waved.append(car)
		return (camera == null or not camera.is_position_in_frustum(car.global_position) or camera.global_position.distance_to(car.global_position) > OUT_OF_SIGHT))


## Off the road with whoever `which` says, but for those somebody has called, and the police
## while they are after you.
func _send_off(which: Callable) -> void:
	var after_you: bool = world.wanted.stars > 0
	for traffic: Node3D in [world.traffic, world.highway]:
		for car: Node3D in traffic.cars() if traffic else []:
			if not car.on_call and not car.sent and not (car.police and after_you) and car.mind.called_by == null and which.call(car):
				traffic.retire(car)


## To so much of the traffic there would be, in town and on the roads.
func _open_streets(share: float) -> void:
	if share == 1.0:
		for car: Variant in _waved:
			if is_instance_valid(car):
				car.runs_reds = false  # (the lights count again)
		_waved.clear()
	if world.get("highway"):
		if _on_the_roads < 0:
			_on_the_roads = world.highway.count
		world.highway.count = roundi(_on_the_roads * share)
	if world.systems.has("population"):
		world.systems["population"].cars_let_out = share


func _put_you(own: bool, slot: Vector2) -> void:
	var player: Node3D = world.player
	var spot: Transform3D = course.place(slot.x, slot.y)
	if world.terrain:
		world.terrain.build_near_now(spot.origin)
	var car: Node3D = player.vehicle
	if car and not own:
		player.exit_vehicle()
		car = null
	player.get_up()
	if not own and def.has("lends") and not _on_foot():
		car = _lend(spot)
		player.enter_vehicle(car)
	for leg: Dictionary in course.legs.slice(1):
		if leg["by"] == "bicycle":
			_lend(course.place(leg["from"] + 3.0, slot.y + 2.2))
	if car and _aloft():
		_holds = Pilot.new()
		_holds.hold(car, course, slot.x, slot.y)
	elif car:
		car.global_transform = spot.translated(Vector3.UP * 0.1) if not car.water else spot
		car.speed = 0.0
		car.velocity = Vector3.ZERO
	else:
		player.velocity = Vector3.ZERO
		player.global_position = Vector3(spot.origin.x, Places.ground(world, spot.origin) + 0.1, spot.origin.z)
		player.set_facing(spot.basis.get_euler().y)
	world.camera_rig.yaw = spot.basis.get_euler().y
	world.camera_rig.snap_to_target()


func _lend(spot: Transform3D) -> Node3D:
	var car: Node3D = world.spawn_taken_vehicle(def["lends"], spot.origin, spot.basis.get_euler().y)
	_lent.append(car)
	return car


func _bring(rival: Dictionary, k: int, slot: Vector2) -> void:
	var dice := hash([def["id"], k, int(records.get(def["id"], {}).get("runs", 0))])
	var one: Node3D
	if _on_foot():
		one = Runner.new()
		add_child(one)
		one.enter(world, course, rival, dice, slot.x, slot.y)
	else:
		var id := String(rival.get("vehicle", def.get("lends", "")))
		var what: Dictionary = Content.vehicles[id]
		one = RacePlane.new() if what.has("plane") else RaceHelicopter.new() if what.get("air", false) else RaceBoat.new() if what.get("water", false) else Racer.new()
		one.paint = String(rival.get("paint", ""))
		one.setup(id, Content.vehicles[id], "race:%d" % k)
		add_child(one)
		one.global_transform = course.place(slot.x, slot.y)
		one.hand.take(one, course, rival, dice, slot.x, slot.y)
	rivals.append(one)


# --- While it is on -------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	match state:
		COUNTING:
			_count_down(delta)
		RACING:
			_race(delta)
		OVER:
			_after -= delta
			if _after <= 0.0:
				_result()


## On foot you stand where you are until it begins (`player.movers`).
func move_player(player: Node3D, delta: float) -> bool:
	if state != COUNTING or player.vehicle:
		return false
	player.velocity = Vector3.ZERO
	player.body().animate(0.0, delta)
	return true


func leaves_hands_free() -> bool:
	return true


## The controls are yours.
func _hand_over() -> void:
	if _holds and is_instance_valid(_holds.craft) and _holds.craft.pilot == _holds:
		_holds.craft.pilot = null
	_holds = null


func _count_down(delta: float) -> void:
	var car: Node3D = world.player.vehicle
	if _holds:
		if is_instance_valid(_holds.craft):
			_holds.moved(delta)
		along = _holds.along
	elif car:
		car.speed = 0.0
		car.velocity = Vector3.ZERO
	var was := int(_count)
	_count -= delta
	if _count < 1.0:
		state = RACING
		_hand_over()
		_was = car.global_position if car else world.player.global_position
		_minds = 0.0
		for one in rivals:
			one.going = true
		_board.say(Content.t("race_go"), Style.MONEY, true)
		Audio.play_ui("sounds/game_go.wav", -6.0)
	elif int(_count) != was or was == 3 and _board.word() == "":
		_board.say(str(int(_count)), Style.TEXT, true)
		Audio.play_ui("sounds/game_count.wav", -8.0)


func _race(delta: float) -> void:
	time += delta
	if _aloft():
		_follow_you_aloft(delta)
	else:
		_follow_you()
	if state != RACING:
		return
	for one in rivals:
		if "hand" in one:
			one.hand.lead = one.along - along
		if one.time < 0.0 and _is_home(one, delta):
			one.time = time
			_home += 1
	if _home == rivals.size():
		_late += delta
	_sweeps -= delta
	if _sweeps <= 0.0 and not course.lanes_used.is_empty():
		_sweeps = MARSHALS
		_marshal()
	if not _aloft():
		_shadows(delta)
	_watch(delta)
	_minds -= delta
	if _minds <= 0.0 and def.get("police", false):
		_minds = MINDED
		GameState.report_crime("street_race", world.player.global_position, world.player)
	_show()


## Has one of the others finished? In the air not before they have waited for what they missed.
func _is_home(one: Node3D, delta: float) -> bool:
	if not _aloft():
		return one.along >= course.total() - 2.0
	if not one.hand.home():
		return false
	one.hand.owes -= delta
	return one.hand.owes <= 0.0


func _gate_at(count: int) -> float:
	return course.gate_at(count)


func _through_all() -> bool:
	return passed >= course.gates.size() * course.laps


func _leg() -> Dictionary:
	return course.leg_at(_gate_at(passed) - 1.0)


## In what this leg is done in?
func _rightly() -> bool:
	var by := String(_leg()["by"])
	return kind_of(world.player.vehicle) == ("foot" if by == "swim" else by)


## How far along you are, and through which gates. Past one that you missed there is no
## getting further.
func _follow_you() -> void:
	var car: Node3D = world.player.vehicle
	var you: Vector3 = car.global_position if car else world.player.global_position
	along = course.along(you, along, 40.0)
	var next := _gate_at(passed)
	if along < next - 2.0:
		return
	var by := String(_leg()["by"])
	if absf(course.off(you, next) - _middle(next - 0.5)) > REACH[by] or not _rightly():
		along = next - 2.0
		return
	if DRINKS.has(by):
		GameState.restore_energy(DRINKS[by])
	Audio.play_ui("sounds/game_gate.wav", -10.0)
	_next_gate(by)


## The same in the air: through each ring, or past it, and that costs.
func _follow_you_aloft(delta: float) -> void:
	if _through_all():
		_owed -= delta
		if _owed <= 0.0:
			_finish()
		return
	var car: Node3D = world.player.vehicle
	var you: Vector3 = car.global_position if car else world.player.global_position
	var by := String(_leg()["by"])
	along = course.along(you, along, 80.0)
	if course.crossed(_gate_at(passed), _was, you) <= Pilot.REACH[by] and _rightly():
		Audio.play_ui("sounds/game_gate.wav", -10.0)
		_next_gate(by)
	elif course.missed(_gate_at(passed), you, along) and _rightly():
		_owed += Course.MISSED
		Audio.play_ui("sounds/game_count.wav", -8.0)
		_board.say(Content.t("race_missed", [int(Course.MISSED)]))
		_next_gate(by)
	_was = you


func _next_gate(by: String) -> void:
	passed += 1
	if _through_all():
		if _owed <= 0.0:
			_finish()
			return
		for ring in _rings:
			ring.visible = false
		return
	if passed % course.gates.size() == 0:
		_board.say(Content.t("race_lap", [passed / course.gates.size() + 1, course.laps]))
	elif String(_leg()["by"]) != by:
		GameState.notify(Content.t("race_leg_" + String(_leg()["by"])))
	_stand_gates()


## The middle of the way there, to the side of the line.
func _middle(metres: float) -> float:
	var room: Vector2 = course.room(metres)
	return (room.x + room.y) * 0.5


func _stand_gates() -> void:
	var last: int = course.gates.size() * course.laps - 1
	var stand := _rings if _aloft() else _gates
	for k in 2:
		var nth := passed + k
		if nth > last:
			stand[k].visible = false
			continue
		var metres := _gate_at(nth)
		var leg: Dictionary = course.leg_at(metres - 1.0)
		var spot: Transform3D = course.place(metres - 0.01, _middle(metres - 0.5))
		if not _aloft():
			spot.origin.y = Places.ground(world, spot.origin)
		stand[k].stand(spot, FLAGS[leg["by"]], "last" if nth == last else "next" if k == 0 else "after")


## Your place now: how many are ahead of you, and one.
func place() -> int:
	if _place > 0:
		return _place
	var ahead := 0
	for one in rivals:
		ahead += int(one.time >= 0.0 or (_so_far(one.along, one.hand.owes) > _so_far(along, _owed) if _aloft() else one.along > along))
	return ahead + 1


## How far somebody is through a course in the air, less what they still have to wait for.
func _so_far(metres: float, owes: float) -> float:
	const PACE := 40.0
	return minf(metres, course.total()) - maxf(owes, 0.0) * PACE


func _show() -> void:
	var out := [[Content.t("race_place"), "%d/%d" % [place(), rivals.size() + 1], Style.WORK if place() == 1 else Style.TEXT]]
	if course.laps > 1:
		out.append([Content.t("race_lap_now"), "%d/%d" % [mini(passed / course.gates.size() + 1, course.laps), course.laps]])
	out.append([Content.t("race_time"), clock(time)])
	if _owed > 0.0:
		out.append([Content.t("race_owed"), "+%d s" % ceili(_owed), Style.LOSS])
	_board.lines = out


static func clock(seconds: float) -> String:
	return "%d:%04.1f" % [int(seconds) / 60, fmod(seconds, 60.0)]


## Close behind somebody there is less wind: for you and for them alike.
func _shadows(delta: float) -> void:
	if _on_foot() or String(course.legs[0]["by"]) == "boat":
		return
	var cars: Array[Node3D] = rivals.duplicate()
	var yours: Node3D = world.player.vehicle
	if yours:
		cars.append(yours)
	for car in cars:
		var gives := 1.0
		if absf(car.speed) > SHADOW_FROM:
			var way: Vector3 = -car.global_transform.basis.z
			for other in cars:
				var to: Vector3 = other.global_position - car.global_position
				var far := way.dot(to)
				if other != car and far > SHADOW.x and far < SHADOW.y and absf(car.global_transform.basis.x.dot(to)) < 1.9:
					gives = SHADOW_GIVES
		car.draft = move_toward(car.draft, gives, 0.08 * delta)


## Whatever ends it for you before the last gate.
func _watch(delta: float) -> void:
	var car: Node3D = world.player.vehicle
	if car and (car.wrecked or car.sunk):
		_lose("wrecked")
		return
	if _through_all():
		return
	if _late > TOO_LATE:
		_lose("late")
		return
	var you: Vector3 = car.global_position if car else world.player.global_position
	var gone: bool = not _rightly() or Places.flat(you, course.at(along)) > (ASTRAY_ALOFT if _aloft() else ASTRAY)
	if gone and _astray == 0.0 and _rightly():
		GameState.notify(Content.t("race_astray"))
	_astray = _astray + delta if gone else 0.0
	if _astray > ASTRAY_FOR:
		_lose("left")


# --- When it is over ------------------------------------------------------------------------

func _finish() -> void:
	_place = place()
	var record: Dictionary = records.get(def["id"], {})
	var first_time := not record.has("place")
	var best := float(record.get("best", INF))
	records[def["id"]] = {
		"best": minf(best, snappedf(time, 0.01)),
		"place": mini(_place, int(record.get("place", 99))),
		"won": int(record.get("won", 0)) + int(_place == 1),
		"runs": int(record.get("runs", 0)) + 1,
	}
	if time < best and not first_time:
		GameState.notify(Content.t("race_new_record", [clock(time)]))
	_board.say(Content.t("race_home_%d" % _place) if _place <= 3 else Content.t("race_home", [_place]), Style.WORK if _place == 1 else Style.TEXT, true)
	_over(2.6)
	ended.emit(def["id"], _place)


func _lose(why: String) -> void:
	_went_wrong = why
	var record: Dictionary = records.get(def["id"], {})
	record["runs"] = int(record.get("runs", 0)) + 1
	records[def["id"]] = record
	_over(1.4)
	ended.emit(def["id"], 0)


func _over(seconds: float) -> void:
	state = OVER
	_after = seconds
	_hand_over()
	for gate: Node3D in _gates + _rings:
		gate.visible = false
	for one in rivals:
		one.going = one.time < 0.0 and not _on_foot()
	var car: Node3D = world.player.vehicle
	if car:
		car.draft = 1.0
	_board.clear()
	changed.emit()


func _result() -> void:
	state = IDLE
	_open_streets(1.0)
	var id := String(def["id"])
	var card: Control = world.systems["missions"].card
	_asked = id  # (nobody asks again until you have been out of the ring)
	if _hosted:
		changed.emit()
		return
	var title := Content.words(def["name"])
	var line := ""
	if _place > 0:
		line = Content.t("race_came", [_place, rivals.size() + 1, clock(time)])
		if _place <= 3:
			var pay := roundi(float(def["prize"]) * SHARES[_place - 1])
			GameState.earn(pay)
			line += "\n" + GameState.format_money(pay)
	changed.emit()
	if _place == 1:
		card.done(title, line, MEDALS[0])
	elif _went_wrong != "taken" and not card.asking():
		var said := {"en": Content.t("race_enter", [GameState.format_money(int(def.get("fee", 0)))])}
		card.ask(title + "\n" + (line if line != "" else Content.t("race_lost_" + _went_wrong)), [{"text": {"en": Content.t("game_again")}, "detail": said}, {"text": {"en": Content.t("game_enough")}}],
			func(k: int) -> void:
				if k == 0:
					begin(id))


## Everybody goes home once you are not looking, or soon anyway; what was lent and is not
## under you is taken back.
func _sweep() -> void:
	_after -= LOOK_EVERY
	var you: Vector3 = world.player.global_position
	for one: Node3D in rivals.duplicate():
		if _after < -20.0 or one.global_position.distance_to(you) > 70.0:
			rivals.erase(one)
			one.queue_free()
	for car: Variant in _lent.duplicate():
		if not is_instance_valid(car) or not car.is_inside_tree():
			_lent.erase(car)
		elif car != world.player.vehicle and not _sat_in(car) and (_after < -20.0 or car.global_position.distance_to(you) > 70.0):
			_lent.erase(car)
			car.queue_free()


## Does somebody sit in it whom you were when you raced it? (A race in the middle of a job for
## two: you are the other one now.)
func _sat_in(car: Node3D) -> bool:
	return get_tree().get_nodes_in_group("npc").any(func(one: Node) -> bool: return one.get("vehicle") == car)


func _clear() -> void:
	for one in rivals:
		one.queue_free()
	rivals.clear()
	_open_streets(1.0)
	for car in _lent:
		if is_instance_valid(car) and car.is_inside_tree():
			if world.player.vehicle == car:
				world.player.exit_vehicle()
			car.queue_free()
	_lent.clear()
	_hand_over()
	for gate: Node3D in _gates + _rings:
		gate.visible = false
	_board.clear()
	state = IDLE
