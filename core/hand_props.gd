extends RefCounted
## What people of the street have in their hands: a fishing rod, a cup, a bag, a guitar. One
## small mesh for all of a kind, hung on the right forearm of a body (core/humanoid.gd). In
## the forearm's own space the hand is down (-Y), and for a forearm held out level the sky
## is at -Z. (The broom and the phone come with the poses that need them.)

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const StreetKit := preload("res://core/street_kit.gd")
const Shapes := preload("res://core/shapes.gd")
const Motion := preload("res://core/body_motion.gd")

const KINDS := ["rod", "cup", "bag", "loot", "case", "guitar", "hose", "tool", "towel", "glass", "plate", "book", "popcorn", "bar", "comb",
		"umbrella", "umbrella_red", "umbrella_teal", "umbrella_yellow", "newspaper", "crate", "parcel", "sack"]
## Held out in front with both hands.
const BOTH_HANDS := ["rod", "cup", "guitar", "hose", "popcorn", "crate", "parcel"]
## Laid out on the ground they are about to lie down on, and taken up when they are on their
## feet again (s after they begin to get up).
const LAID := ["towel"]
const TAKEN_UP := 0.6
const SPREAD := "Laid"
## Hung on another bone than the right forearm.
const BONE := {"guitar": "spine", "umbrella": "spine", "umbrella_red": "spine", "umbrella_teal": "spine", "umbrella_yellow": "spine", "newspaper": "spine"}
const UMBRELLAS := {"umbrella": "2b2f38", "umbrella_red": "b8322f", "umbrella_teal": "1f7f86", "umbrella_yellow": "e0a92e"}
## How far a hand is closed round one, and how far in from the middle of the hand its middle
## is, for what is thicker than a handle (m).
const CLOSES := {"rod": 0.85, "cup": 0.5, "bag": 0.95, "loot": 0.8, "case": 0.95, "guitar": 0.35, "hose": 0.55, "tool": 0.95, "glass": 0.5, "plate": 0.3, "book": 0.3, "popcorn": 0.3, "bar": 0.95, "comb": 0.8, "umbrella": 0.95, "umbrella_red": 0.95, "umbrella_teal": 0.95, "umbrella_yellow": 0.95, "crate": 0.3, "parcel": 0.3, "sack": 0.95}
const THICK := {"cup": 0.056, "glass": 0.054, "hose": 0.045, "popcorn": 0.03, "plate": 0.0, "book": 0.0}
const VISIBLE_UP_TO := 60.0
const HAND := "Prop"

static var _meshes: Dictionary = {}


## Puts one of KINDS in someone's hand, in place of what was there ("": nothing).
static func give(body: Node3D, what: String) -> void:
	var held: String = body.get_meta(&"prop", "")
	if held == what:
		return
	var pelvis: Node3D = body.get("_pelvis")
	if pelvis == null:
		return
	body.set_meta(&"prop", what)
	if held in LAID:
		_take_up(body)
	var hand := pelvis.get_node_or_null(HAND)
	body.carrying = what in BOTH_HANDS
	body.grip(1, CLOSES.get(what, 0.0))
	body.grip(0, CLOSES[what] if what in BOTH_HANDS else 0.0)
	if what == "" or what in LAID:
		if hand:
			hand.visible = false
		if what != "":
			_lay_out(body, what)
		return
	if hand == null:
		hand = BoneAttachment3D.new()
		hand.name = HAND
		pelvis.add_child(hand)
		var made := MeshInstance3D.new()
		made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		made.visibility_range_end = VISIBLE_UP_TO
		hand.add_child(made)
	hand.bone_name = BONE.get(what, "forearm_r")
	hand.visible = true
	(hand.get_child(0) as MeshInstance3D).mesh = mesh_of(what)


