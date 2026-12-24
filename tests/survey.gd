extends Node
## The island as numbers, for planning the railway.

const WorldGen := preload("res://core/world_gen.gd")
const CityPlan := preload("res://core/city_plan.gd")

func _ready() -> void:
	var region: Dictionary = Content.regions["bayport"]
	var plan: RefCounted = CityPlan.of(region["city"])
	var gen: RefCounted = WorldGen.new(region["world"], plan.bounds(), plan.gates, plan)
	var out := {}
	var n := 512
	var rect: Rect2 = gen.map_rect()
	var step := rect.size.x / n
	var h := []
	for j in n:
		for i in n:
			h.append(snappedf(gen.height(rect.position.x + (i + 0.5) * step, rect.position.y + (j + 0.5) * step), 0.1))
	out["grid"] = {"n": n, "x": rect.position.x, "z": rect.position.y, "step": step, "h": h}
	out["settlements"] = gen.roads.settlements.map(func(s): return {"name": s["name"], "kind": s["kind"], "x": s["center"].x, "z": s["center"].y, "r": s["radius"], "h": s["height"]})
	out["nodes"] = gen.roads.nodes.map(func(p): return [p.x, p.y])
	var edges := []
	for e in gen.roads.edges:
		var pts := []
		for p in e["points"]:
			pts.append([snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(p.z, 0.1)])
		edges.append({"a": e["a"], "b": e["b"], "points": pts, "deck": Array(e["deck"])})
	out["edges"] = edges
	out["pads"] = gen.roads.pads.map(func(p): return [p["center"].x, p["center"].y, p["center"].z])
	var yards := {}
	for id in gen.roads.yards:
		var y = gen.roads.yards[id]
		yards[id] = {"c": [y["center"].x, y["center"].y, y["center"].z], "f": [y["forward"].x, y["forward"].z], "size": [y["size"].x, y["size"].y]}
	out["yards"] = yards
	out["gates"] = plan.gates.map(func(g): return [g["pos"].x, g["pos"].y, g["dir"].x, g["dir"].y])
	var blocks := []
	for b in plan.blocks:
		var q: PackedVector2Array = plan.quad(b)
		blocks.append({"b": [b.x, b.y], "d": plan.district(b), "s": plan.shore(b), "q": [q[0].x, q[0].y, q[1].x, q[1].y, q[2].x, q[2].y, q[3].x, q[3].y]})
	out["blocks"] = blocks
	var b: Rect2 = plan.bounds()
	out["bounds"] = [b.position.x, b.position.y, b.size.x, b.size.y]
	DirAccess.make_dir_recursive_absolute("res://scout")
	var f := FileAccess.open("res://scout/survey.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("SURVEYED")
	get_tree().quit()
