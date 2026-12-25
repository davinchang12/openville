extends Node3D
## Things to find (content/regions/<region>/finds/): sets of small things that lie about the
## districts and the country, each in one place for ever. Some you pick up; the painted ones
## you take a picture of with the phone. Nothing on the map says where they are: near one
## there is a faint chime and a glint in it.
##
## What you have is kept as numbers of each set; the last of one brings what the set is
## worth. Where they are is worked out a few at a time once the world stands, and only those
## near you are there.

const Places := preload("res://core/places.gd")
const MissionThing := preload("res://core/mission_thing.gd")
const Missions := preload("res://core/missions.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Shapes := preload("res://core/shapes.gd")
const Reward := preload("res://core/reward.gd")
const Screen := preload("res://core/screen.gd")

signal changed
signal found_one(set_id: String, which: int)

## There from this near, gone from this far; heard from (m).
const THERE := 90.0
const GONE := 110.0
const HEARD := 20.0
const LOOK_EVERY := 0.4
## A picture of one is one from this near (m).
const PICTURED := 16.0

var world: Node
## set id -> the numbers of those you have
var have := {}

var _spots: Array[Dictionary] = []  # {"set", "nth", "at": Transform3D}
var _to_place: Array[Dictionary] = []
var _near := {}  # index in _spots -> its node
var _look := 0.0
var _chime: AudioStreamPlayer3D
var _glint: MeshInstance3D
var _time := 0.0


func setup(p_world: Node) -> void:
	world = p_world
	for one: Dictionary in all():
		for k in one["places"].size():
			_to_place.append({"set": one["id"], "nth": k, "where": one["places"][k]})
	_chime = AudioStreamPlayer3D.new()
	_chime.stream = Audio.stream("sounds/glint.wav", true)
	_chime.bus = &"Effects"
	_chime.unit_size = 3.0
	_chime.max_distance = HEARD
	_chime.volume_db = -12.0
	add_child(_chime)
	_glint = _star()
	add_child(_glint)
	world.phone.camera.taken.connect(_picture)


func save() -> Dictionary:
	return {"have": have.duplicate(true)} if not have.is_empty() else {}


func restore(data: Dictionary) -> void:
	have = {}
	for id: String in data.get("have", {}):
		have[id] = (data["have"][id] as Array).map(func(k: float) -> int: return int(k))
	for k: int in _near.keys():
		_take_away(k)
	changed.emit()


func all() -> Array:
	var out := Content.kinds("finds").values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["order"]) < int(b["order"]))
	return out


func has(id: String, nth: int) -> bool:
	return have.has(id) and have[id].has(nth)


func count(id: String) -> int:
	return have[id].size() if have.has(id) else 0


func tally() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for one: Dictionary in all():
		out.append({"name": "", "words": one["name"], "sign": &"find", "done": count(one["id"]), "of": one["places"].size(), "weight": 4.0})
	return out


## Where they all are, for whoever looks after them (tests): every one of them placed now.
func places() -> Array[Dictionary]:
	while not _to_place.is_empty():
		_place_next()
	return _spots


func _place_next() -> void:
	var one: Dictionary = _to_place.pop_back()
	var at := Places.find(world, one["where"])
	if Places.known(at):
		_spots.append({"set": one["set"], "nth": one["nth"], "at": at})


func _process(delta: float) -> void:
	_time += delta
	if not _to_place.is_empty():
		_place_next()
	if _glint.visible:
		var beat := pow(maxf(0.0, sin(_time * 2.6)), 6.0)
		_glint.scale = Vector3.ONE * (0.25 + 1.1 * beat)
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK_EVERY
	var you: Vector3 = world.player.global_position
	var nearest := HEARD
	var there := Vector3.INF
	for k in _spots.size():
		var spot := _spots[k]
		var at: Vector3 = spot["at"].origin
		var far := absf(at.x - you.x) + absf(at.z - you.z)
		if far > GONE * 1.5 and not _near.has(k):
			continue
		var metres := at.distance_to(you)
		if _near.has(k):
			if metres > GONE:
				_take_away(k)
		elif metres < THERE and not has(spot["set"], spot["nth"]):
			if not Screen.my_turn():
				_look = 0.0
				continue
			_near[k] = _put(k, spot)
		if _near.has(k) and metres < nearest and not has(spot["set"], spot["nth"]):
			nearest = metres
			there = (_near[k] as Node3D).global_transform * Vector3(0, float(Content.kinds("finds")[spot["set"]].get("glint", 0.25)), 0)
	_glint.visible = there != Vector3.INF
	if _glint.visible:
		_glint.global_position = there
		_chime.global_position = there
	if _glint.visible != _chime.playing:
		_chime.playing = _glint.visible


