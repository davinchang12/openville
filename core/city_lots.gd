extends RefCounted
## What stands on every block of a city laid out by a "plan" (core/city_plan.gd): worked out
## once, for the whole city, from the region's data and each block's own dice, before
## anything of it is built. So the jobs, the maps and the homes know every address while the
## buildings themselves come and go around you (core/city_stream.gd).
##
## A block is a Dictionary:
##   at, number, district, mode, shore, quad (its corners at the kerb), inner (inside the
##   pavement), lots (see core/city_buildings.gd), grounds ([corners, color, "foliage" or
##   "paint", and over how many others it lies, where that is not all before it]), trees ([place, which way it leans]), lamps ([place, toward]), props ([{kind,
##   pos, yaw}]), scooters ([place, yaw]), pieces ([{what, at, ...}], what core/city_block.gd
##   makes besides).
##
## The region's "city" says it with "districts": {id: {name, buildings (over the city's own),
## blocks (how often each MODE), row (how often each kind stands in a row of shops),
## seafront (the same for a row that looks at the sea), core (what is inside the rows),
## tall [low, high]}}, "names" ({kind: [names]}, "others": see _one_of_each) and "places": {"x,z": {blocks, row, shops:
## {"side,slot": name}}}.

const CityPlan := preload("res://core/city_plan.gd")
const StreetKit := preload("res://core/street_kit.gd")
const Shophouse := preload("res://core/shophouse.gd")
const Tower := preload("res://core/tower.gd")
const Buildings := preload("res://core/city_buildings.gd")
const Villas := preload("res://core/villas.gd")
const Yards := preload("res://core/yards.gd")

const GROUND := CityPlan.CURB_HEIGHT
const DEPTH := Shophouse.DEPTH
## About how wide a shophouse is.
const FRONT := 5.6
## What else can stand in a row: how many shophouses wide it is, how many floors, how high one is.
const IN_ROW := {
	"hotel": {"slots": 3, "floors": [5, 9], "floor": 3.3},
	"office": {"slots": 3, "floors": [4, 8], "floor": 3.7},
	"club": {"slots": 2, "floors": [2, 3], "floor": 3.6},
	"workshop": {"slots": 3, "floors": [1, 2], "floor": 3.6},
	"showroom": {"slots": 3, "floors": [2, 2], "floor": 3.2},
	"bay": {"slots": 2, "floors": [2, 2], "floor": 3.6},
}
const MODES := {"rows": "_rows", "podium": "_podium", "offices": "_offices", "villas": "_villas", "sheds": "_sheds", "yard": "_yard",
	"slabs": "_slabs", "park": "_park", "plaza": "_plaza", "square": "_square", "works": "_works", "wheel": "_wheel", "field": "_field"}
## Of what stands on the pavement: what nobody parks in front of, and how far round it (m).
const OFF_THINGS := {"hydrant": 5.0, "shelter": 8.0}
## Which way a side of a block looks: north, east, south, west.
const OUT := [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]

const GRASS := Color("6f9a4c")
const GRAVEL := Color("d9c7a0")
## Ground under trees, a lawn that is let grow, and one that is mown for games.
const PLANTED := Color("43682f")
const MEADOW := Color("7d9247")
const MOWN := Color("5a8a3c")
const PLAZA := Color("d9d0c0")
const YARD := Color("8b8983")
const DECK := Color("a98560")
const VERGE := Color("7d9a55")

var plan: CityPlan
var cfg: Dictionary
var blocks := {}  # Vector2i -> block
var by_number: Array[Dictionary] = []
# What the rest of the game wants to know of the city (the metas of the "City" node).
var shops: Array[Dictionary] = []
var counters: Array[Dictionary] = []
var landmarks: Array[Dictionary] = []
var halls: Array[Dictionary] = []
var houses: Array[Dictionary] = []
var home := {}
## Parks and squares: a box inside each.
var parks: Array[Rect2] = []
var _avoid: Array[Vector3] = []
var _styles := {}
var _names := {}  # what kind of name -> how many of them are taken
var _walk_in := {}
## Rooms one can walk into that a file furnishes (core/rooms.gd): {id, name, room, facade,
## width, depth, block}, and "counter" for a shop's (see shop_room).
var rooms: Array[Dictionary] = []
var _rooms := {}  # name over the door -> the room's file
var _placed := {}
var _dice := RandomNumberGenerator.new()
var _district_middles := {}


func _init(p_cfg: Dictionary, avoid: Array[Vector3] = []) -> void:
	cfg = p_cfg
	plan = CityPlan.of(cfg)
	_avoid = avoid  # (the last of them: where the player starts)
	for shop: String in cfg.get("shops", {}):
		if cfg["shops"][shop].get("walk_in", false):
			_walk_in[shop] = true
	_rooms = cfg.get("rooms", {})
	var places: Dictionary = cfg.get("places", {})
	for key: String in places:
		var at := key.split(",")
		_placed[Vector2i(int(at[0]), int(at[1]))] = places[key]
	var start := _avoid[-1] if not _avoid.is_empty() else Vector3.ZERO
	var by_block: Array[Array] = []  # [how far the block is, its shops as they stand in their rows]
	for at in plan.blocks:
		shops = []
		_lay(at)
		by_block.append([plan.middle(at).distance_squared_to(Vector2(start.x, start.z)), shops])
	# (The nearest block first: of two shops with one name, the first is the one near where
	# the game starts. Next door in the list is still next door in the street.)
	by_block.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	shops = []
	for one in by_block:
		shops.append_array(one[1])
	_one_of_each()


## There is one LAUNDROMAT, the one people mean when they say so: the others of a trade have
## names of their own (the region's "city.names.others": {name: [names]}).
func _one_of_each() -> void:
	var others: Dictionary = cfg.get("names", {}).get("others", {})
	var seen := {}
	for shop in shops:
		var name: String = shop["name"]
		var lot: Dictionary = shop["lot"]
		shop.erase("lot")
		if others.has(name):
			var again: int = seen.get(name, 0)
			seen[name] = again + 1
			if again > 0:
				shop["name"] = String(others[name][again % others[name].size()])
				lot["name"] = shop["name"]
				lot["trade"] = name  # (and still the same goods in its window)
	for room in rooms:
		room["name"] = room["lot"]["name"]
		room.erase("lot")


## Is a place inside a building (or in the garden of a villa, among containers: anywhere that
## is not the pavement, a street or open ground)? The shops you can walk into are not one.
func inside_building(at: Vector3) -> bool:
	var block := plan.block_at(Vector2(at.x, at.z))
	if not blocks.has(block):
		return false
	for lot: Dictionary in blocks[block]["lots"]:
		if lot.get("walk_in", false) or lot.has("room"):
			continue
		var local: Vector3 = (lot["at"] as Transform3D).affine_inverse() * at
		var front := -float(lot["d"]) * 0.5 if lot["kind"] in ["spire", "wheel"] else 0.0
		if absf(local.x) < float(lot["w"]) * 0.5 + 0.3 and local.z > front - 0.4 and local.z < front + float(lot["d"]) + 0.3:
			return true
	return false


