extends "res://core/city_parts.gd"
## The houses in gardens of a city's suburbs: a lot of kind "villa" (core/city_lots.gd). Six
## kinds of house (KINDS), each with a garden, a fence and things in it by its own dice, so
## that one can say "the one with the tower and the blue door".
##
## house(lot) works out what stands there: the masses (core/city_parts.gd) are the solid of it
## and what is seen from afar, build() hangs the rest on them. The main house and the wing
## beside it stand where they stand whatever kind it is.

## walls: what they are made of. roof: a hip, a gable or a slope, or none; pitch: how steep;
## panes: a kind of window (_frame). fence: which of FENCES, one of these.
const KINDS := {
	"cottage": {"walls": BOARDS, "pitch": 0.62, "eaves": 0.5, "panes": "sash", "fences": ["picket", "hedge", "picket"]},
	"veranda": {"walls": BOARDS, "pitch": 0.46, "eaves": 0.9, "panes": "shutters", "fences": ["hedge", "picket", "beds"]},
	"modern": {"walls": PLAIN, "pitch": 0.0, "eaves": 0.0, "panes": "wide", "fences": ["wall", "slats", "beds"]},
	"round": {"walls": BANDS, "pitch": 0.0, "eaves": 0.0, "panes": "wide", "fences": ["wall", "hedge"]},
	"tower": {"walls": PLAIN, "pitch": 0.5, "eaves": 0.55, "panes": "shutters", "fences": ["wall", "hedge", "wall"]},
	"wings": {"walls": PLAIN, "pitch": 0.3, "eaves": 0.6, "panes": "wide", "fences": ["slats", "beds", "slats"]},
}
const PALE := [Color("f6f3ea"), Color("efe6d2"), Color("f3ece4")]
const TIMBER := [Color("8c6242"), Color("6d5140"), Color("a57a50")]
const DOORS := [Color("2f6d9e"), Color("c8483b"), Color("1f5f5b"), Color("e0a02f"), Color("7a4b2a"), Color("5b4b7a"), Color("3f7f4d")]
const DRIVES := [Color("cfc6b6"), Color("b8aa96"), Color("c49a7a"), Color("a9a69e")]
const HEDGES := [Color("4c8a3d"), Color("3b7233"), Color("5f9440")]
## What a family has collected, one thing in each garden.
const THINGS := ["hoop", "boat", "washing", "shed", "trampoline", "swing", "dish"]
const FLOOR := 3.1
## What a lawn is like: cut short, long, in the shade, dry.
const LAWNS := [Color("5f8f3f"), Color("527d38"), Color("456c33"), Color("87944a"), Color("6c9443")]
## What grows along the hedge at the back, under the trees there: so much of the garden (m), and its green.
const BED := 2.4
## So far (m) from the end of the garden stand the trees along that hedge, and its near side is.
const TREES := 1.5
const HEDGED := 0.8
const PLANTED := Color("3a5c2d")
const SOIL := Color("6d5a45")


# --- What stands there ------------------------------------------------------------------------

## {kind, side (toward the garage), main, wing, more: the masses besides, door (where along x),
## front, back (of the main house), gate and gate_wide, firm: what is solid of the garden}.
static func house(lot: Dictionary) -> Dictionary:
	var w: float = lot["w"]
	var d: float = lot["d"]
	var own := dice_of(lot)
	var side := 1.0 if own.randf() < 0.5 else -1.0
	var kind: String = KINDS.keys()[mini(int(own.randf() * KINDS.size()), KINDS.size() - 1)]
	var tile: Color = TILES[own.randi() % TILES.size()]
	var floors := 2 if own.randf() < 0.6 else 1
	var spec: Dictionary = KINDS[kind]
	var color: Color = lot["color"]
	var wide := minf(w * 0.52, 9.6)
	var tall := floors * FLOOR + 0.3
	var mx := -side * (w * 0.5 - wide * 0.5 - 1.6)
	var main := mass(Vector3(wide, tall, 7.4), Vector3(mx, 0, 7.6), color, ROOMS, 3.1, 3.2)
	var wing_wide := minf(w - wide - 4.4, 6.4)
	var wing := mass(Vector3(wing_wide, 3.3, 6.0), Vector3(mx + side * (wide + wing_wide) * 0.5, 0, 8.0), color, ROOMS, 3.1, 3.3)
	var front := 3.9
	var out := {"kind": kind, "side": side, "main": main, "wing": wing, "more": [], "door": mx + side * (wide * 0.5 - 1.5), "front": front, "back": 11.3,
		"gate": wing["at"].x, "gate_wide": minf(wing_wide - 0.9, 4.6), "floors": floors, "fence": spec["fences"][own.randi() % spec["fences"].size()], "firm": [], "thing": THINGS[own.randi() % THINGS.size()]}
	var more: Array = out["more"]
	var turned := own.randf() < 0.5
	match kind:
		"cottage":
			main["lid"] = {"kind": "gable_x", "rise": 3.7 * spec["pitch"], "eaves": spec["eaves"]}
			wing["lid"] = {"kind": "gable_z", "rise": wing_wide * 0.5 * spec["pitch"], "eaves": 0.4} if turned else {"kind": "gable_x", "rise": 3.0 * spec["pitch"], "eaves": 0.4}
			# A gable of its own that looks at the street.
			var bay := mass(Vector3(3.4, tall, 5.0), Vector3(mx - side * (wide * 0.5 - 2.1), 0, front + 1.1), color, ROOMS, 3.4, 3.2)
			bay["lid"] = {"kind": "gable_z", "rise": 1.7 * spec["pitch"] * 1.25, "eaves": 0.4}
			more.append(bay)
		"veranda":
			main["lid"] = {"kind": "hip", "rise": 3.7 * spec["pitch"], "eaves": spec["eaves"]}
			wing["lid"] = {"kind": "hip", "rise": minf(wing_wide, 6.0) * 0.5 * spec["pitch"], "eaves": 0.6}
		"modern":
			main["size"].y = FLOOR
			main["color"] = TIMBER[own.randi() % TIMBER.size()] if turned else color
			if floors == 2:
				# The upper floor has slid forward and to one side over the lower one.
				more.append(mass(Vector3(wide * 0.94, FLOOR, 7.8), Vector3(mx + side * 0.7, FLOOR, 7.0), PALE[own.randi() % 3], ROOMS, 4.4, 3.2))
			# Under the roof beside it stands a car; only the store behind it has walls.
			wing["size"] = Vector3(wing_wide, 2.9, 1.9)
			wing["at"].z = 10.0
		"round":
			main["corners"] = [2.6, 2.6, 0.0, 0.0]
			main["look"] = BANDS
			main["bay"] = 2.4
			main["floor"] = 3.2
			wing["corners"] = [1.8 if side < 0.0 else 0.0, 1.8 if side > 0.0 else 0.0, 0.0, 0.0]
			wing["look"] = PLAIN
		"tower":
			main["lid"] = {"kind": "hip", "rise": 3.7 * spec["pitch"], "eaves": spec["eaves"]}
			wing["lid"] = {"kind": "hip", "rise": minf(wing_wide, 6.0) * 0.5 * spec["pitch"], "eaves": 0.4}
			var turret := mass(Vector3(3.1, tall + 2.1, 3.1), Vector3(mx - side * (wide * 0.5 - 1.3), 0, front + 0.6), color.lerp(WHITE, 0.25), ROOMS, 3.1, 3.2)
			turret["lid"] = {"kind": "hip", "rise": 1.5, "eaves": 0.4}
			more.append(turret)
		"wings":
			main["lid"] = {"kind": "up_left" if side > 0.0 else "up_right", "rise": wide * 0.2, "eaves": spec["eaves"]}
			wing["lid"] = {"kind": "up_right" if side > 0.0 else "up_left", "rise": wing_wide * 0.2, "eaves": 0.5}
	# A room built on behind, later, by somebody else.
	var yard := d - 11.0 - 1.0
	if kind != "modern" and yard > 3.6 and own.randf() < 0.55:
		var behind := mass(Vector3(wing_wide * 0.78, 2.8, 3.0), Vector3(wing["at"].x, 0, 12.2), color.lerp(WHITE, 0.35), PLAIN)
		behind["close"] = true
		behind["lid"] = {"kind": "up_right", "rise": 0.35, "eaves": 0.25}
		more.append(behind)
	for one: Dictionary in [main, wing] + more:
		one["roof"] = tile
		one["roof_look"] = TILED
		if kind == "wings" or one.get("close", false):
			one["roof"] = Color("8e979b").lerp(tile, 0.25)
			one["roof_look"] = SEAMED
		elif not one.has("lid"):
			one["roof"] = Color("d9d5cb")
	_garden_firm(out, w, d)
	return out


