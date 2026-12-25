extends Node3D
## Going after animals, with a camera or with a rifle, and the book kept of it (the journal
## on the phone, core/phone_journal.gd). The ranger's hut (core/ranger_hut.gd) sells the
## licence, buys what you bring and has your trophies on its wall.
##
## By picture: every one the phone's camera takes is looked at (`picture_taken`): is there an
## animal in it, how large, how well in the frame, does it face you, and what is it doing.
## The best picture of each kind is kept in the book and the ranger pays for it, more for a
## better one later.
##
## By rifle: what may be shot is up to the kind (content/**/animals, "hunt"): its season, or
## protected altogether; never in town, and never without a licence. Anything else is a crime
## for whoever sees it (core/crimes.gd "poaching"), and a ranger in earshot of it has a fine
## waiting. What you shot rightly you put your tag on (E); a clean shot makes it worth more.

const Signs := preload("res://core/animal_signs.gd")
const Hut := preload("res://core/ranger_hut.gd")
const Missions := preload("res://core/missions.gd")
const Animal := preload("res://core/animal.gd")
const Wind := preload("res://core/wind.gd")

const LICENCE_PRICE := 120
const LICENCE_DAYS := 30
const FINE := 250
## Tags a licence comes with: so many animals before you go back to the hut.
const TAGS := 6
## How far the ranger hears a shot (m).
const RANGER_HEARS := 700.0
## As light as this it goes in the bag; heavier, and it is fetched where it lies (health).
const CARRIED := 40.0
## What each shot after the first takes off, and the least that is left.
const WASTE := 0.22
const LEAST := 0.35
const IN_THE_HEAD := 1.15
## A picture of an animal further off than this shows a dot (m).
const PICTURE_FAR := 240.0
## What a perfect picture of a kind is worth, by how hard it is to come near one.
const PICTURE_PAYS := Vector2(12.0, 90.0)
## How much of a picture's grade is in what the animal does.
const DOING := {&"flee": 1.0, &"fly": 1.0, &"attack": 1.0, &"warn": 1.0, &"stalk": 1.0, &"graze": 0.86, &"drink": 0.9,
	&"swim": 0.88, &"alert": 0.86, &"wander": 0.84, &"sit": 0.8, &"stand": 0.78, &"lie": 0.72, &"down": 0.1, &"thrown": 0.1}
const WINDS := ["north", "north_east", "east", "south_east", "south", "south_west", "west", "north_west"]
const LOOK := 0.5


## What there is to be had from an animal that is yours: put your tag on it.
class Prize:
	var hunting: Node
	var animal: Node3D
	## What it will fetch, 0 to 1 and a little over.
	var quality := 1.0
	var tagged := false

	func can_interact(player: Node) -> bool:
		return not tagged and player.vehicle == null and hunting.bag.size() < hunting.TAGS

	func interact() -> void:
		hunting.take(self)


signal changed

var world: Node
var wildlife: Node
var signs: Signs
var hut: Hut
## The last day the licence is good for (-1: none).
var licence := -1
## Fines waiting for you at the hut.
var wrongs := 0
## What you have shot and not sold: {"kind", "worth"}.
var bag: Array[Dictionary] = []
## What you know of each kind: {"photo": best grade (0-100), "paid": the grade paid for,
## "shot": how many, "best": the best one (%)}.
var book: Dictionary = {}
var _seeds: CPUParticles3D
var _look := 0.0


func setup(p_world: Node) -> void:
	world = p_world
	wildlife = world.get_node("Wildlife")
	signs = Signs.new()
	add_child(signs)
	signs.setup(world)
	hut = Hut.new()
	add_child(hut)
	hut.setup(world, self)
	_seeds = _drifting()
	add_child(_seeds)


func save() -> Dictionary:
	return {"licence": licence, "wrongs": wrongs, "bag": bag, "book": book}


func restore(data: Dictionary) -> void:
	licence = int(data.get("licence", -1))
	wrongs = int(data.get("wrongs", 0))
	bag.clear()
	for one: Dictionary in data.get("bag", []):
		if knows(one["kind"]):
			bag.append({"kind": one["kind"], "worth": int(one["worth"])})
	book.clear()
	for kind: String in data.get("book", {}):
		if knows(kind):
			var page := _page(kind)
			for what: String in page:
				page[what] = int(data["book"][kind].get(what, 0))
	signs.clear()
	hut.hang_trophies()
	changed.emit()


static func knows(kind: String) -> bool:
	return Content.kinds("animals").has(kind)


func _page(kind: String) -> Dictionary:
	if not book.has(kind):
		book[kind] = {"photo": 0, "paid": 0, "shot": 0, "best": 0}
	return book[kind]


func came_by(herd: Dictionary) -> void:
	signs.came_by(herd)