## Where no car may be left along the kerbs: [where, how far round it (m, to the middle of the
## car)]. Before the drives of the villas, the doors lorries go in at and garages, and beside
## the hydrants.
func kept_clear() -> Array:
	var out := []
	for b in by_number:
		for prop: Dictionary in b["props"]:
			if OFF_THINGS.has(prop["kind"]):
				out.append([prop["pos"], OFF_THINGS[prop["kind"]]])
		for lot: Dictionary in b["lots"]:
			var at: Transform3D = lot["at"]
			var out_at := func(x: float) -> Vector3: return at * Vector3(x, 0, -plan.walk)
			match String(lot["kind"]):
				"villa":
					var made := Villas.house(lot)
					out.append([out_at.call(made["gate"]), made["gate_wide"] * 0.5 + 3.4])
				"warehouse":
					var made := Yards.shed(lot)
					for k: int in made["doors"].size():
						if k != made["office"]:
							out.append([out_at.call(made["doors"][k]), 5.4])
				"workshop":
					out.append([out_at.call(0.0), 7.5])
				"containers":
					if lot.get("street", false):
						out.append([out_at.call(0.0), 7.5])
				"bay":
					out.append([out_at.call(Buildings.bay_middle(lot).x), 6.0])
			if lot.has("lived_in"):
				out.append([out_at.call(0.0), 5.4])
	return out


## The city's "buildings" with what a district has instead.
func style_of(district: String) -> Dictionary:
	if not _styles.has(district):
		var style: Dictionary = cfg.get("buildings", {}).merged(_district(district).get("buildings", {}), true)
		style["shop_names"] = (style.get("shop_names", ["SHOP"]) as Array).filter(func(n: String) -> bool: return not _walk_in.has(n))
		_styles[district] = style
	return _styles[district]


func _district(id: String) -> Dictionary:
	return cfg.get("districts", {}).get(id, {})


## Where on a map each district's name goes: the block of it nearest the middle of them all.
func district_middles() -> Dictionary:
	if _district_middles.is_empty():
		var sums := {}
		for b in by_number:
			if b["shore"] == "":
				var sum: Array = sums.get_or_add(b["district"], [Vector2.ZERO, 0])
				sum[0] += plan.middle(b["at"])
				sum[1] += 1
		for id: String in sums:
			_district_middles[id] = sums[id][0] / sums[id][1]
	return _district_middles


func _lay(at: Vector2i) -> void:
	_dice.seed = hash([int(cfg.get("seed", 1)), at.x, at.y])
	var quad := plan.quad(at)
	var place: Dictionary = _placed.get(at, {})
	var b := {"at": at, "number": by_number.size(), "district": plan.district(at), "shore": plan.shore(at), "quad": quad,
		"inner": CityPlan.inset(quad, plan.walk, plan.walk, plan.walk, plan.walk), "lots": [], "grounds": [], "trees": [], "lamps": [],
		"props": [], "scooters": [], "pieces": [], "doors": [] as Array[Vector3]}
	blocks[at] = b
	by_number.append(b)
	var theirs := _district(b["district"])
	var landmark := _landmark_at(at)
	b["mode"] = "shore" if b["shore"] != "" else String(place.get("blocks", "rows" if not landmark.is_empty() else _weighed(theirs.get("blocks", {"rows": 1}))))
	if b["shore"] != "":
		_shore(b, place)
		_keep_trees_on(b, 0.0)
		return
	call(MODES[b["mode"]], b, place, landmark)
	_pavement(b)


func _landmark_at(at: Vector2i) -> Dictionary:
	for one: Dictionary in cfg.get("landmarks", []):
		if int(one["block"][0]) == at.x and int(one["block"][1]) == at.y:
			return one
	return {}


## One of the keys, as often as its number says against the others'.
func _weighed(shares: Dictionary) -> String:
	var sum := 0.0
	for key: String in shares:
		sum += float(shares[key])
	var pick := _dice.randf() * sum
	for key: String in shares:
		pick -= float(shares[key])
		if pick < 0.0:
			return key
	return String(shares.keys()[-1])


## The next of the city's names for a kind of place, so that no two near each other share one.
func _named(kind: String, among: Array = []) -> String:
	var names: Array = among if not among.is_empty() else cfg.get("names", {}).get(kind, [""])
	if not _names.has(names):
		_names[names] = _dice.randi() % names.size()
	_names[names] += 1
	return String(names[_names[names] % names.size()])


func _color(style: Dictionary, key: String, fallback: Array) -> Color:
	var options: Array = style.get(key, fallback)
	var one: Variant = options[_dice.randi() % options.size()]
	return one if one is Color else (Color(String(one)) if String(one).begins_with("#") else Content.color(String(one)))


# --- Where along a block things go ------------------------------------------------------------

static func _flat(p: Vector2, y := GROUND) -> Vector3:
	return Vector3(p.x, y, p.y)


## Side k of a four-sided piece of ground as a frame: x along it, -z out over the street.
static func _frame(q: PackedVector2Array, k: int) -> Transform3D:
	var along := (q[(k + 1) % 4] - q[k]).normalized()
	var x := Vector3(along.x, 0, along.y)
	return Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), _flat(q[k]))


## How the sides lean at corner k: [cotangent of the corner's angle, its sine].
static func _corner(q: PackedVector2Array, k: int) -> Vector2:
	var a := (q[(k + 1) % 4] - q[k]).normalized()
	var c := (q[(k + 3) % 4] - q[k]).normalized()
	var sine := maxf(absf(a.cross(c)), 0.2)
	return Vector2(a.dot(c) / sine, sine)


## The biggest box with its front on side k of a piece of ground, `margin` in from its
## edges: {at: the middle of its front, w, d}.
static func _fit(q: PackedVector2Array, k: int, margin: float) -> Dictionary:
	var frame := _frame(q, k)
	var back := frame.affine_inverse()
	var length := q[k].distance_to(q[(k + 1) % 4])
	var right := back * _flat(q[(k + 2) % 4])
	var left := back * _flat(q[(k + 3) % 4])
	var x0 := maxf(0.0, left.x) + margin
	var x1 := minf(length, right.x) - margin
	var z1 := minf(left.z, right.z) - margin
	return {"at": frame * Transform3D(Basis(), Vector3((x0 + x1) * 0.5, 0, margin)), "w": maxf(1.0, x1 - x0), "d": maxf(1.0, z1 - margin)}


func _lot(b: Dictionary, kind: String, at: Transform3D, w: float, d: float, tall: float, more := {}) -> Dictionary:
	var lot := {"kind": kind, "at": at, "w": w, "d": d, "tall": tall, "floors": 1, "look": 1, "name": "", "color": Buildings.WHITE,
		"own": hash([int(cfg.get("seed", 1)), b["at"], b["lots"].size()]) & 0x3fffffff, "corner": 0}
	lot.merge(more, true)
	b["lots"].append(lot)
	return lot


