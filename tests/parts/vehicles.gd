extends RefCounted
## What a vehicle looks like and what it takes to draw: the shapes of core/model_faces.gd,
## the model Content.build_model() makes of them, and what reads its lamps, wheels and
## windows.

const ModelFaces := preload("res://core/model_faces.gd")
const Body := preload("res://core/body_mesh.gd")
const Shapes := preload("res://core/shapes.gd")
const Plates := preload("res://core/plates.gd")
const VehicleScript := preload("res://core/vehicle.gd")
const CarShade := preload("res://core/car_shade.gd")

## Some of those that stand at the kerb.
const PARKS := ["base.hatchback", "base.sedan", "base.suv", "base.pickup", "base.van", "bayport.taxi", "jakarta.angkot"]

## The sizes the handling, the doors and every other check stand on: [the box's lowest and
## highest corner, the first wheel, the last].
const SIZES := {
	"base.hatchback": [Vector3(-0.9, 0.0078, -2.04), Vector3(0.9, 1.45, 2.04), Vector3(-0.78, 0.31, -1.25), Vector3(0.78, 0.31, 1.25)],
	"base.police_car": [Vector3(-0.92, 0.008, -2.235), Vector3(0.92, 1.67, 2.235), Vector3(-0.8, 0.32, -1.4), Vector3(0.8, 0.32, 1.4)],
	"base.scooter": [Vector3(-0.35, 0.0058, -0.85), Vector3(0.35, 1.38, 0.85), Vector3(0, 0.23, -0.62), Vector3(0, 0.23, 0.62)],
	"base.boat": [Vector3(-1.12, -0.3, -3.6), Vector3(1.12, 1.6666, 3.0)],
	"bayport.taxi": [Vector3(-0.925, 0.008, -2.28), Vector3(0.925, 1.67, 2.28), Vector3(-0.8, 0.32, -1.4), Vector3(0.8, 0.32, 1.4)],
	"jakarta.angkot": [Vector3(-0.91, 0.0078, -2.32), Vector3(0.91, 1.94, 2.0), Vector3(-0.8, 0.31, -1.5), Vector3(0.8, 0.31, 1.4)],
}


func run(t: Node) -> void:
	_shapes(t)
	_models(t)
	_seats(t)
	await _on_the_road(t)


