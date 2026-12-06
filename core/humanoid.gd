extends Node3D
## A low-poly person with realistic proportions and simple procedural animation
## (walk cycle, idle breathing, sitting and riding poses). Faces -Z.
##
## Limbs hang from pivot nodes at the hips and shoulders, so swinging a pivot moves the
## whole limb naturally. A limb hangs down, so turning its pivot by a positive angle
## about X swings it forward (toward -Z) and a negative one swings it back.

var shirt := "blue"
var pants := "denim"
var skin := "skin"
var hair := "hair"
var hijab := false

var pose := "stand"  # stand, sit, down, prone, thrown, ride, swim
## Arms held forward, holding something in front of the chest.
var carrying := false:
	set(value):
		if value == carrying:
			return  # (asked every time the player's stats change: don't redo the pose)
		carrying = value
		set_pose(pose)
var _phase := 0.0
var _hips: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _shoulders: Array[Node3D] = []
var _torso: Node3D
var _pelvis: Node3D


var _shirt_parts: Array[MeshInstance3D] = []


## Changes the shirt colour of a built humanoid (new clothes).
func set_shirt(color_name: String) -> void:
	shirt = color_name
	for part in _shirt_parts:
		part.material_override = Content.material(color_name, "cloth")


## A cap's colour instead of hair (set before the body is built); "" for none.
var cap := ""


func configure(p_shirt: String, p_pants: String, p_skin: String, p_hijab := false) -> void:
	shirt = p_shirt
	pants = p_pants
	skin = p_skin
	hijab = p_hijab


func _ready() -> void:
	_pelvis = Node3D.new()
	_pelvis.position.y = 0.92
	add_child(_pelvis)
	for side in [-1, 1]:
		var hip := Node3D.new()
		hip.position = Vector3(side * 0.1, 0, 0)
		_pelvis.add_child(hip)
		_part(hip, "capsule", Vector3(0.17, 0.48, 0.17), Vector3(0, -0.22, 0), pants)
		var knee := Node3D.new()
		knee.position.y = -0.44
		hip.add_child(knee)
		_part(knee, "capsule", Vector3(0.15, 0.48, 0.15), Vector3(0, -0.22, 0), pants)
		_part(knee, "box", Vector3(0.12, 0.08, 0.26), Vector3(0, -0.44, -0.05), "dark", "rubber")
		_hips.append(hip)
		_knees.append(knee)
	_torso = Node3D.new()
	_pelvis.add_child(_torso)
	_shirt_parts.append(_part(_torso, "capsule", Vector3(0.4, 0.66, 0.25), Vector3(0, 0.3, 0), shirt, "cloth"))
	_part(_torso, "cylinder", Vector3(0.1, 0.12, 0.1), Vector3(0, 0.66, 0), skin, "skin")
	_part(_torso, "sphere", Vector3(0.23, 0.27, 0.24), Vector3(0, 0.84, 0), skin, "skin")
	if hijab:
		_part(_torso, "sphere", Vector3(0.28, 0.33, 0.29), Vector3(0, 0.86, 0.02), "hijab", "cloth")
		_part(_torso, "capsule", Vector3(0.36, 0.3, 0.28), Vector3(0, 0.64, 0), "hijab", "cloth")
	elif cap != "":
		# A peaked cap (police).
		_part(_torso, "cylinder", Vector3(0.27, 0.1, 0.28), Vector3(0, 0.97, 0.0), cap, "cloth")
		_part(_torso, "box", Vector3(0.22, 0.02, 0.12), Vector3(0, 0.93, -0.16), "dark", "cloth")
	else:
		_part(_torso, "sphere", Vector3(0.25, 0.15, 0.26), Vector3(0, 0.93, 0.02), hair, "cloth")
	for side in [-1, 1]:
		var shoulder := Node3D.new()
		shoulder.position = Vector3(side * 0.26, 0.56, 0)
		_torso.add_child(shoulder)
		_shirt_parts.append(_part(shoulder, "capsule", Vector3(0.11, 0.34, 0.11), Vector3(0, -0.15, 0), shirt, "cloth"))
		_part(shoulder, "capsule", Vector3(0.09, 0.34, 0.09), Vector3(0, -0.44, 0), skin, "skin")
		_shoulders.append(shoulder)
	set_pose(pose)


## People are small: past this distance they are a pixel or two, so skip drawing them.
const VISIBLE_UP_TO := 160.0