## A place's sidewalk spot, for whoever is sent there.
static func _before(at: Transform3D, metres: float) -> Vector3:
	return at * Vector3(0, 0, -metres)


# --- Rows of shops round a block --------------------------------------------------------------

func _rows(b: Dictionary, place: Dictionary, landmark: Dictionary) -> void:
	var q: PackedVector2Array = b["inner"]
	var theirs := _district(b["district"])
	var row: Dictionary = place.get("row", theirs.get("row", {"shop": 1}))
	for k: int in [0, 2, 3, 1]:
		var here := row
		if theirs.has("seafront") and plan.shore(plan.beside(b["at"], k)) != "" and landmark.is_empty():
			here = theirs["seafront"]
		_row(b, k, here, place.get("shops", {}), landmark if k == 0 else {})
	var middle := CityPlan.inset(q, DEPTH, DEPTH, DEPTH, DEPTH)
	var core := _fit(middle, 0, 0.25)
	var inside := _weighed(theirs.get("core", {"tower": 1}))
	var room := minf(core["w"], core["d"])
	if inside == "tower" and room > 7.5 and _dice.randf() < float(style_of(b["district"]).get("tower_chance", 0.7)) + 0.2:
		var tall: Array = theirs.get("tall", [14, 34])
		var up := roundf(_dice.randf_range(float(tall[0]), float(tall[1])) / Tower.FLOOR) * Tower.FLOOR
		_colored_like_the_kit(b, _lot(b, "tower", core["at"], minf(core["w"], 24.0), minf(core["d"], 24.0), up, {"style": style_of(b["district"])}))
	elif inside == "garden" and room > 6.0:
		b["grounds"].append([middle, GRASS, "foliage"])
		for n in 3:
			b["trees"].append([_flat(_in(middle, _dice.randf_range(0.2, 0.8), _dice.randf_range(0.2, 0.8))), Vector3.ZERO])
	elif room > 6.0:
		b["grounds"].append([CityPlan.inset(middle, 0.8, 0.8, 0.8, 0.8), YARD.lerp(GRASS, 0.55), "foliage"])
		var own := _own_dice(b, "yard")
		for n in (1 if room < 10.0 else 2):
			b["trees"].append([_flat(_in(middle, own.randf_range(0.18, 0.42) + n * 0.4, own.randf_range(0.3, 0.7))), Vector3.ZERO])


## Dice for one thing of a block that leave the block's others alone.
func _own_dice(b: Dictionary, what: String) -> RandomNumberGenerator:
	var own := RandomNumberGenerator.new()
	own.seed = hash([int(cfg.get("seed", 1)), b["at"], what])
	return own


## A point of a four-sided piece of ground: across it 0 to 1, and down it.
static func _in(q: PackedVector2Array, across: float, down: float) -> Vector2:
	return q[0].lerp(q[1], across).lerp(q[3].lerp(q[2], across), down)


## What lies between two such points.
static func _part_of(q: PackedVector2Array, across: float, down: float, to_across: float, to_down: float) -> PackedVector2Array:
	return PackedVector2Array([_in(q, across, down), _in(q, to_across, down), _in(q, to_across, to_down), _in(q, across, to_down)])


## The color a shophouse or a tower will have: the first thing its dice say (StreetKit).
func _colored_like_the_kit(b: Dictionary, lot: Dictionary) -> void:
	_dice.seed = lot["own"]
	lot["color"] = _color(style_of(b["district"]), "wall_colors", ["wall_cream"])
	_dice.seed = hash(lot["own"])


func _row(b: Dictionary, k: int, shares: Dictionary, pinned: Dictionary, landmark: Dictionary) -> void:
	var q: PackedVector2Array = b["inner"]
	var frame := _frame(q, k)
	var length := q[k].distance_to(q[(k + 1) % 4])
	var near := _corner(q, k)
	var far := _corner(q, (k + 1) % 4)
	var long := k % 2 == 0
	# (The rows north and south run the full width, but no back corner stands out over a
	# street at a sharp angle; those east and west fill the gap between them.)
	var from := maxf(0.0, DEPTH * near.x) if long else DEPTH / near.y + DEPTH * absf(near.x)
	var to := length - (maxf(0.0, DEPTH * far.x) if long else DEPTH / far.y + DEPTH * absf(far.x))
	if to - from < FRONT * 0.8:
		return
	var count := maxi(1, roundi((to - from) / FRONT))
	var w := (to - from) / count
	var style := style_of(b["district"])
	var slot := 0
	while slot < count:
		var free := 1
		while slot + free < count and not pinned.has("%d,%d" % [k, slot + free]):
			free += 1
		var kind := "shop"
		var name: String = pinned.get("%d,%d" % [k, slot], "")
		var mark := landmark if slot == 0 else {}
		if not mark.is_empty():
			kind = String(mark.get("kind", "hall" if mark.has("interior") else "shop"))
			name = String(mark["name"])
		elif name == "":
			kind = _weighed(shares)
		var slots := 1
		if kind != "shop" and kind != "hall":
			slots = int(IN_ROW[kind]["slots"])
			if slots > free:
				kind = "shop"
				slots = 1
		if name == "":
			name = _named(kind, style["shop_names"] if kind == "shop" else [])
		var at := frame * Transform3D(Basis(), Vector3(from + w * (slot + slots * 0.5), 0, 0))
		var corner := 0
		if long:
			corner = -1 if slot == 0 else (1 if slot + slots == count else 0)
		_stand(b, kind, name, at, w * slots, corner, mark, slot)
		slot += slots


