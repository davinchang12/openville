extends RefCounted
## Planes, the airfield, falling and the parachute, and the flying school: as whoever holds
## the stick has them, by the same actions a keyboard, a pad and a touch screen send.

## A flare from a few metres up carries a plane on for about this far (m).
const FLOATS := 185.0
const Airfield := preload("res://core/airfield.gd")
const School := preload("res://core/flight_school.gd")

var t: Node
var main: Node
var player: CharacterBody3D
var field: Airfield
var chute: Node
var school: School
var missions: Node


func run(p_t: Node) -> void:
	t = p_t
	main = await t.world()
	player = main.player
	main.wanted._backup_check = INF
	main.weather.forced = "clear"
	field = main.systems["airfield"]
	chute = main.systems["parachute"]
	school = main.systems["flight_school"]
	missions = main.systems["missions"]
	await _the_field()
	t.quickly()
	await _takes_off()
	await _flies()
	await _stalls()
	await _glides()
	await _rough_air()
	await _lands_hard()
	await _engine_shot()
	await _on_the_water()
	await _falls()
	await _under_the_canopy()
	await _comes_down()
	await _where_from()
	await _all_in_one()
	await _lessons()
	await _saved()
	await _apron()
	await _one_goes_over()
	_let_go()


# --- Hands --------------------------------------------------------------------------------

func _let_go() -> void:
	for action: String in ["rise", "sink", "move_forward", "move_back", "move_left", "move_right", "interact", "jump"]:
		Input.action_release(action)


## The stick: aside (+ right) and back (+ nose up); the lever.
func _stick(aside: float, back: float, lever := 0.0) -> void:
	_let_go()
	for one: Array in [["move_right", "move_left", aside], ["move_back", "move_forward", back], ["rise", "sink", lever]]:
		if absf(one[2]) > 0.02:
			Input.action_press(one[0] if one[2] > 0.0 else one[1], minf(absf(one[2]), 1.0))


## How far back the stick is to bring a plane down softly from so many metres.
func _flare(craft: Node3D, high: float) -> float:
	return clampf((-0.7 - high * 0.55 - craft.velocity.y) * 0.25, -0.3, 0.8)


## A hand that flies a plane towards a place, and with the lever towards a speed.
func _towards(craft: Node3D, at: Vector3, pace: float) -> void:
	var to := at - craft.global_position
	var way := Vector2(craft.velocity.x, craft.velocity.z)
	var turn := way.angle_to(Vector2(to.x, to.z))
	var path := atan2(craft.velocity.y, way.length())
	var want := clampf(atan2(to.y, maxf(Vector2(to.x, to.z).length(), 20.0)), -0.35, 0.3)
	_stick(clampf(turn * 2.2, -1.0, 1.0), clampf((want - path) * 3.0, -0.8, 0.8), clampf((pace - craft.speed) * 0.3, -1.0, 1.0))


func _craft(id: String, at: Vector3, yaw: float) -> Node3D:
	if player.vehicle:
		player.exit_vehicle()
	player.get_up()
	main.terrain.build_near_now(at)
	var craft: Node3D = main.spawn_vehicle(id, at, yaw, "taken:air%d" % Time.get_ticks_usec())
	player.enter_vehicle(craft)
	main.camera_rig.snap_to_target()
	return craft


func _gone(craft: Node3D) -> void:
	_let_go()
	if player.vehicle:
		player.exit_vehicle()
	player.get_up()
	player.velocity = Vector3.ZERO
	GameState.health = GameState.MAX_HEALTH
	if is_instance_valid(craft):
		craft.queue_free()
	await t.frames(2)


func _up(x: float, y: float, z: float) -> Vector3:
	return field.yard.to_global(Vector3(x, y, z))


# --- The field ----------------------------------------------------------------------------

