extends Node3D
## The ranger's hut (region "world.yards" "ranger"): a log cabin beside a country road with a
## deep porch, a ranger at the counter on it, and on the wall behind them what you brought
## down (core/hunting.gd). They say what there is to settle, one thing at a time: Q for the
## next, E does it. A fine comes before anything else.

const Yard := preload("res://core/yard.gd")
const Shapes := preload("res://core/shapes.gd")
const PersonScript := preload("res://core/person.gd")
const AnimalBody := preload("res://core/animal_body.gd")
const Around := preload("res://core/around.gd")

const YARD := "ranger"
const LOOK := 0.25
const GREETS := 3.6
const LOOKS_LIKE := {"shirt": "olive", "pants": "dark", "cap": "olive"}
## Half as wide as the cabin, how deep it and its porch are, how high its walls (m).
const WIDE := 4.6
const DEEP := 4.4
const PORCH := 3.6
const HIGH := 3.0
const LOG := 0.30
## Where on the front wall heads hang and where small ones stand: across and up (m).
const HEADS := [Vector2(-0.2, 2.15), Vector2(1.7, 2.15), Vector2(3.4, 2.15)]
const SHELF := [Vector2(-0.6, 1.24), Vector2(0.35, 1.24), Vector2(1.3, 1.24)]


class Counter extends Node3D:
	var hut: Node

	func _ready() -> void:
		add_to_group("interactable")

	func can_interact(player: Node) -> bool:
		return player.vehicle == null and hut.open()

	func has_tag(tag: String) -> bool:
		return tag == "vendor"

	func interact(_player: Node) -> void:
		hut.deal()

	func cycle() -> void:
		hut.next()


var world: Node
var hunting: Node
var yard: Yard
var ranger: Node3D
var counter: Counter
## What is on the wall: a kind of animal -> its body there.
var trophies: Dictionary = {}
var _post := Vector3.ZERO
var _at := 0
var _greeted := false
var _look := 0.0
var _front := 0.0
var _unmade: Array[AnimalBody] = []


func setup(p_world: Node, p_hunting: Node) -> void:
	world = p_world
	hunting = p_hunting
	var gen: RefCounted = world.world_gen
	if gen == null or gen.roads == null or not gen.roads.yards.has(YARD):
		return
	yard = Yard.new()
	yard.name = "RangerHut"
	yard.setup(gen.roads.yards[YARD], Vector2(-7.0, 7.0), gen, false)
	add_child(yard)
	_build()
	_post = yard.to_global(Vector3(2.2, Yard.UP + 0.12, _front + 1.0))
	counter = Counter.new()
	counter.hut = self
	yard.add_child(counter)
	counter.position = Vector3(2.2, 1.0, _front + 2.0)
	_send_someone()
	world.landmarks.append({"name": "RANGER", "role": "ranger", "pos": yard.to_global(Vector3(2.2, Yard.UP, _front + 4.4)), "yaw": yard.rotation.y})


