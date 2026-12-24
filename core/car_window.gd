extends RefCounted
## Where someone sitting in a vehicle can point a weapon, and where their hand is then. In a
## car that is out of the window beside them, all the way round on that side; and inside,
## through the windscreen, the back window or the one across, no higher and no lower than
## the glass is: never through the roof, never through a door. In the open (two wheels, a
## boat) it is all round but for where the body does not turn, and out of a helicopter
## whichever door you sit in. The same for you, for an officer and for whoever hunts you.

const Cockpit := preload("res://core/cockpit.gd")
const HitVolumes := preload("res://core/hit_volumes.gd")

## Out of the window beside you: how far round from straight ahead (degrees, to your own
## side), and how far down and up. Over the bonnet not so far down.
const ROUND := Vector2(-9.0, 171.0)
const TILT := Vector2(-38.0, 42.0)
const OVER_THE_BONNET := 24.0
const BONNET_TILT := -10.0
## In the open: down and up, and how far round someone on two wheels can turn.
const OPEN_TILT := Vector2(-42.0, 60.0)
const TURNS := 150.0
## Out of a helicopter's door, round from straight ahead, and down and up (the rotor).
const DOOR_ROUND := Vector2(12.0, 168.0)
const DOOR_TILT := Vector2(-72.0, 14.0)
## From the shoulder to the hand (m), and from the hand to where the shots start.
const ARM := 0.46
const BARREL := 0.22
## As far as a car goes, from a hand in or at it (m).
const CLEAR_OF_IT := 6.0
## How far out of the window the hand is (m).
const OUT := 0.1

static var _shells := {}


## The way `way` (one long, in the world) out of a seat (0 the driver's): {"open": can they
## fire along it, "glass": a window is in between ("side", "front", "back", or ""), "arm":
## which hand (0 the left one), "palm": where it is, "from": where the shots start}.
## `side`: +1 where they drive on the right. `was`: the hand it is in now.
static func out(car: Node3D, seat: int, way: Vector3, side: float, was := -1) -> Dictionary:
	var frame: Transform3D = car._model.global_transform
	var to := (frame.basis.orthonormalized().inverse() * way).normalized()
	var up := rad_to_deg(asin(clampf(to.y, -1.0, 1.0)))
	var said := {}
	var cabin := false
	if car.def.get("air", false):
		said = _door(car, to, up)
	elif car.def.get("rider_visible", false):
		said = _open(car, to, up, was)
	else:
		said = _cabin(car, seat, to, up, side)
		cabin = true
	said["palm"] = frame * (said["palm"] as Vector3)
	said["from"] = (said["palm"] as Vector3) + way * BARREL
	# (And whatever the shape of that car: not through any of it but its glass.)
	if cabin and said["open"]:
		said["open"] = HitVolumes.vehicle(car, said["from"], way, CLEAR_OF_IT).get("part", &"glass") == &"glass"
	return said


## Where someone's hips are in it, in its model's space: as drawn, or where they would be.
static func hips(car: Node3D, seat: int, side: float) -> Vector3:
	if seat < car._model.seats.size():
		return Content.vec3(car._model.seats[seat]) * Vector3(side, 1, 1)
	if car.def.get("rider_visible", false):
		return Content.vec3(car.def.get("seat", [0, 0, 0])) + Vector3(0.0, 0.86, 0.0)
	var eyes := Cockpit.eyes(car, side)
	return Vector3(eyes.x if seat % 2 == 0 else -eyes.x, eyes.y - 0.72, eyes.z + 0.1 + (0.95 if seat > 1 else 0.0))


static func _cabin(car: Node3D, seat: int, to: Vector3, up: float, side: float) -> Dictionary:
	var shell := _shell_of(car.def)
	var sits := hips(car, seat, side)
	var own := signf(sits.x) if sits.x != 0.0 else -side
	var turned := rad_to_deg(atan2(to.x * own, -to.z))
	if turned >= ROUND.x and turned <= ROUND.y:
		var lowest := BONNET_TILT if turned < OVER_THE_BONNET else TILT.x
		return {"open": up >= lowest and up <= TILT.y, "glass": &"", "arm": 0 if own < 0.0 else 1,
				"palm": Vector3(own * (float(shell["half"]) + OUT), maxf(float(shell["sill"]) + 0.1, sits.y + 0.46), sits.z - 0.28) + Vector3(0.0, 0.0, -0.1).lerp(Vector3(0.0, 0.0, 0.12), turned / 180.0)}
	# Across the car: where the line leaves the cabin there has to be glass.
	var eye := Vector3(sits.x, minf(float(shell["sill"]) + 0.26, float(shell["roof"]) - 0.16), sits.z - 0.05)
	var half: float = shell["half"]
	var aside: float = (signf(to.x) * half - eye.x) / to.x if absf(to.x) > 0.001 else INF
	var end: float = (float(shell["nose"]) + float(shell["front"])) * 0.5 if to.z < 0.0 else float(shell["back"])
	var along: float = (end - eye.z) / to.z if absf(to.z) > 0.001 else INF
	var glass: StringName = &"side" if aside < along else &"front" if to.z < 0.0 else &"back"
	var high := eye.y + to.y * minf(aside, along)
	return {"open": _has_glass(car.def, glass) and high > float(shell["sill"]) - 0.03 and high < float(shell["roof"]) - 0.05,
			"glass": glass, "arm": 1 if own < 0.0 else 0, "palm": eye + Vector3(0.0, -0.06, 0.0) + to * ARM}


