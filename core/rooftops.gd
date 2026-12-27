extends "res://core/city_masses.gd"
## What a building ends in, and what stands on its roof. Everything here goes by the place a
## building stands on and by nothing else, so whoever asks gets the same answer: the street up
## close (core/shophouse.gd, tower.gd, city_buildings.gd), the city from afar (core/city_far.gd)
## and what one can land on.
##   shop()     a shophouse: which of ROOFS it has, by how its front ends (OVER)
##   furnish()  things (THINGS) over a flat roof, by how often each stands there (ON)
##   raise()    a mass over a roof up close: its walls, its brim or its lid
##   put()      the things up close; firm(): what is solid of both
## A thing is [what, where, which of its tints].

const MAIN := 0
const FINE := 1
const FAR := 2
const SHADE := 3

## How a shophouse's front ends (core/shophouse.gd, LOOKS "top") -> which roofs it may have, and
## how often. On a corner, where the front goes round: CORNER.
const OVER := {
	"stepped": {"flat": 4.0, "storey": 3.0, "arch": 1.0},
	"tiles": {"tiled": 7.0, "flat": 2.0},
	"cornice": {"flat": 3.5, "arch": 1.5, "saw": 1.5, "monitor": 1.5, "storey": 1.0},
	"rail": {"storey": 4.0, "flat": 3.0, "lean": 1.5},
	"plain": {"ridge": 4.0, "lean": 2.0, "flat": 3.5, "storey": 1.0},
}
const CORNER := {
	"stepped": {"turret": 4.0, "storey": 2.0, "flat": 2.0},
	"tiles": {"tiled": 4.0, "turret": 2.0, "flat": 1.0},
	"cornice": {"turret": 2.0, "flat": 3.0, "storey": 1.0},
	"rail": {"storey": 3.0, "turret": 1.5, "flat": 2.0},
	"plain": {"flat": 3.0, "ridge": 2.0, "storey": 1.0},
}
## Those of them that leave nothing of a flat roof to see.
const COVERS := ["tiled", "ridge", "lean", "arch", "saw", "monitor"]
## What stands on a flat roof of each kind of house, and how often against the others.
const ON := {
	"stepped": {"terrace": 4.0, "pergola": 2.0, "tub": 2.0, "panels": 1.0, "coolers": 2.0, "bed": 1.0, "mast": 1.0, "skylight": 1.0},
	"tiles": {"pergola": 4.0, "terrace": 2.0, "bed": 2.0, "laundry": 2.0, "tub": 2.0, "chimney": 2.0, "tank": 1.0},
	"cornice": {"water tower": 3.0, "skylight": 3.0, "chimney": 2.0, "coolers": 2.0, "vents": 2.0, "bed": 1.0, "billboard": 1.0},
	"rail": {"panels": 3.0, "bed": 3.0, "terrace": 2.0, "pergola": 2.0, "coolers": 1.5, "tub": 1.5, "skylight": 1.0},
	"plain": {"tank": 4.0, "tanks": 3.0, "laundry": 4.0, "awning": 4.0, "hut": 2.0, "tub": 1.5, "coolers": 1.0, "mast": 1.5},
	"flats": {"tank": 2.0, "laundry": 2.0, "panels": 2.0, "vents": 2.0, "bed": 1.0, "coolers": 2.0, "mast": 1.0, "dish": 1.0},
	"hotel": {"terrace": 3.0, "pergola": 2.0, "bed": 3.0, "machines": 2.0, "tub": 2.0, "dish": 0.7},
	"office": {"machines": 4.0, "coolers": 2.0, "panels": 2.5, "dish": 1.5, "vents": 1.5, "mast": 1.0, "skylight": 1.0, "bed": 1.0, "water tower": 1.0},
	"works": {"machines": 3.0, "vents": 3.0, "skylight": 2.0, "coolers": 2.0, "water tower": 1.0, "billboard": 1.5},
}
## What the roofs themselves are covered with: screed, gravel, felt, tiles, a white skin.
const DECKS := [Color("cbc4b6"), Color("b3aca0"), Color("9b9a96"), Color("b58a6c"), Color("d9d6cc"), Color("a7aa9b")]
const PLASTER := [[Color("e6dfd0")], [Color("cfc8ba")], [Color("d9b79e")], [Color("b9c4be")], [Color("a9694e")]]
const GREENS := [[Color("5a8f3f")], [Color("6f9a48")], [Color("47803c")]]
const TIN := [[Color("a9b0b3")], [Color("9c6248")], [Color("5f8794")], [Color("6f8a6a")]]
const WOOD := Color("9b7350")
const STAND := Color("5d6266")
const PIPE := Color("aeb3b4")