# --- What is allowed -------------------------------------------------------------------------

func licensed() -> bool:
	return licence >= world.day_night.day


## Is this kind in season today? (From one month to another, over the new year if need be.)
func in_season(def: Dictionary) -> bool:
	var hunt: Dictionary = def.get("hunt", {})
	if not hunt.has("season"):
		return false
	var month: int = world.day_night.date()["month"]
	var from := int(hunt["season"][0])
	var to := int(hunt["season"][1])
	return month >= from and month <= to if from <= to else month >= from or month <= to


## Why this one may not be shot here and now: "protected", "town", "season", "licence", or
## "" when it may.
func forbids(def: Dictionary, at: Vector3) -> String:
	if def.get("hunt", {}).get("protected", false):
		return "protected"
	if not wildlife.away_from_town(at):
		return "town"
	if not in_season(def):
		return "season"
	return "" if licensed() else "licence"


# --- By rifle --------------------------------------------------------------------------------

## An animal is dead (core/wildlife.gd), and `by` whom. Nobody has done wrong who had to: one
## that was going for you may be shot at any time of year.
func fell(one: Animal, by: Node3D) -> void:
	if by == null or not by.is_in_group("player") or one.last_part == &"car":
		return
	if one.went_for_you:
		return
	var why := forbids(one.def, one.global_position)
	if why != "":
		GameState.notify(Content.t("hunt_no_" + why, [Content.display_name(one.def)]))
		GameState.report_crime("poaching", one.global_position, by)
		if hut.heard_from(one.global_position, RANGER_HEARS):
			wrongs += 1
			changed.emit()
		return
	var prize := Prize.new()
	prize.hunting = self
	prize.animal = one
	prize.quality = maxf(LEAST, 1.0 - WASTE * maxi(0, one.shots - 1)) * (IN_THE_HEAD if one.last_part == &"head" and one.shots <= 1 else 1.0)
	one.prize = prize
	one.add_to_group("interactable")
	if bag.size() >= TAGS:
		GameState.notify(Content.t("hunt_bag_full"))


## Your tag on it: a small one goes in the bag, a large one is fetched.
func take(prize: Prize) -> void:
	var one: Animal = prize.animal
	prize.tagged = true
	var worth := roundi(float(one.def["hunt"]["worth"]) * one.size * prize.quality)
	bag.append({"kind": one.kind, "worth": worth})
	var page := _page(one.kind)
	page["shot"] += 1
	page["best"] = maxi(page["best"], roundi(minf(1.0, prize.quality) * 100.0))
	GameState.notify(Content.t("hunt_tagged" if prize.quality < 1.0 else "hunt_clean", [Content.display_name(one.def), GameState.format_money(worth)]))
	Audio.play_at("sounds/pick_up.wav", one.global_position, -6.0)
	if float(one.def["health"]) < CARRIED:
		wildlife.take_in(one)
	else:
		one.add_child(_tag(one.to_local(one.collar())))
	hut.hang_trophies()
	changed.emit()


## The orange strip on one that is spoken for.
static func _tag(at: Vector3) -> MeshInstance3D:
	var strip := BoxMesh.new()
	strip.size = Vector3(0.035, 0.09, 0.012)
	strip.material = Content.material("orange", "plastic")
	var tag := MeshInstance3D.new()
	tag.mesh = strip
	tag.position = at + Vector3(0.0, 0.1, 0.0)
	tag.visibility_range_end = 25.0
	return tag


# --- By picture ------------------------------------------------------------------------------

## How good a picture this is of that animal: 0 (it is not in it) to 1.
static func grade(p_world: Node, taken: Dictionary, one: Animal) -> float:
	var at := one.middle()
	if not one.visible or not Missions.in_picture(p_world, taken, at, PICTURE_FAR):
		return 0.0
	var from: Transform3D = taken["from"]
	var seen := from.affine_inverse() * at
	var up := tan(deg_to_rad(float(taken["fov"]) * 0.5)) * -seen.z
	# (How much of the picture's height it would fill lying along it.)
	var long := maxf(one.body.shape.length, one.body.shape.height) * one.size
	var share := long / (2.0 * up)
	var size_of := smoothstep(0.0, 0.3, share) * (1.0 - 0.4 * smoothstep(1.2, 2.0, share))
	var aside := maxf(absf(seen.x) / (up * float(taken["aspect"])), absf(seen.y) / up)
	var faces := (-one.global_basis.z).dot((from.origin - at).normalized())
	return size_of * lerpf(1.0, 0.65, aside) * lerpf(0.5, 1.0, smoothstep(-0.8, 0.35, faces)) * float(DOING.get(one.what_it_does(), 0.8))


## Stars out of five for a grade in the book.
static func stars(photo: int) -> int:
	return clampi(ceili(photo / 18.0), 0, 5)


