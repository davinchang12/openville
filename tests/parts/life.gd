extends RefCounted
## People go about as people do: round whoever lies in their way and round a parked car, off the
## line of a car that comes up a ramp (tests/parts/pastimes.gd), dressed for what they are at;
## and what they do about trouble is held against whoever made it.

const Strangers := preload("res://core/strangers.gd")
const CastMember := preload("res://core/cast_member.gd")
const Humanoid := preload("res://core/humanoid.gd")
const WeaponPickup := preload("res://core/weapon_pickup.gd")

## A bit of pavement by a road none of the region's own cars stand in; it goes on up and down (Z).
const PAVEMENT := Vector3(59.65, 0.15, 26.0)
const LIES := 0.8  # from the middle of somebody lying to their head or feet (m)

var _t: Node
var _main: Node
var _player: Node3D
var _rng := RandomNumberGenerator.new()


func run(t: Node) -> void:
	_t = t
	_rng.seed = 7
	_clothes()
	await _world()
	await _round_the_fallen()
	await _round_a_car()
	await _covers_you_past_a_car()
	await _covers_you_round_a_post()
	await _towel()
	await _who_phones()
	await _dropped_pistol()
	await _blown_up()


## A clear noon with nobody and nothing in the streets but what a check puts there.
func _world() -> void:
	_main = await _t.world()
	_player = _main.player
	_main.day_night.set_time(12.0)
	_main.day_night.paused = true
	_main.weather.forced = "clear"
	_main.wanted._backup_check = INF
	for car in _main.traffic.cars():
		_main.traffic.retire(car)
	_main.traffic._respawn_timer = INF
	await _nobody()


func _nobody() -> void:
	for one in _main.npc_root.get_children():
		one.queue_free()
	await _t.frames(3)


func _someone(at: Vector3, role := &"pedestrian") -> Node3D:
	return Strangers.make(_main, _main.npc_root, _rng, at, role)


func _stand(at: Vector3) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(at.x, 0.2, at.z)
	_main.camera_rig.snap_to_target()


func _until(seconds: float, what: Callable) -> bool:
	for k in int(seconds * 60.0):
		if what.call():
			return true
		await _t.frames(1)
	return what.call()


# --- Going round ----------------------------------------------------------------------------

## How far somebody walking is from a body on the ground (m).
func _gap(walker: Node3D, lying: Node3D) -> float:
	var along := lying.global_basis.z * LIES
	var middle := lying.global_position
	var near := Geometry3D.get_closest_point_to_segment(walker.global_position, middle - along, middle + along)
	return Vector2(near.x - walker.global_position.x, near.z - walker.global_position.z).length()


func _round_the_fallen() -> void:
	_stand(PAVEMENT + Vector3(-4.0, 0, 0))
	var over: Array[String] = []
	var late: Array[String] = []
	var nearest := INF
	for k in 8:
		var lying := _someone(PAVEMENT + Vector3(0.1 * (k % 3 - 1), 0, 0))
		lying.take_hit(500.0, null)
		lying._state_time = 600.0
		lying.rotation.y = k * PI / 4.0
		var walker := _someone(PAVEMENT + Vector3(0, 0, 5.0 if k % 2 == 0 else -5.0))
		var to := PAVEMENT + Vector3(0, 0, -5.0 if k % 2 == 0 else 5.0)
		walker.needed = true  # (just going there, whatever they see)
		walker.do({"way": [to], "pace": 1.4 if k < 6 else 3.1, "seconds": 60.0})
		await _t.frames(1)
		var least := [INF]
		var there := await _until(14.0, func() -> bool:
			least[0] = minf(least[0], _gap(walker, lying))
			return walker.global_position.distance_to(to) < 0.4)
		nearest = minf(nearest, least[0])
		if least[0] < 0.45:
			over.append("%d: %.2f m" % [k, least[0]])
		if not there:
			late.append("%d at %s" % [k, walker.global_position])
		walker.free()
		lying.free()
		await _t.frames(1)
	_t.check(over.is_empty(), "nobody steps over somebody who lies in their way (%.2f m from them at the nearest; %s)" % [nearest, over])
	_t.check(late.is_empty(), "and they get where they were going (%s)" % [late])
	# The same on somebody's round of their block, where nothing sends them.
	var walks := _someone(PAVEMENT)
	var from: Vector3 = walks._ring[0]
	var on: Vector3 = walks._ring[1]
	var way := (on - from).normalized()
	walks.direction = 1
	walks._index = 1
	walks.position = from + way * 4.0
	walks.cross_chance = 0.0
	_stand(from + way * 12.0 + Vector3(way.z, 0, -way.x) * 5.0)
	var fell := _someone(from + way * 10.0)
	fell.position = from + way * 10.0
	fell.rotation.y = atan2(way.x, way.z) + 1.1
	fell.take_hit(500.0, null)
	fell._state_time = 600.0
	walks.needed = true
	var near := [INF]
	var passed := await _until(16.0, func() -> bool:
		near[0] = minf(near[0], _gap(walks, fell))
		return (walks.position - from).dot(way) > 14.0)
	_t.check(passed and near[0] > 0.45, "nor on their round of the block (%.2f m from them, %.1f m on)" % [near[0], (walks.position - from).dot(way)])
	walks.free()
	fell.free()