## foot: the ground it takes (m). tall: how high one bumps into it (0: not at all). one: a house
## has no two of it. tints: the colors a part that says 0 or 1 for its color can have.
## parts: [which form, its size, the middle of its foot, its color, how far it is tilted (°)];
## What carries the others is a "post" and among the parts, for near ends at 75 m and nothing may hang
## there without its legs; from afar there are none.
## near: more of them up close; far: those there are instead of the near ones from afar; afar: all
## there is from there.
const THINGS := {
	"stairs": {"foot": Vector2(2.3, 2.9), "tall": 2.4, "one": true, "tints": PLASTER,
		"parts": [["slant", Vector3(2.0, 2.5, 2.6), Vector3.ZERO, 0]],
		"near": [["box", Vector3(0.9, 1.95, 0.05), Vector3(-0.3, 0.02, -1.32), Color("4f6a70")], ["box", Vector3(1.3, 0.09, 0.2), Vector3(-0.3, 2.1, -1.4), Color("e9e4d8")]]},
	"lift": {"afar": [["box", Vector3(3.1, 3.4, 3.1), Vector3.ZERO, 0]],
		"foot": Vector2(3.3, 3.5), "tall": 3.4, "one": true, "tints": PLASTER,
		"parts": [["box", Vector3(3.0, 3.2, 3.0), Vector3.ZERO, 0], ["box", Vector3(3.3, 0.2, 3.3), Vector3(0, 3.2, 0), Color("e9e4d8")]],
		"near": [["box", Vector3(1.0, 2.1, 0.05), Vector3(-0.6, 0.02, -1.52), Color("4f6a70")], ["box", Vector3(1.1, 0.8, 0.05), Vector3(0.75, 1.9, -1.52), Color("6d7479")], ["box", Vector3(0.05, 0.9, 1.6), Vector3(1.52, 1.8, 0), Color("6d7479")]]},
	"machines": {"afar": [["box", Vector3(4.4, 1.5, 1.7), Vector3.ZERO, 0]],
		"foot": Vector2(4.6, 2.1), "tall": 1.7, "tints": [[Color("c4c8c7")], [Color("b3b7b2")]],
		"parts": [["box", Vector3(3.0, 1.5, 1.7), Vector3(-0.7, 0, 0), 0], ["box", Vector3(1.2, 1.1, 1.2), Vector3(1.6, 0, 0.2), Color("9ea4a4")]],
		"near": [["drum", Vector3(1.15, 0.2, 1.15), Vector3(-1.45, 1.5, 0), Color("8f9596")], ["drum", Vector3(1.15, 0.2, 1.15), Vector3(0.05, 1.5, 0), Color("8f9596")],
			["drum", Vector3(0.95, 0.03, 0.95), Vector3(-1.45, 1.7, 0), Color("35393c")], ["drum", Vector3(0.95, 0.03, 0.95), Vector3(0.05, 1.7, 0), Color("35393c")],
			["box", Vector3(2.7, 0.14, 0.03), Vector3(-0.7, 0.45, -0.86), Color("7d8384")], ["box", Vector3(2.7, 0.14, 0.03), Vector3(-0.7, 0.85, -0.86), Color("7d8384")]]},
	"coolers": {"afar": [["box", Vector3(3.55, 0.95, 0.85), Vector3.ZERO, 0]],
		"foot": Vector2(3.8, 1.2), "tall": 0.0, "tints": [[Color("d3d5d0")], [Color("bfc3c4")]],
		"parts": [["box", Vector3(1.05, 0.95, 0.85), Vector3(-1.25, 0, 0), 0], ["box", Vector3(1.05, 0.95, 0.85), Vector3(0, 0, 0.05), 0], ["box", Vector3(1.05, 0.95, 0.85), Vector3(1.25, 0, 0), 0]],
		"near": [["drum", Vector3(0.75, 0.04, 0.75), Vector3(-1.25, 0.95, 0), Color("4a4d52")], ["drum", Vector3(0.75, 0.04, 0.75), Vector3(0, 0.95, 0.05), Color("4a4d52")], ["drum", Vector3(0.75, 0.04, 0.75), Vector3(1.25, 0.95, 0), Color("4a4d52")]]},
	"water tower": {"foot": Vector2(2.9, 2.9), "tall": 4.4, "one": true, "tints": [[Color("a87a52"), Color("6a5e54")], [Color("8b6a50"), Color("54595c")], [Color("9aa0a0"), Color("7a4f3e")]],
		"parts": [["drum", Vector3(2.5, 2.3, 2.5), Vector3(0, 1.7, 0), 0], ["cone", Vector3(2.9, 1.0, 2.9), Vector3(0, 4.0, 0), 1],
			["post", Vector3(0.16, 1.7, 0.16), Vector3(-0.8, 0, -0.8), IRON], ["post", Vector3(0.16, 1.7, 0.16), Vector3(0.8, 0, -0.8), IRON], ["post", Vector3(0.16, 1.7, 0.16), Vector3(-0.8, 0, 0.8), IRON], ["post", Vector3(0.16, 1.7, 0.16), Vector3(0.8, 0, 0.8), IRON]],
		"near": [["box", Vector3(1.9, 0.12, 0.12), Vector3(0, 1.0, -0.8), IRON], ["box", Vector3(1.9, 0.12, 0.12), Vector3(0, 1.0, 0.8), IRON],
			["drum", Vector3(2.58, 0.09, 2.58), Vector3(0, 2.1, 0), IRON], ["drum", Vector3(2.58, 0.09, 2.58), Vector3(0, 3.3, 0), IRON]],
		"far": [["box", Vector3(1.5, 1.7, 1.5), Vector3.ZERO, Color("4b4d4e")]]},
	"tank": {"afar": [["drum", Vector3(1.2, 2.1, 1.2), Vector3.ZERO, 0]],
		"foot": Vector2(1.5, 1.5), "tall": 2.0, "one": true, "tints": [[Color("d9772f")], [Color("2f6fa8")], [Color("2f3338")], [Color("c3c8ca")]],
		"parts": [["box", Vector3(1.15, 0.7, 1.15), Vector3.ZERO, STAND], ["drum", Vector3(1.2, 1.2, 1.2), Vector3(0, 0.7, 0), 0], ["cone", Vector3(1.2, 0.3, 1.2), Vector3(0, 1.9, 0), 0]],
		"near": [["drum", Vector3(1.26, 0.07, 1.26), Vector3(0, 1.1, 0), 0], ["drum", Vector3(1.26, 0.07, 1.26), Vector3(0, 1.5, 0), 0], ["box", Vector3(0.07, 1.3, 0.07), Vector3(0.66, 0, 0), PIPE]]},
	"tanks": {"afar": [["box", Vector3(2.4, 1.6, 1.1), Vector3.ZERO, Color("55595c")], ["box", Vector3(2.6, 1.3, 1.1), Vector3(0, 1.6, 0), 0]],
		"foot": Vector2(3.0, 1.6), "tall": 2.9, "one": true, "tints": [[Color("c3c8ca"), Color("d9772f")], [Color("d9772f"), Color("d9772f")], [Color("2f6fa8"), Color("c3c8ca")]],
		"parts": [["drum", Vector3(1.2, 1.3, 1.2), Vector3(-0.7, 1.6, 0), 0], ["drum", Vector3(1.2, 1.3, 1.2), Vector3(0.7, 1.6, 0), 1], ["box", Vector3(2.8, 0.14, 1.4), Vector3(0, 1.46, 0), STAND],
			["post", Vector3(0.12, 1.46, 0.12), Vector3(-1.25, 0, -0.55), STAND], ["post", Vector3(0.12, 1.46, 0.12), Vector3(1.25, 0, -0.55), STAND], ["post", Vector3(0.12, 1.46, 0.12), Vector3(-1.25, 0, 0.55), STAND], ["post", Vector3(0.12, 1.46, 0.12), Vector3(1.25, 0, 0.55), STAND]],
		"near": [["cone", Vector3(1.2, 0.28, 1.2), Vector3(-0.7, 2.9, 0), 0], ["cone", Vector3(1.2, 0.28, 1.2), Vector3(0.7, 2.9, 0), 1]],
		"far": [["box", Vector3(2.2, 1.46, 1.0), Vector3.ZERO, Color("55595c")]]},
	"panels": {"foot": Vector2(4.4, 2.0), "tall": 0.0, "tints": [[Color("22345a")], [Color("1d2a44")]],
		"parts": [["sheet", Vector3(4.2, 0.06, 1.8), Vector3(0, 0.36, 0), 0, -18.0]],
		"near": [["box", Vector3(4.0, 0.5, 0.06), Vector3(0, 0, 0.6), Color("9aa0a6")], ["sheet", Vector3(0.05, 0.08, 1.8), Vector3(-0.7, 0.365, 0), Color("c4ccd4"), -18.0], ["sheet", Vector3(0.05, 0.08, 1.8), Vector3(0.7, 0.365, 0), Color("c4ccd4"), -18.0], ["sheet", Vector3(4.2, 0.08, 0.05), Vector3(0, 0.365, 0), Color("c4ccd4"), -18.0]]},
	"skylight": {"afar": [["ridge", Vector3(1.9, 1.0, 2.9), Vector3.ZERO, 0]],
		"foot": Vector2(2.2, 3.2), "tall": 0.0, "tints": [[Color("8fb4c2")], [Color("a9c0bd")]],
		"parts": [["box", Vector3(1.9, 0.4, 2.9), Vector3.ZERO, Color("d8d4ca")], ["ridge", Vector3(1.8, 0.65, 2.8), Vector3(0, 0.4, 0), 0]],
		"near": [["ridge", Vector3(1.88, 0.7, 0.08), Vector3(0, 0.4, -0.7), Color("e9e6dd")], ["ridge", Vector3(1.88, 0.7, 0.08), Vector3(0, 0.4, 0.7), Color("e9e6dd")]]},
	"vents": {"afar": [["box", Vector3(1.8, 0.85, 0.6), Vector3.ZERO, 0]],
		"foot": Vector2(2.4, 1.4), "tall": 0.0, "tints": [[Color("c3c8c6")], [Color("9aa0a0")]],
		"parts": [["drum", Vector3(0.6, 0.9, 0.6), Vector3(-0.6, 0, 0), 0], ["drum", Vector3(0.6, 0.7, 0.6), Vector3(0.6, 0, 0.1), 0]],
		"near": [["cone", Vector3(0.9, 0.3, 0.9), Vector3(-0.6, 1.0, 0), 0], ["cone", Vector3(0.9, 0.3, 0.9), Vector3(0.6, 0.8, 0.1), 0], ["box", Vector3(0.1, 0.12, 0.1), Vector3(-0.6, 0.9, 0), STAND], ["box", Vector3(0.1, 0.12, 0.1), Vector3(0.6, 0.7, 0.1), STAND]]},
	"mast": {"foot": Vector2(1.5, 1.5), "tall": 0.0, "one": true, "tints": [[Color("8a8f96")]],
		"parts": [],
		"near": [["box", Vector3(0.08, 4.4, 0.08), Vector3.ZERO, 0], ["box", Vector3(1.3, 0.04, 0.04), Vector3(0, 3.2, 0), 0], ["box", Vector3(1.0, 0.04, 0.04), Vector3(0, 3.6, 0), 0], ["box", Vector3(0.7, 0.04, 0.04), Vector3(0, 4.0, 0), 0], ["box", Vector3(0.04, 0.04, 1.1), Vector3(0, 2.8, 0), 0], ["box", Vector3(0.5, 0.12, 0.5), Vector3.ZERO, STAND]]},
	"dish": {"foot": Vector2(1.9, 1.9), "tall": 0.0, "one": true, "tints": [[Color("e4e3dc")]],
		"parts": [["drum", Vector3(1.6, 0.14, 1.6), Vector3(0, 1.1, 0), 0, 50.0], ["post", Vector3(0.14, 1.15, 0.14), Vector3(0, 0, 0.05), STAND]],
		"near": [["box", Vector3(0.7, 0.12, 0.7), Vector3.ZERO, STAND], ["box", Vector3(0.04, 0.7, 0.04), Vector3(0, 1.15, 0), STAND, 50.0]]},
	"chimney": {"afar": [["box", Vector3(0.95, 2.4, 0.65), Vector3.ZERO, 0]],
		"foot": Vector2(1.2, 0.9), "tall": 2.2, "one": true, "tints": [[Color("9a5540")], [Color("c9b8a0")], [Color("8a6f60")]],
		"parts": [["box", Vector3(0.95, 2.0, 0.65), Vector3.ZERO, 0]],
		"near": [["box", Vector3(1.1, 0.14, 0.8), Vector3(0, 2.0, 0), Color("cfc6b6")], ["drum", Vector3(0.26, 0.4, 0.26), Vector3(-0.24, 2.14, 0), Color("a5603f")], ["drum", Vector3(0.26, 0.4, 0.26), Vector3(0.24, 2.14, 0), Color("a5603f")]]},
	"stack": {"foot": Vector2(1.1, 0.9), "tall": 4.4, "one": true, "tints": [[Color("9a5540")], [Color("c9b8a0")], [Color("8a6f60")]],
		"parts": [["box", Vector3(0.95, 4.3, 0.65), Vector3.ZERO, 0]],
		"near": [["box", Vector3(1.1, 0.14, 0.8), Vector3(0, 4.3, 0), Color("cfc6b6")], ["drum", Vector3(0.26, 0.4, 0.26), Vector3(-0.24, 4.44, 0), Color("a5603f")], ["drum", Vector3(0.26, 0.4, 0.26), Vector3(0.24, 4.44, 0), Color("a5603f")]]},
	"flue": {"foot": Vector2(1, 1), "tall": 0.0, "tints": [[Color("8f9596")], [Color("7a5a48")]],
		"parts": [["drum", Vector3(0.55, 3.9, 0.55), Vector3.ZERO, 0], ["cone", Vector3(1.0, 0.45, 1.0), Vector3(0, 4.05, 0), Color("6e7378")]],
		"near": [["drum", Vector3(0.64, 0.1, 0.64), Vector3(0, 2.4, 0), IRON], ["box", Vector3(0.12, 0.2, 0.12), Vector3(0, 3.88, 0), IRON]]},
	"bed": {"afar": [["ridge", Vector3(1.2, 1.15, 3.6), Vector3.ZERO, 0, 0.0, 90.0]],
		"foot": Vector2(3.8, 1.4), "tall": 0.0, "tints": GREENS,
		"parts": [["box", Vector3(3.6, 0.55, 1.2), Vector3.ZERO, Color("b9ad98")], ["ridge", Vector3(1.15, 0.6, 3.5), Vector3(0, 0.5, 0), 0, 0.0, 90.0]],
		"near": [["dome", Vector3(1.1, 0.8, 1.1), Vector3(-1.2, 0.5, 0), 0], ["dome", Vector3(1.2, 1.0, 1.1), Vector3(-0.2, 0.5, 0.05), Color("6da545")], ["dome", Vector3(1.0, 0.75, 1.1), Vector3(0.7, 0.5, 0), 0], ["dome", Vector3(0.7, 0.8, 0.8), Vector3(1.4, 0.5, 0), Color("c98a9a")]]},
	"tub": {"afar": [["cone", Vector3(1.9, 2.4, 1.9), Vector3.ZERO, 0]],
		"foot": Vector2(2.0, 2.0), "tall": 0.0, "tints": GREENS,
		"parts": [["box", Vector3(0.95, 0.7, 0.95), Vector3.ZERO, Color("a86a4a")], ["dome", Vector3(1.9, 1.7, 1.9), Vector3(0, 0.7, 0), 0]],
		"near": [["dome", Vector3(1.2, 1.3, 1.2), Vector3(0.35, 1.3, 0.2), Color("6da545")]]},
	"terrace": {"foot": Vector2(4.4, 3.4), "tall": 0.0, "one": true, "tints": [[Color("d9604f")], [Color("e8b94f")], [Color("f0ece0")], [Color("3f8f93")]],
		"parts": [["box", Vector3(4.2, 0.1, 3.2), Vector3.ZERO, WOOD], ["cone", Vector3(2.8, 0.6, 2.8), Vector3(0.4, 2.0, 0.1), 0], ["box", Vector3(0.7, 1.0, 2.6), Vector3(-1.7, 0.1, 0), Color("5a8f3f")], ["post", Vector3(0.08, 2.2, 0.08), Vector3(0.4, 0.1, 0.1), Color("efece2")]],
		"near": [["drum", Vector3(1.0, 0.06, 1.0), Vector3(0.4, 0.78, 0.1), WHITE],
			["box", Vector3(0.5, 0.45, 0.5), Vector3(1.4, 0.1, 0.1), Color("cfc8b8")], ["box", Vector3(0.5, 0.45, 0.5), Vector3(-0.6, 0.1, 0.1), Color("cfc8b8")], ["dome", Vector3(0.9, 0.7, 0.9), Vector3(-1.7, 0.9, -0.7), Color("6da545")], ["dome", Vector3(0.9, 0.6, 0.9), Vector3(-1.7, 0.9, 0.5), Color("c65ab0")]]},
	"pergola": {"foot": Vector2(4.2, 3.4), "tall": 0.0, "one": true, "tints": [[Color("ece6d8")], [Color("a87b52")]],
		"parts": [["sheet", Vector3(4.0, 0.1, 3.2), Vector3(0, 0.1, 0), WOOD], ["sheet", Vector3(3.8, 0.05, 0.8), Vector3(0, 2.56, -1.0), 0], ["sheet", Vector3(3.8, 0.05, 0.8), Vector3(0, 2.56, 0), 0], ["sheet", Vector3(3.8, 0.05, 0.8), Vector3(0, 2.56, 1.0), 0],
			["post", Vector3(0.14, 2.46, 0.14), Vector3(-1.8, 0.1, -1.4), 0], ["post", Vector3(0.14, 2.46, 0.14), Vector3(1.8, 0.1, -1.4), 0], ["post", Vector3(0.14, 2.46, 0.14), Vector3(-1.8, 0.1, 1.4), 0], ["post", Vector3(0.14, 2.46, 0.14), Vector3(1.8, 0.1, 1.4), 0]],
		"near": [["box", Vector3(3.9, 0.12, 0.12), Vector3(0, 2.4, -1.4), 0], ["box", Vector3(3.9, 0.12, 0.12), Vector3(0, 2.4, 1.4), 0],
			["box", Vector3(1.8, 0.7, 0.8), Vector3(0, 0.1, 0), Color("cdb58e")]]},
	"awning": {"foot": Vector2(4.4, 3.4), "tall": 0.0, "one": true, "tints": TIN,
		"parts": [["sheet", Vector3(4.3, 0.06, 3.4), Vector3(0, 2.35, 0), 0, 9.0],
			["post", Vector3(0.1, 2.58, 0.1), Vector3(-2.0, 0, -1.5), STAND], ["post", Vector3(0.1, 2.58, 0.1), Vector3(2.0, 0, -1.5), STAND], ["post", Vector3(0.1, 2.1, 0.1), Vector3(-2.0, 0, 1.5), STAND], ["post", Vector3(0.1, 2.1, 0.1), Vector3(2.0, 0, 1.5), STAND]],
		"near": [["box", Vector3(0.7, 0.8, 0.02), Vector3(-1.2, 1.1, 0.2), Color("d8695b")], ["box", Vector3(0.9, 0.9, 0.02), Vector3(-0.2, 1.0, 0.2), Color("f1e3c6")], ["box", Vector3(0.6, 0.7, 0.02), Vector3(0.8, 1.2, 0.2), Color("4f7ca3")], ["box", Vector3(3.9, 0.03, 0.03), Vector3(0, 1.9, 0.2), STAND]]},
	"laundry": {"afar": [["box", Vector3(2.6, 1.1, 0.04), Vector3(-0.2, 0.8, -0.6), 0]],
		"foot": Vector2(3.8, 1.7), "tall": 0.0, "one": true, "tints": [[Color("d8695b"), Color("f1e3c6")], [Color("6fa8a0"), Color("f4f0e6")], [Color("4f7ca3"), Color("e9b45f")]],
		"parts": [["box", Vector3(1.0, 1.1, 0.04), Vector3(-1.1, 0.8, -0.6), 0], ["box", Vector3(1.2, 1.2, 0.04), Vector3(0.3, 0.7, -0.6), 1], ["box", Vector3(0.8, 0.9, 0.04), Vector3(1.0, 1.0, 0.6), 0], ["post", Vector3(0.08, 2.0, 0.08), Vector3(-1.8, 0, 0), STAND], ["post", Vector3(0.08, 2.0, 0.08), Vector3(1.8, 0, 0), STAND]],
		"near": [["box", Vector3(0.05, 0.05, 1.4), Vector3(-1.8, 1.9, 0), STAND], ["box", Vector3(0.05, 0.05, 1.4), Vector3(1.8, 1.9, 0), STAND],
			["box", Vector3(3.6, 0.02, 0.02), Vector3(0, 1.9, -0.6), STAND], ["box", Vector3(3.6, 0.02, 0.02), Vector3(0, 1.9, 0.6), STAND], ["box", Vector3(0.5, 0.7, 0.03), Vector3(-1.1, 1.2, 0.6), 1], ["box", Vector3(0.6, 0.8, 0.03), Vector3(-0.2, 1.1, 0.6), Color("8b5d7c")]]},
	"hut": {"foot": Vector2(2.9, 2.6), "tall": 2.2, "one": true, "tints": [[Color("c9b8a0"), Color("9c6248")], [Color("9fb0a6"), Color("a9b0b3")], [Color("cf9f7a"), Color("5f8794")]],
		"parts": [["box", Vector3(2.4, 2.1, 2.0), Vector3.ZERO, 0], ["sheet", Vector3(2.9, 0.08, 2.6), Vector3(0, 2.22, 0), 1, 7.0]],
		"near": [["box", Vector3(0.8, 1.7, 0.05), Vector3(-0.5, 0.02, -1.02), Color("5c4a3c")], ["box", Vector3(0.7, 0.6, 0.05), Vector3(0.6, 1.0, -1.02), Color("4a5a60")]]},
	"pool": {"foot": Vector2(7.2, 4.6), "tall": 0.0, "one": true, "tints": [[Color("4fc4dc")], [Color("48b3cf")]],
		"parts": [["box", Vector3(7.0, 0.5, 4.4), Vector3.ZERO, Color("dcd2bf")], ["box", Vector3(5.2, 0.03, 2.4), Vector3(0.4, 0.5, 0.3), 0]],
		"near": [["box", Vector3(0.6, 0.3, 1.7), Vector3(-2.9, 0.5, -0.6), WHITE], ["box", Vector3(0.6, 0.3, 1.7), Vector3(-2.9, 0.5, 1.2), WHITE], ["box", Vector3(5.4, 0.05, 0.12), Vector3(0.4, 0.5, 1.56), WHITE], ["box", Vector3(5.4, 0.05, 0.12), Vector3(0.4, 0.5, -0.96), WHITE]]},
	"billboard": {"afar": [["box", Vector3(4.6, 2.5, 0.2), Vector3(0, 1.6, 0), 0], ["box", Vector3(4.6, 0.7, 0.24), Vector3(0, 1.9, 0), 1]],
		"foot": Vector2(4.8, 1.8), "tall": 4.2, "one": true, "tints": [[Color("e8743b"), Color("fbe3b0")], [Color("2e8f96"), Color("f4f0e2")], [Color("35406e"), Color("ff9fb8")], [Color("d9a02f"), Color("7a3550")]],
		"parts": [["box", Vector3(4.6, 2.5, 0.16), Vector3(0, 1.6, 0), 0], ["box", Vector3(4.6, 0.7, 0.2), Vector3(0, 1.9, 0), 1], ["box", Vector3(1.3, 1.3, 0.24), Vector3(1.1, 2.4, 0), 1], ["post", Vector3(0.14, 1.8, 0.14), Vector3(-1.7, 0, 0), STAND], ["post", Vector3(0.14, 1.8, 0.14), Vector3(1.7, 0, 0), STAND]],
		"near": [["box", Vector3(0.14, 1.8, 0.14), Vector3(0, 0, 0), STAND], ["box", Vector3(3.6, 0.1, 0.1), Vector3(0, 0.9, 0), STAND],
			["box", Vector3(0.1, 0.1, 0.8), Vector3(-1.4, 4.1, -0.4), STAND], ["box", Vector3(0.1, 0.1, 0.8), Vector3(1.4, 4.1, -0.4), STAND]]},
	# Of a garden up there only what is seen of it from afar, a bed one long and its trees
	# (core/office_towers.gd makes them up close).
	"garden bed": {"foot": Vector2(1, 1.4), "tall": 0.0, "tints": GREENS, "parts": [], "near": [],
		"far": [["box", Vector3(1, 1.1, 1.25), Vector3.ZERO, 0]]},
	"garden tree": {"foot": Vector2(2, 2), "tall": 0.0, "tints": GREENS, "parts": [], "near": [],
		"far": [["dome", Vector3(2.4, 2.5, 2.4), Vector3(0, 1.6, 0), 0], ["box", Vector3(0.2, 1.7, 0.2), Vector3.ZERO, Color("7a5c42")]]},
	"bulkhead": {"afar": [["box", Vector3(4.9, 2.75, 3.5), Vector3.ZERO, 0]],
		"foot": Vector2(5.0, 3.6), "tall": 2.8, "one": true, "tints": PLASTER,
		"parts": [["box", Vector3(4.8, 2.6, 3.4), Vector3.ZERO, 0], ["box", Vector3(5.0, 0.18, 3.6), Vector3(0, 2.6, 0), Color("e9e4d8")]],
		"near": [["box", Vector3(1.0, 2.0, 0.05), Vector3(-1.4, 0.02, -1.72), Color("4f6a70")], ["box", Vector3(2.0, 1.0, 0.05), Vector3(1.0, 1.2, -1.72), Color("6d7479")]]},
}