static func _open(car: Node3D, to: Vector3, up: float, was: int) -> Dictionary:
	var turned := rad_to_deg(atan2(to.x, -to.z))
	# (Changing hands takes a clear reason: not to and fro over the middle.)
	var arm := 1 if turned > (10.0 if was == 0 else -10.0) else 0
	if absf(turned) > 165.0 and was >= 0:
		arm = was
	var sits := hips(car, 0, 1.0)
	var own := -1.0 if arm == 0 else 1.0
	return {"open": up >= OPEN_TILT.x and up <= OPEN_TILT.y and (absf(turned) <= TURNS or bool(car.def.get("water", false))), "glass": &"", "arm": arm,
			"palm": sits + Vector3(own * 0.17, 0.47, -0.06) + to * ARM}


static func _door(car: Node3D, to: Vector3, up: float) -> Dictionary:
	var own: float = 1.0 if int(car.get("door_side")) > 0 else -1.0
	var turned := rad_to_deg(atan2(to.x * own, -to.z))
	var sits: Vector3 = car.at_the_door(own).origin + Vector3(0.0, 0.47, 0.0)
	return {"open": turned >= DOOR_ROUND.x and turned <= DOOR_ROUND.y and up >= DOOR_TILT.x and up <= DOOR_TILT.y, "glass": &"", "arm": 1,
			"palm": sits + Vector3(own * 0.05, 0.42, 0.0) + to * ARM}


static func _has_glass(def: Dictionary, where: StringName) -> bool:
	for pane: Array in HitVolumes.shape_of(def)["glass"]:
		if pane[0] == String(where) or (where == &"side" and pane[0] in ["left", "right"]):
			return true
	return false


static func _shell_of(def: Dictionary) -> Dictionary:
	var id := String(def.get("id", ""))
	if not _shells.has(id):
		_shells[id] = Cockpit._shell(def)
	return _shells[id]


# --- Who sits in it, for a shot through the glass -------------------------------------------

## Half as wide as someone's shoulders, arms and all (m).
const SHOULDERS := 0.22

## Whom a line through a window finds: {"seat", "part"} of the nearest of `seats`, or empty.
## `from` and `way` in the world, from the glass on. Someone sitting is a head and a chest.
static func behind_glass(car: Node3D, seats: Array, from: Vector3, way: Vector3, side: float) -> Dictionary:
	var into: Transform3D = (car._model.global_transform as Transform3D).affine_inverse()
	var start := into * from
	var along := (into.basis * way).normalized()
	var found := {}
	var nearest := INF
	for seat: int in seats:
		var head := head_at(car, seat, side)
		var sits := hips(car, seat, side)
		for ball: Array in [[head, head + Vector3(0, 0.08, 0), 0.125, &"head"], [sits + Vector3(0, 0.08, 0), sits + Vector3(0, 0.42, 0.04), SHOULDERS, &"torso"]]:
			var far := HitVolumes._capsule(start, along, ball[0], ball[1], ball[2])
			if far >= 0.0 and far < nearest:
				nearest = far
				found = {"seat": seat, "part": ball[3]}
	return found


## Where to aim for whoever is in a seat: their chest, or what of them is over the door,
## and before the pillar behind it.
static func seen_of(car: Node3D, seat: int, side: float) -> Vector3:
	var head := head_at(car, seat, side)
	var chest := head - Vector3(0.0, 0.32, 0.0)
	if not car.def.get("rider_visible", false) and not car.def.get("air", false):
		chest.y = maxf(chest.y, minf(head.y, float(_shell_of(car.def)["sill"]) + 0.1))
		chest.z = hips(car, seat, side).z - 0.03
	return chest


## The middle of the head of whoever is in a seat, in the model's space.
static func head_at(car: Node3D, seat: int, side: float) -> Vector3:
	var back := 0.12 if seat < car._model.seats.size() else 0.0
	return hips(car, seat, side) + Vector3(0.0, 0.64, back)
