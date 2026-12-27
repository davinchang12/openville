extends RefCounted
## Who somebody is to look at when no file says: how they are built, their hair, and what they
## would wear where they are met, in this weather. All of it follows from a few numbers of
## their own, so the same person looks the same wherever they are met.
##
## What comes out is a Dictionary that core/body_mesh.gd (`of`, `skin`) and core/humanoid.gd
## (its colours) read:
##   "woman", "weight", "broad" (-1 to 1), "size", "age" (0 to 1), "skull" (Vector2), "figure"
##   "legs", "top", "head", "hat", "glasses", "dark", "belt", "sandals", "face"
##   "beard" (how dense), "clipped", "style" (see `looks` in core/person.gdshader)
##   "colors" {the name of a colour in the shader: Color}

const Body := preload("res://core/body_mesh.gd")

const HAIR_COLORS := [Color("1a1410"), Color("241a14"), Color("3a2619"), Color("5a3a22"), Color("15110f"), Color("6b3a1f"), Color("8a6238"), Color("a9a49c")]
const SHOE_COLORS := [Color("d8d5cd"), Color("1c1c1f"), Color("5a4030"), Color("3a4658"), Color("b8b2a6"), Color("7a2a26")]
## What goes with a shirt: the colour of a stripe, a print or a check on it, or what is under it.
const BESIDE := [Color("e6e0d2"), Color("22242b"), Color("c9552f"), Color("2f5d73"), Color("d8a93f"), Color("6f7f5a")]
const LOUD := [Color("e8601c"), Color("c4d62e")]
## What batik is dyed: the ground, and what is drawn on it.
const BATIK := [[Color("4a2a1c"), Color("d9b77a")], [Color("1f2c4a"), Color("e0cfa4")], [Color("6b2420"), Color("e3c48a")], [Color("e0d4b8"), Color("5a3423")], [Color("20403c"), Color("d8c79a")], [Color("2a2422"), Color("b98a4e")], [Color("7a4a2a"), Color("1f1a18")]]
## Jackets for the road (the body and the shoulders of each), helmets for work, and headscarves.
const ROAD := [[Color("1f5f5b"), Color("d8d5cd")], [Color("22242b"), Color("c9552f")], [Color("5c2430"), Color("22242b")], [Color("24365c"), Color("d8a93f")], [Color("3a3d42"), Color("3e7fa8")]]
const HARD := [Color("e8b923"), Color("ece9e0"), Color("d9631e"), Color("2f6db5")]
const SCARVES := [Color("5b3a6e"), Color("c9a39a"), Color("24365c"), Color("e4dccb"), Color("7f8f78"), Color("26262b"), Color("6b2a35"), Color("b98a3c"), Color("8f86a8"), Color("8a6a52"), Color("4f7f86")]
const FELT := Color("17161a")
const SUITS := [Color("24304a"), Color("33353b"), Color("1c1c21"), Color("5a5148"), Color("4a5260")]

## Whether a woman -> how they have their hair. (The grey have less of a choice: OLD.)
const HAIR := {
	false: ["short", "crop", "textured", "swept", "curls", "short", "slick", "textured", "afro", "dreads", "knot", "shaved", "crop", "thin", "curls", "short"],
	true: ["long", "bob", "tail", "bun", "waves", "curls", "pixie", "bangs", "plait", "ringlets", "braids", "long", "afro", "tail", "waves", "bob"]}
const OLD := {false: ["thin", "short", "shaved", "slick", "thin", "swept"], true: ["bob", "bun", "pixie", "curls", "bun"]}
## Hair that covers the ears and the neck.
const LONG := ["bob", "long", "waves", "bangs", "ringlets", "braids", "dreads"]