## One building of a row, and what the city writes down of it.
func _stand(b: Dictionary, kind: String, name: String, at: Transform3D, w: float, corner: int, mark: Dictionary, slot: int) -> void:
	var style := style_of(b["district"])
	var lot: Dictionary
	if kind == "shop" or kind == "hall":
		var floors: Array = style.get("floors", [1, 3])
		var storeys := maxi(2 if kind == "hall" else 1, _dice.randi_range(int(floors[0]), int(floors[1])))
		lot = _lot(b, kind, at, w, DEPTH, storeys * Shophouse.FLOOR + 0.5, {"floors": storeys, "name": name, "corner": corner, "style": style})
		_colored_like_the_kit(b, lot)
	else:
		var spec: Dictionary = IN_ROW[kind]
		var storeys := _dice.randi_range(spec["floors"][0], spec["floors"][1])
		var colors: Array = Buildings.STEEL if kind == "workshop" else style.get("wall_colors", ["wall_white"])
		var look := 1
		if kind == "office":
			look = 1 + _dice.randi() % 4
			if look == 2:
				colors = Buildings.TOWER_GLASS
		lot = _lot(b, kind, at, w, DEPTH, storeys * float(spec["floor"]) + 1.0, {"floors": storeys, "name": name, "corner": corner, "look": look,
			"color": _color({"colors": colors}, "colors", colors)})
	var plain := kind == "shop" and corner == 0 and mark.is_empty() and not _walk_in.has(name)
	if plain and home.is_empty() and b["at"] == _block_of(cfg.get("home", {}).get("block", [4096, 0])):
		home = {"facade": at, "width": w, "block": b["at"]}
		lot["lived_in"] = "home"
		lot["number"] = slot + 1
		b["doors"].append(at.origin)
		return
	if plain and _is_house_block(b["at"]):
		houses.append({"facade": at, "width": w, "block": b["at"], "key": "house:%d,%d" % [b["at"].x, b["at"].y]})
		lot["lived_in"] = "house"
		lot["number"] = slot + 1
		return
	if not mark.is_empty():
		var bay: Vector3 = at * (Buildings.bay_middle(lot) if kind == "bay" else Vector3(0, 0, 3.0))
		landmarks.append({"role": String(mark["role"]), "name": name, "pos": _before(at, 2.0), "yaw": at.basis.get_euler().y, "facade": at, "width": w, "bay": bay})
		if kind == "hall":
			halls.append({"role": String(mark["role"]), "facade": at, "width": w, "depth": DEPTH, "interior": String(mark["interior"])})
			b["doors"].append(at.origin)
		elif kind == "bay":
			b["doors"].append(at * Vector3(Buildings.bay_middle(lot).x, 0, 0))
	shops.append({"name": name, "pos": _before(at, 1.6), "lot": lot})
	if kind in ["shop", "club"] and _rooms.has(name) and not _walk_in.has(name):
		lot["room"] = String(_rooms[name])
		b["doors"].append(at.origin)
		rooms.append({"id": "%s@%d,%d,%d" % [name, b["at"].x, b["at"].y, b["lots"].size()], "name": name, "room": lot["room"], "facade": at * Transform3D(Basis(), Vector3(0, 0, Buildings.CLUB_FRONT if kind == "club" else 0.0)),
			"width": w, "depth": DEPTH - (Buildings.CLUB_FRONT if kind == "club" else 0.0), "block": b["at"], "lot": lot})
	if kind == "shop" and _walk_in.has(name):
		lot["walk_in"] = true
		b["doors"].append(at.origin)
		_counter(name, at, w, b["at"])
		rooms.append(shop_room(cfg, name, at, w, b["at"]).merged({"lot": lot}))


static func _block_of(entry: Array) -> Vector2i:
	return Vector2i(int(entry[0]), int(entry[1]))


func _is_house_block(at: Vector2i) -> bool:
	for one: Array in cfg.get("houses", {}).get("blocks", []):
		if _block_of(one) == at:
			return not houses.any(func(h: Dictionary) -> bool: return h["block"] == at)
	return false


func _counter(shop: String, at: Transform3D, w: float, block: Vector2i) -> void:
	_walk_in.erase(shop)
	var spec: Dictionary = cfg["shops"][shop]
	var way: Array = StreetKit.shop_way(w).map(func(point: Vector3) -> Vector3: return at * point)
	counters.append({"shop": shop, "item": String(spec.get("counter", "")), "hours": spec.get("hours", cfg.get("default_hours", [9, 18])),
		"counter": at * StreetKit.SHOP_COUNTER, "clerk": way[0], "way": way, "block": block,
		"door": at * Transform3D(Basis(), Vector3(0, 1.4, -0.03)), "yaw": at.basis.get_euler().y})


## The room of a shop with a counter: what one sees in there. Its hours, its door, its clerk and
## its till are core/main.gd's, under the same name in the city's "counters".
static func shop_room(city: Dictionary, shop: String, at: Transform3D, w: float, block: Vector2i) -> Dictionary:
	return {"id": shop, "name": shop, "room": String(city["shops"][shop].get("room", "")), "facade": at, "width": w, "depth": StreetKit.SHOP_WALLS_DEPTH, "block": block, "counter": true}


# --- Bigger things than rows --------------------------------------------------------------------

## One tall building with the block to itself.
func _podium(b: Dictionary, _place: Dictionary, _landmark: Dictionary) -> void:
	var side := _dice.randi() % 4
	var room := _fit(b["inner"], side, 2.5)
	var tall := 46.0 + pow(_dice.randf(), 1.6) * 88.0
	var name := _named("skyscraper")
	var lot := _lot(b, "skyscraper", room["at"], minf(room["w"], 52.0), minf(room["d"], 44.0), roundf(tall / 3.8) * 3.8, {"name": name, "look": _dice.randi() % 4,
		"color": Buildings.TOWER_GLASS[_dice.randi() % Buildings.TOWER_GLASS.size()]})
	b["grounds"].append([b["inner"], PLAZA, "paint"])
	_address(lot)


func _address(lot: Dictionary) -> void:
	shops.append({"name": lot["name"], "pos": _before(lot["at"], 4.0), "lot": lot})


## Two rows of offices back to back with a strip of green between.
func _offices(b: Dictionary, _place: Dictionary, _landmark: Dictionary) -> void:
	b["grounds"].append([b["inner"], PLAZA, "paint"])
	for side: int in [0, 2]:
		var room := _fit(b["inner"], side, 1.5)
		var deep := minf(15.0, float(room["d"]) * 0.5 - 2.5)
		var count := maxi(1, floori(float(room["w"]) / 24.0))
		var w: float = room["w"] / count
		for n in count:
			var look := 1 + _dice.randi() % 4
			var name := _named("office")
			var lot := _lot(b, "office", room["at"] * Transform3D(Basis(), Vector3((n - (count - 1) * 0.5) * w, 0, 0)), w - 3.0, deep, _dice.randi_range(6, 14) * 3.7 + 0.8,
				{"look": look, "name": name, "free": true, "color": Buildings.TOWER_GLASS[_dice.randi() % 5] if look == 2 else _color(style_of(b["district"]), "wall_colors", ["wall_white"])})
			_address(lot)
	for n in 5:
		b["trees"].append([_flat(_in(b["inner"], 0.1 + n * 0.2, 0.5)), Vector3.ZERO])


## Houses in gardens, along two sides of the block, back to back.
func _villas(b: Dictionary, _place: Dictionary, _landmark: Dictionary) -> void:
	var q: PackedVector2Array = b["inner"]
	b["grounds"].append([q, MOWN, "foliage"])
	# (Along its longer sides.)
	var turn := 0 if q[0].distance_to(q[1]) >= q[1].distance_to(q[2]) * 0.8 else 1
	for side: int in [turn, turn + 2]:
		var room := _fit(q, side, 0.4)
		var count := maxi(1, roundi(float(room["w"]) / 17.5))
		var w: float = room["w"] / count
		var deep: float = room["d"] * 0.5
		for n in count:
			var lot := _lot(b, "villa", room["at"] * Transform3D(Basis(), Vector3((n - (count - 1) * 0.5) * w, 0, 0)), w, deep, 7.0)
			lot["color"] = _color(style_of(b["district"]), "wall_colors", ["wall_white"])
			var own := _own_dice(b, "garden %d" % b["lots"].size())
			var along := own.randf_range(-0.42, 0.42)
			var wanted: Array[float] = []
			if _dice.randf() < 0.75:
				along = _dice.randf_range(-0.42, 0.42)
				wanted.append(along)
			if own.randf() < 0.7:  # (and another half a garden away from it)
				wanted.append(along - 0.42 if along > 0.0 else along + 0.42)
			# (Each where nothing of the house or the garden is, or not at all.)
			var taken: Array[Rect2] = Buildings.Villas.taken_behind(lot)
			for share in wanted:
				var x: float = Buildings.Villas.room_for_a_tree(lot, taken, share * w)
				if not is_nan(x):
					b["trees"].append([lot["at"] * Vector3(x, 0, deep - Buildings.Villas.TREES), Vector3.ZERO])
					taken.append(Rect2(x - 2.0, 0.0, 4.0, deep))