func _the_field() -> void:
	t.check(field.yard != null and not main.landmark("airfield").is_empty(), "there is an airfield, and the maps show where")
	var gen: RefCounted = main.world_gen
	var worst := 0.0
	var lowest := INF
	for k in 39:
		for side: float in [-9.0, 0.0, 9.0]:
			var at := _up(-228.0 + k * 12.0, 0.0, Airfield.RUNWAY_Z + side)
			worst = maxf(worst, absf(gen.height(at.x, at.z) - field.yard.global_position.y))
			lowest = minf(lowest, gen.height(at.x, at.z) - gen.sea_level)
	t.check(worst < 0.05 and lowest > 2.0, "its runway is level (%.2f m) and dry (%.1f m over the sea)" % [worst, lowest])
	var near := INF
	for x: float in [-230.0, 0.0, 230.0]:
		var at := _up(x, 0.0, 60.0)
		near = minf(near, gen.roads.distance(at.x, at.z))
	t.check(near > gen.roads.HALF_WIDTH + 2.0 and gen.roads.settlement_at(Vector2(_up(0, 0, 0).x, _up(0, 0, 0).z)).is_empty(), "no road and no town is on it (%.0f m to the next road)" % near)
	var gate := _up(Airfield.GATE.x, 0.0, 64.0)
	var road := INF
	for k in 40:
		if gen.roads.road_height(gate.x + k, gate.z) != INF:
			road = minf(road, float(k))
	t.check(road < 32.0, "its gate is by the road (%.0f m)" % road)
	player.global_position = _up(-60, 0.3, 20)
	main.terrain.build_near_now(player.global_position)
	await t.frames(90)
	var standing := t.get_tree().get_nodes_in_group("vehicle").filter(func(one: Node3D) -> bool: return one.key.begins_with("airfield:"))
	var moved := 0.0
	for one: Node3D in standing:
		moved = maxf(moved, Vector2(one.global_position.x - one.home.origin.x, one.global_position.z - one.home.origin.z).length())
	t.check(standing.size() == 3 and moved < 0.1 and standing.all(func(one: Node3D) -> bool: return one.landed and one.health == 100.0), "planes stand there, whole and still (%d, %.2f m)" % [standing.size(), moved])
	t.check(standing.any(func(one: Node3D) -> bool: return one.afloat), "and one is moored on its floats")


# --- Flying -------------------------------------------------------------------------------

## The lever forward, and the stick back once it is fast enough: how far it runs.
func _take_off(craft: Node3D) -> float:
	var from := craft.global_position
	var used := INF
	for step in 60 * 25:
		var quick: bool = craft.speed > craft.stall * 1.06
		_stick(0.0, 0.7 if quick and craft.attitude.z.y > -0.2 else 0.0, 1.0)
		await t.frames(1)
		if used == INF and not craft.landed:
			used = Vector2(craft.global_position.x - from.x, craft.global_position.z - from.z).length()
		if craft.global_position.y > from.y + 15.0:
			break
	return used


func _takes_off() -> void:
	var lines := []
	var whole := true
	for id: String in ["base.wagtail", "base.dabchick", "base.nightjar"]:
		var start := field.on_the_runway(-215.0, 1.0)
		var craft := _craft(id, start.origin + Vector3.UP * 0.1, start.basis.get_euler().y)
		await t.frames(20)
		var still: float = craft.speed
		var used: float = await _take_off(craft)
		var up := craft.global_position.y - start.origin.y
		whole = whole and still < 0.2 and used < Airfield.RUNWAY.x * 0.6 and used > 25.0 and up > 14.0 and craft.health == 100.0
		lines.append("%s %.0f m, up %.0f at %.0f m/s, %.1f before, %.0f left" % [id.trim_prefix("base."), used, up, craft.speed, still, craft.health])
		await _gone(craft)
	t.check(whole, "each takes off well within the runway (%s)" % ", ".join(lines))
	# With the stick left alone it does not leave the ground at walking pace.
	var start := field.on_the_runway(-215.0, 1.0)
	var craft := _craft("base.wagtail", start.origin + Vector3.UP * 0.1, start.basis.get_euler().y)
	await t.frames(10)
	var slowest := INF
	var steered := craft.rotation.y
	for step in 60 * 20:
		_stick(0.0, 1.0, 1.0)
		await t.frames(1)
		if not craft.landed:
			slowest = craft.speed
			break
	t.check(slowest > craft.stall * 0.9 and slowest < craft.stall * 1.5, "held back all the way it still needs %.0f m/s to lift" % slowest)
	await _gone(craft)
	craft = _craft("base.wagtail", start.origin + Vector3.UP * 0.1, start.basis.get_euler().y)
	await t.frames(10)
	for step in 60 * 2:
		_stick(0.6, 0.0, 0.5)
		await t.frames(1)
	steered = wrapf(craft.rotation.y - start.basis.get_euler().y, -PI, PI)
	_stick(0.0, 0.0, -1.0)
	await t.frames(60 * 6)
	t.check(steered < -0.2 and craft.landed and craft.speed < 0.1, "on the ground it turns by its rudder (%.0f degrees) and its brakes stop it" % rad_to_deg(steered))
	await _gone(craft)


func _aloft(id: String, pace: float, high := 230.0) -> Node3D:
	var craft := _craft(id, _up(0, high, -220), field.yard.rotation.y - PI * 0.5)
	craft._launch(pace, 0.7)
	return craft


