extends Node3D
## Boots a region: builds the city from data, spawns items, vehicles, NPCs and the player,
## and handles save/load.
##
## Save files store only what differs from the region's starting state (a "delta"):
## removed spawns, items the player dropped, vehicle positions, the player and their stats.
## The city itself is regenerated from region data on load, so saves stay tiny.

const CityBuilder := preload("res://core/city_builder.gd")
const CityPlan := preload("res://core/city_plan.gd")
const StreetKitScript := preload("res://core/street_kit.gd")
const InputSetup := preload("res://core/input_setup.gd")
const PlayerScript := preload("res://core/player.gd")
const VehicleScript := preload("res://core/vehicle.gd")
const HelicopterScript := preload("res://core/helicopter.gd")
const PlaneScript := preload("res://core/plane.gd")
const BoatScript := preload("res://core/boat.gd")
const SubmarineScript := preload("res://core/submarine.gd")
const WorldItemScript := preload("res://core/world_item.gd")
const PersonScript := preload("res://core/person.gd")
const WantedScript := preload("res://core/wanted.gd")
const PropScript := preload("res://core/prop.gd")
const CameraRigScript := preload("res://core/camera_rig.gd")
const HudScript := preload("res://core/hud.gd")
const DayNightScript := preload("res://core/day_night.gd")
const WeatherScript := preload("res://core/weather.gd")
const SkyScript := preload("res://core/sky.gd")
const TrafficScript := preload("res://core/traffic.gd")
const MinimapScript := preload("res://core/minimap.gd")
const JobsScript := preload("res://core/jobs.gd")
const TouchControlsScript := preload("res://core/touch_controls.gd")
const TaxiFaresScript := preload("res://core/taxi_fares.gd")
const PhoneScript := preload("res://core/phone.gd")
const RouteScript := preload("res://core/route.gd")
const WorldGen := preload("res://core/world_gen.gd")
const TerrainScript := preload("res://core/terrain.gd")
const Trunks := preload("res://core/trunks.gd")
const RoadsideScript := preload("res://core/roadside.gd")
const RoadMeshScript := preload("res://core/road_mesh.gd")
const SettlementBuilder := preload("res://core/settlement_builder.gd")
const HighwayTrafficScript := preload("res://core/highway_traffic.gd")
const BridgeBuilder := preload("res://core/bridge_builder.gd")
const GasStationsScript := preload("res://core/gas_stations.gd")
const PierBuilder := preload("res://core/pier_builder.gd")
const QualityScript := preload("res://core/quality.gd")
const Screen := preload("res://core/screen.gd")
const SunShade := preload("res://core/sun_shade.gd")
const WaterScript := preload("res://core/water.gd")
const Ways := preload("res://core/ways.gd")
const Lanes := preload("res://core/lanes.gd")
const HomeScript := preload("res://core/home.gd")
const HouseScript := preload("res://core/house.gd")
const Systems := preload("res://core/systems.gd")
const Settings := preload("res://core/settings.gd")
const Plates := preload("res://core/plates.gd")

const DEFAULT_REGION := "bayport"
const RESPAWN_SECONDS := 45.0
## What lies on a shop's counter to be bought is drawn no further off than this (m): from the
## street it is a dot (and beside it stands nothing: core/room.gd as seen from there).
const TILL_SEEN := 11.0

var region: Dictionary = {}
var player: CharacterBody3D
var camera_rig: Node3D
var hud: CanvasLayer
var dynamic_root: Node3D
var npc_root: Node3D
var clerk_root: Node3D  # (after the people of the street: they come and go with the shops' hours)
var wanted: Node
## Police station, hospital: {role, name, pos, yaw} (see CityBuilder landmarks).
var landmarks: Array = []
var city_parks: Array = []
var _cop_rng := RandomNumberGenerator.new()
var day_night: Node
var weather: Node3D
var traffic: Node3D
var minimap: Control
var jobs: Node
var touch: Control
## How much is drawn (core/quality.gd).
var quality: Node
var taxi_fares: Node
## The way to where you are going (core/route.gd): your waypoint, a job's or a fare's goal.
var route: Node
## Walk-in shops (see CityBuilder): {shop, item, hours, counter, clerk, way, block, door, yaw}.
var shop_counters: Array = []
var _doors: Dictionary = {}  # shop name -> door StaticBody3D (shut outside opening hours)
var _clerks: Dictionary = {}  # shop name -> the person behind its till (there while it is open)
var phone: Control
var world_gen: RefCounted
## Where someone on foot can go (core/ways.gd): streets, roads between towns, bridges, pier.
var ways_on_foot: RefCounted
## Where wheels go (core/lanes.gd): the lanes of the streets and of the roads between towns.
var lanes: RefCounted
var terrain: Node3D
## Towns and villages outside the city (null without a world).
var settlements: Node3D
var roadside: Node3D
## Cars on the roads between towns (null without a world).
var highway: Node3D
## Bridges where roads cross water (null if none).
var bridges: Node3D
## Gas stations beside the roads (null without a world).
var gas_stations: Node3D
## The pier off the city's sea side (null if the city has no coast).
var pier: Node3D
var water: MeshInstance3D
var city_cfg: Dictionary = {}
## The city's streets and houses. One laid out by a plan comes and goes around you, block by
## block (core/city_stream.gd).
var city: Node3D
## The player's home (core/home.gd: its shutter and lights), null where the region gives
## them none. Its bed and wardrobe are items ("home:bed", "home:wardrobe").
var home: Node3D
## Someone else's homes (core/house.gd: a locked front door, maybe an alarm), one in each
## block the region's "houses" names. What is worth taking in each is an item
## ("<key>:stash"), and once taken it stays gone (saved).
var houses: Array[Node3D] = []
## What the game is made of beyond this file, by name (core/systems.gd).
var systems: Dictionary = {}
var _taken_counter := 0