## Where along x its drive comes out, and how wide that is, for who wants no more of it than that.
static func gate(lot: Dictionary) -> Vector2:
	var w: float = lot["w"]
	var side := 1.0 if dice_of(lot).randf() < 0.5 else -1.0
	var wide := minf(w * 0.52, 9.6)
	var wing_wide := minf(w - wide - 4.4, 6.4)
	return Vector2(-side * (w * 0.5 - wide * 0.5 - 1.6) + side * (wide + wing_wide) * 0.5, minf(wing_wide - 0.9, 4.6))


static func masses(lot: Dictionary) -> Array:
	var made := house(lot)
	return [made["main"], made["wing"]] + made["more"] + made["firm"]


## The openings of the fence along the pavement, and the stretches of fence between them, each
## from x to x.
static func _runs(made: Dictionary, w: float) -> Array[Vector2]:
	var gate: float = made["gate"]
	var half: float = made["gate_wide"] * 0.5 + 0.2
	var door: float = made["door"]
	var gaps: Array[Vector2] = [Vector2(gate - half, gate + half), Vector2(door - 0.9, door + 0.9)]
	if gaps[0].x > gaps[1].x:
		gaps.reverse()
	gaps.append(Vector2(w * 0.5 - 0.35, INF))
	var from := -w * 0.5 + 0.35
	var out: Array[Vector2] = []
	for gap in gaps:
		if gap.x - from > 0.5:
			out.append(Vector2(from, gap.x))
		from = maxf(from, gap.y)
	return out


## Where the thing in the garden stands.
static func _thing_at(made: Dictionary, w: float, d: float) -> Vector3:
	match String(made["thing"]):
		"boat": return Vector3(made["gate"], 0.05, 2.8)
		"shed": return Vector3(float(made["side"]) * (w * 0.5 - 1.5), 0.05, d - 1.5)
	return Vector3(made["wing"]["at"].x, 0.05, d - 1.7)


## What stands behind a house and a trunk may not: the walls with their eaves, what is in the garden.
static func taken_behind(lot: Dictionary) -> Array[Rect2]:
	var w: float = lot["w"]
	var d: float = lot["d"]
	var made := house(lot)
	var out: Array[Rect2] = []
	for m: Dictionary in [made["main"], made["wing"]] + made["more"]:
		out.append(Rect2((m["at"] as Vector3).x - m["size"].x * 0.5, (m["at"] as Vector3).z - m["size"].z * 0.5, m["size"].x, m["size"].z).grow(1.1))
	var thing: Vector2 = {"shed": Vector2(2.4, 1.9), "trampoline": Vector2(2.6, 2.6), "swing": Vector2(2.8, 1.8), "washing": Vector2(4.2, 1.6)}.get(made["thing"], Vector2.ZERO)
	var behind: Dictionary = _grounds(made, w, d, _dice(_garden_dice(lot)))["behind"]
	for one: Array in [[_thing_at(made, w, d), thing], [behind["at"], behind["room"]]]:
		if (one[1] as Vector2).x > 0.0:
			out.append(Rect2(Vector2((one[0] as Vector3).x, (one[0] as Vector3).z) - (one[1] as Vector2) * 0.5, one[1]).grow(0.2))
	return out


## Where along x a tree can stand by the hedge at the back, as near as may be to `x`: NAN if nowhere.
static func room_for_a_tree(lot: Dictionary, taken: Array[Rect2], x: float) -> float:
	var most := float(lot["w"]) * 0.5 - 1.2  # (a hedge goes along the sides too)
	for k in 24:
		var there := clampf(x, -most, most) + ceilf(k * 0.5) * 0.7 * (1.0 if k % 2 == 0 else -1.0)
		if absf(there) <= most and not taken.any(func(one: Rect2) -> bool: return one.has_point(Vector2(there, float(lot["d"]) - TREES))):
			return there
	return NAN


## Masonry and timber stop whoever runs into them; a hedge or a row of pickets does not.
static func _garden_firm(made: Dictionary, w: float, d: float) -> void:
	var firm: Array = made["firm"]
	if made["fence"] in ["wall", "slats"]:
		for run in _runs(made, w):
			firm.append(_firm(Vector3(run.y - run.x, 0.95, 0.24), Vector3((run.x + run.y) * 0.5, 0, 0.45)))
		firm.append(_firm(Vector3(0.16, 1.5, d - 1.0), Vector3(-w * 0.5 + 0.3, 0, d * 0.5 + 0.4)))
		firm.append(_firm(Vector3(w - 0.4, 1.5, 0.16), Vector3(0, 0, d - 0.3)))
	var firm_things := {"boat": Vector3(1.9, 1.8, 4.4), "shed": Vector3(2.0, 2.2, 1.5), "trampoline": Vector3(2.2, 0.8, 2.2)}
	if made["kind"] == "modern" and made["thing"] == "boat":
		made["thing"] = "dish"  # (that is where the car is)
	if firm_things.has(made["thing"]):
		firm.append(_firm(firm_things[made["thing"]], _thing_at(made, w, d)))
	if made["kind"] == "modern":
		var gate: float = made["gate"]
		var roof := mass(Vector3(made["wing"]["size"].x + 0.3, 0.22, 6.6), Vector3(gate, 2.8, 7.7), WHITE)
		roof["solid"] = false  # (and drawn by _entrance)
		firm.append(roof)
		for side: float in [-1.0, 1.0]:
			firm.append(_firm(Vector3(0.16, 2.8, 0.16), Vector3(gate + side * (made["wing"]["size"].x * 0.5 - 0.3), 0, 5.2)))
		firm.append(_firm(Vector3(1.8, 1.35, 4.2), Vector3(gate, 0, 6.8)))


# --- Up close ---------------------------------------------------------------------------------

static func build(kit: RefCounted, lot: Dictionary) -> void:
	var made := house(lot)
	var own := dice_of(lot)
	own.seed = hash([int(lot["own"]), "looks"])
	var color: Color = lot["color"]
	var trim: Color = WHITE if color.get_luminance() < 0.86 else [Color("6c5a4a"), Color("4f6f70"), Color("7d8c6a")][own.randi() % 3]
	var accent: Color = DOORS[own.randi() % DOORS.size()]
	kit.in_turn(_shell.bind(kit, made, int(lot["own"]), trim))
	kit.in_turn(_openings.bind(kit, made, trim, accent, own.randi()))
	kit.in_turn(_entrance.bind(kit, made, trim, accent, own.randi()))
	kit.in_turn(_garden.bind(kit, made, float(lot["w"]), float(lot["d"]), _garden_dice(lot)))
	own.randi()  # (what the garden once took)
	kit.in_turn(_things.bind(kit, made, float(lot["w"]), float(lot["d"]), own.randi()))


## Walls and roofs.
static func _shell(kit: RefCounted, made: Dictionary, own: int, trim: Color) -> void:
	var kind: String = made["kind"]
	var stuff: int = KINDS[kind]["walls"]
	if stuff == BOARDS and own % 3 == 0:
		stuff = PLAIN  # (somebody has had it plastered)
	var main: Dictionary = made["main"]
	for m: Dictionary in [made["main"], made["wing"]] + made["more"]:
		var size: Vector3 = m["size"]
		var top := (m["at"] as Vector3) + Vector3(0, size.y, 0)
		if stuff == BANDS and m["look"] == BANDS:
			_walls(kit, m, own, trim, 0.55)
			_ledges(kit, m, 3.2, 0.42, 0.14, trim)
			_ledges(kit, m, size.y - 1.4, 0.1, 0.1, trim)
			continue
		var here := BOARDS if kind == "modern" and is_same(m, main) and m["color"] in TIMBER else (PLAIN if stuff == BANDS or m.get("close", false) else stuff)
		_clad(kit, m, here, own)
		if m.has("lid"):
			_roofed(kit, m, here, own, trim)
		elif kind == "modern" and is_same(m, made["wing"]):
			continue  # (the roof of the car port)
		else:
			kit.put(CityShapes.extrude(outline(m, 0.3 if kind == "modern" else 0.12), -0.1, 0.32, true, true), _on(top), trim if stuff == BANDS else WHITE)
	var at: Vector3 = main["at"]
	var high: float = main["size"].y
	var side: float = made["side"]
	match kind:
		"cottage", "tower":
			# A chimney of brick at the end away from the garage, its pots on it.
			var foot := Vector3(at.x - side * main["size"].x * 0.27, high, at.z + 1.5)
			kit.put(_made(["chimney of a house"], func() -> Array: return [_part("box", Vector3(0.9, 2.9, 0.62), Vector3(0, 1.45, 0), Color("a8573f")), _part("box", Vector3(1.08, 0.16, 0.8), Vector3(0, 2.8, 0), Color("d8c9b4")),
				_part("jar", Vector3(0.26, 0.4, 0.26), Vector3(-0.2, 3.05, 0), Color("b9623f")), _part("jar", Vector3(0.26, 0.5, 0.26), Vector3(0.2, 3.1, 0), Color("b9623f"))]), _on(foot), Color.WHITE)
		"veranda", "round":
			# The sun heats the water.
			var foot := Vector3(at.x + side * 1.2, high + (0.8 if kind == "veranda" else 0.35), at.z + (2.2 if kind == "veranda" else 1.0))
			kit.put(_made(["water heater"], _heater), _on(foot) * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO), Color.WHITE, "plastic")
		"modern":
			var roof: Dictionary = made["more"][0] if made["floors"] == 2 else main
			var foot: Vector3 = roof["at"] + Vector3(0, roof["size"].y + 0.3, 0)
			for k in 3:
				kit.put(_made(["sun panels"], _sun_panels), _on(foot + Vector3((k - 1) * 2.2, 0, 1.2)), Color.WHITE, "plastic")