func _flies() -> void:
	var craft := _aloft("base.wagtail", 40.0)
	_stick(0, 0, 1.0)
	await t.frames(60 * 3)
	var high := craft.global_position.y
	var swing := 0.0
	for step in 60 * 12:
		await t.frames(1)
		swing = maxf(swing, absf(craft.global_position.y - high))
	var fast: float = craft.speed
	t.check(swing < 14.0 and fast > 52.0 and fast < 64.0 and craft.health == 100.0, "hands off the stick it flies on level (%.1f m up and down in 12 s), at %.0f m/s flat out" % [swing, fast])
	var yaw := craft.rotation.y
	_stick(1.0, 0.0)
	await t.frames(60 * 2)
	var bank: float = craft._bank
	var turned := wrapf(yaw - craft.rotation.y, -PI, PI)
	var slides: float = absf(craft.velocity.normalized().dot(craft.attitude.x))
	_stick(0.0, 0.0)
	await t.frames(60 * 2)
	t.check(bank > 0.6 and turned > 0.6 and slides < 0.15 and absf(craft._bank) < 0.1, "banked %.0f degrees it goes round (%.0f degrees in 2 s) without sliding, and rights itself" % [rad_to_deg(bank), rad_to_deg(turned)])
	await _gone(craft)


func _stalls() -> void:
	var craft := _aloft("base.wagtail", 34.0, 300.0)
	var fell_at := INF
	var level: float = craft.global_position.y
	for step in 60 * 40:  # (held level, slower and slower)
		_stick(0.0, clampf((level - craft.global_position.y) * 0.15 - craft.velocity.y * 0.4, 0.0, 1.0), -1.0)
		await t.frames(1)
		if craft.stalled():
			fell_at = craft.speed
			break
	_stick(0.0, 1.0)
	var from := craft.global_position.y
	await t.frames(60 * 2)
	var lost := from - craft.global_position.y
	_stick(0.0, 0.0, 1.0)
	await t.frames(60 * 5)
	var on := craft.global_position.y
	await t.frames(60 * 2)
	t.check(fell_at < craft.stall * 1.05 and fell_at > craft.stall * 0.6 and lost > 3.0, "held up with no throttle it stalls at %.0f m/s and drops (%.0f m in 2 s)" % [fell_at, lost])
	t.check(not craft.stalled() and craft.speed > craft.stall * 1.1 and absf(craft.global_position.y - on) < 8.0, "let go, it is flying again (%.0f m/s)" % craft.speed)
	await _gone(craft)


func _glides() -> void:
	var craft := _aloft("base.wagtail", 33.0, 330.0)
	for engine: Dictionary in craft.engines:
		craft.hurt_engine(engine, 100.0)
	_stick(0, 0)
	await t.frames(60 * 6)
	var from := craft.global_position
	await t.frames(60 * 14)
	var down := from.y - craft.global_position.y
	var on := Vector2(from.x - craft.global_position.x, from.z - craft.global_position.z).length()
	t.check(down > 10.0 and on / down > 6.0 and on / down < 11.0, "with its engine dead it glides %.1f m for each one down (at %.0f m/s)" % [on / down, craft.speed])
	await _gone(craft)


## How much a plane is thrown about in a weather, left alone for a while.
func _thrown_about(weather: String) -> float:
	main.weather.forced = weather
	await t.frames(5)
	var craft := _aloft("base.wagtail", 45.0)
	var most := 0.0
	for step in 60 * 8:
		await t.frames(1)
		most = maxf(most, absf(craft._bank))
	await _gone(craft)
	return most


func _rough_air() -> void:
	var calm: float = await _thrown_about("clear")
	var storm: float = await _thrown_about("storm")
	main.weather.forced = "clear"
	await t.frames(5)
	t.check(calm < 0.03 and storm > 0.06 and storm < 0.7, "a storm throws it about (%.0f degrees of bank, %.1f in clear air)" % [rad_to_deg(storm), rad_to_deg(calm)])


## Dropped onto the runway at a speed down, on its wheels.
func _drop(sink: float) -> Array:
	var start := field.on_the_runway(-150.0, 1.0)
	var craft := _craft("base.wagtail", start.origin + Vector3.UP * 0.6, start.basis.get_euler().y)
	craft._launch(30.0, 0.0)
	craft.velocity.y = -sink
	await t.frames(40)
	var out := [craft.health, craft.landed, GameState.health]
	await _gone(craft)
	return out