## Across, how much roof there is to a thing (m).
const CELL := 3.6
## The slope of a roof of tiles: what the eave over the shop's front has (core/shophouse.gd).
const PITCH := 0.48
## How far the walls go up to where such a roof begins at the front's line.
const ATTIC := 0.39
const DEEP := 12.0


static func dice_at(what: String, at: Vector3) -> RandomNumberGenerator:
	return _dice(hash([what, Vector3i((at * 10.0).round())]))


static func _weighed(shares: Dictionary, dice: RandomNumberGenerator) -> String:
	var sum := 0.0
	for key: String in shares:
		sum += float(shares[key])
	var pick := dice.randf() * sum
	for key: String in shares:
		pick -= float(shares[key])
		if pick < 0.0:
			return key
	return String(shares.keys()[-1])


# --- A shophouse ------------------------------------------------------------------------------

## What stands on a shophouse of that front, there: {roof: which, deck: the color of its flat roof,
## attic: how much higher its walls go, tiles: the color of its tiles, or none, masses, things}.
## Heights count from the top of its walls (`h` of core/shophouse.gd) and come with it added.
static func shop(front: String, at: Vector3, w: float, h: float, corner: int, wall := WHITE) -> Dictionary:
	var dice := dice_at("roof", at)
	var roof := _weighed((CORNER if corner != 0 else OVER)[front], dice)
	var deck: Color = DECKS[dice.randi() % DECKS.size()]
	var out := {"roof": roof, "deck": deck, "attic": 0.0, "masses": [], "things": []}
	var masses: Array = out["masses"]
	var things: Array = out["things"]
	var middle := DEEP * 0.5
	var s := 1.0 if dice.randf() < 0.5 else -1.0
	# The part of it that is flat and free (x and z), clear of a rounded corner.
	var free := Rect2(-w * 0.5 + 0.35, 0.4, w - 0.7, DEEP - 0.75)
	if corner != 0:
		free = Rect2(-w * 0.5 + (0.6 if corner < 0 else 0.35), 1.0, w - 0.95, DEEP - 1.35)
	match roof:
		"tiled":
			var hip := corner != 0
			var lid := _lid_on(Vector3(w, 0.0, DEEP), Vector3(0, h + ATTIC, middle), wall, "hip" if hip else "gable_x", PITCH * (minf(w, DEEP) if hip else DEEP) * 0.5)
			lid["roof"] = TILES[dice.randi() % TILES.size()]
			lid["roof_look"] = TILED
			masses.append(lid)
			out["attic"] = ATTIC
			if not hip and dice.randf() < 0.55:
				things.append(["stack", _spot(s * (w * 0.5 - 0.75), h, middle + dice.randf_range(-1.6, 1.6)), dice.randi() % 3])
		"ridge":
			var lid := _lid_on(Vector3(w, 0.0, DEEP), Vector3(0, h, middle), wall, "gable_x", DEEP * 0.5 * dice.randf_range(0.36, 0.46))
			lid["roof"] = TILES[dice.randi() % TILES.size()]
			lid["roof_look"] = TILED
			masses.append(lid)
		"lean":
			var lid := _lid_on(Vector3(w, 0.0, DEEP), Vector3(0, h, middle), wall, "up_right" if s > 0.0 else "up_left", w * dice.randf_range(0.2, 0.3))
			lid["roof"] = TIN[dice.randi() % TIN.size()][0]
			lid["roof_look"] = SEAMED
			masses.append(lid)
		"arch":
			var lid := _lid_on(Vector3(w, 0.0, DEEP), Vector3(0, h, middle), wall, "arch", w * dice.randf_range(0.24, 0.34))
			lid["roof"] = TIN[dice.randi() % TIN.size()][0]
			lid["roof_look"] = SEAMED
			masses.append(lid)
		"saw":
			var lid := _lid_on(Vector3(w, 0.0, DEEP), Vector3(0, h, middle), wall.lerp(Color("8fb0bc"), 0.65), "saw_z", 1.7)
			lid["lid"]["many"] = 3
			lid["roof"] = TIN[dice.randi() % TIN.size()][0]
			lid["roof_look"] = SEAMED
			masses.append(lid)
		"monitor":
			var lid := _lid_on(Vector3(w, 0.0, DEEP), Vector3(0, h, middle), wall, "gable_z", 1.1)
			lid["roof"] = TIN[dice.randi() % TIN.size()][0]
			lid["roof_look"] = SEAMED
			masses.append(lid)
			var light := mass(Vector3(w * 0.36, 1.5, 8.0), Vector3(0, h + 0.7, middle), Color("6f8f9c"), GLAZED, 1.3, 1.5)
			light["lid"] = {"kind": "gable_z", "rise": 0.45, "eaves": 0.25}
			light["roof"] = lid["roof"]
			light["ends"] = wall
			light["tall"] = 1.8  # (so far up its own roof one stands)
			masses.append(light)
		"storey":
			var wide := w - dice.randf_range(1.0, 1.7)
			var deep := dice.randf_range(4.6, 6.4)
			var look: int = {"stepped": BANDS, "rail": GLAZED}.get(front, ROOMS)
			var one := mass(Vector3(wide, 2.9, deep), Vector3(s * (w - wide - 0.4) * 0.5, h, DEEP - 0.6 - deep * 0.5), wall.lerp(WHITE, 0.35) if dice.randf() < 0.6 else wall, look, 1.6, 2.9)
			if front in ["stepped", "rail"]:
				var r := 1.3 if front == "stepped" else 0.5
				one["corners"] = [r, r, 0.0, 0.0]
			if front == "tiles" or front == "plain":
				one["lid"] = {"kind": "hip", "rise": wide * 0.22, "eaves": 0.35}
				one["roof"] = TILES[dice.randi() % TILES.size()]
				one["roof_look"] = TILED
			else:
				one["brim"] = 0.35
				one["roof"] = deck.lerp(WHITE, 0.4)
			masses.append(one)
			free.size.y = DEEP - 1.0 - deep - free.position.y
			if one.has("brim") and wide > 4.2:
				things.append(["coolers" if dice.randf() < 0.5 else "vents", _spot((one["at"] as Vector3).x, h + 2.9 + 0.14, (one["at"] as Vector3).z), dice.randi() % 2])
		"turret":
			var across := minf(3.6, w * 0.62)
			var one := mass(Vector3(across, 3.3, across), Vector3(corner * (w * 0.5 - across * 0.5 - 0.05), h, across * 0.5 + 0.1), wall, BANDS if front in ["stepped", "rail"] else ROOMS, 1.25, 3.3)
			var r := across * 0.5
			one["corners"] = [r, r, r, r]
			if front == "stepped" or front == "rail":
				one["brim"] = 0.3
				one["roof"] = WHITE
				if dice.randf() < 0.5:
					one["lid"] = {"kind": "dome", "rise": across * 0.36, "eaves": 0.0}
			else:
				one["lid"] = {"kind": "cone", "rise": across * 0.62, "eaves": 0.35}
				one["roof"] = TILES[dice.randi() % TILES.size()]
			masses.append(one)
			free.position.y = across + 0.5
			free.size.y = DEEP - 0.4 - free.position.y
	if roof in ["flat", "storey", "turret"]:
		if roof != "storey":
			var stairs := Vector2(s * (w * 0.5 - 1.6), DEEP - 1.9)
			things.append(["stairs", _spot(stairs.x, h, stairs.y), dice.randi() % PLASTER.size()])
			furnish(things, dice, free, h, ON[front], 0.85, [Rect2(stairs - Vector2(1.25, 1.5), Vector2(2.5, 3.4))])
		else:
			furnish(things, dice, free, h, ON[front], 0.9, [])
	for m: Dictionary in masses:
		m["own"] = dice.randi() % 64
	return out