func _in_a_car(at: Vector3) -> bool:
	var ask := PhysicsPointQueryParameters3D.new()
	ask.position = at + Vector3.UP * 0.6
	ask.collision_mask = 4
	return not _main.get_world_3d().direct_space_state.intersect_point(ask).is_empty()


func _round_a_car() -> void:
	var van: Node3D = _main.spawn_vehicle("base.van", PAVEMENT + Vector3(0, 0.1, 0), PI * 0.5, "test:across")
	await _t.frames(30)
	var one: Node3D = CastMember.new()
	one.cast_as("bayport.guard", Content.people["bayport.guard"])
	_main.npc_root.add_child(one)
	_stand(PAVEMENT + Vector3(0, 0, -7.0))
	one.place(Transform3D(Basis.IDENTITY, PAVEMENT + Vector3(0, 0, 7.0)))
	var seen := PhysicsRayQueryParameters3D.create(one.global_position + Vector3.UP * 0.6, _player.global_position + Vector3.UP * 0.6, 4)
	var between: bool = not _main.get_world_3d().direct_space_state.intersect_ray(seen).is_empty()
	one.follow(_player)
	var through := [0]
	var there := await _until(25.0, func() -> bool:
		through[0] += int(_in_a_car(one.global_position))
		return one.global_position.distance_to(_player.global_position) < 4.5)
	_t.check(between and through[0] == 0, "whoever goes with you goes through no parked van (%d steps inside it)" % through[0])
	_t.check(there, "but round it, and is with you again (%s, you at %s)" % [one.global_position, _player.global_position])
	one.free()
	van.queue_free()
	await _t.frames(2)


## Close behind a thin post, in one line with it and whoever comes for him, he is not lost: they
## look round it. (They came to within a step of him and stood there, with him in full view of
## everybody else.)
func _covers_you_round_a_post() -> void:
	var post := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 3.0, 0.2)
	shape.shape = box
	post.add_child(shape)
	_main.add_child(post)
	post.global_position = PAVEMENT + Vector3(0, 1.5, 0)
	_stand(PAVEMENT + Vector3(-1.5, 0, 7.0))
	var foe: Node3D = CastMember.new()
	foe.cast_as("bayport.guard", Content.people["bayport.guard"])
	foe.foe = true
	foe.add_to_group("fair_game")
	_main.npc_root.add_child(foe)
	foe.place(Transform3D(Basis.IDENTITY, PAVEMENT + Vector3(0, 0, -0.2)))
	foe.fight(_player)
	foe.set_process(false)
	var one: Node3D = CastMember.new()
	one.cast_as("bayport.guard", Content.people["bayport.guard"])
	one.weapon = "base.revolver"
	_main.npc_root.add_child(one)
	one.place(Transform3D(Basis.IDENTITY, PAVEMENT + Vector3(0, 0, 7.0)))
	one.follow(_player)
	await _t.frames(3)
	var hidden: bool = not preload("res://core/hit_volumes.gd").clear(_main, one.global_position + Vector3.UP * 1.6, foe.global_position + Vector3.UP * 1.2)
	var done := await _until(40.0, func() -> bool: return foe.down())
	_t.check(hidden and done, "nor does a post they would have to look round save him (hidden %s, he has %.0f left, they are at %s, he at %s)" % [hidden, foe.health, one.global_position, foe.global_position])
	one.free()
	foe.free()
	post.queue_free()
	await _t.frames(2)


