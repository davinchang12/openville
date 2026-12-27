extends RefCounted
## core/humanoid.gd: people look and move like people, and each is one draw.

const Humanoid := preload("res://core/humanoid.gd")
const Body := preload("res://core/body_mesh.gd")
const Motion := preload("res://core/body_motion.gd")
const Props := preload("res://core/hand_props.gd")
const PersonScript := preload("res://core/person.gd")
const Attention := preload("res://core/attention.gd")
const Feet := preload("res://tests/feet.gd")
const STEP := 1.0 / 60.0

var _t: Node


func run(t: Node) -> void:
	_t = t
	_one_draw()
	_looks()
	_outlines()
	_hairlines()
	_tones()
	_dressed()
	_stances()
	_shifts()
	_every_picture()
	_on_their_feet()
	_in_talk()
	_clips()
	_attention()
	_walks()
	_crowd()
	_comes_round()
	_arms()
	await _poses()
	_busy()
	_low()
	_sideways()
	_hands()
	_faces()


func _made(shirt := "red", pants := "denim", skin := "skin", hijab := false, cap := "") -> Node3D:
	var body: Node3D = Humanoid.new()
	body.configure(shirt, pants, skin, hijab)
	body.cap = cap
	_t.add_child(body)
	body._stands_for = INF  # (they stand as they are told to: `_shifts` is about how they go on)
	return body


func _meshes(body: Node3D) -> Array[Node]:
	return body.find_children("*", "GeometryInstance3D", true, false)


func _one_draw() -> void:
	var most := 0
	var least := 1 << 30
	var far := 0
	var finest := 0
	var changed := true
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
				body.be_close(true)
				var closer: Mesh = _meshes(body)[0].mesh
				single = single and _meshes(body).size() == 1 and closer.get_surface_count() == 1
				finest = maxi(finest, closer.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3)
				for p: Vector3 in closer.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					whole = whole and p.is_finite() and p.y > -0.01 and p.y < 1.9 and absf(p.x) < 0.4 and absf(p.z) < 0.3
				body.be_close(false)
				changed = changed and closer != mesh and _meshes(body)[0].mesh == mesh
				body.free()
	_t.check(single, "whoever they are, a person is one mesh with one surface: one draw")
	_t.check(least > 700 and most <= 1700, "a person across the street has %d to %d triangles" % [least, most])
	_t.check(changed and finest > most * 2 and finest <= 10000, "and close by up to %d, for as long as they are" % finest)
	_t.check(far > 100 and far < 450, "and %d at the most far off" % far)
	_t.check(whole, "every point of a body is within a body's size, with a normal")


func _looks() -> void:
	var one := _made("red", "denim", "skin_tan")
	var again := _made("red", "denim", "skin_tan")
	_t.check(_meshes(one)[0].mesh == _meshes(again)[0].mesh and one._pelvis.scale == again._pelvis.scale, "the same person looks the same wherever they are met, and shares one mesh")
	one.set_shirt("green")
	_t.check(_meshes(one)[0].mesh == _meshes(again)[0].mesh and one.shirt == "green"
			and _meshes(one)[0].material_override.get_shader_parameter(&"top_color") == Content.color("green")
			and _meshes(again)[0].material_override.get_shader_parameter(&"top_color") == Content.color("red"), "a new shirt changes the shirt and nobody else's")
	# (In the Compatibility renderer's shaders there is room for 16 instances with uniforms of
	# their own. Nothing is reported past that: they are drawn with zeros, black.)
	var few: Array[String] = []
	for file in ResourceLoader.list_directory("res://core"):
		if file.ends_with(".gdshader") and (load("res://core/" + file) as Shader).code.contains("\ninstance uniform"):
			few.append(file)
	_t.check(few.is_empty(), "no shader keeps anything per instance, which a phone has room for 16 times (%s)" % [few])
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


## Up close nobody's head has corners: seen from the front, no hair nor hat has an outline
## that turns by much at any one point of its crown. (Locks stand up from it a little.)
func _outlines() -> void:
	var sharpest := 0.0
	var whose := ""
	for head: String in ["short", "crop", "swept", "tail"]:  # (curls have bumps)
		var seen := PackedVector2Array()
		for p: Vector3 in Body.near({"woman": false, "legs": "trousers", "top": "tee", "head": head}).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if p.y > 1.69:
				seen.append(Vector2(p.x, p.y))
		var hull := Geometry2D.convex_hull(seen)  # (closed: the last is the first)
		for i in range(1, hull.size() - 1):
			if minf(minf(hull[i - 1].y, hull[i].y), hull[i + 1].y) < 1.70 or hull[i].distance_to(hull[i - 1]) < 0.002 or hull[i].distance_to(hull[i + 1]) < 0.002:
				continue
			var turn := rad_to_deg(absf((hull[i] - hull[i - 1]).angle_to(hull[i + 1] - hull[i])))
			if turn > sharpest:
				sharpest = turn
				whose = head
	_t.check(sharpest > 5.0 and sharpest < 35.0, "a head of hair is round from the front (its outline turns by %.0f degrees at the most, %s)" % [sharpest, whose])


## Hair begins on the skin and not in an edge over it, whatever the cut, from near and from afar;
## and on everybody the shader has the picture to paint it with.
func _hairlines() -> void:
	var worst := 0.0
	var whose := []
	var rims := 0
	var seen := {}
	var skins := {false: Body.Head.face(false, 0, false, false, false, Body.FACE), true: Body.Head.face(false, 0, false, false, true, Body.FACE)}
	for style: String in Body.Hair.STYLES:
		for near: bool in [false, true]:
			var parts: Array = Body.Hair.pieces(style, false, near)
			if parts.is_empty() or parts[0][0] != "_cap" or seen.has(str(parts[0])):
				continue
			seen[str(parts[0])] = true
			var hair: RefCounted = Body._make(parts[0])
			for i in hair.points.size():
				var p: Vector3 = hair.points[i]
				var c := -p.z / maxf(0.001, Vector2(p.x, p.z).length())
				if int(hair.marks[i].x) != Body.SCALP or p.y > Body.Hair._hairline(c) - 0.004:
					continue
				rims += 1
				var in_there := Vector3(0, p.y, 0.005)
				var off := -INF  # (how far out of the skin of the head under it)
				for face: Vector3 in skins[near].sets[0]:
					var met: Variant = Geometry3D.ray_intersects_triangle(in_there, (p - in_there).normalized(), skins[near].points[int(face.x)], skins[near].points[int(face.y)], skins[near].points[int(face.z)])
					if met != null:
						off = maxf(off, p.distance_to(in_there) - in_there.distance_to(met))
				if absf(off) > worst:
					worst = absf(off)
					whose = parts[0]
	_t.check(rims > 200 and worst < 0.0045, "hair begins on the skin: at the hairline no cut is off it by more than %.1f mm (%s, %d places)" % [worst * 1000.0, whose, rims])
	var one := _made()
	var paint: ShaderMaterial = _meshes(one)[0].material_override
	var sheet: Texture2DArray = paint.get_shader_parameter(&"sheet")
	_t.check(sheet != null and sheet.get_layers() == 8 and sheet.get_width() == 256 and sheet.has_mipmaps(), "skin, hair and cloth have a relief of their own to show")
	one.free()


