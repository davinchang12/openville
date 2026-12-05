# Kota design notes

## Vision

An open-world modern city that anyone can play for free on the devices they already own, and that grows through community contributions, region by region.

It is not trying to match AAA games on graphics or cinematic story. Its strengths are different: accessible to almost everyone, owned by its community, and impossible to shut down.

## Four pillars

### 1. Modern city, open world
Streets, shops, vehicles and people. A shared **core** provides universal mechanics (movement, vehicles, economy, NPCs); **region packs** provide local cities, items and rules.

### 2. Do (almost) anything, through systems instead of scripts
Instead of hand-writing each activity, items carry **tags** (properties) and the player has a few general **verbs** (pick up, use, buy, deliver, ride, drop). Activities emerge from combinations. A new item with existing tags automatically creates new possibilities without any code.

### 3. Your world, saved locally (local-first)
- The world runs entirely on the device: offline, no account, no server costs.
- The city is regenerated deterministically from region data, so saves store only the **delta**: removed spawns, items the player added, vehicle positions, player state. Typical size: well under 1 KB.
- Each player's world diverges based on what they do.
- Later: export/import worlds as files, visit a friend's world. Real-time multiplayer is intentionally last.

### 4. Light enough for any device
- Low-poly primitives and a single shared palette (also solves visual consistency across contributors).
- Godot **GL Compatibility** renderer: the one that runs on the web, older GPUs and phones.
- Device profile: 30 FPS cap and no shadows on mobile and web; full settings on desktop.
- Cheap NPCs (no physics bodies, sleep when far away), MultiMesh for repeated details, one collider body for the whole city, parked vehicles skip physics.
- Performance target: smooth on a MacBook Air M1 (8 GB) and a mid-range phone.

## Art direction: semi-realistic

Chosen after comparing six styles on the same street (see `docs/art-styles/comparison.png` and `prototypes/style_showcase/`).

- Real-world materials (painted plaster, asphalt, glass, metal, plastic) with grime and normal detail, instead of flat colors.
- Dense street detail is the signature: shop signs, awnings, window grilles, AC units, water tanks, tangled power lines, parked scooters, street vendors.
- Warm, atmospheric lighting: golden hour, long soft shadows, aerial haze in the distance.
- Quality tiers keep it playable everywhere:
  - **High** (laptops/desktops): Forward+ renderer, soft shadows, SSAO, SSIL, glow, fog.
  - **Low** (phones, browser): Compatibility renderer, same scene with simpler lighting and fewer effects.
- Contributor rules follow from this: models need realistic proportions and a material `kind` per part, and they still respect the polygon budget.

## Architecture

```text
core/
  content.gd       autoload: loads palette, items, vehicles, regions, UI strings; builds models
  game_state.gd    autoload: money (credits), energy, inventory, save file I/O
  main.gd          boots a region, spawns everything, builds/applies save deltas
  city_builder.gd  deterministic city grid from region "city" settings
  world_item.gd    behaviour for every item, driven by tags
  vehicle.gd       arcade driving from JSON stats
  player.gd        movement, interaction, vehicles, inventory actions
  npc.gd           sidewalk pedestrians
  camera_rig.gd    third-person camera
  hud.gd           UI
  input_setup.gd   input actions (keyboard + gamepad); gameplay never reads raw keys
content/           all data (see CONTRIBUTING.md)
```

### Money
Prices are in neutral **credits** (1 credit ≈ 1 US cent). Each region defines `credit_value` and rounding, so base items are priced once for the whole world and still display naturally (`Rp 16.000`, `฿5`, `¥150`).

### Contribution pipeline
1. Contributor adds JSON (and later `.glb` models).
2. CI runs `tools/validate_content.py` (schema, palette colors, part budget, license, references) and the headless smoke test.
3. Region maintainers review regional content; core maintainers review `core/` and `base/`.

## Prior art we learn from

- **Cataclysm: Dark Days Ahead**: proof that a JSON data-driven world can grow through thousands of volunteer contributors.
- **Veloren, Luanti**: open source open worlds with healthy modding communities.
- **OpenRW, OpenLiberty, re3**: reimplementations of GTA. A lesson in what *not* to do: never use another game's assets, names or code.

## Roadmap (rough)

- [x] v0.1: city grid, walking, vehicles, NPCs, data-driven items, delta saves, tests
- [ ] Touch controls + web export published on itch.io / GitHub Pages
- [ ] Rider shown on vehicles, simple animations
- [ ] Traffic (cars following lanes, `driving_side` + `traffic_light_compliance` from region data)
- [ ] Day/night cycle, shop opening hours from region data
- [ ] More verbs: sit, push carts, work shifts, rent a room
- [ ] `.glb` model support with automatic polygon budget checks
- [ ] Hand-authored region maps (OpenStreetMap import as a starting point, respecting ODbL)
- [ ] Second region by a local contributor
- [ ] World export/import
