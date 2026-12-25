extends "res://tests/parts/guns.gd"
## Weapons from a seat and what is fitted to them: core/drive_by.gd, core/car_window.gd,
## core/car_gunner.gd, core/car_crew.gd, core/hunters.gd, core/attachments.gd,
## core/gun_bench.gd, core/thrown_weapon.gd, core/fuel_trail.gd, core/brawl.gd, the way to
## the next cover (core/cover.gd), and what those on the other side do together
## (core/gunman.gd). On the street of tests/parts/guns.gd, with the same helpers.

const StreetKit := preload("res://core/street_kit.gd")
const WeaponInHand := preload("res://core/weapon_in_hand.gd")
const Attachments := preload("res://core/attachments.gd")
const CarWindow := preload("res://core/car_window.gd")
const FuelTrail := preload("res://core/fuel_trail.gd")
const TrafficCar := preload("res://core/traffic_car.gd")
const CastMember := preload("res://core/cast_member.gd")

var seat: RefCounted
var _cars: Array[Node3D] = []
var _side := 1.0


func run(p_t: Node) -> void:
	t = p_t
	_fitted_numbers()
	main = await t.world()
	player = main.player
	gunplay = main.systems["gunplay"]
	seat = gunplay.seat
	shots = main.systems["shots"]
	rack = main.systems["weapon_rack"]
	store = main.systems["gun_store"]
	main.systems["missions"].set_process(false)
	gunplay.dice.seed = 11
	_side = main._driving_side()
	main.traffic.set_process(false)
	main.highway.set_process(false)
	GameState.crime.connect(_on_crime)
	await _no_way_through_the_roof()
	await _out_of_the_window()
	await _across_and_behind()
	await _steers_on()
	await _one_hand()
	await _thrown_from_a_car()
	await _on_two_wheels()
	await _in_the_door()
	await _driver_hit()
	await _an_officer_fires_back()
	await _a_friend_beside_you()
	await _company()
	await _hunted()
	await _who_hears_it()
	await _at_the_bench()
	await _laid_down()
	await _lobbed()
	await _stuck()
	await _poured()
	await _seen_with_it()
	await _loads()
	await _on_to_the_next()
	await _gives_up()
	await _flushed_out()
	await _kept_busy()
	await _round_it()
	await _brawl()
	await _hurt_from_there()
	GameState.crime.disconnect(_on_crime)


## Nobody about, no car but those each check puts there.
func _alone() -> void:
	main.camera_rig.style = &"follow"
	if player.vehicle:
		player.exit_vehicle()
	for car in _cars:
		if is_instance_valid(car):
			car.free()
	_cars.clear()
	for car in t.get_tree().get_nodes_in_group("on_wheels"):
		car.traffic.retire(car)
	var hunters: Node = main.systems["hunters"]
	for hunt: RefCounted in hunters.hunts.duplicate():
		hunters.call_off(hunt)
	hunters._due.clear()
	hunters._rests.clear()
	await _afresh()


## You at the wheel of one, with these on you.
func _at_the_wheel(id := "base.hatchback", carries: Array = ["base.pistol"]) -> Node3D:
	await _alone()
	var car: Node3D = main.spawn_vehicle(id, HERE + Vector3(0, 0.2, 0), 0.0, "test:arms")
	_cars.append(car)
	player.enter_vehicle(car)
	for weapon: String in carries:
		gunplay.take(weapon)
	gunplay.add_rounds("light", 90)
	gunplay.draw(0)
	await t.frames(20)
	return car


## Which side of it you sit on: -1 the left.
func _own(car: Node3D) -> float:
	return signf(CarWindow.hips(car, 0, _side).x)


func _pull(steps := 3) -> void:
	gunplay.pull(true)
	await t.frames(steps)
	gunplay.pull(false)


func _shots_of(whose: Callable) -> Array:
	var said := [0, null]
	said[1] = func(by: Node3D, _muzzle: Vector3, _hits: Array[Dictionary]) -> void:
		if whose.call(by):
			said[0] += 1
	shots.fired.connect(said[1])
	return said


# --- What is fitted ----------------------------------------------------------------------

func _fitted_numbers() -> void:
	var plain := Weapon.new("base.rifle")
	var all := Weapon.new("base.rifle", -1, ["base.scope", "base.long_magazine", "base.suppressor", "base.grip"])
	t.check(all.fitted.size() == 4 and all.spread(1.0) < plain.spread(1.0) * 0.6 and all.magazine() == 45 and plain.magazine() == 30, "a scope steadies the aim and a longer magazine holds half as much again (%.2f to %.2f degrees, %d to %d)" % [rad_to_deg(plain.spread(1.0)), rad_to_deg(all.spread(1.0)), plain.magazine(), all.magazine()])
	t.check(float(all.def["recoil"][0]) < float(plain.def["recoil"][0]) and all.def["flash"] == false and float(all.def["muzzle"][2]) < float(plain.def["muzzle"][2]) and float(all.def["loudness"]) < float(plain.def["loudness"]) * 0.3, "a grip takes some of the kick, and what is on the muzzle hides the flash, makes it longer and is heard a quarter as far")
	t.check(all.def["model"]["parts"].size() > plain.def["model"]["parts"].size() and Content.weapons["base.rifle"]["model"]["parts"].size() == plain.def["model"]["parts"].size(), "all of it is on the weapon, and only on this one")
	var two := Weapon.new("base.rifle", -1, ["base.dot_sight", "base.scope", "base.nothing"])
	t.check(two.fitted == ["base.scope"] and not Attachments.fits("base.scope", "base.pistol"), "one thing to a place, and only what the weapon has a place for (%s)" % [two.fitted])