func _build() -> void:
	var wood := Color("7a5537")
	var dark := Color("4d3524")
	var back := -yard.half.y + 2.0
	_front = back + DEEP
	var up := Yard.UP
	yard.solid(Vector3(WIDE * 2.0, HIGH, DEEP), Vector3(0, up + HIGH * 0.5, back + DEEP * 0.5))
	yard.block(Vector3(WIDE * 2.0 - 0.2, HIGH, DEEP - 0.2), Vector3(0, up + HIGH * 0.5, back + DEEP * 0.5), dark, "wood")
	# Logs, their ends crossed at the corners.
	for k in 10:
		var y := up + LOG * (k + 0.5)
		var tint := wood.lightened(0.05 * ((k * 7) % 4)).darkened(0.04 * ((k * 5) % 3))
		for z: float in [back, _front]:
			yard.pole(Vector3(-WIDE - 0.35, y, z), Vector3(WIDE + 0.35, y, z), LOG, tint, "wood")
		for x: float in [-WIDE, WIDE]:
			yard.pole(Vector3(x, y + LOG * 0.5, back - 0.35), Vector3(x, y + LOG * 0.5, _front + 0.35), LOG, tint.darkened(0.06), "wood")
	# The porch: boards, posts, and one roof over it all.
	var middle := _front + PORCH * 0.5
	for k in 9:
		yard.block(Vector3(WIDE * 2.0 + 0.6, 0.1, PORCH / 9.0 - 0.02), Vector3(0, up + 0.07, _front + (k + 0.5) * PORCH / 9.0), Color("9a7a55").darkened(0.05 * (k % 3)), "wood")
	yard.solid(Vector3(WIDE * 2.0 + 0.6, 0.12, PORCH), Vector3(0, up + 0.06, middle))
	for x: float in [-WIDE - 0.1, -1.4, WIDE + 0.1]:
		yard.pole(Vector3(x, up, _front + PORCH - 0.2), Vector3(x, up + 2.75, _front + PORCH - 0.2), 0.2, wood, "wood")
	yard.pole(Vector3(-WIDE - 0.4, up + 2.78, _front + PORCH - 0.2), Vector3(WIDE + 0.4, up + 2.78, _front + PORCH - 0.2), 0.22, wood, "wood")
	# (From the side: behind, the ridge, in front.)
	var rear := Vector3(0, up + HIGH - 0.1, back - 0.8)
	var ridge := Vector3(0, up + HIGH + 1.75, back + DEEP * 0.55)
	var eave := Vector3(0, up + 2.86, _front + PORCH + 0.5)
	var thick := Vector3.UP * 0.16
	for slope: Array in [[ridge, eave], [rear, ridge]]:
		var roof: Array[PackedVector3Array] = []
		for x: float in [-WIDE - 0.9, WIDE + 0.9]:
			var over := Vector3.RIGHT * x
			roof.append(PackedVector3Array([slope[0] + thick + over, slope[1] + thick + over, slope[1] + over, slope[0] + over]))
		yard.batch.put(Shapes.loft(roof), Transform3D(), Color("56634a"), "wood")
	# Boards from the top log to the roof, all round.
	var wall_top := up + HIGH
	var at_back := lerpf(rear.y, ridge.y, (back - rear.z) / (ridge.z - rear.z))
	var at_front := lerpf(ridge.y, eave.y, (_front - ridge.z) / (eave.z - ridge.z))
	var boards := wood.darkened(0.12)
	yard.block(Vector3(WIDE * 2.0, at_back - wall_top, 0.12), Vector3(0, (at_back + wall_top) * 0.5, back), boards, "wood")
	yard.block(Vector3(WIDE * 2.0, at_front - wall_top, 0.12), Vector3(0, (at_front + wall_top) * 0.5, _front), boards, "wood")
	for x: float in [-WIDE, WIDE]:
		var gable: Array[PackedVector3Array] = []
		for side: float in [-0.06, 0.06]:
			gable.append(PackedVector3Array([Vector3(x + side, wall_top, back), Vector3(x + side, at_back, back), Vector3(x + side, ridge.y, ridge.z), Vector3(x + side, at_front, _front), Vector3(x + side, wall_top, _front)]))
		yard.batch.put(Shapes.loft(gable), Transform3D(), boards, "wood")
	yard.pole(Vector3(-2.6, up + HIGH, back + 1.2), Vector3(-2.6, up + HIGH + 2.4, back + 1.2), 0.6, Color("8c8579"), "concrete")
	# Its door and windows.
	yard.rounded(Vector3(1.0, 2.1, 0.12), 0.03, Vector3(-3.2, up + 1.15, _front + 0.17), Color("2f5a4c"), "wood")
	for spot: Array in [[Vector3(-1.75, up + 1.6, _front + 0.13), 0.0], [Vector3(-WIDE - 0.13, up + 1.6, back + 2.2), PI * 0.5], [Vector3(WIDE + 0.13, up + 1.6, back + 2.2), PI * 0.5]]:
		yard.rounded(Vector3(1.1, 1.0, 0.1), 0.03, spot[0], Color("d9ceb4"), "wood", spot[1])
		yard.batch.put(Shapes.rounded_box(Vector3(0.94, 0.84, 0.13), 0.02), Transform3D(Basis(Vector3.UP, spot[1]), spot[0]), Color("4f6f86"), "window", Yard.MeshBatcher.MAIN, Color(1.0, 0.76, 0.42))
	# The counter, the shelf for small ones, a lamp over them.
	yard.rounded(Vector3(2.6, 0.86, 0.5), 0.05, Vector3(2.2, up + 0.55, _front + 2.0), wood.lightened(0.12), "wood")
	yard.rounded(Vector3(2.9, 0.08, 0.72), 0.03, Vector3(2.2, up + 1.02, _front + 2.0), Color("a98458"), "wood")
	yard.solid(Vector3(2.7, 1.05, 0.6), Vector3(2.2, up + 0.53, _front + 2.0))
	yard.rounded(Vector3(2.9, 0.05, 0.34), 0.02, Vector3(0.35, up + 1.2, _front + 0.32), Color("a98458"), "wood")
	yard.batch.put(Shapes.rounded_box(Vector3(0.5, 0.1, 0.5), 0.04), Transform3D(Basis.IDENTITY, Vector3(3.0, up + 2.72, _front + 1.7)), Color("f6e7bd"), "light", Yard.MeshBatcher.MAIN, Color(1.6, 1.25, 0.7))
	# Its name along the eave, and what everybody is told at the gate.
	yard.block(Vector3(3.4, 0.55, 0.07), Vector3(0, up + 3.25, _front + PORCH + 0.42), Color("3f4a2c"), "wood")
	yard.words("RANGER STATION", Vector3(0, up + 3.25, _front + PORCH + 0.47), 0.34, Color("efe3c4"))
	var board := Vector3(1.2, 0, yard.half.y - 1.2)
	for side: float in [-1.0, 1.0]:
		yard.pole(board + Vector3(side, 0, 0), board + Vector3(side, 1.9, 0), 0.12, wood, "wood")
	yard.slab(Vector3(2.2, 1.0, 0.08), board + Vector3(0, 1.4, 0), Color("3f4a2c"), "wood")
	yard.words("NO LICENCE, NO HUNT", board + Vector3(0, 1.58, 0.05), 0.15, Color("efe3c4"))
	yard.words("PICTURES ARE FREE", board + Vector3(0, 1.26, 0.05), 0.15, Color("d8c890"))
	# Firewood under the side eave.
	for k in 15:
		var row := k / 6
		yard.pole(Vector3(WIDE + 0.45, up + 0.13 + row * 0.22, back + 0.6 + (k % 6) * 0.25 + row * 0.12), Vector3(WIDE + 1.15, up + 0.13 + row * 0.22, back + 0.6 + (k % 6) * 0.25 + row * 0.12), 0.23, Color("b08a5c").darkened(0.06 * (k % 4)), "wood")
	yard.finish()