var _sun: DirectionalLight3D
var _environment: Environment
var _dynamic_counter := 0
var _respawn_queue: Array[Dictionary] = []  # {key, spawn, time}
## What has been laid out (`laid_out`) for as long as nobody has played in it (core/menu.gd: the title a
## start opens with), and then nothing.
var untouched := PackedInt64Array()


func _ready() -> void:
	add_to_group("world_root")
	InputSetup.ensure_actions()
	Settings.apply()
	_apply_device_profile()

	GameState.region_id = _choose_region()
	region = GameState.region()
	if region.is_empty():
		push_error("No region found in res://content/regions")
		return

	city_cfg = region.get("city", {}).duplicate()
	if region.has("world"):
		city_cfg["standalone"] = false
	CityPlan.share(region.get("city", {}), city_cfg)
	_setup_environment()
	city = CityBuilder.build(city_cfg, _spawn_points())
	add_child(city)
	shop_counters = city.get_meta("counters", [])
	landmarks = city.get_meta("landmarks", [])
	city_parks = city.get_meta("parks", [])
	_spawn_props(city.get_meta("props", []))
	_build_shop_doors()
	var home_at: Dictionary = city.get_meta("home", {})
	if not home_at.is_empty():
		home = HomeScript.new()
		home.setup(home_at["facade"], float(home_at["width"]))
		add_child(home)
	for at: Dictionary in city.get_meta("houses", []):
		var house: Node3D = HouseScript.new()
		house.setup(at["facade"], float(at["width"]), String(at["key"]), city_cfg.get("houses", {}))
		add_child(house)
		houses.append(house)
	if region.has("world"):
		_build_world()
	if lanes == null:
		lanes = Lanes.on_wheels(city_cfg, null, _driving_side())
	ways_on_foot = Ways.on_foot(city_cfg, world_gen, pier.get_meta("start") if pier else Vector3.INF, pier.get_meta("end") if pier else Vector3.INF)

	dynamic_root = Node3D.new()
	dynamic_root.name = "Dynamic"
	add_child(dynamic_root)
	npc_root = Node3D.new()
	npc_root.name = "NPCs"
	add_child(npc_root)
	clerk_root = Node3D.new()
	clerk_root.name = "Clerks"
	add_child(clerk_root)
	wanted = WantedScript.new()
	wanted.name = "Wanted"
	add_child(wanted)
	wanted.setup(self)

	camera_rig = CameraRigScript.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	if water:
		camera_rig.min_height = water.level + 0.35
	player = PlayerScript.new()
	player.name = "Player"
	player.camera_rig = camera_rig
	add_child(player)
	camera_rig.target = player

	hud = HudScript.new()
	hud.name = "HUD"
	hud.player = player
	hud.day_night = day_night
	add_child(hud)

	GameState.reset_for_region()
	spawn_region_state()
	_spawn_npcs()
	_spawn_cops()
	_place_player_at_start()
	if terrain:
		water.follow = player
		terrain.build_near_now(player.global_position)
		camera_rig.far_distance = 3000.0
	if _plan().streamed:
		quality.fit_city(city)
		city.begin(player.global_position)

	traffic = TrafficScript.new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.setup(region, lanes)
	if highway:
		traffic.beyond = highway
		highway.beyond = traffic

	minimap = MinimapScript.new()
	minimap.name = "Minimap"
	minimap.setup(self, city_cfg)
	if world_gen:
		minimap.survey(world_gen)
	hud.add_minimap(minimap)

	jobs = JobsScript.new()
	jobs.name = "Jobs"
	add_child(jobs)
	var out_of_town: Array[Dictionary] = []
	if settlements:
		out_of_town = settlements.get_meta("destinations")
	jobs.setup(self, city.get_meta("shops", [] as Array[Dictionary]), out_of_town)

	phone = PhoneScript.new()
	phone.name = "Phone"
	phone.setup(self, jobs)
	taxi_fares = TaxiFaresScript.new()
	taxi_fares.name = "TaxiFares"
	add_child(taxi_fares)
	taxi_fares.setup(self)
	route = RouteScript.new()
	route.name = "Route"
	add_child(route)
	route.setup(self)
	route.changed.connect(minimap.look_again)
	touch = TouchControlsScript.new()
	touch.name = "TouchControls"
	touch.camera_rig = camera_rig
	touch.phone = phone
	player.phone = phone
	hud.add_touch_controls(touch)
	hud.add_phone(phone)
	systems = Systems.start(self)


func _choose_region() -> String:
	# A region can be picked from the command line: godot -- --region=bangkok
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--region="):
			return arg.trim_prefix("--region=")
	if Content.regions.has(DEFAULT_REGION):
		return DEFAULT_REGION
	return String(Content.regions.keys()[0]) if Content.regions.size() > 0 else ""


## Fits the game to the device: how many frames a second, how much is drawn in each
## (core/quality.gd, once the world stands), and what of its edges to stay clear of.
func _apply_device_profile() -> void:
	Screen.pace(Screen.fastest())
	Screen.watch(get_tree())
	if OS.has_feature("web") or OS.has_feature("mobile"):
		# With fewer than 20 pictures a second (10 where it takes thirty steps: core/screen.gd) the
		# game goes slower. Were it to catch up, the steps it has to catch up with would themselves
		# cost it more pictures.
		Engine.max_physics_steps_per_frame = 3
	quality = QualityScript.new()
	quality.name = "Quality"
	add_child(quality)
	ready.connect(_fit_to_device, CONNECT_ONE_SHOT)


func _fit_to_device() -> void:
	if player == null:
		return  # (no region to play)
	quality.begin(self, _sun, _environment)
	_fit_screen()
	get_tree().root.size_changed.connect(_fit_screen)
	Screen.first_picture()


## Clear of the screen's notch and round corners. (How big text is: the hud's _fit_dots.)
func _fit_screen() -> void:
	hud.keep_clear(Screen.margins(get_tree().root))