# --- From a seat -------------------------------------------------------------------------

## Whichever way they look, what may be fired does not pass through the car.
func _no_way_through_the_roof() -> void:
	for id: String in ["base.hatchback", "base.pickup", "base.van"]:
		await _alone()
		var car: Node3D = main.spawn_vehicle(id, HERE + Vector3(0, 0.2, 0), 0.0, "test:arms")
		_cars.append(car)
		await t.frames(20)
		var open := 0
		var through := {}
		for turn in range(0, 360, 10):
			for up in range(-60, 85, 10):
				var way := Vector3.FORWARD.rotated(Vector3.RIGHT, deg_to_rad(up)).rotated(Vector3.UP, deg_to_rad(turn))
				var window := CarWindow.out(car, 0, way, _side)
				if not window["open"]:
					continue
				open += 1
				var part: StringName = HitVolumes.vehicle(car, window["from"], way, 5.0).get("part", &"")
				if not part in [&"", &"glass"]:
					through["%s at %d, %d" % [part, turn, up]] = true
		t.check(open > 80 and through.is_empty(), "out of a %s there is a whole side to fire to, never through its roof or a door (%d ways, %d of them through it %s)" % [id.get_slice(".", 1), open, through.size(), through.keys().slice(0, 4)])


func _out_of_the_window() -> void:
	var car := await _at_the_wheel()
	var own := _own(car)
	var one := _someone(HERE + Vector3(own * 6.0, 0, -1.0))
	gunplay.hold_aim(true)
	await _look_at(HitVolumes.chest(one))
	var hand: Vector3 = car._model.global_transform.affine_inverse() * (seat.window["palm"] as Vector3)
	t.check(gunplay.raised and seat.open() and seat.window["glass"] == &"" and absf(hand.x) > float(CarWindow._shell_of(car.def)["half"]), "at the wheel your hand is out of the window beside you, with the weapon in it (%.2f m from the middle)" % absf(hand.x))
	var left: int = gunplay.weapon().loaded
	await _pull()
	t.check(one.health < 100.0 and gunplay.weapon().loaded == left - 1 and player.vehicle == car, "and hits who is out there (%.0f left)" % one.health)
	t.check(crimes.has("shooting") or crimes.has("killing"), "which is the crime it is on your feet (%s)" % [crimes])
	seat.way = Vector3(own * 0.2, 0.95, 0.0).normalized()
	seat.window = CarWindow.out(car, 0, seat.way, _side)
	left = gunplay.weapon().loaded
	t.check(not seat.open() and gunplay.shoot().is_empty() and gunplay.weapon().loaded == left, "with the roof in the way nothing is fired")
	gunplay.hold_aim(false)
	await t.frames(40)
	t.check(not gunplay.raised and seat.window.is_empty() and not gunplay.hands.raised, "let go, and it is in again")


func _across_and_behind() -> void:
	var car := await _at_the_wheel()
	var own := _own(car)
	var one := _someone(HERE + Vector3(-own * 6.0, 0, -0.8))
	gunplay.hold_aim(true)
	await _look_at(HitVolumes.chest(one))
	var glass: StringName = seat.window.get("glass", &"none")
	await _pull()
	t.check(glass == &"side" and car.wear.glass_broken and one.health < 100.0, "to the other side it goes out through the window there, and breaks it (%s, %.0f left)" % [glass, one.health])
	var behind := _someone(HERE + Vector3(own * -0.2, 0, 11))
	await _look_at(HitVolumes.chest(behind))
	glass = seat.window.get("glass", &"none")
	var could: bool = seat.open()
	gunplay.steady = 1.0
	await _pull()
	t.check(glass == &"back" and could and behind.health < 100.0, "and behind you through the back window (%s, %.0f left)" % [glass, behind.health])


func _steers_on() -> void:
	var car := await _at_the_wheel()
	gunplay.hold_aim(true)
	Input.action_press("move_forward")
	await t.frames(70)
	Input.action_press("move_left")
	await t.frames(30)
	Input.action_release("move_left")
	Input.action_release("move_forward")
	t.check(gunplay.raised and car.speed > 3.0 and car.rotation.y > 0.05, "one hand steers meanwhile (%.1f m/s, turned %.0f degrees)" % [car.speed, rad_to_deg(car.rotation.y)])
	await t.frames(30)
	t.check(gunplay.steady < 0.85, "and moving, the other is less steady than on your feet (%.2f)" % gunplay.steady)


func _one_hand() -> void:
	await _at_the_wheel("base.hatchback", ["base.rifle"])
	gunplay.hold_aim(true)
	await t.frames(10)
	t.check(not gunplay.raised and not seat.able(), "a rifle takes two hands: not at the wheel")
	gunplay.take("base.smg")
	await t.frames(10)
	t.check(gunplay.raised and gunplay.weapon().id == "base.smg", "with something for one hand on you, that is what comes up (%s)" % gunplay.weapon().id)


