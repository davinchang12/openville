extends RefCounted
## Deterministic world generator. Given a region's "world" settings it answers, for any
## point: how high is the ground, and what is it (sea, beach, swamp, grass, forest, rock)?
## The same seed always gives the same island, so saves only store what the player changed.
##
## Shapes: one big island with a warped coastline plus small islands, rolling hills,
## mountain ranges with ridges, rivers carved down to the sea, flat swamps near the coast,
## and a flattened area where the city stands. Towns, villages and the roads between them
## come from core/road_network.gd and shape the ground too.

const RoadNetwork := preload("res://core/road_network.gd")
const RailLine := preload("res://core/rail_line.gd")

var sea_level := -1.0
var size := 6144.0
var center := Vector2.ZERO
## The world area (a square of side "size") is centered on the main island.
var origin := Vector2.ZERO
var radius := 1800.0
var mountain_height := 260.0
## The box the city lies in; whether a place is in the city, in_city() knows.
var city_rect := Rect2()
var city_height := -0.3
var city_blend := 90.0

var _coast := FastNoiseLite.new()
var _hills := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _mountain_mask := FastNoiseLite.new()
var _river := FastNoiseLite.new()
var _swamp := FastNoiseLite.new()
var _forest := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _islands: Array[Vector3] = []  # x, z, radius
## Settlements and roads; null for worlds without them.
var roads: RefCounted
## The railway (core/rail_line.gd); null for worlds without one.
var rails: RefCounted
## The city's plan (core/city_plan.gd) where it is no plain rectangle.
var _plan: RefCounted

# Where the city meets the sea: how far out a beach reaches the water, how deep the water at
# a quay is, and how far out both are nature again (m).
const BEACH := 34.0
const QUAY_DEPTH := 6.0
const SHORE_ENDS := 150.0
## Where the shelf ends the floor falls away: from this height, by this much, over this much more of the slope (m).
const SHELF := -16.0
const DROP := 22.0
const DROP_OVER := 5.0
## A quay stands over the water: the ground is that deep this far in under it already.
const UNDER_QUAY := 9.0
## The ground's color in the city.
const PAVED := Color("6b6b66")


