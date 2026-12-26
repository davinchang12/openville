extends Node
## What you wear and what is yours to wear, piece by piece (content/base/clothes), your hair
## and beard, and the ink in your skin. It dresses the player's body (core/humanoid.gd
## `dress`) and tells GameState what others see you in. Buying and choosing go on before a
## mirror: core/dressing.gd.
##
## A piece is written "base.tee:red": what it is and its colour. The colour of your top is
## GameState.outfit, as it was when a shirt was all there was: whoever changes that (a T-shirt
## over a counter, the wardrobe) changes the top here, and saves from then have their shirts.

const Body := preload("res://core/body_mesh.gd")
const Wardrobe := preload("res://core/wardrobe.gd")

const PARTS := ["top", "jacket", "bottom", "shoes", "hat", "glasses"]
## What you are never without.
const NEEDED := ["top", "bottom", "shoes"]
const START := {"top": "base.shirt:blue", "bottom": "base.jeans:denim", "shoes": "base.boots:dark"}
const PLAIN_TOP := "base.tee"
const PATTERNS := {"stripes": 1, "dots": 2, "checks": 3, "sunset": 4, "leaves": 5}
const SHOWS := {"dark": Color("1c1c1f")}  # (black shoes are not as black as the palette's)

const CUTS := ["curls", "short", "crop", "textured", "swept", "slick", "afro", "dreads", "knot", "pixie", "bob", "long", "bangs", "waves", "ringlets", "braids", "tail", "plait", "bun", "crest", "shaved"]
const HAIR_COLORS := {"brown": Color("3a2619"), "dark": Color("17120f"), "black_brown": Color("241a14"), "chestnut": Color("5f3420"), "blond": Color("b58a4e"), "copper": Color("9c4a22"),
	"silver": Color("a9a8a4"), "teal": Color("1f7a78"), "pink": Color("c65a86"), "violet": Color("5b3f8c")}
const BEARDS := {"none": 0.0, "stubble": 0.25, "short": 0.6, "full": 0.95}
const PLACES := ["left_arm", "right_arm", "back", "neck"]
const HAIR := {"cut": "curls", "color": "black_brown", "beard": "stubble"}

## part -> the piece you have on.
var worn := START.duplicate()
var owned: Array[String] = []
var hair := HAIR.duplicate()
## Place -> which of the motifs, from 1; 0: none.
var ink := {"left_arm": 0, "right_arm": 0, "back": 0, "neck": 0}
## The same three as you try them before a mirror, over what is yours: {"worn": {}, "hair":
## {}, "ink": {}, "bare": true}. {} with no mirror about.
var trying := {}
var motifs: Array = []

var _world: Node
var _sheet: ImageTexture


## What whoever you are began in (core/leads.gd), and their hair.
func _start() -> Dictionary:
	return Content.kinds("leads").get(GameState.who, {}).get("wears", START)


func _hair() -> Dictionary:
	return Content.kinds("leads").get(GameState.who, {}).get("hair", HAIR)


## You are somebody else, and what they have on comes in a moment (`restore`): nobody is
## dressed in half of each, for every new outfit is a mesh to make.
var waits := false


func setup(world: Node) -> void:
	_world = world
	var drawn: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/base/motifs.json"))
	motifs = drawn["motifs"]
	var image := Image.new()
	image.load_png_from_buffer(Marshalls.base64_to_raw(drawn["sheet"]))
	_sheet = ImageTexture.create_from_image(image)
	GameState.changed.connect(_follow_the_shirt)
	restore({})


static func piece(id: String, color: String) -> String:
	return id + ":" + color


static func def_of(of: String) -> Dictionary:
	return Content.kinds("clothes").get(of.get_slice(":", 0), {})


static func color_of(of: String) -> String:
	return of.get_slice(":", 1)


static func exists(of: String) -> bool:
	return color_of(of) in def_of(of).get("colors", [])


## "Striped T-shirt, red".
static func words(of: String) -> String:
	return Content.t("piece_in_color", [Content.display_name(def_of(of)), Content.t("color_" + color_of(of))])


func owns(of: String) -> bool:
	return of in owned


## Yours from now on.
func keep(of: String) -> void:
	if not owns(of):
		owned.append(of)


## Put it on. (A top through GameState: that is where the police and the shops look.)
func wear(of: String) -> void:
	keep(of)
	var part := String(def_of(of)["part"])
	worn[part] = of
	if part == "top":
		GameState.wear(color_of(of))
	else:
		_tell()
		GameState.changed.emit()
	dress()


func take_off(part: String) -> void:
	if part in NEEDED or not worn.has(part):
		return
	worn.erase(part)
	_tell()
	GameState.changed.emit()
	dress()


## More in your wardrobe than plain shirts?
func has_choice() -> bool:
	return owned.any(func(one: String) -> bool: return not one in _start().values() and not one.begins_with(PLAIN_TOP + ":"))


func _tell() -> void:
	GameState.over = color_of(worn["jacket"]) if worn.has("jacket") else ""
	GameState.hat = color_of(worn["hat"]) if worn.has("hat") else ""


