# Contributing to Kota

Thanks for helping build the city! Most contributions are **content**: plain JSON files, no programming needed.

## Add an item in 5 minutes

1. Pick where it belongs:
   - Used everywhere (a bottle, a bench) → `content/base/items/`
   - Specific to a place (bakso cart, tuk-tuk) → `content/regions/<region>/items/`
2. Copy a similar existing file and rename it. The file name must match the part of the `id` after the dot (`jakarta.es_teh` → `es_teh.json`).
3. Edit the fields (see the reference below).
4. Run the validator: `python tools/validate_content.py`
5. Open the game, add your item to the region's `spawns` to see it, then open a pull request.

### Example

```json
{
	"id": "jakarta.es_teh",
	"name": { "en": "Iced Sweet Tea", "id": "Es Teh" },
	"model": { "parts": [
		{ "type": "cylinder", "size": [0.09, 0.15, 0.09], "color": "tea", "offset": [0, 0.075, 0] },
		{ "type": "box", "size": [0.01, 0.08, 0.01], "color": "red", "offset": [0.015, 0.19, 0] }
	]},
	"tags": ["pickable", "edible"],
	"effects": { "energy": 15 },
	"economy": { "price": 30 },
	"license": "CC-BY-4.0",
	"author": "your-github-name"
}
```

### Field reference

| Field | Meaning |
|---|---|
| `id` | `<base or region>.<snake_case_name>`, unique |
| `name` | Display name per language. `en` is required, others optional |
| `model.parts` | Up to 16 primitives: `box`, `cylinder`, `cone`, `sphere` |
| part `size` | Meters `[x, y, z]`. Cylinders/spheres use `x` as diameter, `y` as height |
| part `offset` | Center of the part. The item's origin is on the ground, so a 1 m tall box sits at `y = 0.5` |
| part `rot` | Rotation in degrees `[x, y, z]` |
| part `color` | A name from `content/palette.json` (no hex codes, which keeps the world consistent) |
| `tags` | Behaviours, see below |
| `solid` | `true` if people and cars should bump into it |
| `economy.price` | Price in **credits** (1 credit ≈ 1 US cent). Each region converts to its currency |
| `license` | `CC-BY-4.0` or `CC0-1.0` |
| `author` | Your name or GitHub handle |

Models face **-Z** (the front of a vehicle or the customer side of a stall points to -Z).

### Tags (behaviours)

| Tag | What it does | Extra fields |
|---|---|---|
| `pickable` | Can be picked up into the 6-slot inventory | — |
| `edible` | Restores energy when used (U) | `effects.energy` |
| `vendor` | Sells items (E to buy, Q for next) | `vendor.sells: [item ids]` |
| `deliverable` | Can be handed in at a dropoff | `deliverable.reward` (credits) |
| `dropoff` | Accepts deliverables | — |

Want a new behaviour (sit, push, repair, cook...)? Open an issue first. New tags need a small code change in `core/`.

## Add a vehicle

Same idea, in `content/base/vehicles/` or `content/regions/<region>/vehicles/`, with `max_speed` (m/s), `acceleration`, `braking` and `steering`.

## Add a region (your city!)

1. Create `content/regions/<your_city>/region.json`. Copy Jakarta's as a template.
2. Set the currency (`credit_value` = how much 1 credit is in your currency), `driving_side`, city layout, colors and spawns.
3. Add local items under `content/regions/<your_city>/items/`.
4. Play it: `godot --path . -- --region=<your_city>`

Regions are best made by people who live there. Please avoid stereotypes and keep things respectful.

## Add a language

Add a new top-level key to `content/ui/strings.json` (ISO 639-1 code, like `th` or `ja`), and add `name` entries for items.

## Rules

- **Only original work** (or CC BY / CC0 compatible). No assets ripped from other games, films or apps.
- **No real brands, logos or trademarks.** Use generic or parody names.
- **Keep it light.** Max 16 parts per model, and prefer fewer.
- Respect the [content license](LICENSE-CONTENT.md): your contributions are released under CC BY 4.0 (or CC0 if you choose).

## Code contributions

- Engine code lives in `core/` (GDScript, Godot 4.7). Keep gameplay reading **input actions**, never raw keys, so touch and gamepad keep working.
- Run `godot --headless --path . res://tests/test_runner.tscn` before opening a PR, and add a test for new behaviour.
- Performance target: smooth on a MacBook Air M1 and a mid-range phone.
