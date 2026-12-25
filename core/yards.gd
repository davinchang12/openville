extends "res://core/city_parts.gd"
## Where a city works: sheds, workshops, tanks and yards full of containers (lots of kind
## "warehouse", "workshop", "tank" and "containers", core/city_lots.gd). As with every lot
## what is solid of it and seen from afar is in masses(), and build() hangs the rest on that.

## What roof a shed has: rise: how high, by its width; eaves (m).
const ROOFS := [
	{"kind": "arch", "rise": 0.12, "eaves": 0.4},
	{"kind": "gable_z", "rise": 0.13, "eaves": 0.4},
	{"kind": "saw_z", "rise": 0.1, "eaves": 0.0},
	{"kind": "gables", "rise": 0.08, "eaves": 0.35},
	{},  # flat, with all sorts on it
]
const SAFETY := Color("e8b923")
const RUST := Color("7a4a35")
const PIPES := [Color("c9cccb"), Color("d8a02f"), Color("5f8f86"), Color("b0b6ba")]
const CONCRETE := Color("a8a49b")
const DECK := Color("8a6a48")
## A container (m), and how far apart they are stacked and set down.
const BOX := Vector3(6.06, 2.55, 2.44)
const STACKED := 2.6
const APART := 6.5
## How high a dock is, and how far it stands out of the wall (m).
const DOCK := Vector2(1.1, 0.95)


static func masses(lot: Dictionary) -> Array:
	match String(lot["kind"]):
		"warehouse":
			var made := shed(lot)
			return [made["body"]] + made["more"]
		"workshop":
			return [_workshop_body(lot)]
		"tank":
			return [_tank_body(lot)]
	var yard := _yard(lot)
	return yard["boxes"] + yard["more"]


static func build(kit: RefCounted, lot: Dictionary) -> void:
	match String(lot["kind"]):
		"warehouse": _shed(kit, lot)
		"workshop": _workshop(kit, lot)
		"tank": _tank(kit, lot)
		_: _containers(kit, lot)


# --- Sheds ------------------------------------------------------------------------------------

## {body, more: the masses besides, doors: where along x, office: which of them it has instead
## of a door (-1: none), docked: whether lorries back up to a dock, back: what lies behind}.
static func shed(lot: Dictionary) -> Dictionary:
	var w: float = lot["w"]
	var d: float = lot["d"]
	var tall: float = lot["tall"]
	var color: Color = lot["color"]
	var own := int(lot["own"])
	var brick: bool = lot.get("brick", false)
	var body := mass(Vector3(w, tall, d), Vector3(0, 0, d * 0.5), color, PIERS if brick else CLAD, 3.4 if brick else 4.0, tall * 0.5 if brick else tall)
	var roof: Dictionary = ROOFS[3 if brick else (own >> 6) % ROOFS.size()]
	if not roof.is_empty():
		body["lid"] = {"kind": roof["kind"], "rise": snappedf(w * float(roof["rise"]), 0.1), "eaves": roof["eaves"], "many": maxi(2, roundi(d / 5.0)) if roof["kind"] == "saw_z" else clampi(roundi(w / 8.0), 2, 4)}
		body["roof"] = Color("8a5a48") if brick else Color("a9adac").lerp(color, 0.25)
		body["roof_look"] = TILED if brick else SEAMED
	var doors: Array[float] = []
	for k in maxi(1, int(w / 7.0)):
		doors.append(lerpf(-w * 0.5, w * 0.5, (k + 0.5) / maxi(1, int(w / 7.0))))
	var office := -1
	if doors.size() > 2:
		office = 0 if own % 2 == 0 else doors.size() - 1
	var docked := own % 5 < 2 and office >= 0
	var more := []
	if office >= 0:
		# Those who count what comes and goes have a house of their own before the wall.
		var small := mass(Vector3(5.4, 3.5, 0.8), Vector3(doors[office], 0, -0.4), WHITE.lerp(color, 0.15), ROOMS, 2.7, 3.5)
		more.append(small)
	if docked:
		var from := doors[1 if office == 0 else 0] - 2.9
		var to := doors[-1 if office == 0 else -2] + 2.9
		more.append(_firm(Vector3(to - from, DOCK.x, DOCK.y), Vector3((from + to) * 0.5, 0, -DOCK.y * 0.5)))
		for k in 4:  # its stair, on the side of the office
			var x := from - 0.15 - k * 0.3 if office == 0 else to + 0.15 + k * 0.3
			more.append(_firm(Vector3(0.3, 0.22 * (4 - k), 0.9), Vector3(x, 0, -DOCK.y * 0.5)))
	# (Between two rows of sheds there is a yard: eight metres of it, half of them each one's.)
	var back := []
	if not brick:
		var x := -w * 0.5 + 1.8
		var which := own >> 9
		while x + 2.4 < w * 0.5:
			var kind: String = ["pallets", "drums", "skip", "", "coils", "pallets", "still", ""][which % 8]
			if kind != "" and absf(x) > 3.4:  # (in the middle is the way in from the yard)
				var size: Vector3 = BEHIND[kind]
				back.append([kind, Vector3(x + size.x * 0.5 - 1.2, 0, d + 0.5 + size.z * 0.5), which])
				more.append(_firm(size, back[-1][1]))
			x += 4.4
			which = which >> 2
	return {"body": body, "more": more, "doors": doors, "office": office, "docked": docked, "back": back}


## What lies behind a shed, and how much room it takes.
const BEHIND := {"pallets": Vector3(2.5, 1.5, 1.2), "drums": Vector3(2.4, 1.0, 1.3), "skip": Vector3(3.4, 1.35, 1.7), "coils": Vector3(2.9, 1.3, 1.4), "still": Vector3(1.9, 3.6, 1.9)}


static func _shed(kit: RefCounted, lot: Dictionary) -> void:
	var made := shed(lot)
	var body: Dictionary = made["body"]
	var size: Vector3 = body["size"]
	var own := dice_of(lot)
	var color: Color = lot["color"]
	var brick: bool = lot.get("brick", false)
	var trim: Color = WHITE.lerp(color, 0.35) if brick else color.darkened(0.35)
	kit.in_turn(_shed_shell.bind(kit, body, int(lot["own"]), brick, trim))
	kit.in_turn(_shed_roof.bind(kit, body, own.randi(), brick, trim))
	var doors: Array[float] = made["doors"]
	for k in doors.size():
		if k == made["office"]:
			kit.in_turn(_shed_office.bind(kit, made["more"][0], trim, own.randi()))
			continue
		var leaf := Color("d3cfc2") if own.randf() < 0.6 else trim
		kit.in_turn(_shed_door.bind(kit, doors[k], leaf, trim, "%d" % (own.randi() % 80 + 1), DOCK.x if made["docked"] else 0.0))
	if made["docked"]:
		kit.in_turn(_dock.bind(kit, made["more"][1], made["office"] == 0))
	for k: int in [1, 3]:
		kit.in_turn(_shed_side.bind(kit, body, k, trim, own.randi(), brick))
	kit.in_turn(_shed_back.bind(kit, body, made["back"], trim))
	# Its name on a board, so that it can be read before the windows.
	var wide := minf(CityShapes.letters_wide(lot["name"], 170), size.x * 0.8)
	var up := 5.45 if brick else minf(size.y - 0.75, 6.8)
	var out := 0.34 if brick else 0.12  # (before the piers)
	var pale := own.randf() < 0.5
	_box(kit, Vector3(wide + 1.2, 1.25, 0.14), Vector3(0, up, -out), WHITE.lerp(color, 0.12) if pale else color.darkened(0.55))
	_name(kit, lot["name"], Vector3(0, up, -out - 0.1), size.x * 0.8, 170, color.darkened(0.6) if pale else WHITE.lerp(color, 0.1), Color.BLACK if pale else Color("3a3a36"))