## The shirt was changed by somebody else: it is on, and it is yours.
func _follow_the_shirt() -> void:
	if waits:
		return
	var color := GameState.outfit if GameState.outfit != "" else "blue"
	if color_of(worn["top"]) == color:
		return
	var top := piece("base.shirt" if color == "blue" else PLAIN_TOP, color)
	for one in owned:
		if color_of(one) == color and def_of(one)["part"] == "top":
			top = one
	worn["top"] = top
	keep(top)
	dress()


# --- On the body ---------------------------------------------------------------------------

func dress() -> void:
	var on: Dictionary = worn.merged(trying.get("worn", {}), true)
	var cut: Dictionary = hair.merged(trying.get("hair", {}), true)
	var drawn: Dictionary = ink.merged(trying.get("ink", {}), true)
	_world.player.body().dress(look(on, cut, drawn, trying.get("bare", false)).merged({"motifs": _sheet}))


## All of that in the terms of core/humanoid.gd. ("": that part is off.)
static func look(on: Dictionary, cut: Dictionary, drawn: Dictionary, bare := false) -> Dictionary:
	var top := def_of(on["top"])
	var bottom := def_of(on["bottom"])
	var jacket: bool = String(on.get("jacket", "")) != "" and not bare
	var shirt := Content.color(color_of(on["top"]))
	var out := {"legs": String(bottom["legs"]), "head": cut["cut"], "hat": "", "glasses": "", "dark": false, "belt": false, "sandals": false, "top": "bare" if bare else top_of(top)}
	var colors := {"top_color": Content.color(color_of(on["jacket"])) if jacket else shirt, "under_color": shirt,
		"bottom_color": Content.color(color_of(on["bottom"])), "shoe_color": SHOWS.get(color_of(on["shoes"]), Content.color(color_of(on["shoes"]))),
		"hair_color": HAIR_COLORS[cut["color"]], "pattern_color": Content.color(String(top.get("print_color", "white")))}
	if jacket:
		out["top"] = String(def_of(on["jacket"]).get("shape", "jacket"))
	if String(on.get("hat", "")) != "":
		out["hat"] = def_of(on["hat"])["shape"]
		colors["cloth_color"] = Content.color(color_of(on["hat"]))
	if String(on.get("glasses", "")) != "":
		out["glasses"] = def_of(on["glasses"])["shape"]
		colors["frame_color"] = Content.color(color_of(on["glasses"]))
		out["dark"] = def_of(on["glasses"]).get("dark", false)
	# (What is printed on a shirt here is a pattern: core/person.gdshader has it for you alone.)
	var style: int = Body.TOPS[out["top"]]["style"]
	return out.merged({"style": 1 if style == 7 else style, "pattern": 0 if bare else PATTERNS.get(top.get("print", ""), 0), "colors": colors, "beard": BEARDS[cut["beard"]],
		"clipped": 0.0 if cut["cut"] in Wardrobe.LONG or cut["cut"] in ["shaved", "afro"] else 0.45 if cut["cut"] in ["tail", "bun", "plait", "pixie"] else 1.0,
		"inked": Vector4(drawn["left_arm"], drawn["right_arm"], drawn["back"], drawn["neck"])})


## Which of core/body_mesh.gd TOPS a top is.
static func top_of(def: Dictionary) -> String:
	if def["cut"] == "shirt":
		return "long_shirt" if def.get("sleeves", "") == "long" else "palm" if def.get("print", "") == "leaves" else "shirt"
	return "tee"


# --- Kept --------------------------------------------------------------------------------------

func save() -> Dictionary:
	if worn == _start() and owned.size() <= _start().size() and hair == _hair() and ink.values().max() == 0:
		return {}
	return {"worn": worn.duplicate(), "owned": Array(owned), "hair": hair.duplicate(), "ink": ink.duplicate()}


## (A save from before, or with something in it that is no longer made: the shirts it had, and
## the rest as you started.)
func restore(data: Dictionary) -> void:
	waits = false
	trying = {}
	worn = _start().duplicate()
	owned.assign(_start().values())
	var kept: Variant = data.get("owned", [])
	if kept is Array:
		for one: Variant in kept:
			if exists(String(one)):
				keep(String(one))
	for color in GameState.wardrobe:
		if not owned.any(func(one: String) -> bool: return color_of(one) == color and def_of(one)["part"] == "top"):
			keep(piece(PLAIN_TOP, color))
	var on: Variant = data.get("worn", {})
	if on is Dictionary:
		for part: String in PARTS:
			if exists(String(on.get(part, ""))) and def_of(String(on[part]))["part"] == part:
				worn[part] = String(on[part])
	hair = _hair().duplicate()
	var cut: Variant = data.get("hair", {})
	if cut is Dictionary:
		for key: String in hair:
			var known: Array = {"cut": CUTS, "color": HAIR_COLORS.keys(), "beard": BEARDS.keys()}[key]
			if cut.get(key) in known:
				hair[key] = cut[key]
	var drawn: Variant = data.get("ink", {})
	for place: String in PLACES:
		ink[place] = clampi(int(drawn.get(place, 0)), 0, motifs.size()) if drawn is Dictionary else 0
	_tell()
	_follow_the_shirt()
	dress()
