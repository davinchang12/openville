extends Node
## You and your weapons: what you carry (two sidearms, two long guns, something to swing,
## two kinds of thing to throw), aiming over the shoulder, firing, reloading, and what of it
## is kept in the save. What a weapon is, is data (content/base/weapons); what a shot does is
## core/shots.gd; how it looks on the body core/weapon_in_hand.gd.
##
## Aiming, the camera is over the shoulder and you walk facing where it looks. Unaimed you
## fire from the hip: at what the camera looks at, but wide of it. A mouse aims as it is
## moved. A thumb has help: the aim is drawn towards whoever is nearest to it, but only to
## someone there is a clear line to, from your eye and from the gun.

const Weapon := preload("res://core/weapon.gd")
const WeaponInHand := preload("res://core/weapon_in_hand.gd")
const HitVolumes := preload("res://core/hit_volumes.gd")
const ThrownWeapon := preload("res://core/thrown_weapon.gd")
const Reticle := preload("res://core/reticle.gd")

## How many of each way of carrying ("carry") there is room for on you.
const ROOM := {"sidearm": 2, "long": 2, "melee": 1, "thrown": 2}
## The most rounds of a kind anyone can carry.
const MOST_ROUNDS := {"light": 240, "heavy": 90, "shell": 60, "rifle": 300}
const AIM_FOV := 55.0
## A shot from the hip holds the weapon up this long (s).
const HIP_SECONDS := 0.7
## Seconds until the aim is as steady as it gets, and how steady it is on the move.
const STEADY_IN := 0.35
const STEADY_WALKING := 0.45
## A weapon seen in the open is a crime again after this long (s).
const BRANDISH_EVERY := 10.0
## The share of a kick that settles by itself, and how fast (a second's share).
const SETTLES_BACK := 0.6
const SETTLE_RATE := 7.0
## Help for a thumb: within this angle of the aim (radians) it is drawn to someone, this
## much of the way a second; within the second a shot goes to their middle.
const ASSIST_CONE := 0.16
const ASSIST_PULL := 3.5
const ASSIST_SHOT := 0.05
const ASSIST_HIP := 0.3
const ASSIST_REACH := 60.0
## A trigger pulled this long before the weapon is ready again still counts (s).
const EARLY := 0.25
## What a shot that found someone teaches (over how many a second it fires: a burst is not ten
## lessons), and what one to the head earns of the slow seconds.
const PRACTICE := 2.0
const HEAD_EARNS := 0.04
## A throw goes up this much more than the aim (radians).
const LOB := 0.22

var world: Node3D
var player: Node3D
var shots: Node3D
var hands: WeaponInHand
## What you are behind (core/cover.gd).
var cover: Node
var reticle: Control
## What you have on you, and which of it is in your hand (-1: nothing).
var carried: Array[Weapon] = []
var held := -1
## Rounds in your pockets by kind; things to throw by their own id.
var rounds := {}
## Aiming over the shoulder.
var aiming := false
## Up and pointed, whether aimed or from the hip.
var raised := false
## How steady the aim is (0: from the hip, 1: standing still, taking your time).
var steady := 0.0
## Everything that is chance in your shots.
var dice := RandomNumberGenerator.new()
## What you play with: &"mouse", &"pad" or &"touch". Only the last two are helped.
var device := &"mouse"

var _aim_held := false
var _trigger := false
var _pulled := 0.0  # seconds a pull of the trigger is still good for a shot
var _hip := 0.0
var _since_brandished := BRANDISH_EVERY
var _to_settle := 0.0
var _worn_key := ""
var _over_the_shoulder := false  # and it was this that put the camera there


func setup(p_world: Node) -> void:
	world = p_world
	player = world.player
	shots = world.get_node("Shots")  # (started before this one: core/systems.gd)
	player.gunplay = self
	hands = WeaponInHand.new(player._model)
	dice.randomize()
	reticle = Reticle.new()
	reticle.gunplay = self
	world.hud._root.add_child(reticle)
	shots.fired.connect(reticle.on_fired)
	_add_buttons()


## On a touch screen: in the place of the fist a button that fires for as long as it is held,
## and with something carried the aim (a tap up, a tap down), a reload and the next weapon.
func _add_buttons() -> void:
	world.touch.buttons.append_array([
		{"action": "attack", "icon": "fire", "at": Vector2(-60, -144), "size": 60.0, "hold": true, "rank": 1, "when": armed},
		{"action": "aim", "icon": "aim", "at": Vector2(-128, -196), "size": 54.0, "rank": 2, "when": can_aim},
		{"action": "next_weapon", "icon": "swap", "at": Vector2(-116, -258), "size": 46.0, "rank": 4,
			"when": func() -> bool: return not carried.is_empty() and usable()},
		{"action": "reload", "icon": "reload", "at": Vector2(-196, -226), "size": 46.0, "rank": 3,
			"when": func() -> bool: return can_aim() and weapon().loaded < weapon().magazine()},
	])