## The colour somebody is given is the colour they have: what is drawn on a face to give it cheeks
## and a brow makes it as a whole neither redder nor darker (core/person.gdshader, tools/make_people_sheet.py).
## What light does to it on top is measured in a picture: tests/look_likeness.gd `_tones`.
func _tones() -> void:
	var code: String = (load("res://core/person.gdshader") as Shader).code
	var found := RegEx.create_from_string("red > 0\\.0 \\? vec3\\(([^)]+)\\) : vec3\\(([^)]+)\\)").search(code)
	_t.check(found != null, "the shader says how blood and bone colour a face")
	if found == null:
		return
	var tints: Array[Vector3] = []
	for k in 2:
		var said := found.get_string(k + 1).split_floats(",")
		tints.append(Vector3(said[0], said[1], said[2]))
	var all := Image.new()
	all.load_webp_from_buffer(FileAccess.get_file_as_bytes("res://content/base/people.sheet"))
	# (Half the face, 0 to 0.09 m round from its middle, from the chin to the hair; a cheek; the forehead.)
	var places := {"face": [Rect2i(0, 113, 128, 220), 0.015], "cheek": [Rect2i(48, 228, 32, 32), 0.09], "forehead": [Rect2i(6, 118, 40, 28), 0.09]}
	for place: String in places:
		var where: Rect2i = places[place][0]
		var sum := Vector3.ZERO
		for y in range(where.position.y, where.end.y):
			for x in range(where.position.x, where.end.x):
				var here := all.get_pixel(x, y)
				var red := (here.a - 0.502) * 2.0
				sum += Vector3.ONE.lerp(tints[0] if red > 0.0 else tints[1], absf(red)) * here.b * 2.0
		sum /= where.get_area()
		var off := maxf(maxf(absf(sum.x - 1.0), absf(sum.y - 1.0)), absf(sum.z - 1.0))
		_t.check(off < float(places[place][1]), "skin stays the colour it was given: a %s is off it by %.1f %% %s" % [place, off * 100.0, sum])


## What people wear differs by where they are, and none of it hangs in the air.
func _dressed() -> void:
	_t.check(Body.of({"woman": false, "legs": "trousers", "top": "tee", "head": "short"}) == Body.of({"woman": false, "legs": "trousers", "top": "raglan", "head": "short"}), "tops of one cut are one mesh, however they are printed")
	var off := 0.0
	var straps := 0
	for woman: bool in [false, true]:
		for top: String in ["tee", "jacket", "smart"]:
			var trunk: RefCounted = Body._top(woman, top, Body.TOPS[top].get("tucked", false), false)
			for bag: String in Body.BAGS:
				var carried: RefCounted = Body._bag(woman, top, bag, true)
				for p: Vector3 in carried.points:
					if p.z > 0.0 or p.y > 1.42:  # (higher up it goes over the shoulder)
						continue
					straps += 1
					var in_there := Vector3(0, p.y, 0)
					var nearest := INF
					for face: Vector3 in trunk.sets[0]:
						var met: Variant = Geometry3D.ray_intersects_triangle(p + (p - in_there), (in_there - p).normalized(), trunk.points[int(face.x)], trunk.points[int(face.y)], trunk.points[int(face.z)])
						if met != null:
							nearest = minf(nearest, p.distance_to(met))
					off = maxf(off, nearest)
	_t.check(straps > 50 and off < 0.030, "the strap of a bag lies on what is worn (%.0f mm from it at the most, %d places)" % [off * 1000.0, straps])
	var gap := 0.0
	for woman: bool in [false, true]:
		for top: String in ["shirt", "polo", "palm"]:
			var kind: String = Body.TOPS[top]["collar"]
			var collar: RefCounted = Body._collar(woman, top, kind)
			# (Five lines round the neck, from what stands at it to the edge of what is folded down; the fold is the third.)
			for end: int in [0, 24]:
				gap = maxf(gap, maxf(collar.points[end].distance_to(collar.points[3 * 25 + end]), collar.points[25 + end].distance_to(collar.points[2 * 25 + end])))
	_t.check(gap < 0.004, "nobody looks into the fold of a collar at its ends (%.1f mm open)" % (gap * 1000.0))
	var worn := {}
	for where: String in ["street", "work", "office", "jakarta"]:
		worn[where] = {}
		for who in range(1, 80):
			var one: Node3D = Humanoid.new()
			one.configure("red", "denim", "skin")
			one.take_look({"who": who, "wardrobe": where})
			var how: Dictionary = Humanoid.Wardrobe.of(one)
			for what: String in [how["top"], how["hat"], how["bag"]]:
				worn[where][what] = int(worn[where].get(what, 0)) + 1
			one.free()
	_t.check(worn["jakarta"].has("batik") and worn["jakarta"].has("koko") and worn["jakarta"].has("peci") and not worn["street"].has("batik")
			and worn["work"].has("dungarees") and worn["work"].has("hard_hat") and worn["office"].has("suit") and not worn["work"].has("suit"), "by what they wear one sees where they are at home")
	_t.check(worn["street"].has("pack") and int(worn["street"].get("pack", 0)) < 30, "and some in a street carry a bag on their back (%d of 79)" % worn["street"].get("pack", 0))