## A foe on the far side of a van slips off behind the next one: where they thought him, he is
## not, and they go on to where they do see him.
func _covers_you_past_a_car() -> void:
	var van: Node3D = _main.spawn_vehicle("base.van", PAVEMENT + Vector3(0, 0.1, 0), PI * 0.5, "test:hides")
	var next: Node3D = _main.spawn_vehicle("base.van", PAVEMENT + Vector3(0, 0.1, -7.5), PI * 0.5, "test:hides_too")
	await _t.frames(30)
	_stand(PAVEMENT + Vector3(-1.0, 0, 3.2))
	var foe: Node3D = CastMember.new()
	foe.cast_as("bayport.guard", Content.people["bayport.guard"])
	foe.foe = true
	foe.add_to_group("fair_game")
	_main.npc_root.add_child(foe)
	foe.place(Transform3D(Basis.IDENTITY, PAVEMENT + Vector3(0, 0, -4.0)))
	foe.fight(_player)
	foe.set_process(false)
	var one: Node3D = CastMember.new()
	one.cast_as("bayport.guard", Content.people["bayport.guard"])
	one.weapon = "base.revolver"
	_main.npc_root.add_child(one)
	one.place(Transform3D(Basis.IDENTITY, PAVEMENT + Vector3(0, 0, 4.2)))
	one.follow(_player)
	var hidden: bool = not preload("res://core/hit_volumes.gd").clear(_main, one.global_position + Vector3.UP * 1.5, foe.global_position + Vector3.UP * 1.2)
	await _t.frames(40)
	foe.place(Transform3D(Basis.IDENTITY, PAVEMENT + Vector3(0, 0, -10.5)))
	var most := [0.0]
	var done := await _until(40.0, func() -> bool:
		most[0] = maxf(most[0], Vector2(one.global_position.x - _player.global_position.x, one.global_position.z - _player.global_position.z).length())
		return foe.down())
	_t.check(hidden and done, "whoever covers you goes on after a foe who slipped away behind a van (hidden %s, he has %.0f left, they are at %s)" % [hidden, foe.health, one.global_position])
	_t.check(most[0] < 20.0, "and stays with you for it (%.0f m off at the most)" % most[0])
	one.free()
	foe.free()
	van.queue_free()
	next.queue_free()
	await _t.frames(2)


# --- What they have on and about them --------------------------------------------------------

func _clothes() -> void:
	var wrong := {}
	var runs := 0
	for who in 240:
		var body: Node3D = Humanoid.new()
		body.configure(["red", "blue", "white", "green"][who % 4], "denim", ["skin_light", "skin_tan", "skin_dark"][who % 3], who % 10 == 0)
		body.take_look({"who": who + 1, "wardrobe": "gym", "warmly": who % 5 == 0})
		_t.add_child(body)
		if body._by_nature["top"] in ["dress", "sun_dress", "blazer", "smart"] or body._by_nature["legs"] in ["skirt", "long_skirt"]:
			wrong[body._by_nature["top"] + ", " + body._by_nature["legs"]] = true
		body.free()
		body = Humanoid.new()
		body.configure(["red", "blue", "white", "green"][who % 4], "denim", ["skin_light", "skin_tan", "skin_dark"][who % 3], who % 10 == 0)
		body.take_look({"who": who + 1})
		_t.add_child(body)
		if body.can_run_in_that():
			runs += 1
			if body._by_nature["legs"] in ["skirt", "long_skirt", "wide"] or body._by_nature["top"] in ["dress", "sun_dress", "blazer"]:
				wrong["a jogger in " + body._by_nature["legs"]] = true
		body.free()
	_t.check(wrong.is_empty() and runs > 40, "at the gym and out running nobody has a dress or a suit on (%s; %d of 240 are dressed for a run)" % [wrong.keys(), runs])


func _towel() -> void:
	_stand(PAVEMENT + Vector3(-3.0, 0, 0))
	var one := _someone(PAVEMENT)
	one.do({"way": [PAVEMENT + Vector3(0, 0, -0.5)], "pose": "sunbathe", "prop": "towel", "face": 0.7, "seconds": 2.0})
	await _until(4.0, func() -> bool: return one._body.pose == "sunbathe")
	await _t.frames(40)
	var laid: Node3D = one._body.get_node_or_null(^"Laid")
	var flat: bool = laid != null and laid.visible and absf(laid.global_basis.z.normalized().y) > 0.9
	var lay := laid.global_transform if laid else Transform3D.IDENTITY
	var moved := 0.0
	await _until(4.0, func() -> bool: return one._body.pose != "sunbathe")
	for k in 90:
		if laid and laid.visible:
			moved = maxf(moved, laid.global_position.distance_to(lay.origin) + (laid.global_basis.z - lay.basis.z).length())
		await _t.frames(1)
	_t.check(flat and moved < 0.01, "a towel lies on the sand, and stays there as they get up from it (moved %.2f m)" % moved)
	_t.check(laid != null and not laid.visible and one.position.distance_to(lay.origin) > 0.3, "and they walk off without it on their back")
	one.free()


