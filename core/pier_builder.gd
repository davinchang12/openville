extends RefCounted
## A wooden pier from the shore out to water deep enough for a boat. It starts on land
## where the ground is level with the deck, so walking onto it has no step.

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Ladder := preload("res://core/ladder.gd")

const WIDTH := 3.6
const DECK_ABOVE_SEA := 1.3
const POST_EVERY := 4.0


## Walks from `from` along `dir` (flat, unit) to find the coast. Returns a node with a
## "mooring" meta {pos, yaw} beside the pier's end and the two ends of the planks as
## "start" and "end", or null if there is no coast that way.
static func build(gen: RefCounted, from: Vector2, dir: Vector2) -> Node3D:
	var deck_y: float = gen.sea_level + DECK_ABOVE_SEA
	var shore := -1.0
	var deep := -1.0
	var start := 0.0
	for i in 300:
		var t := i * 2.0
		var p := from + dir * t
		var h: float = gen.height(p.x, p.y)
		if shore < 0.0:
			if h >= deck_y - 0.15:
				start = t  # last spot on land level with the deck
			if h < gen.sea_level + 0.3:
				shore = t
		elif h < gen.sea_level - 2.5:
			deep = t
			break
	if shore < 0.0 or deep < 0.0:
		return null
	var end := minf(deep + 10.0, start + 140.0)
	var a := from + dir * start
	var b := from + dir * end
	var root := Node3D.new()
	root.name = "Pier"
	var body := StaticBody3D.new()
	root.add_child(body)
	var batch := MeshBatcher.new()
	var plank := Materials.get_material(Color("8b6a47"), "wood")
	var post := Materials.get_material(Color("5e4630"), "wood")
	var length := end - start
	var mid := (a + b) * 0.5
	var basis := Basis.looking_at(Vector3(dir.x, 0, dir.y), Vector3.UP)
	var deck_xf := Transform3D(basis, Vector3(mid.x, deck_y - 0.15, mid.y))
	batch.add("box", deck_xf * Transform3D(Basis.from_scale(Vector3(WIDTH, 0.3, length)), Vector3.ZERO), plank)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(WIDTH, 0.3, length)
	shape.shape = box
	shape.transform = deck_xf
	body.add_child(shape)
	var across := Vector3(-dir.y, 0, dir.x)
	var t := POST_EVERY
	while t < length:
		var p := a + dir * t
		for side: float in [-1.0, 1.0]:
			var q := Vector3(p.x, 0, p.y) + across * side * (WIDTH * 0.5 - 0.15)
			var bed: float = gen.height(q.x, q.z) - 0.5
			var h := deck_y - bed
			if h > 0.3:
				batch.add("cylinder", Transform3D(Basis.from_scale(Vector3(0.3, h + 0.5, 0.3)), Vector3(q.x, bed + (h + 0.5) * 0.5, q.z)), post)
		t += POST_EVERY
	root.add_child(batch.build("Deck"))
	# Out of the water again, on the side the boat is not on and between two posts.
	var by_ladder := a + dir * ((floorf((length - 6.0) / POST_EVERY) + 0.5) * POST_EVERY)
	var brink := Vector3(by_ladder.x, deck_y, by_ladder.y) - across * (WIDTH * 0.5)
	root.add_child(Ladder.build(Vector3(brink.x, gen.sea_level - 1.7, brink.z), brink, -across))
	var moor := b - dir * 5.0
	var boat := Vector3(moor.x, gen.sea_level, moor.y) + across * (WIDTH * 0.5 + 1.7)
	root.set_meta("mooring", {"pos": boat, "yaw": atan2(-dir.x, -dir.y)})
	root.set_meta("start", Vector3(a.x, deck_y, a.y))
	root.set_meta("end", Vector3(b.x, deck_y, b.y))
	return root


## Height of the planks at a point over the pier, or INF beside it and past its ends.
static func deck_height(pier: Node3D, x: float, z: float) -> float:
	var start: Vector3 = pier.get_meta("start")
	var end: Vector3 = pier.get_meta("end")
	var along := Vector2(end.x - start.x, end.z - start.z)
	var length := along.length()
	along /= maxf(length, 0.001)
	var to := Vector2(x - start.x, z - start.z)
	var out := to.dot(along)
	if out < 0.0 or out > length or absf(to.dot(Vector2(-along.y, along.x))) > WIDTH * 0.5:
		return INF
	return start.y
