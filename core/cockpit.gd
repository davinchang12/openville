extends Node
## What there is of a car from its driver's seat: a dashboard with two dials, a wheel that
## turns with your hands on it, the pillars, doors, seats and the roof, and the bonnet ahead.
## A car's model is a shell made to be seen from outside, closed where the seats would be;
## while the camera is in the driver's head it is out of that camera's sight, and this is
## there instead. It is measured from the shell, so it fits whatever car it is.

const Onward := preload("res://core/onward.gd")
const HANDS := 0.16  # m: the wheel's radius
const FULL_LOCK := 1.9  # radians the wheel turns to either side
## The layer the car's own model is on while it is seen from inside (it still casts its
## shadow and the light is still on it).
const OUTSIDE := 1 << 18

var _world: Node
var _car: Node3D
var _hides := false  # a car, and you in it, are out of the camera's sight
var _inside: Node3D
var _wheel: Node3D
var _needles: Array[Node3D] = []


func setup(world: Node) -> void:
	_world = world
	var button := {"action": "view", "icon": "view", "at": Vector2(-30, 88), "size": 46.0, "above": true, "rank": 7}
	world.touch.buttons.append(button.merged({"wheel": button}))


## Where a driver's eyes are in that vehicle (its own space).
static func eyes(car: Node3D, side: float) -> Vector3:
	if car.def.has("eyes"):
		return Content.vec3(car.def["eyes"])
	var seat := Content.vec3(car.def.get("seat", [0, 0, 0]))
	if car.def.get("rider_visible", false):
		return seat + Vector3(0.0, 1.5, -0.16)
	if car.def.get("air", false):
		return seat + Vector3(0.0, 0.8, -0.3)  # (all glass ahead: you look out of its own nose)
	var shell := _shell(car.def)
	return Vector3(-side * shell["half"] * 0.46, minf(shell["roof"] - minf(0.24, (shell["roof"] - shell["sill"]) * 0.5), shell["sill"] + 0.34), shell["front"] + 0.32)


## The cabin of a car as its model has it: where the windscreen starts ("nose") and meets the
## roof ("front"), where the roof ends ("back"), how high the roof and the sill of the windows
## are, and how wide it is inside at the sill and at the roof (half).
static func _shell(def: Dictionary) -> Dictionary:
	var cabin := {}
	for part: Dictionary in def.get("model", {}).get("parts", []):
		if part.get("type", "") == "loft" and not part.has("offset") and (cabin.is_empty() or _top(part) > _top(cabin)):
			cabin = part
	if cabin.is_empty():
		return {"nose": -0.9, "front": -0.2, "back": 1.2, "roof": 1.4, "sill": 0.95, "half": 0.75, "top_half": 0.6}
	var sections: Array = cabin["sections"]
	var roof := _top(cabin)
	var front: float = sections[0][0]
	var back: float = sections[-1][0]
	var half := 0.0
	var top_half := 0.0
	for section: Array in sections:
		half = maxf(half, section[1])
		if section[4] > roof - 0.1:
			if top_half == 0.0:
				front = section[0]
			back = section[0]
			top_half = maxf(top_half, section[2])
	return {"nose": sections[0][0], "front": front, "back": back, "roof": roof, "sill": float(sections[0][4]) + 0.02, "half": half, "top_half": top_half}


static func _top(part: Dictionary) -> float:
	var high := 0.0
	for section: Array in part["sections"]:
		high = maxf(high, section[4])
	return high