static func _shed_shell(kit: RefCounted, body: Dictionary, own: int, brick: bool, trim: Color) -> void:
	var size: Vector3 = body["size"]
	if brick:
		_clad(kit, body, BRICK, own)
	else:
		_walls(kit, body, own, trim, 0.0 if body.has("lid") else 0.8)
	if body.has("lid"):
		_roofed(kit, body, BRICK if brick else SEAMED, own, trim)
	if brick:
		# Piers from the ground to the eaves, and a course of pale stone where they end.
		var count := roundi(size.x / 3.4)
		for k in count + 1:
			_box(kit, Vector3(0.55, size.y, 0.3), Vector3(lerpf(-size.x * 0.5 + 0.28, size.x * 0.5 - 0.28, float(k) / count), size.y * 0.5, -0.1), (body["color"] as Color).darkened(0.12))
		_box(kit, Vector3(size.x + 0.2, 0.3, 0.45), Vector3(0, size.y - 0.15, -0.12), trim)
		for k in count:
			var x := lerpf(-size.x * 0.5 + 0.28, size.x * 0.5 - 0.28, (k + 0.5) / count)
			var lit := posmod(own + k * 7, 5) < 2
			kit.put(CityShapes.keep(["works window"], _works_window), _on(Vector3(x, 6.3, 0)), Color.WHITE)
			kit.put(kit.unit("pane"), Transform3D(Basis.from_scale(Vector3(1.7, 2.3, 1)), Vector3(x, 7.45, -0.05)), GLASS, "window", MAIN, Shophouse.LIT[1] * 0.8 if lit else DARK_ROOM)


## The bars and the sill of a tall window with a round head, its foot at the origin.
static func _works_window() -> Array:
	var parts := [_part("flush", Vector3(2.0, 0.14, 0.24), Vector3(0, -0.07, -0.12), Color("d8cdb8"))]
	for k in 4:
		parts.append(_part("pane", Vector3(0.05, 2.3, 1), Vector3((k - 1.5) * 0.55, 1.15, -0.07), IRON))
		parts.append(_part("pane", Vector3(1.7, 0.05, 1), Vector3(0, 0.02 + k * 0.62, -0.07), IRON))
	for k in 7:  # the stones over it
		var turn := (k - 3) * 24.0
		parts.append(_part("flush", Vector3(0.4, 0.3, 0.1), Vector3(sin(deg_to_rad(turn)) * 0.95, 2.22 + cos(deg_to_rad(turn)) * 0.34, -0.05), Color("d8cdb8"), Vector3(0, 0, turn * 0.6)))
	return StreetKit.joined(parts)


static func _shed_roof(kit: RefCounted, body: Dictionary, dice: int, brick: bool, trim: Color) -> void:
	var own := _dice(dice)
	var size: Vector3 = body["size"]
	var steel := Color("d8dcdb")
	var kind: String = body["lid"]["kind"] if body.has("lid") else "flat"
	var rise: float = body["lid"]["rise"] if body.has("lid") else 0.0
	match kind:
		"arch":
			for k in int(size.z / 6.0):
				kit.put(_made(["turning vent"], _turning_vent), _on(Vector3(own.randf_range(-0.5, 0.5), size.y + rise + 0.1, 3.0 + k * 6.0)), Color.WHITE, "plastic")
		"gable_z":
			# The hot air goes out under a small roof of its own, all along the ridge.
			var long := size.z - 3.0
			_box(kit, Vector3(2.6, 1.1, long), Vector3(0, size.y + rise + 0.2, size.z * 0.5), trim)
			kit.put(CityShapes.keep(["ridge vent", snappedf(long, 0.1)], func() -> Array: return CityShapes.extrude(CityShapes.plan(3.3, long + 0.5, [0.0, 0.0, 0.0, 0.0]), 0.0, 0.14, true, true)), _on(Vector3(0, size.y + rise + 0.75, size.z * 0.5)), steel, "plastic")
			for s: float in [-1.0, 1.0]:
				_box(kit, Vector3(0.04, 0.4, long - 0.6), Vector3(s * 1.31, size.y + rise + 0.45, size.z * 0.5), IRON, "plastic")
		"saw_z":
			# Every tooth has glass toward the street, and whoever is on late has it lit.
			var many: int = body["lid"]["many"]
			for k in many:
				var z := k * size.z / many
				var glow: Color = Shophouse.LIT[k % 4] if own.randf() < 0.4 else DARK_ROOM
				kit.put(kit.unit("pane"), Transform3D(Basis.from_scale(Vector3(size.x - 0.8, rise * 0.62, 1)), Vector3(0, size.y + rise * 0.52, z - 0.05)), GLASS, "window", MAIN, glow)
				for n in 6:
					_box(kit, Vector3(0.1, rise * 0.66, 0.08), Vector3((n - 2.5) * (size.x - 0.8) / 6.0, size.y + rise * 0.52, z - 0.06), trim)
		"gables":
			var many: int = body["lid"]["many"]
			for k in many:
				var x := ((k + 0.5) / many - 0.5) * size.x
				if brick:
					kit.put(_made(["works rose"], func() -> Array: return [_part("disc", Vector3(1.1, 1.1, 1.0), Vector3(0, 0, -0.06), WHITE), _part("disc", Vector3(0.84, 0.84, 1.0), Vector3(0, 0, -0.08), Color("2c4452"))]), _on(Vector3(x, size.y + rise * 0.4, -0.02)), Color.WHITE)
				else:
					kit.put(_made(["louvres"], _louvres), _on(Vector3(x, size.y + rise * 0.38, -0.02)), Color.WHITE, "plastic")
				for n in 2:  # lights in the slope
					var pitch := rise / (size.x / many * 0.5)
					kit.put(kit.unit("slab"), Transform3D(Basis(Vector3(0, 0, 1), -atan(pitch)) * Basis.from_scale(Vector3(1.2, 1, 3.0)), Vector3(x + size.x / many * 0.25, size.y + rise * 0.5 + THICK + 0.05, size.z * (0.3 + 0.4 * n))), Color("9fc0c8"), "plastic")
		_:
			for one: Array in [["machines", Vector3(size.x * 0.24, 0, size.z * 0.35)], ["machines", Vector3(-size.x * 0.1, 0, size.z * 0.62)], ["roof tank", Vector3(-size.x * 0.33, 0, size.z * 0.4)]]:
				kit.put(_made([one[0]], _machines if one[0] == "machines" else _roof_tank), _on(Vector3(0, size.y + 0.05, 0) + one[1]) * Transform3D(Basis(Vector3.UP, (own.randi() % 4) * PI * 0.5), Vector3.ZERO), Color.WHITE, "plastic")
			kit.put(_made(["ducts", snappedf(size.x, 1.0)], func() -> Array: return [_part("box", Vector3(size.x * 0.55, 0.5, 0.5), Vector3(0, 0.55, 0), Color("c2c7c8")), _part("box", Vector3(0.5, 0.5, 4.0), Vector3(size.x * 0.12, 0.55, 2.0), Color("c2c7c8"))]), _on(Vector3(0, size.y, size.z * 0.5)), Color.WHITE, "plastic")


static func _turning_vent() -> Array:
	return [_part("jar", Vector3(0.8, 0.6, 0.8), Vector3(0, 0.3, 0), Color("b9bfc0")), _part("bead", Vector3(1.15, 0.85, 1.15), Vector3(0, 0.95, 0), Color("dfe3e3"))]


static func _louvres() -> Array:
	var parts := [_part("flush", Vector3(1.5, 0.8, 0.1), Vector3(0, 0, -0.05), Color("d5d8d6"))]
	for k in 5:
		parts.append(_part("pane", Vector3(1.3, 0.07, 1), Vector3(0, (k - 2) * 0.14, -0.11), Color("565b5e")))
	return parts