## Who stands about does so each in a way of their own, on their feet.
func _stances() -> void:
	var ways := {}
	var people := 0
	for shirt in ["red", "blue", "white", "mustard", "navy", "teal_dark"]:
		for pants in ["denim", "dark"]:
			for skin in ["skin_light", "skin", "skin_tan", "skin_dark"]:
				var one := _made(shirt, pants, skin)
				ways[one._way] = int(ways.get(one._way, 0)) + 1
				people += 1
				one.free()
	_t.check(ways.size() >= 6 and ways.values().max() < people * 0.35, "in a crowd people stand in many ways (%d of them, %d of %d alike at the most)" % [ways.size(), ways.values().max(), people])
	var body := _made()
	var floating := 0.0
	var beside: Array[String] = []
	for way: int in [Motion.LOOSE, Motion.FRONT, Motion.BEHIND, Motion.BELT] + Motion.CARRIES.keys():
		body._way = way
		body._choose_stand()
		body.set_pose("stand")
		body.settle()
		for i in 60:
			body.animate(0.0, STEP)
		for which in 2:
			floating = maxf(floating, absf(_sole(body, which).y))
		if Motion.CARRIES.has(way):
			var on: int = 0 if Motion.CARRIES[way] < 0.0 else 1
			var hips := _joint(body, Body.HIPS).x
			if absf(hips - body.foot(on).origin.x) > absf(hips - body.foot(1 - on).origin.x) - 0.04:
				beside.append(str(way))
	_t.check(floating < 0.02, "however they stand, both soles are on the ground (%.3f m off at the most)" % floating)
	_t.check(beside.is_empty(), "with the weight on one leg the hips are over it (not in %s)" % [beside])
	body._way = Motion.CROSSED
	var up: Array[float] = []
	for holds in [0.0, 1.0]:  # how high the right hand is, with nothing in it and with something
		body.grip(1, holds)
		body.settle()
		for i in 30:
			body.animate(0.0, STEP)
		up.append(_palm(body, 1).y / body._size)
	_t.check(up[0] > 1.1 and up[1] < 0.95, "arms are crossed only with nothing in the hands (a hand %.2f m up, %.2f with something in it)" % up)
	body.free()


## How far apart two are in how they hold themselves: the most by which a limb of one is turned from
## the other's (degrees).
func _unlike(one: Node3D, other: Node3D) -> float:
	var most := 0.0
	for bone in Body.BONES:
		most = maxf(most, rad_to_deg(one._pelvis.get_bone_pose_rotation(bone).angle_to(other._pelvis.get_bone_pose_rotation(bone))))
	return most


## Nobody stands one way for good, nobody does what whoever is next to them does, and going from one way
## to another nothing jumps and no foot slides.
func _shifts() -> void:
	var row: Array[Node3D] = []
	var ways: Array[Dictionary] = []
	for i in 8:
		var one := _made(["red", "blue", "white", "mustard", "navy", "teal_dark", "green", "yellow"][i], "denim", ["skin_light", "skin_tan", "skin_dark"][i % 3])
		one.position.x = i * 0.9
		one._stands_for = 1.0 + i
		one.be_close(true)
		one.settle()
		row.append(one)
		ways.append({})
	var was: Array[PackedVector3Array] = []
	var stood: Array = []
	var alike := 0
	var asked := 0
	var jump := 0.0
	var slid := 0.0
	var together := 0
	var busy := 0
	for step in 60 * 45:
		var shifting := 0
		for i in row.size():
			var one := row[i]
			one.animate(0.0, STEP)
			if one.is_processing():
				one._process(STEP)
			ways[i][one._way] = true
			shifting += 1 if one._blend < 1.0 else 0
			var now := PackedVector3Array([_joint(one, Body.HEAD), _joint(one, Body.HIPS), _palm(one, 0), _palm(one, 1)])
			var feet: Array[Transform3D] = [one.foot(0), one.foot(1)]
			if step > 0:
				for k in 4:
					jump = maxf(jump, now[k].distance_to(was[i][k]))
				for which in 2:
					var by := Feet.slid(stood[i][which], feet[which], Body.ANKLE)
					slid = maxf(slid, by if by < INF else 0.0)
				was[i] = now
				stood[i] = feet
			else:
				was.append(now)
				stood.append(feet)
		busy = maxi(busy, shifting)
		if step % 30 == 0 and step > 60:
			for i in row.size() - 1:
				asked += 1
				alike += 1 if _unlike(row[i], row[i + 1]) < 12.0 else 0
	var fewest: int = ways.map(func(one: Dictionary) -> int: return one.size()).min()
	_t.check(fewest >= 2 and ways.reduce(func(sum: int, one: Dictionary) -> int: return sum + one.size(), 0) >= 20, "in three quarters of a minute everybody has stood in more than one way (%d at the least)" % fewest)
	_t.check(alike == 0, "two who stand side by side are never in the same pose (%d of %d times)" % [alike, asked])
	_t.check(busy <= 5, "nor do they all shift at once (%d of 8 at the most)" % busy)
	_t.check(jump < 0.035, "from one way to stand to another nothing jumps (%.1f cm in a picture at the most)" % (jump * 100.0))
	_t.check(slid < 0.006, "and a foot is lifted and put down, not slid (%.1f mm in a picture at the most)" % (slid * 1000.0))
	for one in row:
		one.free()


## Setting off, stopping and turning round, what is on the ground of a foot stays where it is, and
## nothing jumps.
func _on_their_feet() -> void:
	var feet := Feet.measured(_t, Humanoid, PersonScript)
	for part: String in Feet.PARTS:
		var one: Dictionary = feet[part]
		_t.check(one["mean"] < {"setting off": 0.05, "walking": 0.14, "stopping": 0.07, "turning": 0.06}[part] and one["worst"] < 0.17, "%s, a foot stays where it is on the ground (it slides %.1f cm a time, %.1f at the most)" % [part, one["mean"] * 100.0, one["worst"] * 100.0])
		_t.check(one["jump"] < 0.11, "and no leg jumps (an ankle goes %.1f cm in a picture at the most, %s)" % [one["jump"] * 100.0, part])


## Whoever stands close by moves in every picture, not only when their table has another row.
func _every_picture() -> void:
	var body := _made()
	body.settle()
	var still := 0
	var most := 0.0
	var last := Transform3D.IDENTITY
	for step in 300:
		body.animate(0.0, STEP)
		var now: Transform3D = body._pelvis.get_bone_global_pose(Body.HEAD)
		if step > 0:
			still += 1 if now == last else 0
			most = maxf(most, rad_to_deg(now.basis.get_rotation_quaternion().angle_to(last.basis.get_rotation_quaternion())))
		last = now
	_t.check(still < 5 and most < 1.6, "somebody who stands close by moves in every picture (all but %d of 300), the head by %.1f degrees at the most" % [still, most])
	body.free()


