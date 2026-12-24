extends "res://core/pastime.gd"
## Arm wrestling: best of three. A needle runs to and fro; pressed while it is in the good
## stretch, you push, and the better you hit it the more. Pressed outside it you only tire.
## They push all the time, and now and then with all they have: then the stretch narrows.
## Strength (core/skills.gd) counts for something, and grows by it.

const BodyMesh := preload("res://core/body_mesh.gd")

const TABLE := 1.1
const ELBOW := Vector3(0.0, 0.03, 0.27)  # (of yours, on the table)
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
var _uppers: Node3D
var _spent := 0.0


func build() -> void:
	var batch := MeshBatcher.new()
	# A barrel for a table, two elbow pads on it.
	var rings: Array[PackedVector3Array] = []
	for level: Array in [[0.0, 0.27], [0.2, 0.315], [0.52, 0.34], [0.85, 0.315], [1.05, 0.27]]:
		var ring := PackedVector3Array()
		for k in 20:
			ring.append(Vector3(cos(TAU * k / 20.0) * level[1], sin(TAU * k / 20.0) * level[1], level[0]))
		rings.append(ring)
	var up := Basis(Vector3.RIGHT, -PI * 0.5)
	batch.put(Shapes.loft(rings), Transform3D(up, Vector3.ZERO), Color("7a5333"), "wood")
	for level: Array in [[0.18, 0.318], [0.87, 0.318]]:
		batch.put(disc(level[1], 0.05, 24), Transform3D(up, Vector3(0, level[0], 0)), Color("4b5054"), "metal")
	batch.put(disc(0.46, 0.05, 28), Transform3D(up, Vector3(0, TABLE - 0.03, 0)), Color("9a6d44"), "wood")
	for side: float in [-1.0, 1.0]:
		batch.put(Shapes.rounded_box(Vector3(0.17, 0.03, 0.17), 0.014), Transform3D(Basis.IDENTITY, Vector3(0.0, TABLE + 0.01, ELBOW.z * side)), Color("a83c32"), "cloth")
	show_batch(batch)
	solid(Vector3(0.8, TABLE, 0.8), Vector3(0, TABLE * 0.5, 0))


## The two forearms with the hands clasped, their elbows on the table: yours is the one to
## the back (+Z).
func _clasp(skins: Array[Color]) -> Node3D:
	var batch := MeshBatcher.new()
	for k in 2:
		var side := 1.0 - 2.0 * k
		var rings: Array[PackedVector3Array] = []
		for level: Array in [[0.0, 0.046], [0.05, 0.052], [0.12, 0.052], [0.22, 0.04], [0.31, 0.031], [0.37, 0.03], [0.39, 0.02]]:
			var ring := PackedVector3Array()
			for n in 16:
				ring.append(Vector3(cos(TAU * n / 16.0) * level[1], sin(TAU * n / 16.0) * level[1], level[0]))
			rings.append(ring)
		var foot := Vector3(0.0, ELBOW.y, ELBOW.z * side)
		var to := (Vector3(0, 0.33, 0.035 * side) - foot).normalized()
		batch.put(Shapes.loft(rings), Transform3D(Basis(Vector3.RIGHT, to.cross(Vector3.RIGHT), to).orthonormalized(), foot), skins[k], "skin")
		# The palm, four fingers round the back of the other hand, and the thumb over it.
		batch.put(Shapes.rounded_box(Vector3(0.088, 0.1, 0.036), 0.016), Transform3D(Basis(Vector3.RIGHT, 0.12 * side), Vector3(0, 0.375, 0.02 * side)), skins[k], "skin")
		for n in 4:
			batch.put(Shapes.rounded_box(Vector3(0.019, 0.022, 0.062), 0.009), Transform3D(Basis(Vector3.RIGHT, 0.35 * side), Vector3((n - 1.5) * 0.0215, 0.418 + 0.004 * side, -0.012 * side)), skins[k], "skin")
			batch.put(Shapes.rounded_box(Vector3(0.018, 0.046, 0.019), 0.008), Transform3D(Basis(Vector3.RIGHT, -0.12 * side), Vector3((n - 1.5) * 0.0215, 0.394, -0.043 * side)), skins[k], "skin")
		batch.put(Shapes.rounded_box(Vector3(0.022, 0.06, 0.024), 0.01), Transform3D(Basis(Vector3.BACK, 0.5 * side), Vector3(0.05 * side, 0.385, 0.0)), skins[k], "skin")
	var made := loose(batch)
	made.position = Vector3(0, TABLE, 0)
	return made


func start() -> void:
	won = [0, 0]
	stand_at(Vector3(-0.1, 0, 0.56))
	place_rival(Vector3(0.1, 0, -0.56), PI)
	_fists = _clasp([Content.color(world.player.body().skin), Content.color(String(def["rival"]["look"]["skin"]))])
	_fists.visible = true
	_uppers = _upper_arms()
	_uppers.visible = true
	_own_arms(false)
	_round()


func clear() -> void:
	_fists.queue_free()
	_uppers.queue_free()
	_own_arms(true)


## From the shoulders down to the elbows on the table, sleeve and skin. (The bodies' own
## right arms are not made for lying on tables: they are away meanwhile.)
func _upper_arms() -> Node3D:
	var batch := MeshBatcher.new()
	for k in 2:
		var side := 1.0 - 2.0 * k
		var who: Node3D = world.player.body() if k == 0 else rival._body
		var shoulder := Vector3(0.075 * side, 1.4, 0.53 * side)
		var elbow := Vector3(0.0, TABLE + ELBOW.y + 0.01, ELBOW.z * side)
		for part: Array in [[[[0.0, 0.03], [0.015, 0.056], [0.06, 0.066], [0.2, 0.062], [0.24, 0.058]], Content.color(who.shirt), "cloth"], [[[0.2, 0.047], [0.3, 0.046], [0.4, 0.046]], Content.color(who.skin), "skin"]]:
			var rings: Array[PackedVector3Array] = []
			for level: Array in part[0]:
				var ring := PackedVector3Array()
				for n in 14:
					ring.append(Vector3(cos(TAU * n / 14.0) * level[1], sin(TAU * n / 14.0) * level[1], level[0] / 0.4 * shoulder.distance_to(elbow)))
				rings.append(ring)
			var to := (elbow - shoulder).normalized()
			batch.put(Shapes.loft(rings), Transform3D(Basis(Vector3.RIGHT, to.cross(Vector3.RIGHT), to).orthonormalized(), shoulder), part[1], part[2])
	return loose(batch)


func _own_arms(there: bool) -> void:
	for who: Node3D in [world.player.body(), rival._body if rival else null]:
		if who and who._pelvis:
			who._pelvis.set_bone_pose_scale(BodyMesh.ARM_R, Vector3.ONE * (1.0 if there else 0.001))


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
	film(Vector3(1.75, 1.72, 0.4), Vector3(0, 1.36, 0.0), 42.0)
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