# --- Trouble --------------------------------------------------------------------------------

func _who_phones() -> void:
	_stand(PAVEMENT)
	var crew: Array[Node3D] = [_someone(PAVEMENT + Vector3(0, 0, 2.0), &"crew"), _someone(PAVEMENT + Vector3(0, 0, -2.0), &"crew")]
	for one in crew:
		one.do({"seconds": 600.0})
	var others: Array[Node3D] = [_someone(PAVEMENT + Vector3(0, 0, 6.0)), _someone(PAVEMENT + Vector3(0, 0, -6.0))]
	await _t.frames(3)
	GameState.report_crime("killing", PAVEMENT, _player)
	var told := others.filter(func(one: Node3D) -> bool: return not one.reports.is_empty()).size()
	var theirs := crew.filter(func(one: Node3D) -> bool: return not one.reports.is_empty()).size()
	_t.check(told == 2 and theirs == 0, "with an ambulance's crew nearer, it is still the passers-by who phone the police (%d of 2, and %d of the crew)" % [told, theirs])
	await _nobody()
	_main.wanted.clear()


func _dropped_pistol() -> void:
	_stand(PAVEMENT)
	var robber := _someone(PAVEMENT + Vector3(0, 0, 3.0))
	robber.fighter = true
	robber.arm("base.pistol")
	robber.take_hit(500.0, null)
	await _t.frames(3)
	var lying := _main.find_children("*", "Node3D", true, false).filter(func(one: Node) -> bool: return one.get_script() == WeaponPickup)
	var fell := lying.size() == 1
	var gone := false
	if fell:
		var pistol: Variant = lying[0]
		var left: float = pistol._left
		await _t.frames(130)
		var counts: bool = pistol._left < left - 1.5
		for k in int(WeaponPickup.LIES_FOR) - 4:
			pistol._tick()
		var still: bool = not pistol.is_queued_for_deletion()
		await _t.frames(200)
		gone = counts and still and not is_instance_valid(pistol)
	_t.check(fell and gone, "a pistol a robber drops lies there for three minutes, and is gone")
	await _nobody()


func _blown_up() -> void:
	var kinds: Array[String] = []
	var note := func(kind: String, _where: Vector3, by: Node) -> void:
		if by == _player and kind in ["explosion", "killing"]:
			kinds.append(kind)
	GameState.crime.connect(note)
	var at := PAVEMENT + Vector3(-4.0, 0, 0)
	for yours: bool in [true, false]:
		_stand(at + Vector3(0, 0, 16.0))
		var car: Node3D = _main.spawn_vehicle("base.hatchback", at, 0.0, "test:burns")
		await _t.frames(20)
		var shots: Node3D = _main.systems["shots"]
		var fired := 0
		if yours:
			while car.health >= car.damage.FIRE_BELOW and fired < 150:
				var from := _player.global_position + Vector3.UP * 1.4
				shots.fire(_player, Content.weapons["base.pistol"], from, (car.global_position + Vector3.UP * 0.6 - from).normalized(), 0.0, _rng)
				fired += 1
				await _t.frames(2)
		else:
			car.take_damage(car.health * car.fittings.armour - 8.0 * car.fittings.armour)
		var near := _someone(at + Vector3(2.6, 0, 0))
		near.needed = true
		near.do({"seconds": 600.0})
		kinds.clear()
		var blew := await _until(30.0, func() -> bool: return car.wrecked)
		await _t.frames(5)
		if yours:
			_t.check(blew and not kinds.is_empty(), "a car you shoot at until it blows up, with somebody beside it: that was you (%s, %d shots, %s)" % [kinds, fired, near.state])
		else:
			_t.check(blew and near.state in ["thrown", "down"] and kinds.is_empty(), "and one that burns by itself is nobody's doing (%s)" % [kinds])
		near.queue_free()
		car.queue_free()
		_main.wanted.clear()
		GameState.heal(100.0)
		await _t.frames(3)
	GameState.crime.disconnect(note)
