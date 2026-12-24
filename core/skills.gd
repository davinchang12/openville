extends Node
## What you get better at by doing it, and what playing well earns.
##
## Each skill is 0 to 100 and only grows: a lot at first, slower and slower. Nobody is told
## a number while they play; what changes is how far a run takes you, how long a breath lasts,
## how hard a blow lands. Other systems tell of theirs (`practise`) and ask how good you are
## (`share`: 0 to 1).
##
## Playing well (a clean climb, someone put to sleep unseen, a fast drive with no scratch)
## fills a few seconds of `focus`, and what one key makes of them is each person's own
## (`ability`, core/leads.gd): "slow" slows the world down and you see it coming, "steel" has
## you stand your ground, feel little of what lands on you, hit harder and run for nothing.

signal grew(skill: StringName, tier: int)

const ALL: Array[StringName] = [&"stamina", &"strength", &"driving", &"shooting", &"breath", &"stealth", &"flying"]
## A notice at each of these.
const TIERS := [20.0, 40.0, 60.0, 80.0, 95.0]
## A day's worth: from nothing, this much practice is half of what there is to learn.
const HALF_AFTER := 100.0

## What it comes to, all of it learnt: what a run costs beside a beginner's, how hard a blow is
## beside theirs, how wide their shots go, seconds more under water, how far steps carry, and
## what a driver gets out of the tyres.
const RUN_COST_LEAST := 0.45
const STRENGTH_MOST := 1.6
const SPREAD_LEAST := 0.55
const BREATH_MOST := 30.0
const STEPS_LEAST := 0.6
const GRIP_MOST := 1.1

## The slow seconds.
const SLOW := 0.35
const FOCUS_SECONDS := 8.0  # (of a clock, not of the slowed game)
const FOCUS_FROM := 0.15  # not worth starting under this
const FOCUS_BY_ITSELF := 1.0 / 420.0  # a second: a full one in seven minutes of nothing much
const EASE := 5.0
const ABILITIES: Array[StringName] = [&"slow", &"steel"]
## Standing your ground: a blow of yours beside what it is otherwise, and how far the picture
## goes warm.
const STEEL_STRENGTH := 1.9
const STEEL_WARMTH := 1.3

var practice := {}  # skill -> how much of it was done
var focus := 0.5
## What the seconds are for, one of ABILITIES; and they are being spent now.
var ability := &"slow"
var slowed := false

var _world: Node
var _player: CharacterBody3D
var _slow := 0.0  # how far into it
var _hud: Control
var _shown := 0.0
var _short := false  # of breath, when it was last drawn
var _clean := 0.0  # seconds driven fast without a scratch
var _car_health := 0.0
var _driven: Node3D


func setup(world: Node) -> void:
	_world = world
	_player = world.player
	for skill in ALL:
		practice[skill] = 0.0
	_player.did.connect(practise)
	_player.done_well.connect(played_well)
	var layer := CanvasLayer.new()
	layer.layer = 0  # (under the HUD)
	add_child(layer)
	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.draw.connect(_draw_hud)
	layer.add_child(_hud)
	var button := {"action": "ability", "icon": "ability", "at": Vector2(-128, -208), "size": 48.0, "when": can_focus}
	world.touch.buttons.append(button.merged({"wheel": button.merged({"at": Vector2(-132, -226)}, true)}))
	_apply()


## How good you are at it, 0 to 1.
func share(skill: StringName) -> float:
	return 1.0 - pow(0.5, practice[skill] / HALF_AFTER)


## How it stands with them (core/completion.gd): the last of TIERS is as good as anybody gets.
func tally() -> Array[Dictionary]:
	var sum := 0.0
	for skill in ALL:
		# (Of two people one can be, whoever knows more of it: changing over loses you nothing.)
		var best: float = _world.systems["leads"].most_practice(String(skill), practice[skill])
		sum += minf(1.0, (1.0 - pow(0.5, best / HALF_AFTER)) * 100.0 / float(TIERS[-1]))
	return [{"name": "tally_skills", "sign": &"skill", "done": sum, "of": ALL.size(), "weight": 6.0, "measure": true}]


func practise(skill: StringName, amount: float) -> void:
	var before := share(skill) * 100.0
	practice[skill] += amount
	var after := share(skill) * 100.0
	for i in TIERS.size():
		if before < TIERS[i] and after >= TIERS[i]:
			grew.emit(skill, i + 1)
			GameState.notify(Content.t("skill_up", [Content.t("skill_" + skill)]))
	_apply()


func _apply() -> void:
	var steel := _slow if ability == &"steel" else 0.0
	_player.run_cost = lerpf(1.0, RUN_COST_LEAST, share(&"stamina")) * (1.0 - steel)
	_player.strength = lerpf(1.0, STRENGTH_MOST, share(&"strength")) * lerpf(1.0, STEEL_STRENGTH, steel)
	_player.braced = steel
	_player.spread = lerpf(1.0, SPREAD_LEAST, share(&"shooting"))


## Something done well: 1 is all of the slow seconds.
func played_well(amount: float) -> void:
	focus = clampf(focus + amount, 0.0, 1.0)