static func _heater() -> Array:
	return [_part("box", Vector3(1.7, 0.07, 1.6), Vector3(0, 0.55, -0.1), Color("22324a"), Vector3(-28, 0, 0)), _part("cylinder", Vector3(0.5, 1.9, 0.5), Vector3(0, 1.05, 0.75), Color("d5dadc"), Vector3(0, 0, 90)),
		_part("box", Vector3(1.5, 0.9, 0.08), Vector3(0, 0.45, 0.75), Color("8d9297"))]


## Windows on every floor of every side that has room for one, and who is at home.
static func _openings(kit: RefCounted, made: Dictionary, trim: Color, accent: Color, dice: int) -> void:
	var own := _dice(dice)
	var kind: String = made["kind"]
	var panes: String = KINDS[kind]["panes"]
	var side: float = made["side"]
	var main: Dictionary = made["main"]
	var size: Vector3 = main["size"]
	var home := own.randf() < 0.8
	var frame: Color = [IRON, trim, TIMBER[1]][own.randi() % 3] if panes == "wide" else trim
	var wide: float = {"sash": 1.25, "shutters": 1.15, "wide": 2.3}[panes]
	var tall := 1.55 if panes == "wide" else 1.4
	# Which end of the house has something before it: there are no windows behind that.
	var taken := kind == "cottage" or kind == "tower"
	var outer := 3 if side > 0.0 else 1  # (the side away from the garage)
	if kind != "round":
		for f in int(size.y / FLOOR + 0.1):
			var y := f * FLOOR + 1.7
			var lit := home and own.randf() < (0.8 if f == 0 else 0.45)
			for k in 2:
				# (The door is under the one on its own side.)
				var x := side * (size.x * 0.5 - 1.6) * (1.0 if k == 0 else -1.0)
				if (k == 0 and f == 0) or (k == 1 and taken):
					continue
				_window(kit, main, 0, x, y, wide, tall, panes, frame, accent, lit)
			if size.x > 7.0 and not taken:
				_window(kit, main, 0, -side * 0.35, y, wide * 0.8, tall, panes, frame, accent, lit)
			elif taken:
				_window(kit, main, 0, side * 0.55, y, wide, tall, panes, frame, accent, lit)
			for k in 2:
				_window(kit, main, 2, (k - 0.5) * size.x * 0.52, y, wide, tall, panes, frame, accent, lit)
			_window(kit, main, outer, -1.7 if outer == 3 else 1.7, y, 1.1, tall, panes, frame, accent, lit)
			if f == 1:
				_window(kit, main, 4 - outer, 0.0, y, 1.1, tall, panes, frame, accent, false)
	for m: Dictionary in made["more"]:
		if m.get("close", false):
			_window(kit, m, 2, 0.0, 1.6, 1.5, 1.2, "wide", frame, accent, home)
			continue
		var floors := int(m["size"].y / FLOOR + 0.1)  # (a Vector3 has 3.1 as a little less)
		for f in floors:
			var y := f * FLOOR + 1.7
			var lit := home and own.randf() < 0.6
			match kind:
				"cottage":
					_window(kit, m, 0, 0.0, y, 2.0, 1.5, "sash", frame, accent, lit)
				"tower":
					for k: int in [0, outer]:
						_window(kit, m, k, 0.0, y + (0.5 if f == floors - 1 else 0.0), 1.0, 1.7, "sash", frame, accent, lit)
				"modern":
					# From wall to wall, and round the corner.
					_window(kit, m, 0, -side * 1.6, y, m["size"].x * 0.5, 2.0, "wide", frame, accent, lit)
					_window(kit, m, 0, side * (m["size"].x * 0.5 - 1.3), y, 1.0, 2.0, "wide", frame, accent, lit)
					_window(kit, m, 2, 0.0, y, 3.4, 1.8, "wide", frame, accent, lit)
					_window(kit, m, outer, 1.6 if outer == 3 else -1.6, y, 2.2, 1.8, "wide", frame, accent, lit)
	if kind == "cottage":
		# A round one under the gable.
		var bay: Dictionary = made["more"][0]
		kit.put(_made(["round window", trim], func() -> Array: return [_part("disc", Vector3(0.85, 0.85, 1.0), Vector3(0, 0, -0.05), trim), _part("disc", Vector3(0.62, 0.62, 1.0), Vector3(0, 0, -0.07), Color("2c4452"))]),
			_side(bay, 0) * _on(Vector3(0, bay["size"].y + 0.35, 0)), Color.WHITE)
	# The garage: a door in the front of the wing, a window at the back of it.
	var wing: Dictionary = made["wing"]
	_window(kit, wing, 2, wing["size"].x * 0.18, 1.7, 1.3, 1.1, "sash", frame, accent, false)
	if kind != "modern":
		var leaf: Color = [Color("e4e1d8"), trim, accent.lerp(WHITE, 0.2), Color("8c6242")][own.randi() % 4]
		var fit: float = made["gate_wide"] / 4.6
		kit.put(_made(["garage door", leaf], _garage_door.bind(leaf)), _side(wing, 0) * Transform3D(Basis.from_scale(Vector3(fit, 1, 1)), Vector3.ZERO), Color.WHITE)


## One window of a side of a mass, its middle at x, y of it.
static func _window(kit: RefCounted, m: Dictionary, k: int, x: float, y: float, wide: float, tall: float, panes: String, trim: Color, accent: Color, lit: bool) -> void:
	var w := snappedf(wide, 0.1)
	var h := snappedf(tall, 0.1)
	var on := _side(m, k) * _on(Vector3(x, y, 0))
	kit.put(_made(["window", w, h, panes, trim, accent if panes == "shutters" else Color.BLACK], _frame.bind(w, h, panes, trim, accent)), on, Color.WHITE)
	var glow: Color = Shophouse.LIT[absi(int(y * 7.0 + x * 13.0)) % 4] if lit else DARK_ROOM
	kit.put(kit.unit("pane"), on * Transform3D(Basis.from_scale(Vector3(w, h, 1)), Vector3(0, 0, -0.095)), GLASS, "window", MAIN, glow)


## A frame with a sill under it and bars across it (the glass is not part of it).
static func _frame(w: float, h: float, panes: String, trim: Color, accent: Color) -> Array:
	var parts := [_part("flush", Vector3(w + 0.22, h + 0.22, 0.09), Vector3(0, 0, -0.045), trim), _part("flush", Vector3(w + 0.42, 0.09, 0.22), Vector3(0, -h * 0.5 - 0.13, -0.11), trim)]
	match panes:
		"wide":
			for k in maxi(1, roundi(w / 1.1) - 1):
				var count := maxi(2, roundi(w / 1.1))
				parts.append(_part("pane", Vector3(0.06, h, 1), Vector3((float(k + 1) / count - 0.5) * w, 0, -0.105), trim))
		_:
			parts.append(_part("pane", Vector3(0.06, h, 1), Vector3(0, 0, -0.105), trim))
			parts.append(_part("pane", Vector3(w, 0.06, 1), Vector3(0, h * 0.12, -0.105), trim))
	if panes == "shutters":
		for s: float in [-1.0, 1.0]:
			parts.append(_part("flush", Vector3(0.42, h + 0.1, 0.07), Vector3(s * (w * 0.5 + 0.34), 0, -0.035), accent))
			for k in 4:
				parts.append(_part("pane", Vector3(0.32, 0.05, 1), Vector3(s * (w * 0.5 + 0.34), (k - 1.5) * h * 0.22, -0.078), accent.darkened(0.3)))
	return parts