func _part(parent: Node3D, type: String, size: Vector3, pos: Vector3, color: String, kind := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Content.unit_mesh(type)
	var scale := Vector3(size.x, size.y * 0.5, size.z) if type == "capsule" else size
	mi.transform = Transform3D(Basis.from_scale(scale), pos)
	mi.material_override = Content.material(color, kind)
	mi.visibility_range_end = VISIBLE_UP_TO
	parent.add_child(mi)
	return mi


func set_pose(p_pose: String) -> void:
	pose = p_pose
	if _hips.is_empty():
		return
	for i in 2:
		_hips[i].rotation = Vector3.ZERO
		_knees[i].rotation = Vector3.ZERO
		_shoulders[i].rotation = Vector3(0, 0, (0.08 if i == 0 else -0.08))
	_torso.rotation = Vector3.ZERO
	_pelvis.rotation = Vector3.ZERO
	_pelvis.position.y = 0.92
	if carrying:
		for i in 2:
			_shoulders[i].rotation = Vector3(deg_to_rad(62), 0, deg_to_rad(18 if i == 0 else -18))
	match pose:
		"sit":
			_pelvis.position.y = 0.47
			for i in 2:
				_hips[i].rotation.x = deg_to_rad(90)
				_knees[i].rotation.x = deg_to_rad(-90)
		"down":
			# Knocked down: the whole body tips over onto its back, arms flung out.
			_pelvis.position.y = 0.14
			_pelvis.rotation.x = deg_to_rad(90)
			for i in 2:
				_shoulders[i].rotation = Vector3(0, 0, deg_to_rad(70 if i == 0 else -70))
				_knees[i].rotation.x = deg_to_rad(-15)
		"prone":
			# Down on the face, head the way they were going.
			_pelvis.position.y = 0.14
			_pelvis.rotation.x = deg_to_rad(-90)
			for i in 2:
				_shoulders[i].rotation = Vector3(deg_to_rad(165), 0, deg_to_rad(-30 if i == 0 else 30))
				_knees[i].rotation.x = deg_to_rad(-12)
		"thrown":
			# Off their feet and in the air: limbs flung out; tumble() tips the body over.
			for i in 2:
				_shoulders[i].rotation = Vector3(deg_to_rad(30), 0, deg_to_rad(100 if i == 0 else -100))
				_hips[i].rotation = Vector3(deg_to_rad(25 if i == 0 else -20), 0, deg_to_rad(-10 if i == 0 else 10))
				_knees[i].rotation.x = deg_to_rad(-35)
		"swim":
			_stroke = 0.0  # upright, treading water, until swim() says otherwise
		"ride":
			_pelvis.position.y = 0.86
			_torso.rotation.x = deg_to_rad(-12)
			for i in 2:
				_hips[i].rotation = Vector3(deg_to_rad(75), 0, deg_to_rad(-12 if i == 0 else 12))
				_knees[i].rotation.x = deg_to_rad(-80)
				_shoulders[i].rotation = Vector3(deg_to_rad(55), 0, 0)


## A quick jab with the right arm.
func punch() -> void:
	if _shoulders.is_empty():
		return
	var arm: Node3D = _shoulders[1]
	var tween := create_tween()
	tween.tween_property(arm, "rotation:x", deg_to_rad(95), 0.08)
	tween.tween_property(arm, "rotation:x", 0.0, 0.18)


## speed in m/s. Call every frame.
func animate(speed: float, delta: float) -> void:
	if pose != "stand" or _hips.is_empty():
		return
	if speed > 0.2:
		_phase += delta * (4.0 + speed * 1.6)
		var swing := clampf(speed / 4.0, 0.3, 1.0) * 0.6
		for i in 2:
			var s := sin(_phase + PI * i) * swing
			_hips[i].rotation.x = s
			_knees[i].rotation.x = -maxf(0.0, -sin(_phase + PI * i + 0.6)) * swing * 1.4
			if not carrying:
				_shoulders[i].rotation.x = -s * 0.8
		_pelvis.position.y = 0.92 + absf(sin(_phase)) * 0.03
	else:
		_phase += delta * 1.5
		for i in 2:
			_hips[i].rotation.x = lerpf(_hips[i].rotation.x, 0.0, 10.0 * delta)
			_knees[i].rotation.x = lerpf(_knees[i].rotation.x, 0.0, 10.0 * delta)
			if not carrying:
				_shoulders[i].rotation.x = lerpf(_shoulders[i].rotation.x, 0.0, 10.0 * delta)
		_torso.scale.y = 1.0 + sin(_phase) * 0.006


## In the air after a blow, pose "thrown": `share` goes from 0 (still upright) to 1 (lying
## along the ground, as "prone" or "down" will have it when they land). Face down when
## thrown the way they face, on the back otherwise.
func tumble(share: float, face_down: bool) -> void:
	if pose != "thrown" or _hips.is_empty():
		return
	_pelvis.rotation.x = deg_to_rad(-90.0 if face_down else 90.0) * share
	_pelvis.position.y = lerpf(0.92, 0.14, share)


## How far the body has tipped from treading water (0, upright) to a crawl (1, lying
## along the surface).
var _stroke := 0.0


## In the water, pose "swim": the feet (this node's origin) hang `float_depth` under the
## surface. Standing still you tread water, upright with the shoulders out; moving, the
## body lies along the surface and crawls. Holding something, you stay upright and kick.
## speed in m/s. Call every frame instead of animate().
func swim(speed: float, delta: float, float_depth := 1.35) -> void:
	if pose != "swim" or _hips.is_empty():
		return
	var crawl := speed > 0.3 and not carrying
	_stroke = move_toward(_stroke, 1.0 if crawl else 0.0, delta * 2.5)
	_phase += delta * (2.5 + speed * 1.2)
	# Lying down, head forward: the back is awash and the face clear of the water.
	_pelvis.rotation.x = deg_to_rad(-72.0) * _stroke
	_pelvis.position.y = lerpf(0.92, float_depth - 0.05, _stroke)
	for i in 2:
		var beat := sin(_phase * (2.0 if crawl else 1.0) + PI * i)
		_hips[i].rotation = Vector3(beat * 0.3, 0, 0)
		_knees[i].rotation.x = -maxf(0.0, beat) * 0.5
		if carrying:
			continue
		var out := -1.0 if i == 0 else 1.0
		# Treading: arms out to the sides, sculling. Crawling: each arm in turn goes up
		# over the back, forward, and pulls down through the water.
		var tread := Vector3(deg_to_rad(25) + sin(_phase + PI * i) * 0.3, 0, out * deg_to_rad(55))
		var over := Vector3(-(_phase + PI * i), 0, out * 0.15)
		_shoulders[i].rotation = over if _stroke >= 1.0 else tread.lerp(Vector3(wrapf(over.x, -PI, PI), 0, over.z), _stroke)