## Warehouses back to back, with a yard between.
func _sheds(b: Dictionary, _place: Dictionary, _landmark: Dictionary) -> void:
	b["grounds"].append([b["inner"], YARD, "paint"])
	var turn := _dice.randi() % 2
	for side: int in [turn, turn + 2]:
		var room := _fit(b["inner"], side, 1.0)
		var deep := minf(18.0, room["d"] * 0.5 - 4.0)
		var count := maxi(1, floori(float(room["w"]) / 24.0))
		var w: float = room["w"] / count
		for n in count:
			var at: Transform3D = room["at"] * Transform3D(Basis(), Vector3((n - (count - 1) * 0.5) * w, 0, 0))
			if count > 1 and _dice.randf() < 0.18:
				_lot(b, "containers", at, w - 3.0, deep, 10.0)
				continue
			var name := _named("warehouse")
			var lot := _lot(b, "warehouse", at, w - 2.0, deep, _dice.randf_range(6.5, 9.0), {"name": name, "color": Buildings.STEEL[_dice.randi() % Buildings.STEEL.size()]})
			_address(lot)


## Stacks of containers with lanes between them, wide enough to drive through.
func _yard(b: Dictionary, _place: Dictionary, _landmark: Dictionary) -> void:
	b["grounds"].append([b["inner"], YARD, "paint"])
	var room := _fit(b["inner"], 0, 5.0)
	var across := maxi(1, floori(float(room["w"]) / 34.0))
	var down := maxi(1, floori(float(room["d"]) / 26.0))
	var w: float = room["w"] / across
	var d: float = room["d"] / down
	for i in across:
		for j in down:
			_lot(b, "containers", room["at"] * Transform3D(Basis(), Vector3((i - (across - 1) * 0.5) * w, 0, j * d)), w - 8.0, d - 8.0, 10.0, {"street": j == 0})
	for k in 4:
		b["lamps"].append([_flat(_in(b["inner"], 0.03 if k % 3 == 0 else 0.97, 0.03 if k < 2 else 0.97)), OUT[(k + 2) % 4]])


## Two long blocks of flats with a pool in the garden between them.
func _slabs(b: Dictionary, _place: Dictionary, _landmark: Dictionary) -> void:
	b["grounds"].append([b["inner"], MOWN, "foliage"])
	for band: Array in [[0.0, 0.12, PLANTED, "foliage"], [0.88, 1.0, PLANTED, "foliage"], [0.24, 0.76, PLAZA.darkened(0.06), "paint"]]:
		b["grounds"].append([_part_of(b["inner"], band[0], 0.34, band[1], 0.66), band[2], band[3]])
	var tall: Array = _district(b["district"]).get("tall", [14, 24])
	for side: int in [0, 2]:
		var room := _fit(b["inner"], side, 1.0)
		var deep := 9.5
		var up := maxf(5.0, roundf(_dice.randf_range(float(tall[0]), float(tall[1])) / 3.3)) * 3.3 + 1.0
		var name := _named("hotel")
		var lot := _lot(b, "hotel", room["at"], minf(room["w"], 34.0), deep, up, {"name": name, "free": true, "color": _color(style_of(b["district"]), "wall_colors", ["wall_white"])})
		_address(lot)
	for across: float in [0.07, 0.2, 0.8, 0.93]:
		b["trees"].append([_flat(_in(b["inner"], across, 0.5)), Vector3.ZERO])
	b["pieces"].append({"what": "pool", "at": _middle_of(b), "size": Vector2(minf(plan.quad(b["at"])[0].distance_to(plan.quad(b["at"])[1]) * 0.4, 18.0), 5.0)})


func _open_ground(q: PackedVector2Array) -> void:
	var low := Vector2(maxf(q[0].x, q[3].x), maxf(q[0].y, q[1].y))
	parks.append(Rect2(low, Vector2(minf(q[1].x, q[2].x), minf(q[2].y, q[3].y)) - low))


func _middle_of(b: Dictionary) -> Transform3D:
	var q: PackedVector2Array = b["inner"]
	var at := _frame(q, 0)
	at.origin = _flat(_in(q, 0.5, 0.5))
	return at