static func _garage_door(leaf: Color) -> Array:
	var parts := [_part("flush", Vector3(4.9, 2.55, 0.08), Vector3(0, 1.27, -0.04), leaf.lerp(WHITE, 0.5)), _part("flush", Vector3(4.6, 2.35, 0.06), Vector3(0, 1.17, -0.08), leaf)]
	for row in 4:
		parts.append(_part("pane", Vector3(4.6, 0.05, 1), Vector3(0, 0.55 + row * 0.55, -0.115), leaf.darkened(0.28)))
		if row == 3:
			for k in 4:
				parts.append(_part("pane", Vector3(0.8, 0.3, 1), Vector3((k - 1.5) * 1.1, 2.0, -0.12), Color("33444f")))
	return parts


## The door, and what is over it: a porch, a veranda, a slab, a row of arches.
static func _entrance(kit: RefCounted, made: Dictionary, trim: Color, accent: Color, dice: int) -> void:
	var own := _dice(dice)
	var main: Dictionary = made["main"]
	var size: Vector3 = main["size"]
	var mx: float = main["at"].x
	var front: float = made["front"]
	var door: float = made["door"]
	var side: float = made["side"]
	kit.put(_made(["front door", accent, trim], _door.bind(accent, trim)), _on(Vector3(door, 0, front)), Color.WHITE)
	kit.put(kit.unit("bead"), Transform3D(Basis.from_scale(Vector3.ONE * 0.24), Vector3(door - 0.85, 2.1, front - 0.2)), LAMP, "light", MAIN, LAMPLIGHT)
	match String(made["kind"]):
		"cottage":
			var from := mx - side * (size.x * 0.5 - 3.9)
			var to := mx + side * size.x * 0.5
			_porch(kit, minf(from, to), maxf(from, to), front, 1.7, main["roof"], trim, door)
		"veranda":
			_porch(kit, mx - size.x * 0.5 - 0.1, mx + size.x * 0.5 + 0.1, front, 2.3, main["roof"], trim, door)
		"tower":
			# Three arches with a roof of tiles on them.
			var from := mx - side * (size.x * 0.5 - 2.9)
			var to := mx + side * size.x * 0.5
			var long := absf(to - from)
			var wall := CityShapes.keep(["loggia", snappedf(long, 0.02)], func() -> Array:
				var holes := []
				var each := (long - 0.4) / 3.0
				for k in 3:
					holes.append({"x0": -long * 0.5 + 0.4 + k * each, "x1": -long * 0.5 + (k + 1) * each, "y0": 0.0, "y1": 2.45, "rise": (each - 0.4) * 0.42})
				return StreetKit.joined(CityShapes.wall(-long * 0.5, long * 0.5, 0.0, 2.85, holes, 0.35).map(func(part: Array) -> Array: return [part, Transform3D.IDENTITY, Color.WHITE])).slice(0, 2))
			kit.put(wall, _on(Vector3((from + to) * 0.5, 0, front - 1.6)), main["color"])
			_box(kit, Vector3(0.3, 2.85, 1.3), Vector3(to - side * 0.15, 1.42, front - 0.65), main["color"])
			_awning_roof(kit, minf(from, to) - 0.2, maxf(from, to) + 0.2, front, 1.9, main["roof"], trim)
			_box(kit, Vector3(long, 0.14, 1.7), Vector3((from + to) * 0.5, 0.07, front - 0.85), PAVING.darkened(0.12))
		"round":
			kit.put(CityShapes.keep(["round canopy"], func() -> Array: return CityShapes.extrude(CityShapes.plan(3.0, 2.2, [1.0, 1.0, 0.0, 0.0]), 0.0, 0.2, true, true)), _on(Vector3(door - side * 0.4, 2.65, front - 1.0)), trim)
			kit.put(kit.unit("drum"), Transform3D(Basis.from_scale(Vector3(0.24, 2.65, 0.24)), Vector3(door - side * 1.5, 1.32, front - 1.6)), trim)
			_box(kit, Vector3(0.5, size.y + 1.6, 0.9), Vector3(door + side * 0.95, (size.y + 1.6) * 0.5, front - 0.15), accent)
			for k in 2:  # portholes
				kit.put(_made(["porthole", trim], func() -> Array: return [_part("disc", Vector3(0.9, 0.9, 1), Vector3(0, 0, -0.03), trim), _part("disc", Vector3(0.66, 0.66, 1), Vector3(0, 0, -0.05), Color("2c4452"))]),
					_side(made["wing"], 0) * _on(Vector3(side * (made["wing"]["size"].x * 0.5 - 2.4 - k * 1.2), 2.86, 0)), Color.WHITE, "paint", FINE)
		"modern":
			var wing: Dictionary = made["wing"]
			var gate: float = made["gate"]
			_box(kit, Vector3(wing["size"].x + 0.3, 0.22, 6.6), Vector3(gate, 2.91, 7.7), WHITE)
			for s: float in [-1.0, 1.0]:
				_box(kit, Vector3(0.14, 2.8, 0.14), Vector3(gate + s * (wing["size"].x * 0.5 - 0.3), 1.4, 5.2), IRON)
			var cover: Color = [Color("8d9aa3"), Color("4f6f86"), Color("b9b0a0")][own.randi() % 3]
			kit.put(_made(["covered car", cover], _covered_car.bind(cover)), _on(Vector3(gate, 0.05, 6.8)), Color.WHITE)
			if made["floors"] == 1:
				_box(kit, Vector3(3.2, 0.16, 1.8), Vector3(door, 2.6, front - 0.8), WHITE)
			for k in 7:  # slats that screen the door
				_box(kit, Vector3(0.09, FLOOR - 0.1, 0.2), Vector3(door + side * (0.85 + k * 0.1), FLOOR * 0.5, front - 0.3), TIMBER[0], "paint", FINE)
		"wings":
			# Beams and a creeper on them.
			var shape := _made(["pergola", trim], func() -> Array:
				var parts := [_part("box", Vector3(0.16, 2.6, 0.16), Vector3(-1.7, 1.3, -1.7), trim), _part("box", Vector3(0.16, 2.6, 0.16), Vector3(1.7, 1.3, -1.7), trim), _part("box", Vector3(3.8, 0.16, 0.14), Vector3(0, 2.62, -1.7), trim)]
				for k in 8:
					parts.append(_part("box", Vector3(0.08, 0.14, 2.2), Vector3((k - 3.5) * 0.5, 2.75, -1.05), trim))
				return parts)
			kit.put(shape, _on(Vector3(door - side * 0.4, 0, front)), Color.WHITE)
			# Timber between the windows, and upstairs a balcony in front of them.
			var wood: Color = TIMBER[own.randi() % TIMBER.size()]
			var from := mx - side * (size.x * 0.5 - 0.35)
			var to := mx + side * (size.x * 0.5 - 2.9)
			for f in made["floors"]:
				_clad(kit, mass(Vector3(absf(to - from), 1.9, 0.06), Vector3((from + to) * 0.5, f * FLOOR + 0.75, front), wood), BOARDS, 7)
			if made["floors"] == 2:
				var wide := snappedf(absf(to - from), 0.1)
				kit.put(_made(["slatted balcony", wide, wood], func() -> Array:
					var parts := [_part("box", Vector3(wide + 0.3, 0.18, 1.3), Vector3(0, 0, -0.65), WHITE), _part("box", Vector3(wide + 0.3, 0.08, 0.1), Vector3(0, 1.0, -1.25), wood)]
					for k in int(wide / 0.28) + 1:
						for turn: float in [0.0, 180.0]:
							parts.append(_part("pane", Vector3(0.09, 0.95, 1), Vector3(k * 0.28 - wide * 0.5, 0.52, -1.25), wood, Vector3(0, turn, 0)))
					for s: float in [-0.5, 0.5]:
						parts.append(_part("box", Vector3(0.05, 0.9, 1.2), Vector3(s * (wide + 0.24), 0.52, -0.65), wood))
					return parts), _on(Vector3((from + to) * 0.5, FLOOR + 0.05, front)), Color.WHITE)
			kit.put(_shrub(2), _on(Vector3(door - side * 2.1, 2.7, front - 1.6)) * Transform3D(Basis.from_scale(Vector3(1.6, 0.5, 1.1)), Vector3.ZERO), Color.WHITE, "foliage")