## A ranger at the counter: the first, or another when that one is no more.
func _send_someone() -> void:
	ranger = PersonScript.new()
	ranger.setup(&"guard", world.region.get("city", {}), Vector2i.ZERO, 0, 1, LOOKS_LIKE)
	add_child(ranger)
	_stand_there()


func _stand_there() -> void:
	ranger.go("stand")
	ranger.set_process(false)
	ranger.visible = true
	ranger.global_position = _post
	ranger.rotation.y = yard.rotation.y + PI
	ranger._body.set_pose("stand")


## Is somebody at the counter?
func open() -> bool:
	return is_instance_valid(ranger) and ranger.state == "stand"


## Would the ranger hear something there, that carries `far` (m)?
func heard_from(at: Vector3, far: float) -> bool:
	return yard != null and open() and yard.global_position.distance_to(at) < far


# --- Trade -----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	for body: AnimalBody in _unmade:
		body.act(&"stand", 0.0, delta, false)
	if not _unmade.is_empty() and _unmade[0].skin_node.mesh:
		_finish(_unmade.pop_front())
	_look -= delta
	if _look > 0.0 or yard == null:
		return
	_look = LOOK
	var player: Node3D = world.player
	var far: float = player.global_position.distance_to(counter.global_position)
	if far > 90.0:
		return
	if not open():
		_see_to_the_counter()
		return
	if far < 12.0:
		ranger._face((player.global_position - ranger.global_position) * Vector3(1, 0, 1))
	if far < GREETS and not _greeted and player.vehicle == null:
		_greeted = true
		_at = 0
		offer()
	elif far > 7.0:
		_greeted = false


