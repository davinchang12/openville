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
| `model.parts` | Up to 16 primitives: `box`, `cylinder`, `cone`, `sphere`, `capsule` |
| part `size` | Meters `[x, y, z]`. Cylinders/spheres/capsules use `x` as diameter, `y` as height |
| part `offset` | Center of the part. The item's origin is on the ground, so a 1 m tall box sits at `y = 0.5` |
| part `rot` | Rotation in degrees `[x, y, z]` |
| part `color` | A name from `content/palette.json` (no hex codes, which keeps the world consistent) |
| part `material` | What the surface is made of: `paint`, `concrete`, `asphalt`, `glass`, `window` (glows at night), `light` (lamps), `metal`, `plastic`, `wood`, `foliage`, `cloth`, `skin`, `rubber`, `dark`, `sign`. Optional: guessed from the color name |
| `tags` | Behaviours, see below |
| `solid` | `true` if people and cars should bump into it |
| `economy.price` | Price in dollars |
| `license` | `CC-BY-4.0` or `CC0-1.0` |
| `author` | Your name or GitHub handle |

Models face **-Z** (the front of a vehicle or the customer side of a stall points to -Z). The engine renders materials in the semi-realistic style (grime, normal detail, reflections), so pick colors and materials, not textures.

### Tags (behaviours)

There are no inventory screens or on-screen button prompts. Whatever the player can use glows softly, and **E** uses it.

| Tag | What it does | Extra fields |
|---|---|---|
| `pickable` | Picked up into the player's hands (one thing at a time). If it is also `edible`, it is eaten or drunk on the spot instead | — |
| `edible` | Restores energy | `effects.energy` |
| `vendor` | A seller who calls out what they sell when you walk up. E buys (food is eaten right away), Q asks about the next thing | `vendor.sells: [item ids]`, `vendor.speaker: {"en": ...}` |
| `deliverable` | Pays a reward when carried to a drop-off | `deliverable.reward` (dollars) |
| `dropoff` | Takes deliverables automatically when the player walks up carrying one | — |

Want a new behaviour (sit, push, repair, cook...)? Open an issue first. New tags need a small code change in `core/`.

## Add a vehicle

Same idea, in `content/base/vehicles/` or `content/regions/<region>/vehicles/`, with `max_speed` (m/s), `acceleration`, `braking` and `steering`. Optional: `seat` (where the rider sits, `[x, y, z]`) and `rider_visible` (`true` for scooters and bikes, `false` for cars).

## Add a region (your city!)

1. Create `content/regions/<your_city>/region.json`. Copy Bayport's or Jakarta's as a template.
2. Set the layout (`city`), the building style (`city.buildings`) and where things spawn (`spawns`, heights are relative to the ground).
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
| `wall_colors`, `awning_colors`, `sign_colors` | Palette names (`"stripe"` makes a striped awning) |
| `shop_names` | Text on the shop signs |
| `tower_chance` | How often a taller building fills the middle of a block |

`traffic` sets the cars on the streets: `count`, `vehicles` (vehicle ids) and `speed` (`[min, max]` m/s). Cars keep to the region's `driving_side`.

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
- Run `godot --headless --path . res://tests/test_runner.tscn` before opening a PR, and add a test for new behaviour.
- Performance target: smooth on a MacBook Air M1 and a mid-range phone.