# --- What you carry ----------------------------------------------------------------------

func weapon() -> Weapon:
	return carried[held] if held >= 0 else null


func has(id: String) -> bool:
	return carried.any(func(one: Weapon) -> bool: return one.id == id)


func has_room(id: String) -> bool:
	var carry := String(Content.weapons[id]["carry"])
	return has(id) or carried.filter(func(one: Weapon) -> bool: return one.def["carry"] == carry).size() < int(ROOM[carry])


## Onto you: one you have not got, or, if you have, what is in it. False: no room for it.
func take(id: String, loaded := -1) -> bool:
	if not has_room(id):
		return false
	var def: Dictionary = Content.weapons[id]
	if def["carry"] == "thrown":
		rounds[id] = mini(int(rounds.get(id, 0)) + maxi(1, loaded), int(def["most"]))
	if has(id):
		if def.has("ammo"):
			add_rounds(def["ammo"], loaded if loaded >= 0 else int(def["magazine"]))
		return true
	carried.append(Weapon.new(id, loaded))
	return true


## Off you, to whoever takes it. What is thrown goes with all there is of it (`loaded`).
func part_with(index: int) -> Weapon:
	var one: Weapon = carried[index]
	carried.remove_at(index)
	if held == index:
		held = -1
	elif held > index:
		held -= 1
	if one.kind() == "thrown":
		one.loaded = int(rounds.get(one.id, 0))
		rounds.erase(one.id)
	return one


## How many of them there was room for.
func add_rounds(kind: String, count: int) -> int:
	var have := int(rounds.get(kind, 0))
	rounds[kind] = mini(have + count, int(MOST_ROUNDS[kind]))
	return int(rounds[kind]) - have


## Everything on you is gone: weapons, rounds and armour (an arrest).
func strip() -> void:
	carried.clear()
	rounds.clear()
	held = -1
	GameState.armour = 0.0


## An arrest (core/systems.gd): what the police say about it, if there was anything.
func busted(_car: Node3D) -> String:
	var armed := not carried.is_empty()
	strip()
	return Content.t("busted_weapons") if armed else ""


## The next of what you carry into your hand, and after the last nothing.
func next() -> void:
	draw(held + 1 if held + 1 < carried.size() else -1)


func draw(index: int) -> void:
	if weapon():
		weapon().reloading = 0.0
	held = index
	_pulled = 0.0
	if weapon():
		weapon().rest()
		GameState.notify(Content.display_name(weapon().def))


## Is there a hand free, and does nothing else have you?
func usable() -> bool:
	return player.vehicle == null and not player.swimming and not player.thrown and player.getting_in.is_empty() \
		and GameState.carrying == "" and not (player.phone and player.phone.visible) \
		and (player._model.pose in ["stand", "crouch", "leap"] or player._model.pose.begins_with("aim_"))


## Something that is aimed is in the hand.
func can_aim() -> bool:
	return weapon() != null and weapon().kind() != "melee" and usable()


## The attack button is this system's, not the fists'.
func armed() -> bool:
	return can_aim()


# --- Input -------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		device = &"touch"
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.3):
		device = &"pad"
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		device = &"mouse"


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return  # (that click is how the game gets the mouse)
	if event.is_action(&"aim"):
		var down := event.is_pressed() if not event is InputEventJoypadMotion else event.is_action_pressed(&"aim", true)
		if device == &"touch":
			if down:
				_aim_held = not _aim_held
		else:
			_aim_held = down
	elif event.is_action(&"attack"):
		var down := event.is_pressed() if not event is InputEventJoypadMotion else event.is_action_pressed(&"attack", true)
		if down != _trigger:
			pull(down)
	elif event.is_action_pressed(&"reload"):
		reload()
	elif event.is_action_pressed(&"next_weapon") and usable() and not carried.is_empty():
		next()


## The trigger, down or up.
func pull(down: bool) -> void:
	_trigger = down
	if down:
		_pulled = EARLY


func hold_aim(on: bool) -> void:
	_aim_held = on


## What was held down when the game was put away is not held any more after.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_trigger = false
		_pulled = 0.0
		_aim_held = false