func _process(delta: float) -> void:
	var rig: Node3D = _world.camera_rig
	var car: Node3D = _world.player.vehicle
	if car and (not rig.in_first() or car.def.get("rider_visible", false) or car.def.get("air", false)):
		car = null
	# (A car may be gone the moment you are out of it, as when a game is loaded: you are not.)
	if car != _car or (car and not is_instance_valid(_inside)) or (car == null and _hides):
		if is_instance_valid(_inside):
			_inside.queue_free()
		_inside = null
		if _hides:
			_show_outside(_car if is_instance_valid(_car) else null, true)
		_car = car
		if car:
			_fit(car)
			_show_outside(car, false)
	if car == null:
		return
	_inside.position = car.get_global_basis().inverse() * Onward.of(car)
	var turn := Input.get_axis("move_right", "move_left") * FULL_LOCK
	_wheel.rotation.z = lerpf(_wheel.rotation.z, turn, minf(1.0, 7.0 * delta))
	_needles[0].rotation.z = deg_to_rad(lerpf(130.0, -130.0, clampf(absf(car.speed) / 55.0, 0.0, 1.0)))
	_needles[1].rotation.z = deg_to_rad(lerpf(130.0, -130.0, car.fuel / car.fuel_capacity if car.fuel_capacity > 0.0 else 1.0))


func _show_outside(car: Node3D, on: bool) -> void:
	_hides = not on
	# (And whoever sits in it: the arms at the wheel here are the ones you see.)
	for whole: Node in [car.get_node("Model"), _world.player.body()] if car else [_world.player.body()]:
		for part: GeometryInstance3D in whole.find_children("*", "GeometryInstance3D", true, false):
			part.layers = 1 if on else OUTSIDE
	var camera: Camera3D = _world.camera_rig._camera
	camera.set_cull_mask_value(19, on)


## The car's own bodywork before the windscreen and behind the cabin, and its mirrors: what
## of it is seen from inside. The lofts are cut off at `front` and `back`.
static func _ends(def: Dictionary, front: float, back: float) -> Array:
	var out := []
	for part: Dictionary in def.get("model", {}).get("parts", []):
		if part.get("type", "") != "loft":
			continue
		if part.has("offset"):
			var near := part.duplicate()
			if part.get("mirror", false) and float(part["sections"][-1][0]) < 0.1:  # (a mirror, seen from an arm's length: rounder, and with its glass)
				near["points"] = 24
				var last: Array = part["sections"][-1]
				var pane := last.map(func(edge: float) -> float: return edge * 0.86)
				out.append({"type": "loft", "points": 24, "corner": part.get("corner", 0.4), "offset": part["offset"], "mirror": part.get("mirror", false), "color": "glass", "material": "metal",
						"sections": [[last[0]] + pane.slice(1), [float(last[0]) + 0.004] + pane.slice(1)]})
			out.append(near)
			continue
		for ahead: bool in [true, false]:
			var cut := front if ahead else back
			var kept := []
			var before: Array = []
			for section: Array in part["sections"]:
				if not before.is_empty() and (before[0] < cut) != (section[0] < cut):
					var share := inverse_lerp(before[0], section[0], cut)
					kept.append(range(section.size()).map(func(i: int) -> float: return lerpf(before[i], section[i], share)))
				if (section[0] < cut) == ahead:
					kept.append(section)
				before = section
			if kept.size() < 2 or part["sections"][0][0] > front - 0.2:  # (or: the cabin itself)
				continue
			var end := part.duplicate()
			end["sections"] = kept
			end.erase("well")  # (what is inside is there already)
			if part.has("arches"):
				end["arches"] = part["arches"].filter(func(arch: Array) -> bool: return (arch[0] < cut) == ahead)
			out.append(end)
	return out