func _setup_environment() -> void:
	var high := Materials.high_quality
	Materials.set_streets(_plan().bounds(), _driving_side(), city_cfg.get("streets", {}))
	SunShade.begin(not high)
	Plates.dress(Content.material("white", "carpaint"))
	var sky := SkyScript.new()
	var env := Environment.new()
	# The sky you see is SkyScript's own; the engine's only gives light and mirror images.
	env.background_mode = Environment.BG_COLOR
	env.sky = sky.light
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.45
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_agx_white = 2.0  # (what phones and browsers are held to: all look alike)
	env.glow_enabled = true
	env.glow_intensity = 0.45
	# Lamps and the sun on the sea spill light, a white wall in the sun does not. (The same
	# brightness for both: the low tier measures it as the screen shows it, not as light.)
	env.glow_hdr_threshold = 2.2 if high else 1.42
	env.glow_hdr_scale = 2.0 if high else 0.45  # (how far above that light spills in full)
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	# Haze: the same on every device, so far things look alike (its color is DayNight's).
	env.fog_enabled = true
	env.fog_density = 0.00035 if region.has("world") else 0.0015
	env.fog_sky_affect = 0.0
	if high:
		# "High" preset: soft contact shadows.
		env.ssao_enabled = true
		env.ssao_radius = 1.4
		env.ssao_intensity = 2.0
		# (Only while the ground is wet: core/weather.gd.)
		env.ssr_max_steps = 40
		env.ssr_fade_in = 0.2
		env.ssr_fade_out = 1.6
		env.ssr_depth_tolerance = 0.4
	_environment = env
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.directional_shadow_split_1 = 0.2
	sun.shadow_blur = 1.4  # (how far, how sharp and whether at all: core/quality.gd)
	_sun = sun
	add_child(sun)

	day_night = DayNightScript.new()
	day_night.name = "DayNight"
	add_child(day_night)
	day_night.start_date = String(region.get("start_date", day_night.start_date))
	day_night.setup(sun, sky, env)
	day_night.set_time(float(region.get("start_time", 16.5)))
	weather = WeatherScript.new()
	weather.name = "Weather"
	add_child(weather)
	weather.setup(day_night, region)
	add_child(sky)


## +1 where the region drives on the right, -1 on the left.
func _driving_side() -> float:
	return -1.0 if String(region.get("driving_side", "right")) == "left" else 1.0


## The island around the city: terrain streaming in around the player, and the sea.
func _build_world() -> void:
	world_gen = WorldGen.new(region["world"], _plan().bounds(), _plan().gates, _plan() if _plan().streamed else null)
	if _plan().streamed:
		city.ground_at = world_gen.height
	terrain = TerrainScript.new()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.setup(world_gen)
	if world_gen.roads:
		var road_mesh := RoadMeshScript.new()
		road_mesh.name = "Roads"
		add_child(road_mesh)
		road_mesh.setup(world_gen.roads)
		bridges = BridgeBuilder.build(world_gen.roads, world_gen)
		if bridges:
			add_child(bridges)
		var world_cfg: Dictionary = region["world"]
		settlements = SettlementBuilder.build(world_gen.roads, city_cfg.get("buildings", {}),
			world_cfg.get("settlements", {}).get("town_vendors", []), int(world_cfg.get("seed", 1)))
		add_child(settlements)
		var worn_ways := {}
		for id: String in world_cfg.get("yards", {}):
			if world_cfg["yards"][id].has("worn"):
				worn_ways[id] = world_cfg["yards"][id]["worn"]
		world_gen.settle(settlements.get_meta("buildings"), worn_ways)
		roadside = RoadsideScript.new()
		roadside.name = "Roadside"
		add_child(roadside)
		roadside.setup(world_gen, region)
		gas_stations = GasStationsScript.new()
		add_child(gas_stations)
		gas_stations.setup(world_gen.roads, world_gen, region)
		lanes = Lanes.on_wheels(city_cfg, world_gen.roads, _driving_side())
		highway = HighwayTrafficScript.new()
		highway.name = "HighwayTraffic"
		add_child(highway)
		highway.setup(world_gen, region, lanes)
	# A pier where the city meets the sea, with a boat moored at the end.
	for gate: Dictionary in _plan().gates:
		var out: Vector2 = gate["pos"] + gate["dir"] * 160.0
		if world_gen.land(out.x, out.y) < 0.6:
			pier = PierBuilder.build(world_gen, gate["pos"], gate["dir"])
			if pier:
				add_child(pier)
				break
	water = WaterScript.new()
	water.name = "Sea"
	add_child(water)
	water.setup(world_gen)


## Where the region places things; the city keeps poles, trees and parked scooters away.
func _spawn_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	var spawns: Dictionary = region.get("spawns", {})
	for entry in spawns.get("items", []) + spawns.get("vehicles", []):
		points.append(Content.vec3(entry.get("pos")))
	points.append(Content.vec3(spawns.get("player", {}).get("pos", [0, 0, 0])))
	return points


func _plan() -> CityPlan:
	return CityPlan.of(city_cfg)


## The district of the city a place is in: its key in the city's "districts", "" where there
## is none (out of town, or a city without districts).
func district_at(pos: Vector3) -> String:
	return _plan().district_at(pos)


## Spawn heights in region data are relative to the ground (road or raised sidewalk).
func on_ground(pos: Vector3) -> Vector3:
	return pos + Vector3(0, _plan().ground_height(pos), 0)


## The walkable surface at a spot: the ground (city curbs included), or the sea's surface.
func surface_at(x: float, z: float) -> Vector3:
	var spot := on_ground(Vector3(x, 0, z))
	if world_gen and not world_gen.in_city(x, z):
		spot.y = maxf(world_gen.height(x, z), world_gen.sea_level)
	return spot


# --- Spawning ---------------------------------------------------------------------------