## A door a lorry goes in at, or backs up to: `up` is how high its sill is.
static func _shed_door(kit: RefCounted, x: float, leaf: Color, trim: Color, number: String, up: float) -> void:
	kit.put(_made(["shed door", leaf, trim, up], _roller.bind(leaf, trim, 4.0 - up)), _on(Vector3(x, up, 0)), Color.WHITE)
	kit.put(_made(["shed canopy", trim], func() -> Array:
		var parts := [_part("box", Vector3(5.4, 0.12, 1.25), Vector3(0, 0.12, -0.6), trim, Vector3(-9, 0, 0)), _part("box", Vector3(5.4, 0.22, 0.08), Vector3(0, 0.0, -1.22), trim.darkened(0.2))]
		for s: float in [-2.4, 2.4]:
			parts.append(_part("box", Vector3(0.06, 0.06, 1.3), Vector3(s, 0.45, -0.55), IRON, Vector3(-27, 0, 0)))
		return parts), _on(Vector3(x, 4.3, 0)), Color.WHITE)
	_name(kit, number, Vector3(x - 1.9, 4.95, -0.1), 1.2, 90, WHITE, Color("4a4a44"))
	kit.put(kit.unit("bead"), Transform3D(Basis.from_scale(Vector3(0.6, 0.2, 0.35)), Vector3(x, 4.16, -0.7)), LAMP, "light", MAIN, Color("ffd9a0"))
	if up == 0.0:
		for s: float in [-1.0, 1.0]:
			kit.put(_made(["bollard"], func() -> Array: return [_part("jar", Vector3(0.24, 1.0, 0.24), Vector3(0, 0.5, 0), SAFETY), _part("jar", Vector3(0.25, 0.2, 0.25), Vector3(0, 0.72, 0), IRON)]), _on(Vector3(x + s * 2.4, 0, -0.35)), Color.WHITE)


static func _roller(leaf: Color, trim: Color, tall: float) -> Array:
	var parts := [_part("flush", Vector3(4.6, tall + 0.25, 0.12), Vector3(0, (tall + 0.25) * 0.5, -0.06), trim), _part("flush", Vector3(4.2, tall, 0.05), Vector3(0, tall * 0.5, -0.12), leaf), _part("box", Vector3(4.5, 0.45, 0.4), Vector3(0, tall + 0.2, -0.2), trim.lightened(0.1))]
	for k in int(tall / 0.3):
		parts.append(_part("pane", Vector3(4.2, 0.05, 1), Vector3(0, 0.3 + k * 0.3, -0.15), leaf.darkened(0.22)))
	for s: float in [-1.0, 1.0]:  # stripes that say how wide it is
		for k in 5:
			parts.append(_part("pane", Vector3(0.17, 0.26, 1), Vector3(s * 2.2, 0.16 + k * 0.52, -0.125), SAFETY))
	return parts


## A dock to back a lorry up to: rubber along its edge, a stair at one end (left: at -x).
static func _dock(kit: RefCounted, m: Dictionary, left: bool) -> void:
	var size: Vector3 = m["size"]
	var at: Vector3 = m["at"]
	_box(kit, size, at + Vector3(0, size.y * 0.5, 0), CONCRETE)
	_box(kit, Vector3(size.x, 0.16, 0.05), Vector3(at.x, size.y - 0.08, -size.z - 0.02), SAFETY)
	for k in int(size.x / 1.7):
		kit.put(kit.unit("box"), StreetKit.sized(Vector3(0.24, 0.6, 0.12), Vector3(at.x - size.x * 0.5 + 0.9 + k * 1.7, 0.6, -size.z - 0.05)), Color("1f2022"), "plastic")
	var s := -1.0 if left else 1.0
	kit.put(_made(["dock stairs"], func() -> Array:
		var parts := []
		for k in 4:
			parts.append(_part("box", Vector3(0.3, 0.22 * (4 - k), 0.9), Vector3(0.15 + k * 0.3, 0.11 * (4 - k), 0), CONCRETE.darkened(0.08)))
		return parts), Transform3D(Basis() if s > 0.0 else Basis(Vector3.UP, PI), Vector3(at.x + s * size.x * 0.5, 0, -size.z * 0.5)), Color.WHITE)


## The house of those who count: windows, a door, a light over it, a machine for the air.
static func _shed_office(kit: RefCounted, m: Dictionary, trim: Color, dice: int) -> void:
	var own := _dice(dice)
	var size: Vector3 = m["size"]
	var at: Vector3 = m["at"]
	_box(kit, size, at + Vector3(0, size.y * 0.5, 0), m["color"])
	_box(kit, size * Vector3(1, 0, 1) + Vector3(0.4, 0.16, 0.5), at + Vector3(0, size.y + 0.06, -0.1), trim)
	var glow: Color = Shophouse.LIT[own.randi() % 4] if own.randf() < 0.6 else DARK_ROOM
	kit.put(_made(["office front", trim], func() -> Array:
		var parts := [_part("flush", Vector3(3.1, 1.5, 0.07), Vector3(-0.75, 1.75, -0.035), trim), _part("flush", Vector3(1.1, 2.3, 0.07), Vector3(1.75, 1.15, -0.035), trim), _part("flush", Vector3(0.9, 2.1, 0.05), Vector3(1.75, 1.08, -0.08), trim.lightened(0.45)), _part("box", Vector3(1.5, 0.12, 0.7), Vector3(1.75, 0.06, -0.3), CONCRETE),
			_part("pane", Vector3(0.5, 0.6, 1), Vector3(1.75, 1.6, -0.11), Color("35505e"))]
		for k in 2:
			parts.append(_part("pane", Vector3(0.07, 1.3, 1), Vector3(-1.23 + k * 0.96, 1.75, -0.085), trim))
		return parts), _on(Vector3(at.x, 0, -size.z)), Color.WHITE)
	kit.put(kit.unit("pane"), Transform3D(Basis.from_scale(Vector3(2.9, 1.3, 1)), Vector3(at.x - 0.75, 1.75, -size.z - 0.08)), GLASS, "window", MAIN, glow)
	kit.put(kit.unit("bead"), Transform3D(Basis.from_scale(Vector3(0.3, 0.2, 0.3)), Vector3(at.x + 1.75, 2.6, -size.z - 0.15)), LAMP, "light", MAIN, LAMPLIGHT)
	kit.put(_made(["cooler"], _cooler), _on(Vector3(at.x - 1.2, size.y + 0.15, -0.1)), Color.WHITE, "plastic", FINE)