## A roof with nothing of a wall under it but its own gables.
static func _lid_on(size: Vector3, at: Vector3, wall: Color, kind: String, rise: float) -> Dictionary:
	var out := mass(size, at, wall)
	out["lid"] = {"kind": kind, "rise": snappedf(rise, 0.02), "eaves": 0.0}
	return out


static func _spot(x: float, y: float, z: float, quarters := 0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, quarters * PI * 0.5), Vector3(x, y, z))


# --- Things on a flat roof --------------------------------------------------------------------

## Puts things of those `kinds` over a piece of roof (x and z) at height y, one to a cell at most
## and none on what is `taken`. share: how many of the cells have one.
static func furnish(out: Array, dice: RandomNumberGenerator, area: Rect2, y: float, kinds: Dictionary, share: float, taken: Array) -> void:
	if area.size.x < 1.6 or area.size.y < 1.6:
		return
	var left := kinds.duplicate()
	var across := maxi(1, floori(area.size.x / CELL))
	var down := maxi(1, floori(area.size.y / CELL))
	var cell := area.size / Vector2(across, down)
	for j in down:
		for i in across:
			if dice.randf() > share or left.is_empty():
				continue
			var what := _weighed(left, dice)
			var thing: Dictionary = THINGS[what]
			var turn := dice.randi() % 4
			var foot := _foot(what, turn)
			if foot.x > cell.x or foot.y > cell.y:
				turn += 1
				foot = _foot(what, turn)
			var on := Rect2(area.position + Vector2(i, j) * cell, cell)
			if foot.x > on.size.x or foot.y > on.size.y:
				continue
			on = Rect2(on.position + (on.size - foot) * Vector2(dice.randf(), dice.randf()), foot)
			if taken.any(func(other: Rect2) -> bool: return other.intersects(on)):
				continue
			var middle := on.get_center()
			out.append([what, _spot(middle.x, y, middle.y, turn), dice.randi() % (thing["tints"] as Array).size()])
			if thing.get("one", false):
				left.erase(what)


