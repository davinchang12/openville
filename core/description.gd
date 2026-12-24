extends RefCounted
## Someone as seen from outside: their shirt, whether they are on foot or in which vehicle,
## and which way they are going. What an officer has before them is one of these (`of`);
## what the police know of who they are after (Wanted.description) is another, put together
## from what each witness saw. "" is what nobody could see.

const FOOT := "foot"
## On foot when the police were told of a car, or the other way round: they might be the
## one only this near to where they were last seen (m).
const NEARBY := 40.0
## The parts of a vehicle that do not make its colour.
const TRIM := ["rubber", "chrome", "dark", "glass"]

var shirt := ""
var ride := ""  # FOOT, or a vehicle's id
var paint := ""  # that vehicle's colour
var going := ""  # "north", "east", "south", "west": not for telling them by


## What anyone looking at the player sees now. In a closed car, not their shirt.
static func of(player: Node3D) -> RefCounted:
	var look: RefCounted = new()
	var car: Node3D = player.vehicle
	if car == null or car.def.get("rider_visible", false):
		look.shirt = GameState.outfit if GameState.outfit != "" else "blue"
	look.ride = FOOT if car == null else car.vehicle_id
	look.paint = "" if car == null else paint_of(car.def)
	var way: Vector3 = player.velocity if car == null else -car.global_transform.basis.z * car.speed
	if Vector2(way.x, way.z).length() > 1.0:
		look.going = ("east" if way.x > 0.0 else "west") if absf(way.x) > absf(way.z) else ("south" if way.z > 0.0 else "north")
	return look


## The colour a vehicle is called by.
static func paint_of(def: Dictionary) -> String:
	for part: Dictionary in def["model"]["parts"]:
		if not TRIM.has(part["color"]):
			return part["color"]
	return ""


func known() -> bool:
	return shirt != "" or ride != ""


func same(other: RefCounted) -> bool:
	return shirt == other.shirt and ride == other.ride and paint == other.paint


## Seen now: this is how they look. (What could not be seen is as it was known.) True:
## that was news, for telling them by.
func update(look: RefCounted) -> bool:
	var was := [shirt, ride, paint]
	if look.shirt != "":
		shirt = look.shirt
	ride = look.ride
	paint = look.paint
	going = look.going
	return was != [shirt, ride, paint]


## Told of how they looked before the police last saw them: only what is not known yet.
func fill_in(look: RefCounted) -> bool:
	if ride == "":
		return update(look)
	if shirt != "" or look.shirt == "":
		return false
	shirt = look.shirt
	return true


## How well someone who looks like this, `gap` m from where they were last seen, fits: 0
## (not them) to 1 (them, as far as anyone knows).
func fits(look: RefCounted, gap: float) -> float:
	var by_shirt := 0.5
	if shirt != "" and look.shirt != "":
		by_shirt = 1.0 if shirt == look.shirt else 0.0
	if ride == look.ride and paint == look.paint:
		if ride == FOOT:
			return by_shirt
		return 1.0 if by_shirt > 0.0 else 0.5  # (the right scooter, someone else's shirt)
	if ride != "" and ride != FOOT and look.ride != FOOT:
		return 0.0  # (another vehicle than the one they are after)
	return by_shirt if gap < NEARBY else 0.0


## As the radio puts it: "in a red shirt, on foot, heading north".
func words() -> String:
	var parts: Array[String] = []
	if shirt != "":
		parts.append(Content.t("suspect_shirt", [Content.t("color_" + shirt)]))
	if ride == FOOT:
		parts.append(Content.t("suspect_on_foot"))
	elif ride != "":
		parts.append(Content.t("suspect_vehicle", [vehicle_words()]))
	if going != "":
		parts.append(Content.t("suspect_going", [Content.t(going)]))
	return ", ".join(parts)


func vehicle_words() -> String:
	return Content.t("vehicle_in_color", [Content.t("color_" + paint), Content.display_name(Content.vehicles[ride]).to_lower()])