func _fit(car: Node3D) -> void:
	var side: float = _world._driving_side()
	var eye := eyes(car, side)
	var shell := _shell(car.def)
	var sill: float = shell["sill"]
	var nose: float = shell["nose"]
	var front: float = shell["front"]
	var back: float = shell["back"]
	var roof: float = shell["roof"]
	var half: float = shell["half"]
	var top_half: float = shell["top_half"]
	_inside = Node3D.new()
	_inside.name = "Cockpit"
	car.add_child(_inside)
	# The dashboard comes back from the foot of the windscreen to an arm's length.
	var dash_end := eye.z - 0.5
	var dash_from := minf(nose + 0.1, dash_end - 0.24)
	var along := dash_end - dash_from
	var parts := [
		{"type": "rounded", "size": [half * 2.0 - 0.06, 0.16, along], "radius": 0.05, "offset": [0, sill - 0.12, dash_from + along * 0.5], "color": "dark", "material": "plastic"},
		{"type": "rounded", "size": [half * 2.0 - 0.1, 0.3, 0.12], "radius": 0.05, "offset": [0, sill - 0.3, dash_end - 0.1], "color": "dark", "material": "plastic"},
		{"type": "rounded", "size": [0.34, 0.1, 0.14], "radius": 0.04, "offset": [eye.x, sill - 0.02, dash_end - 0.06], "color": "dark", "material": "plastic"},
		# A pale band across it with a round vent at each end and two in the middle, a screen
		# between them, knobs under that, and the lid of the glove box.
		{"type": "rounded", "size": [half * 2.0 - 0.14, 0.085, 0.02], "radius": 0.009, "offset": [0, sill - 0.205, dash_end - 0.035], "color": "wall_grey", "material": "plastic"},
		{"type": "rounded", "size": [0.25, 0.135, 0.03], "radius": 0.012, "offset": [0, sill - 0.2, dash_end - 0.024], "color": "dark", "material": "plastic"},
		{"type": "box", "size": [0.222, 0.108, 0.004], "offset": [0, sill - 0.2, dash_end - 0.008], "color": "teal_dark", "material": "light"},
		{"type": "box", "size": [0.09, 0.006, 0.005], "offset": [-0.04, sill - 0.175, dash_end - 0.0065], "color": "white", "material": "light"},
		{"type": "box", "size": [0.13, 0.006, 0.005], "offset": [-0.02, sill - 0.2, dash_end - 0.0065], "color": "white", "material": "light"},
		{"type": "box", "size": [0.03, 0.03, 0.005], "offset": [0.075, sill - 0.21, dash_end - 0.0065], "color": "headlight", "material": "light"},
		{"type": "rounded", "size": [0.44, 0.13, 0.014], "radius": 0.006, "offset": [-eye.x, sill - 0.345, dash_end - 0.036], "color": "dark", "material": "plastic"},
		{"type": "rounded", "size": [0.09, 0.016, 0.02], "radius": 0.007, "offset": [-eye.x, sill - 0.3, dash_end - 0.026], "color": "silver", "material": "metal"},
		{"type": "rounded", "size": [0.2, 0.06, 0.02], "radius": 0.01, "offset": [0, roof - 0.1, front + 0.1], "color": "silver", "material": "metal"},
		{"type": "rounded", "size": [top_half * 2.0, 0.05, back - front + 0.1], "radius": 0.02, "offset": [0, roof - 0.035, (front + back) * 0.5], "color": "wall_grey", "material": "cloth"},
	]
	for x: float in [-half + 0.14, -0.185, 0.185, half - 0.14]:
		parts.append(_round(0.044, 0.02, [x, sill - 0.2, dash_end - 0.02], "silver", "metal"))
		parts.append(_round(0.036, 0.022, [x, sill - 0.2, dash_end - 0.018], "dark", "plastic"))
		for y: float in [-0.017, 0.0, 0.017]:
			parts.append({"type": "box", "size": [0.062, 0.005, 0.006], "offset": [x, sill - 0.2 + y, dash_end - 0.007], "color": "wall_grey", "material": "plastic"})
	for x: float in [-0.07, 0.0, 0.07]:
		parts.append({"type": "cylinder", "size": [0.03, 0.026, 0.03], "offset": [x, sill - 0.3, dash_end - 0.03], "rot": [90, 0, 0], "color": "silver", "material": "metal"})
	for x: float in [-1.0, 1.0]:
		# (A door: its arm rest, its pull, and cloth above.)
		parts.append({"type": "rounded", "size": [0.09, 0.05, 0.46], "radius": 0.022, "offset": [x * (half - 0.115), sill - 0.22, eye.z - 0.16], "color": "wall_grey", "material": "cloth"})
		parts.append({"type": "rounded", "size": [0.02, 0.02, 0.13], "radius": 0.009, "offset": [x * (half - 0.108), sill - 0.075, eye.z - 0.32], "color": "silver", "material": "metal"})
		parts.append({"type": "rounded", "size": [0.1, 0.42, back - nose - 0.2], "radius": 0.03, "offset": [x * (half - 0.05), sill - 0.2, (nose + back) * 0.5 + 0.1], "color": "dark", "material": "plastic"})
	# A floor, and a seat beside the driver's; behind them a bench where there is room.
	parts.append({"type": "box", "size": [half * 2.0, 0.04, back - nose], "offset": [0, sill - 0.62, (nose + back) * 0.5], "color": "dark", "material": "cloth"})
	parts.append({"type": "rounded", "size": [0.48, 0.18, 0.5], "radius": 0.07, "offset": [-eye.x, sill - 0.45, eye.z - 0.02], "color": "wall_grey", "material": "cloth"})
	parts.append({"type": "rounded", "size": [0.48, 0.66, 0.16], "radius": 0.07, "offset": [-eye.x, sill - 0.08, eye.z + 0.3], "rot": [-14, 0, 0], "color": "wall_grey", "material": "cloth"})
	parts.append({"type": "rounded", "size": [0.26, 0.18, 0.1], "radius": 0.045, "offset": [-eye.x, sill + 0.34, eye.z + 0.41], "rot": [-14, 0, 0], "color": "wall_grey", "material": "cloth"})
	if back - eye.z > 1.1:
		parts.append({"type": "rounded", "size": [half * 1.7, 0.6, 0.18], "radius": 0.07, "offset": [0, sill - 0.12, back - 0.45], "rot": [-14, 0, 0], "color": "wall_grey", "material": "cloth"})
	_inside.add_child(Content.build_model({"parts": parts}))
	var ends := _ends(car.def, nose + 0.14, back)
	if not ends.is_empty():
		_inside.add_child(Content.build_model({"parts": ends}, car.paint))
	for x: float in [-1.0, 1.0]:
		var inner := x * (half - 0.05)
		var over := x * (top_half - 0.03)
		_bar(Vector3(inner, sill - 0.03, nose + 0.06), Vector3(over, roof - 0.04, front + 0.02), 0.045)
		_bar(Vector3(inner, sill - 0.03, eye.z + 0.28), Vector3(over, roof - 0.04, eye.z + 0.32), 0.07)
		_bar(Vector3(inner, sill - 0.03, back + 0.3), Vector3(over, roof - 0.04, back), 0.07)
		_bar(Vector3(over, roof - 0.045, front), Vector3(over, roof - 0.045, back), 0.05)
	_needles.clear()
	for i in 2:
		_needles.append(_dial(Vector3(eye.x + (i - 0.5) * 0.15, sill - 0.015, dash_end + 0.012), 0.055))
	_wheel = Node3D.new()
	_wheel.position = Vector3(eye.x, minf(sill - 0.1, eye.y - 0.27), dash_end + 0.06)
	_wheel.rotation = Vector3(deg_to_rad(-22.0), 0.0, 0.0)
	_inside.add_child(_wheel)
	_build_wheel()


