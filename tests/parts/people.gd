extends RefCounted
## core/humanoid.gd: people look and move like people, and each is one draw.

const Humanoid := preload("res://core/humanoid.gd")
const Body := preload("res://core/body_mesh.gd")
const STEP := 1.0 / 60.0

var _t: Node


func run(t: Node) -> void:
	_t = t
	_one_draw()
	_looks()
	_walks()
	await _poses()


func _made(shirt := "red", pants := "denim", skin := "skin", hijab := false, cap := "") -> Node3D:
	var body: Node3D = Humanoid.new()
	body.configure(shirt, pants, skin, hijab)
	body.cap = cap
	_t.add_child(body)
	return body


func _meshes(body: Node3D) -> Array[Node]:
	return body.find_children("*", "GeometryInstance3D", true, false)


func _one_draw() -> void:
	var most := 0
	var least := 1 << 30
	var far := 0
	var single := true
	var whole := true
	for shirt in ["red", "blue", "white", "mustard", "navy", "teal_dark"]:
		for skin in ["skin_light", "skin_dark"]:
			for dress in [[false, ""], [true, ""], [false, "navy"]]:
				var body := _made(shirt, "denim", skin, dress[0], dress[1])
				var parts := _meshes(body)
				var mesh: Mesh = parts[0].mesh
				single = single and parts.size() == 1 and mesh.get_surface_count() == 1
				var arrays := mesh.surface_get_arrays(0)
				var triangles: int = arrays[Mesh.ARRAY_INDEX].size() / 3
				most = maxi(most, triangles)
				least = mini(least, triangles)
				# (Two bytes a corner: a body has far fewer than 65,536 points.)
				var lods: Array = RenderingServer.mesh_get_surface(mesh.get_rid(), 0)["lods"]
				far = maxi(far, (lods[-1]["index_data"] as PackedByteArray).size() / 6 if lods.size() == 2 else 1 << 30)
				for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
					whole = whole and p.is_finite() and p.y > -0.01 and p.y < 1.9 and absf(p.x) < 0.4 and absf(p.z) < 0.3
				for n: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
					whole = whole and n.length() > 0.9
				body.free()
	_t.check(single, "whoever they are, a person is one mesh with one surface: one draw")
	_t.check(least > 1200 and most <= 2500, "a person has %d to %d triangles close by" % [least, most])
	_t.check(far > 100 and far < 520, "and %d at the most far off" % far)
	_t.check(whole, "every point of a body is within a body's size, with a normal")


func _looks() -> void:
	var one := _made("red", "denim", "skin_tan")
	var again := _made("red", "denim", "skin_tan")
	_t.check(_meshes(one)[0].mesh == _meshes(again)[0].mesh and one._pelvis.scale == again._pelvis.scale, "the same person looks the same wherever they are met, and shares one mesh")
	one.set_shirt("green")
	_t.check(_meshes(one)[0].mesh == _meshes(again)[0].mesh and one.shirt == "green"
			and _meshes(one)[0].get_instance_shader_parameter(&"top_color") == Content.color("green")
			and _meshes(again)[0].get_instance_shader_parameter(&"top_color") == Content.color("red"), "a new shirt changes the shirt and nobody else's")
	var kinds := {}
	var heights := {}
	var people: Array[Node3D] = []
	for shirt in ["red", "blue", "white", "mustard", "navy", "teal_dark", "green", "yellow"]:
		for skin in ["skin_light", "skin_medium", "skin_dark"]:
			var body := _made(shirt, "denim", skin)
			people.append(body)
			kinds[_meshes(body)[0].mesh] = true
			heights[body._pelvis.scale.y] = true
	_t.check(kinds.size() >= 8 and heights.size() >= 6, "24 people are dressed %d ways and of %d heights" % [kinds.size(), heights.size()])
	for body in people + [one, again]:
		body.free()


## The lowest point of a foot's sole (heel or toes), seen from the person: they face -Z.
func _sole(body: Node3D, which: int) -> Vector3:
	var foot: Transform3D = body.foot(which)
	var heel := foot * Vector3(0, -Body.ANKLE, 0.06)
	var toes := foot * Vector3(0, -Body.ANKLE, -0.15)
	return heel if heel.y < toes.y else toes


