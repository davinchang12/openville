extends RefCounted
## Weapons and fights: content/base/weapons, core/weapon.gd, core/hit_volumes.gd,
## core/shots.gd, core/gunplay.gd, core/gunman.gd, core/weapon_rack.gd, core/gun_store.gd and
## the fists in core/player.gd. On the street along x = 0 with nobody about but who each
## check puts there. Every die is thrown from a seed.

const Weapon := preload("res://core/weapon.gd")
const HitVolumes := preload("res://core/hit_volumes.gd")
const Gunman := preload("res://core/gunman.gd")
const Body := preload("res://core/body_mesh.gd")
const ThrownWeapon := preload("res://core/thrown_weapon.gd")
const HERE := Vector3(2.5, 0.1, 40)

var t: Node
var main: Node
var player: Node3D
var gunplay: Node
var shots: Node3D
var rack: Node
var store: Node
var crimes: Array[String] = []
var _walls: Array[Node] = []


func run(p_t: Node) -> void:
	t = p_t
	_data()
	_cone()
	_magazine()
	main = await t.world()
	player = main.player
	gunplay = main.systems["gunplay"]
	shots = main.systems["shots"]
	rack = main.systems["weapon_rack"]
	store = main.systems["gun_store"]
	main.systems["missions"].set_process(false)  # (nobody stands about with work for you)
	gunplay.dice.seed = 11
	GameState.crime.connect(_on_crime)
	main.traffic.set_process(false)
	if main.highway:
		main.highway.set_process(false)
	for car in t.get_tree().get_nodes_in_group("on_wheels"):
		car.traffic.retire(car)
	await _parts_of_people()
	await _parts_of_cars()
	await _walls_stop_it()
	await _aimed()
	await _help_for_a_thumb()
	await _brandished()
	await _armour()
	await _room_on_you()
	await _thrown()
	await _fists()
	await _behind_something()
	_human_error()
	await _takes_cover()
	await _first_past_you()
	await _gunman_in_the_open()
	await _what_it_takes()
	await _the_store()
	await _the_trunk()
	await _kept()
	GameState.crime.disconnect(_on_crime)


func _on_crime(kind: String, _where: Vector3, by: Node) -> void:
	if by == player:
		crimes.append(kind)


func _afresh() -> void:
	main.wanted.clear()
	main.wanted._backup_check = INF
	for one in t.get_tree().get_nodes_in_group("npc"):
		if not one.posted():
			one.free()
	for wall in _walls:
		wall.free()
	_walls.clear()
	if player.vehicle:
		player.exit_vehicle()
	player.get_up()
	main.systems["cover"].leave()
	main.systems["skills"].restore({})  # (nobody has practised anything)
	player.global_position = HERE
	player.velocity = Vector3.ZERO
	player.set_facing(0.0)
	player._punch_cool = 0.0
	player._combo_left = 0.0
	player._counter_left = 0.0
	player._dodging = 0.0
	GameState.health = GameState.MAX_HEALTH
	gunplay.strip()
	gunplay.hold_aim(false)
	gunplay.pull(false)
	gunplay.device = &"mouse"
	gunplay._since_brandished = INF
	main.camera_rig.yaw = 0.0
	main.camera_rig.pitch = -0.1
	main.camera_rig.snap_to_target()
	crimes.clear()
	shots._noise.clear()
	await t.frames(4)
	crimes.clear()


## Someone standing still there, facing you or with their back to you.
func _someone(at: Vector3, facing_you := true) -> Node3D:
	var one: Node3D = t._stander(at)
	one.fighter = false
	one._back_to_walking()
	one.set_process(false)
	one.visible = true
	one.look_at(one.global_position + Vector3(0, 0, 1 if facing_you else -1), Vector3.UP)
	return one