## What runs up and along the side of a shed: rain, steam and current; a small door, a ladder.
static func _shed_side(kit: RefCounted, body: Dictionary, k: int, trim: Color, dice: int, brick: bool) -> void:
	var own := _dice(dice)
	var size: Vector3 = body["size"]
	var long := _long(body, k)
	var on := _side(body, k)
	var pipe: Color = PIPES[own.randi() % PIPES.size()]
	var high := size.y - 1.5
	kit.put(_made(["side pipes", snappedf(long, 0.5), snappedf(high, 0.5), pipe], func() -> Array:
		var parts := []
		for n in 3:
			parts.append(_part("jar", Vector3(0.16, high + 1.3, 0.16), Vector3((n - 1) * (long * 0.5 - 0.5), (high + 1.3) * 0.5, -0.12), Color("7d8384")))
		parts.append(_part("jar", Vector3(0.34, long * 0.72, 0.34), Vector3(-long * 0.1, high, -0.32), pipe, Vector3(0, 0, 90)))
		parts.append(_part("jar", Vector3(0.34, high, 0.34), Vector3(long * 0.26, high * 0.5, -0.32), pipe))
		for n in 4:
			parts.append(_part("box", Vector3(0.1, 0.5, 0.45), Vector3(-long * 0.4 + n * long * 0.2, high - 0.05, -0.22), IRON))
		return parts), on, Color.WHITE, "plastic")
	kit.put(_made(["side door", trim], func() -> Array: return [_part("flush", Vector3(1.2, 2.3, 0.08), Vector3(0, 1.15, -0.04), trim), _part("flush", Vector3(0.96, 2.1, 0.05), Vector3(0, 1.05, -0.09), trim.lightened(0.35)), _part("box", Vector3(1.6, 0.08, 0.7), Vector3(0, 2.55, -0.35), trim)]), on * _on(Vector3(-long * 0.28, 0, 0)), Color.WHITE)
	kit.put(kit.unit("bead"), on * StreetKit.sized(Vector3(0.3, 0.2, 0.3), Vector3(-long * 0.28, 2.42, -0.3)), LAMP, "light", MAIN, LAMPLIGHT)
	if own.randf() < 0.6:
		kit.put(_made(["ladder", snappedf(size.y, 0.5)], _ladder.bind(snappedf(size.y, 0.5) + 0.6)), on * _on(Vector3(long * 0.38, 0, 0)), Color.WHITE, "plastic", FINE)
	kit.put(_made(["wall fan"], func() -> Array:
		var parts := [_part("flush", Vector3(1.3, 1.3, 0.2), Vector3(0, 0, -0.1), Color("b9bfc0")), _part("disc", Vector3(1.1, 1.1, 1), Vector3(0, 0, -0.21), Color("2c3032"))]
		for n in 3:
			parts.append(_part("pane", Vector3(0.16, 1.0, 1), Vector3(0, 0, -0.22), Color("8f9596"), Vector3(0, 0, n * 60.0)))
		return parts), on * _on(Vector3(long * 0.08, high - 1.4, 0)), Color.WHITE, "plastic")
	if brick:
		return
	# A number as tall as a man, for whoever comes looking.
	kit.put(CityShapes.letters("%d" % (own.randi() % 28 + 1), 420), on * _on(Vector3(-long * 0.02, high - 2.4 if high > 5.0 else 2.6, -0.05)), WHITE.lerp(body["color"], 0.35))


static func _ladder(tall: float) -> Array:
	var parts := []
	for s: float in [-0.24, 0.24]:
		parts.append(_part("box", Vector3(0.05, tall, 0.05), Vector3(s, tall * 0.5 + 0.5, -0.25), IRON))
	for k in int(tall / 0.35):
		parts.append(_part("box", Vector3(0.48, 0.04, 0.04), Vector3(0, 0.7 + k * 0.35, -0.25), IRON))
	for k in int((tall - 2.6) / 1.1):  # hoops, for whoever slips
		for piece: Array in [[Vector3(0.05, 0.05, 0.6), Vector3(-0.38, 0, -0.5)], [Vector3(0.05, 0.05, 0.6), Vector3(0.38, 0, -0.5)], [Vector3(0.8, 0.05, 0.05), Vector3(0, 0, -0.8)]]:
			parts.append(_part("box", piece[0], (piece[1] as Vector3) + Vector3(0, 3.0 + k * 1.1, 0), SAFETY))
	return parts


static func _shed_back(kit: RefCounted, body: Dictionary, back: Array, trim: Color) -> void:
	var size: Vector3 = body["size"]
	var on := _side(body, 2)
	kit.put(_made(["shed door", trim, trim, 0.0], _roller.bind(trim, trim, 4.0)), on * _on(Vector3(0, 0, 0)), Color.WHITE)
	kit.put(_made(["louvres"], _louvres), on * _on(Vector3(size.x * 0.3, size.y - 1.6, 0)), Color.WHITE, "plastic")
	_set_down(kit, back)


# --- What stands about ------------------------------------------------------------------------

static func _set_down(kit: RefCounted, things: Array) -> void:
	for one: Array in things:
		_thing(kit, one[0], one[1], one[2])


## One of the things a yard is full of, its foot at `at`.
static func _thing(kit: RefCounted, what: String, at: Vector3, which: int) -> void:
	var color: Color = BOXES[posmod(which, BOXES.size())]
	match what:
		"pallets": kit.put(_made([what], _pallets), _on(at), Color.WHITE)
		"drums": kit.put(_made([what, color], _drums.bind(color)), _on(at), Color.WHITE, "plastic")
		"skip": kit.put(_made([what, color], _skip.bind(color)), _on(at), Color.WHITE)
		"coils": kit.put(_made([what], _coils), _on(at), Color.WHITE, "plastic")
		"still": kit.put(_made([what], _still), _on(at), Color.WHITE, "plastic")
		"trailer": kit.put(_made([what], _trailer), _on(at), Color.WHITE)
		"rack": kit.put(_made([what], _rack), _on(at), Color.WHITE)
		"tyres": kit.put(_made([what], _tyres), _on(at), Color.WHITE, "plastic")
		"forklift": kit.put(_made([what], _forklift), _on(at) * Transform3D(Basis(Vector3.UP, (which % 4) * PI * 0.5), Vector3.ZERO), Color.WHITE)


static func _pallet(parts: Array, at: Vector3, turn := 0.0) -> void:
	parts.append(_part("box", Vector3(1.15, 0.05, 1.1), at + Vector3(0, 0.12, 0), DECK, Vector3(0, turn, 0)))
	for k in 3:
		parts.append(_part("box", Vector3(1.15, 0.09, 0.12), at + Vector3(0, 0.05, (k - 1) * 0.46), DECK.darkened(0.3), Vector3(0, turn, 0)))


## Pallets: a stack of empty ones, and a load with a sheet over it.
static func _pallets() -> Array:
	var parts := []
	for k in 8:
		_pallet(parts, Vector3(-0.62, k * 0.16, 0), 4.0 * sin(k * 2.3))
	_pallet(parts, Vector3(0.66, 0, 0))
	parts.append(_part("box", Vector3(1.02, 1.0, 1.0), Vector3(0.66, 0.65, 0), Color("c9b48c")))
	parts.append(_part("box", Vector3(1.08, 0.34, 1.06), Vector3(0.66, 1.1, 0), Color("4f7ca3")))
	return parts


static func _drums(color: Color) -> Array:
	var parts := []
	for k in 6:
		var at := Vector3((k % 3 - 1) * 0.72, 0.46, (floorf(k / 3.0) - 0.5) * 0.64)
		var here := color if k % 4 != 1 else RUST
		parts.append(_part("jar", Vector3(0.6, 0.92, 0.6), at, here))
		for y: float in [-0.16, 0.16]:
			parts.append(_part("jar", Vector3(0.63, 0.04, 0.63), at + Vector3(0, y, 0), here.darkened(0.25)))
	return parts


## Open, its ends slanting, half full.
static func _skip(color: Color) -> Array:
	var side := PackedVector2Array([Vector2(-1.1, 0.12), Vector2(-1.7, 1.3), Vector2(1.7, 1.3), Vector2(1.1, 0.12), Vector2(-1.1, 0.12)])
	var parts := [[CityShapes.sweep(side, PackedFloat32Array([-0.8, 0.8])), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO), color]]
	for s: float in [-0.8, 0.8]:
		parts.append(_part("box", Vector3(3.4, 0.1, 0.1), Vector3(0, 1.3, s), color.darkened(0.25)))
		for k in 3:
			parts.append(_part("box", Vector3(0.09, 1.1, 0.07), Vector3((k - 1) * 0.9, 0.7, s * 1.03), color.darkened(0.2)))
		# (A skip is a box: its sides.)
		parts.append(_part("box", Vector3(2.5, 1.12, 0.05), Vector3(0, 0.72, s), color))
	for k in 5:
		parts.append(_part("box", Vector3(0.9 - k * 0.09, 0.4, 0.8), Vector3((k - 2) * 0.55, 1.3, 0.12 * (k % 3 - 1)), [Color("8f8878"), Color("a9724f"), Color("6f6a62")][k % 3], Vector3(k * 17.0, k * 40.0, 8.0)))
	return parts