static func _door(accent: Color, trim: Color) -> Array:
	return [_part("flush", Vector3(1.35, 2.4, 0.1), Vector3(0, 1.2, -0.05), trim), _part("flush", Vector3(1.05, 2.16, 0.06), Vector3(0, 1.12, -0.11), accent),
		_part("pane", Vector3(0.36, 0.8, 1), Vector3(-0.22, 1.55, -0.145), Color("3a5260")), _part("pane", Vector3(0.36, 0.8, 1), Vector3(0.22, 1.55, -0.145), Color("3a5260")),
		_part("pane", Vector3(0.8, 0.7, 1), Vector3(0, 0.6, -0.145), accent.darkened(0.22)), _part("bead", Vector3.ONE * 0.09, Vector3(0.42, 1.05, -0.18), Color("c9b27a")),
		_part("box", Vector3(1.7, 0.16, 0.7), Vector3(0, 0.08, -0.42), PAVING.darkened(0.1))]


## A car under its cover, its nose toward the street.
static func _covered_car(cover: Color) -> Array:
	var line := PackedVector2Array([Vector2(-2.15, 0.12), Vector2(-2.2, 0.68), Vector2(-1.1, 0.88), Vector2(-0.5, 1.34), Vector2(0.95, 1.36), Vector2(1.6, 0.98), Vector2(2.15, 0.9), Vector2(2.15, 0.12)])
	return [[CityShapes.sweep(line, PackedFloat32Array([-0.88, 0.88]), true), Transform3D.IDENTITY, cover], _part("box", Vector3(1.8, 0.1, 0.5), Vector3(0, 0.2, 1.3), cover.darkened(0.3)), _part("box", Vector3(1.8, 0.1, 0.5), Vector3(0, 0.2, -1.3), cover.darkened(0.3))]


## A roof that leans on the house from x0 to x1, `deep` out from it.
static func _awning_roof(kit: RefCounted, x0: float, x1: float, front: float, deep: float, color: Color, trim: Color) -> void:
	var wide := snappedf(x1 - x0, 0.02)
	var made := CityShapes.keep(["leaning roof", wide, deep], func() -> Array:
		var roof := Slopes.new()
		var edges := Slopes.new()
		var a := Vector3(-wide * 0.5, 3.35, 0)
		var b := Vector3(wide * 0.5, 3.35, 0)
		var c := Vector3(wide * 0.5, 2.8, -deep)
		var e := Vector3(-wide * 0.5, 2.8, -deep)
		var down := Vector3(0, THICK, 0)
		roof.add([a, b, c, e], Vector3(0, 1, -0.3))
		edges.add([a - down, b - down, c - down, e - down], Vector3(0, -1, 0.3))
		edges.edge(c, e, Vector3.FORWARD)
		edges.edge(b, c, Vector3.RIGHT)
		edges.edge(e, a, Vector3.LEFT)
		return [roof.shape(), [edges.v, edges.n]])
	var on := _on(Vector3((x0 + x1) * 0.5, 0, front))
	kit.put_face(made[0], on, color, TILED, 5)
	kit.put(made[1], on, trim)


## A porch: that roof, posts, a rail between them but for where one goes in, a floor.
static func _porch(kit: RefCounted, x0: float, x1: float, front: float, deep: float, color: Color, trim: Color, door: float) -> void:
	_awning_roof(kit, x0 - 0.2, x1 + 0.2, front, deep + 0.3, color, trim)
	var wide := x1 - x0
	var bays := maxi(2, roundi(wide / 2.1))
	var way_in := clampi(int((door - x0) / wide * bays), 0, bays - 1)
	var made := _made(["porch", bays, way_in, deep, trim], func() -> Array:
		var parts := []
		for k in bays + 1:
			var x := lerpf(0.1, bays * 2.0 - 0.1, float(k) / bays)
			parts.append(_part("box", Vector3(0.15, 2.7, 0.15), Vector3(x, 1.45, 0.1), trim))
			for s: float in [-1.0, 1.0]:
				if k + s >= 0 and k + s <= bays:
					parts.append(_part("box", Vector3(0.5, 0.09, 0.08), Vector3(x + s * 0.22, 2.5, 0.1), trim, Vector3(0, 0, -s * 42.0)))
			if k < bays and k != way_in:
				parts.append(_part("box", Vector3(1.9, 0.08, 0.09), Vector3(x + 1.0, 1.05, 0.1), trim))
				for n in 6:
					parts.append(_part("pane", Vector3(0.05, 0.78, 1), Vector3(x + 0.25 + n * 0.3, 0.64, 0.1), trim))
		return parts)
	kit.put(made, Transform3D(Basis.from_scale(Vector3(wide / (bays * 2.0), 1, 1)), Vector3(x0, 0, front - deep)), Color.WHITE)
	_box(kit, Vector3(wide, 0.18, deep + 0.1), Vector3((x0 + x1) * 0.5, 0.09, front - deep * 0.5), TIMBER[0])


# --- The garden ---------------------------------------------------------------------------------

static func _garden_dice(lot: Dictionary) -> int:
	return hash([int(lot["own"]), "garden"])


## What one sees of a garden from any distance: the color of its hedge and its lawn, its drive (in two
## strips for the wheels, or all of it), the small tree beside the house: {at, tall, which}, or none, and
## what is "behind" the house: {what: "pool" (size, bean), "table" or "rows" of vegetables, or "none", at,
## room: the ground it takes}.
static func _grounds(made: Dictionary, w: float, d: float, own: RandomNumberGenerator) -> Dictionary:
	var out := {"hedge": HEDGES[own.randi() % HEDGES.size()],
		"lawn": (LAWNS[own.randi() % LAWNS.size()] as Color).lerp(LAWNS[own.randi() % LAWNS.size()], own.randf() * 0.5),
		"drive": DRIVES[own.randi() % DRIVES.size()], "deep": 10.0 if made["kind"] == "modern" else 5.1,
		"strips": own.randf() < 0.35 and made["kind"] != "modern", "tree": {}}
	if own.randf() < 0.55:
		out["tree"] = {"at": Vector3(-float(made["side"]) * (w * 0.5 - 1.5), 0, 1.9), "which": own.randi() % 4, "tall": own.randf_range(1.5, 2.1)}
	var back: float = made["back"]
	var yard := d - back - 1.0
	var mx: float = made["main"]["at"].x
	var luck := own.randf()
	if luck < 0.55 and yard > 3.8:
		# (It ends short of the trees along the hedge.)
		var size := Vector2(minf(made["main"]["size"].x - 1.0, 7.5), minf(yard - 1.8, 4.0)).snappedf(0.5)
		out["behind"] = {"what": "pool", "at": Vector3(mx, 0, back + 0.8 + size.y * 0.5), "size": size, "room": size + Vector2(1.6, 1.0), "bean": own.randf() < 0.5}
	elif luck < 0.75 and yard > 3.8:
		out["behind"] = {"what": "rows", "at": Vector3(mx, 0, back + 1.9), "room": PATCH}
	else:
		# (Its paving ends where the hedge begins, and where there is no room for the chairs is no table.)
		var left := d - HEDGED - back
		var paved := Vector2(TERRACE.x, minf(TERRACE.y, left))
		out["behind"] = {"what": "table" if left > CHAIRS else "none", "at": Vector3(mx + own.randf_range(-1.5, 1.5), 0, back + minf(left - paved.y * 0.5, 2.2)), "room": paved if left > CHAIRS else Vector2.ZERO}
	return out


## The lawn of a lot in strips from the pavement to the hedge at the back: [from, to, color] each. In the
## shade of the house and of the trees behind it the green is another one.
static func _lawn(made: Dictionary, d: float, looks: Dictionary) -> Array:
	var lawn: Color = looks["lawn"]
	var front: float = float(made["front"]) - 1.0
	var back: float = made["back"]
	var bed := maxf(back, d - BED)  # (in a short garden it begins at the house)
	return [[0.0, front, lawn], [front, back, lawn.lerp(PLANTED, 0.6)], [back, bed, lawn.lerp(LAWNS[1], 0.4)], [bed, d, PLANTED]].filter(func(strip: Array) -> bool: return strip[1] - strip[0] > 0.05)