func _lands_hard() -> void:
	var soft: Array = await _drop(2.0)
	var hard: Array = await _drop(8.0)
	t.check(soft[0] == 100.0 and soft[1] and hard[0] < 85.0 and hard[0] > 0.0, "its wheels take a landing at 2 m/s, not one at 8 (%.0f and %.0f left)" % [soft[0], hard[0]])
	var craft := _craft("base.wagtail", _up(66, 1.0, -22), field.yard.rotation.y + PI)
	craft._launch(45.0, 0.6)
	craft.global_position = _up(66, 5.0, -30)
	var worst := [100.0]
	var hurt := func(_by: float) -> void: worst[0] = minf(worst[0], GameState.health)
	GameState.health_changed.connect(hurt)
	for step in 60 * 4:
		_stick(0, 0)
		await t.frames(1)
		if craft.wrecked:
			break
	GameState.health_changed.disconnect(hurt)
	t.check(craft.wrecked and worst[0] < 50.0, "into the back of a hangar at speed, that is the end of it and the worst of days for you (%.0f left of you)" % worst[0])
	await t.frames(30)
	await _gone(craft)


func _engine_shot() -> void:
	var craft := _aloft("base.nightjar", 60.0)
	_stick(0, 0, 1.0)
	await t.frames(120)
	var before: float = craft._pull_at(40.0)
	var left: Dictionary = craft.engines[0]
	for shot in 6:
		craft.struck_by_shot(&"body", 30.0, null, craft._model.global_transform * (left["at"] + Vector3(0, 0, 0.5)))
	_stick(0, 0)
	await t.frames(180)
	t.check(left["health"] == 0.0 and left["spin"] == 0.0 and left["smoke"] != null and craft.engines[1]["health"] == 100.0, "shot in one engine, that one smokes and stops, the other runs on (%.0f, %.2f)" % [left["health"], left["spin"]])
	t.check(craft._pull_at(40.0) < before * 0.6 and craft.speed > craft.stall and not craft.landed, "and on one it still flies (%.0f m/s)" % craft.speed)
	await _gone(craft)


func _on_the_water() -> void:
	var sea: float = main.world_gen.sea_level
	var at := _up(-140, 0, -230)
	at.y = sea
	var craft := _craft("base.dabchick", at, field.yard.rotation.y - PI * 0.5)
	await t.frames(60)
	var rides: bool = craft.afloat and not craft.sunk and absf(craft.global_position.y - sea) < 0.6
	var used: float = await _take_off(craft)
	t.check(rides and used < 260.0 and craft.global_position.y > sea + 10.0, "the seaplane rides on its floats and takes off from the bay (%.0f m)" % used)
	craft.global_position = _up(-150, 0, -245)
	craft.global_position.y = sea + 5.0
	craft.rotation.y = field.yard.rotation.y - PI * 0.5
	craft._launch(28.0, 0.0)
	for step in 60 * 30:
		_stick(0.0, _flare(craft, craft.global_position.y - sea), -1.0)
		await t.frames(1)
		if craft.afloat and craft.speed < 3.0:
			break
	t.check(craft.afloat and craft.health == 100.0 and not craft.sunk and craft.speed < 3.0, "and comes down on it (%.0f left, %.1f m/s)" % [craft.health, craft.speed])
	await _gone(craft)
	craft = _craft("base.wagtail", _up(-100, 6.0, -230), field.yard.rotation.y - PI * 0.5)
	craft._launch(28.0, 0.0)
	_stick(0, 0, -1.0)
	await t.frames(60 * 6)
	t.check(craft.sunk and player.vehicle == null, "one on wheels does not: it goes down, and you swim")
	await _gone(craft)


# --- Falling ------------------------------------------------------------------------------

func _over_ground() -> float:
	return player.global_position.y - main.surface_at(player.global_position.x, player.global_position.z).y


## You in the air over the grass, falling, with a pack or without.
func _drop_you(high: float, packed := true) -> void:
	if player.vehicle:
		player.exit_vehicle()
	player.get_up()
	GameState.health = GameState.MAX_HEALTH
	var at := _up(-190, high, 24)
	main.terrain.build_near_now(at)
	player.global_position = at
	player.velocity = Vector3(0, -12, 0)
	player.set_facing(0.0)
	chute.packed = packed
	main.camera_rig.snap_to_target()