## The ground a thing takes, turned by so many quarters.
static func _foot(what: String, turn: int) -> Vector2:
	var foot: Vector2 = THINGS[what]["foot"]
	return Vector2(foot.y, foot.x) if absi(turn) % 2 == 1 else foot


## The same over every flat roof of a building there is room on, but where another of its masses
## stands on that one. first: what the topmost of them has before all else; large: what needs more
## than one cell, and is on the first of them that has room for it.
static func over_all(dice: RandomNumberGenerator, masses: Array, kinds: Dictionary, share: float, first := "", large := "") -> Array:
	var out := []
	var highest := 0.0
	for m: Dictionary in masses:
		if _is_flat(m):
			highest = maxf(highest, (m["at"] as Vector3).y + (m["size"] as Vector3).y)
	for m: Dictionary in masses:
		if not _is_flat(m):
			continue
		var y: float = (m["at"] as Vector3).y + (m["size"] as Vector3).y
		var free := free_on(m)
		var taken := []
		for other: Dictionary in masses:
			if not is_same(other, m) and (other["at"] as Vector3).y < y + 0.5 and (other["at"] as Vector3).y + (other["size"] as Vector3).y > y + 0.5:
				taken.append(ground_of(other))
		y += float(m.get("crust", 0.14 if m.has("brim") else 0.04))
		if first != "" and y > highest:
			for back: float in [0.72, 0.4]:
				var foot := _foot(first, 0)
				var at := Vector2(free.get_center().x + (dice.randf() - 0.5) * maxf(free.size.x - foot.x, 0.0) * 0.7, free.position.y + free.size.y * back)
				var on := Rect2(at - foot * 0.5, foot)
				if free.encloses(on) and not taken.any(func(other: Rect2) -> bool: return other.intersects(on)):
					out.append([first, _spot(at.x, y, at.y), dice.randi() % (THINGS[first]["tints"] as Array).size()])
					taken.append(on)
					first = ""
					break
		if large != "":
			var on := _room_for(large, free, taken)
			if on.has_area():
				out.append([large, _spot(on.get_center().x, y, on.get_center().y, int(on.size != _foot(large, 0))), dice.randi() % (THINGS[large]["tints"] as Array).size()])
				taken.append(on)
				large = ""
		furnish(out, dice, free, y, kinds, share, taken)
	return out