## Cable on wooden drums.
static func _coils() -> Array:
	var parts := []
	for k in 2:
		var x := (k - 0.5) * 1.45
		for s: float in [-0.42, 0.42]:
			parts.append(_part("drum", Vector3(1.25, 0.08, 1.25), Vector3(x, 0.63, s), DECK, Vector3(90, 0, 0)))
		parts.append(_part("drum", Vector3(0.95, 0.76, 0.95), Vector3(x, 0.63, 0), [Color("2b2d30"), Color("d8742f")][k], Vector3(90, 0, 0)))
	return parts


## A tank on end, with its ladder and a valve.
static func _still() -> Array:
	return [_part("drum", Vector3(1.7, 2.7, 1.7), Vector3(0, 1.85, 0), Color("d3d6d4")), _part("ball", Vector3(1.7, 0.8, 1.7), Vector3(0, 3.2, 0), Color("d3d6d4")), _part("drum", Vector3(1.74, 0.3, 1.74), Vector3(0, 2.4, 0), Color("c8483b")),
		_part("box", Vector3(1.5, 0.5, 1.5), Vector3(0, 0.25, 0), CONCRETE), _part("jar", Vector3(0.2, 1.4, 0.2), Vector3(0.95, 0.7, 0), PIPES[1])]


## What a lorry draws, without its lorry, standing on its two legs.
static func _trailer() -> Array:
	var parts := [_part("box", Vector3(6.0, 0.16, 2.3), Vector3(0, 1.2, 0), Color("6f5a44")), _part("box", Vector3(5.9, 0.26, 0.16), Vector3(0, 1.0, 0.45), RUST), _part("box", Vector3(5.9, 0.26, 0.16), Vector3(0, 1.0, -0.45), RUST), _part("box", Vector3(0.1, 0.9, 2.3), Vector3(2.95, 1.7, 0), Color("8a8f94"))]
	for z: float in [-0.95, 0.95]:
		for x: float in [-2.2, -1.1]:
			parts.append(_part("drum", Vector3(0.95, 0.34, 0.95), Vector3(x, 0.48, z), Color("1c1c1f"), Vector3(90, 0, 0)))
			parts.append(_part("jar", Vector3(0.45, 0.36, 0.45), Vector3(x, 0.48, z), Color("a9adac"), Vector3(90, 0, 0)))
		parts.append(_part("box", Vector3(0.14, 1.1, 0.14), Vector3(1.8, 0.55, z * 0.8), IRON))
		parts.append(_part("box", Vector3(0.06, 0.12, 0.2), Vector3(-3.0, 1.0, z), Color("c8382f")))
	return parts


## Pipes or beams on a frame with ends.
static func _rack() -> Array:
	var parts := [_part("box", Vector3(6.0, 0.22, 2.3), Vector3(0, 0.14, 0), Color("3f6b8a"))]
	for x: float in [-2.95, 2.95]:
		parts.append(_part("box", Vector3(0.12, 1.9, 2.3), Vector3(x, 1.0, 0), Color("3f6b8a")))
	var at := 0
	for row in 3:
		for k in 4 - row:
			parts.append(_part("jar", Vector3(0.5, 5.5, 0.5), Vector3(0.06 * (at % 3), 0.5 + row * 0.44, (k - (3 - row) * 0.5) * 0.52), Color("9a8f7f").lerp(RUST, 0.2 * (at % 4)), Vector3(0, 0, 90)))
			at += 1
	return parts


static func _tyres() -> Array:
	var parts := []
	for k in 3:
		var high: int = [4, 6, 3][k]
		for level in high:
			var at := Vector3((k - 1) * 1.05, 0.13 + level * 0.25, 0.1 * sin(k * 3.0 + level * 2.0))
			parts.append(_part("jar", Vector3(0.95, 0.22, 0.95), at, Color("26272a")))
		parts.append(_part("jar", Vector3(0.45, 0.02, 0.45), Vector3((k - 1) * 1.05, high * 0.25 + 0.01, 0.1 * sin(k * 3.0 + (high - 1) * 2.0)), Color("0c0c0e")))
	return parts


## Its forks along -z.
static func _forklift() -> Array:
	var body := Color("e0902f")
	var parts := [_part("box", Vector3(1.1, 0.7, 1.7), Vector3(0, 0.62, 0.3), body), _part("box", Vector3(1.1, 0.5, 0.5), Vector3(0, 1.1, 0.95), body.darkened(0.15)), _part("box", Vector3(0.6, 0.12, 0.55), Vector3(0, 1.05, 0.3), IRON), _part("box", Vector3(1.05, 0.07, 1.3), Vector3(0, 2.1, 0.2), IRON)]
	for x: float in [-0.48, 0.48]:
		parts.append(_part("box", Vector3(0.07, 1.15, 0.07), Vector3(x, 1.55, 0.78), IRON))
		parts.append(_part("box", Vector3(0.07, 1.2, 0.07), Vector3(x, 1.5, -0.4), IRON))
		parts.append(_part("box", Vector3(0.09, 2.3, 0.12), Vector3(x * 0.7, 1.25, -0.68), Color("50555a")))
		parts.append(_part("box", Vector3(0.13, 0.05, 1.05), Vector3(x * 0.6, 0.16, -1.25), Color("9aa0a6")))
		for z: float in [-0.3, 0.9]:
			parts.append(_part("jar", Vector3(0.52, 0.24, 0.52), Vector3(x * 1.12, 0.27, z), Color("1c1c1f"), Vector3(0, 0, 90)))
	return parts


# --- Containers -------------------------------------------------------------------------------