## Three in a talk have the word one after the other. Whoever has it moves their hands, the others look at
## them. When somebody goes, or something is said that is not of their talk, they stop for that.
func _in_talk() -> void:
	var who: Array[Node3D] = []
	for i in 3:
		var turn := TAU * i / 3.0
		var one := _made(["red", "blue", "white"][i])
		one.position = Vector3(sin(turn), 0.0, cos(turn)) * 0.7
		one.rotation.y = turn
		one.set_pose("talk")
		one.settle()
		who.append(one)
	var spoke := [0, 0, 0]
	var together := 0
	var moved := [0.0, 0.0]  # the hands of whoever has the word, and of those who have not
	var steps := [0, 0]
	var away := 0.0
	var jump := 0.0
	var palms: Array[Vector3] = []
	for step in 60 * 40:
		var say := who.filter(func(one: Node3D) -> bool: return one.speaking())
		together = maxi(together, say.size())
		for i in 3:
			who[i].animate(0.0, STEP)
			if who[i].is_processing():
				who[i]._process(STEP)
			for hand in 2:
				var now := _palm(who[i], hand)
				if palms.size() == 6:
					var went := now.distance_to(palms[i * 2 + hand])
					jump = maxf(jump, went)
					moved[0 if who[i].speaking() else 1] += went
					steps[0 if who[i].speaking() else 1] += 1
					palms[i * 2 + hand] = now
				else:
					palms.append(now)
			spoke[i] += 1 if who[i].speaking() else 0
		if say.size() == 1 and say[0]._speaks_for < 1.0:
			# (They have had the time to turn their heads.)
			for one in who:
				if one != say[0]:
					var to: Vector3 = one.to_local(say[0].global_position)
					away = maxf(away, absf(wrapf(atan2(-to.x, -to.z) - one._turned.x, -PI, PI)))
	_t.check(spoke.min() > 60 * 3 and together == 1, "of three who talk each has the word at times, and only one at a time (%s of %d steps)" % [spoke, 60 * 40])
	_t.check(away < 0.35, "the others look at whoever speaks (%.2f radians past them at the most)" % away)
	var says: float = moved[0] / maxi(1, steps[0]) * 60.0
	var hears: float = moved[1] / maxi(1, steps[1]) * 60.0
	_t.check(says > 0.08 and says > hears * 1.8, "and whoever speaks moves their hands to it (%.0f cm/s, those who listen %.0f)" % [says * 100.0, hears * 100.0])
	_t.check(jump < 0.05, "no hand jumps (%.1f cm in a picture at the most)" % (jump * 100.0))
	var stranger := _made("green")
	stranger.position = Vector3(3, 0, 3)
	who[1].watch(stranger, 5.0)
	who[1]._watches_for = 20.0
	for step in 60 * 9:
		for one in who:
			one.animate(0.0, STEP)
			if one.is_processing():
				one._process(STEP)
	var hush := who.all(func(one: Node3D) -> bool: return not one.speaking())
	who[1].set_pose("stand")
	_t.check(hush and who[1].talk == null and who[0].talk != null and who[0].talk.who.size() == 2, "they are quiet while one of them listens to somebody else, and whoever goes is out of it")
	stranger.free()
	for one in who:
		one.free()


## What somebody does for a moment comes out of how they stand and goes back into it, nobody does it with a
## hand that has something else to do, and nothing goes through them.
func _clips() -> void:
	var body := _made()
	body._way = Motion.EASY_LEFT
	body._choose_stand()
	body.settle()
	var jumps: Array[String] = []
	var inside: Array[String] = []
	var back: Array[String] = []
	for name_: String in Motion.CLIPS:
		var was := [_palm(body, 0), _palm(body, 1)]
		var first := was.duplicate()
		var took: bool = body.gesture(name_)
		for step in roundi(Motion.CLIPS[name_]["seconds"] / STEP) + 3:
			body.animate(0.0, STEP)
			for hand in 2:
				var now := _palm(body, hand)
				if now.distance_to(was[hand]) > 0.075:
					jumps.append("%s %.3f" % [name_, now.distance_to(was[hand])])
				# (The chest: 0.13 m deep before the middle of it, 0.17 m wide.)
				if absf(now.x) < 0.15 and now.y > 1.0 and now.y < 1.4 and now.z > -0.11 and now.z < 0.1:
					inside.append(name_)
				was[hand] = now
		if not took or maxf(was[0].distance_to(first[0]), was[1].distance_to(first[1])) > 0.05:
			back.append(name_)
	_t.check(jumps.is_empty() and back.is_empty(), "whatever they do for a moment, no hand jumps, and it is back after (not %s, %s)" % [jumps, back])
	_t.check(inside.is_empty(), "nor does a hand go into the chest (%s)" % [inside])
	body.grip(1, 1.0)
	var with_bag: bool = body.gesture("beats") or body.gesture("offers")
	var nods: bool = body.gesture("nods")
	body.grip(1, 0.0)
	body.set_pose("aim_one")
	var armed: bool = body.gesture("nods")
	body.set_pose("hands_up")
	var caught: bool = body.gesture("offers")
	body.set_pose("sit")
	_t.check(not with_bag and nods and not armed and not caught and not body.gesture("offers"), "a hand with something in it, a gun drawn, hands up: then they do not do it, and still they nod")
	body.free()


class FakeWeather:
	var well := true

	func fair() -> bool:
		return well


class FakeWorld extends Node3D:
	var player := {"velocity": Vector3.ZERO}
	var weather := FakeWeather.new()
	var day_night := {"time_of_day": 12.0, "sun": null}