## (Re)creates every item and vehicle exactly as the region defines them.
## Glass doors of the walk-in shops: shut (solid, with a CLOSED sign) outside hours.
func _build_shop_doors() -> void:
	for c in shop_counters:
		var door := StaticBody3D.new()
		door.name = "Door_%s" % String(c["shop"]).replace(" ", "")
		door.transform = c["door"]
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(StreetKitScript.SHOP_DOOR_WIDTH, 2.8, 0.15)
		shape.shape = box
		door.add_child(shape)
		var glass := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(StreetKitScript.SHOP_DOOR_WIDTH, 2.4, 0.05)
		glass.mesh = mesh
		glass.material_override = Content.material("glass", "glass")
		door.add_child(glass)
		var sign := Label3D.new()
		Content.write(sign, "shop_closed")
		sign.font_size = 48
		sign.pixel_size = 0.006
		sign.modulate = Color("e04a3a")
		sign.position = Vector3(0, 0.3, -0.06)
		sign.rotation.y = PI
		door.add_child(sign)
		add_child(door)
		_doors[c["shop"]] = door
	if day_night:
		day_night.hour_changed.connect(func(_h: int) -> void: update_shops())


## A night's sleep (a motel room, the bed at home): the clock jumps to the given hour of
## the next morning, energy and health are full again, the cars you took and left about are found and
## taken back, and the game is saved.
func sleep_until(hour: float) -> void:
	if day_night.time_of_day >= hour:
		day_night.day += 1
	day_night.set_time(hour)
	GameState.restore_energy(GameState.MAX_ENERGY)
	GameState.heal(GameState.MAX_HEALTH)
	update_shops()
	for house in houses:
		house.mend()  # (a door broken in is mended by morning)
	var taken_back := _take_cars_back()
	save_game()
	GameState.notify(Content.t("slept", [day_night.clock_text()]))
	if taken_back > 0:
		GameState.say("", Content.t("cars_taken_back_one" if taken_back == 1 else "cars_taken_back_many", [taken_back]))


## A parked car counts as moved past this (a nudge from a bump does not).
const MOVED_METRES := 2.0
const MOVED_TURN := deg_to_rad(15.0)


## While you sleep, the cars you took are found: one taken from traffic is gone, a parked
## one you moved is put back where it was parked. Not one you bought (core/car_trade.gd), nor
## one standing in your garage (that is yours now), not the one you are in, and not a wreck (the tow sees to those: see
## vehicle.gd `_tow_wreck`). Returns how many went.
func _take_cars_back() -> int:
	var count := 0
	for car in dynamic_root.get_children():
		if not car.is_in_group("vehicle") or car == player.vehicle or car.wrecked or car.sunk:
			continue
		if car.yours or car.has_meta(&"impounded") or (home and home.holds(car.global_position)):
			continue
		if String(car.key).begins_with("taken:"):
			dynamic_root.remove_child(car)
			car.queue_free()
			count += 1
		elif car.global_position.distance_to(car.home.origin) > MOVED_METRES \
				or absf(angle_difference(car.rotation.y, car.home.basis.get_euler().y)) > MOVED_TURN:
			car.global_transform = car.home
			car.speed = 0.0
			car.velocity = Vector3.ZERO
			car._lift = 0.0  # (or it lands where it was parked with the speed of its last fall)
			count += 1
	return count


## Health ran out: the player goes down where they are (core/going_down.gd), and wakes up outside
## the hospital two hours later, patched up for a fee. The police forget about them.
func wasted() -> void:
	_go_down.call_deferred()


func _go_down() -> void:
	var moment: Node = systems["going_down"]
	if not moment.on and not moment.go_down(_wake_up):
		_wake_up()


func _wake_up() -> void:
	if player.vehicle:
		player.exit_vehicle()
	var fee := mini(GameState.money, int(region.get("hospital_fee", 50)))
	GameState.try_spend(fee)
	GameState.heal(GameState.MAX_HEALTH)
	wanted.clear()
	_place_player_at("hospital")
	systems["menu"].wake_up_elsewhere()
	day_night.set_time(fmod(day_night.time_of_day + 2.0, 24.0))
	GameState.notify(Content.t("wasted", [GameState.format_money(fee)]))
	GameState.taken_out.emit("wasted")


## Arrested, by `by` where somebody in particular does it: cuffed and led off (core/going_down.gd),
## then a fine per star, an hour at the station, out the front door.
func busted(by: Node3D = null) -> void:
	_taken_by.call_deferred(by)


func _taken_by(by: Variant) -> void:
	var moment: Node = systems["going_down"]
	if wanted.stars == 0 or moment.on:
		return
	var car: Node3D = player.vehicle
	if not moment.be_taken(by if is_instance_valid(by) else null, car, _on_busted.bind(car)):
		_on_busted(car)


func _on_busted(drove: Variant) -> void:
	if wanted.stars == 0:
		return
	var car: Node3D = drove if is_instance_valid(drove) else null
	if player.vehicle:
		player.exit_vehicle()
	var fine := mini(GameState.money, wanted.stars * int(region.get("police", {}).get("fine_per_star", 100)))
	GameState.try_spend(fine)
	wanted.clear()
	_place_player_at("police_station")
	systems["menu"].wake_up_elsewhere()
	day_night.set_time(fmod(day_night.time_of_day + 1.0, 24.0))
	GameState.notify(" ".join([Content.t("busted", [GameState.format_money(fine)])] + Systems.busted(systems, car)))
	GameState.taken_out.emit("busted")


## Opens and closes the walk-in shops by the clock. An open shop has its clerk, who is
## who you buy from at its till; shut, there is nobody there.
func update_shops() -> void:
	if day_night == null:
		return
	for c in shop_counters:
		var open: bool = open_now(c["hours"]) and not (systems.has("aftermath") and systems["aftermath"].closed(c["shop"]))
		var door: StaticBody3D = _doors.get(c["shop"])
		if door:
			door.visible = not open
			door.process_mode = Node.PROCESS_MODE_DISABLED if open else Node.PROCESS_MODE_INHERIT
			(door.get_child(0) as CollisionShape3D).disabled = open
		var till := _find_by_key("shop:%s" % c["shop"])
		if till:
			till.visible = open
		var clerk: Node3D = _clerks.get(c["shop"])
		if clerk and not open:
			clerk.queue_free()
			_clerks.erase(c["shop"])
		elif open and till and clerk == null:
			clerk = _add_clerk(c)
			_clerks[c["shop"]] = clerk
		if till and open:
			till.keeper = clerk