func _shapes(t: Node) -> void:
	var tube := {"type": "loft", "color": "red", "material": "carpaint", "corner": 0.4,
			"sections": [[-2, 0.8, 0.7, 0.2, 1.0], [0, 0.9, 0.8, 0.2, 1.0], [2, 0.8, 0.7, 0.2, 1.0]]}
	var whole := _area(ModelFaces.of_part(tube))
	# A mark is cut out of the skin: nothing on top of it, nothing missing.
	var marked := tube.duplicate(true)
	marked["marks"] = [{"from": "side", "shape": [[-0.5, 0.45], [0.4, 0.45], [0.3, 0.75]], "color": "glass"},
			{"from": "front", "shape": [[-0.3, 0.4], [0.3, 0.6]], "color": "dark"}]
	var faces := ModelFaces.of_part(marked)
	var glass := faces.filter(func(face: Array) -> bool: return face[2][0] == "glass")
	var both_sides := [false, false]
	for face in glass:
		both_sides[0 if face[0][0].x < 0.0 else 1] = true
		for p: Vector3 in face[0]:
			if p.z < -0.501 or p.z > 0.401 or p.y < 0.449 or p.y > 0.751:
				both_sides = [false, false]
	t.check(absf(_area(faces) - whole) < whole * 0.01 and both_sides == [true, true] and absf(_area(glass) - 0.27) < 0.02,
			"a window painted on a skin is cut into it, on both sides (%.3f m² of glass; %.2f m² of skin, %.2f before)" % [_area(glass), _area(faces), whole])
	# A wheel arch is an opening: at the wheel nothing of the skin hangs below the arch.
	var arched := tube.duplicate(true)
	arched["arches"] = [[-1.0, 0.3, 0.4]]
	arched["open"] = true
	var under := 0
	for face in ModelFaces.of_part(arched):
		if face[2][0] == "dark":
			continue  # (the inside of it, further in)
		var middle := Vector3.ZERO
		for p: Vector3 in face[0]:
			middle += p / face[0].size()
		if Vector2(middle.z + 1.0, middle.y - 0.3).length() < 0.33 and middle.y > 0.3:
			under += 1
	t.check(under == 0, "a wheel arch is open (%d faces in it)" % under)
	# A grille lies in the skin, with sides round it; a handle stands out of it.
	var deep := tube.duplicate(true)
	deep["marks"] = [{"from": "front", "shape": [[-0.3, 0.4], [0.3, 0.6]], "color": "dark", "material": "net", "sunk": 0.04},
			{"from": "right", "shape": [[-0.5, 0.6], [-0.3, 0.65]], "color": "chrome", "material": "metal", "sunk": -0.03}]
	var front := INF
	var out_by := 0.0
	for face in ModelFaces.of_part(deep):
		for p: Vector3 in face[0]:
			if face[2][1] == "net":
				front = minf(front, p.z)
			elif face[2][1] == "metal":
				out_by = maxf(out_by, p.x)
	t.check(absf(front + 1.96) < 0.001 and out_by > 0.85 and absf(_area(ModelFaces.of_part(deep)) - whole - 1.6 * 0.04 - 0.5 * 0.03) < 0.01, "a grille is sunk into the skin and a handle stands out of it, with sides to them (%.3f, %.3f)" % [front, out_by])
	# A body with a shoulder is as wide and as high as its sections say.
	var shaped := tube.duplicate(true)
	shaped["profile"] = "crisp"
	var box: AABB = ModelFaces.box_round(ModelFaces.of_part(shaped))
	t.check(box.size.x > 1.6 and box.size.x <= 1.8 and absf(box.size.y - 0.8) < 0.001 and absf(box.size.z - 4.0) < 0.001, "a skin with a shape of its own keeps to its sections (%s)" % box)
	var inside_out := 0
	for part in [marked, arched, deep, shaped, {"type": "rounded", "size": [1, 1, 1], "radius": 0.2, "mirror": true, "offset": [1, 0, 0]}]:
		inside_out += _inside_out(ModelFaces.of_part(part))
	for style: String in ModelFaces.STYLES:
		inside_out += _inside_out(ModelFaces.wheel({"size": [0.2, 0.6, 0.6], "spokes": 5, "style": style}, true))
	inside_out += _inside_out(ModelFaces.wheel({"size": [0.2, 0.6, 0.6], "spokes": 0}, false))
	inside_out += _inside_out(ModelFaces.wheel({"size": [0.05, 0.6, 0.6], "spokes": 10, "open": true, "disc": 0.4}, true))
	t.check(inside_out == 0, "every face looks the way its normals say (%d do not)" % inside_out)