func _thrown_from_a_car() -> void:
	var car := await _at_the_wheel("base.hatchback", ["base.grenade"])
	var own := _own(car)
	gunplay.hold_aim(true)
	await _look_at(HERE + Vector3(own * 12.0, 1.4, -2.0))
	await _pull()
	var live := t.get_tree().get_nodes_in_group(ThrownWeapon.LIVE)
	await t.frames(25)
	var out: float = (live[0].global_position - car.global_position).dot(car.global_basis.x) * own if live.size() == 1 and is_instance_valid(live[0]) else 0.0
	t.check(live.size() == 1 and out > 2.0 and gunplay.rounds.get("base.grenade", 0) == 0, "a grenade goes out of the window beside you (%.1f m off after half a second)" % out)
	for bomb in live:
		if is_instance_valid(bomb):
			bomb.free()


func _on_two_wheels() -> void:
	var bike := await _at_the_wheel("base.motorbike")
	gunplay.hold_aim(true)
	var arms := []
	var hurt := []
	for side: float in [-1.0, 1.0]:
		var one := _someone(HERE + Vector3(side * 6.0, 0, -2.0))
		await _look_at(HitVolumes.chest(one))
		arms.append(seat.window.get("arm", -1) if seat.open() else -1)
		await _pull()
		hurt.append(one.health < 100.0)
	t.check(arms == [0, 1] and hurt == [true, true] and not bike.fallen, "on two wheels it is the left hand to the left and the right hand to the right (%s, %s)" % [arms, hurt])


func _in_the_door() -> void:
	var craft := await _at_the_wheel("base.helicopter")
	craft.global_position += Vector3(0, 9, 0)
	var one := _someone(HERE + Vector3(6, 0, 0))
	gunplay.hold_aim(true)
	for i in 4:
		craft.velocity = Vector3.ZERO
		await _look_at(HitVolumes.chest(one), 15)
	t.check(player.visible and craft.door_side == 1 and seat.open(), "from a helicopter you lean out of the door on the side you look (%d, open %s)" % [craft.door_side, seat.open()])
	craft.set_physics_process(false)
	for i in 4:
		await _look_at(HitVolumes.chest(one), 15)
		gunplay.steady = 1.0
		await _pull()
	craft.set_physics_process(true)
	t.check(one.health < 100.0, "and hit who is down there (%.0f left)" % one.health)
	gunplay.hold_aim(false)
	await t.frames(40)
	t.check(not player.visible and craft.door_side == 0 and player.vehicle == craft, "and are back at the stick afterwards")


# --- Those in the other car --------------------------------------------------------------

## A car of the traffic, `metres` along the street here, that goes nowhere.
func _traffic_car(id: String, at: Vector3) -> Node3D:
	var lanes: RefCounted = main.traffic.lanes
	var lane: int = lanes.nearest_lane(at)
	var car: Node3D = TrafficCar.new()
	car.setup(main.traffic, id, Content.vehicles[id], lane, lanes.next_point(lane, at), at, 0.0)
	main.traffic.add_child(car)
	car.global_position = at
	car.rotation = Vector3.ZERO
	car.speed = 0.0
	car.on_call = true
	return car


func _driver_hit() -> void:
	await _alone()
	var car := _traffic_car("base.sedan", HERE + Vector3(0, 0, -8))
	car.set_physics_process(false)
	await t.frames(3)
	player.global_position = car.global_position + Vector3(-6, 0, 0)
	var dice := RandomNumberGenerator.new()
	var from: Vector3 = player.global_position + Vector3(0.4, 1.3, 0)
	var at: Vector3 = car.driver_spot()
	var who: Dictionary = car.driver
	var hits: Array = shots.fire(player, Content.weapons["base.pistol"], from, (at - from).normalized(), 0.0, dice)
	var left := float(who.get("health", 100.0))
	var part: StringName = hits[0]["part"] if hits.size() == 1 else &""
	t.check(hits.size() == 1 and hits[0].get("found", false) and left < 100.0 and left > 0.0 and crimes.has("shooting"), "a shot through a window hits who sits behind it (%s, %.0f left, %s)" % [part, left, crimes])
	for i in 9:
		if car.became == null:
			shots.fire(player, Content.weapons["base.pistol"], from, (at - from).normalized(), 0.0, dice)
	var standing: Node3D = car.became
	t.check(who.get("down", false) and standing != null and crimes.has("killing"), "until nobody drives it any more (%s)" % [crimes])
	if standing:
		_cars.append(standing)


