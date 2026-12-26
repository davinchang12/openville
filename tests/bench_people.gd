extends SceneTree
## How long the bodies of people take to make (core/body_mesh.gd), how long the longest step of it
## is, and how many triangles they have. (Run on an older core/ too, on the same machine.)
## Run with: godot --headless --path . -s res://tests/bench_people.gd

const GOES := 7
## (Always the same ones, so that two goes compare whatever has been thought up since.)
const TOPS := ["tee", "fitted", "boxy", "striped", "raglan", "printed", "long_tee", "tank", "polo", "shirt", "long_shirt", "rolled", "smart", "plaid", "palm", "blouse", "sweater", "hoodie", "jacket", "denim_jacket", "blazer", "open_shirt", "work_vest", "dress", "sun_dress", "tunic", "uniform", "uniform_long", "scrubs", "coat", "bare"]


func _initialize() -> void:
	var body: GDScript = load("res://core/body_mesh.gd")
	var hair: GDScript = load("res://core/body_hair.gd")
	var all: Array[Dictionary] = []
	var k := 0
	for woman: bool in [false, true]:
		for head: String in hair.STYLES:
			var how := {"woman": woman, "legs": ["trousers", "slim", "wide", "shorts", "skirt", "long_skirt", "cargo"][k % 7], "head": head, "face": k % 5,
				"top": TOPS[k % TOPS.size()], "beard": 0.95 if k % 5 == 0 and not woman else 0.0, "hat": ["", "", "", "beanie", "ball_cap"][k % 5]}
			all.append(how)
			k += 1
	var least := {}
	var whose := ""
	for go in GOES:
		var took := {"far": 0.0, "near": 0.0, "longest near step": 0.0, "kept for everybody": 0.0}
		_forget(body)
		var from := Time.get_ticks_usec()
		while not body.make_next(Time.get_ticks_usec() + 1000000):
			pass
		took["kept for everybody"] = Time.get_ticks_usec() - from
		_forget(body)
		for how in all:
			from = Time.get_ticks_usec()
			body.of(how)
			took["far"] += (Time.get_ticks_usec() - from) / float(all.size())
		_forget(body)
		for how in all:
			var one: RefCounted = body.begin(how)
			var done := false
			while not done:
				var piece: String = str(one.left[0]) if not one.left.is_empty() else "the mesh"
				from = Time.get_ticks_usec()
				done = body.go_on(one)
				var now := float(Time.get_ticks_usec() - from)
				took["near"] += now / all.size()
				if now > took["longest near step"]:
					whose = piece
				took["longest near step"] = maxf(took["longest near step"], now)
		for what: String in took:
			least[what] = minf(least.get(what, INF), took[what])
	for what: String in least:
		print("BENCH %s: %.2f ms" % [what, least[what] / 1000.0])
	print("BENCH the longest was (about) %s" % whose)
	_forget(body)
	var sums := {"far": 0, "far second": 0, "far third": 0, "near": 0, "most far": 0, "most near": 0, "points near": 0}
	for how in all:
		var far: ArrayMesh = body.of(how)
		var near: ArrayMesh = body.near(how)
		var many := [far.surface_get_array_index_len(0) / 3, near.surface_get_array_index_len(0) / 3]
		sums["far"] += many[0]
		sums["near"] += many[1]
		sums["most far"] = maxi(sums["most far"], many[0])
		sums["most near"] = maxi(sums["most near"], many[1])
		sums["points near"] += near.surface_get_array_len(0)
	for what: String in sums:
		if what.begins_with("most"):
			print("TRIANGLES %s: %d" % [what, sums[what]])
		elif sums[what] > 0:
			print("TRIANGLES %s, on average: %d" % [what, sums[what] / all.size()])
	quit()


func _forget(body: GDScript) -> void:
	for kept: String in ["_pieces", "_meshes", "_near", "_far", "_fine"]:
		body.get(kept).clear()
	body.set("_listed", false)