func _models(t: Node) -> void:
	for id: String in Content.vehicles:
		var def: Dictionary = Content.vehicles[id]
		var clock := Time.get_ticks_usec()
		var model := Content.build_model(def["model"])
		var first := (Time.get_ticks_usec() - clock) / 1000.0
		clock = Time.get_ticks_usec()
		Content.build_model(def["model"]).free()
		var again := (Time.get_ticks_usec() - clock) / 1000.0
		clock = Time.get_ticks_usec()
		var painted := Content.build_model(def["model"], "yellow")
		var other := (Time.get_ticks_usec() - clock) / 1000.0
		painted.free()
		var middles := model.get_children().filter(func(n: Node) -> bool: return n is GeometryInstance3D).map(func(n: GeometryInstance3D) -> Vector3: return n.custom_aabb.get_center())
		t.check(not model.has_method("sit") or middles.all(func(at: Vector3) -> bool: return at == middles[0]), "%s changes for its simpler self all at once, not wheels first" % id)
		var close := _drawn(model, 5.0)
		var further := _drawn(model, 20.0, true)
		var afar := _drawn(model, 100.0)
		# (One more go for a second kind of wheel: a wider one behind, a bus's in pairs. And a bus
		# is ridden in: it has ten seats for two.)
		var most := 6800 if id == "base.bus" else 4000
		t.check(close.x <= 3 + model._turning.size() and close.x <= 5 and close.y <= most * 2.5 and further.y <= most and afar.x <= 2 and afar.y <= 1000,
				"%s is drawn in %d goes, %d triangles close by, %d a little further off; from 100 m in %d, %d triangles (%.0f ms to make the first, %.1f one more, %.1f in another color)" % [id, close.x, close.y, further.y, afar.x, afar.y, first, again, other])
		if Materials.high_quality:
			var thrown := _drawn(model, 5.0, false, true)
			var there := _drawn(model, 100.0, false, true)
			t.check(thrown.x == 1 and thrown.y <= 1000 and there.x >= 1, "%s throws a shadow from near and from far, and never one of all its triangles (%s near by, %s at 100 m)" % [id, thrown, there])
		for drawn: Dictionary in Content.recipe(def["model"], "")["drawn"]:
			if id in PARKS and drawn["what"] == "" and drawn["from"] > 0.0:
				var whole: AABB = drawn["mesh"].get_aabb()
				var hull := CarShade.of(drawn["mesh"])
				var its := hull.get_aabb()
				t.check(hull.get_faces().size() / 3 <= 160 and whole.grow(0.01).encloses(its) and its.size.y > whole.size.y * 0.75 and its.size.x > whole.size.x * 0.7 and its.size.z > whole.size.z * 0.9,
						"%s parked further off throws the shadow of its own hull, of %d triangles (%s of %s)" % [id, hull.get_faces().size() / 3, its.size, whole.size])
		for part: Dictionary in def["model"]["parts"]:
			var own := _in_front(part, false)
			if own.any(_is_lamp):
				var left := _in_front(part, true)
				t.check(left.any(_is_lamp) and (left.any(_is_grille) or not own.any(_is_grille)), "%s has a face from afar as well, its lamps and what is between them" % id)
		if SIZES.has(id):
			var box: AABB = model.get_meta("aabb")
			var size: Array = SIZES[id]
			var wheels: Array = [model.wheels[0]["center"], model.wheels[-1]["center"]] if not model.wheels.is_empty() else []
			t.check(box.position.is_equal_approx(size[0]) and box.end.is_equal_approx(size[1]) and wheels == size.slice(2), "%s is as big as it was and stands on the same wheels (%s, %s)" % [id, box, wheels])
		model.free()
	# Its shape is its own: a second one shares the first one's meshes.
	var one := Content.build_model(Content.vehicles["base.hatchback"]["model"])
	var two := Content.build_model(Content.vehicles["base.hatchback"]["model"])
	t.check(one._skin.multimesh.mesh == two._skin.multimesh.mesh, "two cars of a kind share their meshes")
	# Items made of plain parts are drawn as before, one mesh to a material.
	var bench := Content.build_model(Content.items["base.bench"]["model"])
	var bottle := Content.build_model(Content.items["base.water_bottle"]["model"])
	t.check(_drawn(bottle, 30.0).x > 0 and _drawn(bottle, 60.0).x == 0 and _drawn(bench, 60.0).x > 0, "a bottle is not drawn from 60 m, a bench is")
	bottle.free()
	t.check(bench.get_child_count() > 0 and bench.get_child_count() <= Content.items["base.bench"]["model"]["parts"].size() and bench.get_meta("aabb").size.y > 0.3, "a bench is drawn in %d goes" % bench.get_child_count())
	for model in [one, two, bench]:
		model.free()


## Nobody's shoes hang out under the car they sit in.
func _seats(t: Node) -> void:
	for id: String in Content.vehicles:
		var model := Content.build_model(Content.vehicles[id]["model"])
		if model.has_method("sit") and not model.seats.is_empty():
			t.add_child(model)
			var under := INF
			for part: Dictionary in Content.vehicles[id]["model"]["parts"]:
				if part.has("offset"):
					continue  # (a mirror; the body is where it is)
				for section: Array in part.get("sections", []):
					under = minf(under, float(section[3]))
			var sole := INF
			for seat in model.seats.size():
				model.sit(seat, {}, 1.0)
				var person: Node3D = model._people[seat]
				person.settle()
				for i in 2:
					sole = minf(sole, (model.global_transform.affine_inverse() * person.global_transform * person.foot(i) * Vector3(0, -Body.ANKLE, 0.06)).y)
			t.check(sole > under, "%s: whoever sits in it has their feet in it (%.2f m up, its floor at %.2f)" % [id, sole, under])
		model.free()