func _falls() -> void:
	chute.packed = false
	var craft := _aloft("base.wagtail", 40.0, 380.0)
	await t.frames(20)
	var packed: bool = chute.packed
	var going: Vector3 = craft.velocity
	await _press("interact")
	await t.frames(6)
	var out: bool = player.vehicle == null and chute.state == &"fall"
	var kept := Vector2(player.velocity.x, player.velocity.z).dot(Vector2(going.x, going.z).normalized())
	t.check(packed and out and kept > 25.0 and player.global_position.distance_to(craft.global_position) > 1.0, "out of a plane in the air you fall, going as it went (%.0f m/s), with the pack from under its seat" % kept)
	await t.frames(60 * 4)
	var spread := -player.velocity.y
	var facing: float = player.facing()
	_stick(1.0, 0.0)
	await t.frames(60)
	var turned := absf(wrapf(player.facing() - facing, -PI, PI))
	_stick(0.0, -1.0)
	await t.frames(60 * 2)
	var dive := -player.velocity.y
	t.check(spread > 32.0 and spread < 46.0 and dive > spread + 8.0 and turned > 0.8, "spread out you fall at %.0f m/s, head first at %.0f, and you turn (%.0f degrees in a second)" % [spread, dive, rad_to_deg(turned)])
	await _gone(craft)
	# From no higher than a house it is a jump, as it always was.
	_let_go()
	_drop_you(8.0)
	player.velocity = Vector3.ZERO
	var fell := false
	for step in 90:
		await t.frames(1)
		fell = fell or chute.state != &""
	t.check(not fell, "off something low you just fall")
	GameState.health = GameState.MAX_HEALTH


## A key down and up again, as an event and as a state.
func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await t.frames(3)
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	Input.parse_input_event(event)
	await t.frames(1)


func _open_at(high: float) -> void:
	_let_go()
	_drop_you(high)
	await t.frames(30)
	await _press("jump")


func _under_the_canopy() -> void:
	await _open_at(300.0)
	var opened: bool = chute.state == &"canopy" and not chute.packed
	var hardest := 0.0
	var was := player.velocity
	for step in 60 * 5:
		await t.frames(1)
		hardest = maxf(hardest, (player.velocity - was).length() * 60.0)
		was = player.velocity
	var from := player.global_position
	await t.frames(60 * 4)
	var on := Vector2(player.global_position.x - from.x, player.global_position.z - from.z).length()
	var down := from.y - player.global_position.y
	t.check(opened and hardest < 160.0 and on / down > 2.0 and on / down < 3.2, "the canopy opens without stopping you dead (%.0f m/s²) and glides %.1f m on for each one down (%.1f m/s down)" % [hardest, on / down, down / 4.0])
	var yaw: float = player.facing()
	_stick(-1.0, 0.0)
	await t.frames(60 * 2)
	var turned := wrapf(player.facing() - yaw, -PI, PI)
	_stick(0.0, 0.0)
	await t.frames(60 * 2)
	t.check(turned > 0.7, "a toggle turns it to its side (%.0f degrees in 2 s)" % rad_to_deg(turned))
	_stick(0.0, 1.0)
	var least := INF
	for step in 60 * 2:
		await t.frames(1)
		least = minf(least, chute.sink)
	await t.frames(60 * 3)
	var folded: bool = chute.stalled
	var drops: float = chute.sink
	_stick(0.0, 0.0)
	await t.frames(60 * 4)
	t.check(least < 1.5 and folded and drops > 7.0 and not chute.stalled and chute.sink < 5.0, "braked it all but floats (%.1f m/s down); braked too long it folds and drops (%.1f); let go, it flies again (%.1f)" % [least, drops, chute.sink])
	await _press("interact")
	await t.frames(20)
	t.check(chute.state == &"fall" and not chute.packed, "cut away, you are falling again, with nothing on your back")
	player.get_up()
	player.velocity = Vector3.ZERO


## Down on the grass under it, with a flare at so many metres (0: none).
## [down, along, health, on your feet]
func _come_down(flare: float) -> Array:
	await _open_at(110.0)
	var said := []
	var hear := func(_at: Vector3, sink: float, along: float) -> void: said.append_array([sink, along])
	chute.landed.connect(hear)
	for step in 60 * 60:
		_stick(0.0, 1.0 if _over_ground() < flare else 0.0)
		await t.frames(1)
		if not said.is_empty():
			break
	chute.landed.disconnect(hear)
	_let_go()
	await t.frames(3)
	said.append_array([GameState.health, not player.thrown])
	await t.frames(120)
	return said


func _comes_down() -> void:
	var plain: Array = await _come_down(0.0)
	var flared: Array = await _come_down(3.6)
	t.check(plain.size() == 4 and flared.size() == 4, "you come down on the grass")
	if plain.size() < 4 or flared.size() < 4:
		return
	t.check(flared[0] < plain[0] * 0.5, "a flare takes more than half off the way down (%.1f m/s, %.1f without)" % [flared[0], plain[0]])
	t.check(flared[2] >= 99.0 and flared[3] and plain[2] < 97.0 and plain[2] > 60.0 and not plain[3], "with it you land on your feet, unhurt; without, you are down and hurt (%.0f left)" % plain[2])
	await _open_at(140.0)
	player.global_position = _up(-100, 60, -260)
	chute._left = player.global_position
	for step in 60 * 40:
		await t.frames(1)
		if chute.state == &"":
			break
	await t.frames(30)
	t.check(player.swimming and GameState.health > 99.0, "over the bay it puts you in the water, and you swim")