func _an_officer_fires_back() -> void:
	await _at_the_wheel()
	# (Nobody else comes: a car that pulls up behind you is in their line.)
	var response: Node = main.systems["response"]
	main.traffic.set_process(false)
	response.set_process(false)
	var cop := _traffic_car("base.police_car", HERE + Vector3(3.4, 0, 34))
	cop.set_physics_process(false)
	await t.frames(3)
	main.wanted.heat = main.wanted.STAR_HEAT[1]
	main.wanted.spotted()
	main.wanted._set_stars(2)
	main.wanted.seen = true
	var at_two: Node3D = cop._crew_foe()
	main.wanted.heat = main.wanted.STAR_HEAT[2]
	main.wanted._set_stars(3)
	main.wanted.set_process(false)
	main.wanted.seen = true
	cop._deploy_cool = 0.0
	cop._physics_process(1.0 / 60.0)
	t.check(at_two == null and cop.crew.people.size() == 1 and cop._crew_foe() == player, "at three stars there is a second officer in a patrol car, and they may fire; at two not (%s, %s in it, at %s)" % [at_two, cop.crew.people.keys(), cop._crew_foe()])
	if cop.crew.people.is_empty():
		cop.crew.seat(1, {"role": &"officer", "look": {}, "gun": "base.pistol", "skill": 0.3})
	cop.global_position = HERE + Vector3(3.4, 0.0, 10)
	cop.rotation = Vector3.ZERO
	cop.speed = 0.0
	cop.crew.gunners[1].dice.seed = 4
	cop.crew.show(true)
	var said := _shots_of(func(by: Node3D) -> bool: return by == cop)
	var first := INF
	var at_first := 0.0
	var harm := 0.0
	var fired := 0
	var latest := 0.0
	var stood_out := false
	t.quickly()
	for i in 60 * 60:
		cop.crew.step(1.0 / 60.0, player)
		stood_out = stood_out or cop.crew.gunners[1].out
		if said[0] > 0 and first == INF:
			first = i / 60.0
			at_first = GameState.health
		harm += 100.0 - GameState.health
		if said[0] > fired:
			fired = said[0]
			latest = i / 60.0
		GameState.health = 100.0
		await t.get_tree().physics_frame
	t.quickly(false)
	shots.fired.disconnect(said[1])
	t.check(stood_out and said[0] >= 4 and first > 0.4, "from the seat beside the driver the officer leans out and fires (%d shots, the first after %.1f s, the last after %.1f s)" % [said[0], first, latest])
	t.check(at_first == 100.0 and harm > 0.0 and harm < 200.0 and player.vehicle != null, "the first does not hit you, some of the others do: %.0f health in a minute 10 m before them, standing still (your car down to %.0f)" % [harm, player.vehicle.health if player.vehicle else 0.0])
	main.traffic.set_process(true)
	response.set_process(true)
	main.wanted.set_process(true)
	main.wanted.clear()


func _a_friend_beside_you() -> void:
	var car := await _at_the_wheel()
	var friend: Node3D = CastMember.new()
	friend.cast_as("bayport.teo", Content.people["bayport.teo"])
	friend.weapon = "base.pistol"
	main.npc_root.add_child(friend)
	friend.place(Transform3D(Basis.IDENTITY, HERE + Vector3(2, 0, 0)))
	friend.follow(player)
	friend.ride(car)
	var said := _shots_of(func(by: Node3D) -> bool: return by == friend)
	await t.frames(60)
	var quiet: int = said[0]
	var foe := _someone(HERE + Vector3(-_own(car) * 6.0, 0, 2.0))
	foe.add_to_group("fair_game")
	foe.state = "fight"
	foe.health = 400.0
	var took := await _until(10.0, func() -> bool: return foe.health < 400.0)
	shots.fired.disconnect(said[1])
	t.check(quiet == 0 and said[0] > 0 and took < 10.0 and player.vehicle == car and friend.vehicle == car, "whoever rides with you fires out of their window at who comes for you, and at nobody else (%d shots, hit after %.1f s)" % [said[0], took])
	var harm: float = friend.health
	car.occupant_hit(friend._place, &"torso", 20.0, foe)
	t.check(friend.health < harm, "and can be hit there")


func _company() -> void:
	await _alone()
	var company: Node = main.systems["company"]
	var missions: Node = main.systems["missions"]
	missions.run = null
	main.camera_rig.yaw = 0.0
	await t.frames(2)
	company.ask("bayport.teo")
	var friend: Node3D = company.friend
	var far: float = friend.global_position.distance_to(player.global_position) if friend else 0.0
	var seen: bool = friend != null and preload("res://core/around.gd").in_view(main, friend.global_position + Vector3.UP, 90.0)
	t.quickly()
	var took := await _until(40.0, func() -> bool: return company.friend != null and company.friend.global_position.distance_to(player.global_position) < 5.0)
	t.quickly(false)
	t.check(far > 15.0 and not seen and took < 40.0 and friend.weapon == "base.pistol", "rung up, a friend comes from round a corner (%.0f m, there after %.0f s)" % [far, took])
	company.ask("bayport.teo")
	t.check(company.friend == null and company.who == "" and friend.order == "run", "and goes home when asked to")
	company.ask("bayport.teo")
	var again: Node3D = company.friend
	if again:
		again.take_hit(1000.0, null)
	company.ask("bayport.teo")
	t.check(again != null and company.friend == null, "hurt, they are no company for a while")
	company.restore({})