## The same garden from across the city: [[which of core/city_far.gd's shapes, where, color, whether it is
## seen from everywhere]]. Its lawn, its drive and its path, what is behind the house, and what is round it.
static func garden_from_afar(lot: Dictionary) -> Array:
	var made := house(lot)
	var w: float = lot["w"]
	var d: float = lot["d"]
	var looks := _grounds(made, w, d, _dice(_garden_dice(lot)))
	var on := func(size: Vector3, at: Vector3, turn := 0.0) -> Transform3D:
		return _on(at) * Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(size), Vector3.ZERO)
	var out := []
	for strip: Array in _lawn(made, d, looks):
		out.append(["mat", on.call(Vector3(w - 0.1, 0.1, strip[1] - strip[0]), Vector3(0, 0.02, (strip[0] + strip[1]) * 0.5)), strip[2], true])
	out.append(["mat", on.call(Vector3(made["gate_wide"], 0.1, looks["deep"]), Vector3(made["gate"], 0.08, float(looks["deep"]) * 0.5)), looks["drive"], false])
	out.append(["mat", on.call(Vector3(1.2, 0.1, made["front"]), Vector3(made["door"], 0.08, float(made["front"]) * 0.5)), PAVING.darkened(0.1), false])
	var behind: Dictionary = looks["behind"]
	var there: Vector3 = behind["at"]
	match String(behind["what"]):
		"pool":
			var size: Vector2 = behind["size"]
			out.append(["mat", on.call(Vector3(size.x + 1.4, 0.1, size.y + 0.9), there + Vector3(0, 0.08, 0)), PAVING.lightened(0.2), false])
			out.append(["mat", on.call(Vector3(size.x - 0.4, 0.1, size.y - 0.3), there + Vector3(0, 0.2, 0)), POOL, false])
		"rows":
			out.append(["mat", on.call(Vector3(PATCH.x, 0.1, PATCH.y), there + Vector3(0, 0.08, 0)), SOIL.lerp(PLANTED, 0.35), false])
		"table":
			out.append(["mat", on.call(Vector3(behind["room"].x, 0.1, behind["room"].y), there + Vector3(0, 0.08, 0)), looks["drive"], false])
	var fence: String = made["fence"]
	var walled := fence == "wall" or fence == "slats"
	var round_it: Color = TIMBER[0].lerp(Color("a8a398"), 0.3) if walled else looks["hedge"]
	var thick := 0.12 if walled else 0.75
	out.append(["bar", on.call(Vector3(w - 0.4, 1.4, thick), Vector3(0, 0, d - 0.35)), round_it, true])
	out.append(["bar", on.call(Vector3(d - 1.2, 1.3, thick), Vector3(-w * 0.5 + 0.35, 0, d * 0.5 + 0.3), PI * 0.5), round_it, true])
	var front: Array = {"hedge": [0.95, 0.75, looks["hedge"]], "picket": [0.85, 0.06, WHITE], "wall": [0.8, 0.28, PALE[0]], "slats": [1.0, 0.1, TIMBER[0]]}.get(fence, [0.6, 0.8, looks["hedge"]])
	for run in _runs(made, w):
		out.append(["bar", on.call(Vector3(run.y - run.x, front[0], front[1]), Vector3((run.x + run.y) * 0.5, 0, 0.45)), front[2], false])
	if not (looks["tree"] as Dictionary).is_empty():
		out.append(["lump", on.call(Vector3(2.4, 2.4, 2.4), (looks["tree"]["at"] as Vector3) + Vector3(0, float(looks["tree"]["tall"]) + 0.7, 0)), StreetTrees.LEAF_DARK.lerp(StreetTrees.LEAF_LIGHT, 0.5), false])
	return out


## The lawn, the drive and the path, what is round it, what grows in it, and the pool.
static func _garden(kit: RefCounted, made: Dictionary, w: float, d: float, dice: int) -> void:
	var own := _dice(dice)
	var gate: float = made["gate"]
	var gate_wide: float = made["gate_wide"]
	var door: float = made["door"]
	var front: float = made["front"]
	var side: float = made["side"]
	var fence: String = made["fence"]
	var looks := _grounds(made, w, d, own)
	var hedge: Color = looks["hedge"]
	for strip: Array in _lawn(made, d, looks):
		kit.put(kit.unit("slab"), Transform3D(Basis.from_scale(Vector3(w - 0.1, 1, strip[1] - strip[0])), Vector3(0, 0.045, (strip[0] + strip[1]) * 0.5)), strip[2], "foliage")
	# The drive goes up to the garage: all of it, or two strips for the wheels.
	var drive: Color = looks["drive"]
	var deep: float = looks["deep"]
	if looks["strips"]:
		for s: float in [-1.0, 1.0]:
			kit.flat(Vector2(0.7, deep), Vector3(gate + s * 0.8, 0.062, deep * 0.5), drive)
	else:
		kit.flat(Vector2(gate_wide, deep), Vector3(gate, 0.062, deep * 0.5), drive)
		for k in 3:
			kit.flat(Vector2(gate_wide, 0.05), Vector3(gate, 0.07, 1.2 + k * 1.4), drive.darkened(0.25), FINE)
	if own.randf() < 0.5:
		kit.put(_made(["stepping stones"], func() -> Array:
			var parts := []
			for k in 5:
				parts.append(_part("disc", Vector3(0.75 - 0.05 * (k % 2), 0.55, 1), Vector3(sin(k * 2.1) * 0.14, 0.066, 0.35 + k * 0.72), PAVING.darkened(0.05 * (k % 3)), Vector3(90, 0, 0)))
			return parts), _on(Vector3(door, 0, 0)), Color.WHITE)
	else:
		kit.flat(Vector2(1.2, front), Vector3(door, 0.064, front * 0.5), PAVING.darkened(0.1))
	for run in _runs(made, w):
		_fence(kit, fence, run, hedge, own)
	if fence == "wall" or fence == "slats":
		var boards: Color = TIMBER[own.randi() % TIMBER.size()].lerp(Color("a8a398"), 0.3)
		for wall: Array in [[Vector3(0.09, 1.5, d - 1.0), Vector3(-w * 0.5 + 0.3, 0, d * 0.5 + 0.4)], [Vector3(w - 0.4, 1.5, 0.09), Vector3(0, 0, d - 0.3)]]:
			_clad(kit, mass(wall[0], wall[1], boards), BOARDS, 3)
	else:
		_hedge(kit, Vector3(-w * 0.5 + 0.35, 0, 0.9), Vector3(-w * 0.5 + 0.35, 0, d - 0.3), 1.25, hedge)
		_hedge(kit, Vector3(w * 0.5 - 0.2, 0, d - 0.35), Vector3(-w * 0.5 + 0.2, 0, d - 0.35), 1.4, hedge)
	# Flowers under the windows, a tree of their own.
	for k in 2:
		var x: float = made["main"]["at"].x - side * (0.6 + k * 2.1)
		var s := own.randf_range(0.8, 1.15)
		kit.put(_shrub(own.randi() % 5), _on(Vector3(x, 0.05, 1.05 + own.randf() * 0.3)) * Transform3D(Basis.from_scale(Vector3(s, s, s)), Vector3.ZERO), Color.WHITE, "foliage")
	var tree: Dictionary = looks["tree"]
	if not tree.is_empty():
		var at: Vector3 = tree["at"]
		var which: int = tree["which"]
		var tall: float = tree["tall"]
		kit.segment(at, at + Vector3(0, tall + 0.4, 0), 0.16, Color("7a5c42"), "trunk")
		var crown := StreetTrees.small_crown(which, 2.4)
		kit.put(crown, _on(at + Vector3(0, tall + 0.7, 0)) * Transform3D(Basis(Vector3.UP, own.randf() * TAU) * Basis.from_scale(Vector3(2.3, 2.5, 2.3)), Vector3.ZERO), StreetTrees.LEAF_LIGHT, "foliage")
	_behind(kit, made, looks, own)


## How big a bed of vegetables is, and the paving under a table (m), and how much a table takes with its chairs.
const PATCH := Vector2(5.2, 3.0)
const TERRACE := Vector2(4.2, 3.2)
const CHAIRS := 2.6