func _wall(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	main.add_child(body)
	body.global_position = at
	_walls.append(body)


func _until(most: float, so: Callable) -> float:
	for i in int(most * 60.0):
		if so.call():
			return i / 60.0
		await t.get_tree().physics_frame
	return INF


## The camera on a point, as a hand on the mouse would put it.
func _look_at(point: Vector3, steps := 45) -> void:
	for i in steps:
		var way: Vector3 = (point - main.camera_rig._camera.global_position).normalized()
		main.camera_rig.yaw = atan2(-way.x, -way.z)
		main.camera_rig.pitch = asin(way.y)
		await t.get_tree().process_frame
		await t.get_tree().physics_frame


# --- Numbers -----------------------------------------------------------------------------

func _data() -> void:
	var classes := {}
	for id: String in Content.weapons:
		classes[Content.weapons[id]["class"]] = true
	t.check(classes.size() == 8, "weapons of every class: %s" % [classes.keys()])
	var pistol: Dictionary = Content.weapons["base.pistol"]
	var near: Array = [&"limb", &"torso", &"head"].map(func(part: StringName) -> float: return Weapon.damage(pistol, 5.0, part))
	t.check(near[0] < near[1] and near[1] < near[2] and near[2] >= 100.0, "a hit in the head counts for more than one in the body, and that for more than an arm (%.0f, %.0f, %.0f)" % [near[2], near[1], near[0]])
	var far: Array = [5.0, 18.0, 36.0, 55.0, 110.0].map(func(metres: float) -> float: return Weapon.damage(pistol, metres, &"torso"))
	t.check(far[0] == far[1] and far[1] > far[2] and far[2] > far[3] and is_equal_approx(far[3], far[4]) and is_equal_approx(far[4], far[0] * pistol["far_share"]), "and less with the distance (%s)" % [far])


func _cone() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 3
	var aim := Vector3(0.3, -0.2, -1.0).normalized()
	var angle := deg_to_rad(4.0)
	var widest := 0.0
	var sum := Vector3.ZERO
	for i in 4000:
		var way := Weapon.within_cone(aim, angle, dice)
		widest = maxf(widest, way.angle_to(aim))
		sum += way
	t.check(widest <= angle + 0.0005 and widest > angle * 0.9 and sum.normalized().angle_to(aim) < angle * 0.05, "no shot leaves its cone, and they are spread all round the aim (widest %.2f of 4 degrees)" % rad_to_deg(widest))
	var rifle := Weapon.new("base.rifle")
	var still := rifle.spread(1.0)
	var hip := rifle.spread(0.0)
	for i in 8:
		rifle.fire()
		rifle.tick(0.11)
	var burst := rifle.spread(1.0)
	rifle.tick(2.0)
	t.check(still < hip and burst > still * 1.5 and is_equal_approx(rifle.spread(1.0), still), "aimed it strays less than from the hip, in a burst more, and it settles (%.2f, %.2f, %.2f degrees)" % [rad_to_deg(still), rad_to_deg(hip), rad_to_deg(burst)])


func _magazine() -> void:
	var pistol := Weapon.new("base.pistol")
	var fired := 0
	var early := pistol.fire() and not pistol.fire()
	pistol.tick(1.0)
	fired = 1
	while pistol.fire():
		fired += 1
		pistol.tick(1.0)
	t.check(early and fired == pistol.magazine(), "as many shots as the magazine holds, no faster than its rate, and then none (%d)" % fired)
	var began := pistol.reload() and not pistol.reload() and not pistol.fire()
	var done := 0.0
	while not pistol.tick(0.05) and done < 5.0:
		done += 0.05
	t.check(began and absf(done - float(pistol.def["reload"])) < 0.11 and pistol.fill(5) == 5 and pistol.loaded == 5 and pistol.fill(50) == pistol.magazine() - 5, "a reload takes its time (%.2f s), and takes what there is" % done)


# --- What is hit -------------------------------------------------------------------------

func _parts_of_people() -> void:
	await _afresh()
	var one := _someone(HERE + Vector3(0, 0, -8))
	await t.frames(20)
	var bones: Skeleton3D = one._body._pelvis
	var found := {}
	for where: Array in [[Body.HEAD, Vector3(0, 0.12, 0)], [Body.SPINE, Vector3(0, 0.2, 0)], [Body.THIGH_L, Vector3(0, -0.2, 0)], [Body.SHIN_R, Vector3(0, -0.2, 0)]]:
		var at: Vector3 = bones.global_transform * (bones.get_bone_global_pose(where[0]) * (where[1] as Vector3))
		var hit := HitVolumes.ray(main, at + Vector3(0, 0, 6), at - Vector3(0, 0, 6), [player])
		found[where[0]] = [hit.get("part", &""), hit.get("who") == one, absf(float(hit.get("far", 0.0)) - 5.9) < 0.12]
	t.check(found[Body.HEAD] == [&"head", true, true] and found[Body.SPINE] == [&"torso", true, true] and found[Body.THIGH_L] == [&"limb", true, true] and found[Body.SHIN_R] == [&"limb", true, true], "a shot finds the head, the body and the legs where they are drawn (%s)" % [found])
	var over := HitVolumes.ray(main, one.global_position + Vector3(0.55, 1.7, 6), one.global_position + Vector3(0.55, 1.7, -6), [player])
	t.check(over.get("who") != one, "and past the shoulder it goes by")
	var before: float = one.health
	shots.hurt(one, &"limb", Weapon.damage(Content.weapons["base.pistol"], 5.0, &"limb"), player, one.global_position)
	var arm: float = before - one.health
	t.check(arm > 0.0 and one.state != "down" and crimes == ["shooting"], "a shot in the arm hurts, and is a crime (%.0f, %s)" % [arm, crimes])
	shots.hurt(one, &"head", Weapon.damage(Content.weapons["base.pistol"], 5.0, &"head"), player, one.global_position)
	t.check(one.state == "down" and crimes == ["shooting", "killing"], "one in the head puts them down (%s, %s)" % [one.state, crimes])
	one.set_process(true)
	await t.frames(40)
	var lying := HitVolumes.chest(one)
	t.check(lying.y < 0.6, "someone lying down is hit lying down (%.2f m up)" % lying.y)


func _parts_of_cars() -> void:
	await _afresh()
	var car: Node3D = t._first_vehicle("base.hatchback")
	car.global_transform = car.home
	await t.frames(3)
	var side: Vector3 = car.global_basis.x.normalized()
	var wheel: Dictionary = car._model.wheels[0]
	var tyre: Vector3 = car.global_transform * (wheel["center"] as Vector3)
	if (tyre - car.global_position).dot(side) < 0.0:
		side = -side
	var hit := HitVolumes.ray(main, tyre + side * 4.0, tyre, [player])
	t.check(hit.get("part") == &"tyre" and hit.get("who") == car and hit.get("surface") == &"rubber", "a shot finds a tyre (%s)" % [hit.get("part")])
	var seen := {}
	for y in range(3, 17):
		for z in range(-22, 23, 2):
			var at: Vector3 = car.global_transform * Vector3(0.0, y * 0.1, z * 0.1)
			seen[HitVolumes.vehicle(car, at + side * 4.0, -side, 4.0).get("part", &"")] = true
	t.check(seen.has(&"glass") and seen.has(&"tank") and seen.has(&"body") and seen.has(&"tyre") and seen.has(&""), "from the side there are windows, a tank, bodywork and air round it (%s)" % [seen.keys()])
	var whole: float = car.health
	shots.hurt(car, &"body", 40.0, player, car.global_position)
	t.check(car.health < whole, "and it is the worse for a hit (%.0f to %.0f)" % [whole, car.health])
	car.set_condition(100.0)


func _walls_stop_it() -> void:
	await _afresh()
	var one := _someone(HERE + Vector3(0, 0, -8))
	await t.frames(10)
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	var from := HERE + Vector3(0, 1.3, -0.5)
	var aim := (HitVolumes.chest(one) - from).normalized()
	_wall(HERE + Vector3(0, 1.5, -4), Vector3(3, 3, 0.2))
	await t.frames(2)
	var hits: Array = shots.fire(player, Content.weapons["base.rifle"], from, aim, 0.01, dice)
	t.check(is_equal_approx(one.health, 100.0) and hits.size() == 1 and hits[0]["who"] == null and absf(hits[0]["far"] - 3.4) < 0.1, "a wall stops a shot (%s)" % [hits.map(func(h: Dictionary) -> float: return h["far"])])
	_walls.pop_back().free()
	await t.frames(2)
	hits = shots.fire(player, Content.weapons["base.rifle"], from, aim, 0.0, dice)
	t.check(one.health < 100.0 and hits[0]["who"] == one, "with the wall gone the same shot lands (%.0f health left)" % one.health)
	one.health = 1000.0
	hits = shots.fire(player, Content.weapons["base.shotgun"], from, aim, deg_to_rad(2.0), dice)
	t.check(hits.filter(func(h: Dictionary) -> bool: return h["who"] == one).size() > 1, "a shotgun sends many at once (%d of %d landed)" % [hits.filter(func(h: Dictionary) -> bool: return h["who"] == one).size(), Content.weapons["base.shotgun"]["pellets"]])
	t.check(shots.get_child_count() < 60, "and nothing is made for a shot: %d nodes used over and over" % shots.get_child_count())


# --- Aiming ------------------------------------------------------------------------------

func _aimed() -> void:
	await _afresh()
	var one := _someone(HERE + Vector3(0.4, 0, -10))
	gunplay.take("base.pistol")
	gunplay.draw(0)
	gunplay.add_rounds("light", 24)
	await t.frames(20)
	t.check(gunplay.hands.held == "base.pistol" and not gunplay.raised and player._model.pose == "stand", "a weapon drawn is in the hand, and down")
	gunplay.hold_aim(true)
	await _look_at(HitVolumes.chest(one))
	var rounds_at: Vector2 = gunplay.reticle._count.global_position - t.get_viewport().get_visible_rect().size * 0.5
	t.check(gunplay.reticle.visible and rounds_at.distance_to(Vector2(44, 30)) < 1.0, "the marks are in the middle of the picture, the rounds beside them (%s off it)" % rounds_at)
	t.check(gunplay.aiming and main.camera_rig.style == &"aim" and player._model.pose == "aim_one" and absf(angle_difference(player.facing(), main.camera_rig.yaw)) < 0.1 and gunplay.steady > 0.95, "aiming, the camera is over the shoulder and the body faces the same way")
	var barrel: Vector3 = gunplay.hands.muzzle() - player.global_position
	t.check(barrel.z < -0.4 and absf(barrel.y - 1.45) < 0.25, "the muzzle is out in front at eye height (%s)" % barrel)
	gunplay.pull(true)
	await t.frames(3)
	gunplay.pull(false)
	t.check(one.health < 100.0 and gunplay.weapon().loaded == gunplay.weapon().magazine() - 1, "one pull is one shot, and it goes where the camera looks (%.0f health left)" % one.health)
	gunplay.pull(true)
	await t.frames(60)
	gunplay.pull(false)
	t.check(gunplay.weapon().loaded == gunplay.weapon().magazine() - 2, "and holding the trigger of a pistol is one more")
	gunplay.reload()
	await t.frames(int(60 * float(gunplay.weapon().def["reload"])) + 10)
	t.check(gunplay.weapon().loaded == gunplay.weapon().magazine() and gunplay.rounds["light"] == 22, "a reload comes out of your pockets (%d left)" % gunplay.rounds["light"])
	gunplay.hold_aim(false)
	await t.frames(50)
	t.check(main.camera_rig.style == &"follow" and player._model.pose == "stand" and not player.aiming, "let go, and the weapon and the camera go back")
	gunplay.take("base.smg")
	gunplay.draw(1)
	await t.frames(30)
	gunplay.pull(true)
	await t.frames(30)
	var went: int = gunplay.weapon().magazine() - gunplay.weapon().loaded
	gunplay.pull(false)
	t.check(went >= 4 and not gunplay.aiming and gunplay.raised, "a submachine gun goes on for as long as you hold it, from the hip too (%d shots in half a second)" % went)


func _help_for_a_thumb() -> void:
	await _afresh()
	var one := _someone(HERE + Vector3(-1.0, 0, -12))
	await t.frames(10)
	var eye := HERE + Vector3(-0.5, 1.6, 1.5)
	var muzzle := HERE + Vector3(0.2, 1.4, -0.6)
	var way := Vector3(0, 0, -1)
	t.check(gunplay.meant(main, eye, way, muzzle, 0.16, 60.0, player) == one, "a thumb's aim finds whoever is near it")
	t.check(gunplay.meant(main, eye, way.rotated(Vector3.UP, 0.5), muzzle, 0.16, 60.0, player) == null, "and nobody who is not")
	_wall(HERE + Vector3(-1.0, 1.5, -9), Vector3(2.2, 3, 0.2))
	await t.frames(2)
	t.check(gunplay.meant(main, eye, way, muzzle, 0.16, 60.0, player) == null, "nor anyone behind a wall")
	_walls.pop_back().free()
	_wall(muzzle + Vector3(-0.1, 0.0, -0.8), Vector3(0.4, 0.6, 0.2))
	await t.frames(2)
	t.check(gunplay.meant(main, eye, way, muzzle, 0.16, 60.0, player) == null, "nor one you see but the weapon has something before it for")
	_walls.pop_back().free()
	await t.frames(2)
	gunplay.take("base.pistol")
	gunplay.draw(0)
	var drawn := {}
	for device: StringName in [&"mouse", &"touch"]:
		main.camera_rig.yaw = 0.0
		main.camera_rig.pitch = 0.0
		gunplay.hold_aim(true)
		for i in 60:
			gunplay.device = device
			await t.get_tree().physics_frame
		drawn[device] = main.camera_rig.yaw
		gunplay.hold_aim(false)
	t.check(drawn[&"mouse"] == 0.0 and drawn[&"touch"] > 0.01, "a mouse is left alone, a thumb is drawn towards them (%.3f, %.3f)" % [drawn[&"mouse"], drawn[&"touch"]])


func _brandished() -> void:
	await _afresh()
	var witness := _someone(HERE + Vector3(5, 0, -10))
	gunplay.take("base.pistol")
	gunplay.draw(0)
	await t.frames(20)
	var carried_only: int = crimes.size()
	gunplay.hold_aim(true)
	await t.frames(10)
	t.check(carried_only == 0 and crimes == ["brandish"], "a weapon in the hand is nobody's business, one held up is (%s)" % [crimes])
	t.check(witness.reports.size() == 1 and witness.reports[0]["kind"] == "brandish", "whoever sees it has something to tell")
	gunplay.pull(true)
	await t.frames(6)
	t.check(crimes.has("gunfire"), "and a shot is another (%s)" % [crimes])


# --- You ---------------------------------------------------------------------------------

func _armour() -> void:
	await _afresh()
	GameState.armour = 30.0
	player.take_hit(20.0, null)
	var first := [GameState.health, GameState.armour]
	player.take_hit(20.0, null)
	t.check(first == [100.0, 10.0] and is_equal_approx(GameState.health, 90.0) and GameState.armour == 0.0, "armour takes the blow first, and what gets through is yours (%s, then %.0f)" % [first, GameState.health])
	var one := _someone(HERE + Vector3(0, 0, -8))
	GameState.health = 100.0
	player.struck_by_shot(&"torso", 26.0, one, HERE)
	t.check(GameState.health < 95.0 and GameState.health > 80.0, "a pistol's shot takes about a tenth of you (%.0f left)" % GameState.health)
	GameState.health = 45.0
	player._calm = 100.0
	await t.frames(60 * 4)
	t.check(is_equal_approx(GameState.health, 50.0), "left alone, health comes back to a half and stays there (%.1f)" % GameState.health)
	var food: Node3D = main.spawn_item("bayport.hot_dog", HERE, "dyn:test")
	food._consume(food.def)
	t.check(GameState.health > 55.0, "food does the rest (%.0f)" % GameState.health)
	main.remove_item(food)


func _room_on_you() -> void:
	await _afresh()
	for id: String in ["base.pistol", "base.revolver", "base.shotgun", "base.rifle", "base.bat", "base.grenade", "base.petrol_bomb"]:
		gunplay.take(id)
	var refused: bool = gunplay.take("base.sniper") or gunplay.take("base.wrench")
	t.check(not refused and gunplay.carried.size() == 7, "two sidearms, two long guns, something to swing and two kinds to throw, and no more")
	await t.frames(3)
	t.check(gunplay.hands._worn.size() == 7 and gunplay.hands.held == "", "all of it is seen on you (%d)" % gunplay.hands._worn.size())
	gunplay.draw(3)
	await t.frames(3)
	t.check(gunplay.hands._worn.size() == 6 and gunplay.hands.held == "base.rifle", "but for the one in your hand")
	var order := []
	for i in 9:
		gunplay.next()
		order.append(gunplay.held)
	t.check(order == [4, 5, 6, -1, 0, 1, 2, 3, 4], "one button goes through them and empty hands (%s)" % [order])


func _thrown() -> void:
	await _afresh()
	var near := _someone(HERE + Vector3(0, 0, -11))
	var hidden := _someone(HERE + Vector3(3, 0, -11))
	var far := _someone(HERE + Vector3(0, 0, -22))
	_wall(HERE + Vector3(1.7, 1.5, -11), Vector3(0.2, 3, 3))
	await t.frames(3)
	var bomb: Node3D = ThrownWeapon.new()
	main.add_child(bomb)
	bomb.throw(main, "base.grenade", player, HERE + Vector3(0.6, 1.6, -1), Vector3(0, 4.0, -9.0))
	var lives := [1.0]
	while is_instance_valid(bomb) and lives[0] < 5.0:
		lives[0] = bomb._time
		await t.get_tree().physics_frame
	t.check(absf(lives[0] - float(Content.weapons["base.grenade"]["fuse"])) < 0.1, "a grenade goes off when its time is up (%.1f s)" % lives[0])
	t.check(near.health <= 0.0 or near.state in ["thrown", "down"], "whoever is near is thrown off their feet (%s, %.0f)" % [near.state, near.health])
	t.check(hidden.health > near.health + 20.0 and is_equal_approx(far.health, 100.0), "whoever is behind a wall has the better of it, and far off nothing happens (%.0f, %.0f, %.0f)" % [near.health, hidden.health, far.health])
	t.check(crimes.has("explosion"), "and the whole street heard it (%s)" % [crimes])
	await _afresh()
	var other := _someone(HERE + Vector3(0, 0, -9))
	var bottle: Node3D = ThrownWeapon.new()
	main.add_child(bottle)
	bottle.throw(main, "base.petrol_bomb", player, HERE + Vector3(0.9, 1.6, -7), Vector3(0, 0, -5.0))
	await t.frames(60)
	var fires := main.get_children().filter(func(node: Node) -> bool: return node.get_script() == load("res://core/ground_fire.gd"))
	var after_blast: float = other.health
	other.state = "walk"
	other.global_position = fires[0].global_position if not fires.is_empty() else HERE
	await t.frames(80)
	t.check(fires.size() == 1 and other.health < after_blast, "a petrol bomb leaves the ground burning, and that burns whoever stands in it (%.0f to %.0f)" % [after_blast, other.health])
	if not fires.is_empty():
		fires[0].free()


## As hard as that, or the little harder that the blows before it taught.
func _about(harm: float, should: float) -> bool:
	return harm > should - 0.01 and harm < should * 1.04


func _fists() -> void:
	await _afresh()
	var behind := _someone(HERE + Vector3(0, 0, -1.2), false)
	await t.frames(2)
	player.punch()
	t.check(_about(100.0 - behind.health, player.PUNCH_DAMAGE * player.FROM_BEHIND), "a blow from behind on someone who is not looking counts double (%.0f left)" % behind.health)
	await _afresh()
	var one := _someone(HERE + Vector3(0, 0, -1.2))
	one.health = 1000.0
	var took: Array[float] = []
	for i in 4:
		var had: float = one.health
		player._punch_cool = 0.0
		player.punch()
		took.append(had - one.health)
	t.check(_about(took[0], 34.0) and _about(took[1], 34.0) and _about(took[2], 34.0 * player.COMBO) and _about(took[3], 34.0), "the third blow in a row is the heavy one (%s)" % [took])
	await _afresh()
	var alone: bool = player.dodge(Vector3.ZERO)
	var fighting := _someone(HERE + Vector3(0, 0, -1.4))
	fighting.health = 1000.0
	fighting.state = "fight"
	fighting._foe = player
	var out: bool = player.dodge(Vector3.ZERO)
	player.take_hit(10.0, fighting)
	var health := GameState.health
	await t.frames(15)
	var moved := player.global_position.distance_to(HERE)
	player._dodging = 0.0
	player.global_position = HERE
	fighting.state = "fight"
	player.punch()
	t.check(not alone and out and health == 100.0 and moved > 0.8, "out of the way of a blow it does not land (%.1f m)" % moved)
	t.check(_about(1000.0 - fighting.health, 34.0 * player.COUNTER), "and the one you give back counts double (%.0f)" % (1000.0 - fighting.health))
	await _afresh()
	var bat: Dictionary = Content.weapons["base.bat"]
	gunplay.take("base.bat")
	gunplay.draw(0)
	var two := _someone(HERE + Vector3(0, 0, -1.9))
	two.health = 1000.0
	await t.frames(20)
	player._punch_cool = 0.0
	var landed: Node3D = player.punch()
	t.check(landed == two and _about(1000.0 - two.health, float(bat["damage"])) and float(bat["damage"]) > player.PUNCH_DAMAGE, "a bat reaches further than a fist and hits harder (%.0f)" % (1000.0 - two.health))


## Down behind a low wall, up to aim, and firing over it without looking.
func _behind_something() -> void:
	await _afresh()
	var cover: Node = main.systems["cover"]
	_wall(HERE + Vector3(0, 0.45, -1.5), Vector3(4, 1.1, 0.4))
	var foe := _someone(HERE + Vector3(0, 0, -12))
	await t.frames(10)
	var took: bool = cover.take()
	await t.frames(40)
	var eyes: Vector3 = foe.global_position + Vector3.UP * 1.6
	t.check(took and player._model.low and absf(player.global_position.z - (HERE.z - 1.3 + cover.GAP)) < 0.08, "from a step away you get down behind a low wall, close up to it (%.2f m off)" % (player.global_position.z - HERE.z + 1.3))
	t.check(not HitVolumes.clear(main, eyes, HitVolumes.chest(player)), "and it is between you and whoever is over there")
	Input.action_press("move_right")
	await t.frames(150)
	Input.action_release("move_right")
	var end := player.global_position.x - HERE.x
	t.check(cover.covered() and end > 1.2 and end < 2.0, "along it you go as far as it goes (%.2f of 2.00 m)" % end)
	player.global_position.x = HERE.x
	gunplay.take("base.pistol")
	gunplay.draw(0)
	gunplay.hold_aim(true)
	await t.frames(40)
	t.check(not player._model.low and HitVolumes.clear(main, eyes, HitVolumes.chest(player)) and cover.covered(), "aiming, you are up over it, and can be hit")
	await _look_at(HitVolumes.chest(foe))
	gunplay.pull(true)
	await t.frames(3)
	gunplay.pull(false)
	t.check(foe.health < 100.0, "and can hit (%.0f left)" % foe.health)
	t.check(main.systems["skills"].share(&"shooting") > 0.0 and player.spread < 1.0, "and learn from it (shots go %.1f %% less wide)" % (100.0 - player.spread * 100.0))
	gunplay.hold_aim(false)
	await t.frames(40)
	t.check(player._model.low and not HitVolumes.clear(main, eyes, HitVolumes.chest(player)), "let go, and you are down again")
	t.check(player.crouching and not player.busy, "down there you are as low, and as hard to notice, as anyone crouched, with your hands free")
	var went := [INF]
	var count := func(by: Node3D, muzzle: Vector3, _hits: Array[Dictionary]) -> void:
		if by == player:
			went[0] = muzzle.y - player.global_position.y if HitVolumes.clear(main, muzzle, muzzle + Vector3(0, 0, -6)) else -1.0
	shots.fired.connect(count)
	await t.frames(20)
	gunplay.pull(true)
	await t.frames(4)
	gunplay.pull(false)
	shots.fired.disconnect(count)
	t.check(went[0] > 1.0 and went[0] < 1.5 and player._model.low, "fired without aiming, only the weapon comes up over it (%.2f m)" % went[0])
	Input.action_press("move_back")
	await t.frames(30)
	Input.action_release("move_back")
	t.check(not cover.covered() and not player._model.low, "walk away from it and you are out of it")
	# Over it and on.
	await _afresh()
	_wall(HERE + Vector3(0, 0.45, -1.5), Vector3(4, 1.1, 0.4))
	await t.frames(3)
	took = cover.take()
	await t.frames(40)
	Input.action_press("move_forward")
	Input.action_press("jump")
	await t.frames(3)
	Input.action_release("jump")
	await t.frames(50)
	Input.action_release("move_forward")
	t.check(took and not cover.covered() and player.global_position.z < HERE.z - 1.9 and not player.crouching, "a jump from behind it takes you over it (%.1f m on)" % (HERE.z - player.global_position.z))
	# Behind the end of a wall you cannot see over.
	await _afresh()
	_wall(HERE + Vector3(-1.6, 1.5, -1.2), Vector3(4, 3, 0.4))
	await t.frames(3)
	took = cover.take()
	await t.frames(40)
	var foe_too := _someone(HERE + Vector3(1.0, 0, -12))
	await t.frames(3)
	eyes = foe_too.global_position + Vector3.UP * 1.6
	var hidden := not HitVolumes.clear(main, eyes, HitVolumes.chest(player))
	gunplay.take("base.pistol")
	gunplay.draw(0)
	gunplay.hold_aim(true)
	await t.frames(40)
	var peeks := HitVolumes.clear(main, eyes, HitVolumes.chest(player))
	gunplay.hold_aim(false)
	await t.frames(40)
	t.check(took and hidden and peeks and not HitVolumes.clear(main, eyes, HitVolumes.chest(player)), "at the end of a high wall you step out to aim, and back (%s, %s)" % [hidden, peeks])
	cover.leave()


# --- Them --------------------------------------------------------------------------------

func _human_error() -> void:
	var base := Gunman.aim_error(0.5, 15.0, 0.0, 1.0, 1.0)
	var worse := [Gunman.aim_error(0.5, 40.0, 0.0, 1.0, 1.0), Gunman.aim_error(0.5, 15.0, 8.0, 1.0, 1.0), Gunman.aim_error(0.5, 15.0, 0.0, 0.2, 1.0), Gunman.aim_error(0.5, 15.0, 0.0, 1.0, 0.0), Gunman.aim_error(0.1, 15.0, 0.0, 1.0, 1.0)]
	t.check(worse.all(func(angle: float) -> bool: return angle > base * 1.15) and Gunman.aim_error(1.0, 15.0, 0.0, 1.0, 1.0) < base, "their aim is off, and more so far away, at someone running, hurt, surprised or new to it (%.1f degrees, then %s)" % [rad_to_deg(base), worse.map(func(angle: float) -> String: return "%.1f" % rad_to_deg(angle))])


## Someone armed at `at`, after you, stepped here and not by themselves.
func _armed(at: Vector3, id := "base.pistol") -> RefCounted:
	var one := _someone(at)
	var gun := Gunman.new(one, id, 0.6)
	gun.dice.seed = 5
	gun.foe = player
	return gun


func _takes_cover() -> void:
	await _afresh()
	var gun := _armed(HERE + Vector3(0, 0, -16))
	var where: Vector3 = gun.who.global_position
	_wall(where + Vector3(1.6, 0.55, 1.2), Vector3(2.0, 1.1, 0.4))
	await t.frames(3)
	gun.runs = false
	gun.felt(10.0)
	var there := INF
	var through := false
	for i in 60 * 6:
		gun.fight(1.0 / 60.0)
		var at: Vector3 = gun.who.global_position
		through = through or (absf(at.x - where.x - 1.6) < 1.0 and absf(at.z - where.z - 1.2) < 0.2)
		if gun.doing == &"cover" and gun.who._body.low:
			there = i / 60.0
			break
		await t.get_tree().physics_frame
	var eyes := player.global_position + Vector3.UP * 1.6
	t.check(there < 4.0 and gun.who._body.low, "shot at, they get down behind what there is (after %.1f s)" % there)
	t.check(not HitVolumes.clear(main, eyes, gun.who.global_position + Vector3.UP * 0.65) and not through, "and it is between you and them, and they went round it")
	t.check(gun._up_against(gun.who.global_position + Vector3(0, 0, -6), eyes) == Vector3.INF, "what stands metres away from them is not what they are behind")
	var fired := [0]
	var count := func(by: Node3D, _muzzle: Vector3, _hits: Array[Dictionary]) -> void:
		if by == gun.who:
			fired[0] += 1
	shots.fired.connect(count)
	var low := 0
	var up := 0
	for i in 60 * 12:
		GameState.health = 100.0
		gun.fight(1.0 / 60.0)
		if gun.who._body.low:
			low += 1
		else:
			up += 1
		await t.get_tree().physics_frame
	shots.fired.disconnect(count)
	t.check(fired[0] >= 3 and low > 60 and up > 60, "they come up to fire and go down again (%d shots, %.0f s down, %.0f s up)" % [fired[0], low / 60.0, up / 60.0])


## Whoever has just found you, with whatever, from however far: the first shot never hits,
## and it goes by close.
func _first_past_you() -> void:
	var tried := 0
	var hit: Array[String] = []
	var later := 0
	t.quickly()
	for id: String in ["base.pistol", "base.smg", "base.shotgun", "base.rifle", "base.revolver"]:
		for metres: float in [3.0, 9.0, 20.0]:
			await _afresh()
			var gun := _armed(HERE + Vector3(0, 0, -metres), id)
			gun.runs = false
			gun.dice.seed = 40 + tried
			var touched: Array[bool] = []
			var count := func(by: Node3D, _muzzle: Vector3, hits: Array[Dictionary]) -> void:
				if by == gun.who:
					touched.append(hits.any(func(one: Dictionary) -> bool: return one["who"] == player))
			shots.fired.connect(count)
			for i in 60 * 5:
				GameState.health = 100.0
				gun.fight(1.0 / 60.0)
				await t.get_tree().physics_frame
			shots.fired.disconnect(count)
			tried += 1
			if touched.is_empty() or touched[0]:
				hit.append("%s from %.0f m" % [id, metres])
			later += touched.count(true)
	t.quickly(false)
	t.check(tried == 15 and hit.is_empty() and later >= 15, "whoever has just found you puts the first shot past you, with any weapon from any distance (%d tried, not %s), and hits with some of the others (%d)" % [tried, hit, later])
	var near: Array = [2.0, 10.0, 40.0].map(func(metres: float) -> float:
		var to := Vector3(0, 1.3, -metres)
		var way := Gunman.over_head(Vector3(0, 1.4, 0), to, deg_to_rad(1.0))
		var from := Vector3(0, 1.4, 0)
		return (from + way * (to - from).dot(way)).distance_to(to))
	t.check(near.all(func(off: float) -> bool: return off > 0.7 and off < 1.6), "near enough to hear (%s m from the middle of you)" % [near])
	var weapon := Weapon.new("base.revolver")
	weapon.fire()
	t.check(weapon.spread_of_theirs(1.0) > weapon.spread(1.0), "a shot of theirs goes as wide as its own kick, yours only as wide as those before it")


func _gunman_in_the_open() -> void:
	await _afresh()
	var gun := _armed(HERE + Vector3(0, 0, -10), "base.smg")
	gun.who.health = 1000.0
	gun._start_health = 1000.0
	var least := 100.0
	var first := INF
	for i in 60 * 8:
		gun.fight(1.0 / 60.0)
		if gun.weapon.loaded < gun.weapon.magazine() and first == INF:
			first = i / 60.0
		least = minf(least, GameState.health)
		await t.get_tree().physics_frame
		if GameState.health < 40.0:
			break
	t.check(first > 0.3 and first < 2.5 and least < 100.0, "in the open they take a moment, fire, and it hurts (first shot after %.1f s, %.0f health left)" % [first, least])
	GameState.health = 100.0
	gun.who.global_position = HERE + Vector3(0, 0, -10)
	gun._drop_plan()
	_wall(HERE + Vector3(0, 1.5, -4), Vector3(9, 3, 0.2))
	await t.frames(2)
	for i in 40:
		gun.fight(1.0 / 60.0)
		await t.get_tree().physics_frame
	t.check(not gun._sees and gun.last_seen.distance_to(player.global_position) < 0.5 and GameState.health == 100.0, "they do not see or shoot through a wall, and remember where you were (%s, %.0f health)" % [gun.last_seen - player.global_position, GameState.health])
	var fled: Node3D = gun.who
	gun.who.health = 100.0
	var on: bool = gun.fight(1.0 / 60.0)
	t.check(gun.foe == null and (fled.state == "flee" and not on or fled.job.get("gave_up", false)), "badly hurt they have had enough (%s)" % fled.state)
	gun.drop()
	await t.frames(2)
	var lies := t.get_tree().get_nodes_in_group("interactable").filter(func(node: Node) -> bool: return node.get("id") == "base.smg" and node.has_method("interact"))
	t.check(lies.size() == 1, "what they drop lies there")
	if lies.size() == 1:
		lies[0].interact(player)
		t.check(gunplay.has("base.smg"), "for you to pick up")


## Printed, not checked: how long depends on the machine.
func _what_it_takes() -> void:
	await _afresh()
	var guns: Array[RefCounted] = []
	for i in 8:
		guns.append(_armed(HERE + Vector3(-3.0 + (i % 4) * 1.4, 0, -14 - 3 * (i / 4))))
	await t.frames(2)
	var from := HERE + Vector3(0, 1.4, 0)
	var began := Time.get_ticks_usec()
	for i in 400:
		HitVolumes.ray(main, from, from + Vector3(sin(i * 0.01) * 0.3, -0.02, -1.0) * 100.0, [player])
	var ray := (Time.get_ticks_usec() - began) / 400.0
	var spent := 0
	var worst := 0
	for i in 240:
		GameState.health = 100.0
		began = Time.get_ticks_usec()
		for gun in guns:
			gun.fight(1.0 / 60.0)
		var took := Time.get_ticks_usec() - began
		spent += took
		worst = maxi(worst, took)
		await t.get_tree().physics_frame
	print("TAKES a shot's line past 8 people %.0f us; 8 people fighting %.2f ms a frame, %.2f ms at worst" % [ray, spent / 240.0 / 1000.0, worst / 1000.0])


# --- Buying and keeping ------------------------------------------------------------------

func _the_store() -> void:
	await _afresh()
	main.day_night.set_time(12.0)
	main.update_shops()
	await t.frames(3)
	t.check(store.open() and store.goods.size() == Content.weapons.size() + 6, "there is a gun store, open at noon, with every weapon, five weights of armour and a parachute (%d)" % store.goods.size())
	player.global_position = store.shop["way"][3] + Vector3.UP * 0.1
	await t.frames(20)
	player.update_focus()
	t.check(player.focus == store.counter, "its counter is what is in reach there")
	GameState.money = 100
	store.at = store.goods.find("base.rifle")
	store.buy()
	var poor: bool = gunplay.has("base.rifle")
	GameState.money = 20000
	var cost: int = store.price("base.rifle")
	store.buy()
	t.check(not poor and gunplay.has("base.rifle") and GameState.money == 20000 - cost, "a rifle costs what it costs ($%d)" % cost)
	var rounds: int = gunplay.rounds.get("rifle", 0)
	store.buy()
	t.check(gunplay.rounds["rifle"] == rounds + 60 and gunplay.carried.size() == 1, "and once you have it, the same place sells rounds for it (%d)" % gunplay.rounds["rifle"])
	for id: String in ["base.shotgun", "base.sniper"]:
		store.at = store.goods.find(id)
		store.buy()
	t.check(gunplay.has("base.shotgun") and not gunplay.has("base.sniper") and rack.locker.contents.any(func(one: Array) -> bool: return one[0] == "base.sniper"), "what you have no room for waits in the locker at home")
	var worth: Array = []
	for tier in range(1, 6):
		store.at = store.goods.find("armour:%d" % tier)
		store.buy()
		worth.append(GameState.armour)
	store.at = store.goods.find("armour:2")
	t.check(worth == [20.0, 40.0, 60.0, 80.0, 100.0] and not store.buy(), "five weights of armour, and no sale of a lighter one than you wear (%s)" % [worth])


func _the_trunk() -> void:
	await _afresh()
	var car: Node3D = t._first_vehicle("base.hatchback")
	car.global_transform = car.home
	car.security._locks = false
	car.security.set_window(false)
	var end: float = HitVolumes.shape_of(car.def)["box"].end.z
	player.global_position = car.global_transform * Vector3(0, 0.1, end + 0.6)
	gunplay.take("base.shotgun", 3)
	await t.frames(20)
	var empty_handed: bool = rack.trunk.visible
	gunplay.draw(0)
	await t.frames(20)
	t.check(not empty_handed and rack.trunk.visible and rack.trunk.car == car and rack.trunk.can_interact(player), "behind an open car with a weapon in your hand there is its trunk")
	rack.trunk.interact(player)
	t.check(gunplay.carried.is_empty() and car.get_meta("trunk") == [["base.shotgun", 3]], "you put it in")
	player.global_position = HERE
	await t.frames(20)
	t.check(not rack.trunk.visible, "away from the car it is shut")
	player.global_position = car.global_transform * Vector3(0, 0.1, end + 0.6)
	await t.frames(20)
	rack.trunk.interact(player)
	t.check(gunplay.has("base.shotgun") and gunplay.carried[0].loaded == 3 and rack.trunk.contents.is_empty(), "and take it out as it was")


func _kept() -> void:
	await _afresh()
	gunplay.take("base.pistol", 7)
	gunplay.take("base.grenade", 3)
	gunplay.add_rounds("light", 31)
	gunplay.draw(0)
	GameState.armour = 55.0
	rack.locker.contents = [["base.sniper", 4]]
	var car: Node3D = t._first_vehicle("base.hatchback")
	car.global_transform = car.home
	car.set_meta("trunk", [["base.bat", 0]])
	await t.frames(2)
	var kept: Dictionary = JSON.parse_string(JSON.stringify(main.build_save_data()))
	var data: Dictionary = kept["systems"]
	gunplay.strip()
	rack.locker.contents = []
	car.set_meta("trunk", [])
	gunplay.restore(data["gunplay"])
	rack.restore(data["weapon_rack"])
	t.check(gunplay.carried.size() == 2 and gunplay.weapon().id == "base.pistol" and gunplay.weapon().loaded == 7 and gunplay.rounds == {"light": 31, "base.grenade": 3} and GameState.armour == 55.0, "a save keeps what you carry, down to the rounds, and your armour (%s)" % [gunplay.rounds])
	t.check(rack.locker.contents == [["base.sniper", 4]] and car.get_meta("trunk") == [["base.bat", 0]], "and what is in the locker and in a car's trunk")
	gunplay.restore({})
	rack.restore({})
	t.check(gunplay.carried.is_empty() and GameState.armour == 0.0 and gunplay.save().is_empty() and rack.save().is_empty(), "and one from before there were weapons has you with none")