## Where they stand, along the way they face: it stays there whatever they do.
static func _lay_out(body: Node3D, what: String) -> void:
	var laid: MeshInstance3D = body.get_node_or_null(SPREAD)
	if laid == null:
		laid = MeshInstance3D.new()
		laid.name = SPREAD
		laid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		laid.visibility_range_end = VISIBLE_UP_TO
		laid.top_level = true
		body.add_child(laid)
	elif laid.has_meta(&"going"):
		(laid.get_meta(&"going") as Tween).kill()
	laid.mesh = mesh_of(what)
	laid.visible = true
	# (A body that comes round is not yet as its owner is.)
	var whose: Node3D = body.get_parent_node_3d() if body.get("comes_round") else body
	laid.global_transform = whose.global_transform * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.14, 0.0))


static func _take_up(body: Node3D) -> void:
	var laid: MeshInstance3D = body.get_node_or_null(SPREAD)
	if laid == null or not laid.is_inside_tree():
		return
	var going := laid.create_tween()
	going.tween_interval(TAKEN_UP)
	going.tween_callback(laid.hide)
	laid.set_meta(&"going", going)


static func mesh_of(what: String) -> Mesh:
	if not _meshes.has(what):
		var batch := MeshBatcher.new()
		var palm := Vector3.ZERO if BONE.has(what) or what in LAID else Motion.grasp(1, THICK.get(what, Motion.GRASP))
		var put := func(shape: Array, at: Transform3D, color: String) -> void:
			batch.put(shape, at.translated(palm), Color(color), "paint")
		match what:
			"rod":
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0, 0.22, 0.14), Vector3(0, -0.35, -0.28), Vector3(0, -0.9, -0.74), Vector3(0, -1.45, -1.13), Vector3(0, -2.0, -1.42)]), PackedFloat32Array([0.014, 0.012, 0.009, 0.006, 0.003]), 6), Transform3D.IDENTITY, "3b3f46")
				put.call(StreetKit.unit("drum"), StreetKit.sized(Vector3(0.06, 0.05, 0.06), Vector3(0, -0.06, 0.02), Vector3(0, 0, 90)), "c9ccd1")
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0, -2.0, -1.42), Vector3(0, -2.5, 2.0)]), PackedFloat32Array([0.002]), 3), Transform3D.IDENTITY, "e8edf0")
			"cup":
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0, 0, 0.055), Vector3(0, 0, -0.06)]), PackedFloat32Array([0.028, 0.037]), 9, true), Transform3D.IDENTITY, "efe9df")
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0, 0, 0.025), Vector3(0, 0, -0.025)]), PackedFloat32Array([0.0325, 0.036]), 9), Transform3D.IDENTITY, "b5651d")
			"bag":
				put.call(Shapes.rounded_box(Vector3(0.11, 0.21, 0.30), 0.05), _at(Vector3(0, -0.30, 0)), "a8323e")
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0, -0.21, -0.10), Vector3(0, -0.005, -0.06), Vector3(0, -0.005, 0.04), Vector3(0, -0.21, 0.10)]), PackedFloat32Array([0.009]), 5), Transform3D.IDENTITY, "6d1f28")
				put.call(StreetKit.unit("bead"), StreetKit.sized(Vector3(0.03, 0.03, 0.03), Vector3(0.05, -0.25, 0)), "e8c25a")
			"loot":
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0, -0.02, 0), Vector3(0, -0.10, 0), Vector3(0, -0.20, 0), Vector3(0, -0.36, 0), Vector3(0, -0.45, 0)]), PackedFloat32Array([0.05, 0.03, 0.12, 0.17, 0.09]), 10, true), Transform3D.IDENTITY, "7c6a4d")
			"case":
				put.call(Shapes.rounded_box(Vector3(0.15, 0.27, 0.42), 0.04), _at(Vector3(0, -0.19, 0)), "d8412f")
				for turned in 2:
					put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(0.156, 0.15, 0.045) if turned == 0 else Vector3(0.156, 0.045, 0.15), Vector3(0, -0.19, 0)), "f4f4f0")
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0, -0.06, -0.09), Vector3(0, -0.01, -0.07), Vector3(0, -0.01, 0.07), Vector3(0, -0.06, 0.09)]), PackedFloat32Array([0.012]), 5), Transform3D.IDENTITY, "2b2b30")
			"guitar":
				# (Flat against the belly, its neck up to the left hand.)
				var flat := Basis(Vector3.RIGHT, PI * 0.5)
				var middle := Vector3(0.10, 0.04, -0.21)
				put.call(CityShapes.extrude(CityShapes.circle(0.38, 18), -0.045, 0.045, true, true), Transform3D(flat, middle), "b06a32")
				put.call(CityShapes.extrude(CityShapes.circle(0.28, 18), -0.044, 0.044, true, true), Transform3D(flat, middle + Vector3(-0.20, 0.06, 0)), "b06a32")
				put.call(CityShapes.extrude(CityShapes.circle(0.10, 12), -0.047, 0.047, true, true), Transform3D(flat, middle + Vector3(-0.12, 0.035, 0)), "2a1b12")
				put.call(CityShapes.tube(PackedVector3Array([middle + Vector3(-0.28, 0.085, -0.03), middle + Vector3(-0.80, 0.24, -0.03)]), PackedFloat32Array([0.026, 0.02]), 6), Transform3D.IDENTITY, "3a2619")
				put.call(Shapes.rounded_box(Vector3(0.15, 0.07, 0.03), 0.012), Transform3D(Basis(Vector3.BACK, -0.28), middle + Vector3(-0.86, 0.257, -0.03)), "3a2619")
			"hose":
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0, 0.55, 0.35), Vector3(0, 0.25, 0.10), Vector3(0, 0.0, 0.0), Vector3(0, -0.22, 0.0)]), PackedFloat32Array([0.035, 0.035, 0.035, 0.03]), 7), Transform3D.IDENTITY, "c9a23a")
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0, -0.2, 0), Vector3(0, -0.34, 0), Vector3(0, -0.42, 0)]), PackedFloat32Array([0.038, 0.026, 0.034]), 8, true), Transform3D.IDENTITY, "c8382f")
			"towel":
				# (As it is under someone on their back, whose back is +Z and whose head is up.)
				for k in 6:
					put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(0.86, 0.34, 0.02), Vector3(0, -0.92 + k * 0.34, 0.135)), "f4f4f0" if k % 2 == 0 else "2ea3a0")
			"glass":
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0, 0, 0.06), Vector3(0, 0, -0.07)]), PackedFloat32Array([0.026, 0.036]), 10, true), Transform3D.IDENTITY, "d99a3c")
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0, 0, -0.07), Vector3(0, 0, -0.09)]), PackedFloat32Array([0.036, 0.034]), 10, true), Transform3D.IDENTITY, "fbf3e0")
			"plate":
				put.call(CityShapes.tube(PackedVector3Array([Vector3(-0.05, -0.05, 0.0), Vector3(0.05, -0.05, -0.01)]), PackedFloat32Array([0.035, 0.03]), 9, true), Transform3D.IDENTITY, "d39a55")
				put.call(CityShapes.tube(PackedVector3Array([Vector3(-0.045, -0.05, -0.012), Vector3(0.045, -0.05, -0.022)]), PackedFloat32Array([0.031, 0.027]), 9, true), Transform3D.IDENTITY, "7f9a3e")
			"book":
				for side: float in [-1.0, 1.0]:
					put.call(StreetKit.unit("box"), Transform3D(Basis(Vector3.UP, side * 0.22), Vector3(-0.085 + side * 0.075, -0.02, -0.03)) * Transform3D(Basis.from_scale(Vector3(0.15, 0.21, 0.018)), Vector3.ZERO), "f1ead8")
					put.call(StreetKit.unit("box"), Transform3D(Basis(Vector3.UP, side * 0.22), Vector3(-0.085 + side * 0.077, -0.02, -0.018)) * Transform3D(Basis.from_scale(Vector3(0.155, 0.22, 0.008)), Vector3.ZERO), "8c3a34")
			"popcorn":
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0, 0, 0.07), Vector3(0, 0, -0.08)]), PackedFloat32Array([0.045, 0.062]), 10), Transform3D.IDENTITY, "c8382f")
				for k in 7:
					put.call(StreetKit.unit("bead"), StreetKit.sized(Vector3.ONE * 0.045, Vector3(cos(k * 2.4) * 0.035 * (k % 3), sin(k * 2.4) * 0.035 * (k % 3), -0.09)), "f6e6b4")
			"bar":
				# (Across both hands on a bench, its weights outside them.)
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0.62, 0, 0), Vector3(-1.16, 0, 0)]), PackedFloat32Array([0.014]), 6, true), Transform3D.IDENTITY, "c4c9cd")
				for x: float in [0.46, 0.51, -1.0, -1.05]:
					put.call(StreetKit.unit("drum"), StreetKit.sized(Vector3(0.36, 0.045, 0.36), Vector3(x, 0, 0), Vector3(0, 0, 90)), "2f3136")
			"umbrella", "umbrella_red", "umbrella_teal", "umbrella_yellow":
				# (Seen from the waist, upright over the head, for the pose "umbrella".)
				var hand := Vector3(0.12, 0.205, -0.29)
				var top := Vector3(0.05, 0.99, -0.08)
				var up := (top - hand).normalized()
				put.call(CityShapes.tube(PackedVector3Array([hand - up * 0.07, hand + up * 0.05]), PackedFloat32Array([0.016]), 5, true), Transform3D.IDENTITY, "3a2619")
				put.call(CityShapes.tube(PackedVector3Array([hand + up * 0.05, top + up * 0.05]), PackedFloat32Array([0.008]), 4, true), Transform3D.IDENTITY, "9aa0a6")
				put.call(CityShapes.tube(PackedVector3Array([top - up * 0.19, top - up * 0.12, top - up * 0.04, top]), PackedFloat32Array([0.54, 0.45, 0.25, 0.02]), 8, true), Transform3D.IDENTITY, UMBRELLAS[what])
			"newspaper":
				put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(0.44, 0.014, 0.31), Vector3(0, 0.765, -0.05), Vector3(-6, 0, 0)), "dcd8cc")
				for k in 3:
					put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(0.36, 0.004, 0.03 if k > 0 else 0.055), Vector3(0, 0.776, 0.04 - k * 0.08), Vector3(-6, 0, 0)), "8d8a84")
			"comb":
				put.call(StreetKit.unit("box"), StreetKit.sized(Vector3(0.012, 0.16, 0.03), Vector3(0, -0.08, 0)), "2b2b30")
			"crate", "parcel":
				# (Between the two hands, in front of the belly.)
				var size := Vector3(0.44, 0.30, 0.32) if what == "crate" else Vector3(0.36, 0.24, 0.28)
				var held := Basis(Vector3.RIGHT, PI * 0.5)
				var in_front := Vector3(-0.19, 0.0, -0.03)
				put.call(StreetKit.unit("box"), Transform3D(held * Basis.from_scale(size), in_front), "a9743f" if what == "crate" else "c69a63")
				if what == "crate":
					for k in 2:
						put.call(StreetKit.unit("box"), Transform3D(held * Basis.from_scale(Vector3(0.46, 0.055, 0.34)), in_front + held * Vector3(0, -0.09 + k * 0.18, 0)), "7d5229")
				else:
					put.call(StreetKit.unit("box"), Transform3D(held * Basis.from_scale(Vector3(0.05, 0.245, 0.285)), in_front), "e6d3ad")
			"sack":
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0, -0.02, 0), Vector3(0, -0.09, 0), Vector3(0, -0.20, 0), Vector3(0, -0.42, 0), Vector3(0, -0.56, 0)]), PackedFloat32Array([0.045, 0.025, 0.13, 0.19, 0.10]), 10, true), Transform3D.IDENTITY, "2e3238")
			"tool":
				put.call(CityShapes.tube(PackedVector3Array([Vector3(0, 0.08, 0), Vector3(0, -0.34, 0), Vector3(0.05, -0.41, 0)]), PackedFloat32Array([0.013]), 5, true), Transform3D.IDENTITY, "8c939b")
		_meshes[what] = batch.build().mesh
	return _meshes[what]


static func _at(place: Vector3) -> Transform3D:
	return Transform3D(Basis(), place)