## Behind the house: a pool with something to lie on, beds of vegetables, or a table under a parasol.
static func _behind(kit: RefCounted, made: Dictionary, looks: Dictionary, own: RandomNumberGenerator) -> void:
	var behind: Dictionary = looks["behind"]
	var there: Vector3 = behind["at"]
	if behind["what"] == "pool":
		var pool: Vector2 = behind["size"]
		var bean: bool = behind["bean"]
		var on := _on(there) * Transform3D(Basis(Vector3.UP, PI if own.randf() < 0.5 else 0.0), Vector3.ZERO)
		var round_it := func(grown: float) -> Array:
			if bean:
				return _bean(pool.x + grown * 1.6, pool.y + grown)
			var r := pool.y * 0.3 + grown * 0.5
			return CityShapes.plan(pool.x + grown * 1.6, pool.y + grown, [r, r, r, r])
		kit.put(CityShapes.keep(["pool's edge", pool, bean], func() -> Array: return CityShapes.extrude(round_it.call(1.0), 0.0, 0.09)), on, PAVING.lightened(0.2))
		kit.put(CityShapes.keep(["pool", pool, bean], func() -> Array: return CityShapes.extrude(round_it.call(0.0), 0.0, 0.1)), on, POOL, "light", MAIN, POOL * 0.35)
		for k in 2:
			_box(kit, Vector3(0.6, 0.28, 1.7), on * Vector3(pool.x * 0.5 + 0.9, 0.2, k * 1.2 - 0.6), WHITE, "plastic", FINE)
	elif behind["what"] == "rows":
		kit.flat(PATCH, there + Vector3(0, 0.062, 0), SOIL)
		for k in 3:
			var green: Color = [Color("5f9440"), Color("7fa648"), Color("3f7238")][own.randi() % 3]
			_box(kit, Vector3(PATCH.x - 0.5, 0.26, 0.5), there + Vector3(0, 0.18, (k - 1) * 0.95), green, "foliage")
	elif behind["what"] == "table":
		var table := there
		var shade: Color = Shophouse.GOODS[own.randi() % Shophouse.GOODS.size()]
		kit.flat(behind["room"], table + Vector3(0, 0.062, 0), looks["drive"])
		kit.put(_made(["garden table"], func() -> Array:
			var parts := [_part("box", Vector3(0.07, 2.5, 0.07), Vector3(0, 1.25, 0), WHITE), _part("drum", Vector3(1.2, 0.07, 1.2), Vector3(0, 0.75, 0), WHITE)]
			for k in 4:
				var turn := TAU * k / 4.0
				parts.append(_part("box", Vector3(0.45, 0.06, 0.45), Vector3(cos(turn) * 1.05, 0.45, sin(turn) * 1.05), TIMBER[0]))
				parts.append(_part("box", Vector3(0.45, 0.45, 0.05), Vector3(cos(turn) * 1.27, 0.7, sin(turn) * 1.27), TIMBER[0], Vector3(0, 90.0 - rad_to_deg(turn), 0)))
			return parts), _on(table), Color.WHITE)
		kit.put(CityShapes.parasol(shade, shade), _on(table + Vector3(0, 2.1, 0)), Color.WHITE, "parasol")


## The outline of a pool shaped like a bean.
static func _bean(w: float, d: float) -> Array:
	var points := PackedVector2Array()
	var normals := PackedVector2Array()
	for k in 18:
		var turn := TAU * k / 18.0
		points.append(Vector2(cos(turn) * w * 0.5, (sin(turn) * 0.42 + 0.13 * cos(turn * 2.0) - 0.05) * d))
		normals.append(Vector2(cos(turn), sin(turn)))
	return [points, normals]


## One stretch of what is between a garden and the pavement.
static func _fence(kit: RefCounted, what: String, run: Vector2, hedge: Color, own: RandomNumberGenerator) -> void:
	var long := run.y - run.x
	var middle := Vector3((run.x + run.y) * 0.5, 0, 0.45)
	var panels := maxi(1, roundi(long / 1.8))
	var on := _on(Vector3(run.x, 0, 0.45)) * Transform3D(Basis.from_scale(Vector3(long / (panels * 1.8), 1, 1)), Vector3.ZERO)
	match what:
		"hedge":
			_hedge(kit, Vector3(run.x, 0, 0.45), Vector3(run.y, 0, 0.45), 0.95, hedge)
		"picket":
			kit.put(_made(["pickets", panels], func() -> Array:
				var parts := []
				for k in panels * 6:
					for turn: float in [0.0, 180.0]:  # (as thick as paper: nobody sees one from the end)
							parts.append(_part("pane", Vector3(0.12, 0.85 + 0.09 * absf(sin(k * PI / 6.0)), 1), Vector3(0.15 + k * 0.3, 0.46, 0.0), WHITE, Vector3(0, turn, 0)))
				for y: float in [0.3, 0.72]:
					parts.append(_part("box", Vector3(panels * 1.8, 0.07, 0.04), Vector3(panels * 0.9, y, 0.04), WHITE))
				return parts), on, Color.WHITE)
		"wall":
			_box(kit, Vector3(long, 0.72, 0.22), middle + Vector3(0, 0.36, 0), PALE[0])
			_box(kit, Vector3(long + 0.06, 0.08, 0.32), middle + Vector3(0, 0.76, 0), Color("b9623f"))
			for x: float in [run.x + 0.16, run.y - 0.16]:
				_box(kit, Vector3(0.36, 1.1, 0.36), Vector3(x, 0.55, 0.45), PALE[0])
				kit.put(kit.unit("bead"), Transform3D(Basis.from_scale(Vector3.ONE * 0.34), Vector3(x, 1.26, 0.45)), LAMP, "light", FINE, LAMPLIGHT * 0.6)
			if long > 3.0:
				kit.put(_shrub(own.randi() % 5), _on(middle + Vector3(0, 0.1, 0.55)) * Transform3D(Basis.from_scale(Vector3(1.5, 1.2, 0.8)), Vector3.ZERO), Color.WHITE, "foliage")
		"slats":
			var wood: Color = TIMBER[own.randi() % TIMBER.size()]
			kit.put(_made(["slats", panels, wood], func() -> Array:
				var parts := []
				for k in panels + 1:
					parts.append(_part("box", Vector3(0.1, 1.05, 0.1), Vector3(k * 1.8, 0.52, 0.06), wood.darkened(0.25)))
				for row in 5:
					parts.append(_part("box", Vector3(panels * 1.8, 0.13, 0.04), Vector3(panels * 0.9, 0.18 + row * 0.19, 0), wood))
				return parts), on, Color.WHITE)
		_:
			# No fence at all: a bed of flowers with an edge of stone.
			_box(kit, Vector3(long, 0.14, 0.8), middle + Vector3(0, 0.07, 0.2), Color("6d5a45"))
			for k in maxi(1, int(long / 1.7)):
				var s := own.randf_range(0.75, 1.0)
				kit.put(_shrub(own.randi() % 5), _on(Vector3(run.x + 0.8 + k * 1.7, 0.08, 0.65)) * Transform3D(Basis(Vector3.UP, own.randf() * TAU) * Basis.from_scale(Vector3(s, s * 0.8, s)), Vector3.ZERO), Color.WHITE, "foliage")


## A hedge from a to b: round at the top, and nobody has cut it dead straight.
static func _hedge(kit: RefCounted, a: Vector3, b: Vector3, tall: float, color: Color) -> void:
	var long := a.distance_to(b)
	var steps := clampi(roundi(long / 1.3), 1, 16)
	var way := (b - a) / long
	var shape := CityShapes.keep(["hedge", steps], func() -> Array: return _hedge_shape(steps))
	kit.put(shape, Transform3D(Basis(way * long, Vector3(0, tall, 0), way.cross(Vector3.UP)), a), color, "foliage")


## 1 m long along x and 1 m tall, with twigs that stand out along its top.
static func _hedge_shape(steps: int) -> Array:
	var line: Array[Vector2] = [Vector2(-0.33, 0.0), Vector2(-0.37, 0.62), Vector2(-0.17, 0.97), Vector2(0.17, 0.97), Vector2(0.37, 0.62), Vector2(0.33, 0.0)]
	var sheet := CityShapes.Sheet.new()
	var rounds: Array[PackedVector3Array] = []
	var outs: Array[PackedVector3Array] = []
	for k in steps + 1:
		var points := PackedVector3Array()
		var facing := PackedVector3Array()
		for i in line.size():
			var lump := sin(k * 2.4 + i * 1.7)
			points.append(Vector3(float(k) / steps, line[i].y * (1.0 + 0.07 * sin(k * 1.9 + 0.6)), line[i].x * (1.0 + 0.13 * lump)))
			facing.append(Vector3(0.35 * lump, line[i].y - 0.35, line[i].x * 1.6).normalized())
		rounds.append(points)
		outs.append(facing)
	for k in steps:
		for i in line.size() - 1:
			sheet.quad([rounds[k][i], rounds[k + 1][i], rounds[k + 1][i + 1], rounds[k][i + 1]], [outs[k][i], outs[k + 1][i], outs[k + 1][i + 1], outs[k][i + 1]])
	for end: int in [0, steps]:
		for i in range(1, line.size() - 1):
			sheet.triangle(rounds[end][0], rounds[end][i], rounds[end][i + 1], Vector3.LEFT if end == 0 else Vector3.RIGHT)
	var out := [sheet.v, sheet.n, PackedColorArray(), PackedVector2Array()]
	out[3].resize(sheet.v.size())
	for k in steps * 3:
		var side := -1.0 if k % 2 == 0 else 1.0
		Leaves.put(out, Vector3((k + 0.5) / (steps * 3), 0.86 + 0.05 * sin(k * 2.7), side * 0.2), Vector3(0.0, 0.8, side * 0.6), Color.WHITE, Leaves.SMALL, 0.25 + 0.05 * sin(k * 4.1))
	return [out[0], out[1], null, out[3]]


# --- What people have in it ---------------------------------------------------------------------