## A disc that faces the driver, rounder than a "cylinder": it is seen from an arm's length.
static func _round(radius: float, thick: float, at: Array, color: String, stuff: String) -> Dictionary:
	var edge := [radius, radius, -radius, radius]
	return {"type": "loft", "points": 32, "corner": 1.0, "offset": at, "color": color, "material": stuff, "sections": [[thick * -0.5] + edge, [thick * 0.5] + edge]}


## Round, seen from the driver's side: dark, with marks that light up, and a needle that
## turns about its middle.
func _dial(at: Vector3, radius: float) -> Node3D:
	var parts := [
		_round(radius * 1.08, 0.004, [0, 0, 0], "silver", "metal"),
		_round(radius, 0.007, [0, 0, 0], "dark", "plastic"),
	]
	for k in 9:
		var turn := deg_to_rad(lerpf(130.0, -130.0, k / 8.0))
		var out := Vector3(-sin(turn), cos(turn), 0.0) * radius * 0.82
		parts.append({"type": "box", "size": [0.0035 if k % 2 else 0.005, radius * (0.14 if k % 2 else 0.24), 0.002], "offset": [out.x, out.y, 0.0045], "rot": [0, 0, rad_to_deg(turn)], "color": "white", "material": "light"})
	var face: Node3D = Content.build_model({"parts": parts})
	face.position = at
	_inside.add_child(face)
	var needle := Node3D.new()
	needle.position = at + Vector3(0, 0, 0.007)
	_inside.add_child(needle)
	needle.add_child(Content.build_model({"parts": [
		{"type": "box", "size": [0.005, radius * 0.85, 0.003], "offset": [0, radius * 0.4, 0], "color": "red", "material": "light"},
		{"type": "cylinder", "size": [0.018, 0.004, 0.018], "rot": [90, 0, 0], "color": "dark", "material": "plastic"}]}))
	return needle