## gates: where the city's roads reach its edge (see CityBuilder.gates()).
func _init(settings := {}, p_city_rect := Rect2(), gates: Array = [], city_plan: RefCounted = null) -> void:
	if settings.is_empty():
		return  # (around() fills it in)
	var seed_value := int(settings.get("seed", 1))
	sea_level = float(settings.get("sea_level", -1.0))
	size = float(settings.get("size", 6144.0))
	var c: Array = settings.get("island_center", [0, 0])
	center = Vector2(float(c[0]), float(c[1]))
	origin = center
	radius = float(settings.get("island_radius", 1800.0))
	mountain_height = float(settings.get("mountain_height", 260.0))
	city_rect = p_city_rect
	_plan = city_plan
	_setup(_coast, seed_value, 1.0 / 900.0, 4)
	_setup(_hills, seed_value + 1, 1.0 / 700.0, 4)
	_setup(_ridge, seed_value + 2, 1.0 / 1100.0, 5)
	_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_setup(_mountain_mask, seed_value + 3, 1.0 / 2200.0, 2)
	_setup(_river, seed_value + 4, 1.0 / 1500.0, 2)
	_setup(_swamp, seed_value + 5, 1.0 / 650.0, 3)
	_setup(_forest, seed_value + 6, 1.0 / 450.0, 3)
	_setup(_detail, seed_value + 7, 1.0 / 60.0, 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in int(settings.get("small_islands", 6)):
		var angle := rng.randf() * TAU
		var distance := radius * rng.randf_range(1.12, 1.35)
		var pos := center + Vector2(cos(angle), sin(angle)) * distance
		if absf(pos.x - center.x) < size * 0.46 and absf(pos.y - center.y) < size * 0.46:
			_islands.append(Vector3(pos.x, pos.y, rng.randf_range(90, 260)))
	if settings.has("settlements"):
		var network := RoadNetwork.new()
		network.build(self, settings, gates)
		roads = network
	if roads and settings.has("railway"):
		var line := RailLine.new()
		line.build(self, settings["railway"])
		rails = line


## The same world for whoever asks about many points of one piece of it (a tile of the
## ground): it says the same of each of them, and leaves out the islands, towns and yards
## that reach none.
func around(piece: Rect2) -> RefCounted:
	var out: RefCounted = copy_of(self)
	# (land(): the noise brings an island's shore out by no more than this.)
	out._islands = _islands.filter(func(isl: Vector3) -> bool: return RoadNetwork.reaches(piece, Vector2(isl.x, isl.y), isl.z * 1.31))
	if roads:
		out.roads = roads.around(piece)
	out.keeps = keeps.filter(func(one: Keep) -> bool: return RoadNetwork.reaches(piece, one.at, one.far))
	return out


## Another of the same script with the same in each of its variables.
static func copy_of(one: RefCounted) -> RefCounted:
	var out: RefCounted = one.get_script().new()
	for variable: Dictionary in one.get_script().get_script_property_list():
		if variable["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out.set(variable["name"], one.get(variable["name"]))
	return out


static func _setup(noise: FastNoiseLite, seed_value: int, frequency: float, octaves: int) -> void:
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH


## How much of a point is land (0 = open sea, 1 = inland).
func land(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var d := p.distance_to(center) / radius + _coast.get_noise_2d(x, z) * 0.22
	var amount := 1.0 - smoothstep(0.6, 1.0, d)
	for isl in _islands:
		var di := p.distance_to(Vector2(isl.x, isl.y)) / isl.z + _coast.get_noise_2d(x * 2.0, z * 2.0) * 0.3
		amount = maxf(amount, (1.0 - smoothstep(0.3, 1.0, di)) * 0.8)
	return amount


func swamp(x: float, z: float, h: float, land_amount: float) -> float:
	var low := 1.0 - smoothstep(4.0, 14.0, h)
	return smoothstep(0.38, 0.6, _swamp.get_noise_2d(x, z)) * low * land_amount if low > 0.0 else 0.0


## How far a place is from the city (m); in it, less than 0.
func city_gap(x: float, z: float) -> float:
	return _plan.gap(x, z) if _plan else _rect_distance(Vector2(x, z), city_rect)


func in_city(x: float, z: float) -> bool:
	return _plan.in_city(x, z) if _plan else city_rect.has_point(Vector2(x, z))


## A road between towns goes round a big city. (A small one is out of the way by itself.)
func keeps_roads_out(x: float, z: float) -> bool:
	return _plan != null and _plan.streamed and _plan.gap(x, z) < 30.0


## What the city's edge nearest to a place is like: x, how much of a beach, y, of a quay.
func _shore(x: float, z: float, gap: float) -> Vector2:
	return _plan.edge(x, z) if _plan and gap < SHORE_ENDS and gap > -UNDER_QUAY - 2.0 else Vector2.ZERO


## The ground `gap` metres out from the city, between the shore the city made and nature (h).
func _by_the_sea(shore: Vector2, gap: float, h: float) -> float:
	var nature := smoothstep(BEACH * 1.6, SHORE_ENDS, gap)
	if shore.x > 0.0:
		# (Flat for a few towels, down into the water, and slowly deeper.)
		var sand := lerpf(-0.12, sea_level, smoothstep(6.0, BEACH, gap)) if gap < BEACH else sea_level - (gap - BEACH) * 0.055
		h = lerpf(h, lerpf(sand, h, nature), shore.x)
	if shore.y > 0.0:
		h = lerpf(h, lerpf(sea_level - QUAY_DEPTH, h, nature), smoothstep(0.35, 0.65, shore.y))
	return h


## Is the ground from one x to another at a z all the level floor the city stands on? (Asked
## at both ends: what lies between them is no nearer to its edge than a quarter of the way
## from one to the other, for the outline bends less than half a metre a metre.)
func is_floor(from_x: float, to_x: float, z: float) -> bool:
	return maxf(city_gap(from_x, z), city_gap(to_x, z)) < -UNDER_QUAY - 2.0 - (to_x - from_x) * 0.25


## How far from the city the place was whose height was asked last: whoever asks more about it
## (a tile, about each of its points) hands it on.
var gap_was := 0.0
## And how much of it is land, and marsh, before anything was built there.
var land_was := 1.0
var marsh_was := 0.0


func height(x: float, z: float) -> float:
	# The city sits on flattened ground; the land eases back to nature around it.
	var dc := city_gap(x, z)
	gap_was = dc
	land_was = 1.0
	marsh_was = 0.0
	var shore := _shore(x, z, dc)
	if dc <= 0.0:
		if shore.y > 0.0 and dc > -UNDER_QUAY:
			return lerpf(city_height, sea_level - QUAY_DEPTH, smoothstep(0.35, 0.65, shore.y))
		return city_height
	var l := land(x, z)
	var h := lerpf(-28.0, 3.0, l)
	h += _hills.get_noise_2d(x, z) * 18.0 * l
	# Mountain ranges inland: sharp ridges where the mountain mask is high.
	var m := clampf((_mountain_mask.get_noise_2d(x, z) + 0.05) * 2.2, 0.0, 1.0) * smoothstep(0.45, 0.85, l)
	if m > 0.0:
		var ridge := 1.0 - absf(_ridge.get_noise_2d(x, z))
		h += (pow(ridge, 3.0) * mountain_height + 35.0) * m
	# Rivers: narrow channels carved below sea level in the lowlands, so they fill with water.
	if l > 0.45:
		var r := absf(_river.get_noise_2d(x, z))
		var channel := 1.0 - smoothstep(0.010, 0.032, r)
		var lowland := 1.0 - smoothstep(20.0, 80.0, h)
		h = lerpf(h, sea_level - 1.8, channel * lowland)
	# Swamps: flat land right at the water line, patchy water.
	var s := swamp(x, z, h, l)
	land_was = l
	marsh_was = s
	h = lerpf(h, sea_level + _detail.get_noise_2d(x, z) * 0.9, s)
	h += _detail.get_noise_2d(x * 1.7, z * 1.7) * 0.6 * l
	if dc < city_blend:
		h = lerpf(0.0, h, smoothstep(0.0, city_blend, dc))
	if shore != Vector2.ZERO:
		h = _by_the_sea(shore, dc, h)
	# Off the shelf: the sea floor breaks off, and goes on far below.
	h -= DROP * smoothstep(SHELF, SHELF - DROP_OVER, h)
	if roads:
		h = roads.shape(x, z, h)
	if rails and rails.squares.has(Vector2i(floori(x / RailLine.BUCKET), floori(z / RailLine.BUCKET))):
		h = rails.shape(x, z, h)
	return h


## How far a point is from the nearest road's center line (INF when no road is near).
func road_distance(x: float, z: float) -> float:
	return INF if roads == null else roads.distance(x, z)


static func _rect_distance(p: Vector2, r: Rect2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dz := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	if dx == 0.0 and dz == 0.0:
		return -1.0
	return sqrt(dx * dx + dz * dz)


## What is kept clear of plants besides the yards: [{at, ahead: Vector2, from, to, wide}],
## so many metres along and to either side of a line (core/stunt_jumps.gd). Put in whole,
## never added to: the tiles are worked out on other threads.
var bare: Array[Dictionary] = []


func _is_bare(x: float, z: float) -> bool:
	for one in bare:
		var off := Vector2(x, z) - (one["at"] as Vector2)
		var along := off.dot(one["ahead"])
		if along > one["from"] and along < one["to"] and absf(off.cross(one["ahead"])) < one["wide"]:
			return true
	return false


# --- What the ground is made of -----------------------------------------------------------

## How far off the nearest paving the last of `makeup` can say (m), and how far onto it.
const OFF := 14.0
const ONTO := -2.0


## A place that is kept clear: nothing grows on it, whatever is all round. The ground is worn
## `worn` metres out from its edge (-INF: it is not worn).
class Keep extends RefCounted:
	var at := Vector2.ZERO
	var way := Vector2.RIGHT  # along its length
	var half := Vector2.ONE   # of its length and its width (m)
	var worn := -INF
	var far := 0.0            # nobody further from its middle than this need ask

	func _init(p_at: Vector2, p_way: Vector2, p_half: Vector2, p_worn: float) -> void:
		at = p_at
		way = p_way
		half = p_half
		worn = p_worn
		far = half.length() + 6.0

	## How far outside its edge a point is (m; less than 0 on it).
	func off(p: Vector2) -> float:
		var to := p - at
		var out := Vector2(absf(to.dot(way)), absf(to.cross(way))) - half
		return out.max(Vector2.ZERO).length() + minf(maxf(out.x, out.y), 0.0)


## Every such place: houses, yards, filling stations, trodden paths. Put in whole, like `bare`.
var keeps: Array[Keep] = []


## Told once the towns stand. `buildings`: core/settlement_builder.gd's, each with its corners
## (front left, front right, back left, back right). `worn_ways`: yard id -> stretches of
## trodden ground on it, [x, z, x, z, half its width] as the yard counts them (+z the road).
func settle(buildings: Array, worn_ways := {}) -> void:
	var all: Array[Keep] = []
	for house: Dictionary in buildings:
		var corners: Array = house["corners"]
		var front: Vector2 = (corners[0] + corners[1]) * 0.5
		var back: Vector2 = (corners[2] + corners[3]) * 0.5
		var deep := front.distance_to(back)
		var out := (front - back) / maxf(deep, 0.01)
		# (With a step's room before its door.)
		var wide: float = (corners[0] as Vector2).distance_to(corners[1])
		all.append(Keep.new((front + back) * 0.5 + out * 1.1, out, Vector2(deep * 0.5 + 1.1, wide * 0.5 + 0.3), 0.6))
	if roads:
		for pad: Dictionary in roads.pads:
			all.append(Keep.new(Vector2(pad["center"].x, pad["center"].z), Vector2(pad["forward"].x, pad["forward"].z), RoadNetwork.PAD_SIZE * 0.5 + Vector2.ONE, 0.0))
		for id: String in roads.yards:
			var yard: Dictionary = roads.yards[id]
			var middle := Vector2(yard["center"].x, yard["center"].z)
			var side := Vector2(yard["side"].x, yard["side"].z)
			if not worn_ways.has(id):
				all.append(Keep.new(middle, Vector2(yard["forward"].x, yard["forward"].z), yard["size"] * 0.5, 0.0))
				continue
			# (As core/yard.gd stands on it: its +z is the road's side, its +x is UP x that.)
			var across := Vector3.UP.cross(-(yard["side"] as Vector3))
			for one: Array in worn_ways[id]:
				var from: Vector2 = middle + Vector2(across.x, across.z) * float(one[0]) - side * float(one[1])
				var to: Vector2 = middle + Vector2(across.x, across.z) * float(one[2]) - side * float(one[3])
				var long := from.distance_to(to)
				all.append(Keep.new((from + to) * 0.5, (to - from) / long if long > 0.01 else side, Vector2(long * 0.5 + float(one[4]), one[4]), 0.4))
	keeps = all


## What the ground is made of at a point whose height was just asked: how much of it is sand
## (red), wood (green, 0.5 where it begins) and mud (blue), and how far off a road, a track or
## the city's floor it is (alpha, from ONTO to OFF). `over`: how high over the sea.
func makeup(x: float, z: float, over: float, gap: float, l: float, marsh: float) -> Color:
	if gap < ONTO:
		return Color(0.0, 0.0, 0.0, 0.0)  # (the city's floor)
	var sand := (1.0 - smoothstep(1.2, 2.6, over)) * (1.0 - smoothstep(0.7, 0.82, l))
	if gap < BEACH * 1.8:
		sand = maxf(sand, smoothstep(0.2, 0.5, _shore(x, z, gap).x) * (1.0 - smoothstep(BEACH * 1.3, BEACH * 1.8, gap)))
	# (The banks of a river are as wet as a marsh; round the city the ground is only levelled.)
	var bank := (1.0 - smoothstep(0.35, 1.3, over)) * smoothstep(0.7, 0.82, l) * smoothstep(0.0, city_blend, gap)
	var mud := maxf(marsh, bank) * (1.0 - sand)
	return Color(sand, wood(x, z, over) * (1.0 - sand), mud, paved_as(off_paving(x, z, gap)))


## How thick the wood stands: 0 open country, 0.5 its edge, 1 deep in it. There are clearings.
func wood(x: float, z: float, over: float) -> float:
	var grown := smoothstep(0.02, 0.22, _forest.get_noise_2d(x, z)) * (1.0 - smoothstep(145.0, 172.0, over))
	if grown == 0.0:
		return 0.0
	if roads:  # (nor in a village)
		for i in range(0, roads._towns.size(), 4):
			grown *= smoothstep(0.0, 40.0, Vector2(x - roads._towns[i], z - roads._towns[i + 1]).length() - roads._towns[i + 2])
	return grown * smoothstep(-0.46, -0.16, _detail.get_noise_2d(x * 0.42 + 311.0, z * 0.42))


## How far a point is off a road's edge, the railway's and the city's (m; on a road and in the city less than 0).
func off_paving(x: float, z: float, gap: float) -> float:
	var off := minf(gap, road_distance(x, z) - RoadNetwork.HALF_WIDTH)
	if rails and rails.squares.has(Vector2i(floori(x / RailLine.BUCKET), floori(z / RailLine.BUCKET))):
		var to_rail: float = rails.distance(x, z)
		if to_rail < RailLine.REACH:
			# (Its bed is gravel, never paved.)
			off = minf(off, maxf(to_rail - (RailLine.AT_STATION if _by_a_platform(x, z) else RailLine.HALF_WIDTH + 0.5), 0.0))
	return off


static func paved_as(off: float) -> float:
	return clampf((off - ONTO) / (OFF - ONTO), 0.0, 1.0)


func _by_a_platform(x: float, z: float) -> bool:
	const ENDS := RailLine.PLATFORM_HALF + RailLine.RAMP + 6.0
	for station: Dictionary in rails.stations:
		if absf(station["at"].x - x) < ENDS and absf(station["at"].z - z) < ENDS:
			return true
	return false


## Which stand a place is in (about -0.7 to 0.7): kinds of trees keep to their own, a hundred
## metres across or so.
func stand(x: float, z: float) -> float:
	return _detail.get_noise_2d(x * 0.5 - 207.0, z * 0.5)


func is_forest(x: float, z: float) -> bool:
	return _forest.get_noise_2d(x, z) > 0.12


## The land's color on the map. (What it looks like where you are: `makeup`, terrain.gdshader.)
func ground_color(x: float, z: float, h: float, slope: float, gap := NAN) -> Color:
	if is_nan(gap):
		gap = city_gap(x, z)
	if gap <= 0.0:
		return PAVED
	var to_road := road_distance(x, z)
	if to_road < RoadNetwork.HALF_WIDTH:
		return Color("4a4a48")
	if to_road < RoadNetwork.HALF_WIDTH + RoadNetwork.SHOULDER + 1.0:
		return Color("8c8270")  # gravel shoulder
	if rails and rails.distance(x, z) < RailLine.HALF_WIDTH + 1.5:
		return Color("8c8270")
	if h < sea_level - 0.4:
		return Color("b49e74").darkened(clampf((sea_level - h) / 30.0, 0.0, 0.6))
	if gap < BEACH * 1.6 and _shore(x, z, gap).x > 0.4:
		return Color("e4d2a4")
	var l := land(x, z)
	if swamp(x, z, h, l) > 0.45:
		return Color("4b573a")
	if slope > 0.8 or h > 170.0:
		return Color("8a8478") if h > 200.0 else Color("766f63")
	if h < sea_level + 1.8 and l < 0.75:
		return Color("d8c597")
	var variation := _detail.get_noise_2d(x * 0.3, z * 0.3) * 0.08
	if is_forest(x, z) and h < 150.0:
		return Color("3b6a33").lightened(variation)
	if h > 70.0:
		return Color("788a52").lightened(variation)
	return Color("6c9a4c").lightened(variation)


## What kind of growth there is here, by and large: "" (none), "palm", "tree", "mangrove".
## (Which plant stands where, core/terrain_tile.gd works out from content/base/plants.)
func vegetation(x: float, z: float, h: float, slope: float, gap := NAN) -> String:
	if h < sea_level + 0.2 or slope > 0.7 or h > 160.0:
		return ""
	if is_nan(gap):
		gap = city_gap(x, z)
	if gap < 25.0 or (gap < BEACH * 1.6 and _shore(x, z, gap) != Vector2.ZERO):
		return ""
	if road_distance(x, z) < RoadNetwork.HALF_WIDTH + RoadNetwork.SHOULDER + 3.0:
		return ""
	if roads:
		if roads.on_yard(x, z, 5.0) or _is_bare(x, z):
			return ""
		if rails and rails.distance(x, z) < RailLine.AT_STATION + 1.5:
			return ""
		var town: Dictionary = roads.settlement_at(Vector2(x, z))
		if not town.is_empty() and town["blend"] < 0.2:
			return ""
	var l := land(x, z)
	if swamp(x, z, h, l) > 0.45:
		return "mangrove"
	if h < sea_level + 3.0 and l < 0.8:
		return "palm"
	if is_forest(x, z):
		return "tree"
	# A few lone trees dot the open grassland.
	if absf(_detail.get_noise_2d(x * 3.1, z * 3.1)) > 0.62:
		return "tree"
	return ""


## The whole world from above (x, z): what its map shows.
func map_rect() -> Rect2:
	return Rect2(origin - Vector2.ONE * size * 0.5, Vector2.ONE * size)


## How deep a picture of the water's depth goes (m); deeper is all the same.
const DEPTH_RANGE := 20.0
