extends SceneTree
## How long a person's step takes (core/humanoid.gd): standing, walking, talking, and a street of
## sixty who do what a street does, near and far. (Run on an older core/ too, on the same machine.)
## Run with: godot --headless --path . -s res://tests/bench_moves.gd

const Feet := preload("res://tests/feet.gd")
const STEP := 1.0 / 60.0
const MANY := 60
const STEPS := 600
const GOES := 7
const SHIRTS := ["red", "blue", "white", "mustard", "navy", "teal_dark", "green", "yellow", "orange", "brick"]
const SKINS := ["skin_light", "skin", "skin_tan", "skin_medium", "skin_dark"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var humanoid: GDScript = load("res://core/humanoid.gd")
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var bodies: Array[Node3D] = []
	for i in MANY:
		var body: Node3D = humanoid.new()
		body.configure(SHIRTS[i % 10], "denim" if i % 3 else "dark", SKINS[i / 2 % 5], i % 9 == 4)
		body.who = i
		root.add_child(body)
		bodies.append(body)
	await process_frame
	# What each of them does: how fast they go (m/s), the pose, how far off they are (m).
	var kinds := {
		"standing, 5 m": func(_i: int) -> Array: return [0.0, "stand", 5.0],
		"standing, 10 m": func(_i: int) -> Array: return [0.0, "stand", 10.0],
		"walking, 10 m": func(i: int) -> Array: return [1.1 + 0.1 * (i % 6), "stand", 10.0],
		"talking, 10 m": func(_i: int) -> Array: return [0.0, "talk", 10.0],
		"standing, 40 m": func(_i: int) -> Array: return [0.0, "stand", 40.0],
		"walking, 60 m": func(i: int) -> Array: return [1.1 + 0.1 * (i % 6), "stand", 60.0],
		"a street": func(i: int) -> Array: return [[1.1 + 0.1 * (i % 6), 0.0, 1.3, 0.0, 1.2, 0.0][i % 6], ["stand", "stand", "stand", "talk", "stand", "phone"][i % 6], 4.0 + 1.2 * i],
	}
	for what: String in kinds:
		for i in MANY:
			var how: Array = kinds[what].call(i)
			bodies[i].global_position = Vector3((i % 9 - 4) * 0.8, -1.0, -float(how[2]))
			if what.begins_with("talking"):  # (two and two)
				bodies[i].global_position = Vector3((i / 2 % 10 - 4.5) * 2.8 + i % 2 * 0.9, -1.0, -8.0 - i / 20 * 2.6)
			bodies[i].set_pose(how[1])
			bodies[i].settle()
		var speeds := PackedFloat32Array()
		for i in MANY:
			speeds.append(kinds[what].call(i)[0])
		var least := INF
		for go in GOES:
			var took := 0
			for step in STEPS / GOES:
				await process_frame
				var from := Time.get_ticks_usec()
				for i in MANY:
					bodies[i].animate(speeds[i], STEP)
				for i in MANY:
					if bodies[i].is_processing():
						bodies[i]._process(STEP)
				took += Time.get_ticks_usec() - from
			least = minf(least, took / float(STEPS / GOES * MANY))
		print("BENCH a person %s: %.2f us a picture" % [what, least])
	for part: Dictionary in [Feet.measured(root, humanoid, load("res://core/person.gd"))]:
		for what: String in part:
			print("BENCH feet, %s: %.1f cm slid a time, %.1f at the most; %.1f mm in one picture at the most, an ankle %.1f cm" % [what, part[what]["mean"] * 100.0, part[what]["worst"] * 100.0, part[what]["slip"] * 1000.0, part[what]["jump"] * 100.0])
	print("BENCH bones set and shown: %s" % _shown(bodies))
	quit()


## What putting a skeleton in order costs after its bones were set, beside the scripts.
func _shown(bodies: Array[Node3D]) -> String:
	var least := INF
	for go in GOES:
		var from := Time.get_ticks_usec()
		for body in bodies:
			body._pelvis.set_bone_pose_rotation(0, body._pelvis.get_bone_pose_rotation(0))
			body._pelvis.force_update_all_bone_transforms()
		least = minf(least, (Time.get_ticks_usec() - from) / float(MANY))
	return "%.2f us" % least