func _hunted() -> void:
	await _alone()
	var gangs: Node = main.get_node("Gangs")
	var hunters: Node = main.systems["hunters"]
	gangs.wronged.emit("bayport.dock_nine")
	t.check(hunters._due.has("bayport.dock_nine") and hunters.hunts.is_empty(), "a gang you hurt one of does not come at once (in %.0f s)" % hunters._due.get("bayport.dock_nine", 0.0))
	hunters._due.clear()
	main.camera_rig.yaw = 0.0
	var hunt: RefCounted = null
	for i in 10:
		hunt = hunters.send("bayport.dock_nine")
		if hunt:
			break
		await t.frames(2)
	t.check(hunt != null and hunt.cars.size() == 1, "but it comes, by car")
	if hunt == null:
		return
	var car: Node3D = hunt.cars[0]
	var in_it: int = 1 + car.crew.people.size()
	var away: float = car.global_position.distance_to(player.global_position)
	t.check(in_it >= 2 and away > 60.0 and car.def["id"] == Content.kinds("gangs")["bayport.dock_nine"]["car"], "%d of them in it, from %.0f m away" % [in_it, away])
	t.quickly()
	var out := func() -> Array: return t.get_tree().get_nodes_in_group("npc").filter(func(one: Node3D) -> bool: return one.get_meta(&"gang", "") == "bayport.dock_nine" and one.get("gun") != null)
	var there := await _until(90.0, func() -> bool:
		GameState.health = 100.0
		return out.call().size() >= in_it)
	t.quickly(false)
	var them: Array = out.call()
	t.check(there < 90.0 and them.all(func(one: Node3D) -> bool: return one.state == "fight"), "it finds you, and with you on foot they all get out to fight (%d after %.0f s)" % [them.size(), there])
	for one: Node3D in them:
		one.take_hit(1000.0, player)
	await t.frames(40)
	t.check(hunters.hunts.is_empty() and hunters._rests.has("bayport.dock_nine"), "with all of them down it is over, for a while")
	for one in t.get_tree().get_nodes_in_group("vehicle"):
		if one.vehicle_id == "base.pickup" and one.left_behind:
			_cars.append(one)


# --- Heard and seen ----------------------------------------------------------------------

func _who_hears_it() -> void:
	var minds := []
	for fitted: Array in [[], ["base.suppressor"]]:
		await _alone()
		var them: Array[Node3D] = []
		for i in 12:
			them.append(_someone(HERE + Vector3(3.0 if i % 2 else -3.0, 0, -4.0 - i * 2.5), false))
		await t.frames(3)
		var flashes: int = shots._next["flash"]
		shots.fire(player, Weapon.new("base.pistol", -1, fitted).def, HERE + Vector3(0, 1.4, 0), Vector3(0.1, 1.0, 0.0).normalized(), 0.0, gunplay.dice)
		minds.append([them.filter(func(one: Node3D) -> bool: return one.state != "walk").size(), shots._next["flash"] - flashes, crimes.duplicate()])
	t.check(minds[0][0] >= 6 and minds[1][0] * 2 <= minds[0][0], "of twelve down the street %d mind a shot, and %d one through a suppressor" % [minds[0][0], minds[1][0]])
	t.check(minds[0][1] != 0 and minds[1][1] == 0 and minds[0][2].has("gunfire") and not minds[1][2].has("gunfire"), "which makes no flash, and is no gunfire to the street (%s, %s)" % [minds[0][2], minds[1][2]])


func _seen_with_it() -> void:
	var minds := []
	for facing: bool in [true, false]:
		await _alone()
		main.systems["reactions"].rng.seed = 21
		main.systems["reactions"]._saw_gun.clear()
		var them: Array[Node3D] = []
		for i in 10:
			var one := _someone(HERE + Vector3(-3.0 + i * 0.7, 0, -4.0 - (i % 3)))
			if not facing:
				one.rotate_y(PI)
			them.append(one)
		gunplay.take("base.pistol")
		gunplay.draw(0)
		await t.frames(90)
		minds.append(them.filter(func(one: Node3D) -> bool: return one.state != "walk").size())
	t.check(minds[0] >= 3 and minds[1] == 0, "carried openly, a weapon is minded by some who see it (%d of 10) and by nobody who does not (%d)" % minds)


# --- The bench, and what lies about ------------------------------------------------------

## Whatever is for sale and whatever is fitted beside it: on the counter, not in the till
## and not in one another.
func _room_on_the_counter() -> void:
	var way: Array = store.shop["way"]
	var facade := Transform3D(Basis(Vector3.UP, store.shop["yaw"]), Vector3.ZERO)
	facade.origin = (way[4] as Vector3) - facade.basis * Vector3(0, 0, -0.4)
	# (Its end is midway between the counter's and the wall: core/street_kit.gd.)
	var width := absf((facade.affine_inverse() * (way[1] as Vector3)).x) * 4.0 - 2.6
	var half := StreetKit.counter_width(width) * 0.5
	var till := AABB(StreetKit.till_at(width) - StreetKit.TILL * 0.5, StreetKit.TILL)
	var amiss: Array[String] = []
	var for_sale := 0.0
	for id: String in Content.weapons:
		var one: Node3D = WeaponInHand.model_of(id)
		store.lay(one, Vector3(store.GOODS, 0.05, -0.05))
		var takes: AABB = facade.affine_inverse() * store.counter.global_transform * store.span(one)
		for_sale = maxf(for_sale, takes.end.x + half)
		if takes.intersects(till) or takes.position.x < -half:
			amiss.append("%s for sale %s" % [id, takes])
		one.free()
	var least := INF
	var longest := 0.0
	for id: String in Content.weapons:
		var fits: Array = store.bench.options(id)
		if fits.is_empty():
			continue
		var one: Node3D = WeaponInHand.model_of(id, Attachments.fitting(fits, id))
		store.lay(one, store.bench.LIES)
		var takes: AABB = facade.affine_inverse() * store.bench.global_transform * store.span(one)
		least = minf(least, takes.position.x + half)
		longest = maxf(longest, takes.size.x)
		if takes.intersects(till) or takes.end.x > half:
			amiss.append("%s on the bench %s" % [id, takes])
		one.free()
	t.check(amiss.is_empty() and least > for_sale and longest > 1.0, "every weapon has room on the bench with all that fits it (the longest %.2f m), clear of the till and of what is for sale beside it (%.2f m along the counter to %.2f) %s" % [longest, for_sale, least, amiss])