## Where in a corner of a free piece of roof there is room for a thing, one way round or the other:
## nothing if there is none.
static func _room_for(what: String, free: Rect2, taken: Array) -> Rect2:
	for turn in 2:
		var foot := _foot(what, turn)
		for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
			var on := Rect2(free.position + (free.size - foot) * corner, foot)
			if free.grow(0.01).encloses(on) and not taken.any(func(other: Rect2) -> bool: return other.intersects(on)):
				return on
	return Rect2()


static func _is_flat(m: Dictionary) -> bool:
	var size: Vector3 = m["size"]
	return not (m.has("lid") or m.has("shape") or m.get("close", false) or m.get("bare", false)) and m["look"] != SHINES and minf(size.x, size.z) > 4.0


## A flat roof of one mass, as free ground for furnish(): so far in from its edge.
static func free_on(m: Dictionary, inset := 0.7) -> Rect2:
	var size: Vector3 = m["size"]
	var at: Vector3 = m["at"]
	var most := inset
	for corner: float in m.get("corners", []):
		most = maxf(most, minf(corner, minf(size.x, size.z) * 0.5) * 0.3 + inset * 0.5)
	return Rect2(at.x - size.x * 0.5 + most, at.z - size.z * 0.5 + most, size.x - most * 2.0, size.z - most * 2.0)