## Ways in from all four sides and round the middle, with trees along them; between the ways some of it
## is mown and some is let grow, and the other trees stand in groups.
func _park(b: Dictionary, _place: Dictionary, _landmark: Dictionary) -> void:
	var q: PackedVector2Array = b["inner"]
	_open_ground(q)
	b["grounds"].append([q, GRASS, "foliage"])
	var size := minf(q[0].distance_to(q[1]), q[1].distance_to(q[2]))
	var large := size > 60.0
	var round_it := PackedVector2Array()
	for n in (32 if large else 0):
		round_it.append(_in(q, 0.5 + cos(n * TAU / 32.0) * 0.32, 0.5 + sin(n * TAU / 32.0) * 0.32))
	b["pieces"].append({"what": "paths", "quad": q, "round": round_it})
	b["pieces"].append({"what": "pond" if large else "bed", "at": _middle_of(b)})
	for n in int(size * size / 190.0) * 2:
		_dice.randf_range(0.06, 0.94)  # (what its trees once took, for what comes after them)
	var middle := _in(q, 0.5, 0.5)
	var clear := 22.0 if large else 7.0  # (of what is in the middle)
	var own := _own_dice(b, "park")
	var places: Array[Vector2] = []
	var plant := func(at: Vector2, apart: float) -> void:
		if places.all(func(other: Vector2) -> bool: return other.distance_to(at) > apart):
			places.append(at)
			b["trees"].append([_flat(at), Vector3.ZERO])
	for k in 4:
		var from := q[k].lerp(q[(k + 1) % 4], 0.5)
		var way := (middle - from).normalized()
		var long := from.distance_to(middle)
		for n in int((long - clear - 8.0) / 8.5) + 1:
			for side: float in [-1.0, 1.0]:
				plant.call(from + way * (4.0 + n * 8.5) + Vector2(-way.y, way.x) * side * 3.6, 4.0)
	var kinds := [MOWN, MEADOW, GRASS.darkened(0.12), MOWN.darkened(0.1)]
	var first := own.randi() % 4
	for k in 4:
		# (A quarter of it: so far across and down from the corner by k.)
		var spot := func(across: float, down: float) -> Vector2:
			return _in(q, across if k % 3 == 0 else 1.0 - across, down if k < 2 else 1.0 - down)
		b["grounds"].append([_part_of(q, 0.0 if k % 3 == 0 else 0.5, 0.0 if k < 2 else 0.5, 0.5 if k % 3 == 0 else 1.0, 0.5 if k < 2 else 1.0), kinds[(k + first) % 4], "foliage", 1])
		var lies_so := own.randi() % 2
		for group in (2 if large else 1):
			var at: Vector2 = [[Vector2(0.09, 0.1), Vector2(0.36, 0.08)], [Vector2(0.1, 0.09), Vector2(0.08, 0.35)]][lies_so][group] + Vector2(own.randf_range(0.0, 0.07), own.randf_range(0.0, 0.06)) if large else Vector2(own.randf_range(0.17, 0.24), own.randf_range(0.17, 0.24))
			var about: Vector2 = spot.call(at.x, at.y)
			var wide := 6.5 if large else 4.2
			var turn := own.randf() * TAU
			var under := PackedVector2Array()
			for corner in 4:
				under.append(about + Vector2.from_angle(turn + corner * TAU / 4.0) * wide * own.randf_range(0.9, 1.2))
			b["grounds"].append([under, (kinds[(k + first) % 4] as Color).lerp(PLANTED, 0.5), "foliage", 2])
			for n in (own.randi_range(3, 6) if large else own.randi_range(2, 4)):
				plant.call(about + Vector2.from_angle(turn + n * 2.4) * wide * own.randf_range(0.3, 0.8), 3.6)
	for k in 4:
		var way: Vector3 = OUT[k]
		var beside := _flat(middle) + way * (24.0 if large else 9.0) + way.cross(Vector3.UP) * 2.4
		b["props"].append({"kind": "bench", "pos": beside, "yaw": rad_to_deg(atan2(-way.cross(Vector3.UP).x, -way.cross(Vector3.UP).z)) + 180.0})
		b["lamps"].append([beside + way * 3.0, -way.cross(Vector3.UP)])
	# (No tree stands where one sits or walks, or at the pond's edge.)
	var taken: Array = (b["props"] as Array).map(func(prop: Dictionary) -> Vector3: return prop["pos"]) + (b["lamps"] as Array).map(func(lamp: Array) -> Vector3: return lamp[0])
	b["trees"] = (b["trees"] as Array).filter(func(tree: Array) -> bool:
		var at := Vector2(tree[0].x, tree[0].z)
		for k in 4:
			if Geometry2D.get_closest_point_to_segment(at, q[k].lerp(q[(k + 1) % 4], 0.5), middle).distance_to(at) < 2.4:
				return false
		for n in round_it.size():
			if Geometry2D.get_closest_point_to_segment(at, round_it[n], round_it[(n + 1) % round_it.size()]).distance_to(at) < 2.2:
				return false
		return at.distance_to(middle) > clear and taken.all(func(thing: Vector3) -> bool: return Vector2(thing.x, thing.z).distance_to(at) > 1.8))


## The square round the tallest building of the city.
func _plaza(b: Dictionary, _place: Dictionary, _landmark: Dictionary) -> void:
	b["grounds"].append([b["inner"], PLAZA, "paint"])
	var at := _middle_of(b)
	var name := _named("spire")
	_lot(b, "spire", at, 30.0, 30.0, 170.0, {"name": name, "color": Color("9cc3d6")})
	shops.append({"name": name, "pos": at * Vector3(0, 0, -18.5), "lot": {}})
	b["pieces"].append({"what": "rings", "at": at})
	for k in 24:
		var turn := TAU * (k + 0.5) / 24.0
		b["trees"].append([at * Vector3(cos(turn) * 34.0, 0, sin(turn) * 30.0), Vector3.ZERO])
	for k in 8:
		var turn := TAU * k / 8.0
		b["lamps"].append([at * Vector3(cos(turn) * 24.0, 0, sin(turn) * 23.0), Vector3(-cos(turn), 0, -sin(turn))])
		b["props"].append({"kind": "bench", "pos": at * Vector3(cos(turn + 0.2) * 27.0, 0, sin(turn + 0.2) * 26.0), "yaw": 90.0 - rad_to_deg(turn + 0.2)})


## A square with strings of lights over it, and a market of two rows of stalls where there
## is room for one: without it the largest is an empty floor.
func _square(b: Dictionary, _place: Dictionary, _landmark: Dictionary) -> void:
	b["grounds"].append([b["inner"], PLAZA.lerp(Color("b98a6a"), 0.35), "paint"])
	_open_ground(b["inner"])
	b["pieces"].append({"what": "lanterns", "quad": b["inner"]})
	var at := _middle_of(b)
	b["pieces"].append({"what": "bed", "at": at})
	var q: PackedVector2Array = b["inner"]
	if minf(q[1].distance_to(q[2]), q[3].distance_to(q[0])) > 28.0:
		var in_a_row := mini(8, floori((minf(q[0].distance_to(q[1]), q[2].distance_to(q[3])) - 8.0) / 5.5))
		for n in in_a_row:
			for side: float in [-1.0, 1.0]:
				# (They sell towards the middle, and the middle of each row is the way in.)
				var along := (n - (in_a_row - 1) * 0.5) * 5.5
				if absf(along) > 2.0:
					b["pieces"].append({"what": "stall", "at": at * Transform3D(Basis(Vector3.UP, 0.0 if side > 0.0 else PI), Vector3(along, 0, side * 9.5)), "own": n + (4 if side > 0.0 else 0)})
	for k in 4:
		for t: float in [0.3, 0.7]:
			var p := _in(b["inner"], [t, 0.92, t, 0.08][k], [0.1, t, 0.9, t][k])
			b["props"].append({"kind": "bench" if t < 0.5 else "planter", "pos": _flat(p), "yaw": [180.0, 90.0, 0.0, -90.0][k]})


## An old brickworks: its chimney is seen from half the city.
func _works(b: Dictionary, _place: Dictionary, _landmark: Dictionary) -> void:
	b["grounds"].append([b["inner"], YARD.lerp(Color("a06a4a"), 0.3), "paint"])
	var room := _fit(b["inner"], 0, 2.0)
	var w: float = room["w"]
	var brick := Content.color("brick")
	var hall := _lot(b, "warehouse", room["at"] * Transform3D(Basis(), Vector3(-w * 0.27, 0, 0)), w * 0.42, minf(20.0, room["d"] - 4.0), 10.5, {"name": "KILN YARD", "color": brick, "brick": true})
	_address(hall)
	_lot(b, "chimney", room["at"] * Transform3D(Basis(), Vector3(w * 0.04, 0, minf(16.0, room["d"] * 0.5))), 5.0, 5.0, 44.0, {"name": _named("chimney"), "color": brick})
	for n in 3:
		_lot(b, "tank", room["at"] * Transform3D(Basis(), Vector3(w * (0.18 + n * 0.13), 0, 4.0 + (n % 2) * 8.0)), 9.5, 9.5, 8.0 + n * 1.5, {"color": Color("d9d6cc") if n != 1 else brick.lightened(0.3)})