## Rows of containers, four high at most, with a lane between every other row; and in the
## places where there is none something else, more often than not.
## {boxes: a mass for each container, more: the masses besides, things: [what, where, which],
## crane: where along x a gantry stands over the first two rows (INF: none), rows: their z}.
static func _yard(lot: Dictionary) -> Dictionary:
	var own := dice_of(lot)
	var w: float = lot["w"]
	var d: float = lot["d"]
	var seed_here := int(lot["own"])
	var boxes := []
	var more := []
	var things := []
	var rows: Array[float] = []
	var z := 1.4
	var row := 0
	while z + 2.5 < d:
		rows.append(z)
		var x := -w * 0.5 + 3.2
		while x + 3.0 < w * 0.5:
			var high := own.randi_range(0, 4)
			for level in high:
				var color: Color = BOXES[own.randi() % BOXES.size()]
				var which := posmod(hash([seed_here, row, roundi(x * 2.0), level]), 4096)
				# (The sun and the salt have been at some of them for longer.)
				var one := mass(BOX, Vector3(x, level * STACKED, z), color.lerp(Color("b5aa9a"), 0.09 * (which >> 6 & 3)), CONTAINER)
				one["shape"] = container(which & 1 == 1)
				one["own"] = which & 63
				one["solid"] = level == 0
				one["tall"] = high * STACKED
				boxes.append(one)
			if high == 0:
				var which := posmod(hash([seed_here, row, roundi(x * 2.0)]), 4096)
				var kind: String = ["trailer", "rack", "pallets", "tyres", "drums", "forklift", "", "", "", ""][which % 10]
				if kind != "":
					things.append([kind, Vector3(x, 0, z), which >> 4])
					more.append(_firm({"trailer": Vector3(6.0, 1.3, 2.3), "rack": Vector3(6.0, 1.9, 2.3), "pallets": BEHIND["pallets"], "drums": BEHIND["drums"], "tyres": Vector3(3.1, 1.3, 1.1), "forklift": Vector3(1.8, 2.1, 1.8)}[kind], Vector3(x, 0, z)))
			x += APART
		row += 1
		z += 2.7 if row % 2 == 1 else 6.4
	if lot.get("street", false):
		# Blocks of concrete along the pavement, with ways in between them.
		for s: float in [-0.3, 0.3]:
			for k in 3:
				more.append(_firm(BARRIER, Vector3(w * s + (k - 1) * 2.5, 0, -4.1)))
		more.append(mass(Vector3(0.36, MAST_TALL, 0.36), Vector3(-w * 0.5 - 1.4, 0, -1.7), Color("9aa0a6")))
	var crane := INF
	if w > 24.0 and rows.size() > 1 and seed_here % 3 != 0:
		# On rubber tyres, a leg on either side of the two rows.
		crane = -w * 0.5 + 3.2 + APART * (1 + (seed_here >> 5) % maxi(1, int((w - 6.2) / APART) - 1))
		var paint := crane_paint(seed_here)
		for x: float in [-2.7, 2.7]:
			for foot: float in [GANTRY.x, GANTRY.y]:
				more.append(mass(Vector3(0.42, GANTRY_TALL, 0.42), Vector3(crane + x, 0, foot), paint))
		for x: float in [-1.6, 1.6]:
			var beam := mass(Vector3(0.6, 0.9, GANTRY.y - GANTRY.x + 1.8), Vector3(crane + x, GANTRY_TALL, (GANTRY.x + GANTRY.y) * 0.5), paint)
			beam["solid"] = false
			more.append(beam)
		var hung := mass(BOX, Vector3(crane, 11.2, 2.75), BOXES[(seed_here >> 8) % BOXES.size()], CONTAINER)
		hung["shape"] = container(true)
		hung["own"] = 9
		hung["solid"] = false
		more.append(hung)
	return {"boxes": boxes, "more": more, "things": things, "crane": crane, "rows": rows}


const BARRIER := Vector3(2.4, 0.85, 0.5)
## How tall the lamps over a yard stand.
const MAST_TALL := 15.0
## Where the legs of a gantry stand (z), and how high its beams lie.
const GANTRY := Vector2(-0.35, 5.7)
const GANTRY_TALL := 14.6


static func crane_paint(own: int) -> Color:
	return [Color("d8a02f"), Color("d8612f"), Color("4f8fa8")][(own >> 7) % 3]


## A container standing on the origin, with where on it a point is, the way facade_container()
## has it. right: its doors at +x.
static func container(right: bool) -> Array:
	return CityShapes.keep(["container", right], func() -> Array:
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var uv := PackedVector2Array()
		var h := BOX * 0.5
		var top := BOX.y
		var ends := [2.0, 4.0] if right else [4.0, 2.0]
		for face: Array in [
			[Vector3(-h.x, 0, -h.z), Vector3(h.x, 0, -h.z), Vector3(0, top, 0), Vector3.FORWARD, 0.0],
			[Vector3(h.x, 0, h.z), Vector3(-h.x, 0, h.z), Vector3(0, top, 0), Vector3.BACK, 0.0],
			[Vector3(h.x, 0, -h.z), Vector3(h.x, 0, h.z), Vector3(0, top, 0), Vector3.RIGHT, ends[0]],
			[Vector3(-h.x, 0, h.z), Vector3(-h.x, 0, -h.z), Vector3(0, top, 0), Vector3.LEFT, ends[1]],
			[Vector3(-h.x, top, -h.z), Vector3(h.x, top, -h.z), Vector3(0, 0, BOX.z), Vector3.UP, 6.0],
		]:
			var a: Vector3 = face[0]
			var b: Vector3 = face[1]
			var up: Vector3 = face[2]
			var u: float = face[4]
			v.append_array([a, b, b + up, a, b + up, a + up])
			uv.append_array([Vector2(u, 0), Vector2(u + 1.0, 0), Vector2(u + 1.0, 1), Vector2(u, 0), Vector2(u + 1.0, 1), Vector2(u, 1)])
			for k in 6:
				n.append(face[3])
		return [v, n, uv])


static func _containers(kit: RefCounted, lot: Dictionary) -> void:
	var yard := _yard(lot)
	for m: Dictionary in yard["boxes"]:
		kit.put_face(m["shape"], _on(m["at"]), m["color"], CONTAINER, m["own"])
	kit.in_turn(_yard_ground.bind(kit, lot, yard))
	if not (yard["things"] as Array).is_empty():
		kit.in_turn(_set_down.bind(kit, yard["things"]))
	if lot.has("street"):
		kit.in_turn(_apron.bind(kit, float(lot["w"]), float(lot["d"]), bool(lot["street"])))
	if yard["crane"] != INF:
		kit.in_turn(_gantry.bind(kit, float(yard["crane"]), crane_paint(int(lot["own"])), yard["more"][-1]))


## Lines round the places, the letter of each row, tracks where the lorries turn, oil.
static func _yard_ground(kit: RefCounted, lot: Dictionary, yard: Dictionary) -> void:
	var w: float = lot["w"]
	var line := Color("d8d2bf")
	var rows: Array[float] = yard["rows"]
	var places := int((w - 6.2) / APART) + 1
	for row in rows.size():
		var out := -1.0 if row % 2 == 0 else 1.0
		for k in places:
			var x := -w * 0.5 + 3.2 + k * APART
			kit.put(_made(["place for one", out], func() -> Array:
				var parts := [_part("slab", Vector3(6.4, 1, 0.1), Vector3(0, 0, out * 1.34), line), _part("slab", Vector3(0.1, 1, 2.7), Vector3(-3.22, 0, 0), line)]
				return parts), _on(Vector3(x, 0.034, rows[row])), Color.WHITE)
		var flat := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-w * 0.5 - 0.9, 0.036, rows[row]))
		kit.put(CityShapes.letters("ABCDEFGHIJ"[row % 10], 230), flat, SAFETY)
	for row in range(1, rows.size() - 1, 2):
		var middle := (rows[row] + rows[row + 1]) * 0.5
		for s: float in [-0.95, 0.95]:
			kit.flat(Vector2(w - 1.0, 0.42), Vector3(0, 0.03, middle + s), Color("55534f"))
		for k in 3:
			kit.put(kit.unit("disc"), Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(1.6 + k * 0.4, 1.1, 1)), Vector3((k - 1) * w * 0.31, 0.033, middle + 0.4 * (k - 1))), Color("3f3d3b"))
		# An arrow for whoever comes in at the wrong end.
		kit.put(_made(["way round"], func() -> Array: return [_part("slab", Vector3(2.2, 1, 0.3), Vector3(-0.5, 0, 0), line), _part("slab", Vector3(1.3, 1, 0.26), Vector3(0.75, 0, 0.36), line, Vector3(0, 42, 0)), _part("slab", Vector3(1.3, 1, 0.26), Vector3(0.75, 0, -0.36), line, Vector3(0, -42, 0))]), _on(Vector3(-w * 0.18, 0.04, middle)), Color.WHITE)


