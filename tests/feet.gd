extends RefCounted
## How far the feet of whoever sets off, stops and turns round slide over the ground (core/humanoid.gd).
## (Asked by tests/parts/people.gd and tests/bench_moves.gd; the scripts are given, so that an older
## core/ can be measured by the same rule.)

const STEP := 1.0 / 60.0
const PARTS := ["setting off", "walking", "stopping", "turning"]
const GOES := 12
const PACE := 1.35


## How far what is on the ground of a foot, before and now, goes over it (m, INF: nothing is).
static func slid(before: Transform3D, now: Transform3D, ankle: float) -> float:
	var least := INF
	# (What a foot can stand on: the heel, the ball, the tip of the toes.)
	for point: Vector3 in [Vector3(0, -ankle, 0.068), Vector3(0, -ankle, -0.14), Vector3(0, -ankle + 0.011, -0.18)]:
		var from := before * point
		var to := now * point
		if from.y < 0.004 and to.y < 0.004:
			least = minf(least, Vector2(to.x - from.x, to.z - from.z).length())
	return least


## For each of PARTS: what a foot slides on the ground each time (m; "mean", "worst"), the most in one
## picture ("slip"), and the most an ankle goes in one ("jump").
static func measured(parent: Node, humanoid: GDScript, person_script: GDScript) -> Dictionary:
	var ankle: float = humanoid.get_script_constant_map()["Body"].ANKLE
	var out := {}
	for part: String in PARTS:
		out[part] = {"mean": 0.0, "worst": 0.0, "slip": 0.0, "jump": 0.0}
	for go in GOES:
		var whose := Node3D.new()
		parent.add_child(whose)
		var body: Node3D = humanoid.new()
		body.configure(["red", "blue", "white"][go % 3], "denim", "skin", false)
		body.comes_round = true
		whose.add_child(body)
		body.set("_stands_for", INF)
		body.be_close(true)
		body.settle()
		for i in 60:
			body.animate(0.0, STEP)
		body._phase = float(go) / GOES
		var person: Node3D = person_script.new()
		person.speed = PACE
		var room := 3.4 + 0.11 * go
		var stops := -1
		var last: Array[Transform3D] = []
		var sums := {}
		for part: String in PARTS:
			sums[part] = [0.0, 0.0]
		for i in 60 * 8:
			var pace := 0.0
			if room > 0.02:
				pace = person._eased(PACE, room, STEP)
				room = maxf(0.0, room - pace * STEP)
			elif stops < 0:
				stops = i
			elif i == stops + 100:
				whose.rotation.y += PI * (0.75 if go % 2 else -0.6)
			var part: String = "turning" if stops >= 0 and i >= stops + 100 else "stopping" if room < 0.6 else "setting off" if i < 60 else "walking"
			whose.position += -whose.global_basis.z * pace * STEP
			body.animate(pace, STEP)
			if body.is_processing():
				body._process(STEP)
			for which in 2:
				var foot: Transform3D = body.global_transform * body.foot(which)
				if go in [0, 4] and part == "stopping" and pace > 0.0:
					var toe: Vector3 = foot * Vector3(0, -ankle + 0.011, -0.18)
					print("TRACE %d %d foot %d pace %.2f phase %.3f ankle %.3f %.3f toe %.3f %.3f hips %s lean %s gone %s stood %.3f %.3f tips %.2f" % [go, i, which, pace, body._phase, foot.origin.z, foot.origin.y, toe.z, toe.y, body._pelvis.get_bone_pose_position(0), body.lean, body.get("_gone"), body.get("_stood")[which].z, body.get("_stood")[which].y, body.get("_tips")[which]])
				if last.size() == 2:
					var before := last[which]
					out[part]["jump"] = maxf(out[part]["jump"], foot.origin.distance_to(before.origin))
					var least := slid(before, foot, ankle)
					if least < INF:
						out[part]["slip"] = maxf(out[part]["slip"], least)
						sums[part][which] += least
					last[which] = foot
				else:
					last.append(foot)
		for part: String in PARTS:
			var most := maxf(sums[part][0], sums[part][1])
			out[part]["mean"] += most / GOES
			out[part]["worst"] = maxf(out[part]["worst"], most)
		person.free()
		whose.free()
	return out