## Where a pack comes from, besides under a seat; and what a touch screen has for it.
func _where_from() -> void:
	player.global_position = _up(-60, 0.2, 38)
	chute.packed = false
	await t.frames(5)
	var rack: Node3D = null
	for one in school.get_children():
		if one != school._board and one.has_method("interact"):
			rack = one
	var hung: bool = rack != null and rack.can_interact(player)
	if hung:
		rack.interact(player)
	t.check(hung and chute.packed and chute._pack.visible and not rack.can_interact(player), "a pack hangs by the school's door, and is on your back once you take it")
	chute.packed = false
	var store: Node = main.systems["gun_store"]
	GameState.money = 1000
	store.at = store.goods.find("parachute")
	var sold: bool = store.buy()
	t.check(sold and chute.packed and GameState.money == 1000 - chute.PRICE and not store.wanted("parachute"), "the gun store sells one, and not a second while you have it")
	var opens := -1
	for i in main.touch.buttons.size():
		if main.touch.buttons[i].get("icon", "") == "parachute":
			opens = i
	var before: bool = main.touch._shown(opens)
	_drop_you(200.0)
	await t.frames(10)
	t.check(opens >= 0 and not before and main.touch._shown(opens), "a touch screen has a button to open it, while you fall")
	player.get_up()
	player.velocity = Vector3.ZERO
	chute.packed = false


## The whole of it in one go: off the water, under the bridge, up, out, and down under a
## parachute beside the jetty, with nothing put right by hand on the way.
func _all_in_one() -> void:
	var sea: float = main.world_gen.sea_level
	var at := _up(-140, 0, -200)
	at.y = sea
	var craft := _craft("base.dabchick", at, field.yard.rotation.y - PI * 0.5)
	await t.frames(30)
	await _take_off(craft)
	var under := false
	var bridge := Airfield.BRIDGE
	for step in 60 * 40:
		var here: Vector3 = field.yard.to_local(craft.global_position)
		under = here.x > bridge.x
		if under:
			break
		_towards(craft, _up(maxf(here.x + 70.0, bridge.x - 60.0) if here.x < bridge.x - 130.0 else bridge.x + 60.0, 9.0, bridge.z), 44.0)
		await t.frames(1)
	var low: bool = field.yard.to_local(craft.global_position).y < bridge.y and absf(field.yard.to_local(craft.global_position).z - bridge.z) < Airfield.BRIDGE_OPEN * 0.5
	var whole: bool = craft.health == 100.0
	for step in 60 * 80:  # (round and up, and then over the field)
		var here: Vector3 = field.yard.to_local(craft.global_position)
		if here.y > 200.0:
			break
		_stick(0.35, clampf((0.2 - asin(craft.velocity.y / craft.speed)) * 3.0, 0.0, 0.8), 1.0)
		await t.frames(1)
	for step in 60 * 40:
		var here: Vector3 = field.yard.to_local(craft.global_position)
		if Vector2(here.x + 60.0, here.z + 90.0).length() < 90.0:
			break
		_towards(craft, _up(-60, 205, -90), 44.0)
		await t.frames(1)
	_let_go()
	var high := _over_ground()
	var out_at: Vector3 = field.yard.to_local(craft.global_position)
	await _press("interact")
	await t.frames(40)
	await _press("jump")
	var hung: bool = chute.state == &"canopy"
	for step in 60 * 70:
		_onto(Airfield.JETTY + Vector3(6, 0, 12))
		await t.frames(1)
		if chute.state == &"":
			break
	_let_go()
	await t.frames(10)
	var off := field.yard.to_local(player.global_position).distance_to(Airfield.JETTY)
	t.check(under and low and whole, "off the water and under the bridge")
	t.check(high > 120.0 and hung and off < 60.0 and GameState.health > 90.0, "then up, out of it at %.0f m, and down by the jetty under a parachute (%.0f m from it), whole (out at %s, hung %s, down at %s, %.0f left)" % [high, off, out_at, hung, field.yard.to_local(player.global_position), GameState.health])
	await _gone(craft)


# --- The school ---------------------------------------------------------------------------

var _said := []


## A lesson flown by `hand` (called each step) until it is over: [medal, its number].
func _lesson(id: String, seconds: float, hand: Callable) -> Array:
	_said = []
	school.begin(id)
	for step in int(60 * seconds):
		hand.call()
		await t.frames(1)
		if not _said.is_empty() or school.lesson.is_empty() or missions.card.asking():
			break
	_let_go()
	var out: Array = _said if not _said.is_empty() else ["", missions.card._box.get_child(0).text if missions.card.asking() else "not over"]
	if missions.card.asking():
		missions.card.pick(1)
	await t.frames(5)
	return out


