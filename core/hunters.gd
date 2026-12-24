extends Node
## Whoever comes after you by car and is not the police. A gang you have made an enemy of
## (core/gangs.gd) does not wait on its corner once you have hurt one of its own: a while
## later a car of theirs sets out, finds you, stays round you while you drive with someone
## firing out of its window, and lets them all out when you stop. A job can send one too
## ("shake_off", core/mission_steps.gd). Get out of its sight and stay there, or stop it.
##
## The car is one of the traffic (core/traffic_car.gd `hunt`), its people are a
## core/car_crew.gd, and the way it hangs on to you is core/pursuit.gd's, as with a patrol
## car: only what they know of you is theirs (`Hunt`).

const Around := preload("res://core/around.gd")

const EVERY := 0.25
## After you hurt one of theirs: seconds until they set out, and until they do so again.
const SETS_OUT := Vector2(12.0, 26.0)
const AGAIN_AFTER := 240.0
## Set out this far from you (m), out of sight.
const FROM := Vector2(75.0, 170.0)
## They see you this far (m) with nothing in between, have lost you after so long (s) or so
## far (m).
const SEES := 90.0
const LOSES_AFTER := 16.0
const LOSES_FROM := 260.0
## While the police want you this much they keep away.
const NOT_WITH_STARS := 2
const CAR := "base.sedan"
## Who sits in it, seat after seat: what they carry and how well they shoot. (The first
## drives.)
const MEN := [
	{"gun": "base.pistol", "skill": 0.25}, {"gun": "base.pistol", "skill": 0.3, "grenades": 1}, {"gun": "base.smg", "skill": 0.15}]
const SKINS := ["skin", "skin_tan", "skin_dark"]


## What those in the cars know of you, in the words core/pursuit.gd knows from the police.
class Hunt extends RefCounted:
	var world: Node
	var gang := ""
	var seen := true
	var over := false
	## (Two: they close in on you from behind and beside, and do not brake before you.)
	var stars := 2
	var last_seen := Vector3.ZERO
	var unseen := 0.0
	var cars: Array[Node3D] = []

	func target() -> Vector3:
		return last_seen


var world: Node
var rng := RandomNumberGenerator.new()
var hunts: Array[Hunt] = []
## Gang -> seconds until its car sets out, and until it may do so again.
var _due := {}
var _rests := {}
var _tick := 0.0
## Those whose hunt is over, until nobody sees them go.
var _off: Array[Node3D] = []


func setup(p_world: Node) -> void:
	world = p_world
	rng.seed = hash("hunters")
	world.get_node("Gangs").wronged.connect(_on_wronged)


func _on_wronged(gang: String) -> void:
	if not _due.has(gang) and not _rests.has(gang) and hunts.is_empty():
		_due[gang] = rng.randf_range(SETS_OUT.x, SETS_OUT.y)


## So many cars of `gang` ("": nobody's in particular) after you, from now on. Null: there is
## no road near for them.
func send(gang: String, count := 1, vehicle := "") -> Hunt:
	var def: Dictionary = Content.kinds("gangs").get(gang, {})
	var hunt := Hunt.new()
	hunt.world = world
	hunt.gang = gang
	hunt.last_seen = world.wanted.player_position()
	for i in count:
		var car: Node3D = world.get_node("Response").put_car(vehicle if vehicle != "" else String(def.get("car", CAR)), hunt.last_seen, FROM)
		if car:
			_man(car, def, hunt)
	if hunt.cars.is_empty():
		return null
	hunts.append(hunt)
	if gang != "":
		GameState.notify(Content.t("hunt_starts", [Content.display_name(def)]))
	return hunt


func _man(car: Node3D, def: Dictionary, hunt: Hunt) -> void:
	var shirts: Array = def.get("shirts", ["dark"])
	for i in mini(MEN.size(), car._model.seats.size()):
		var one: Dictionary = (MEN[i] as Dictionary).merged({"role": &"gang", "fighter": true, "locks": false, "gang": hunt.gang,
				"look": {"shirt": String(shirts[i % shirts.size()]), "pants": String(def.get("pants", "dark")), "skin": SKINS[rng.randi() % SKINS.size()]}})
		if i == 0:
			car.driver = one
		else:
			car.crew.seat(i, one)
	car.hunt = hunt
	car.on_call = true
	car.runs_reds = true
	hunt.cars.append(car)


## It is over: they drive off, and are gone once nobody sees them.
func call_off(hunt: Hunt) -> void:
	hunt.over = true
	hunts.erase(hunt)
	if hunt.gang != "":
		_rests[hunt.gang] = AGAIN_AFTER
	for car in _still_driving(hunt):
		car.on_call = false
		car.runs_reds = false
		_off.append(car)


static func _still_driving(hunt: Hunt) -> Array:
	return hunt.cars.filter(func(car: Variant) -> bool: return is_instance_valid(car) and car.is_inside_tree() and car.became == null)


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = EVERY
	for hunt: Hunt in hunts.duplicate():
		_keep_up(hunt)
	for gang: String in _rests.keys():
		_rests[gang] -= EVERY
		if _rests[gang] <= 0.0:
			_rests.erase(gang)
	for gang: String in _due.keys():
		_due[gang] -= EVERY
		if _due[gang] <= 0.0:
			_due.erase(gang)
			if _may_come():
				_rests[gang] = AGAIN_AFTER
				send(gang)
	for i in range(_off.size() - 1, -1, -1):
		var car: Variant = _off[i]
		if not is_instance_valid(car) or not car.is_inside_tree() or car.became != null:
			_off.remove_at(i)
		elif car.global_position.distance_to(world.wanted.player_position()) > 60.0 and not Around.in_view(world, car.global_position + Vector3.UP, 200.0):
			car.traffic.retire(car)
			_off.remove_at(i)


## Not while the police are at it, a job is on, or you are where no car goes.
func _may_come() -> bool:
	var you: Node3D = world.player
	var missions: Node = world.systems.get("missions")
	return world.wanted.stars < NOT_WITH_STARS and hunts.is_empty() and not you.swimming and not (missions and missions.run != null) \
		and not (you.vehicle and (you.vehicle.water or you.vehicle.def.get("air", false)))


func _keep_up(hunt: Hunt) -> void:
	var cars := _still_driving(hunt)
	if cars.is_empty() or GameState.health <= 0.0:
		call_off(hunt)
		return
	var you: Vector3 = world.wanted.player_position()
	var nearest := INF
	hunt.seen = false
	for car: Node3D in cars:
		var far := car.global_position.distance_to(you)
		nearest = minf(nearest, far)
		hunt.seen = hunt.seen or (far < SEES and world.wanted._clear_line(car.global_position, you))
	if hunt.seen:
		hunt.unseen = 0.0
		hunt.last_seen = you
		return
	hunt.unseen += EVERY
	# (On their way from where they set out they know where you are; after that, only where
	# you were.)
	if nearest > SEES and hunt.unseen < LOSES_AFTER * 0.5:
		hunt.last_seen = you
	if hunt.unseen > LOSES_AFTER or nearest > LOSES_FROM:
		call_off(hunt)
		GameState.notify(Content.t("hunt_lost"))
