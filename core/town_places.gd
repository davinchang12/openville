extends RefCounted
## The parts of the land by their own names, for what is laid out over it (races, games,
## things to find): where a mission says a shop or someone's door (core/places.gd), these say
## a corner of the streets, a stretch of the shore, a side of a village.
##
##   {"node": [i, j]}               where two lines of the city's plan cross
##   {"block": [i, j]}              the middle of a block
##   {"gate": n}                    where a road leaves the city
##   {"shore": [i, j], "along": 0.5}  on a promenade, half way along that block of it, facing
##                                  the water
##   {"kerb": [i, j], "side": 2, "along": 0.3}   on the pavement of a block, on that side of
##                                  it (0 north, then clockwise), facing the street
##   {"coast": 140, "inland": 4}    where the big island ends in that direction (0 is east,
##                                  90 south), so many metres back from the water, facing it
##   {"round": "Ashby", "angle": 40, "out": 60}   so many metres outside a village, on that
##                                  side of it (0 is east, 90 south), facing away
##   {"yard": "range"}              the middle of one of the world's yards, facing its road
##
## They are understood wherever `Places.find` is, with its "offset" and "turn".

const CityPlan := preload("res://core/city_plan.gd")

const NOWHERE := Transform3D(Basis.IDENTITY, Vector3.INF)
## From a promenade's edge to where it is walked and played on (m): clear of the wall and the
## benches at the water, and of the palms and the lamps at the street.
const STRAND := 7.5
## On a pavement, so far in from the kerb (m).
const IN := 1.15


static func named(world: Node, where: Dictionary) -> Transform3D:
	var plan: CityPlan = CityPlan.of(world.city_cfg)
	if where.has("node"):
		var line := _pair(where["node"])
		return NOWHERE if world.lanes.corner(line.x, line.y) < 0 else _at(plan.node(line))
	if where.has("block"):
		var block := _pair(where["block"])
		return _at(plan.middle(block)) if plan.walkable(block) else NOWHERE
	if where.has("gate"):
		var nth := int(where["gate"])
		return _at(plan.gates[nth]["pos"], plan.gates[nth]["dir"]) if nth < plan.gates.size() else NOWHERE
	if where.has("shore"):
		return _shore(plan, _pair(where["shore"]), float(where.get("along", 0.5)))
	if where.has("kerb"):
		return _kerb(plan, _pair(where["kerb"]), int(where.get("side", 0)), float(where.get("along", 0.5)))
	if where.has("coast") and world.world_gen:
		return _coast(world.world_gen, deg_to_rad(float(where["coast"])), float(where.get("inland", 3.0)))
	var roads: RefCounted = world.world_gen.roads if world.world_gen else null
	if where.has("round") and roads:
		for one: Dictionary in roads.settlements:
			if one["name"] == where["round"]:
				var out := Vector2.RIGHT.rotated(deg_to_rad(float(where.get("angle", 0.0))))
				return _at((one["center"] as Vector2) + out * (float(one["radius"]) + float(where.get("out", 0.0))), out)
	if where.has("yard") and roads and roads.yards.has(where["yard"]):
		var yard: Dictionary = roads.yards[where["yard"]]
		return Transform3D(_at(Vector2.ZERO, -Vector2(yard["side"].x, yard["side"].z)).basis, yard["center"])
	return NOWHERE


static func _pair(what: Array) -> Vector2i:
	return Vector2i(int(what[0]), int(what[1]))


static func _at(p: Vector2, facing := Vector2.UP) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(-facing.x, -facing.y)), Vector3(p.x, 0.0, p.y))


## On a shore block, so far along its water's edge from one end to the other.
static func _shore(plan: CityPlan, block: Vector2i, along: float) -> Transform3D:
	if plan.kind(block) != CityPlan.SHORE:
		return NOWHERE
	var q := plan.quad(block)
	for side in 4:
		if not plan.has_cell(plan.beside(block, side)):
			var edge := q[(side + 1) % 4] - q[side]
			var out := Vector2(edge.y, -edge.x).normalized()
			return _at(q[side] + edge * along - out * STRAND, out)
	return NOWHERE


static func _kerb(plan: CityPlan, block: Vector2i, side: int, along: float) -> Transform3D:
	if not plan.walkable(block):
		return NOWHERE
	var q := plan.quad(block)
	var edge := q[(side + 1) % 4] - q[side]
	var out := Vector2(edge.y, -edge.x).normalized()
	return _at(q[side] + edge * along - out * IN, out)


## In from the open sea until there is ground underfoot.
static func _coast(gen: RefCounted, angle: float, inland: float) -> Transform3D:
	const COARSE := 24.0
	const DRY := 0.35  # m over the water
	var out := Vector2.RIGHT.rotated(angle)
	var far: float = gen.radius * 1.15
	while far > 0.0 and gen.height(gen.center.x + out.x * far, gen.center.y + out.y * far) < gen.sea_level + DRY:
		far -= COARSE
	if far <= 0.0:
		return NOWHERE
	var near := far + COARSE
	for k in 5:
		var middle := (far + near) * 0.5
		if gen.height(gen.center.x + out.x * middle, gen.center.y + out.y * middle) < gen.sea_level + DRY:
			near = middle
		else:
			far = middle
	return _at(gen.center + out * (far - inland), out)