## Those who wait do something now and then, not all the time; all start at a shot, one after the other,
## and look where it came from; whoever is stared at looks back, and asks what it is about in the end.
func _attention() -> void:
	var place := FakeWorld.new()
	_t.add_child(place)
	var sun := DirectionalLight3D.new()
	place.add_child(sun)
	sun.rotation.x = -1.4  # (high: in nobody's eyes)
	place.day_night["sun"] = sun
	var camera := Camera3D.new()
	place.add_child(camera)
	camera.position = Vector3(0, 1.6, 0)
	var you := _made("green")
	you.position = Vector3(0, 0, 0.6)
	var about: Array[Node3D] = []
	for i in 6:
		var one := _made(["red", "blue", "white", "mustard", "navy", "teal_dark"][i])
		one.position = Vector3((i - 2.5) * 0.9, 0, -3.5)
		one.settle()
		one.waits = ["watch", "looks_left"]
		about.append(one)
	camera.look_at(Vector3(0, 6.0, -3.5))
	var attention := Attention.new()
	attention.setup(place)
	var acts := 0
	var most := 0
	var was := [false, false, false, false, false, false]
	var goes := func(seconds: float) -> void:
		for step in roundi(seconds / STEP):
			if step % 12 == 0:
				attention.look_round(about, you, camera, 0.2)
			for one in about:
				one.animate(0.0, STEP)
				if one.is_processing():
					one._process(STEP)
	for tenth in 900:
		goes.call(0.1)
		var at_it := 0
		for i in 6:
			var does: bool = about[i]._clip != null
			acts += 1 if does and not was[i] else 0
			at_it += 1 if does else 0
			was[i] = does
		most = maxi(most, at_it)
	_t.check(acts >= 18 and acts <= 70 and most <= 4, "whoever waits does something now and then: %d times in a minute and a half for six of them, %d at once at the most" % [acts, most])
	for one in about:
		one.waits = []
		one.next_act = INF
	goes.call(4.0)
	GameState.crime.emit("gunfire", Vector3(4, 0, 2), you)
	goes.call(0.2)
	var first := about.filter(func(one: Node3D) -> bool: return one._clip != null).size()
	goes.call(0.7)
	var all := about.filter(func(one: Node3D) -> bool: return one.starts_at == Vector3(4, 0, 2) and one._watched == you).size()
	_t.check(first < 6 and all == 6, "all of them start at a shot, though not at once, and look where it came from (%d in the first moment, %d in the end)" % [first, all])
	goes.call(6.0)
	for one in about:
		one._watched = null
	camera.look_at(about[2].position + Vector3.UP * 1.45)
	var back := false
	var asks := false
	for tenth in 65:
		goes.call(0.1)
		back = back or about[2]._watched == you
		asks = asks or (tenth > 30 and about[2]._clip == Motion.clip("asks"))
	_t.check(back and asks, "whoever you stare at looks back, and asks what it is about in the end")
	# Two who walk towards each other.
	var pair: Array[Node3D] = [about[0], about[1]]
	you.position = Vector3(0, 0, 40)
	var ways: Array[Node3D] = []
	for i in 2:
		var way := Node3D.new()
		_t.add_child(way)
		way.position = Vector3(0.05 * i, 0, 3.0 if i == 0 else -3.0)
		way.rotation.y = PI * i
		pair[i].reparent(way, false)
		pair[i].transform = Transform3D.IDENTITY.scaled(pair[i].scale)
		ways.append(way)
	var least := INF
	var skips := 0.0
	var last := [Vector3.INF, Vector3.INF]
	for step in 60 * 5:
		if step % 12 == 0:
			attention.look_round(pair, you, camera, 0.2)
		for i in 2:
			ways[i].position -= ways[i].basis.z * 1.3 * STEP
			pair[i].animate(1.3, STEP)
			if last[i] != Vector3.INF:
				skips = maxf(skips, pair[i].global_position.distance_to(last[i]))
			last[i] = pair[i].global_position
		least = minf(least, pair[0].global_position.distance_to(pair[1].global_position))
	_t.check(least > 0.5 and absf(pair[0].position.x) < 0.02 and skips < 0.03, "two who walk towards each other step aside, and are on their way again after (%.2f m between them)" % least)
	place.free()
	you.free()
	for one in about:
		one.free()
	for way in ways:
		way.free()


## Along the sole of a foot, from the heel over the ball to the tip of the toes, which is a
## little up, seen from the person: they face -Z.
func _along(body: Node3D, which: int) -> Array[Vector3]:
	var foot: Transform3D = body.foot(which)
	var out: Array[Vector3] = []
	for k in 13:
		out.append(foot * Vector3(0, -Body.ANKLE, lerpf(0.068, -0.14, k / 12.0)))
	for k in 3:
		out.append(foot * Vector3(0, -Body.ANKLE + 0.011 * (k + 1) / 3.0, -0.14 - 0.04 * (k + 1) / 3.0))
	return out


## The lowest point of it.
func _sole(body: Node3D, which: int) -> Vector3:
	var lowest := Vector3.INF
	for point in _along(body, which):
		if point.y < lowest.y:
			lowest = point
	return lowest


## How far a knee is bent (degrees).
func _knee(body: Node3D, which: int) -> float:
	var knee := _joint(body, Body.SHIN_L + which)
	return rad_to_deg((knee - _joint(body, Body.THIGH_L + which)).angle_to(_joint(body, Body.FOOT_L + which) - knee))


## Walks someone on for a few cycles: how far what is on the ground of a foot goes over it in
## a step (m), how far they step, for how many frames a foot is down, the lowest a foot goes,
## how often the heel is first to come down and the toes last to leave, how far the knee is
## bent on average that carries by itself (degrees), and how far the shoulders are turned
## from the hips at the most (degrees).
func _walked(speed: float, pose := "stand", manner := -1) -> Dictionary:
	var body := _made()
	if manner >= 0:
		body._manner = manner
	body.be_close(true)  # (as you see them)
	body.set_pose(pose)
	body.settle()
	for i in 90:
		body.animate(speed, STEP)
	var out := {"slip": 0.0, "step": 0.0, "down": 0, "low": 0.0, "both": 0, "came": 0, "heel": 0, "left": 0, "toe": 0, "knee": 0.0, "wrung": 0.0}
	var was := [[], []]
	var lows := [0.0, 0.0]
	var alone := 0
	for i in 240:
		body.animate(speed, STEP)
		var down := 0
		for which in 2:
			var now := _along(body, which)
			var low := _sole(body, which).y
			var before: Array = was[which]
			out["low"] = minf(out["low"], low)
			down += 1 if low < 0.006 * body._size else 0
			if not before.is_empty():
				var under: float = before.reduce(func(least: float, point: Vector3) -> float: return minf(least, point.y), INF)
				if under < 0.002 and low < 0.002:
					# (What was on the ground and is: the least any of it has gone.)
					var slid := INF
					for k in now.size():
						if before[k].y < under + 0.002 and now[k].y < low + 0.004:
							slid = minf(slid, absf(now[k].z - before[k].z - speed * STEP))
					out["slip"] += slid if slid < INF else 0.0
				if under >= 0.004 and low < 0.004:
					out["came"] += 1
					out["heel"] += 1 if now[0].y < now[12].y else 0
				if under < 0.004 and low >= 0.004:
					out["left"] += 1
					out["toe"] += 1 if before[0].y > before[12].y + 0.05 else 0
			was[which] = now
			lows[which] = low
		if down == 1:
			alone += 1
			out["knee"] += _knee(body, 0 if lows[0] < lows[1] else 1)
		out["down"] += 1 if down > 0 else 0
		out["both"] += 1 if down == 2 else 0
		out["step"] = maxf(out["step"], absf(body.foot(0).origin.z - body.foot(1).origin.z))
		var across: Vector3 = _joint(body, Body.THIGH_R) - _joint(body, Body.THIGH_L)
		var shoulders: Vector3 = _joint(body, Body.ARM_R) - _joint(body, Body.ARM_L)
		out["wrung"] = maxf(out["wrung"], absf(rad_to_deg(Vector2(across.x, across.z).angle_to(Vector2(shoulders.x, shoulders.z)))))
	out["slip"] /= maxi(1, out["came"])
	out["knee"] /= maxi(1, alone)
	body.free()
	return out


