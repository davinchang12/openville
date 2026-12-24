extends Node3D
## The pastimes: darts, hoops, arm wrestling, fishing, golf (content/regions/<region>/
## pastimes/). Each has its place, its hours and somebody who is there then and plays by the
## same rules as you, well or not so well. Talk to them, say what you play for, and it is on:
## the rules are a script of their own (core/pastime.gd), this one brings the two of you
## together, takes the stakes, and keeps who has won what and how often.

const Pastime := preload("res://core/pastime.gd")
const CastMember := preload("res://core/cast_member.gd")
const Places := preload("res://core/places.gd")
const HandProps := preload("res://core/hand_props.gd")
const Board := preload("res://core/score_board.gd")
const Style := preload("res://core/ui_style.gd")

const RULES := {
	"darts": preload("res://core/pastime_darts.gd"),
	"hoops": preload("res://core/pastime_hoops.gd"),
	"arms": preload("res://core/pastime_arms.gd"),
	"fishing": preload("res://core/pastime_fishing.gd"),
	"golf": preload("res://core/pastime_golf.gd"),
}

signal changed
signal ended(id: String, result: int)

## They are there while you are this near (m), and gone home when you are this far.
const COMES := 95.0
const GOES := 130.0
const LOOK_EVERY := 0.5
## After the last throw the end is looked at for so long (s).
const LINGERS := 1.8

var world: Node
## The one that is on, or null.
var game: Pastime
var stake := 0
## pastime id -> {"played", "won", "best"}, and the heaviest of each fish: id -> kg.
var records := {}
var caught := {}

var _games := {}  # id -> Pastime, standing at its place
var _people := {}  # id -> CastMember, while they are there
var _camera: Camera3D
var _look := 0.0
var _result := 0
var _after := -1.0
var _on_for := 0.0


func setup(p_world: Node) -> void:
	world = p_world
	_camera = Camera3D.new()
	add_child(_camera)
	for one: Dictionary in all():
		var at := Places.find(world, one["at"])
		if not Places.known(at):
			continue
		var made: Pastime = RULES[one["rules"]].new()
		made.name = String(one["id"]).get_slice(".", 1).to_pascal_case()
		made.world = world
		made.def = one
		add_child(made)
		made.global_transform = at
		made.build()
		made.over.connect(_over)
		made.told.connect(_told)
		_games[one["id"]] = made
	world.player.movers.append(self)
	GameState.taken_out.connect(func(_how: String) -> void: _stop())
	world.touch.buttons.append({"action": "attack", "icon": "use", "at": Vector2(-70, -110), "size": 84.0, "hold": true, "rank": 0, "when": func() -> bool: return game != null})
	world.touch.buttons.append({"action": "interact", "icon": "leave", "at": Vector2(-168, -60), "size": 52.0, "rank": 1, "when": func() -> bool: return game != null})


func save() -> Dictionary:
	return {"records": records.duplicate(true), "caught": caught.duplicate()} if not records.is_empty() or not caught.is_empty() else {}


func restore(data: Dictionary) -> void:
	_stop()
	records = (data.get("records", {}) as Dictionary).duplicate(true)
	caught = (data.get("caught", {}) as Dictionary).duplicate()
	changed.emit()


func may_save() -> bool:
	return game == null


# --- Which there are ------------------------------------------------------------------------

func all() -> Array:
	var out := Content.kinds("pastimes").values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("order", 99)) < int(b.get("order", 99)))
	return out


func is_on(one: Dictionary) -> bool:
	return not one.has("hours") or world.shop_open(one["hours"], world.day_night.time_of_day)


## Where one is played, by its id (null: not in this world).
func table(id: String) -> Pastime:
	return _games.get(id)


func signs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in _games:
		if is_on(_games[id].def):
			out.append({"sign": &"game", "at": _games[id].global_position, "pin": &""})
	return out


func tally() -> Array[Dictionary]:
	var won := 0
	var fish := {}
	for one: Dictionary in all():
		won += int(int(records.get(one["id"], {}).get("won", 0)) > 0)
		for kind: Dictionary in one.get("fish", []):
			fish[kind["id"]] = true
	return [
		{"name": "tally_pastimes", "sign": &"game", "done": won, "of": all().size(), "weight": 5.0},
		{"name": "tally_fish", "sign": &"game", "done": caught.size(), "of": fish.size(), "weight": 3.0},
	]


# --- Who is there ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_look -= delta
	if _look > 0.0 or game != null:
		return
	_look = LOOK_EVERY
	var you: Vector3 = world.player.global_position
	for id: String in _games:
		var here: Pastime = _games[id]
		var far := Places.flat(here.global_position, you)
		var wanted: bool = is_on(here.def) and far < (GOES if _people.has(id) else COMES)
		if wanted and not _people.has(id):
			_come(id)
		elif not wanted and _people.has(id):
			_go(id)
		elif wanted:
			var them: CastMember = _people[id]
			them.ready_to_talk = world.wanted.stars == 0 and world.systems["missions"].run == null and world.systems["races"].state == 0
			if them.down() and far > 60.0:
				_go(id)


func _come(id: String) -> void:
	var here: Pastime = _games[id]
	var them := CastMember.new()
	world.npc_root.add_child(them)
	them.cast_as("rival_" + id.get_slice(".", 1), here.def["rival"])
	var waits: Array = here.def.get("waits", [1.2, 0.5])
	them.place(here.global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(float(waits[0]), 0, float(waits[1]))))
	them.spoken_to.connect(_ask.bind(id))
	_people[id] = them
	here.rival = them