func _put(k: int, spot: Dictionary) -> Node3D:
	var one: Dictionary = Content.kinds("finds")[spot["set"]]
	var made: Node3D
	if one["take"] == "photo":
		made = _painted(k, int(spot["nth"]))
		made.transform = spot["at"]
	else:
		made = MissionThing.new()
		var turned: Transform3D = spot["at"]
		turned.basis = turned.basis * Basis(Vector3.UP, float(k) * 1.9)
		made.setup(one["model"], turned)
		made.used.connect(func() -> void: _found(k))
	add_child(made)
	return made


func _take_away(k: int) -> void:
	_near[k].queue_free()
	_near.erase(k)


func _found(k: int) -> void:
	var spot := _spots[k]
	var id := String(spot["set"])
	if has(id, spot["nth"]):
		return
	if not have.has(id):
		have[id] = []
	have[id].append(int(spot["nth"]))
	var one: Dictionary = Content.kinds("finds")[id]
	var total: int = one["places"].size()
	Audio.play_ui("sounds/pick_up.wav", -4.0)
	var each := int(one.get("each", 0))
	if each > 0:
		GameState.earn(each)
	GameState.notify(Content.t("found_one", [Content.words(one["name"]), count(id), total]))
	var notes: Array = one.get("notes", [])
	if not notes.is_empty():
		GameState.say(Content.words(one["voice"]), Content.words(notes[(count(id) - 1) % notes.size()]))
	if one["take"] != "photo":
		_take_away(k)
	if count(id) == total:
		world.systems["missions"].card.done(Content.words(one["name"]), Content.t("found_all") + "\n" + Reward.give(world, one["reward"]), "gold")
	_look = 0.0
	found_one.emit(id, int(spot["nth"]))
	changed.emit()


## A picture was taken: whatever painted thing is in it is yours.
func _picture(from: Transform3D, fov: float, aspect: float) -> void:
	for k: int in _near.keys():
		var spot := _spots[k]
		if Content.kinds("finds")[spot["set"]]["take"] == "photo" and not has(spot["set"], spot["nth"]):
			var at: Vector3 = spot["at"] * Vector3(0, 0.8, -0.25)
			if Missions.in_picture(world, {"from": from, "fov": fov, "aspect": aspect}, at, PICTURED):
				_found(k)


# --- How they look --------------------------------------------------------------------------

## The glint: four thin points of light.
static func _star() -> MeshInstance3D:
	var kit := SurfaceTool.new()
	kit.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 4:
		var way := Vector3(cos(PI * 0.5 * k), sin(PI * 0.5 * k), 0)
		var aside := Vector3(-way.y, way.x, 0) * 0.018
		for corner: Array in [[way * 0.3, Color(1, 0.95, 0.7, 0.0)], [aside, Color(1, 0.97, 0.8, 0.95)], [-aside, Color(1, 0.97, 0.8, 0.95)]]:
			kit.set_color(corner[1])
			kit.add_vertex(corner[0])
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	look.billboard_keep_scale = true
	look.vertex_color_use_as_albedo = true
	kit.set_material(look)
	var made := MeshInstance3D.new()
	made.mesh = kit.commit()
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.visible = false
	return made