func _see_to_the_counter() -> void:
	var post_seen: bool = Around.in_view(world, _post + Vector3.UP, 90.0)
	if not is_instance_valid(ranger):
		if not post_seen:
			_send_someone()
	elif ranger.state == "walk" and not post_seen and not Around.in_view(world, ranger.global_position + Vector3.UP, 90.0):
		_stand_there()


func current() -> Array:
	var all: Array[Array] = hunting.offers()
	return all[_at % all.size()]


func offer() -> void:
	var what := current()
	match what[0]:
		"tip":
			_say(_tip())
		"licence":
			_say(Content.t("ranger_licence", [hunting.LICENCE_DAYS, GameState.format_money(what[1])]))
		"bag":
			_say(Content.t("ranger_bag", [hunting.bag.size(), GameState.format_money(what[1])]))
		_:
			_say(Content.t("ranger_" + String(what[0]), [GameState.format_money(what[1])]))


func next() -> void:
	_at += 1
	offer()


func deal() -> void:
	var what: String = current()[0]
	if what == "tip":
		next()
		return
	if not hunting.deal(what):
		_say(Content.t("vendor_short"))
		return
	_at = 0
	Audio.play_at("sounds/cash.wav", counter.global_position, -8.0)
	_say(Content.t("ranger_done_" + what))


func _say(text: String) -> void:
	GameState.say(Content.t("ranger"), text)


## Something worth knowing today: what is in season, and the wind.
func _tip() -> String:
	var now := PackedStringArray()
	for def: Dictionary in Content.kinds("animals").values():
		if hunting.in_season(def):
			now.append(Content.display_name(def).to_lower())
	return Content.t("ranger_tip", [", ".join(now)]) + " " + hunting.wind_text()


# --- On the wall -----------------------------------------------------------------------------

## One of each kind you have brought down and that is worth a nail: the large ones' heads on
## a board, the small ones whole on the shelf.
func hang_trophies() -> void:
	if yard == null:
		return
	for kind: String in trophies.keys():
		if int(hunting.book.get(kind, {}).get("shot", 0)) == 0:
			_unmade.erase(trophies[kind])
			trophies[kind].get_parent().queue_free()
			trophies.erase(kind)
	for def: Dictionary in Content.kinds("animals").values():
		var kind: String = def["id"]
		var how: String = def.get("hunt", {}).get("trophy", "")
		if how == "" or trophies.has(kind) or int(hunting.book.get(kind, {}).get("shot", 0)) == 0:
			continue
		var places: Array = HEADS if how == "head" else SHELF
		var nth: int = trophies.keys().filter(func(id: String) -> bool: return Content.kinds("animals")[id]["hunt"]["trophy"] == how).size()
		if nth < places.size():
			trophies[kind] = _hang(def, how, places[nth])


func _hang(def: Dictionary, how: String, place: Vector2) -> AnimalBody:
	var spot := Node3D.new()
	yard.add_child(spot)
	spot.position = Vector3(place.x, Yard.UP + place.y, _front + (0.2 if how == "head" else 0.34))
	var body := AnimalBody.new()
	body.setup(def, true, 0, 26.0)
	body.set_meta(&"how", how)
	spot.add_child(body)
	if how == "head":
		var board := MeshInstance3D.new()
		board.mesh = _board()
		board.visibility_range_end = 26.0
		board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spot.add_child(board)
		body.rotation.y = PI
		body.scale = Vector3.ONE * 0.92
	else:
		body.rotation.y = PI * 0.5
		body.scale = Vector3.ONE * minf(1.0, 0.8 / body.shape.length)
	_unmade.append(body)
	return body


func _finish(body: AnimalBody) -> void:
	if body.get_meta(&"how") == "head":
		body.mount()
	body.skin_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A shield of dark wood.
static func _board() -> Mesh:
	var batch := Yard.MeshBatcher.new()
	var rings: Array[PackedVector3Array] = []
	for z: float in [0.0, 0.035]:
		var ring := PackedVector3Array()
		for k in 20:
			var a := TAU * k / 20.0
			ring.append(Vector3(cos(a) * 0.23, sin(a) * 0.3 - (0.06 if sin(a) < 0.0 else 0.0) * absf(sin(a)), z))
		rings.append(ring)
	batch.put(Shapes.loft(rings), Transform3D(), Color("4a2f1e"), "wood")
	return batch.build().mesh