func _at_the_bench() -> void:
	await _alone()
	main.day_night.set_time(12.0)
	main.update_shops()
	await t.frames(3)
	var bench: Node3D = store.bench
	gunplay.take("base.pistol")
	gunplay.take("base.smg")
	gunplay.draw(0)
	player.global_position = bench.global_transform * Vector3(0, 0, -0.7)
	player.global_position.y = HERE.y
	await t.frames(20)
	t.check(bench.can_interact(player), "at the end of the gun store's counter there is a bench")
	_room_on_the_counter()
	bench.at = bench.options("base.pistol").find("base.suppressor")
	GameState.money = 100
	bench.interact(player)
	var poor: bool = gunplay.carried[0].fitted.is_empty()
	GameState.money = 5000
	bench.interact(player)
	var paid := 5000 - GameState.money
	t.check(poor and gunplay.carried[0].fitted == ["base.suppressor"] and paid == Attachments.all()["base.suppressor"]["price"], "what you pay for there is on the weapon in your hand ($%d)" % paid)
	bench.interact(player)
	var off: bool = gunplay.carried[0].fitted.is_empty()
	bench.interact(player)
	gunplay.draw(1)
	bench.at = bench.options("base.smg").find("base.suppressor")
	bench.interact(player)
	t.check(off and gunplay.carried[0].fitted == ["base.suppressor"] and gunplay.carried[1].fitted == ["base.suppressor"] and 5000 - GameState.money == paid, "off and on, and on another weapon, for nothing more")
	var kept: Dictionary = JSON.parse_string(JSON.stringify(gunplay.save()))
	gunplay.strip()
	gunplay.kit.clear()
	gunplay.restore(kept)
	t.check(gunplay.carried.size() == 2 and gunplay.carried[1].fitted == ["base.suppressor"] and gunplay.kit == ["base.suppressor"], "and it is all there after a save")
	gunplay.kit.clear()


func _laid_down() -> void:
	await _alone()
	gunplay.take("base.pistol", 5, ["base.dot_sight"])
	gunplay.draw(0)
	await t.frames(5)
	Input.action_press("drop")
	await t.frames(50)
	Input.action_release("drop")
	var lies := t.get_tree().get_nodes_in_group("interactable").filter(func(node: Node) -> bool: return node.get("id") == "base.pistol" and node.has_method("interact") and node.global_position.distance_to(player.global_position) < 2.0)
	t.check(gunplay.carried.is_empty() and lies.size() == 1, "held long enough, the drop key lays down what is in your hand")
	if lies.size() == 1:
		lies[0].interact(player)
		t.check(gunplay.has("base.pistol") and gunplay.carried[0].loaded == 5 and gunplay.carried[0].fitted == ["base.dot_sight"], "to be picked up as it was")


# --- What goes off -----------------------------------------------------------------------

func _lobbed() -> void:
	await _alone()
	_wall(HERE + Vector3(0, 1.5, -18), Vector3(6, 3, 0.4))
	var one := _someone(HERE + Vector3(1.0, 0, -16))
	gunplay.take("base.launcher")
	gunplay.draw(0)
	gunplay.hold_aim(true)
	await _look_at(HERE + Vector3(0, 1.6, -18))
	gunplay.steady = 1.0
	await _pull()
	var took := await _until(4.0, func() -> bool: return one.state in ["thrown", "down"])
	t.check(took > 0.2 and took < 4.0 and gunplay.weapon().loaded == gunplay.weapon().magazine() - 1, "a launcher's round flies, and goes off against what it meets (%.1f s)" % took)
	t.check(is_equal_approx(GameState.health, 100.0), "far enough away not to hurt you")


func _stuck() -> void:
	await _alone()
	var car: Node3D = main.spawn_vehicle("base.sedan", HERE + Vector3(0, 0.2, -14), 0.0, "test:arms")
	_cars.append(car)
	await t.frames(20)
	gunplay.take("base.sticky_bomb", 2)
	gunplay.draw(0)
	var bomb := ThrownWeapon.new()
	main.add_child(bomb)
	bomb.throw(main, "base.sticky_bomb", player, car.global_position + Vector3(0.2, 1.0, 4.0), Vector3(0, 1.0, -12))
	var on := await _until(2.0, func() -> bool: return bomb.stuck)
	var before: Vector3 = bomb.global_position - car.global_position
	car.set_physics_process(false)
	car.global_position += Vector3(0, 0, -3)
	await t.frames(3)
	t.check(on < 2.0 and bomb._on == car and (bomb.global_position - car.global_position).distance_to(before) < 0.05, "one kind stays where it lands, and goes where that goes")
	await t.frames(120)
	var whole: float = car.health
	t.check(is_instance_valid(bomb) and gunplay._may_set_off() and is_equal_approx(car.health, whole), "it waits for you")
	car.set_physics_process(true)
	gunplay.set_off()
	await t.frames(20)
	t.check(not is_instance_valid(bomb) and (car.health < whole * 0.6 or car.wrecked) and not gunplay._may_set_off(), "and goes off when you say so (%.0f of %.0f)" % [car.health, whole])