# --- A step ------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_since_brandished += delta
	if weapon() and weapon().tick(delta):
		_fill()
	var able := can_aim()
	if not able:
		_hip = 0.0
		if not usable():
			_aim_held = _aim_held and device != &"touch"
	aiming = able and _aim_held
	if able and not aiming and (_trigger or _pulled > 0.0):
		_hip = HIP_SECONDS
	_hip = maxf(0.0, _hip - delta)
	raised = able and (aiming or _hip > 0.0)
	player.aiming = raised
	_look_through()
	_show()
	if raised:
		_brandished()
		if device != &"mouse":
			_draw_aim(delta)
		var going := Vector2(player.velocity.x, player.velocity.z).length()
		var goal := 0.0 if not aiming else STEADY_WALKING if going > 0.5 else 1.0
		steady = move_toward(steady, goal, delta / STEADY_IN)
		hands.aim(_from_hand(aim_point()))
	else:
		steady = 0.0
		if hands.raised:
			hands.lower()
	hands.follow(delta)
	if _to_settle > 0.0:
		var back := _to_settle * minf(1.0, SETTLE_RATE * delta)
		_to_settle = maxf(0.0, _to_settle - maxf(back, 0.0001))
		world.camera_rig.turn(Vector2(0.0, back))
	if able and (_pulled > 0.0 or (_trigger and bool(weapon().def.get("auto", false)))):
		shoot()
	_pulled = maxf(0.0, _pulled - delta)


## The camera as the weapon in the hand wants it.
func _look_through() -> void:
	var rig: Node3D = world.camera_rig
	if aiming:
		rig.style = &"aim"
		rig.aim_fov = float(weapon().def.get("zoom", AIM_FOV))
	elif _over_the_shoulder and rig.style == &"aim":
		rig.style = &"follow"
	_over_the_shoulder = aiming


## On the body what is on the body, in the hand what is in it: away in the water, at the
## wheel, and while both hands are busy with something else.
func _show() -> void:
	var in_hand := held if usable() or player.sliding > 0.0 or player.rolling > 0.0 else -1
	var key := "%d" % in_hand
	for one in carried:
		key += " " + one.id
	if key == _worn_key:
		return
	_worn_key = key
	var worn: Array[String] = []
	for i in carried.size():
		if i != in_hand:
			worn.append(carried[i].id)
	hands.hold(carried[in_hand].id if in_hand >= 0 else "")
	hands.wear(worn)


# --- Aiming ------------------------------------------------------------------------------

## The line the camera looks along, from level with you on: what is between it and your
## back is not what you aim at.
func _sight() -> Array[Vector3]:
	var eye: Transform3D = world.camera_rig._camera.global_transform
	var way := -eye.basis.z
	var level := maxf(0.0, (player.global_position + Vector3.UP * 1.4 - eye.origin).dot(way))
	if cover and cover.covered():
		level += 1.0  # (nor what you are behind)
	return [eye.origin + way * level, way]


## What is in the middle of the picture.
func aim_point() -> Vector3:
	var sight := _sight()
	var reach := float(weapon().def.get("reach", 40.0))
	var hit := HitVolumes.ray(world, sight[0], sight[0] + sight[1] * reach, [player])
	return hit["at"] if not hit.is_empty() else sight[0] + sight[1] * reach


## The way from the weapon to there. (Too near to turn the barrel to it: straight on.)
func _from_hand(there: Vector3) -> Vector3:
	var way := there - _muzzle()
	return way.normalized() if way.length() > 1.2 else _sight()[1]


## Where the shots start: the muzzle, or your chest where it pokes through a wall.
func _muzzle() -> Vector3:
	if cover and cover.covered() and not aiming:
		return cover.blind()
	var chest := player.global_position + Vector3.UP * (1.0 if player._model.low else 1.35)
	var out := hands.muzzle()
	return out if HitVolumes.clear(world, chest, out) else chest


## Whom a thumb means: of those within `cone` of the line `from` along `way`, the one
## nearest to it who can be seen from there and hit from `muzzle`. Null: nobody.
static func meant(p_world: Node3D, from: Vector3, way: Vector3, muzzle: Vector3, cone: float, reach: float, whose: Node3D) -> Node3D:
	var near := []
	var wide := reach * tan(cone) + 1.0
	for who: Node3D in Nearby.along(&"npc", from, from + way * reach, wide) + Nearby.along(&"animal", from, from + way * reach, wide):
		if who == whose or not who.visible or who.get("state") == "down":
			continue
		var to := HitVolumes.chest(who) - from
		var off := way.angle_to(to)
		if off < cone and to.length() < reach:
			near.append([off, who])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for one: Array in near.slice(0, 4):
		var middle := HitVolumes.chest(one[1])
		if HitVolumes.clear(p_world, from, middle) and HitVolumes.clear(p_world, muzzle, middle):
			return one[1]
	return null


