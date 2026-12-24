extends RefCounted
## Someone as seen from outside: their shirt, whether they are on foot or in which vehicle,
## and which way they are going. What an officer has before them is one of these (`of`);
## what the police know of who they are after (Wanted.description) is another, put together
## from what each witness saw. "" is what nobody could see.

const FOOT := "foot"
const NONE := "none"
## How much of being them is left when the hat is not the one (a hat comes off easily).
const OTHER_HAT := 0.6
## On foot when the police were told of a car, or the other way round: they might be the
## one only this near to where they were last seen (m).
const NEARBY := 40.0

var shirt := ""
## A hat: its colour, NONE for a bare head, "" when nobody could see.
var hat := ""
var ride := ""  # FOOT, or a vehicle's id
var paint := ""  # that vehicle's colour
var going := ""  # "north", "east", "south", "west": not for telling them by


## What anyone looking at the player sees now. In a closed car, not their shirt.
static func of(player: Node3D) -> RefCounted:
	var look: RefCounted = new()
	var car: Node3D = player.vehicle
	if car == null or car.def.get("rider_visible", false):
		look.shirt = GameState.seen_in()
		look.hat = GameState.hat if GameState.hat != "" else NONE
	look.ride = FOOT if car == null else car.vehicle_id
	look.paint = "" if car == null else paint_of(car.def, car.paint)
	var way: Vector3 = player.velocity if car == null else -car.global_transform.basis.z * car.speed
	if Vector2(way.x, way.z).length() > 1.0:
		look.going = ("east" if way.x > 0.0 else "west") if absf(way.x) > absf(way.z) else ("south" if way.z > 0.0 else "north")
	return look


## The colour a vehicle is called by: its own (`paint`), or the one all of its kind have.
static func paint_of(def: Dictionary, paint: String) -> String:
	return paint if paint != "" else Content.bodywork(def["model"])


func known() -> bool:
	return shirt != "" or ride != ""


func same(other: RefCounted) -> bool:
	return shirt == other.shirt and hat == other.hat and ride == other.ride and paint == other.paint


## Seen now: this is how they look. (What could not be seen is as it was known.) True:
## that was news, for telling them by.
func update(look: RefCounted) -> bool:
	var was := [shirt, ride, paint]
	var hatted: bool = hat != "" and look.hat != "" and look.hat != hat
	if look.shirt != "":
		shirt = look.shirt
		hat = look.hat
	ride = look.ride
	paint = look.paint
	going = look.going
	return hatted or was != [shirt, ride, paint]


## Told of how they looked before the police last saw them: only what is not known yet.
func fill_in(look: RefCounted) -> bool:
	if ride == "":
		return update(look)
	if shirt != "" or look.shirt == "":
		return false
	shirt = look.shirt
	hat = look.hat
	return true


## How well someone who looks like this, `gap` m from where they were last seen, fits: 0
## (not them) to 1 (them, as far as anyone knows).
func fits(look: RefCounted, gap: float) -> float:
	var by_shirt := 0.5
	if shirt != "" and look.shirt != "":
		by_shirt = 1.0 if shirt == look.shirt else 0.0
		if hat != "" and look.hat != "" and hat != look.hat:
			by_shirt *= OTHER_HAT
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
	if hat != "" and hat != NONE:
		parts.append(Content.t("suspect_hat", [Content.t("color_" + hat)]))
	if ride == FOOT:
		parts.append(Content.t("suspect_on_foot"))
	elif ride != "":
		parts.append(Content.t("suspect_vehicle", [vehicle_words()]))
	if going != "":
		parts.append(Content.t("suspect_going", [Content.t(going)]))
	return ", ".join(parts)


func vehicle_words() -> String:
	return Content.t("vehicle_in_color", [Content.t("color_" + paint), Content.display_name(Content.vehicles[ride]).to_lower()])