func _walks() -> void:
	var walk := _walked(1.4)
	var jog := _walked(2.8)
	var run := _walked(4.5)
	var sprint := _walked(8.0)
	_t.check(walk["slip"] < 0.04 and jog["slip"] < 0.06 and run["slip"] < 0.07 and sprint["slip"] < 0.09, "a foot on the ground stays where it is (it slides %.1f cm a step walking, %.1f jogging, %.1f running, %.1f flat out)" % [walk["slip"] * 100.0, jog["slip"] * 100.0, run["slip"] * 100.0, sprint["slip"] * 100.0])
	_t.check(walk["down"] == 240 and walk["both"] > 20 and run["down"] < 200 and run["both"] == 0, "walking there is always a foot down and at times both; running at times none (%d and %d frames of 240, %d with both)" % [walk["down"], run["down"], walk["both"]])
	_t.check(walk["step"] > 0.45 and run["step"] > walk["step"] and sprint["step"] > run["step"], "the faster the longer the step (%.2f, %.2f, %.2f m)" % [walk["step"], run["step"], sprint["step"]])
	_t.check(minf(walk["low"], minf(run["low"], sprint["low"])) > -0.012, "no foot goes into the ground (%.3f m)" % minf(walk["low"], minf(run["low"], sprint["low"])))
	_t.check(walk["knee"] < 17.0 and jog["knee"] > 25.0, "walking, the leg that carries is all but straight, and gives when they jog (the knee bent %.0f and %.0f degrees on average)" % [walk["knee"], jog["knee"]])
	_t.check(walk["came"] > 5 and walk["heel"] == walk["came"] and walk["toe"] == walk["left"], "the heel comes down first and the toes leave last (%d of %d, %d of %d)" % [walk["heel"], walk["came"], walk["toe"], walk["left"]])
	_t.check(walk["wrung"] > 8.0 and walk["wrung"] < 25.0, "the shoulders turn against the hips (%.0f degrees at the most)" % walk["wrung"])
	var stiff: Array[String] = []
	for manner in Motion.MANNERS.size():
		var one := _walked(1.3, "stand", manner)
		if one["low"] < -0.015 or one["slip"] > 0.06 or one["heel"] < one["came"] or one["knee"] > (26.0 if manner == Motion.OLD else 18.0):
			stiff.append("%d: %.3f m, %.3f m, %d of %d, %.0f degrees" % [manner, one["low"], one["slip"], one["heel"], one["came"], one["knee"]])
	_t.check(stiff.is_empty(), "and so it is however somebody walks (not %s)" % [stiff])


## Twenty people who set off together are not in step, nor do they walk alike.
func _crowd() -> void:
	var manners := {}
	var ahead := 0
	var spread := {}
	var people := 0
	for shirt in ["red", "blue", "white", "mustard", "navy"]:
		for skin in ["skin_light", "skin_tan", "skin_medium", "skin_dark"]:
			var one := _made(shirt, "denim", skin)
			for i in 100:
				one.animate(1.2, STEP)
			manners[one._manner] = int(manners.get(one._manner, 0)) + 1
			ahead += 1 if _joint(one, Body.FOOT_L).z < _joint(one, Body.FOOT_R).z else 0
			spread[floori(one._phase * 8.0)] = int(spread.get(floori(one._phase * 8.0), 0)) + 1
			people += 1
			one.free()
	_t.check(manners.size() >= 4 and manners.values().max() <= people / 2 and spread.size() >= 5 and ahead > 3 and ahead < people - 3,
			"%d people who set off together walk in %d ways, and not in step (%d with the left foot ahead, spread over %d eighths of a stride)" % [people, manners.size(), ahead, spread.size()])


## Whoever looks another way from one moment to the next comes round to it on their feet.
func _comes_round() -> void:
	var whose := Node3D.new()
	_t.add_child(whose)
	var body: Node3D = Humanoid.new()
	body.configure("red", "denim", "skin", false)
	body.set("comes_round", true)
	whose.add_child(body)
	for i in 30:
		body.animate(0.0, STEP)
	whose.rotation.y = PI * 0.5
	var at: Array[float] = []
	var up := 0.0
	for i in 60:
		body.animate(0.0, STEP)
		at.append(rad_to_deg(whose.rotation.y + body.rotation.y))
		for which in 2:
			up = maxf(up, _sole(body, which).y)
	_t.check(at[0] < 12.0 and at[8] < 70.0 and at[45] > 89.0 and up > 0.008,
			"somebody who looks round does not do it in one picture: %.0f degrees in the first, %.0f after an eighth of a second, %.0f in the end, with a foot %.1f cm up on the way" % [at[0], at[8], at[45], up * 100.0])
	whose.rotation.y = 0.0
	body.set_pose("aim_one")
	body.animate(0.0, STEP)
	_t.check(absf(body.rotation.y) < 0.01, "whoever aims looks there at once")
	whose.free()


## Where the palm of a hand is, seen from the person.
func _palm(body: Node3D, which: int) -> Vector3:
	return body._pelvis.transform * body._pelvis.get_bone_global_pose(Body.FORE_L + which) * Vector3(0, -0.34, 0)


func _arms() -> void:
	var body := _made()
	for i in 90:
		body.animate(6.0, STEP)
	var nearest := 1.0
	var low := 9.0
	var high := 0.0
	for i in 60:
		body.animate(6.0, STEP)
		for which in 2:
			var palm: Vector3 = _palm(body, which) / body._size
			nearest = minf(nearest, palm.x * (-1.0 if which == 0 else 1.0))
			low = minf(low, palm.y)
			high = maxf(high, palm.y)
	_t.check(nearest > 0.08 and low > 0.80 and low < 1.02 and high > 1.12 and high < 1.40, "running, the hands swing from the hip to the chest, each on its own side (%.2f to %.2f m up, %.2f m from the middle at the least)" % [low, high, nearest])
	body.free()
	var ways := {}
	for shirt in ["red", "blue", "white", "mustard", "navy", "teal_dark", "green", "yellow"]:
		var someone := _made(shirt, "denim", "skin_tan")
		ways[someone._stand] = true
		someone.free()
	_t.check(ways.size() >= 3, "eight people standing hold their hands in %d ways" % ways.size())


