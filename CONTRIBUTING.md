# Contributing to Openville

Thanks for helping build the city! Most contributions are **content**: plain JSON files, no programming needed.

## Add an item in 5 minutes

1. Pick where it belongs:
   - Used everywhere (a bottle, a bench) → `content/base/items/`
   - Specific to a city (a hot dog cart, a tuk-tuk) → `content/regions/<region>/items/`
2. Copy a similar existing file and rename it. The file name must match the part of the `id` after the dot (`bayport.coffee` → `coffee.json`).
3. Edit the fields (see the reference below).
4. Run the validator: `python tools/validate_content.py`
5. Add your item to the region's `spawns` to see it in the game, then open a pull request.

### Example

```json
{
	"id": "bayport.coffee",
	"name": { "en": "Coffee", "id": "Kopi" },
	"model": { "parts": [
		{ "type": "cylinder", "size": [0.08, 0.13, 0.08], "color": "cup_white", "offset": [0, 0.065, 0], "material": "plastic" },
		{ "type": "cylinder", "size": [0.085, 0.02, 0.085], "color": "dark", "offset": [0, 0.135, 0], "material": "plastic" }
	]},
	"tags": ["pickable", "edible"],
	"effects": { "energy": 25 },
	"economy": { "price": 3 },
	"license": "CC-BY-4.0",
	"author": "your-github-name"
}
```

### Field reference