## Whoever serves at a shop's till: the same person every day.
func _add_clerk(c: Dictionary) -> Node3D:
	var clerk: Node3D = PersonScript.new()
	clerk.setup(&"clerk", region.get("city", {}), c["block"], 0, 1, {"skin": ["skin", "skin_tan", "skin_dark"][hash(c["shop"]) % 3]})
	clerk_root.add_child(clerk)
	clerk.set_meta(&"room", c["shop"])
	clerk.post(c["way"], c["yaw"])
	return clerk


## Is what has these hours open now? In a great storm whatever ever shuts is shut.
func open_now(hours: Array) -> bool:
	return shop_open(hours, day_night.time_of_day) and (float(hours[1]) - float(hours[0]) >= 24.0 or weather == null or not weather.shuts())


static func shop_open(hours: Array, hour: float) -> bool:
	var o := float(hours[0])
	var c := float(hours[1])
	if c - o >= 24.0:
		return true
	if o < c:
		return hour >= o and hour < c
	return hour >= o or hour < c  # open past midnight


func spawn_region_state() -> void:
	for child in dynamic_root.get_children():
		dynamic_root.remove_child(child)
		child.queue_free()
	_respawn_queue.clear()
	_dynamic_counter = 0
	_taken_counter = 0
	for shop: String in _clerks:
		_clerks[shop].queue_free()
	_clerks.clear()
	var spawns: Dictionary = region.get("spawns", {})
	var item_spawns: Array = spawns.get("items", [])
	for entry: Dictionary in item_spawns:
		_spawn_from_entry(entry)
	var vehicle_spawns: Array = spawns.get("vehicles", [])
	for entry: Dictionary in vehicle_spawns:
		spawn_vehicle(String(entry.get("vehicle", "")), on_ground(Content.vec3(entry.get("pos"))), deg_to_rad(float(entry.get("rot", 0))), spawn_key(entry))
	for c in shop_counters:
		if String(c["item"]) == "":
			continue
		var till := spawn_item(c["item"], c["counter"], "shop:%s" % c["shop"], c["yaw"])
		till.set_meta("hours", c["hours"])
		till.set_meta(&"room", c["shop"])
		till._model.seen_within(TILL_SEEN)
	update_shops()
	if home:
		# The bed and the wardrobe, where the home's layout puts them.
		var layout: Dictionary = StreetKitScript.home_layout(home.width)
		var furniture: Dictionary = city_cfg.get("home", {})
		for part in ["bed", "wardrobe"]:
			var spot: Transform3D = layout[part]
			spawn_item(String(furniture.get(part, "")), home.transform * spot.origin, "home:%s" % part,
				home.transform.basis.get_euler().y + spot.basis.get_euler().y)
	var stash := String(city_cfg.get("houses", {}).get("stash", ""))
	for house in houses:
		house.mend()
		if stash != "":
			spawn_item(stash, house.stash_position(), "%s:stash" % house.key, house.rotation.y)
	if pier:
		var mooring: Dictionary = pier.get_meta("mooring")
		spawn_vehicle("base.boat", mooring["pos"], mooring["yaw"], "vehicle:boat")
	if settlements:
		for spot in settlements.get_meta("vendor_spots"):
			spawn_item(spot["item"], spot["pos"], spot["key"], deg_to_rad(spot["yaw"]))
	Systems.populate(systems)


## Every thing and vehicle there is, by the number the engine knows it by.
func laid_out() -> PackedInt64Array:
	var out := PackedInt64Array()
	for child in dynamic_root.get_children():
		out.append(child.get_instance_id())
	return out


## Has nobody played in what was laid out, and has the town's traffic, which goes on under the title,
## left it as it was? Then it need not be laid out again.
func _is_as_laid_out() -> bool:
	if untouched.is_empty() or untouched != laid_out() or not _respawn_queue.is_empty():
		return false
	for child in dynamic_root.get_children():
		if child.is_in_group("vehicle") and not String(child.key).begins_with("own:"):
			var off: Vector3 = child.global_position - child.home.origin
			if Vector2(off.x, off.z).length() > 0.05 or child.health < 100.0:
				return false
	return true


## (Those who can be played go about in their cars, whoever plays: core/leads.gd.)
func _put_back_own_cars() -> void:
	for child in dynamic_root.get_children():
		if String(child.key).begins_with("own:"):
			dynamic_root.remove_child(child)
			child.queue_free()
	systems["leads"].populate()


## What something in a region's "spawns" is known by in a save: the "key" it is given
## there, or what it is and where it stands. (Not its place in the list: that is another
## one as soon as a line is put in above it.)
static func spawn_key(entry: Dictionary) -> String:
	var pos := Content.vec3(entry.get("pos"))
	var is_item := entry.has("item")
	return String(entry.get("key", ("spawn:" if is_item else "vehicle:") + "%s@%.1f,%.1f" % [entry.get("item" if is_item else "vehicle", ""), pos.x, pos.z]))


func _spawn_from_entry(entry: Dictionary) -> Node3D:
	var node := spawn_item(String(entry.get("item", "")), on_ground(Content.vec3(entry.get("pos"))), spawn_key(entry), deg_to_rad(float(entry.get("rot", 0))))
	if node:
		node.respawn = bool(entry.get("respawn", false))
		node.spawn_data = entry
	return node


func spawn_item(item_id: String, pos: Vector3, key: String, rot_y := 0.0) -> Node3D:
	var def: Dictionary = Content.items.get(item_id, {})
	if def.is_empty():
		push_warning("Unknown item '%s'" % item_id)
		return null
	var node: Node3D = WorldItemScript.new()
	node.setup(item_id, def, key)
	node.position = pos
	node.rotation.y = rot_y
	dynamic_root.add_child(node)
	return node