## Where they are met -> what they have on, men and women: tops, then legs. What is there twice
## is seen twice as often. WARM is instead of the first when it is cold or wet, or late.
const WEARS := {
	"street": {
		false: [["tee", "printed", "boxy", "raglan", "polo", "shirt", "rolled", "open_shirt", "striped", "tank", "plaid", "hoodie", "denim_jacket"], ["trousers", "slim", "wide", "cargo", "shorts", "trousers"]],
		true: [["fitted", "tank", "boxy", "blouse", "striped", "dress", "sun_dress", "printed", "open_shirt", "denim_jacket", "long_tee", "tee"], ["slim", "wide", "skirt", "trousers", "shorts", "leggings"]]},
	"office": {
		false: [["smart", "suit", "rolled", "smart", "polo", "blazer", "long_shirt", "suit"], ["trousers", "slim", "trousers"]],
		true: [["blouse", "blazer", "dress", "blouse", "fitted", "sweater"], ["slim", "skirt", "wide", "trousers"]]},
	"night": {
		false: [["jacket", "printed", "open_shirt", "palm", "tee", "denim_jacket", "rolled", "boxy", "blazer"], ["slim", "trousers", "slim", "wide"]],
		true: [["sun_dress", "tank", "dress", "jacket", "fitted", "blouse", "denim_jacket"], ["skirt", "slim", "leggings", "wide", "skirt"]]},
	"beach": {
		false: [["palm", "tank", "tee", "open_shirt", "printed", "palm", "striped", "polo"], ["shorts", "shorts", "shorts", "cargo", "wide"]],
		true: [["sun_dress", "tank", "fitted", "open_shirt", "sun_dress", "striped"], ["shorts", "skirt", "shorts", "wide"]]},
	"swim": {
		false: [["bare", "bare", "tank", "bare", "palm"], ["shorts"]],
		true: [["tank", "sun_dress", "fitted", "tank"], ["shorts", "shorts", "skirt"]]},
	"work": {
		false: [["work_vest", "tee", "plaid", "dungarees", "long_tee", "hoodie", "work_vest", "denim_jacket", "dungarees"], ["cargo", "trousers", "cargo", "trousers"]],
		true: [["work_vest", "tee", "plaid", "long_tee", "dungarees", "hoodie", "denim_jacket"], ["cargo", "trousers", "slim"]]},
	"gym": {
		false: [["tank", "tee", "boxy", "tank", "raglan", "hoodie"], ["shorts", "shorts", "cargo", "shorts"]],
		true: [["tank", "fitted", "tee", "tank", "long_tee"], ["leggings", "leggings", "shorts", "leggings"]]},
	"home": {
		false: [["tee", "polo", "plaid", "sweater", "raglan", "shirt", "hoodie", "striped", "tank"], ["trousers", "shorts", "wide", "cargo"]],
		true: [["tee", "blouse", "dress", "sweater", "striped", "long_tee", "tank", "sun_dress"], ["slim", "trousers", "leggings", "skirt", "wide"]]},
	"jakarta": {
		false: [["batik", "tee", "polo", "koko", "ride_jacket", "shirt", "batik_long", "boxy", "printed", "ride_jacket", "striped", "polo"], ["trousers", "slim", "trousers", "trousers", "wide", "shorts"]],
		true: [["blouse", "batik_blouse", "tee", "long_tee", "striped", "batik", "ride_jacket", "boxy", "dress", "polo"], ["slim", "trousers", "wide", "long_skirt", "skirt", "trousers"]]},
}
const WARM := {false: ["hoodie", "jacket", "denim_jacket", "sweater", "plaid", "long_tee", "blazer", "hoodie"], true: ["hoodie", "denim_jacket", "sweater", "jacket", "long_tee", "blazer", "open_shirt"]}
## How dark it is in the evening before somebody dresses for it (the hour, from and to).
const LATE := [20.0, 6.0]
const HATS := {"street": ["", "", "", "", "ball_cap", "", "beanie"], "beach": ["bucket", "", "brim", "ball_cap", ""], "work": ["ball_cap", "hard_hat", "", "beanie", "hard_hat", ""], "home": ["", "", "", "ball_cap", ""], "jakarta": ["", "", "", "ball_cap", ""]}
## What some have on their backs.
const BAGS := {"street": ["", "", "pack", "", "", "sling", ""], "office": ["", "", "sling", "", "pack"], "night": ["", "", "", "sling"], "home": ["", "", "", "", "pack"], "jakarta": ["", "pack", "", "", "sling", ""]}
const GLASSES := {"street": ["", "", "round", "", "square", "", "", "shades", ""], "office": ["", "square", "", "round", ""], "beach": ["shades", "", "shades", "", ""], "gym": [""]}