## Round the stacks of a port: lanes painted on the ground, and toward the street blocks of
## concrete and lamps on a mast.
static func _apron(kit: RefCounted, w: float, d: float, street: bool) -> void:
	var half := w * 0.5
	for s: float in [-1.0, 1.0]:
		kit.flat(Vector2(0.16, d + 3.0), Vector3(s * (half + 1.5), 0.034, d * 0.5), SAFETY)
		kit.flat(Vector2(w + 3.0, 0.16), Vector3(0, 0.034, d * 0.5 + s * (d * 0.5 + 1.5)), SAFETY)
	for k in int((d + 8.0) / 4.0):
		kit.flat(Vector2(0.14, 2.0), Vector3(half + 4.0, 0.03, -3.0 + k * 4.0), WHITE)
	# Hatched: nothing is to be put down here.
	kit.put(_made(["hatched"], func() -> Array:
		var parts := []
		for k in 7:
			parts.append(_part("slab", Vector3(0.2, 1, 2.6), Vector3((k - 3) * 0.9, 0, 0), SAFETY, Vector3(0, 35, 0)))
		for s: float in [-1.05, 1.05]:
			parts.append(_part("slab", Vector3(6.4, 1, 0.14), Vector3(0, 0, s), SAFETY))
		return parts), _on(Vector3(half * 0.55, 0.032, -2.9)), Color.WHITE)
	if not street:
		return
	for s: float in [-0.3, 0.3]:
		kit.put(_made(["barriers"], func() -> Array:
			var line := PackedVector2Array([Vector2(-0.25, 0), Vector2(-0.22, 0.2), Vector2(-0.1, 0.42), Vector2(-0.08, 0.85), Vector2(0.08, 0.85), Vector2(0.1, 0.42), Vector2(0.22, 0.2), Vector2(0.25, 0)])
			var parts := []
			for k in 3:
				parts.append([CityShapes.sweep(line, PackedFloat32Array([-1.2, 1.2])), _on(Vector3((k - 1) * 2.5, 0, 0)), [Color("d8483b"), WHITE, Color("d8483b")][k]])
			return parts), _on(Vector3(w * s, 0, -4.1)), Color.WHITE)
	kit.put(_made(["yard lamps"], func() -> Array:
		var parts := [_part("jar", Vector3(0.36, MAST_TALL, 0.36), Vector3(0, MAST_TALL * 0.5, 0), Color("9aa0a6")), _part("jar", Vector3(0.9, 0.7, 0.9), Vector3(0, 0.35, 0), SAFETY), _part("jar", Vector3(2.0, 0.12, 2.0), Vector3(0, MAST_TALL - 0.5, 0), IRON)]
		for k in 4:
			var turn := TAU * k / 4.0
			parts.append(_part("box", Vector3(0.9, 0.55, 0.3), Vector3(sin(turn) * 1.0, MAST_TALL, -cos(turn) * 1.0), IRON, Vector3(-25, -90.0 * k, 0)))
		return parts), _on(Vector3(-half - 1.4, 0, -1.7)), Color.WHITE, "plastic")
	for k in 4:
		kit.put(kit.unit("bead"), StreetKit.sized(Vector3(0.7, 0.4, 0.7), Vector3(-half - 1.4 + sin(TAU * k / 4.0) * 1.1, MAST_TALL - 0.18, -1.7 - cos(TAU * k / 4.0) * 1.1)), LAMP, "light", MAIN, Color("fff0d0"))


## The crane that sets them down: its legs on tyres, a cab under the beams, one on the hook.
static func _gantry(kit: RefCounted, x: float, paint: Color, hung: Dictionary) -> void:
	kit.put(_made(["gantry", paint], func() -> Array:
		var parts := []
		var middle := (GANTRY.x + GANTRY.y) * 0.5
		var span := GANTRY.y - GANTRY.x
		for z: float in [GANTRY.x, GANTRY.y]:
			for s: float in [-2.7, 2.7]:
				parts.append(_part("box", Vector3(0.42, GANTRY_TALL - 0.9, 0.42), Vector3(s, GANTRY_TALL * 0.5 + 0.45, z), paint))
				for t: float in [-0.5, 0.5]:
					parts.append(_part("jar", Vector3(0.9, 0.36, 0.9), Vector3(s + t, 0.45, z), Color("1c1c1f"), Vector3(90, 0, 0)))
			parts.append(_part("box", Vector3(6.6, 0.5, 0.4), Vector3(0, 1.1, z), paint.darkened(0.15)))
			parts.append(_part("box", Vector3(5.8, 0.4, 0.3), Vector3(0, GANTRY_TALL - 0.4, z), paint))
			for s: float in [-1.0, 1.0]:
				parts.append(_part("box", Vector3(0.16, 7.2, 0.16), Vector3(s * 1.35, 11.4, z), paint, Vector3(0, 0, s * 22.0)))
		for s: float in [-1.6, 1.6]:
			parts.append(_part("box", Vector3(0.6, 0.9, span + 1.8), Vector3(s, GANTRY_TALL + 0.45, middle), paint))
		parts.append(_part("box", Vector3(3.6, 0.6, 1.8), Vector3(0, GANTRY_TALL + 1.15, middle + 0.4), Color("8f9596")))
		parts.append(_part("box", Vector3(1.3, 1.6, 1.5), Vector3(-2.2, GANTRY_TALL - 0.9, middle - 1.9), WHITE))
		parts.append(_part("box", Vector3(1.34, 0.8, 1.54), Vector3(-2.2, GANTRY_TALL - 0.8, middle - 1.9), Color("35505e")))
		parts.append(_part("box", Vector3(1.0, 1.2, 1.2), Vector3(3.2, 1.9, GANTRY.y), SAFETY))
		# The frame that takes hold of a container, on its ropes.
		parts.append(_part("box", Vector3(5.9, 0.22, 0.5), Vector3(0, 13.95, middle), SAFETY))
		for s: float in [-2.8, 2.8]:
			parts.append(_part("box", Vector3(0.3, 0.2, 2.3), Vector3(s, 13.88, middle), SAFETY))
		for s: float in [-0.9, 0.9]:
			parts.append(_part("box", Vector3(0.06, 1.0, 0.06), Vector3(s, 14.5, middle), IRON))
		return parts), _on(Vector3(x, 0, 0)), Color.WHITE)
	kit.put_face(hung["shape"], _on(hung["at"]), hung["color"], CONTAINER, hung["own"])
	for s: float in [-2.7, 2.7]:
		kit.put(kit.unit("bead"), StreetKit.sized(Vector3(0.5, 0.35, 0.5), Vector3(x + s, GANTRY_TALL - 0.75, GANTRY.y - 0.4)), LAMP, "light", MAIN, Color("fff0d0"))


# --- Tanks and workshops ------------------------------------------------------------------------

static func _tank_body(lot: Dictionary) -> Dictionary:
	var w: float = lot["w"]
	var out := mass(Vector3(w, lot["tall"], w), Vector3(0, 0, w * 0.5), lot["color"])
	out["corners"] = [w * 0.5, w * 0.5, w * 0.5, w * 0.5]
	return out