func picture_taken(from: Transform3D, fov: float, aspect: float) -> void:
	var taken := {"from": from, "fov": fov, "aspect": aspect}
	var best: Animal = null
	var most := 0.0
	for one: Animal in Nearby.along(&"animal", from.origin, from.origin - from.basis.z * PICTURE_FAR, 80.0):
		var good := grade(world, taken, one)
		if good > most:
			most = good
			best = one
	var photo := roundi(most * 100.0)
	if best == null or photo < 4:
		return
	var page := _page(best.kind)
	var title := Content.display_name(best.def)
	if photo > page["photo"]:
		page["photo"] = photo
		GameState.notify(Content.t("photo_animal_best", [title, stars(photo)]))
		changed.emit()
	else:
		GameState.notify(Content.t("photo_animal", [title, stars(photo)]))


## What the ranger gives for the pictures not paid for yet.
func pictures_worth() -> int:
	var sum := 0.0
	for kind: String in book:
		var def: Dictionary = Content.kinds("animals")[kind]
		var shy := clampf(float(def["keeps_off"]) / 34.0 + (0.8 if def.has("attack") else 0.0), 0.0, 1.0)
		sum += lerpf(PICTURE_PAYS.x, PICTURE_PAYS.y, shy) * maxi(0, book[kind]["photo"] - book[kind]["paid"]) * 0.01
	return roundi(sum)


# --- At the hut ------------------------------------------------------------------------------

func bag_worth() -> int:
	var sum := 0
	for one in bag:
		sum += int(one["worth"])
	return sum


## What there is to do at the counter just now: [what, credits], what comes first first.
func offers() -> Array[Array]:
	var out: Array[Array] = []
	if wrongs > 0:
		out.append(["fine", wrongs * FINE])
		return out
	if not bag.is_empty():
		out.append(["bag", bag_worth()])
	if pictures_worth() > 0:
		out.append(["pictures", pictures_worth()])
	if not licensed():
		out.append(["licence", LICENCE_PRICE])
	out.append(["tip", 0])
	return out


## Goes through with one of them. False: you cannot pay for it.
func deal(what: String) -> bool:
	match what:
		"fine":
			if not GameState.try_spend(wrongs * FINE):
				return false
			wrongs = 0
		"licence":
			if not GameState.try_spend(LICENCE_PRICE):
				return false
			licence = world.day_night.day + LICENCE_DAYS
		"bag":
			GameState.earn(bag_worth())
			bag.clear()
		"pictures":
			GameState.earn(pictures_worth())
			for kind: String in book:
				book[kind]["paid"] = book[kind]["photo"]
	changed.emit()
	return true


# --- Wind and weather ------------------------------------------------------------------------

## The way something goes, in words of the player's language.
static func compass(way: Vector3) -> String:
	return Content.t("wind_" + WINDS[posmod(roundi(atan2(way.x, -way.z) / (TAU / 8.0)), 8)])


## "Light wind from the west."
func wind_text() -> String:
	return wind_words(Wind.now)


## The same of any wind (core/wind.gd).
static func wind_words(wind: Vector3) -> String:
	var hard := wind.length()
	return Content.t("wind_light" if hard < 0.4 else "wind_fair" if hard < 0.75 else "wind_strong", [compass(-wind)])


## Going low outside, you see it: seeds that drift where the wind goes.
func _process(delta: float) -> void:
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK
	var player: Node3D = world.player
	var out: bool = player.crouching and player.vehicle == null and wildlife.habitat(player.global_position.x, player.global_position.z) != &"street"
	_seeds.emitting = out
	if out:
		var wind := Wind.now
		_seeds.global_position = player.global_position + Vector3.UP * 0.9 - wind.normalized() * 3.0
		_seeds.direction = wind.normalized()
		_seeds.initial_velocity_min = 0.6 + wind.length() * 1.6
		_seeds.initial_velocity_max = 1.0 + wind.length() * 2.4


func _drifting() -> CPUParticles3D:
	var seeds := CPUParticles3D.new()
	seeds.amount = 14
	seeds.lifetime = 5.0
	seeds.emitting = false
	seeds.local_coords = false
	seeds.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	seeds.emission_box_extents = Vector3(4.0, 0.8, 4.0)
	seeds.spread = 9.0
	seeds.gravity = Vector3(0.0, -0.04, 0.0)
	seeds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fluff := QuadMesh.new()
	fluff.size = Vector2(0.035, 0.035)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	look.albedo_color = Color(1.0, 0.99, 0.93, 0.75)
	look.albedo_texture = _soft_dot()
	fluff.material = look
	seeds.mesh = fluff
	return seeds


static func _soft_dot() -> Texture2D:
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	var dot := GradientTexture2D.new()
	dot.gradient = fade
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 16
	dot.height = 16
	return dot