## The big wheel by the marina, and stalls round it.
func _wheel(b: Dictionary, _place: Dictionary, _landmark: Dictionary) -> void:
	b["grounds"].append([b["inner"], PLAZA, "paint"])
	_open_ground(b["inner"])
	var at := _middle_of(b)
	_lot(b, "wheel", at, 42.0, 9.0, 46.0)
	shops.append({"name": "HALYARD WHEEL", "pos": at * Vector3(0, 0, -9.0), "lot": {}})
	b["pieces"].append({"what": "lanterns", "quad": b["inner"]})
	for k in 10:
		var turn := TAU * (k + 0.5) / 10.0
		b["pieces"].append({"what": "stall", "at": at * Transform3D(Basis(Vector3.UP, -turn - PI * 0.5), Vector3(cos(turn) * 33.0, 0, sin(turn) * 30.0)), "own": k})


## A pitch with a fence round it.
func _field(b: Dictionary, _place: Dictionary, _landmark: Dictionary) -> void:
	_open_ground(b["inner"])
	b["grounds"].append([b["inner"], GRASS.darkened(0.1), "foliage"])
	var pitch := CityPlan.inset(b["inner"], 3.0, 3.0, 3.0, 3.0)
	var long_ways := pitch[0].distance_to(pitch[1]) > pitch[1].distance_to(pitch[2])
	for n in 4:  # (as the mower went up and down it)
		var from := 0.06 + n * 0.22
		b["grounds"].append([_part_of(pitch, from, 0.08, from + 0.11, 0.92) if long_ways else _part_of(pitch, 0.06, from, 0.94, from + 0.11), MOWN.darkened(0.12), "foliage", 1])
	b["pieces"].append({"what": "pitch", "quad": pitch})
	for k in 4:
		b["lamps"].append([_flat(_in(b["inner"], 0.03 if k % 3 == 0 else 0.97, 0.03 if k < 2 else 0.97)), OUT[(k + 2) % 4]])


# --- The water's edge ---------------------------------------------------------------------------

## Which side of a shore block the water is on.
func _sea_side(b: Dictionary) -> int:
	var at: Vector2i = b["at"]
	if at.x == plan.first.x + plan.across - 1:
		return 1
	return 0 if at.y == plan.first.y else 2


func _shore(b: Dictionary, place: Dictionary) -> void:
	var q: PackedVector2Array = b["quad"]
	var sea := _sea_side(b)
	var frame := _frame(q, sea)
	var length := q[sea].distance_to(q[(sea + 1) % 4])
	var deep := absf((frame.affine_inverse() * _flat(q[(sea + 3) % 4])).z)
	b["sea"] = sea
	# Where its low wall is open: in the middle, and where a street goes on as a pier.
	var open: Array[float] = [length * 0.5]
	for gate: Dictionary in plan.gates:
		var local := frame.affine_inverse() * _flat(gate["pos"])
		if absf(local.z) < 3.0 and local.x > -4.0 and local.x < length + 4.0:
			open.append(local.x)
	open.sort()
	b["pieces"].append({"what": b["shore"], "at": frame, "length": length, "deep": deep, "open": open, "own": _dice.randi() & 0xffff})
	var out := -frame.basis.z
	var land := frame.basis.z
	match String(b["shore"]):
		"beach":
			b["grounds"].append([q, Color("dccdb2"), "paint"])
			var palms := maxi(1, roundi(length / 9.0))
			for n in palms:
				b["trees"].append([frame * Vector3((n + 0.5) * length / palms, 0, deep - 2.0), land])
				if n % 2 == 0:
					b["trees"].append([frame * Vector3((n + 1.0) * length / palms, 0, 2.6), out])
			for n in roundi(length / 18.0):
				b["lamps"].append([frame * Vector3((n + 0.25) * 18.0, 0, deep - 0.6), land])
				b["props"].append({"kind": "bench", "pos": frame * Vector3((n + 0.6) * 18.0, 0, 3.0), "yaw": rad_to_deg(frame.basis.get_euler().y)})
		"quay":
			b["grounds"].append([q, YARD, "paint"])
			if _dice.randf() < 0.55:
				_lot(b, "crane", frame * Transform3D(Basis(), Vector3(length * 0.5, 0, 0.6)), 18.0, 12.0, 27.0, {"color": [Color("d8612f"), Color("2f6d9e"), Color("d8a02f")][_dice.randi() % 3]})
			elif length > 24.0:
				_lot(b, "containers", frame * Transform3D(Basis(), Vector3(length * 0.5, 0, 3.0)), length - 14.0, deep - 5.0, 10.0)
			for n in roundi(length / 22.0):
				b["lamps"].append([frame * Vector3((n + 0.5) * 22.0, 0, deep - 0.6), land])
		"marina":
			b["grounds"].append([q, DECK.lerp(PLAZA, 0.55), "paint"])
			if String(place.get("blocks", "")) == "lighthouse":
				_lot(b, "lighthouse", frame * Transform3D(Basis(), Vector3(length * 0.5, 0, deep * 0.5)), 6.0, 6.0, 30.0)
				shops.append({"name": "THE LIGHTHOUSE", "pos": frame * Vector3(length * 0.5, 0, deep * 0.5 + 5.0), "lot": {}})
				return
			for n in roundi(length / 15.0):
				b["trees"].append([frame * Vector3((n + 0.5) * 15.0, 0, deep - 2.0), land])
				b["lamps"].append([frame * Vector3((n + 0.05) * 15.0 + 1.0, 0, deep - 0.6), land])
				if n % 2 == 0:
					b["props"].append({"kind": "bench", "pos": frame * Vector3((n + 0.9) * 15.0, 0, 3.2), "yaw": rad_to_deg(frame.basis.get_euler().y)})
		_:
			b["grounds"].append([q, VERGE, "foliage"])
			for n in roundi(length / 8.0):
				b["trees"].append([frame * Vector3((n + _dice.randf_range(0.2, 0.8)) * 8.0, 0, _dice.randf_range(3.0, deep - 3.0)), Vector3.ZERO])


# --- What stands along the kerb ----------------------------------------------------------------

func _clear(spot: Vector3, of: Array[Vector3], by: float) -> bool:
	for one in of:
		if Vector2(one.x - spot.x, one.z - spot.z).length_squared() < by * by:
			return false
	return true