## Down a slope to the ground at `mark` along the runway: throttle for the speed, and a
## flare over the last metres.
func _approach(mark: float, slope: float) -> void:
	var craft := school.craft
	var at := field.yard.to_local(craft.global_position)
	if craft.landed:
		_stick(0.0, 0.0, -1.0)
		return
	var ahead := mark - at.x
	if at.y < 4.5:
		_stick(clampf(-(at.z - Airfield.RUNWAY_Z) * 0.05, -0.3, 0.3), _flare(craft, at.y), -1.0)
		return
	var aim := Vector3(at.x + 90.0, maxf(2.0, 3.0 + (ahead - FLOATS - 90.0) * slope), Airfield.RUNWAY_Z)
	_towards(craft, field.yard.to_global(aim), 29.0)


func _lessons() -> void:
	school.finished.connect(func(_id: String, medal: String, value: float) -> void: _said = [medal, value])
	missions.quick = true
	t.check(school.lessons.size() >= 6 and missions.guest == school, "the school has %d lessons" % school.lessons.size())
	player.get_up()
	player.global_position = _up(-62, 0.2, 39)
	main.terrain.build_near_now(player.global_position)
	await t.frames(20)
	var stood := player.global_position
	school._board.interact(player)
	var asks: bool = missions.card.asking()
	missions.card.pick(0)
	var briefed: bool = missions.card.asking() and school.lesson.is_empty()
	missions.card.pick(1)
	missions.card.pick(missions.card._buttons.size() - 1)
	await t.frames(3)
	t.check(asks and briefed and not missions.card.asking() and not t.get_tree().paused, "its board shows them, says what each takes, and lets you go")
	var results := {}
	results["take_off"] = await _lesson("take_off", 60, func() -> void:
		var craft := school.craft
		_stick(0.0, 0.7 if craft.speed > craft.stall * 1.05 and craft.attitude.z.y > -0.22 else 0.0, 1.0))
	t.check(player.vehicle == null and player.global_position.distance_to(stood) < 1.0 and school.craft == null, "after a lesson you stand before the board again")
	results["landing"] = await _lesson("landing", 100, func() -> void: _approach(-136.0, 0.085))
	results["circuit"] = await _lesson("circuit", 150, _round_the_rings)
	results["bridge"] = await _lesson("bridge", 120, _under_the_bridge)
	results["set_down"] = await _lesson("set_down", 90, _onto_the_pad)
	results["jump"] = await _lesson("jump", 150, _onto_the_target)
	results["glide"] = await _lesson("glide", 120, func() -> void: _approach(0.0, 0.118))
	for id: String in results:
		print("LESSON %s %s" % [id, results[id]])
		t.check(results[id][0] != "", "'%s' can be flown to a medal (%s)" % [id, results[id]])
	var one: Dictionary = school.lessons[0]
	t.check(School.medal_for(one, one["medals"][0]) == "gold" and School.medal_for(one, one["medals"][1]) == "silver" and School.medal_for(one, one["medals"][2]) == "bronze" and School.medal_for(one, one["medals"][2] + 1.0) == "", "each medal has its measure")
	# Crashed: nothing is lost by it but the lesson.
	GameState.health = GameState.MAX_HEALTH
	var short: Array = await _lesson("landing", 40, func() -> void: _stick(0.0, -1.0, 1.0))
	t.check(short[0] == "" and GameState.health == GameState.MAX_HEALTH and school.lesson.is_empty(), "a crash costs you the lesson, not your neck (%s)" % short[1])
	t.check(main.systems["skills"].share(&"flying") > 0.1, "and the lessons made you better at flying (%.2f)" % main.systems["skills"].share(&"flying"))


func _round_the_rings() -> void:
	var craft := school.craft
	if craft.landed:
		_stick(0.0, 0.7 if craft.speed > craft.stall * 1.05 else 0.0, 1.0)
		return
	_towards(craft, school.goal(), 52.0)


func _under_the_bridge() -> void:
	var craft := school.craft
	var at := field.yard.to_local(craft.global_position)
	var bridge := Airfield.BRIDGE
	var to := Vector3(bridge.x, 8.0, bridge.z)
	if craft.has_meta("home"):
		to.x = at.x - 80.0
		to.y = 9.0 if at.x < bridge.x + 150.0 else 26.0
	elif at.x < 390.0 and not craft.has_meta("out"):
		to = Vector3(500.0, 45.0, -70.0)
	else:
		craft.set_meta("out", true)
		to = Vector3(300.0, 34.0, bridge.z)
		if at.z < bridge.z + 45.0:
			craft.set_meta("home", true)
	_towards(craft, field.yard.to_global(to), 50.0)