## A thumb's aim, drawn towards whoever it means.
func _draw_aim(delta: float) -> void:
	var sight := _sight()
	var who := meant(world, sight[0], sight[1], _muzzle(), ASSIST_CONE, ASSIST_REACH, player)
	if who == null:
		return
	var to := (HitVolumes.chest(who) - sight[0]).normalized()
	var pull_by := minf(1.0, ASSIST_PULL * delta)
	var aside := angle_difference(atan2(-sight[1].x, -sight[1].z), atan2(-to.x, -to.z))
	var up := asin(to.y) - asin(sight[1].y)
	world.camera_rig.turn(Vector2(-aside, -up) * pull_by)


## A weapon up in the street is a crime by itself; a shot says it louder.
func _brandished() -> void:
	if _since_brandished >= BRANDISH_EVERY:
		_since_brandished = 0.0
		GameState.report_crime("brandish", player.global_position, player)


# --- Firing ------------------------------------------------------------------------------

## The trigger, once. What it hit; nothing for a throw, a click or a weapon not ready.
func shoot() -> Array[Dictionary]:
	var one := weapon()
	if one.kind() == "thrown":
		if one.ready():
			_pulled = 0.0
			_throw(one)
		return []
	if one.loaded <= 0 and one.ready():
		if _pulled > 0.0 and not reload():
			shots.sound("sounds/gun_empty.wav", _muzzle(), -8.0)
		_pulled = 0.0
		return []
	if not one.fire():
		return []
	_pulled = 0.0
	var from := _muzzle()
	var way := _from_hand(aim_point())
	if device != &"mouse":
		var sight := _sight()
		var who := meant(world, sight[0], sight[1], from, ASSIST_SHOT if aiming else ASSIST_HIP, ASSIST_REACH, player)
		if who:
			way = (HitVolumes.chest(who) - from).normalized()
	_since_brandished = 0.0
	var hits: Array[Dictionary] = shots.fire(player, one.def, from, way, one.spread(steady) * player.spread, dice)
	if hits.any(func(hit: Dictionary) -> bool: return hit["who"] != null):
		player.did.emit(&"shooting", PRACTICE / float(one.def["rate"]))
		if hits.any(func(hit: Dictionary) -> bool: return hit["part"] == &"head"):
			player.done_well.emit(HEAD_EARNS)
	hands.kick()
	var up := deg_to_rad(float(one.def["recoil"][0]))
	world.camera_rig.turn(Vector2(deg_to_rad(float(one.def["recoil"][1])) * dice.randf_range(-1.0, 1.0), -up))
	_to_settle += up * SETTLES_BACK
	return hits


func _throw(one: Weapon) -> void:
	one.rest()
	player._model.punch()
	var way := _sight()[1]
	var flat := Vector3(way.x, 0.0, way.z)
	if flat.length() > 0.05:
		way = way.rotated(flat.cross(Vector3.UP).normalized(), LOB)
	var bomb := ThrownWeapon.new()
	world.add_child(bomb)
	bomb.throw(world, one.id, player, player.global_position + Vector3.UP * 1.6 + way * 0.4, way * float(one.def["throw"]) + player.velocity * 0.5)
	rounds[one.id] = int(rounds.get(one.id, 1)) - 1
	if rounds[one.id] <= 0:
		part_with(held)


func reload() -> bool:
	var one := weapon()
	if one == null or not usable() or int(rounds.get(one.ammo(), 0)) <= 0 or not one.reload():
		return false
	shots.sound("sounds/gun_reload.wav", player.global_position + Vector3.UP * 1.2, -8.0)
	return true


func _fill() -> void:
	var kind := weapon().ammo()
	rounds[kind] = int(rounds.get(kind, 0)) - weapon().fill(int(rounds.get(kind, 0)))


# --- Save --------------------------------------------------------------------------------

func save() -> Dictionary:
	if carried.is_empty() and GameState.armour <= 0.0 and rounds.is_empty():
		return {}
	return {"carried": carried.map(func(one: Weapon) -> Array: return [one.id, one.loaded]), "held": held, "rounds": rounds.duplicate(), "armour": GameState.armour}


func restore(data: Dictionary) -> void:
	strip()
	for one: Array in data.get("carried", []):
		if Content.weapons.has(one[0]):
			carried.append(Weapon.new(one[0], int(one[1])))
	held = clampi(int(data.get("held", -1)), -1, carried.size() - 1)
	var kept: Dictionary = data.get("rounds", {})
	for kind: String in kept:
		if MOST_ROUNDS.has(kind) or Content.weapons.has(kind):
			rounds[kind] = int(kept[kind])
	GameState.armour = clampf(float(data.get("armour", 0.0)), 0.0, GameState.MAX_ARMOUR)