# --- Growing by doing ----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	if _player.vehicle:
		_drive(delta)
		return
	_let_go_of_wheel()
	if _player.swimming and speed > 0.5:
		practise(&"stamina", delta * (1.0 if speed > _player.SWIM_SPEED + 0.3 else 0.4))
	elif speed > _player.WALK_SPEED + 1.0 and _player.is_on_floor():
		practise(&"stamina", delta)


func _let_go_of_wheel() -> void:
	if is_instance_valid(_driven) and "skill" in _driven:
		_driven.skill = 1.0
	_driven = null


func _drive(delta: float) -> void:
	var car: Node3D = _player.vehicle
	var fast: float = absf(car.speed)
	var skill := &"flying" if car.def.get("air", false) else &"driving"
	if car != _driven:
		_let_go_of_wheel()
		_driven = car
	if "skill" in car:
		car.skill = lerpf(1.0, GRIP_MOST, share(skill))
	if fast > 8.0:
		practise(skill, delta * 0.35)
	if car.health < _car_health - 0.5 or fast < 14.0:
		_clean = 0.0
	else:
		_clean += delta
		if _clean > 4.0:
			played_well(delta / 45.0)
	_car_health = car.health


# --- Slow ----------------------------------------------------------------------------------

func can_focus() -> bool:
	return slowed or (focus >= FOCUS_FROM and not _player.thrown)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ability") and can_focus() and not (_player.phone and _player.phone.has_the_pad()):
		slow(not slowed)


func slow(on: bool) -> void:
	slowed = on and focus > 0.0
	_shown = 1.5


## (The clock on the wall: `delta` is the game's, and that is what is slowed.)
func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.05)
	if slowed:
		focus = maxf(0.0, focus - real / (FOCUS_SECONDS * lerpf(1.0, 1.5, share(&"driving" if _player.vehicle else &"shooting"))))
		if focus == 0.0 or GameState.health <= 0.0:
			slow(false)
		_shown = 1.5
	else:
		focus = minf(1.0, focus + real * FOCUS_BY_ITSELF)
	if _slow != (1.0 if slowed else 0.0):
		_slow = move_toward(_slow, 1.0 if slowed else 0.0, real * EASE)
		if ability == &"steel":
			_world.day_night.environment.adjustment_saturation = lerpf(1.12, STEEL_WARMTH, _slow)
			_apply()
		else:
			Engine.time_scale = lerpf(1.0, SLOW, _slow)
			AudioServer.playback_speed_scale = lerpf(1.0, 0.7, _slow)
			_world.day_night.environment.adjustment_saturation = lerpf(1.12, 0.62, _slow)
	_shown -= real
	var short := _breath_left() < 1.0
	if _shown > -1.0 or short or _short:  # (and once more when it is all back, or its line stays)
		_hud.queue_redraw()
	_short = short


## Somebody else's seconds from here on, the last one's put out at once.
func take_up(p_ability: StringName) -> void:
	slowed = false
	if _slow > 0.0:
		_slow = 0.0
		if ability != &"steel":
			Engine.time_scale = 1.0
			AudioServer.playback_speed_scale = 1.0
		_world.day_night.environment.adjustment_saturation = 1.12
	ability = p_ability


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	AudioServer.playback_speed_scale = 1.0


## 0 to 1.
func _breath_left() -> float:
	var diving: Node = _world.systems.get("diving")
	return diving.breath_left() if diving else 1.0


## A soft dark round the edges while it is slow; what is left of it, and of your breath, as a
## thin line at the foot of the screen. Nothing at all the rest of the time.
func _draw_hud() -> void:
	var size := _hud.size
	if _slow > 0.0:
		for i in 6:
			var edge := Color(0.36, 0.12, 0.02) if ability == &"steel" else Color(0.02, 0.05, 0.12)
			_hud.draw_rect(Rect2(Vector2.ZERO, size).grow(-i * size.y * 0.018 - 8.0), Color(edge, 0.07 * _slow * (6 - i) / 3.0), false, size.y * 0.036)
	var lines := []
	if _shown > 0.0:
		lines.append([focus, Color(1.0, 0.82, 0.42), clampf(_shown, 0.0, 1.0)])
	if _breath_left() < 1.0:
		lines.append([_breath_left(), Color(0.55, 0.85, 1.0) if _breath_left() > 0.25 else Color(1.0, 0.45, 0.4), 1.0])
	var middle: Vector2 = _world.hud.foot(20.0)
	var y := middle.y
	for line: Array in lines:
		var width := minf(size.x * 0.3, 260.0)
		var from := Vector2(middle.x - width * 0.5, y)
		_hud.draw_line(from, from + Vector2(width, 0), Color(0.04, 0.06, 0.08, 0.5 * line[2]), 5.0, true)
		_hud.draw_line(from, from + Vector2(width * line[0], 0), Color(line[1], 0.95 * line[2]), 3.0, true)
		y -= 9.0


func save() -> Dictionary:
	var kept := {"focus": snappedf(focus, 0.01)}
	for skill in ALL:
		if practice[skill] > 0.0:
			kept[String(skill)] = snappedf(practice[skill], 0.1)
	return kept


func restore(data: Dictionary) -> void:
	slow(false)
	focus = clampf(float(data.get("focus", 0.5)), 0.0, 1.0)
	for skill in ALL:
		practice[skill] = maxf(0.0, float(data.get(String(skill), 0.0)))
	_apply()