func _poured() -> void:
	await _alone()
	var trail: Node3D = FuelTrail.of(t.get_tree())
	trail.spots.clear()
	trail.burning.clear()
	gunplay.take("base.petrol_can")
	gunplay.draw(0)
	gunplay.pull(true)
	Input.action_press("move_forward")
	await t.frames(150)
	Input.action_release("move_forward")
	gunplay.pull(false)
	var count: int = trail.spots.size()
	var first: Vector3 = trail.spots[0] if count else Vector3.ZERO
	var last: Vector3 = trail.spots[count - 1] if count else Vector3.ZERO
	t.check(count >= 6 and first.distance_to(last) > 4.0 and gunplay.rounds["base.petrol_can"] == 20 - count, "a can of petrol leaves a trail behind you (%d pools over %.1f m)" % [count, first.distance_to(last)])
	player.global_position = last + Vector3(5, 0.1, 0)
	var one := _someone(first)
	await t.frames(10)
	var dice := RandomNumberGenerator.new()
	shots.fire(player, Content.weapons["base.pistol"], last + Vector3(0.6, 1.2, 0), Vector3(-0.45, -1.2, 0).normalized(), 0.0, dice)
	var ran := await _until(8.0, func() -> bool: return one.health < 100.0)
	t.check(ran > 0.4 and ran < 8.0, "a shot into one end lights it, and the fire runs to the other (%.1f s for %.1f m)" % [ran, first.distance_to(last)])
	await _alone()
	trail.spots.clear()
	trail.burning.clear()


# --- On your feet ------------------------------------------------------------------------

func _loads() -> void:
	await _alone()
	gunplay.take("base.pistol", 3)
	gunplay.add_rounds("light", 40)
	gunplay.draw(0)
	await t.frames(5)
	gunplay.reload()
	await t.frames(12)
	var at_it: String = player._model.pose
	gunplay.hold_aim(true)
	await t.frames(12)
	var aimed: String = player._model.pose
	var took := await _until(4.0, func() -> bool: return gunplay.weapon().loaded == 12)
	await t.frames(5)
	t.check(at_it == "reload_one" and aimed == "reload_one" and took < 2.0 and player._model.pose == "aim_one", "both hands load a weapon, and then it is up again (%s, %s, %s)" % [at_it, aimed, player._model.pose])
	var ways := {}
	for id: String in ["base.pistol", "base.rifle", "base.shotgun"]:
		gunplay.hands.hold(id)
		ways[gunplay.hands._reload_pose()] = true
	t.check(ways.size() == 3, "each kind in its own way (%s)" % [ways.keys()])


func _on_to_the_next() -> void:
	await _alone()
	var cover: Node = main.systems["cover"]
	_wall(HERE + Vector3(-3, 0.45, -1.5), Vector3(2, 1.1, 0.4))
	_wall(HERE + Vector3(3, 0.45, -1.5), Vector3(2, 1.1, 0.4))
	player.global_position = HERE + Vector3(-3, 0, 0)
	await t.frames(10)
	cover.take()
	await t.frames(40)
	var alone: bool = cover.run_on()
	Input.action_press("move_right")
	await t.frames(2)
	var ran: bool = cover.run_on()
	var took := await _until(4.0, func() -> bool: return cover.covered())
	Input.action_release("move_right")
	await t.frames(20)
	t.check(not alone and ran and took > 0.4 and took < 2.0 and cover.covered() and absf(player.global_position.x - HERE.x - 3.0) < 1.3, "with a way held you run from one cover to the next (%.1f s, at %.1f m)" % [took, player.global_position.x - HERE.x])
	cover.leave()


# --- The other side ----------------------------------------------------------------------

func _gives_up() -> void:
	var gave := 0
	var lies := 0
	for i in 8:
		await _alone()
		var gun := _armed(HERE + Vector3(0, 0, -9))
		gun.dice.seed = i
		gun.who.health = 12.0
		gun._start_health = 100.0
		gun.fight(1.0 / 60.0)
		if gun.who.state == "busy" and gun.who.job.get("pose", "") == "hands_up":
			gave += 1
			await t.frames(2)
			lies += int(t.get_tree().get_nodes_in_group("interactable").any(func(node: Node) -> bool: return node.get("id") == "base.pistol" and node.has_method("interact")))
	t.check(gave >= 2 and gave <= 7 and lies == gave, "beaten, with you close, some throw their weapon down and put their hands up; others run (%d of 8)" % gave)


