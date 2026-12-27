extends RefCounted
## How far the feet of whoever sets off, stops and turns round slide over the ground (core/humanoid.gd).
## (Asked by tests/parts/people.gd and tests/bench_moves.gd; the scripts are given, so that an older
## core/ can be measured by the same rule.)

const STEP := 1.0 / 60.0
const PARTS := ["setting off", "walking", "stopping", "turning"]
const GOES := 12
const PACE := 1.35


## For each of PARTS: what a foot slides on the ground each time (m; "mean", "worst"), the most in one
## picture ("slip"), and the most an ankle goes in one ("jump").
static func measured(parent: Node, humanoid: GDScript, person_script: GDScript) -> Dictionary:
	var ankle: float = humanoid.get_script_constant_map()["Body"].ANKLE
	# (What a foot can stand on: the heel, the ball, the tip of the toes.)
	var points: Array[Vector3] = [Vector3(0, -ankle, 0.068), Vector3(0, -ankle, -0.14), Vector3(0, -ankle + 0.011, -0.18)]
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
		var slid := {}
		for part: String in PARTS:
			slid[part] = [0.0, 0.0]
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
				if last.size() == 2:
					var before := last[which]
					out[part]["jump"] = maxf(out[part]["jump"], foot.origin.distance_to(before.origin))
					var least := INF
					for point in points:
						var was := before * point
						var now := foot * point
						if was.y < 0.004 and now.y < 0.004:
							least = minf(least, Vector2(now.x - was.x, now.z - was.z).length())
					if least < INF:
						out[part]["slip"] = maxf(out[part]["slip"], least)
						slid[part][which] += least
					last[which] = foot
				else:
					last.append(foot)
		for part: String in PARTS:
			var most := maxf(slid[part][0], slid[part][1])
			out[part]["mean"] += most / GOES
			out[part]["worst"] = maxf(out[part]["worst"], most)
		person.free()
		whose.free()
	return out