func _poses() -> void:
	var body := _made("red", "dark", "skin_tan")
	body._way = Motion.LOOSE
	body._choose_stand()
	body.set_pose("stand")
	body.settle()
	body._way = Motion.EASY_LEFT
	body._choose_stand()
	body.settle()
	var apart: float = absf(_palm(body, 0).z - _palm(body, 1).z)
	_t.check(apart > 0.06, "whoever stands on one leg has one hand ahead of the other (%.0f cm)" % (apart * 100.0))
	body._way = Motion.LOOSE
	body._choose_stand()
	body.settle()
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
	var skirts := 0
	var flat := true
	for shirt in ["red", "blue", "white", "mustard", "navy", "teal_dark", "green", "yellow"]:
		var someone := _made(shirt, "denim", "skin_tan", true)
		if someone._skirt:
			skirts += 1
			someone.set_pose("sit")
			someone.settle()
			flat = flat and someone._pelvis.get_bone_pose_scale(Body.LAP_L).z < 0.8
			someone.set_pose("stand")
			someone.settle()
			flat = flat and is_equal_approx(someone._pelvis.get_bone_pose_scale(Body.LAP_L).z, 1.0)
		someone.free()
	_t.check(skirts > 0 and flat, "a skirt lies over the lap of whoever sits, and hangs again when they stand (%d in a skirt)" % skirts)
	# On the phone: at the right ear, standing and walking, the left arm as it was.
	var ear := Vector3(0.09, 1.63, 0.0)
	var off := 0.0
	body.phoning = true
	body.settle()
	for i in 90:
		body.animate(1.4 if i > 30 else 0.0, STEP)
		var phone: Vector3 = _palm(body, 1) / body._size
		off = maxf(off, (body._pelvis.transform * body._pelvis.get_bone_global_pose(Body.HEAD) * (ear - Vector3(0, 1.5, 0.012)) / body._size).distance_to(phone))
	_t.check(off < 0.15 and body._phone.visible and _palm(body, 0).y / body._size < 1.1, "on the phone, the right hand is at the ear, walking too (%.2f m off at the most), and the left hangs" % off)
	body.phoning = false
	body.settle()
	_t.check(not body._phone.visible and _palm(body, 1).y / body._size < 1.1, "the call over, the phone is gone and the hand is down")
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


## Where a joint is, seen from the person, on a body 1.76 m tall.
func _joint(body: Node3D, bone: int) -> Vector3:
	return (body._pelvis.transform * body._pelvis.get_bone_global_pose(bone)).origin / body._size


## The poses in which the arms do something while the legs go on.
func _busy() -> void:
	var body := _made("red", "dark", "skin_tan")
	var known := ["aim_one", "aim_two", "crouch", "sit", "lean", "phone", "film", "hands_up", "talk", "sweep", "point", "kneel", "dance", "cheer"]
	_t.check(known.all(func(pose: String) -> bool: return body.has_pose(pose)) and not body.has_pose("juggle"), "a body knows every pose it is asked for, and says so of one it does not")
	var palms := {}
	var stopped: Array[String] = []
	for pose: String in Motion.UPPER:
		body.set_pose(pose)
		body.settle()
		for i in 40:
			body.animate(0.0, STEP)
		palms[pose] = [_palm(body, 0) / body._size, _palm(body, 1) / body._size]
		var step := 0.0
		for i in 80:
			body.animate(1.6, STEP)
			step = maxf(step, absf(body.foot(0).origin.z - body.foot(1).origin.z))
		if step < 0.45:
			stopped.append(pose)
	_t.check(stopped.is_empty(), "whatever the arms do, the legs walk (not in %s)" % [stopped])
	var one: Array = palms["aim_one"]
	var two: Array = palms["aim_two"]
	_t.check(one[1].z < -0.48 and absf(one[1].x) < 0.07 and absf(one[1].y - 1.465) < 0.06 and one[0].distance_to(one[1]) < 0.09, "a gun for one hand is held out before the eyes, the other hand at it (%s, %s)" % one)
	_t.check(two[0].z < two[1].z - 0.2 and absf(two[0].x - two[1].x) < 0.05 and two[1].x > 0.05 and two[1].z > -0.35, "a long one at the right shoulder, the left hand ahead along it (%s, %s)" % two)
	_t.check(minf(palms["hands_up"][0].y, palms["hands_up"][1].y) > 1.6 and minf(palms["cheer"][0].y, palms["cheer"][1].y) > 1.7, "hands up are up, and higher for a cheer")
	_t.check(palms["film"][0].y > 1.5 and palms["film"][0].distance_to(palms["film"][1]) < 0.2, "a phone is held up in both hands to film")
	_t.check(palms["point"][1].z < -0.5 and palms["point"][0].y < 1.1, "one arm points, the other hangs")
	body.set_pose("aim_one")
	body.settle()
	var level := _palm(body, 1).y
	body.aim_pitch = 0.6
	body.animate(0.0, STEP)
	var up := _palm(body, 1).y
	body.aim_pitch = -0.6
	body.animate(0.0, STEP)
	var down := _palm(body, 1).y
	_t.check(up > level + 0.2 and down < level - 0.2, "the arms go up and down with the aim (%.2f, %.2f, %.2f m)" % [down, level, up])
	body.set_pose("sweep")
	body.settle()
	var least := 9.0
	var most := -9.0
	for i in 120:
		body.animate(0.0, STEP)
		var brush: Vector3 = (body._pelvis.transform * body._broom.transform) * Vector3(0, 0, -1.39) / body._size
		least = minf(least, brush.y)
		most = maxf(most, absf(brush.y))
	_t.check(body._broom.visible and least > -0.1 and most < 0.18, "the broom is on the ground as they sweep (%.2f to %.2f m)" % [least, most])
	body.set_pose("stand")
	_t.check(not body._broom.visible, "and put away after")
	body.free()


func _low() -> void:
	var body := _made("red", "dark", "skin_tan")
	body.set_pose("crouch")
	body.settle()
	var head := _joint(body, Body.HEAD).y
	_t.check(head > 0.8 and head < 1.2, "crouched, the head is as high as a table's (%.2f m)" % head)
	body.set_pose("kneel")
	body.settle()
	_t.check(_joint(body, Body.SHIN_R).y < 0.12 and _joint(body, Body.SHIN_L).y > 0.35, "kneeling, one knee is on the ground (%.2f and %.2f m)" % [_joint(body, Body.SHIN_R).y, _joint(body, Body.SHIN_L).y])
	body.set_pose("aim_one")
	body.low = true
	body.settle()
	_t.check(_joint(body, Body.HEAD).y < 1.25 and _palm(body, 1).z < -0.45 and absf(_palm(body, 1).y - _joint(body, Body.HEAD).y) < 0.2, "they aim crouched too (%.2f m up)" % _palm(body, 1).y)
	body.free()
	var creep := _walked(1.4, "crouch")
	_t.check(creep["slip"] < 0.06 and creep["down"] == 240 and creep["low"] > -0.04 and creep["step"] > 0.35, "creeping, a planted foot stays where it is (slips %.3f m, steps of %.2f m)" % [creep["slip"], creep["step"]])