func _on_the_road(t: Node) -> void:
	var main: Node = await t.world()
	var side: int = int(main._driving_side())
	var high := Vector3(26, 300, 26)
	var car: Node3D = main.spawn_vehicle("base.hatchback", high, 0.0, "test:look", "navy")
	car.set_physics_process(false)
	await t.frames(2)
	# Lamps: the brakes brighten the tail lamps, a signal lights its own side front and rear.
	var lights: Node3D = car.lights
	lights.braking = true
	await _drawn_frame(t)
	t.check(lights.brake_glow() >= lights.BRAKE_GLOW and car._model.brake_lamps.material_override.emission_energy_multiplier >= lights.BRAKE_GLOW, "braking lights up the tail lamps in the body")
	lights.signal_dir = -1
	var seen := AABB()
	for i in 120:
		await _drawn_frame(t)
		if lights.signal_lit() == -1:
			break
	for lamp in lights._left:
		seen = lamp.mesh.get_aabb() if not seen.has_volume() else seen.merge(lamp.mesh.get_aabb())
	t.check(lights.signal_lit() == -1 and seen.end.x < 0.0 and seen.position.z < -1.7 and seen.end.z > 1.7, "the left signal is lamps on the left, front and rear (%s)" % seen)
	var tail: AABB = car._model.cover("tail_lamp", 1).get_aabb()
	var reverse: AABB = car._model.cover("reverse_lamp", 1).get_aabb()
	t.check(absf(reverse.size.x - tail.size.x * 0.5) < 0.01 and absf(reverse.position.x - tail.position.x) < 0.01, "the reverse light is the inner half of the tail lamp (%s of %s)" % [reverse, tail])
	# Wheels: up into the body with the springs, turning as the car rolls, the front ones into a bend.
	var before: Transform3D = car._model.wheel_transform(0)
	car._model.lift_wheel(0, 0.08)
	t.check(absf(car._model.wheel_transform(0).origin.y - before.origin.y - 0.08) < 0.001, "a wheel pushed up by the road is drawn higher")
	var camera := Camera3D.new()
	main.add_child(camera)
	camera.global_position = high + Vector3(0, 3, 8)
	camera.make_current()
	await _drawn_frame(t)
	var spoke: Vector3 = car._model.wheel_transform(3).basis.y
	for i in 10:
		car.rotation.y += 0.02
		car.global_position -= car.global_transform.basis.z * 0.15
		await _drawn_frame(t)
	var turned: float = spoke.angle_to(car._model.wheel_transform(3).basis.y)
	var nose: Vector3 = car._model.wheel_transform(1).basis.x
	t.check(absf(turned - absf(wrapf(1.5 / 0.31, -PI, PI))) < 0.1, "1.5 m on, a wheel has turned by as much (%.2f rad)" % turned)
	t.check(nose.z < -0.1 and absf(car._model.wheel_transform(3).basis.x.z) < 0.001, "in a left-hand bend the front wheels point left, the rear ones straight on (%.2f)" % nose.z)
	# The driver's window, broken: the hole is that window, on the side away from the kerb.
	car.security.smash()
	var hole: AABB = car.security._window.mesh.get_aabb()
	t.check(car.security._window.visible and hole.get_center().x * side < -0.5 and hole.size.y > 0.25 and hole.position.y > 0.9 and hole.position.z > -1.0, "the broken window is the driver's (%s)" % hole)
	# Burnt out, all of it is charred, its wheels too; repaired, it has its own colors back.
	var was: Material = car._model.get_child(0).material_override
	car.wrecked = true
	car.damage._update_wear(0.0)
	var drawn: Array = car._model.get_children().filter(func(n: Node) -> bool: return n is GeometryInstance3D)
	var charred := drawn.filter(func(n: GeometryInstance3D) -> bool: return n.material_override == car.damage._charred()).size()
	car.wrecked = false
	car.damage.reset()
	t.check(charred == drawn.size() and car._model.get_child(0).material_override == was, "a wreck is charred all over, and a repair undoes it (%d of %d)" % [charred, drawn.size()])
	# Colors: by the key, always the same; and a car taken from traffic stays the color it was.
	var def: Dictionary = Content.vehicles["base.hatchback"]
	var colors := {}
	for i in 40:
		colors[Content.paint_for(def, "vehicle:%d" % i)] = true
	t.check(colors.size() >= 5 and Content.paint_for(def, "vehicle:3") == Content.paint_for(def, "vehicle:3"), "parked cars come in %d colors, each always in its own" % colors.size())
	var taken: Node3D = main.spawn_taken_vehicle("base.hatchback", high + Vector3(20, 0, 0), 0.0, "red")
	var saved: Dictionary = main.build_save_data()["world"]["vehicles"][taken.key]
	t.check(taken.paint == "red" and saved["paint"] == "red" and car.paint == "navy", "a car you took is saved in its color")
	# Number plates: each car has its own, the same one always, and keeps it when it is saved.
	var plates := {}
	for i in 60:
		plates[Plates.of("bay:%d,40" % i)] = true
	t.check(plates.size() == 60 and Plates.of("bay:7,40") == Plates.of("bay:7,40"), "sixty parked cars have sixty number plates, each always its own (%s)" % [plates.keys().slice(0, 3)])
	t.check(car.plate != taken.plate and car.plate == Plates.of(car.key) and saved["plate"] == taken.plate, "two cars have not the same number, and a car you took is saved with its own (%s, %s)" % [car.plate, taken.plate])
	t.check(_on_its_plates(car) == car.plate and _on_its_plates(taken) == taken.plate, "which is what is drawn on them (%s, %s)" % [_on_its_plates(car), _on_its_plates(taken)])
	var same: Node3D = main.spawn_taken_vehicle("base.hatchback", high + Vector3(26, 0, 0), 0.0, "red", String(saved["plate"]))
	t.check(same.plate == taken.plate and _on_its_plates(same) == taken.plate, "loaded again it has the number it had")
	same.free()
	var here := GameState.region_id
	var forms := []
	for region_id: String in ["bayport", "jakarta"]:
		GameState.region_id = region_id
		forms.append(Plates.of("bay:7,40"))
	GameState.region_id = here
	t.check(forms[0].length() == 7 and forms[1].length() == 7 and forms[0][0] > "9" and forms[1][0] <= "9", "in the other city numbers have another form (%s)" % [forms])
	# On a phone only the nearest car in the picture is drawn with all there is to it.
	taken.set_physics_process(false)
	var with_all: Array = []
	for beside: Node3D in [car, taken, car]:
		camera.global_position = beside.global_position + Vector3(0, 2, 7)
		main.systems["up_close"].pick_vehicle()
		with_all.append([car._model.is_close(), taken._model.is_close()])
	t.check(with_all == [[true, false], [false, true], [true, false]], "of two cars the nearer one has what is only seen close by (%s)" % [with_all])
	# The streets have more kinds of car than the dice pick from.
	var kinds := {}
	for i in 60:
		kinds[Content.variant(main.region["traffic"], "base.hatchback", Vector3(i * 3.7, 0, 10))] = true
	t.check(kinds.size() >= 3 and Content.variant(main.region["traffic"], "bayport.taxi", Vector3.ZERO) == "bayport.taxi", "a hatchback on the streets may be another car (%s), a taxi is a taxi" % [kinds.keys()])
	camera.queue_free()