## Walks someone on for a few cycles: how far a planted foot slips over the ground during a
## stance at the most (m), how far they step, the share of the time with a foot down, and
## the lowest a foot goes.
func _walked(speed: float) -> Dictionary:
	var body := _made()
	for i in 90:
		body.animate(speed, STEP)
	var out := {"slip": 0.0, "step": 0.0, "down": 0, "low": 0.0, "both": 0}
	var began := [NAN, NAN]
	var at := 0.0
	for i in 240:
		body.animate(speed, STEP)
		at += speed * STEP
		var down := 0
		for which in 2:
			var sole := _sole(body, which)
			out["low"] = minf(out["low"], sole.y)
			var ground: float = at - sole.z  # where on the ground it is
			if sole.y < 0.006 * body._size:
				down += 1
				if is_nan(began[which]) or absf(ground - began[which]) > 0.15:
					began[which] = ground  # (down again, or over from the heel onto the toes)
				out["slip"] = maxf(out["slip"], absf(ground - began[which]))
			else:
				began[which] = NAN
		out["down"] += 1 if down > 0 else 0
		out["both"] += 1 if down == 2 else 0
		out["step"] = maxf(out["step"], absf(body.foot(0).origin.z - body.foot(1).origin.z))
	body.free()
	return out


func _walks() -> void:
	var walk := _walked(1.4)
	var run := _walked(4.5)
	var sprint := _walked(8.0)
	_t.check(walk["slip"] < 0.05 and run["slip"] < 0.09, "a planted foot stays where it is (slips %.3f m walking, %.3f running, %.3f flat out)" % [walk["slip"], run["slip"], sprint["slip"]])
	_t.check(walk["down"] == 240 and walk["both"] > 20 and run["down"] < 200 and run["both"] == 0, "walking there is always a foot down and at times both; running at times none (%d and %d frames of 240, %d with both)" % [walk["down"], run["down"], walk["both"]])
	_t.check(walk["step"] > 0.45 and run["step"] > walk["step"] and sprint["step"] > run["step"], "the faster the longer the step (%.2f, %.2f, %.2f m)" % [walk["step"], run["step"], sprint["step"]])
	_t.check(minf(walk["low"], minf(run["low"], sprint["low"])) > -0.04, "no foot goes into the ground (%.3f m)" % minf(walk["low"], minf(run["low"], sprint["low"])))


func _poses() -> void:
	var body := _made("red", "dark", "skin_tan")
	_t.check(absf(body.foot(0).origin.z - body.foot(1).origin.z) < 0.03 and absf(body.foot(0).origin.y - Body.ANKLE) < 0.03, "standing, both feet are on the ground side by side")
	var hips := {}
	for pose in ["sit", "ride", "down", "prone"]:
		body.set_pose(pose)
		body.settle()
		hips[pose] = body._pelvis.position.y
	var usual := {"sit": 0.47, "ride": 0.86, "down": 0.14, "prone": 0.14}
	_t.check(usual.keys().all(func(pose: String) -> bool: return is_equal_approx(hips[pose], usual[pose])), "sitting, riding and lying the hips are as high as ever (%s)" % [hips])
	body.set_pose("stand")
	body.settle()
	for i in 2:
		await _t.get_tree().process_frame
	for i in 40:
		body.animate(1.4, STEP)
	# From one pose to another nothing jumps, and it does not take long.
	var last: Transform3D = body.foot(0)
	var jump := 0.0
	body.set_pose("sit")
	for i in 40:
		body._process(STEP)
		jump = maxf(jump, body.foot(0).origin.distance_to(last.origin))
		last = body.foot(0)
	_t.check(jump < 0.15 and absf(body._pelvis.position.y - 0.47) < 0.001, "from walking to sitting the legs move, not jump (%.2f m in a frame at the most)" % jump)
	_t.check(not body.is_processing(), "sitting still costs nothing")
	body.punch()
	_t.check(body.is_processing(), "a punch is thrown from any pose")
	for i in 40:
		body._process(STEP)
	_t.check(not body.is_processing(), "and then it is over")
	body.set_pose("thrown")
	body.tumble(1.0, true)
	_t.check(absf(body._pelvis.rotation.x + PI * 0.5) < 0.001 and absf(body._pelvis.position.y - 0.14) < 0.001, "thrown, they end up along the ground")
	body.set_pose("swim")
	for i in 60:
		body.swim(1.5, STEP)
	var head: float = (body._pelvis.transform * body._pelvis.get_bone_global_pose(Body.HEAD)).origin.y
	_t.check(body._stroke == 1.0 and absf(head - 1.3) < 0.35, "swimming, the head is at the surface (%.2f m up, the water 1.35)" % head)
	body.queue_free()