## Aiming one way and walking another: the legs go where the body goes.
func _sideways() -> void:
	var body := _made()
	body.set_pose("aim_two")
	body.settle()
	var reach := {}
	for way: float in [0.0, PI * 0.5, PI]:
		body.heading = way
		var most := Vector2.ZERO
		var back := 0
		var last := 0.0
		for i in 150:
			body.animate(1.6, STEP)
			var apart: Vector3 = body.foot(0).origin - body.foot(1).origin
			if i > 60:
				most = Vector2(maxf(most.x, absf(apart.x)), maxf(most.y, absf(apart.z)))
				# A foot on the ground goes the way the ground does.
				if _sole(body, 0).y < 0.01:
					back += 1 if body.foot(0).origin.z > last else -1
			last = body.foot(0).origin.z
		reach[way] = [most, back, _palm(body, 1)]
	_t.check(reach[PI * 0.5][0].x > reach[0.0][0].x + 0.1, "walking to the side, the feet go to the side (%.2f m apart across, %.2f ahead)" % [reach[PI * 0.5][0].x, reach[0.0][0].x])
	_t.check(reach[0.0][1] > 10 and reach[PI][1] < -10, "and backwards they go back (%d, %d)" % [reach[0.0][1], reach[PI][1]])
	_t.check(reach[0.0][2].distance_to(reach[PI * 0.5][2]) < 0.12, "while the aim holds still (%.2f m)" % reach[0.0][2].distance_to(reach[PI * 0.5][2]))
	body.free()


## How far the ends of the fingers are from the heel of the hand, seen from the person (m).
func _reach(body: Node3D, which: int) -> float:
	var skeleton: Skeleton3D = body._pelvis
	var tips := skeleton.get_bone_global_pose(Body.TIPS_L + which) * Vector3(0, -0.05, 0)
	return tips.distance_to(skeleton.get_bone_global_pose(Body.FORE_L + which) * Vector3(0, -0.27, 0))


func _hands() -> void:
	var body := _made()
	body._way = Motion.LOOSE
	body._choose_stand()
	body.set_pose("stand")
	body.settle()
	var open := _reach(body, 1)
	Props.give(body, "bag")
	var round_it := _reach(body, 1)
	var other := _reach(body, 0)
	Props.give(body, "")
	_t.check(round_it < open - 0.04 and absf(other - open) < 0.01 and absf(_reach(body, 1) - open) < 0.01, "a hand closes round a bag, and only that one, and opens again after (%.0f, %.0f, %.0f mm)" % [open * 1000.0, round_it * 1000.0, other * 1000.0])
	body.set_pose("drive")
	body.settle()
	_t.check(maxf(_reach(body, 0), _reach(body, 1)) < open - 0.04, "both are closed round a steering wheel")
	body.set_pose("stand")
	body.settle()
	for i in 60:
		body.animate(6.0, STEP)
	var runs := _reach(body, 0)
	for i in 90:
		body.animate(0.0, STEP)
	_t.check(runs < open - 0.02 and absf(_reach(body, 0) - open) < 0.01, "and half closed at a run, but not standing still")
	body.free()
	for who: String in ["red", "blue", "white", "mustard"]:
		var rider := _made(who)
		var off := {}
		for id: String in ["base.scooter", "base.motorbike", "base.bicycle", "base.jet_ski"]:
			var def: Dictionary = Content.vehicles[id]
			rider.ride(def)
			rider.settle()
			var seat := Content.vec3(def["seat"])
			var grip := Content.vec3(def["grips"])
			for i in 2:
				var held: Vector3 = rider._pelvis.transform * rider._pelvis.get_bone_global_pose(Body.FORE_L + i) * Motion.grasp(i) + seat
				off[id] = maxf(off.get(id, 0.0), held.distance_to(grip * Vector3(-1.0 if i == 0 else 1.0, 1, 1)))
		_t.check(off.values().max() < 0.03, "a rider has both hands on the grips, whatever they ride (%s: %s mm off)" % [who, off.values().map(func(m: float) -> int: return roundi(m * 1000.0))])
		rider.free()


## What a face shows: the corners of the mouth, the brows, the lids, the mouth open.
func _shows(body: Node3D) -> Vector4:
	return body._paint.get_shader_parameter(&"mood")


## Which way the head is turned, seen from the person: to their left, up (radians).
func _faced(body: Node3D) -> Vector2:
	var ahead: Vector3 = body._pelvis.get_bone_global_pose(Body.HEAD).basis * Vector3.FORWARD
	return Vector2(atan2(-ahead.x, -ahead.z), asin(ahead.normalized().y))


func _faces() -> void:
	var different := {}
	var people: Array[Node3D] = []
	for shirt in ["red", "blue", "white", "mustard", "navy", "teal_dark", "green", "yellow"]:
		var one := _made(shirt, "denim", "skin_tan")
		people.append(one)
		different[one._paint.get_shader_parameter(&"features")] = true
	_t.check(different.size() >= 7, "eight people have %d faces" % different.size())
	for one in people:
		one.free()
	var body := _made()
	body.set_pose("stand")
	body.settle()
	var calm := _shows(body)
	body.set_pose("hands_up")
	var afraid := _shows(body)
	body.set_pose("stand")
	body.show_mood("angry")
	var angry := _shows(body)
	body.show_mood("pleased")
	var pleased := _shows(body)
	body.show_mood("")
	_t.check(afraid.y > 0.5 and afraid.w > 0.2 and angry.y < -0.5 and angry.x < 0.0 and pleased.x > calm.x + 0.4 and _shows(body) == calm, "whoever has their hands up looks afraid; someone angry frowns, someone pleased smiles, and it passes")
	# Somebody to the left who is spoken to.
	var other := _made("white")
	other.global_position = body.global_position + Vector3(-1.0, 0, -1.2)
	body.settle()
	var ahead := _faced(body).x
	body.speak(0.6, other)
	var spoke: bool = body._paint.get_shader_parameter(&"eyes").z > 0.9
	for i in 30:
		body._process(STEP)
	var turned := _faced(body).x - ahead
	_t.check(spoke and turned > 0.4, "whoever speaks moves their mouth and looks at whom they speak to (%.2f radians round)" % turned)
	for i in 180:
		body._process(STEP)
	_t.check(body._paint.get_shader_parameter(&"eyes").z == 0.0 and absf(_faced(body).x - ahead) < 0.03 and not body.is_processing(), "then the mouth is still, the head comes back, and the body costs nothing again")
	other.global_position = body.global_position + Vector3(0.2, 0, 1.5)
	body.watch(other, 1.0)
	for i in 30:
		body._process(STEP)
	_t.check(absf(_faced(body).x - ahead) < 0.03, "nobody turns their head right round (%.3f)" % (_faced(body).x - ahead))
	body.free()
	other.free()