func _bar(from: Vector3, to: Vector3, thick: float) -> void:
	var bar := MeshInstance3D.new()
	bar.mesh = Content.unit_mesh("box")
	bar.material_override = Content.material("dark", "plastic")
	var way := to - from
	bar.transform = Transform3D(Basis.looking_at(way, Vector3.UP if absf(way.normalized().y) < 0.95 else Vector3.FORWARD) * Basis.from_scale(Vector3(thick, thick, way.length())), (from + to) * 0.5)
	_inside.add_child(bar)


## The wheel, and the driver's own hands and sleeves on it at a quarter to three.
func _build_wheel() -> void:
	var rim := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = HANDS - 0.014
	ring.outer_radius = HANDS + 0.014
	ring.rings = 32
	ring.ring_segments = 10
	rim.mesh = ring
	rim.material_override = Content.material("rubber", "plastic")
	rim.rotation.x = PI * 0.5
	_wheel.add_child(rim)
	var body: Node3D = _world.player.body()
	var parts := [
		{"type": "rounded", "size": [HANDS * 2.0, 0.035, 0.016], "radius": 0.007, "color": "dark", "material": "plastic"},
		{"type": "rounded", "size": [0.035, HANDS, 0.016], "radius": 0.007, "offset": [0, -HANDS * 0.5, 0], "color": "dark", "material": "plastic"},
		{"type": "rounded", "size": [0.11, 0.09, 0.035], "radius": 0.015, "offset": [0, 0, 0.004], "color": "dark", "material": "plastic"},
	]
	for x: float in [-1.0, 1.0]:
		parts.append({"type": "rounded", "size": [0.055, 0.095, 0.06], "radius": 0.025, "offset": [x * (HANDS + 0.008), 0.0, 0.012], "color": body.skin, "material": "skin"})
		parts.append({"type": "rounded", "size": [0.07, 0.024, 0.026], "radius": 0.011, "offset": [x * (HANDS - 0.02), 0.045, 0.026], "rot": [0, 0, x * 25.0], "color": body.skin, "material": "skin"})
		for finger in 4:  # (round the rim, seen from their backs)
			parts.append({"type": "rounded", "size": [0.05, 0.019, 0.022], "radius": 0.009, "offset": [x * (HANDS - 0.012), 0.024 - finger * 0.0205, 0.034 - absf(finger - 1.0) * 0.002], "rot": [0, x * 18.0, x * (6.0 - finger * 5.0)], "color": body.skin, "material": "skin"})
		# (An arm, from the wrist down and back to a sleeve.)
		var way := Vector3(x * 0.242, -0.597, 0.764)
		var wrist := Vector3(x * (HANDS + 0.012), -0.03, 0.03)
		for one: Array in [[0.16, 0.34, 0.06, body.skin, "skin"], [0.36, 0.18, 0.096, body.shirt, "cloth"]]:
			var at := wrist + way * float(one[0])
			parts.append({"type": "capsule", "size": [one[2], one[1], one[2]], "offset": [at.x, at.y, at.z], "rot": [-52, 0, x * 14.0], "color": one[3], "material": one[4]})
	_wheel.add_child(Content.build_model({"parts": parts}))