func _onto_the_pad() -> void:
	var craft := school.craft
	var to: Vector3 = school.goal() - craft.global_position
	var here: Vector3 = craft.global_basis.inverse() * Vector3(to.x, 0.0, to.z)
	var flat := Vector2(here.x, here.z).length()
	var turn := atan2(-here.x, -here.z)
	var ahead := -craft.global_basis.z.dot(craft.velocity)
	_let_go()
	if flat > 1.0:
		Input.action_press("move_left" if turn > 0.0 else "move_right", clampf(absf(turn) * 1.5, 0.0, 1.0))
	var push := clampf((minf(flat * 0.32, 14.0) * maxf(cos(turn), 0.0) - ahead) * 0.3, -1.0, 1.0)
	Input.action_press("move_forward" if push > 0.0 else "move_back", absf(push))
	if flat < 1.4 and craft.velocity.length() < 3.5:
		Input.action_press("sink", 1.0)
	elif craft.global_position.y > field.yard.global_position.y + 14.0:
		Input.action_press("sink", 0.5)


## Under the canopy: over the target in turns until it is low enough to go straight in.
func _onto_the_target() -> void:
	if chute.state == &"fall":
		_let_go()
		if _over_ground() < 190.0:
			player._jump_asked = 0.0
		return
	_onto(Airfield.TARGET)


## Under the canopy, towards a place on the field.
func _onto(place: Vector3) -> void:
	var to: Vector3 = field.yard.to_global(place) - player.global_position
	var far := Vector2(to.x, to.z).length()
	var turn := wrapf(atan2(-to.x, -to.z) - player.facing(), -PI, PI)
	var high := _over_ground()
	var reach := high * 2.5
	var brake := 0.0
	if high < 3.0:
		brake = 1.0
	elif high > 14.0 and far < reach * 0.8:
		brake = 0.55
	if far < reach * 0.62 and high > 24.0:
		turn = 1.0  # (too high: round once more)
	_stick(clampf(-turn * 1.4, -1.0, 1.0) if high > 9.0 else 0.0, brake)  # (level at the end)


# --- What stays ---------------------------------------------------------------------------

func _saved() -> void:
	var medals: Dictionary = school.medals.duplicate()
	var best: Dictionary = school.best.duplicate()
	chute.packed = true
	main.save_game()
	school.medals = {}
	school.best = {}
	chute.packed = false
	main.load_game()
	await t.frames(20)
	t.check(not medals.is_empty() and school.medals == medals and absf(float(school.best.get("take_off", 0.0)) - float(best.get("take_off", 1.0))) < 0.01 and chute.packed, "medals, best numbers and the pack on your back are in the save")
	school.restore({})
	chute.restore({})
	t.check(school.medals.is_empty() and not chute.packed, "and a save from before the school loads without them")
	school.begin("take_off")
	await t.frames(5)
	t.check(not school.may_save(), "a lesson under way is not saved")
	school._clear_away()
	await t.frames(5)


func _apron() -> void:
	var zones: Node = main.systems["zones"]
	var inside: Dictionary = zones.at(field.yard.to_global(Vector3(109, 1, 20)))
	t.check(not inside.is_empty() and inside["cfg"]["yard"] == "apron" and zones.at(field.yard.to_global(Vector3(109, 1, Airfield.RUNWAY_Z))).is_empty() and zones.at(field.yard.to_global(Vector3(-60, 1, 20))).is_empty(), "the apron with the hangars is a place you may not be; the runway and the school are not")
	var hers := t.get_tree().get_nodes_in_group("vehicle").filter(func(one: Node3D) -> bool: return one.key.begins_with("apron:") and one.def.has("plane"))
	t.check(hers.size() == 2, "planes stand in its hangars (%d)" % hers.size())


func _one_goes_over() -> void:
	var one := field.send_over(player.global_position)
	var nearest := INF
	var lowest := INF
	for step in 60 * 70:
		await t.frames(1)
		if not is_instance_valid(one) or one.is_queued_for_deletion():
			break
		var at := one.global_position
		nearest = minf(nearest, Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length())
		lowest = minf(lowest, at.y - maxf(main.world_gen.height(at.x, at.z), main.world_gen.sea_level))
	t.check(nearest < 220.0 and lowest > 50.0 and not is_instance_valid(one), "now and then one goes over by itself (%.0f m off, never lower than %.0f m), and is gone" % [nearest, lowest])