## The ground one mass takes of the roof it stands on.
static func ground_of(m: Dictionary, grown := 0.3) -> Rect2:
	var size: Vector3 = m["size"]
	var at: Vector3 = m["at"]
	return Rect2(at.x - size.x * 0.5 - grown, at.z - size.z * 0.5 - grown, size.x + grown * 2.0, size.z + grown * 2.0)


## What a thing looks like: from afar (0), up close (1), and what it has besides up close (2). In
## colors of its own; empty where there is nothing to see.
static func shape(what: String, tint: int, how: int) -> Array:
	return CityShapes.keep(["on a roof", what, tint, how], _thing.bind(what, tint, how))


static func _thing(what: String, tint: int, how: int) -> Array:
	var thing: Dictionary = THINGS[what]
	var tints: Array = thing["tints"][tint]
	var parts: Array = thing["near"] if how == 2 else thing["parts"]
	if how == 0:
		parts = thing.get("afar", parts + thing.get("far", []))
	var sheet := CityShapes.Sheet.new()
	for part: Array in parts:
		if how == 0 and part[0] == "post":
			continue
		var color: Color = part[3] if part[3] is Color else tints[int(part[3])]
		var turned := Basis(Vector3.UP, deg_to_rad(float(part[5]) if part.size() > 5 else 0.0)) * Basis(Vector3.RIGHT, deg_to_rad(float(part[4]) if part.size() > 4 else 0.0))
		_form(sheet, String(part[0]), part[1], Transform3D(turned, part[2]), color, how > 0)
	return sheet.shape()


## One part: a box, a box with a leaning top (higher toward -z), a post of three sides, a drum, a
## cone, half a ball, a roof with its ridge along z, or a sheet seen from both sides. Its foot is on
## y = 0, and has no underside from afar.
static func _form(sheet: CityShapes.Sheet, form: String, size: Vector3, at: Transform3D, color: Color, near: bool) -> void:
	var x := size.x * 0.5
	var y := size.y
	var z := size.z * 0.5
	var face := func(p: Array) -> void:
		var out: Vector3 = ((p[2] - p[0]) as Vector3).cross(p[1] - p[0]).normalized()
		var way := (at.basis * out).normalized()
		if p.size() == 3:
			sheet.triangle(at * (p[0] as Vector3), at * (p[1] as Vector3), at * (p[2] as Vector3), way, color)
		else:
			sheet.quad([at * (p[0] as Vector3), at * (p[1] as Vector3), at * (p[2] as Vector3), at * (p[3] as Vector3)], [way, way, way, way], color)
	match form:
		"box", "slant":
			var back := y * (0.72 if form == "slant" else 1.0)
			face.call([Vector3(-x, y, -z), Vector3(x, y, -z), Vector3(x, back, z), Vector3(-x, back, z)])
			face.call([Vector3(x, 0, -z), Vector3(x, y, -z), Vector3(-x, y, -z), Vector3(-x, 0, -z)])
			face.call([Vector3(-x, 0, z), Vector3(-x, back, z), Vector3(x, back, z), Vector3(x, 0, z)])
			face.call([Vector3(-x, 0, -z), Vector3(-x, y, -z), Vector3(-x, back, z), Vector3(-x, 0, z)])
			face.call([Vector3(x, 0, z), Vector3(x, back, z), Vector3(x, y, -z), Vector3(x, 0, -z)])
			if near and at.origin.y > 0.3:
				face.call([Vector3(-x, 0, z), Vector3(x, 0, z), Vector3(x, 0, -z), Vector3(-x, 0, -z)])
		"sheet":
			var corners := [Vector3(-x, 0, -z), Vector3(x, 0, -z), Vector3(x, 0, z), Vector3(-x, 0, z)]
			face.call(corners)
			corners.reverse()
			face.call(corners.map(func(p: Vector3) -> Vector3: return p - Vector3(0, y if near else 0.0, 0)))
		"post":
			for k in 3:
				var a := Vector3(cos(TAU * k / 3.0 + 0.5) * x, 0, sin(TAU * k / 3.0 + 0.5) * z) * 1.2
				var b := Vector3(cos(TAU * (k + 1) / 3.0 + 0.5) * x, 0, sin(TAU * (k + 1) / 3.0 + 0.5) * z) * 1.2
				face.call([b, b + Vector3(0, y, 0), a + Vector3(0, y, 0), a])
		"ridge":
			face.call([Vector3(0, y, -z), Vector3(x, 0, -z), Vector3(x, 0, z), Vector3(0, y, z)])
			face.call([Vector3(0, y, z), Vector3(-x, 0, z), Vector3(-x, 0, -z), Vector3(0, y, -z)])
			face.call([Vector3(x, 0, -z), Vector3(0, y, -z), Vector3(-x, 0, -z)])
			face.call([Vector3(-x, 0, z), Vector3(0, y, z), Vector3(x, 0, z)])
		_:
			var sides := 8 if near else 5
			for k in sides:
				var a := Vector3(cos(TAU * k / sides) * x, 0, sin(TAU * k / sides) * z)
				var b := Vector3(cos(TAU * (k + 1) / sides) * x, 0, sin(TAU * (k + 1) / sides) * z)
				var up := Vector3(0, y, 0)
				match form:
					"drum":
						face.call([a + up, b + up, up])
						_round(sheet, at, [a, b, b + up, a + up], 0.0, color)
					"cone":
						_round(sheet, at, [a, b, up], y / maxf(x, 0.1), color)
						if near:
							face.call([b, a, Vector3(0, y * 0.08, 0)])
					_:
						var waist := Vector3(0.78, 1, 0.78)
						var mid := Vector3(0, y * 0.62, 0)
						if not near:
							_round(sheet, at, [a * 0.7, b * 0.7, b + mid * 0.8, a + mid * 0.8], 0.1, color.darkened(0.06))
							_round(sheet, at, [a + mid * 0.8, b + mid * 0.8, up], 1.2, color)
							continue
						_round(sheet, at, [a * 0.82, b * 0.82, b + mid * 0.5, a + mid * 0.5], -0.2, color.darkened(0.12))
						_round(sheet, at, [a + mid * 0.5, b + mid * 0.5, b * waist * 0.8 + mid * 1.4, a * waist * 0.8 + mid * 1.4], 0.7, color)
						_round(sheet, at, [a * waist * 0.8 + mid * 1.4, b * waist * 0.8 + mid * 1.4, up], 2.0, color)