## How the top of a service's uniform is made, by its color: a medic's scrubs, with hair and no
## cap, and a firefighter's coat. Any other is an officer's.
const SERVES := {"wall_white": "scrubs", "mustard": "coat"}


## who: the Humanoid; its `_own` are the dice, its `build` what a file says of them.
static func of(who: Node3D) -> Dictionary:
	var build: Dictionary = who.build
	var uniform: bool = who.cap != ""
	var woman: bool = build.get("woman", who.hijab or who._own(1, 100) < (30 if uniform else 48))
	var weight: float = build.get("weight", who._own(2, 9) / 4.0 - 1.0)
	var age: float = build.get("age", pow(who._own(18, 12) / 11.0, 1.6) if who._dressed.is_empty() else 0.25)
	var out := {"woman": woman, "weight": weight, "age": age, "broad": build.get("broad", who._own(21, 9) / 4.0 - 1.0),
		"size": build.get("size", (0.893 if woman else 0.950) + who._own(3, 12) * 0.0095 - 0.02 * maxf(0.0, age - 0.6)),
		"skull": Vector2(who._own(22, 7) / 3.0 - 1.0, who._own(23, 7) / 3.0 - 1.0),
		"face": build.get("face", who._own(20, 30))}
	var heavy := maxf(0.0, weight)
	out["figure"] = Vector4(heavy * (0.020 if woman else 0.034) * (0.6 + 0.6 * age) + 0.012 * age * (0.3 + heavy),
			0.004 * float(out["broad"]) + (0.005 * who._own(24, 3) if woman else 0.0), (0.008 if woman else 0.002) * (0.6 + weight), 0.0)

	var top := "tee"
	var legs := "trousers"
	var hat := ""
	var shades := ""
	var bag := ""
	var head: String = HAIR[woman][who._own(9, HAIR[woman].size())] if age < 0.7 else OLD[woman][who._own(9, OLD[woman].size())]
	var where: String = "swim" if who.beach else who.wardrobe
	if uniform:
		top = SERVES.get(who.shirt, "uniform") if not who.helmet else "uniform_long"
		out["belt"] = top == "uniform"
		if top != "scrubs":
			head = ["bun", "tail"][who._own(9, 2)] if woman else ["crop", "short"][who._own(9, 2)]
			if who.helmet:
				head = "crop"
			else:
				hat = "cap"
	else:
		var sets: Array = WEARS.get(where, WEARS["street"])[woman]
		var tops: Array = WARM[woman] if who.warmly and where not in ["swim", "work", "gym"] else sets[0]
		top = tops[who._own(6, tops.size())]
		legs = sets[1][who._own(8, (sets[1] as Array).size())]
		if who.warmly and where != "gym" and legs in ["shorts", "skirt"]:
			legs = "slim"
		if who.hijab:
			top = ["tunic", "tunic", "long_shirt", "tunic", "batik_long" if where == "jakarta" else "long_shirt"][who._own(6, 5)]
			legs = "tunic" if top == "tunic" and who._own(8, 2) == 0 else "long_skirt" if who._own(8, 3) < 2 else "wide"
			if where == "gym":
				top = "long_shirt"
				legs = "wide"
		elif top == "dress" or top == "sun_dress":
			legs = "skirt" if who._own(8, 3) < 2 else "long_skirt"
		if age > 0.75 and legs in ["leggings", "shorts"] and where != "swim":
			legs = "trousers"
		var hats: Array = HATS.get(where, [""] if where != "swim" else HATS["beach"])
		var panes: Array = GLASSES.get(where, GLASSES["street"] if where != "swim" else GLASSES["beach"])
		if not who.hijab:
			hat = hats[who._own(25, hats.size())]
			if hat == "" and who.warmly and where != "gym" and who._own(26, 5) == 0:
				hat = "beanie"
			if top == "koko" and who._own(25, 3) > 0:
				hat = "peci"
			if hat != "" and head in ["afro", "knot", "crest", "bun"]:
				hat = ""
		shades = panes[who._own(27, panes.size())]
		var bags: Array = BAGS.get(where, [""])
		if age < 0.75 and top not in ["hoodie", "work_vest"]:
			bag = bags[who._own(34, bags.size())]
	if who.hijab:
		head = "hijab"
	for key: String in ["top", "legs", "head", "hat", "belt", "bag"]:
		if build.has(key):
			out[key] = build[key]
	out.merge({"bag": bag if build.is_empty() else "", "top": top, "legs": legs, "head": head, "hat": hat, "sandals": where in ["swim", "beach"] and who._own(28, 3) < 2,
		"glasses": build.get("glasses", {"": "", "shades": "square"}.get(shades, shades)), "dark": build.get("dark", shades == "shades")})
	head = out["head"]
	top = out["top"]
	var beard: float = 0.0 if woman else build.get("beard", [0.0, 0.0, 0.25, 0.95, 0.12, 0.0, 0.7][who._own(12, 7)])
	out["beard"] = beard
	# (How far the hair over his temples has gone back.)
	out["temples"] = 0.0 if woman else clampf((age - 0.25) * 1.1, 0.0, 0.75) * who._own(33, 5) / 4.0
	out["clipped"] = 0.0 if head in LONG or head in ["hijab", "afro"] else 0.75 if head == "thin" else 0.3 if head == "shaved" else 0.45 if woman and not uniform else 1.0
	out["style"] = Body.TOPS[top]["style"]

	var shirt := Content.color(who.shirt)
	var beside: Color = BESIDE[who._own(29, BESIDE.size())]
	if absf(beside.get_luminance() - shirt.get_luminance()) < 0.16:
		beside = BESIDE[0] if shirt.get_luminance() < 0.45 else BESIDE[1]
	if out["style"] == 12:
		beside = LOUD[who._own(29, 2)]
	var bottom := Content.color(who.pants)
	if out["legs"] == "tunic" or (out["legs"] in ["skirt", "long_skirt"] and top in ["dress", "sun_dress"]):
		bottom = shirt if out["legs"] != "tunic" else bottom
	elif not uniform and build.is_empty():
		# (No two pairs of jeans have been washed as often.)
		bottom = bottom.lightened([0.0, 0.10, 0.24, 0.0][who._own(30, 4)]) if bottom.get_luminance() < 0.4 else bottom.darkened([0.0, 0.12, 0.28][who._own(30, 3)])
	var grey: bool = age > 0.72
	out["colors"] = {"skin_color": Content.color(who.skin), "top_color": shirt, "bottom_color": bottom, "other_color": beside, "under_color": BESIDE[0] if shirt.get_luminance() < 0.6 else BESIDE[1],
		"hair_color": HAIR_COLORS[-1] if grey else HAIR_COLORS[who._own(10, HAIR_COLORS.size() - 1)], "shoe_color": SHOE_COLORS[1 if uniform else who._own(11, SHOE_COLORS.size())],
		"cloth_color": Content.color(who.cap) if uniform else SCARVES[who._own(31, SCARVES.size())] if who.hijab else BESIDE[who._own(31, BESIDE.size())], "frame_color": Color(0.05, 0.05, 0.05)}
	var colors: Dictionary = out["colors"]
	match out["hat"]:
		"peci":
			colors["cloth_color"] = FELT
		"hard_hat":
			colors["cloth_color"] = HARD[who._own(31, HARD.size())]
	var pair: Array = {19: BATIK, 21: ROAD}.get(out["style"], [])
	if not pair.is_empty():
		pair = pair[who._own(29, pair.size())]
		colors["top_color"] = pair[0]
		colors["other_color"] = pair[1]
	elif out["style"] == 22:
		colors["top_color"] = SUITS[who._own(35, SUITS.size())]
		colors["under_color"] = Color("ece9e0")
		colors["bottom_color"] = colors["top_color"]
	if build.has("hair_color"):
		out["colors"]["hair_color"] = Color(String(build["hair_color"]))
	for key: String in ["other", "under", "cloth", "shoe"]:
		if build.has(key):
			out["colors"][key + "_color"] = Content.color(build[key])
	return out


## Whether it is a day, or an hour, for something with sleeves.
static func cool(hour: float, wet: bool) -> bool:
	return wet or hour >= LATE[0] or hour < LATE[1]