| Field | Meaning |
|---|---|
| `id` | `<base or region>.<snake_case_name>`, unique |
| `name` | Display name per language. `en` is required, others optional |
| `model.parts` | Up to 16 parts (a vehicle 40): `box`, `rounded` (a box with its edges rounded, `radius` in meters), `cylinder`, `cone`, `sphere`, `capsule`, `prism`, `seat` (looks along -Z: `places` 1 or 2, `shell` the color of its back), `ring` (looks along -Z: `size` `[diameter, diameter, depth]`, `hole` how wide the opening is), `helm` (a steering wheel, looks along +Z), and `loft` and `wheel` (see [Draw a car](#draw-a-car)) |
| part `size` | Meters `[x, y, z]`. Cylinders/spheres/capsules use `x` as diameter, `y` as height |
| part `offset` | Center of the part. The item's origin is on the ground, so a 1 m tall box sits at `y = 0.5` |
| part `rot` | Rotation in degrees `[x, y, z]` |
| part `mirror` | `true` draws the part a second time on the other side (`x` turned round): one door mirror makes two |
| part `color` | A name from `content/palette.json` (no hex codes, which keeps the world consistent) |
| part `material` | What the surface is made of: `paint`, `lacquer`, `concrete`, `asphalt`, `glass`, `window` (glows at night), `light` (lamps), `metal`, `plastic`, `wood`, `foliage`, `cloth`, `skin`, `rubber`, `dark`, `sign`, `cabin` (the inside of a vehicle that is lit after dark), `carpaint` (a vehicle's bodywork), and beside that `gloss` (black glass and trim), `bars` and `net` (a grille), `plate` (a number plate, its letters drawn on it). Optional: guessed from the color name |
| `tags` | Behaviours, see below |
| `solid` | `true` if people and cars should bump into it |
| `economy.price` | Price in dollars |
| `license` | `CC-BY-4.0` or `CC0-1.0` |
| `author` | Your name or GitHub handle |

Models face **-Z** (the front of a vehicle or the customer side of a stall points to -Z). The engine renders materials in the semi-realistic style (grime, normal detail, reflections), so pick colors and materials, not textures. A part's `material` says what it is made of: `paint` (plaster), `lacquer` (shiny paint, what a part without a `material` gets), `concrete`, `asphalt`, `glass`, `window` (glass with a lit room behind it), `light`, `metal`, `plastic`, `wood`, `foliage`, `cloth`, `skin`, `rubber`, `dark`, `sign`.

### Tags (behaviours)

There are no inventory screens or on-screen button prompts. Whatever the player can use glows softly, and **E** uses it.

| Tag | What it does | Extra fields |
|---|---|---|
| `pickable` | Picked up into the player's hands (one thing at a time). If it is also `edible`, it is eaten or drunk on the spot instead | — |
| `edible` | Restores energy | `effects.energy` |
| `vendor` | A seller who calls out what they sell when you walk up. E buys (food is eaten right away), Q asks about the next thing | `vendor.sells: [item ids]`, `vendor.speaker: {"en": ...}` |
| `deliverable` | Pays a reward when carried to a drop-off | `deliverable.reward` (dollars) |
| `dropoff` | Takes deliverables automatically when the player walks up carrying one | — |
| `sleep` | A bed: E sleeps until that hour of the morning, which saves the game (sold by a vendor and also `pickable`, it is a room for the night: buying it is the sleep) | `effects.sleep_until` (hour) |
| `wardrobe` | Puts on the next shirt the player owns (the blue they start in and every one they have worn). With more in it than shirts, Q goes through all of it on yourself, piece by piece. With only one shirt it does not glow | — |
| `cash` | Money, pocketed on the spot (what is worth taking in someone else's home) | `cash.amount` (whole dollars) |

Want a new behaviour (sit, push, repair, cook...)? Open an issue first. New tags need a small code change in `core/`.

## Add a vehicle

Same idea, in `content/base/vehicles/` or `content/regions/<region>/vehicles/`, with `max_speed` (m/s), `acceleration`, `braking` and `steering`. Optional: `seat` (where the rider sits, `[x, y, z]`), `grips` (what a rider holds on to: the middle of the right grip, `[x, y, z]`; the left one is across from it), `rider_visible` (`true` for scooters and bikes, `false` for cars; a rider in the open is hurt by a crash from 3 m/s and thrown off from 6 m/s, where a car's driver is hurt from 12 m/s), `engine_sound` and `horn_sound` (paths under `content/`, like `sounds/engine_car.wav`) and `engine_pitch`. `security` says what it takes to get into one parked in the street: `locked` (the share of them locked, 0 to 1), `alarm` (the share of the locked ones with an alarm) and `break_in_seconds` (breaking the window and reaching in for the lock, before the door). Which ones is chosen by where each is parked, not by the dice. Without it, nothing is ever locked.

### Draw a car

A car is a skin over cross-sections, with its windows and lamps painted on. Copy the nearest one in `content/base/vehicles/` and move the numbers. The hatchback is two lofts (body and cabin), four wheels, a dark box for the underside, door mirrors, and what is inside: seats, a dashboard, a steering wheel.

**`loft`** is the skin. It has no `size`:

| Field | Means |
|---|---|
| `sections` | 2 to 20 cross-sections from front to back, each `[z, half_low, half_high, y_low, y_high]`: where it is, its half width at the bottom and at the top, its lowest and its highest point. A bonnet, a raked windscreen and a roof are only `y_high` going up and down. Put sections close together where the shape bends (a bumper), far apart where it does not |
| `corner` | how round each cross-section is: 0.05 a rectangle, 1 an ellipse, 0.3 to 0.45 a car |
| `points` | how many points go round it (16; 8 to 12 for something small) |
| `profile` | a cross-section with a shape of its own, in place of `corner` and `points`: a body with sills and a shoulder that catches the light is `soft`, `crisp`, `square`, `low`, `hips` or `van`, a cabin that bends over to its roof `cabin` or `cabin_square` (`PROFILES` in `core/model_faces.gd`) |
| `arches` | wheel arches, `[z, y, radius]`: an opening in the lower edge round that point, dark inside |
| `lip` | the edge round each arch: `[how wide, how far it stands out]`, in the color of the skin, or `[wide, out, color, material]` for a strip of plastic |
| `lining` | the color of the inside, seen through its windows (default `dark`); with one it is lit after dark |
| `open` | `true` leaves out the underside, for a skin whose bottom nobody sees |
| `well` | an open boat, or the inside of a car under its cabin: hollows the hull out `from` one z `to` another, down to `floor` (y) and `wall` (m) in from its skin, with a `color` and `material` inside and a `"rim": [wide, high, color, material]` round it. The sections go up to the gunwale all along |
| `marks` | up to 20 flat shapes (60 on a vehicle) painted on the skin, each cut into it, so they cost no draw call and never flicker |

A **mark** has a `color`, a `material`, and:

| Field | Means |
|---|---|
| `from` | where you look from: `front` and `back` (the shape is `[x, y]`), `side` (both sides), `left`, `right` (`[z, y]`), `top` (`[x, z]`) |
| `shape` | the points round it, with no hollow corners. Two points are the corners of a rectangle (a door's edge is a rectangle 1.5 cm wide) |
| `mirror` | `true` for a second one with `x` turned round (a pair of headlamps) |
| `depth` | `[from, to]` along the way you look, to keep a lamp from running back along the body |
| `sunk` | how far it lies in the skin (m), with sides round it: a grille 0.03. Less than nothing stands out of it: a door handle -0.02, a plate -0.01 |
| `seen` | `close` for a pane in a frame that is dark too: from afar only the frame is drawn |
| `role` | what the game does with it. `front_bumper`, `rear_bumper`, `hood` and `door` are panels: what is painted with one comes off in a crash. `tail_lamp` brightens when braking, and is the rear signal and the reverse light. `head_lamp` is the front signal. `driver_window` is the window broken to get in: a vehicle that can be locked needs one |

**`wheel`** is a tyre and its rim: `size` is `[width, diameter, diameter]`, `color` the rim's, `spokes` how many (0: a plain steel wheel), `style` how they go (`star`, `twin`, `fork`, `blade`, `slim`), `rim` how much of the wheel it is (0.68), `inside` the color of its depth, `disc` a motorbike's brake as a share of the wheel. Give the one on the left and `mirror` it. Each wheel follows the ground under it, rolls, and steers if it is in front of the middle. A vehicle on land needs at least one.

Give the bodywork the material `carpaint`. A model with `carpaint` in it is drawn as one mesh whatever its colors, so everything else on it has to be `plastic`, `metal`, `glass`, `rubber`, `dark`, `cloth`, `wood`, `paint`, `cabin` or `light`. `paints`, a list of palette colors next to `model`, is what the bodywork comes in: which car has which goes by the car, not by the dice. Witnesses and the police radio name a car by it, so every color in `paints` needs a word of its own in `content/ui/strings.json`, as `color_<name>`.

`model.box` (`[[x, y, z], [x, y, z]]`, lowest corner and highest) is what the vehicle collides with. Without it that is the box round all of its parts, mirrors too. Keep the body at least 25 cm off the ground, where the collision box starts.

`model.seats` lists where people sit, their hips as `[x, y, z]`, the driver first, for a car that keeps to the right (the sides are swapped where they keep to the left). Whoever is in it is drawn there: leave `"open": true` on the body's loft so that it has no floor of its own under the cabin, and keep the glass see-through dark. A wheel with `"open": true` is only its spokes (a motorbike's, a bicycle's).

A part with `"driver": true` (the steering wheel, the dials) goes to the side the driver sits on.

A car is seen from an arm's length and from across the street. From beyond about 7 m on a phone, and 20 on a large screen, it is drawn with less (and on a phone only the nearest one ever has all of it: `core/up_close.gd`): skins without their finest marks, simpler wheels, plain boxes for seats and small rounded parts. That is worked out for you (`further` in `core/model_faces.gd`) and costs no draw call. A part with `"seen": "close"` (a wiper) is not there at all from further off, one with `"seen": "further"` only then. Aim at 8,000 triangles or fewer close by (10,000 at most) and 3,500 beyond that (4,000 at most). From afar a third, simpler mesh is made for you, of 1,000 at most. It keeps the car's face (headlamps, what they are let into, a `net` or `bars` grille 11 cm high or more) and leaves out other marks narrower than 14 cm, so give a car a grille of one of those materials. `tests/parts/vehicles.gd` prints what each vehicle takes, and the pictures `studio_vehicles_front` and `studio_vehicles_back` that CI draws of a branch named `look/...` show them all.

### How it drives

How it holds the road is its `handling` (every field optional, with these defaults):

```json
"handling": {"weight_front": 0.5, "grip_front": 1.4, "grip_rear": 1.4, "drive_rear": 0,
             "peak_slip": 8, "slide_grip": 0.7, "handbrake_grip": 0.25, "turn_in": 16, "soft": 1}
```

| Field | Means |
|---|---|
| `weight_front` | share of the weight on the front wheels (0.2 to 0.8): about 0.6 for a front-engined car, 0.4 for a scooter |
| `grip_front`, `grip_rear` | what each axle's tyres hold, in g of the weight on them, on a dry road (0.3 to 3). The front sets how sharp the car turns at speed; give the rear a little more than the front and the car runs wide when pushed (safe), less and the tail comes round |
| `drive_rear` | share of the drive at the rear wheels: 0 front-wheel drive, 1 rear-wheel drive. Power at the rear can push the tail out |
| `peak_slip` | the slide angle (degrees) where the rear tyres give up and start to slide |
| `slide_grip` | share of grip a sliding tyre keeps: lower, and a slide lasts longer |
| `handbrake_grip` | share of the rear's grip left with the handbrake on: lower, and the back steps out further |
| `turn_in` | how fast it takes up a turn, in rad/s² (2 to 40): a sports car over 20, a bus under 4 |
| `soft` | how much the body leans on its springs (0 to 3) |

Next to it:

| Field | Means |
|---|---|
| `mass` | kilograms (5 to 40,000). When two vehicles touch, the lighter one gives way by it, and is hurt more |
| `gears` | the share of the top speed each gear runs out at, the last one 1. The engine's note follows. Up to half the top speed the engine gives all of `acceleration`, then less and less |
| `shift_seconds` | how long a slow gearbox pulls nothing while it changes (a bus's, a truck's). A quick one goes without |
| `two_wheels` | for a motorbike or bicycle: `lean` (degrees at most), `wheelie` (how eagerly the front comes up with run held, 0 to 2) and `pedal` (energy a second it costs the rider; then it needs no engine) |
| `price` | what the car dealer asks for one. Without it, it is not for sale |

What the workshop can fit is one table, `content/base/workshop.json`: for each slot a list of parts, the simplest first, with a `name`, a `price` and the numbers they multiply (`top_speed`, `pull`, `braking`, `grip`, `armour`; `run_flat` tyres do not burst). Another part is another line.

Without the block a vehicle gets the defaults. Boats have none. `tools/validate_content.py` checks the ranges.

The wheels also say how much water a vehicle takes: it wades, slower the deeper, until the water is over the top of its tallest wheel; deeper than that the engine floods and it sinks. Give `wade_depth` (m) to set that depth yourself, for a truck with a snorkel or a low sports car. Boats (`"water": true`) float.

A vehicle with `"air": true` flies: it has no wheels and no `handling`, and the game turns its rotors, `"rotor": {"at": [x, y, z], "radius": m}` and a `"tail_rotor"` like it. `"camera"` (m) is how far behind it the camera stays. A police vehicle (`"police": true`) has a `"light_bar": [height, z]`, and `"crew": {"role": "tactical", "count": 4}` says who gets out of it if that is not two officers.

An aeroplane is `"air": true` with a `plane` block in place of a rotor: `stall` (m/s, the slowest it flies level), `thrust` (m/s² standing, all engines together), `glide` (metres on for each one down, engine off), `roll` (rad/s), `propellers` (`[{"at": [x, y, z], "radius": m, "blades": n}]`, an engine behind each), `wing` (`{"at", "size"}`, what a wall meets), `floats` (`true`: it comes down on water too) and `gear` (a model of the wheels that go up). `max_speed` and `glide` give its drag, so those are what it does, not limits it is held to.

An airfield is `world.airfield` (what may be there: the head of `core/airfield.gd`) on a yard with a place of its own (`"at"`, `"height"`, `"faces"`: the land is levelled for it). Its `lessons` are the flying school's: what is flown, from where, the `steps` (`core/lesson_steps.gd`) and the number that says the medal (`core/flight_school.gd`).

A vehicle with `"water": true` is a boat: no wheels, no `handling`, but a `mass` and a `"hull"` (`core/boat.gd` rides the swell on it, `y = 0` is its water line):

| Field | What it does |
|---|---|
| `draft` | metres of water it needs under it |
| `planes_from` | m/s from which it climbs out of the water and skims (0: never) |
| `trim`, `leans` | how far its bow lifts (radians), and how far it leans into a turn (radians for each m/s² of it; below 0: out of it) |
| `answers`, `holds`, `grip` | seconds until it swings as it was asked to, the most it can turn against (m/s²), and how soon its keel stops a slide (1/s) |
| `glides` | seconds its way lasts once the engine is cut |
| `rolls`, `pitches` | seconds it takes to swing from side to side, and from end to end |
| `freeboard` | metres it settles before the sea comes over the side |
| `jet`, `astride` | steered only by what it pushes out behind; ridden like a motorbike |
| `motors` | m/s under its little engine, for one that sails: then `"rigging"` has models for its `sails` and for them `furled` (and a `mast`) |

`"pose"` is how whoever has the helm holds themselves (`"ride"`, `"helm"`, or `"drive"` with `model.seats`), and `"eyes": [x, y, z]` where they see from. With `"submarine": {"depth": m, "crush": m, "air": seconds, "hatch": [x, y, z], "lamps": [[x, y, z], ...]}` it also goes under.

## Write a mission

A mission is a JSON file too, and so are the people in it, the shops one can buy and the rooms one can walk into. [docs/missions.md](docs/missions.md) has every field, with examples.

Races, courses on the shooting range, pastimes, things to find and stunt jumps are JSON files as well: [docs/games.md](docs/games.md).

## Add a weapon

One JSON file in `content/base/weapons/` or `content/regions/<region>/weapons/`; the gun store sells it and the rest follows. Make up the name: no real makers or models. Copy the nearest one and move the numbers.

| Field | What it is |
|---|---|
| `class`, `carry`, `hold` | `melee`, `pistol`, `smg`, `shotgun`, `rifle`, `sniper`, `launcher` or `thrown`; `sidearm`, `long`, `melee` or `thrown` (where it is worn); held with `one` hand or `two`, or `throw` |
| `damage`, `parts` | health one hit takes, and what that is multiplied by for `head`, `torso` and `limb` |
| `range`, `far_share`, `reach` | whole damage up to the first distance (m), `far_share` of it from the second; `reach` is as far as it goes (for melee, how near you have to be) |
| `spread`, `bloom`, `bloom_most`, `recoil` | degrees a shot may stray: aimed and still, and from the hip; what each shot of a burst adds, and at most; the kick up and to the side |
| `rate`, `auto`, `magazine`, `reload`, `ammo`, `pellets` | shots a second; does it go on while the trigger is held; rounds; seconds; `light`, `heavy`, `shell`, `rifle` or `canister`; how many leave at once |
| `muzzle`, `left_hand`, `zoom` | where shots leave the model, where the other hand holds it, degrees of view through a scope |
| `loudness`, `flash` | how far off a shot is heard (m; under 30 it is no gunfire to the street); `false` for no flash at the muzzle |
| `one_handed` | `true`: it can be fired or thrown from a seat |
| `throw`, `blast`, `most`, `comes`, `fuse` or `burns` | (thrown) speed (m/s), radius (m), how many you can carry, how many one purchase is, seconds until it goes off, or seconds the ground burns |
| `sticks`, `pours`, `lobs` | `true`: it stays where it lands until it is set off; `true`: it leaves a trail that burns; (launcher) `{"speed": m/s, "blast": m}` of its round |
| `mounts` | where things can be fitted, `{"sight": [x, y, z], "muzzle": ..., "magazine": ..., "under": ...}`; a part of the model with `"mount": "sight"` makes room for one |

The model faces -Z with the palm at the origin, no longer than 1.5 m, and one of its parts has the material `carpaint`, so that the whole of it is one draw.

What can be fitted is a file in `content/base/attachments/`: its `slot`, the `classes` it goes on, a `price`, a small `model` with its origin at the mount, and what it does to the weapon's numbers: `times` multiplies them, `sets` gives them. The bench in the gun store offers it for every weapon that has the place.

## Add a room

A shop, bar or lobby one walks into straight from the street is a file in `content/<pack>/rooms/`. The top of `core/room.gd` explains every field, `core/furniture.gd` has the pieces (each `static func` there is something you can `"put"`), and `content/base/rooms/coffee.json` is a short one to start from. Then say over which door it is: `city.rooms` in the region's file, `{"NAME ON THE SIGN": "base.coffee"}`.

A shop with a counter in `city.shops` (`"walk_in": true`) names its room there instead: `"room": "base.shop_market"`. Such a room is only what one sees: hours, clerk and what is for sale are the shop's. Put a `counter` of 3 m at `[0, 4.65]`, and leave free the way behind it, round its right end and down the middle to the door.

A room needs a lamp, a way through it to everything there is to use (`tests/parts/indoors.gd` walks it) and at most 60,000 triangles. What it `sells` is a list of `{"name", "price"}` with what it does: `energy`, `health`, `head` (how much of a drink it is, 0 to 1), a `prop` to hold, or `"does"`: `pass`, `song`, `teach`, `night`, `rent`.

## Add clothes

A piece of clothing is a file in `content/<pack>/clothes/`: its `part` (`top`, `jacket`, `bottom`, `shoes`, `hat`, `glasses`), `price`, the `colors` of `content/palette.json` it comes in, and by part a `cut` (`tee`, `shirt`), `sleeves`, a `print` (`stripes`, `dots`, `checks`, `sunset`, `leaves`), `legs` or `shape`. Shops name what they have in `"clothes"`. Every colour needs a `color_<name>` line in `content/ui/strings.json`.

Tattoos are drawn by `tools/make_motifs.py`, which writes `content/base/motifs.json`. The folds of clothes, the strands of hair and the relief of a face are drawn by `tools/make_people_sheet.py`, which writes `content/base/people.sheet`: change the tool and run it, never the file.

## Add or improve sounds

Sounds live in `content/sounds/` as WAV files. The current ones are generated by `tools/generate_sounds.py` (procedural, CC0). Better recordings are very welcome: keep the same file name, use CC0 or CC BY material, and keep loops seamless.

The radio's songs are `content/radio/*.mp3`, made by `tools/make_radio.py` (it needs numpy, scipy and ffmpeg): chords, a bass, drums and a tune written down as data and played by a few synthesised instruments. A station is an entry in `STATIONS` in `core/radio.gd`: its name, its host and its songs with their lengths. Songs are not part of the first download: on the web they are fetched when someone tunes in. Only music you made or that is CC0.

## Add a region (your city!)

1. Create `content/regions/<your_city>/region.json`. Copy Bayport's or Jakarta's as a template.
2. Set the layout (`city`), the building style (`city.buildings`) and where things spawn (`spawns`, heights are relative to the ground). A save knows a spawn by what it is and where it stands; give it a `"key"` of its own if you may still move it, and keep the key.
3. Add local items under `content/regions/<your_city>/items/` and vehicles under `vehicles/`.
4. Play it: `godot --path . -- --region=<your_city>`

`city.buildings` controls how your city looks:

| Field | Meaning |
|---|---|
| `floors` | `[min, max]` floors per shophouse |
| `shopfront` | `"glass"` storefronts or `"shutter"` (open front with a rolling shutter) |
| `balcony_laundry` | Clothes drying on balconies (`true`) or potted plants (`false`) |
| `water_tank_chance` | How many roofs have a water tank (0 to 1) |
| `curb` | `"painted"` (black and white) or `"plain"` |
| `service_drops` | Cables from each power pole to the shops (0 for tidy streets) |
| `facades` | How shophouses look, listed as often as you want to see each: `"deco"` (rounded, banded, by the sea), `"arcade"` (arches, shutters, a tiled eave), `"loft"` (brick, tall windows, a cornice), `"modern"` (long windows and balconies) or `"ruko"` (grilles, hoods, a wide sign) |
| `towers` | The same for tall buildings: `"balconies"`, `"piers"` or `"stepped"` |
| `side_walls` | What shows where a building stands taller than its neighbour: `"windows"`, `"mural"`, `"creeper"` or `"bands"` |
| `neon_colors` | `"#rrggbb"` colours of the neon on `deco` and `modern` fronts (leave it out for none) |
| `street_trees`, `park_trees` | `"palm"` or `"shade"`, along the streets and in the parks (without `park_trees`, the same in both) |
| `street_furniture` | What stands along the curb: `"bench"`, `"planter"`, `"hydrant"`, `"shelter"` |
| `power_lines` | Poles with cables (`true`) or lamp columns (`false`) |
| `trim_colors` | Palette names for ledges, courses and frames |
| `wall_colors`, `awning_colors`, `sign_colors` | Palette names (`"stripe"` makes a striped awning) |
| `shop_names` | Text on the shop signs |
| `sells` | What each shop has in its window, `{"BIKE SHOP": "bikes"}`: `arcade`, `bar`, `barber`, `bikes`, `boards`, `books`, `bread`, `cafe`, `chairs`, `clothes`, `flowers`, `glasses`, `groceries`, `hangers`, `ink`, `medicine`, `music`, `noodles`, `phones`, `pictures`, `plants`, `posters`, `pots`, `records`, `ropes`, `shoes`, `sweets`, `tools`, `toys`, `treasure`, `tyres`, `washers`. A shop with another name for its trade (`names.others`) has what the first one has; without `sells` they all have plants |
| `tower_chance` | How often a taller building fills the middle of a block |

`world` (optional) puts the city on a generated island: `seed`, `size` (meters), `island_center` (`[x, z]`, the city is around `[80, 80]`), `island_radius`, `sea_level`, `mountain_height` and `small_islands`. Without it the city is a standalone district with invisible walls.

`traffic` sets the cars on the streets: `count` (the most the streets hold; where a road leads into the city, cars change places with the road's one for one), `vehicles` (vehicle ids), `variants` (for one of those ids, a list of vehicles it may turn out to be, which one by where it sets out from: more kinds of car without moving the dice) and `speed` (`[min, max]` m/s). Cars keep to the region's `driving_side`, and `traffic_light_compliance` (0 to 1) is the share of drivers who stop on red.

`npc_wardrobe` (optional) is what the people on foot wear, one of `WEARS` in `core/wardrobe.gd` (`street`, `office`, `night`, `beach`, `work`, `home`, `jakarta`); a planned city says it by district (`dress`, `style`).

`plates` (optional) is what the number plates look like: `form`, up to seven signs (`A` a letter, `0` a digit, `*` a sun, `#` a leaf: `"AA*0000"`), and the `"#rrggbb"` colors `ink`, `field` and `band` (along the lower edge). Every vehicle has a number of its own, by what it is; a respray gives it another.

A bigger city has a `city.plan` in place of `blocks_x` and `blocks_z`. It is built block by block as the player comes near. Bayport's is the example; `core/city_plan.gd` and `core/city_lots.gd` say what each part means:

- `plan`: `first` (the lowest block, `[x, z]`), `columns` and `rows` (`blocks`: how wide each is in meters; `streets`: how wide the street before each and after the last is, 0 for none), `bend` (how far each line is moved, so streets need not be straight), `map` (a letter for every block) with its `legend` (`district`, and `shore`: `beach`, `quay`, `marina` or `verge` for a block at the edge), `merge` (`[x, z, across, down]`: several blocks made one) `gates` (where roads leave) and `title_at` (optional: which z the title looks at from the sea).
- `districts`: for each its `name`, `buildings` (over the city's own), `blocks` and `row` (how often each kind of block and of building comes), `tall` (`[low, high]` meters), `people` and `cars` (twelve numbers, one for each two hours from midnight: how many are around the player), `parked` (twelve more: how many of a hundred bays along its streets have a car in them; without it, `city.streets.parked`), `dress` (`shirts`, `pants`) and `vehicles`.
- `places`: what one block is, whatever its district says: `{"-5,3": {"blocks": "park"}}`, and `shops` to put a name on a place in a row (`"side,slot"`).
- `names`: for a kind of building, the names it takes in turn. `names.others` gives the second, third and later shop of a name other names, so that a mission's `{"shop": "LAUNDROMAT"}` is one place: a new name in `shop_names` that the story uses needs a line there.
- `landmarks`: `name`, `role` and `block`. Some have a `kind` (`bay`: doors a car fits through; `showroom`).

`world.harbour` says where the boats one may take lie: `berths`, each with a `vehicle` and either a marina's `block` with a `pontoon` (and `side`, 1 or -1), a quay's `block` with `along` (0 to 1), or `pier` (meters back from its end). `fuel` is a pontoon with a pump, `lab` the berth of the submarine, `dive_shop` where on the pier it stands.

`world.sea_sites` is what lies on the sea floor: a `site`, `at` (`[x, z]`) and a `yaw` in degrees. A site is a file in `content/base/sites/` (or the region's own `sites/`): a `model` like a vehicle's, `sinks` (meters of it in the sand), `solid` (boxes `[middle, size, turn]` one cannot swim through) and `relics` (`[item, x, y, z]`). A relic is an item with the tag `relic`: its `economy.price` is what the dive shop pays.

`world.railway` (optional) is a railway: `way`, the places it goes by (`[x, z]`; smoothed into wide curves by `smooth`, no steeper than `grade`), `over` (roads it passes above; it crosses the others on the level), and `stations`, each with a `name`, `at` on the line and the `town` it is for (`""`: the city, which gets the hall with the arched roof). `speed`, `gain` and `stands` (m/s, m/s², s) are how the trains drive, `every` how many hours lie between two of them, `people` twelve numbers, one for each two hours, of how many wait. `fare` is a ticket, `fine` what being caught without one costs. The cars are in `content/base/trains/`: a model like a vehicle's, with its `doors` along it.

`world.buses` (optional) has a `fare`, `people` as above, and `lines`: a `name`, a `color`, `speed`, `gain`, `stands` and `every` as for the trains, and `stops` in the order they come, each `at` a place beside the road: the lane nearest to it is the one the bus stops on, so the side of the road says which way it goes. After the last it drives to the first again.

In towns, `world.settlements.people` says the same as a district's `people`, for a `town` and a `village`.

`city.home` (optional) gives the player a home: `block` (`[x, z]`, which block of the grid: the first shophouse there that is not on a corner, a landmark or a walk-in shop becomes it), `bed` and `wardrobe` (item ids with the `sleep` and `wardrobe` tags). The ground floor is a garage behind a rolling shutter that rises when the player comes near, and a room with the bed and the wardrobe. Without it the region has no home.

`city.houses` (optional) gives the city homes that are not the player's: `blocks` (`[[x, z], ...]`: in each, the first shophouse that is not on a corner, a landmark, a walk-in shop or the player's home), `alarm` (the share of them with a burglar alarm, 0 to 1: which ones is chosen by where they are, not by the dice), `break_in_seconds` (how long forcing the front door takes) and `stash` (an item id with the `cash` tag, standing on the sideboard inside). The ground floor is a front door and a window with a room behind. Forcing the door is a crime for anyone who sees it; when it gives, the alarm, if the house has one, is heard by officers within 50 m. What is taken stays gone in the save; a forced door is mended overnight. Without it the city has none.

`climate` (optional) says what weather comes: under `always`, for each kind of `content/weather.json`, how often it comes against the others, a number or `[number, from hour, to hour]`; `spring`, `summer`, `autumn` and `winter` change what they name of it (0 leaves a kind out). `great` is a storm that comes a few times a year: its `kind`, the `months` it can come in, `chance` that there is one in each `every` days, how many hours it `lasts`, and the kinds that go `before` and `after` it, three hours each. While it is on, whatever has hours is shut, low streets flood and few go out. Which it is on a date follows from the climate and `world.seed`, so every game has the same. A new kind of weather is a line in `content/weather.json` with its name, `weather_<kind>`, in `content/ui`.

Regions are best made by people who know the place. Please avoid stereotypes and keep things respectful.

## Add a language

Add a new top-level key to `content/ui/strings.json` (ISO 639-1 code, like `th` or `ja`), and add `name` entries for items.

## Rules

- **Only original work** (or CC BY / CC0 compatible). No assets ripped from other games, films or apps.
- **No real brands, logos or trademarks.** Use generic or invented names.
- **Keep it light.** Max 16 parts per model, and prefer fewer.
- Respect the [content license](LICENSE-CONTENT.md): your contributions are released under CC BY 4.0 (or CC0 if you choose).

## Code contributions

- Engine code lives in `core/` (GDScript, Godot 4.7). Keep gameplay reading **input actions**, never raw keys, so touch and gamepad keep working.
- No on-screen instruction text in gameplay; use world feedback (glow, characters talking) instead.
- Run `godot --headless --path . res://tests/test_runner.tscn` before opening a PR, and add a test for new behaviour. A run prints the number it draws by (`SEED 1234`): with `-- --seed=1234` it draws the same again, which is how to look into a check that failed once. So dice in `core/` take their seed from `randi()`, never from `randomize()`.
- Performance target: smooth on a MacBook Air M1 and a mid-range phone.
- What a change costs is measured in the game in its window, alone on the machine: `tests/thinking.gd` (its first lines say how) times every car's, every person's and the player's own step inside the game's frames, by kind, with a fixed piece of work beside them as a yardstick. Headless times are not what a player pays (about twice as slow at the clock's pace, about twice as fast with `--fixed-fps`): use them only to compare a branch with main, run the same way, turn about. The budgets are in section 8 of `docs/plans/mechanics-parity.md`.
- Something that many nodes ask every step ("who is near me?") goes through `Nearby.around(group, at, radius)` or `Nearby.along(group, from, to, width)` (`core/nearby.gd`), not through the whole group. The answer is whoever *may* be that near: test the distance yourself. Something only one node asks a step is cheaper going through the group, so leave those alone.
- Anything on wheels that drives itself follows the lanes: `world.lanes` (`core/lanes.gd`) is the junctions and the one-way lanes between them, for the streets and for the roads between towns. A car plans its way one lane at a time, and its traffic picks the next (`next_lane`): `after(lane)` is where it can go on, `back(lane)` the lane the other way, `turn(lane, next)` the points through the junction. The streets and the roads meet at the gates of the city (`leads_out(lane)` is a street's lane to a gate), and a car that drives through belongs from there on to the traffic of that side (`take_over`): what a car does that depends on where it is (stopping for a light, following the road's surface) goes by the lane under its wheels, never by which script or which traffic made it. Each traffic counts its own cars in its own group, and everyone on wheels is in `on_wheels`, which is who a car looks out for. A car that is trying to get somewhere (a patrol car after you, or on its way home) asks the lanes, not a rule of its own about where the streets are: `toward(lane, target)` is the lane to take at a junction by the shortest way, `metres_to(lane, at, target)` how far that way is from anywhere along a lane, so the same question answers "which way", "would it be shorter back" and "am I there". To see what a change does to a chase, run `tests/chase_times.gd` on main and on your branch (its first lines say how). Which lanes leave a junction, and in what order, is part of what a region gives: a car's choice is drawn from them, so one lane more or two swapped and every drive after is another drive (the trace below will say so).
- A change to how traffic is built that should change nothing about how it drives: run `tests/traffic_trace.gd` (its first lines say how) on main and on your branch and compare the two files. The same file means the same cars in the same places for five minutes of driving.
- Someone on foot who has to get to a place they cannot walk straight to asks the ways: `world.ways_on_foot.route(from, to, reach)` (`core/ways.gd`) gives the points to pass through, along the streets, the roads between towns, their bridges and the pier. `reach` is the asker's own test of a straight line (see `_can_go` in `core/person.gd`). A plan costs about half a millisecond out of town: keep it for a second or two, and do not let everyone make theirs in the same frame.
- Everyone on foot who is not the player is a person (`core/person.gd`), and what they are is their role: a row of `ROLES` that says how such a person starts out and, under `may`, what they may go on to from everything they can be doing. Whoever drives a car on wheels is data on the car (`driver`: a role, a look, whether they hit back, whether they lock up) until they get out: nobody is made of them before (`put_out` in `core/main.gd`). People do not bump into cars, so a way on foot past one goes round it: someone put out who runs to the far side of their car goes round its back first (`round_first(points)`, a way off the round as a crossing is). Getting into anything you drive goes through its door, which every vehicle has: `door()` (where you stand, facing it), `door_tried(player)` (whoever is in it has a say; false: not this way in), `entry_seconds()` and `got_in(player)`; the player waits at the door in between (`get_in` in `core/player.gd`), and walking off ends it. Someone who is not from here (sent for a chase, put out of a car) has `backup` set and is gone once walking where nobody can see them; someone from here left out of town is back in it then, at the corner they were walking to (of the nearest block on the town's edge), if nobody can see that corner either. A new kind of person is a new role, not a new script, and no function asks which role someone is. It asks what the role says: `may(next)`, or it just calls `go(next)`, which is refused where the role does not allow it (an officer asked to run from trouble walks on). Someone who belongs somewhere is given a place of their own with `post(way, yaw)`, as a shop's clerk is: they stand there, whatever takes them from it they walk back, and whatever is theirs to tend asks whether they are there (`core/world_item.gd`: `keeper`). A change that should change nothing about what people do: run `tests/people_trace.gd` (its first lines say how) on main and on your branch and compare the two files.