## The letter box, the bins, what cools the bedroom, and the thing they have collected.
static func _things(kit: RefCounted, made: Dictionary, w: float, d: float, dice: int) -> void:
	var own := _dice(dice)
	var side: float = made["side"]
	var door: float = made["door"]
	var gate: float = made["gate"]
	var main: Dictionary = made["main"]
	var paint: Color = DOORS[own.randi() % DOORS.size()]
	if kit.takes(FINE):
		kit.put(_made(["letter box", paint], func() -> Array: return [_part("box", Vector3(0.09, 1.0, 0.09), Vector3(0, 0.5, 0), TIMBER[1]), _part("box", Vector3(0.26, 0.24, 0.46), Vector3(0, 1.08, 0), paint),
			_part("cylinder", Vector3(0.26, 0.46, 0.26), Vector3(0, 1.2, 0), paint, Vector3(90, 0, 0)), _part("box", Vector3(0.03, 0.2, 0.1), Vector3(0.16, 1.3, 0.1), Color("d8483b"))]), _on(Vector3(door - side * 1.3, 0, 0.2)), Color.WHITE, "plastic", FINE)
		kit.put(_made(["bins"], func() -> Array:
			var parts := []
			for k in 2:
				var color: Color = [Color("3f5d46"), Color("4a5560")][k]
				parts.append(_part("box", Vector3(0.52, 0.9, 0.55), Vector3(k * 0.68, 0.5, 0), color))
				parts.append(_part("box", Vector3(0.58, 0.07, 0.64), Vector3(k * 0.68, 0.98, -0.02), color.darkened(0.2), Vector3(6, 0, 0)))
			return parts), _on(Vector3(gate - side * (made["gate_wide"] * 0.5 + 0.75) - (0.68 if side < 0.0 else 0.0), 0.05, 4.4)), Color.WHITE, "plastic", FINE)
		kit.put(_made(["cooler"], _cooler),
			_side(main, 3 if side > 0.0 else 1) * _on(Vector3(2.2 if side > 0.0 else -2.2, 0.05, 0)), Color.WHITE, "plastic", FINE)
	var on := _on(_thing_at(made, w, d))
	match String(made["thing"]):
		"hoop":
			if made["kind"] != "modern":
				kit.put(_made(["hoop"], _hoop), _side(made["wing"], 0) * _on(Vector3(0, 2.75, 0)), Color.WHITE, "plastic", FINE)
		"boat":
			kit.put(_made(["boat at home", paint], _boat.bind(paint)), on, Color.WHITE, "plastic")
		"washing":
			kit.put(_made(["washing"], _washing), on, Color.WHITE, "paint", FINE)
		"shed":
			kit.put(_made(["garden shed"], func() -> Array: return [_part("box", Vector3(2.0, 1.9, 1.5), Vector3(0, 0.95, 0), Color("7d8c6a")), _part("prism", Vector3(2.3, 0.6, 1.8), Vector3(0, 2.2, 0), Color("5f5a55")), _part("box", Vector3(0.8, 1.6, 0.06), Vector3(0.2, 0.8, -0.77), WHITE)]), on, Color.WHITE)
		"trampoline":
			kit.put(_made(["trampoline"], func() -> Array:
				var parts := [[CityShapes.extrude(CityShapes.circle(2.5, 12), 0.72, 0.8, true, true), Transform3D.IDENTITY, Color("2f6d9e")], [CityShapes.extrude(CityShapes.circle(2.0, 12), 0.8, 0.82), Transform3D.IDENTITY, Color("24272b")]]
				for k in 4:
					parts.append(_part("box", Vector3(0.07, 0.74, 0.07), Vector3(cos(TAU * k / 4.0) * 1.1, 0.37, sin(TAU * k / 4.0) * 1.1), Color("9aa0a6")))
				return parts), on, Color.WHITE, "plastic")
		"swing":
			kit.put(_made(["swing"], func() -> Array:
				var parts := [_part("box", Vector3(2.6, 0.09, 0.09), Vector3(0, 2.1, 0), Color("d8483b"))]
				for x: float in [-1.25, 1.25]:
					for z: float in [-1.0, 1.0]:
						parts.append(_part("box", Vector3(0.08, 2.25, 0.08), Vector3(x, 1.05, z * 0.42), Color("d8483b"), Vector3(-z * 22.0, 0, 0)))
				for x: float in [-0.55, 0.55]:
					parts.append(_part("box", Vector3(0.46, 0.05, 0.2), Vector3(x, 0.5, 0), IRON))
					for s: float in [-0.2, 0.2]:
						parts.append(_part("box", Vector3(0.02, 1.6, 0.02), Vector3(x + s, 1.3, 0), IRON))
				return parts), on, Color.WHITE, "plastic", FINE)
		_:
			kit.put(_made(["dish"], func() -> Array: return [_part("disc", Vector3(0.8, 0.8, 1), Vector3(0, 0.6, -0.3), Color("d9d9d4"), Vector3(-25, 0, 0)), _part("disc", Vector3(0.8, 0.8, 1), Vector3(0, 0.6, -0.29), Color("b4b4b0"), Vector3(-25, 180, 0)), _part("box", Vector3(0.05, 0.6, 0.05), Vector3(0, 0.3, -0.2), IRON)]),
				_side(main, 3 if side > 0.0 else 1) * _on(Vector3(0.4, main["size"].y - 0.7, 0)), Color.WHITE, "plastic", FINE)


## A board and a ring over the garage.
static func _hoop() -> Array:
	var parts := [_part("box", Vector3(1.3, 0.85, 0.05), Vector3(0, 0.45, -0.6), WHITE), _part("pane", Vector3(0.5, 0.36, 1), Vector3(0, 0.36, -0.635), Color("d8483b")), _part("pane", Vector3(0.4, 0.27, 1), Vector3(0, 0.36, -0.645), WHITE), _part("box", Vector3(0.08, 0.08, 0.6), Vector3(0, 0.4, -0.3), IRON)]
	for k in 8:
		parts.append(_part("box", Vector3(0.2, 0.03, 0.03), Vector3(cos(TAU * k / 8.0) * 0.23, 0.12, -0.87 + sin(TAU * k / 8.0) * 0.23), Color("e0702f"), Vector3(0, 90.0 - 45.0 * k, 0)))
	return parts


static func _washing() -> Array:
	var parts := [_part("box", Vector3(0.06, 1.9, 0.06), Vector3(-1.8, 0.95, 0), IRON), _part("box", Vector3(0.06, 1.9, 0.06), Vector3(1.8, 0.95, 0), IRON), _part("box", Vector3(3.6, 0.02, 0.02), Vector3(0, 1.85, 0), WHITE)]
	for k in 6:
		var long: float = [0.7, 0.95, 0.6][k % 3]
		parts.append(_part("box", Vector3(0.44, long, 0.02), Vector3((k - 2.5) * 0.56, 1.84 - long * 0.5, 0), Shophouse.GOODS[k]))
	return parts


## One on its trailer, its bow toward the street.
static func _boat(hull: Color) -> Array:
	var line := PackedVector2Array([Vector2(-0.12, 0.55), Vector2(-0.78, 0.85), Vector2(-0.95, 1.35), Vector2(0.95, 1.35), Vector2(0.78, 0.85), Vector2(0.12, 0.55)])
	var middle: Array = CityShapes.sweep(line, PackedFloat32Array([-1.9, 1.2]))
	var sheet := CityShapes.Sheet.new()
	var bow := Vector3(2.6, 1.42, 0)
	for i in line.size() - 1:
		var a := Vector3(1.2, line[i].y, line[i].x)
		var b := Vector3(1.2, line[i + 1].y, line[i + 1].x)
		var out := (a + b) * 0.5 - Vector3(1.2, 1.1, 0)
		sheet.triangle(a, b, bow, (out.normalized() + Vector3(0.25, 0, 0)).normalized())
	# (Along x as it is made: turned so that its bow is toward the street.)
	var turn := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	var parts := [[middle, turn, hull], [sheet.shape(), turn, hull], [StreetKit.unit("box"), turn * StreetKit.sized(Vector3(1.0, 0.5, 1.1), Vector3(-0.2, 1.6, 0)), WHITE], [StreetKit.unit("box"), turn * StreetKit.sized(Vector3(0.05, 0.4, 1.0), Vector3(0.34, 1.98, 0)), Color("5f7f90")]]
	for z: float in [-0.75, 0.75]:
		parts.append([StreetKit.unit("drum"), turn * StreetKit.sized(Vector3(0.55, 0.18, 0.55), Vector3(-0.5, 0.28, z), Vector3(90, 0, 0)), Color("1c1c1f")])
	parts.append([StreetKit.unit("box"), turn * StreetKit.sized(Vector3(4.6, 0.09, 0.12), Vector3(0.5, 0.5, 0)), Color("8d9297")])
	return parts