## A cabinet for the street's cables with a piece on its front: loops and hooks in two
## colours over a third, no two alike.
func _painted(own: int, nth: int) -> Node3D:
	const SPRAYS := ["e8462f", "f3b23b", "2f9c95", "7a5bd0", "e06aa0", "4f8fd8", "8cc257"]
	var dice := RandomNumberGenerator.new()
	dice.seed = 911 + nth * 37
	var batch := MeshBatcher.new()
	var grey := Color("8a8f8c")
	batch.put(Shapes.rounded_box(Vector3(1.5, 1.35, 0.42), 0.04), Transform3D(Basis.IDENTITY, Vector3(0, 0.72, 0)), grey, "metal")
	batch.put(Shapes.rounded_box(Vector3(1.6, 0.09, 0.52), 0.03), Transform3D(Basis.IDENTITY, Vector3(0, 1.43, 0)), grey.darkened(0.2), "metal")
	batch.put(Shapes.rounded_box(Vector3(1.56, 0.12, 0.48), 0.02), Transform3D(Basis.IDENTITY, Vector3(0, 0.06, 0)), Color("5f625f"), "concrete")
	var first := dice.randi() % SPRAYS.size()
	var ground := Color(SPRAYS[first])
	var fill := Color(SPRAYS[(first + 1 + dice.randi() % 3) % SPRAYS.size()])
	var cloud := PackedVector2Array()
	for k in 61:
		var a := TAU * k / 60.0
		cloud.append(Vector2(cos(a) * (0.62 + 0.05 * sin(a * 7.0 + first)), sin(a) * (0.44 + 0.05 * cos(a * 5.0))))
	batch.put(_ribbon(cloud, 0.0, true), _front(0.214), ground, "paint")
	var letters := 3 + dice.randi() % 2
	for k in letters:
		var middle := Vector2(lerpf(-0.42, 0.42, (k + 0.5) / letters), dice.randf_range(-0.05, 0.05))
		var stroke := PackedVector2Array()
		var from := dice.randf() * TAU
		var turns := dice.randf_range(0.7, 1.05) * (1.0 if dice.randf() < 0.5 else -1.0)
		var loops: float = [1.0, 1.5, 2.0][dice.randi() % 3]  # (a bow, a hook, an eight)
		for i in 37:
			var u := i / 36.0
			var a := from + TAU * turns * u
			stroke.append(middle + Vector2(cos(a) * 0.15, sin(a * loops) * 0.26) * (0.75 + 0.35 * sin(u * PI)) + Vector2(0.05 * sin(u * 9.0), 0.0))
		batch.put(_ribbon(stroke, 0.085), _front(0.217 + 0.0015 * k), Color("20222a"), "paint")
		batch.put(_ribbon(stroke, 0.056), _front(0.2225 + 0.0015 * k), fill.lerp(Color.WHITE, 0.12 * k), "paint")
	var made := batch.build("Painted")
	made.visibility_range_end = GONE
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.name = "Painted%d" % own
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.5, 1.45, 0.42)
	shape.shape = box
	shape.position.y = 0.72
	body.add_child(shape)
	made.add_child(body)
	return made


## Its front looks to -Z, to the street.
static func _front(out: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.78, -out))


## A line as wide as this (`filled`: the whole shape it goes round), flat, facing +Z.
static func _ribbon(line: PackedVector2Array, wide: float, filled := false) -> Array:
	var points := PackedVector3Array()
	for k in line.size() - 1:
		var a := line[k]
		var b := line[k + 1]
		if filled:
			points.append_array([Vector3.ZERO, Vector3(b.x, b.y, 0), Vector3(a.x, a.y, 0)])
			continue
		var before := line[maxi(k - 1, 0)]
		var after := line[mini(k + 2, line.size() - 1)]
		var one := (b - before).normalized().orthogonal() * wide * 0.5
		var two := (after - a).normalized().orthogonal() * wide * 0.5
		var q := [a - one, b - two, b + two, a + one]
		for i: int in [0, 1, 2, 0, 2, 3]:
			points.append(Vector3(q[i].x, q[i].y, 0))
	# (Whichever way a stroke turns, it is seen from the street.)
	for k in range(0, points.size(), 3):
		if (points[k + 1] - points[k]).cross(points[k + 2] - points[k]).z > 0.0:
			var kept := points[k + 1]
			points[k + 1] = points[k + 2]
			points[k + 2] = kept
	var normals := PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.BACK)
	return [points, normals]