func spawn_dropped_item(item_id: String, pos: Vector3, rot_y := 0.0) -> Node3D:
	_dynamic_counter += 1
	return spawn_item(item_id, pos, "dyn:%d" % _dynamic_counter, rot_y)


## A car the player took from traffic. It is kept in save files like region vehicles.
func spawn_taken_vehicle(vehicle_id: String, pos: Vector3, rot_y: float, paint := "", plate := "") -> Node3D:
	_taken_counter += 1
	return spawn_vehicle(vehicle_id, pos, rot_y, "taken:%d" % _taken_counter, paint, plate)


func spawn_vehicle(vehicle_id: String, pos: Vector3, rot_y: float, key: String, paint := "", plate := "") -> Node3D:
	var def: Dictionary = Content.vehicles.get(vehicle_id, {})
	if def.is_empty():
		push_warning("Unknown vehicle '%s'" % vehicle_id)
		return null
	var node: CharacterBody3D = (PlaneScript if def.has("plane") else HelicopterScript if def.get("air", false) else SubmarineScript if def.has("submarine")
			else BoatScript if def.get("water", false) else VehicleScript).new()
	node.paint = paint
	node.plate = plate
	node.setup(vehicle_id, def, key)
	node.position = pos
	node.rotation.y = rot_y
	dynamic_root.add_child(node)
	return node


## A car that was someone's part of the scenery (a roadblock's) and is the player's now: kept
## and saved like one taken from traffic.
func adopt_vehicle(car: Node3D) -> void:
	_taken_counter += 1
	car.key = "taken:%d" % _taken_counter
	car.reparent(dynamic_root)
	car.home = car.global_transform


## Called when the player picks something up.
func remove_item(node: Node3D) -> void:
	if node.respawn:
		_respawn_queue.append({"key": node.key, "spawn": node.spawn_data, "time": RESPAWN_SECONDS})
	dynamic_root.remove_child(node)
	node.queue_free()


func _process(delta: float) -> void:
	for i in range(_respawn_queue.size() - 1, -1, -1):
		var entry := _respawn_queue[i]
		entry["time"] = float(entry["time"]) - delta
		if entry["time"] <= 0.0:
			_respawn_queue.remove_at(i)
			if _find_by_key(entry["key"]) == null:
				_spawn_from_entry(entry["spawn"])


func _find_by_key(key: String) -> Node3D:
	for child in dynamic_root.get_children():
		if String(child.get("key")) == key:
			return child
	return null


## Everyone a small city has, there from the start. (In one that comes and goes around you, so
## do they: core/population.gd.)
func _spawn_npcs() -> void:
	if _plan().streamed:
		return
	var cfg: Dictionary = region.get("city", {})
	var blocks_x := int(cfg.get("blocks_x", 3))
	var blocks_z := int(cfg.get("blocks_z", 3))
	var walk := float(cfg.get("sidewalk_width", 3.0))
	var colors: Array = region.get("npc_colors", ["blue"])
	var skins: Array = region.get("npc_skins", ["skin"])
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 1)) + 7
	for n in int(region.get("npc_count", 20)):
		# (The dice in the order they have always been thrown: the same people in the
		# same places.)
		var npc: Node3D = PersonScript.new()
		var at := Vector2i(rng.randi_range(0, blocks_x - 1), rng.randi_range(0, blocks_z - 1))
		var lane := rng.randf_range(0.9, walk - 0.6)
		var corner := rng.randi_range(0, 3)
		var pace := rng.randf_range(1.1, 1.8)
		var shirt := String(colors[rng.randi() % colors.size()])
		var way := 1 if rng.randf() < 0.5 else -1
		var skin := String(skins[rng.randi() % skins.size()])
		npc.setup(&"pedestrian", cfg, at, corner, way, {"lane": lane, "speed": pace, "shirt": shirt, "skin": skin, "hijab": rng.randf() < 0.25, "wardrobe": region.get("npc_wardrobe", "street")})
		npc_root.add_child(npc)


## Bins and sign posts a car can knock over.
func _spawn_props(spots: Array) -> void:
	var holder := Node3D.new()
	holder.name = "Props"
	add_child(holder)
	for spot in spots:
		var prop: RigidBody3D = PropScript.new()
		prop.setup(String(spot["kind"]), spot["pos"], deg_to_rad(float(spot["yaw"])))
		holder.add_child(prop)


func _spawn_cops() -> void:
	var cfg: Dictionary = region.get("city", {})
	_cop_rng.seed = int(cfg.get("seed", 1)) + 11
	if _plan().streamed:
		return
	for n in int(region.get("police", {}).get("foot_patrol", 0)):
		_add_cop(Vector2i(_cop_rng.randi_range(0, int(cfg.get("blocks_x", 3)) - 1), _cop_rng.randi_range(0, int(cfg.get("blocks_z", 3)) - 1)), false)


func _add_cop(block: Vector2i, backup: bool, role := &"officer", corner := -1) -> Node3D:
	var skins: Array = region.get("npc_skins", ["skin"])
	var cop: Node3D = PersonScript.new()
	if corner < 0:
		corner = _cop_rng.randi_range(0, 3)
	var way := 1 if _cop_rng.randf() < 0.5 else -1
	cop.setup(role, region.get("city", {}), block, corner, way, {"skin": String(skins[_cop_rng.randi() % skins.size()])})
	cop.backup = backup
	npc_root.add_child(cop)
	return cop


