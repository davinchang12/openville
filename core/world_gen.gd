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

var sea_level := -1.0
var size := 6144.0
var center := Vector2.ZERO
## The world area (a square of side "size") is centered on the main island.
var origin := Vector2.ZERO
var radius := 1800.0
var mountain_height := 260.0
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


## gates: where the city's roads reach its edge (see CityBuilder.gates()).
func _init(settings: Dictionary, p_city_rect: Rect2, gates: Array = []) -> void:
	var seed_value := int(settings.get("seed", 1))
	sea_level = float(settings.get("sea_level", -1.0))
	size = float(settings.get("size", 6144.0))
	var c: Array = settings.get("island_center", [0, 0])
	center = Vector2(float(c[0]), float(c[1]))
	origin = center
	radius = float(settings.get("island_radius", 1800.0))
	mountain_height = float(settings.get("mountain_height", 260.0))
	city_rect = p_city_rect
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
	return smoothstep(0.38, 0.6, _swamp.get_noise_2d(x, z)) * (1.0 - smoothstep(4.0, 14.0, h)) * land_amount


func height(x: float, z: float) -> float:
	var l := land(x, z)
	var h := lerpf(-28.0, 3.0, l)
	h += _hills.get_noise_2d(x, z) * 18.0 * l
	# Mountain ranges inland: sharp ridges where the mountain mask is high.
	var m := clampf((_mountain_mask.get_noise_2d(x, z) + 0.05) * 2.2, 0.0, 1.0) * smoothstep(0.45, 0.85, l)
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
	h = lerpf(h, sea_level + _detail.get_noise_2d(x, z) * 0.9, s)
	h += _detail.get_noise_2d(x * 1.7, z * 1.7) * 0.6 * l
	# The city sits on flattened ground; the land eases back to nature around it.
	var dc := _rect_distance(Vector2(x, z), city_rect)
	if dc <= 0.0:
		return city_height
	if dc < city_blend:
		h = lerpf(0.0, h, smoothstep(0.0, city_blend, dc))
	if roads:
		h = roads.shape(x, z, h)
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


func is_forest(x: float, z: float) -> bool:
	return _forest.get_noise_2d(x, z) > 0.12


## Ground color for terrain vertices and the map.
func ground_color(x: float, z: float, h: float, slope: float) -> Color:
	if _rect_distance(Vector2(x, z), city_rect) <= 0.0:
		return Color("6b6b66")
	var to_road := road_distance(x, z)
	if to_road < RoadNetwork.HALF_WIDTH:
		return Color("4a4a48")
	if to_road < RoadNetwork.HALF_WIDTH + RoadNetwork.SHOULDER + 1.0:
		return Color("8c8270")  # gravel shoulder
	if h < sea_level - 0.4:
		return Color("b49e74").darkened(clampf((sea_level - h) / 30.0, 0.0, 0.6))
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


## What grows here: "" (nothing), "palm", "tree", "mangrove".
func vegetation(x: float, z: float, h: float, slope: float) -> String:
	if h < sea_level + 0.2 or slope > 0.7 or h > 160.0 or _rect_distance(Vector2(x, z), city_rect) < 25.0:
		return ""
	if road_distance(x, z) < RoadNetwork.HALF_WIDTH + RoadNetwork.SHOULDER + 3.0:
		return ""
	if roads:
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


## A small top-down picture of the whole world, for the minimap and the phone map.
## World-space rectangle covered by map_image().
func map_rect() -> Rect2:
	return Rect2(origin - Vector2.ONE * size * 0.5, Vector2.ONE * size)


## How deep the "depths" picture goes (m); deeper is all the same.
const DEPTH_RANGE := 20.0

## Its "depths" meta is a second picture, of how deep the water is there: black on land,
## white DEPTH_RANGE down, and the square root in between: finest where it is shallow. It costs nothing extra here and colors the sea (core/water.gd).
func map_image(resolution: int) -> Image:
	var image := Image.create(resolution, resolution, false, Image.FORMAT_RGB8)
	var depths := PackedByteArray()
	depths.resize(resolution * resolution)
	var step := size / resolution
	var water := Color("2a6f8f")
	for iy in resolution:
		for ix in resolution:
			var x := origin.x - size * 0.5 + (ix + 0.5) * step
			var z := origin.y - size * 0.5 + (iy + 0.5) * step
			var h := height(x, z)
			var c: Color
			if h < sea_level:
				depths[iy * resolution + ix] = int(sqrt(minf((sea_level - h) / DEPTH_RANGE, 1.0)) * 255.0)
				c = water.darkened(clampf((sea_level - h) / 40.0, 0.0, 0.5))
			else:
				var slope := absf(height(x + step, z) - h) / step
				c = ground_color(x, z, h, slope)
				c = c.lightened(clampf(h / 600.0, 0.0, 0.3))
			image.set_pixel(ix, iy, c)
	image.set_meta("depths", Image.create_from_data(resolution, resolution, false, Image.FORMAT_L8, depths))
	if roads:
		var to_pixel := func(x: float, z: float) -> Vector2:
			return Vector2((x - origin.x + size * 0.5) / step, (z - origin.y + size * 0.5) / step)
		for edge in roads.edges:
			for p in edge["points"]:
				var q: Vector2 = to_pixel.call(p.x, p.z)
				if q.x >= 0 and q.y >= 0 and q.x < resolution and q.y < resolution:
					image.set_pixel(int(q.x), int(q.y), Color("3c3c3a"))
	return image