## Lamps on two sides of a block and trees on the other two, so that every street has lamps
## on one side and shade on the other; bins, benches and what else the district has.
func _pavement(b: Dictionary) -> void:
	var q: PackedVector2Array = b["quad"]
	var doors: Array[Vector3] = b["doors"]
	var style := style_of(b["district"])
	var things: Array = style.get("street_furniture", ["planter"])
	var kerb := plan.walk - 0.5  # (from the facades to where the poles stand)
	var placed: Array[Vector3] = []
	for k in 4:
		var frame := _frame(q, k)
		var length := q[k].distance_to(q[(k + 1) % 4])
		var out := -frame.basis.z
		if k == 0 or k == 3:
			var poles := maxi(2, roundi((length - 9.0) / 15.5) + 1)
			var step := (length - 9.0) / (poles - 1)
			for n in poles:
				var spot := _aside(frame, 4.5 + n * step, kerb, doors)
				if _clear(spot, _avoid, 2.5):
					b["lamps"].append([spot, out])
				if n == poles - 1:
					break
				for t: float in [0.3, 0.7]:
					var place := frame * Vector3(4.5 + (n + t) * step, 0, 0.95)
					var kind := "bin" if t < 0.5 else String(things[_dice.randi() % things.size()])
					if _dice.randf() < 0.75 and _clear(place, _avoid, 3.0) and _clear(place, doors, 4.5):
						b["props"].append({"kind": kind, "pos": place, "yaw": rad_to_deg(frame.basis.get_euler().y)})
						placed.append(place)
		else:
			var trees := maxi(1, roundi((length - 16.0) / 11.0) + 1)
			for n in trees:
				var spot := frame * Vector3(8.0 + n * (length - 16.0) / maxi(1, trees - 1), 0, 1.0)
				if _dice.randf() < 0.72 and _clear(spot, _avoid, 2.5) and _clear(spot, doors, plan.walk + 2.6):
					b["trees"].append([spot, out])
	var corner := _flat(CityPlan.inset(q, 1.2, 1.2, 1.2, 1.2)[2])
	if _clear(corner, _avoid, 2.0):
		b["props"].append({"kind": "sign", "pos": corner, "yaw": 45.0})
	# Scooters at the kerb in small groups.
	for n in _dice.randi_range(0, 2):
		var k := _dice.randi() % 4
		var frame := _frame(q, k)
		var from := _dice.randf_range(6.0, q[k].distance_to(q[(k + 1) % 4]) - 10.0)
		for j in _dice.randi_range(2, 4):
			var spot := frame * Vector3(from + 0.9 * j, 0, 1.4)
			if _clear(spot, _avoid, 3.0) and _clear(spot, doors, plan.walk + 1.8) and _clear(spot, placed, 1.3):
				b["scooters"].append([spot, rad_to_deg(frame.basis.get_euler().y) + 25.0 + _dice.randf_range(-8.0, 8.0)])
	_trees_between_lamps(b)
	_keep_trees_on(b, 0.5)


## Where streets meet at a sharp angle a place can lie out over the kerb: no tree stands there.
func _keep_trees_on(b: Dictionary, margin: float) -> void:
	var ground := CityPlan.inset(b["quad"], margin, margin, margin, margin)
	b["trees"] = (b["trees"] as Array).filter(func(tree: Array) -> bool: return Geometry2D.is_point_in_polygon(Vector2(tree[0].x, tree[0].z), ground))


## What goes in and out by a door as wide as a car or a gate: no tree stands before one.
const DRIVEN_INTO := ["villa", "warehouse", "workshop", "containers", "bay"]

## Trees in the gaps between the lamps as well, where nothing else stands at the kerb.
func _trees_between_lamps(b: Dictionary) -> void:
	var q: PackedVector2Array = b["quad"]
	var own := _own_dice(b, "between lamps")
	var things: Array[Vector3] = []
	for one: Array in b["scooters"]:
		things.append(one[0])
	if b["mode"] == "villas":
		for prop: Dictionary in b["props"]:
			things.append(prop["pos"])
		_trees_before_homes(b, own, things)
		return
	for k: int in [0, 3]:
		var frame := _frame(q, k)
		var length := q[k].distance_to(q[(k + 1) % 4])
		var gaps := maxi(2, roundi((length - 9.0) / 15.5) + 1) - 1
		for n in gaps:
			var spot := frame * Vector3(4.5 + (n + 0.5) * (length - 9.0) / gaps, 0, 1.0)
			if own.randf() > 0.62 or not _clear(spot, _avoid, 2.5) or not _clear(spot, b["doors"], plan.walk + 2.6) or not _clear(spot, things, 1.6):
				continue
			var before_a_gate := false
			for lot: Dictionary in b["lots"]:
				if String(lot["kind"]) in DRIVEN_INTO:
					var from_it: Vector3 = (lot["at"] as Transform3D).affine_inverse() * spot
					before_a_gate = before_a_gate or absf(from_it.x) < float(lot["w"]) * 0.5 + 1.0 and from_it.z < 0.0 and from_it.z > -plan.walk - 2.0
			if not before_a_gate:
				b["trees"].append([spot, -frame.basis.z])


## Where people live in gardens a tree stands wherever there is room for one, all round the block, and
## none before a drive.
func _trees_before_homes(b: Dictionary, own: RandomNumberGenerator, things: Array[Vector3]) -> void:
	var q: PackedVector2Array = b["quad"]
	var drives: Array[Vector3] = []  # (where at the kerb, and to how far on either side as its y)
	for lot: Dictionary in b["lots"]:
		var gate := Villas.gate(lot)
		var out: Vector3 = (lot["at"] as Transform3D) * Vector3(gate.x, 0, 1.0 - plan.walk)
		drives.append(Vector3(out.x, gate.y * 0.5 + 0.5, out.z))
	var on_a_drive := func(at: Vector3) -> bool:
		return drives.any(func(drive: Vector3) -> bool: return Vector2(drive.x - at.x, drive.z - at.z).length() < drive.y)
	b["trees"] = (b["trees"] as Array).filter(func(tree: Array) -> bool: return not on_a_drive.call(tree[0]))
	for lamp: Array in b["lamps"]:
		things.append(lamp[0])
	for k in 4:
		var frame := _frame(q, k)
		var length := q[k].distance_to(q[(k + 1) % 4])
		var places := maxi(1, floori((length - 13.0) / 7.0) + 1)
		for n in places:
			var spot := frame * Vector3(6.5 + (n + own.randf_range(-0.12, 0.12)) * (length - 13.0) / maxi(1, places - 1), 0, 1.0)
			if own.randf() > 0.9 or on_a_drive.call(spot) or not _clear(spot, _avoid, 2.5) or not _clear(spot, b["doors"], plan.walk + 2.6) or not _clear(spot, things, 1.6):
				continue
			if (b["trees"] as Array).all(func(tree: Array) -> bool: return (tree[0] as Vector3).distance_squared_to(spot) > 5.2 * 5.2):
				b["trees"].append([spot, -frame.basis.z])


## A lamp's place on the kerb, moved along it out of the way of a garage's door.
func _aside(frame: Transform3D, along: float, kerb: float, doors: Array[Vector3]) -> Vector3:
	var x := along
	for door in doors:
		var local := frame.affine_inverse() * door
		if absf(local.z - 0.5 - kerb) < 1.0 and absf(local.x - x) < 3.6:
			x = local.x + (3.6 if x >= local.x else -3.6)
	return frame * Vector3(x, 0, 0.5)