func _flushed_out() -> void:
	await _alone()
	Gunman._last_grenade = -INF
	var gun := _armed(HERE + Vector3(0, 0, -16))
	gun.grenades = 1
	for i in 20:
		gun.fight(1.0 / 60.0)
		await t.get_tree().physics_frame
	_wall(HERE + Vector3(0, 0.75, -1.5), Vector3(5, 1.7, 0.3))
	player.crouch()
	var bombs := []
	for i in 60 * 11:
		GameState.health = 100.0
		gun.fight(1.0 / 60.0)
		bombs = t.get_tree().get_nodes_in_group(ThrownWeapon.LIVE)
		if not bombs.is_empty():
			break
		await t.get_tree().physics_frame
	t.check(bombs.size() == 1 and gun.grenades == 0, "stay behind something, and whoever has a grenade throws it")
	if bombs.is_empty():
		return
	var fuse: float = bombs[0].left()
	var near := INF
	while is_instance_valid(bombs[0]) and bombs[0].left() > 0.1:
		near = bombs[0].global_position.distance_to(player.global_position)
		await t.get_tree().physics_frame
	t.check(fuse > 2.0 and near < 7.0, "it lands by you and leaves you time to go (%.1f m away, %.1f s)" % [near, fuse])
	await t.frames(20)
	player.stand_up()
	await _alone()
	var other := _armed(HERE + Vector3(0, 0, -12))
	var live := ThrownWeapon.new()
	main.add_child(live)
	live.throw(main, "base.grenade", player, other.who.global_position + Vector3(0.8, 0.4, 0), Vector3.ZERO)
	for i in 70:
		other.fight(1.0 / 60.0)
		await t.get_tree().physics_frame
	var ran: float = other.who.global_position.distance_to(live.global_position) if is_instance_valid(live) else 0.0
	t.check(ran > 4.0, "and from one at their own feet they run (%.1f m)" % ran)
	if is_instance_valid(live):
		live.free()


func _kept_busy() -> void:
	await _alone()
	var one := _armed(HERE + Vector3(-1, 0, -16))
	var mate := _armed(HERE + Vector3(2, 0, -17))
	for i in 60:
		GameState.health = 100.0
		one.fight(1.0 / 60.0)
		mate.fight(1.0 / 60.0)
		await t.get_tree().physics_frame
	_wall(HERE + Vector3(0, 0.75, -1.5), Vector3(5, 1.7, 0.3))
	player.crouch()
	await t.frames(12)
	var said := _shots_of(func(by: Node3D) -> bool: return by == mate.who)
	mate.weapon.loaded = 12
	one.who.gun = one
	mate.who.gun = mate
	one._ask_for_cover()
	for i in 150:
		GameState.health = 100.0
		mate.fight(1.0 / 60.0)
		await t.get_tree().physics_frame
	shots.fired.disconnect(said[1])
	t.check(said[0] >= 2, "while one goes round, the other fires at where you hide (%d shots)" % said[0])
	player.stand_up()


## Something wide between the two of you, and you stay where you are: they do not stand before
## it for good, but come round to where they see you.
func _round_it() -> void:
	await _alone()
	# (It stands there before they come: they never saw you, so no cover or flank they had
	# already set out for takes them round it by chance.)
	_wall(HERE + Vector3(0, 1.2, -5), Vector3(5, 2.4, 0.3))
	await t.frames(3)
	var one := _armed(HERE + Vector3(0, 0, -9))
	var said := _shots_of(func(by: Node3D) -> bool: return by == one.who)
	var after := 0.0
	var gave_up := 0
	var hid := true
	while said[0] == 0 and after < 13.0:
		GameState.health = 100.0
		if not one.fight(1.0 / 60.0):
			gave_up += 1
		if after < 1.0:
			hid = hid and not one._sees
		await t.get_tree().physics_frame
		after += 1.0 / 60.0
	shots.fired.disconnect(said[1])
	t.check(hid and said[0] > 0 and gave_up == 0, "who cannot see you for what stands between goes round it, and fires (hidden at first: %s, after %.1f s, from %s, gave up %d times)" % [hid, after, one.who.global_position - HERE, gave_up])


# --- Fists -------------------------------------------------------------------------------

func _brawl() -> void:
	await _alone()
	var brawl: Node = main.systems["brawl"]
	var them: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		var one := _someone(HERE + Vector3(side * 1.1, 0, -1.1))
		one.state = "fight"
		one._foe = player
		them.append(one)
	gunplay.hold_aim(true)
	await _look_at(HitVolumes.chest(them[0]), 20)
	var first: Node3D = brawl.rival
	var to: Vector3 = them[0].global_position - player.global_position
	var off := absf(angle_difference(player.facing(), atan2(-to.x, -to.z)))
	await _look_at(HitVolumes.chest(them[1]), 30)
	t.check(first == them[0] and off < 0.25 and brawl.rival == them[1], "against two you square up to the one you look at, and to the other when you look there (%.0f degrees off)" % rad_to_deg(off))
	them[1].health = 4.0
	player.punch()
	await _until(1.5, func() -> bool: return them[1].state in ["thrown", "down"])
	t.check(them[1].state in ["thrown", "down"] and brawl.LAST.has(brawl.ended_with) and them[0].state == "fight", "and the blow that ends it is one of its own (%s)" % brawl.ended_with)
	gunplay.hold_aim(false)
	await t.frames(5)
	t.check(brawl.rival == null and player.rival == null, "let go, and you are free of them")


func _hurt_from_there() -> void:
	await _alone()
	var one := _someone(HERE + Vector3(6, 0, 0))
	gunplay.reticle._hurts.clear()
	player.take_hit(5.0, one)
	await t.frames(2)
	var marks: Array = gunplay.reticle._hurts
	var turned: float = gunplay.reticle._turned_to(marks[0][0]) if marks.size() == 1 else INF
	t.check(marks.size() == 1 and absf(turned - PI * 0.5) < 0.2 and gunplay.reticle.visible, "hurt from your right, the picture says so on the right (%.0f degrees)" % rad_to_deg(turned))
