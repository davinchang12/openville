extends "res://core/pastime.gd"
## Arm wrestling: best of three. A needle runs to and fro; pressed while it is in the good
## stretch, you push, and the better you hit it the more. Pressed outside it you only tire.
## They push all the time, and now and then with all they have: then the stretch narrows.
## Strength (core/skills.gd) counts for something, and grows by it.

const TABLE := 0.98
const WINS := 2
## The arm goes over at 1 (yours) or -1 (theirs).
const DOWN := 1.0
const SWINGS := 1.35  # needle, there and back a second
const PUSH := 0.21
const MISS := -0.05

var arm := 0.0
var won := [0, 0]

var _time := 0.0
var _surge := 0.0
var _next_surge := 2.5
var _wait := 1.2
var _fists: Node3D
var _spent := 0.0


func build() -> void:
	var batch := MeshBatcher.new()
	# A barrel for a table, two elbow pads on it.
	var rings: Array[PackedVector3Array] = []
	for level: Array in [[0.0, 0.27], [0.18, 0.315], [0.46, 0.34], [0.75, 0.315], [0.93, 0.27]]:
		var ring := PackedVector3Array()
		for k in 20:
			ring.append(Vector3(cos(TAU * k / 20.0) * level[1], sin(TAU * k / 20.0) * level[1], level[0]))
		rings.append(ring)
	var up := Basis(Vector3.RIGHT, -PI * 0.5)
	batch.put(Shapes.loft(rings), Transform3D(up, Vector3.ZERO), Color("7a5333"), "wood")
	for level: Array in [[0.16, 0.318], [0.76, 0.318]]:
		batch.put(disc(level[1], 0.05, 24), Transform3D(up, Vector3(0, level[0], 0)), Color("4b5054"), "metal")
	batch.put(disc(0.46, 0.05, 28), Transform3D(up, Vector3(0, TABLE - 0.03, 0)), Color("9a6d44"), "wood")
	for side: float in [-1.0, 1.0]:
		batch.put(Shapes.rounded_box(Vector3(0.17, 0.03, 0.17), 0.014), Transform3D(Basis.IDENTITY, Vector3(0.1 * side, TABLE + 0.01, 0.2 * side)), Color("a83c32"), "cloth")
	show_batch(batch)
	solid(Vector3(0.8, 1.0, 0.8), Vector3(0, 0.5, 0))
	batch = MeshBatcher.new()
	# The two forearms with the hands clasped, their elbows on the table.
	for side: float in [-1.0, 1.0]:
		var skin := Color("a8703f") if side > 0.0 else Color("c98f62")
		var arm_rings: Array[PackedVector3Array] = []
		for level: Array in [[0.0, 0.045], [0.1, 0.052], [0.22, 0.036], [0.27, 0.04], [0.33, 0.036], [0.36, 0.02]]:
			var ring := PackedVector3Array()
			for k in 12:
				ring.append(Vector3(cos(TAU * k / 12.0) * level[1], sin(TAU * k / 12.0) * level[1], level[0]))
			arm_rings.append(ring)
		var foot := Vector3(0.0, 0.03, 0.17 * side)
		var to := (Vector3(0, 0.33, 0.012 * side) - foot).normalized()
		batch.put(Shapes.loft(arm_rings), Transform3D(Basis(Vector3.RIGHT, to.cross(Vector3.RIGHT), to).orthonormalized(), foot), skin, "skin")
	_fists = loose(batch)
	_fists.position = Vector3(0, TABLE, 0)


func start() -> void:
	won = [0, 0]
	stand_at(Vector3(-0.06, 0, 0.72))
	place_rival(Vector3(0.06, 0, -0.72), PI)
	_fists.visible = true
	_round()


func clear() -> void:
	_fists.visible = false


func _round() -> void:
	arm = 0.0
	_wait = 1.4
	_surge = 0.0
	_next_surge = 2.4
	_spent = 0.0
	_show()


func _needle() -> float:
	return 0.5 + 0.5 * sin(_time * TAU * SWINGS * 0.5)


## Half the width of the stretch that is good.
func _good() -> float:
	return 0.09 if _surge > 0.0 else 0.15


func step(delta: float) -> void:
	_time += delta
	film(Vector3(0.95, 1.62, 0.62), Vector3(0, 1.12, -0.1), 46.0)
	_fists.rotation.z = -arm * 1.25
	if _wait > 0.0:
		_wait -= delta
		board.meter = -1.0
		if _wait <= 0.0:
			board.say(Content.t("race_go"), Style.MONEY)
		return
	board.meter = _needle()
	board.sweet = Vector2(0.5 - _good(), 0.5 + _good())
	_next_surge -= delta
	if _next_surge <= 0.0:
		_surge = 0.9
		_next_surge = dice.randf_range(2.4, 4.0)
		board.say(Content.t("arms_surge"), Style.LOSS)
	_surge = maxf(0.0, _surge - delta)
	# (Who has pushed for a while has less left: neither can sit it out.)
	_spent += delta
	arm -= lerpf(0.10, 0.30, skill()) * (2.0 if _surge > 0.0 else 1.0) * maxf(0.55, 1.0 - _spent * 0.018) * delta
	if pressed:
		var off := absf(_needle() - 0.5) / _good()
		var strong: float = 1.0 + 0.45 * world.systems["skills"].share(&"strength")
		arm += PUSH * strong * (1.0 - 0.45 * off) if off <= 1.0 else MISS
		if off <= 1.0:
			sound("sounds/swing.wav", Vector3(0, TABLE, 0), -10.0, 0.7)
			world.player.did.emit(&"strength", 0.25)
	arm = clampf(arm, -DOWN, DOWN)
	if absf(arm) >= DOWN:
		_fists.rotation.z = -arm * 1.35
		sound("sounds/thud.wav", Vector3(0, TABLE, 0), 0.0)
		won[0 if arm > 0.0 else 1] += 1
		if won[0] >= WINS or won[1] >= WINS:
			_show()
			board.meter = -1.0
			over.emit(1 if won[0] >= WINS else -1)
		else:
			board.say(Content.t("arms_yours" if arm > 0.0 else "arms_theirs"))
			_round()


func _show() -> void:
	board.lines = [[Content.t("game_you"), str(won[0])], [rival.display_name() if rival else "", str(won[1])]]