## As the shader reads it. (With no picture drawn the engine keeps nothing of an instance.)
func _on_its_plates(car: Node3D) -> String:
	var said := Plates.packed(car._model.plate)
	var out := ""
	for k in Plates.MOST:
		var two := roundi(said[k / 2])
		out += Plates.SIGNS[two % 32 if k % 2 == 0 else two / 32]
	return out


func _drawn_frame(t: Node) -> void:
	await t.get_tree().process_frame
	await t.get_tree().process_frame


## What is painted on the front of a part, or of what stands in for it from afar.
func _in_front(part: Dictionary, far: bool) -> Array:
	return ModelFaces.marks_of(part, far).filter(func(mark: Dictionary) -> bool: return mark.get("from", "") == "front")


func _is_lamp(mark: Dictionary) -> bool:
	return mark.get("role", "") == "head_lamp"


func _is_grille(mark: Dictionary) -> bool:
	return mark.get("material", "") in ["bars", "net"]


## What is drawn of a model seen from this far away: (draw calls, triangles). simpler: where it
## is small enough in the picture for the engine to leave out what is only for close by. shades: of
## its shadow.
func _drawn(model: Node3D, from: float, simpler := false, shades := false) -> Vector2i:
	var out := Vector2i.ZERO
	for node in model.get_children():
		if not node is GeometryInstance3D or from < node.visibility_range_begin or from >= node.visibility_range_end:
			continue
		if node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if not shades else node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var mesh: Mesh = node.multimesh.mesh if node is MultiMeshInstance3D else node.mesh
		var corners: int = mesh.surface_get_array_index_len(0)
		var surface := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
		if simpler and not surface.get("lods", []).is_empty():
			corners = surface["lods"][0]["index_data"].size() / (2 if surface["vertex_count"] <= 65536 else 4)
		out += Vector2i(mesh.get_surface_count(), corners / 3 * (node.multimesh.instance_count if node is MultiMeshInstance3D else 1))
	return out


func _area(faces: Array) -> float:
	var out := 0.0
	for face in faces:
		out += Shapes.outward(face[0]).length() * 0.5
	return out


func _inside_out(faces: Array) -> int:
	var out := 0
	for face in faces:
		for normal: Vector3 in face[1]:
			if normal.dot(Shapes.outward(face[0])) <= 0.0:
				out += 1
				break
	return out