static func _tank(kit: RefCounted, lot: Dictionary) -> void:
	var w: float = lot["w"]
	var tall: float = lot["tall"]
	var color: Color = lot["color"]
	var own := int(lot["own"])
	var at := Vector3(0, 0, w * 0.5)
	kit.put(CityShapes.extrude(CityShapes.circle(w, 24), 0.0, tall, false), _on(at), color, "plastic")
	kit.put(CityShapes.keep(["tank's roof", w], func() -> Array: return CityShapes.tube(PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0.12, 0), Vector3(0, 0.5, 0), Vector3(0, 1.3, 0)]), PackedFloat32Array([w * 0.5 + 0.2, w * 0.5 + 0.2, w * 0.36, 0.3]), 24, true)), _on(at + Vector3(0, tall - 0.05, 0)), color.darkened(0.12), "plastic")
	for k in 3:  # where the plates are riveted together, and it has wept a little
		kit.put(CityShapes.extrude(CityShapes.circle(w + 0.1, 24), 0.0, 0.12, true, true), _on(at + Vector3(0, tall * (0.25 + 0.25 * k), 0)), color.darkened(0.18), "plastic")
	kit.put(CityShapes.extrude(CityShapes.circle(w + 0.06, 24), 0.0, 1.1, false), _on(at + Vector3(0, tall * 0.56, 0)), [Color("2f6d9e"), Color("c8483b"), Color("d8a02f")][own % 3])
	# A stair that climbs round it with a rail, and a rail round the roof.
	kit.put(_made(["tank stairs", w, tall], func() -> Array:
		var parts := []
		var steps := int(tall / 0.36)
		var rail := PackedVector3Array()
		for k in steps:
			var turn := k * 0.4 / (w * 0.5) + 0.5
			var out := Vector3(sin(turn), 0, -cos(turn))
			parts.append(_part("box", Vector3(0.44, 0.06, 0.8), out * (w * 0.5 + 0.42) + Vector3(0, (k + 1) * tall / steps, 0), IRON, Vector3(0, -rad_to_deg(turn), 0)))
			if k % 4 == 0 or k == steps - 1:
				rail.append(out * (w * 0.5 + 0.8) + Vector3(0, (k + 1) * tall / steps + 0.95, 0))
				parts.append(_part("box", Vector3(0.05, 0.95, 0.05), rail[-1] - Vector3(0, 0.47, 0), SAFETY))
		parts.append([CityShapes.tube(rail, PackedFloat32Array([0.035])), Transform3D.IDENTITY, SAFETY])
		var over := PackedVector3Array()
		for k in 19:
			over.append(Vector3(cos(TAU * k / 18.0) * w * 0.5, tall + 0.95, sin(TAU * k / 18.0) * w * 0.5))
			if k % 2 == 0 and k < 18:
				parts.append(_part("box", Vector3(0.05, 0.95, 0.05), over[-1] - Vector3(0, 0.47, 0), SAFETY))
		parts.append([CityShapes.tube(over, PackedFloat32Array([0.035])), Transform3D.IDENTITY, SAFETY])
		return parts), _on(at), Color.WHITE, "plastic")
	# What goes in and out: a pipe with a wheel to turn, at its foot.
	kit.put(_made(["tank pipes"], func() -> Array: return [_part("jar", Vector3(0.4, 1.4, 0.4), Vector3(0, 0.55, -0.5), PIPES[2], Vector3(90, 0, 0)), _part("jar", Vector3(0.6, 0.3, 0.6), Vector3(0, 0.55, -0.7), Color("50555a"), Vector3(90, 0, 0)), _part("jar", Vector3(0.12, 0.6, 0.12), Vector3(0, 1.0, -0.7), IRON), _part("jar", Vector3(0.55, 0.07, 0.55), Vector3(0, 1.3, -0.7), Color("c8483b")), _part("box", Vector3(1.4, 0.2, 1.4), Vector3(0, 0.1, -0.6), CONCRETE)]), _on(Vector3(0, 0, 0.1)), Color.WHITE, "plastic")
	kit.put(CityShapes.letters("%d" % (own % 9 + 1), 380), _on(Vector3(0, tall * 0.4, -0.14)), IRON)


## A brick workshop under a roof of saw teeth, with north light in each.
static func _workshop_body(lot: Dictionary) -> Dictionary:
	var w: float = lot["w"]
	var d: float = lot["d"]
	var out := mass(Vector3(w, lot["tall"], d), Vector3(0, 0, d * 0.5), lot["color"], PIERS, 2.6, 3.6)
	out["lid"] = {"kind": "saw_z", "rise": 2.0, "eaves": 0.0, "many": maxi(2, roundi(d / 4.5))}
	out["roof"] = Color("8d9295")
	out["roof_look"] = SEAMED
	return out


static func _workshop(kit: RefCounted, lot: Dictionary) -> void:
	var own := dice_of(lot)
	var body := _workshop_body(lot)
	var size: Vector3 = body["size"]
	var color: Color = lot["color"]
	var trim: Color = color.lerp(WHITE, 0.55)
	_walls(kit, body, int(lot["own"]), trim, 0.0)
	_roofed(kit, body, PLAIN, int(lot["own"]), trim)
	var many: int = body["lid"]["many"]
	for k in many:
		kit.put(kit.unit("pane"), Transform3D(Basis.from_scale(Vector3(size.x - 0.6, 1.4, 1)), Vector3(0, size.y + 1.0, k * size.z / many - 0.04)), GLASS, "window", MAIN, Shophouse.LIT[k % 4] if own.randf() < 0.5 else DARK_ROOM)
	_box(kit, Vector3(size.x, 0.35, 0.5), Vector3(0, size.y - 0.1, -0.1), trim)
	# The door, with a smaller one in it for people, a lamp on an arm to either side.
	var x := own.randf_range(-0.2, 0.2) * size.x
	var leaf: Color = kit.color_of(kit.pick_own(own, "awning_colors", ["teal_dark"]))
	for k in 5:
		var pier := (k - 2) * (size.x * 0.25 - 0.125)
		if absf(pier - x) > 2.3:
			_box(kit, Vector3(0.5, size.y, 0.3), Vector3(pier, size.y * 0.5, -0.12), color)
	kit.put(_made(["workshop door", leaf], func() -> Array:
		var parts := [_part("flush", Vector3(3.9, 3.35, 0.1), Vector3(0, 1.67, -0.05), IRON)]
		for k in 2:
			parts.append(_part("flush", Vector3(1.72, 3.1, 0.06), Vector3((k - 0.5) * 1.8, 1.57, -0.11), leaf))
			parts.append(_part("pane", Vector3(1.3, 0.7, 1), Vector3((k - 0.5) * 1.8, 2.55, -0.145), Color("3a5260")))
			for n in 3:
				parts.append(_part("pane", Vector3(1.6, 0.06, 1), Vector3((k - 0.5) * 1.8, 0.4 + n * 0.72, -0.145), leaf.darkened(0.3)))
		parts.append(_part("flush", Vector3(0.8, 1.95, 0.04), Vector3(0.9, 1.0, -0.15), leaf.lightened(0.12)))
		parts.append(_part("bead", Vector3.ONE * 0.1, Vector3(0.6, 1.0, -0.2), Color("c9b27a")))
		return parts), _on(Vector3(x, 0, 0)), Color.WHITE)
	for s: float in [-1.0, 1.0]:
		kit.segment(Vector3(x + s * 2.4, 3.3, 0), Vector3(x + s * 2.4, 3.5, -0.7), 0.06, IRON, "plastic", FINE)
		kit.put(kit.unit("bead"), StreetKit.sized(Vector3(0.36, 0.24, 0.36), Vector3(x + s * 2.4, 3.36, -0.7)), LAMP, "light", MAIN, LAMPLIGHT)
	_box(kit, Vector3(size.x * 0.7, 1.0, 0.14), Vector3(0, 4.3, -0.26), IRON)
	_name(kit, lot["name"], Vector3(0, 4.3, -0.36), size.x * 0.62, 90, WHITE, Color("ffe9c4"))
	# A flue, and what stands before the door.
	kit.put(_made(["flue"], func() -> Array: return [_part("jar", Vector3(0.55, 4.6, 0.55), Vector3(0, 1.6, 0), Color("8f9596")), _part("cone", Vector3(1.0, 0.4, 1.0), Vector3(0, 4.25, 0), Color("6e7378")), _part("jar", Vector3(0.62, 0.1, 0.62), Vector3(0, 2.4, 0), IRON)]), _on(Vector3(-size.x * 0.3, size.y, size.z * 0.55)), Color.WHITE, "plastic")
	kit.put(_made(["tyres"], _tyres), _on(Vector3(signf(-x - 0.01) * (size.x * 0.5 - 1.3), 0, -0.55)) * Transform3D(Basis.from_scale(Vector3(0.62, 0.62, 0.62)), Vector3.ZERO), Color.WHITE, "plastic", FINE)