func _go(id: String) -> void:
	if is_instance_valid(_people[id]):
		_people[id].queue_free()
	_people.erase(id)
	_games[id].rival = null


# --- Stakes ---------------------------------------------------------------------------------

func _ask(id: String) -> void:
	var one: Dictionary = _games[id].def
	var said := Content.words(one["about"])
	var record: Dictionary = records.get(id, {})
	if int(record.get("played", 0)) > 0:
		said += "  " + Content.t("game_record", [int(record.get("won", 0)), int(record["played"])])
	var options: Array = []
	for sum: int in one["stakes"]:
		options.append({"text": {"en": Content.t("game_for", [GameState.format_money(sum)])}})
	options.append({"text": {"en": Content.t("game_no")}})
	world.systems["missions"].card.ask(Content.words(one["name"]) + "\n" + said, options, func(k: int) -> void:
		if k < one["stakes"].size():
			begin(id, int(one["stakes"][k])))


func begin(id: String, p_stake: int) -> bool:
	if game != null or not _games.has(id):
		return false
	if not GameState.try_spend(p_stake):
		GameState.notify(Content.t("game_no_money"))
		return false
	if not _people.has(id):
		_come(id)
	stake = p_stake
	game = _games[id]
	_after = -1.0
	_on_for = 0.0
	var player: Node3D = world.player
	if player.vehicle:
		player.exit_vehicle()
	player.get_up()
	player.gunplay.draw(-1)
	_people[id].ready_to_talk = false
	world.systems["missions"].card.blink()
	_camera.far = world.camera_rig.far_distance
	_camera.make_current()
	game.board = Board.of(world)
	game.dice.seed = hash([id, int(records.get(id, {}).get("played", 0))])
	game.begin(_camera)
	GameState.say(_people[id].display_name(), Content.words(game.def["how"]))
	changed.emit()
	return true


## While it is on you stand where the game has you (`player.movers`).
func move_player(player: Node3D, delta: float) -> bool:
	if game == null:
		return false
	player.velocity = Vector3.ZERO
	player.global_position = game.stand.origin
	player.set_facing(game.stand.basis.get_euler().y)
	player.body().animate(0.0, delta)
	return true


func _physics_process(delta: float) -> void:
	if game == null:
		return
	_on_for += delta
	if _after >= 0.0:
		_after -= delta
		if _after < 0.0:
			_pay()
		return
	if not is_instance_valid(game.rival) or game.rival.down():
		_stop()
		return
	if _on_for > 0.6 and Input.is_action_just_pressed("interact") and not world.systems["missions"].card.asking():
		world.systems["missions"].card.ask(Content.t("game_give_up"), [{"text": {"en": Content.t("game_play_on")}}, {"text": {"en": Content.t("game_give_up_yes")}}], func(k: int) -> void:
			if k == 1 and game != null and _after < 0.0:
				_over(-1))
		return
	game.read()
	game.step(delta)


func _over(result: int) -> void:
	if game == null or _after >= 0.0:
		return
	_result = result
	_after = LINGERS
	game.board.say(Content.t(["game_lost", "game_drawn", "game_won"][result + 1]), Style.WORK if result > 0 else Style.TEXT, true)
	Audio.play_ui("sounds/game_go.wav" if result > 0 else "sounds/game_count.wav", -6.0)


func _pay() -> void:
	var id := String(game.def["id"])
	var record: Dictionary = records.get(id, {"played": 0, "won": 0})
	record["played"] = int(record["played"]) + 1
	record["won"] = int(record["won"]) + int(_result > 0)
	records[id] = record
	var line := Content.t("game_record", [record["won"], record["played"]])
	if _result >= 0:
		GameState.earn(stake * (1 + _result))
	if _result > 0:
		line = GameState.format_money(stake) + "\n" + line
		if game.def.has("skill"):
			world.player.did.emit(StringName(game.def["skill"]), 6.0)
	var title := Content.words(game.def["name"])
	var again := stake
	var result := _result
	_stop()
	var card: Control = world.systems["missions"].card
	if not card.asking():
		card.ask(title + "\n" + Content.t(["game_lost", "game_drawn", "game_won"][result + 1]) + "  " + line, [{"text": {"en": Content.t("game_again")}, "detail": {"en": Content.t("game_for", [GameState.format_money(again)])}}, {"text": {"en": Content.t("game_enough")}}], func(k: int) -> void:
			if k == 0:
				begin(id, again))
	ended.emit(id, result)


## Something came of it that is kept: a fish of a kind, and how heavy.
func _told(what: String, amount: float) -> void:
	if amount > float(caught.get(what, 0.0)):
		caught[what] = snappedf(amount, 0.01)


func _stop() -> void:
	if game == null:
		return
	var was := game
	game = null
	was.clear()
	was.board.clear()
	HandProps.give(world.player.body(), "")
	if is_instance_valid(was.rival):
		HandProps.give(was.rival._body, "")
		was.rival.ready_to_talk = true
	world.camera_rig._camera.make_current()
	world.camera_rig.yaw = world.player.facing()
	world.camera_rig.snap_to_target()
	changed.emit()