## The driver of a car the player takes, put out on the road at their door (`spot`: the
## car's place; the door on the side away from the kerb they drive by, any side of a
## scooter), at the height of what is under them there (a road, a bridge's deck, the
## ground; over water, the car's). Not one of the people who live here: once nobody
## can see them they are gone (`backup`), however far from town. An officer comes
## after whoever went for their car; a driver who hits back comes at them; anyone
## else runs from them (along the side of the block they are beside; out of town,
## towards it as far as there is ground), and then walks on. `rear`: how far behind
## the car's middle its back end is. Someone who runs to the far side of it goes round
## the back first, not through it (nobody walks through a car; 0: nothing to go round).
## `half_wide`: how far its side is from its middle.
func put_out(driver: Dictionary, spot: Transform3D, from: Node3D, rear := 0.0, half_wide := 0.9) -> Node3D:
	var out := maxf(0.9, half_wide) + 0.5
	var door: Vector3 = Trunks.beside(spot.origin - spot.basis.x * out * _driving_side())
	if driver["role"] == &"officer":
		return spawn_cop_at(door)  # (as anyone sent for a chase: out of `_cop_rng`)
	var someone: Node3D = PersonScript.new()
	someone.setup(driver["role"], region.get("city", {}), Vector2i.ZERO, 0, 1, driver["look"])
	someone.backup = true
	someone.fighter = driver["fighter"]
	npc_root.add_child(someone)
	var ground: float = someone._footing(door)
	someone.global_position = Vector3(door.x, door.y if is_nan(ground) else ground, door.z)
	someone._back_to_walking()
	someone.confront(from)
	var across := spot.basis.x.normalized() * out * _driving_side()
	var behind := spot.basis.z.normalized() * (rear + 0.8)
	if rear > 0.0 and someone.state == "flee" and (someone._ring[someone._index] - spot.origin).dot(across) > 0.0:
		var round_back: Array[Vector3] = [door + behind, spot.origin + behind + across]
		someone.round_first(round_back)
	return someone


## Backup on foot, arriving from a block corner a couple of blocks from where the player was
## last seen, out of the camera's view.
func spawn_backup_cop(near: Vector3) -> Node3D:
	var cfg: Dictionary = region.get("city", {})
	var cell := float(cfg.get("block_size", 40.0)) + float(cfg.get("road_width", 12.0))
	var camera := get_viewport().get_camera_3d()
	var plan := _plan()
	var around: Array = []
	if plan.streamed:
		# (Not from the far end of a big city: they would never get there.)
		around = plan.blocks_near(Vector2(near.x, near.z), cell * 2.5)
		if around.is_empty():
			around = [plan.nearest_block(Vector2(near.x, near.z))]
	for attempt in 8:
		var block := Vector2i(_cop_rng.randi_range(0, int(cfg.get("blocks_x", 3)) - 1), _cop_rng.randi_range(0, int(cfg.get("blocks_z", 3)) - 1)) \
				if around.is_empty() else around[_cop_rng.randi() % around.size()] as Vector2i
		var corner := _cop_rng.randi_range(0, 3)
		var spot := plan.ring(block, PersonScript.ROLES[&"officer"]["look"]["lane"])[corner]
		var hidden := camera == null or not camera.is_position_in_frustum(spot + Vector3.UP) or camera.global_position.distance_to(spot) > 70.0
		if hidden and spot.distance_to(near) > cell * 0.8:
			return _add_cop(block, true, &"officer", corner)
	return null


## Officers getting out of a patrol car (a tactical team, out of a van): backup that heads
## home when the chase is over.
func spawn_cop_at(pos: Vector3, role := &"officer") -> Node3D:
	var cop: Node3D = _add_cop(_plan().nearest_block(Vector2(pos.x, pos.z)), true, role)
	pos = Trunks.beside(pos)
	# (On the ground there: out of town a road can be metres above the city's streets.)
	var ground: float = cop._footing(pos)
	cop.global_position = Vector3(pos.x, pos.y if is_nan(ground) else ground, pos.z)
	cop.go("chase")
	return cop


func landmark(role: String) -> Dictionary:
	for l in landmarks:
		if l["role"] == role:
			return l
	return {}


## Moves the player to a landmark's front step (or the region start if there is none).
func _place_player_at(role: String) -> void:
	var spot := landmark(role)
	player.get_up()  # (busted or wasted mid-tumble: you don't arrive lying down)
	player.velocity = Vector3.ZERO
	if spot.is_empty():
		_place_player_at_start()
		return
	player.global_position = spot["pos"] + Vector3.UP * 0.2
	player.velocity = Vector3.ZERO
	var outward: float = spot["yaw"]
	player.set_facing(outward)
	camera_rig.yaw = outward
	camera_rig.snap_to_target()


func _place_player_at_start() -> void:
	var start: Dictionary = region.get("spawns", {}).get("player", {})
	player.global_position = on_ground(Content.vec3(start.get("pos", [0, 0, 0])))
	var angle := deg_to_rad(float(start.get("rot", 0)))
	player.set_facing(angle)
	camera_rig.yaw = angle
	camera_rig.snap_to_target()


# --- Save / load ------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("phone") and phone:
		phone.toggle()
	elif event.is_action_pressed("save_game"):
		save_game()
	elif event.is_action_pressed("load_game"):
		load_game()