## One side of something round, its points lit as if there were no edges between them. up: how much
## they look up against how much they look out.
static func _round(sheet: CityShapes.Sheet, at: Transform3D, p: Array, up: float, color: Color) -> void:
	var points: Array[Vector3] = []
	var facing: Array[Vector3] = []
	for one: Vector3 in p:
		var out := Vector3(one.x, 0, one.z)
		out = out.normalized() if out.length_squared() > 0.0001 else Vector3.ZERO
		points.append(at * one)
		facing.append((at.basis * (out + Vector3(0, up if out != Vector3.ZERO else 1.0, 0)).normalized()).normalized())
	if points.size() == 3:
		CityShapes._smooth_triangle(sheet, points[0], points[1], points[2], facing[0], facing[1], facing[2])
		sheet.c.append_array([color, color, color])
	else:
		sheet.quad(points, facing, color)


# --- Up close ---------------------------------------------------------------------------------

## The things, with what throws their shadow; and for a city that is drawn all at once, how they
## are from afar.
static func put(kit: RefCounted, things: Array) -> void:
	for thing: Array in things:
		kit.in_turn(_put_thing.bind(kit, thing))


static func _put_thing(kit: RefCounted, thing: Array) -> void:
	var what: String = thing[0]
	for how in 3:
		var made := shape(what, thing[2], how)
		if made[0].is_empty():
			continue
		kit.put(made, thing[1], Color.WHITE, "paint", [FAR, MAIN, FINE][how])
		if how == 0 and float(THINGS[what]["foot"].x) > 1.0:
			kit.put([made[0], made[1]], thing[1], Color.WHITE, "paint", SHADE)


## What is solid of masses and things over a roof.
static func firm(kit: RefCounted, masses: Array, things: Array) -> void:
	for m: Dictionary in masses:
		var size: Vector3 = m["size"]
		if size.y > 0.1:
			size.y = float(m.get("tall", size.y))
			kit.solid(size, (m["at"] as Vector3) + Vector3(0, size.y * 0.5, 0))
		if m.has("lid"):
			kit.solid_lid(m)
	for thing: Array in things:
		var box := box_of(thing)
		if box.size.y > 0.0:
			kit.solid(box.size, box.get_center())


## The box a thing is solid as, in the house's own space (nothing high: it is not).
static func box_of(thing: Array) -> AABB:
	var at: Transform3D = thing[1]
	var foot := _foot(thing[0], roundi(at.basis.get_euler().y / (PI * 0.5)))
	return AABB(at.origin - Vector3(foot.x * 0.5 - 0.1, 0, foot.y * 0.5 - 0.1), Vector3(foot.x - 0.2, THINGS[thing[0]]["tall"], foot.y - 0.2))


## A mass that stands on a roof: walls with the windows drawn on, and the roof on them.
static func raise(kit: RefCounted, m: Dictionary, trim: Color) -> void:
	var own := int(m.get("own", 0))
	var size: Vector3 = m["size"]
	var on := Transform3D(Basis(), m["at"])
	var up := on * Transform3D(Basis(), Vector3(0, size.y, 0))
	if size.y > 0.1:
		kit.put_face(walls_of(m), on, m["color"], m["look"], own)
		if kit.takes(FAR):
			kit.put_face(walls_of(m, 2), on, m["color"], m["look"], own, FAR)
		kit.put(CityShapes.extrude(outline(m, -0.05, 2), 0.0, size.y), on, Color.WHITE, "paint", SHADE)
	var brim: float = m.get("brim", 0.0)
	if brim > 0.0 or not m.has("lid"):
		kit.put(CityShapes.extrude(outline(m, brim), 0.0, 0.2, true, true), up * Transform3D(Basis(), Vector3(0, -0.06, 0)), m["roof"] if not m.has("lid") else trim)
		if kit.takes(FAR):
			kit.put(CityShapes.extrude(outline(m, brim, 2), 0.0, 0.14), up, m["roof"], "paint", FAR)
	if not m.has("lid"):
		return
	var look: int = m.get("roof_look", PLAIN)
	var made := lid_of(m, true)
	kit.put_face(made[0], up, m["roof"], look, own)
	if not made[1][0].is_empty():
		kit.put([made[1][0], made[1][1]], up, trim)
	if not made[2][0].is_empty():
		kit.put([made[2][0], made[2][1]], up, m.get("ends", m["color"]))
	made = lid_of(m, false)
	if kit.takes(FAR):
		kit.put_face(made[0], up, m["roof"], look, own, FAR)
	for part: int in [0, 2]:
		if not made[part][0].is_empty():
			kit.put([made[part][0], made[part][1]], up, Color.WHITE, "paint", SHADE)
			if part == 2:
				kit.put([made[2][0], made[2][1]], up, m.get("ends", m["color"]), "paint", FAR)


# --- From afar --------------------------------------------------------------------------------

## The edge of a shophouse's front over its roof as it is from down the street, along its side
## too on a corner: a parapet with its step, or the eave of a roof of tiles.
static func crest(front: String, w: float, corner: int) -> Array:
	return CityShapes.keep(["crest", front, snappedf(w, 0.05), corner], _crest.bind(front, snappedf(w, 0.05), corner))


static func _crest(front: String, w: float, corner: int) -> Array:
	var sheet := CityShapes.Sheet.new()
	var x := w * 0.5
	var ways := [[Vector3(-x, 0, 0), Vector3(x, 0, 0), Vector3(0, 0, -1)]]
	if corner != 0:
		ways.append([Vector3(corner * x, 0, 0), Vector3(corner * x, 0, DEEP), Vector3(corner, 0, 0)])
	var upright := func(a: Vector3, b: Vector3, tall: float, out: Vector3) -> void:
		var up := Vector3(0, tall, 0)
		sheet.quad([a + out * 0.26, b + out * 0.26, b + out * 0.26 + up, a + out * 0.26 + up], [out, out, out, out])
		sheet.quad([a - out * 0.05, b - out * 0.05, b - out * 0.05 + up, a - out * 0.05 + up], [-out, -out, -out, -out])
	for way: Array in ways:
		var a: Vector3 = way[0]
		var b: Vector3 = way[1]
		var out: Vector3 = way[2]
		match front:
			"tiles":
				var tip := out * 0.94 + Vector3(0, 0.1, 0)
				var top := Vector3(0, 0.55, 0)
				var facing := (out * 0.43 + Vector3.UP * 0.9).normalized()
				sheet.quad([a + tip, b + tip, b + top, a + top], [facing, facing, facing, facing])
				var low := out * 0.26 - Vector3(0, 0.05, 0)
				var under := (out - Vector3.UP).normalized()
				sheet.quad([a + tip, b + tip, b + low, a + low], [under, under, under, under])
			"stepped":
				upright.call(a, b, 0.67, out)
				if out.z < 0.0 and corner == 0:
					upright.call(Vector3(-1.25, 0.67, 0), Vector3(1.25, 0.67, 0), 0.8, out)
			"cornice":
				upright.call(a, b, 0.36, out)
			"plain":
				upright.call(a, b, 0.74, out)
	return sheet.shape()