func build_save_data() -> Dictionary:
	var removed: Array[String] = []
	for entry: Dictionary in region.get("spawns", {}).get("items", []):
		# Respawning spawns (like parcel boxes) come back by themselves, so skip them.
		if not bool(entry.get("respawn", false)) and _find_by_key(spawn_key(entry)) == null:
			removed.append(spawn_key(entry))
	# What was taken from someone else's home stays gone.
	if String(city_cfg.get("houses", {}).get("stash", "")) != "":
		for house in houses:
			if _find_by_key("%s:stash" % house.key) == null:
				removed.append("%s:stash" % house.key)
	var added: Array[Dictionary] = []
	var vehicle_states: Dictionary = {}
	for child in dynamic_root.get_children():
		if child == jobs.parcel_node():
			continue  # saved with the job
		if child.is_in_group("world_item") and String(child.key).begins_with("dyn:"):
			added.append({"item": child.item_id, "pos": _vec_to_array(child.position), "rot": rad_to_deg(child.rotation.y)})
		elif child.is_in_group("vehicle"):
			var state := {"pos": _vec_to_array(child.global_position), "rot": rad_to_deg(child.rotation.y)}
			if child.fuel_capacity > 0.0:
				state["fuel"] = snappedf(child.fuel, 0.1)
			if child.health < 100.0:
				state["health"] = snappedf(child.health, 0.1)
			if child.sunk:
				state["sunk"] = true
			if child.security.window_broken:
				state["window_broken"] = true
			var parts: Dictionary = child.state_to_dict()  # (what is broken on it, and what a workshop fitted)
			if not parts.is_empty():
				state["parts"] = parts
			if child.has_meta(&"plated"):
				state["plated"] = true  # (nobody's record has this one: core/wanted.gd)
			if String(child.key).begins_with("taken:"):
				state["vehicle"] = child.vehicle_id
				state["paint"] = child.paint
				state["plate"] = child.plate
			vehicle_states[child.key] = state
	var you := {"pos": _vec_to_array(player.global_position), "rot": rad_to_deg(player.facing())}
	if player.vehicle:
		you["in"] = player.vehicle.key
	return {
		"version": GameState.SaveFile.VERSION,
		"region": GameState.region_id,
		"saved_at": Time.get_datetime_string_from_system(true),
		"player": you,
		"stats": GameState.stats_to_dict(),
		"time_of_day": snappedf(day_night.time_of_day, 0.01),
		"day": day_night.day,
		"world": {"removed": removed, "added": added, "vehicles": vehicle_states},
		"job": jobs.to_dict(),
		"wanted": wanted.save(),
		"systems": Systems.save(systems),
		"waypoint": _vec_to_array(route.waypoint) if route.waypoint != Vector3.INF else [],
	}


func save_game() -> bool:
	var ok := GameState.write_save(build_save_data())
	GameState.notify(Content.t("saved" if ok else "save_failed"))
	return ok


func load_game() -> bool:
	var data := GameState.read_save()
	if data.is_empty():
		GameState.notify(Content.t("no_save"))
		return false
	if String(data["region"]) != GameState.region_id:
		push_warning("Save belongs to region '%s'" % data["region"])
	apply(data)
	GameState.notify(Content.t("loaded"))
	return true


## The world and the player as a save has them; as the region starts out where it says
## nothing, so {} is a new game.
func apply(data: Dictionary) -> void:
	var as_laid_out := _is_as_laid_out()
	if player.vehicle:
		player.exit_vehicle()
	player.get_up()
	systems["leads"].begin(data.get("systems", {}).get("leads", {}))  # (who you are, before what you have)

	if as_laid_out:
		_put_back_own_cars()
	else:
		spawn_region_state()
	untouched.clear()
	var world: Dictionary = data.get("world", {})
	for gone in world.get("removed", []):
		var node := _find_by_key(String(gone))
		if node:
			dynamic_root.remove_child(node)
			node.queue_free()
	for entry in world.get("added", []):
		spawn_dropped_item(String(entry.get("item", "")), Content.vec3(entry.get("pos")), deg_to_rad(float(entry.get("rot", 0))))
	var vehicle_states: Dictionary = world.get("vehicles", {})
	var player_data: Dictionary = data.get("player", {})
	var yours: Node3D = null  # (the one you were in)
	for vehicle_key in vehicle_states:
		var state: Dictionary = vehicle_states[vehicle_key]
		if String(vehicle_key).begins_with("taken:"):
			var taken := spawn_taken_vehicle(String(state.get("vehicle", "")), Content.vec3(state.get("pos")), deg_to_rad(float(state.get("rot", 0))), String(state.get("paint", "")), String(state.get("plate", "")))
			if taken and state.has("fuel"):
				taken.fuel = float(state["fuel"])
			if taken and state.has("health"):
				taken.set_condition(float(state["health"]))
			if taken and state.has("sunk"):
				taken.set_sunk(true)
			if taken and state.has("window_broken"):
				taken.security.set_window(true)
			if taken:
				taken.state_from_dict(state.get("parts", {}))
			if taken and state.has("plated"):
				taken.set_meta(&"plated", true)
			if vehicle_key == player_data.get("in", ""):
				yours = taken
			continue
		var vehicle := _find_by_key(String(vehicle_key))
		if vehicle and state.has("fuel"):
			vehicle.fuel = float(state["fuel"])
		if vehicle:
			vehicle.set_condition(float(state.get("health", 100.0)))
			vehicle.set_sunk(bool(state.get("sunk", false)))
			vehicle.security.set_window(bool(state.get("window_broken", false)))
			vehicle.state_from_dict(state.get("parts", {}))
		if vehicle:
			vehicle.global_position = Content.vec3(state.get("pos"))
			vehicle.rotation.y = deg_to_rad(float(state.get("rot", 0)))
			if vehicle_key == player_data.get("in", ""):
				yours = vehicle

	GameState.reset_for_region()
	if player_data.is_empty():
		_place_player_at_start()
	else:
		player.global_position = Content.vec3(player_data["pos"])
		player.set_facing(deg_to_rad(float(player_data.get("rot", 0))))
	player.velocity = Vector3.ZERO
	if yours:
		player.enter_vehicle(yours)
		if yours.has_method("carry_on"):
			yours.carry_on()
	camera_rig.yaw = yours.rotation.y if yours else player.facing()
	camera_rig.snap_to_target()
	GameState.stats_from_dict(data.get("stats", {}))
	jobs.restore(data.get("job", {}))
	var marked: Array = data.get("waypoint", [])
	route.mark(Content.vec3(marked) if marked.size() == 3 else Vector3.INF)
	day_night.day = int(data.get("day", 0))
	day_night.set_time(float(data.get("time_of_day", region.get("start_time", 16.5))))
	update_shops()
	weather.settle()
	wanted.restore(data.get("wanted", {}))
	Systems.restore(systems, data.get("systems", {}))


static func _vec_to_array(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]
