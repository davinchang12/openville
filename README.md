# Openville

**A free, open source, semi-realistic open-world city that runs on the devices people already own, and that anyone can help build.**

![Bayport and the island from the air](docs/screenshots/island.png)

## Why

Big open-world games are amazing, but playing them means owning a recent console or gaming PC *and* buying the game. Most people in the world have a phone or an ordinary laptop instead.

Openville is for them: a living city you can explore for free on modest hardware, where the world grows through contributions from people everywhere.

## Play in your browser

Once GitHub Pages is on for this repository (Settings > Pages > Source: GitHub Actions), every push to `main` publishes the browser version to **https://davinchang12.github.io/openville/**. It runs on WebGL 2 in the lighter quality tier, so phones, Chromebooks and old laptops can play too. Click the game once to turn the sound on (browsers start audio only after a click).

## What works today

- **An island to explore**: a generated island over 4 km across with mountain ranges, hills, forests, rivers, swamps with mangroves, palm beaches, the open sea and small islands offshore. Terrain streams in around you, so it stays light
- **Towns, villages and the roads between them**: highways leave Bayport and wind across the island to two towns and five villages, with houses, shop rows, street vendors and name signs. Bridges carry the roads over rivers and lakes, and other cars drive them with you
- **Boats**: a motorboat waits at a pier off Bayport. It floats, rocks on the swell, and stops before it runs aground
- **Bayport**, a fictional sunny coastal city on its east shore: shophouse rows with glass storefronts, awnings and shop signs, power lines and street lamps, taller buildings
- **Semi-realistic look** with quality tiers: soft shadows, ambient occlusion, bounce light and haze on laptops; a lighter version for phones and the browser
- **Day and night**: golden hour, dusk, glowing windows and street lights at night
- **People who move like people**: walking animations for you and the pedestrians
- **Traffic**: cars drive the streets in their lanes, stop at traffic lights, turn at intersections, brake for you, and honk (and complain) if you block or ram them
- **Sound**: engines that rev with speed, horns, footsteps, a city that hums by day and chirps with crickets at night
- **Drive, ride, or take a car**: scooter, hatchback and taxi; walk up to a car in traffic and press E to take it (it stays yours in your save)
- **Trains and buses**: a railway round the island and two bus lines, by the clock. Get on through a door, look out of the window, get off where you like, or skip to the next stop; mind the inspector if you have no ticket
- **Minimap**: turns with the camera, shows shops, fuel, the police, the hospital and home, and draws the way to where you are going
- **A phone (P)**: a map of the whole island (tap a place and follow the way there, by road when you drive), delivery work from shop to shop, messages from people you know, your bank, a small stock market, and a camera that takes pictures
- **Work with a plan**: people around town have something for you: one story of thirteen missions with two endings, a second one that Jun and Dita share, three side stories, and two jobs planned on the wall of your garage: a bank, and the hold of a plane. Fail, and you go on from the last checkpoint; done, play it again from the phone for a better medal
- **Races and pastimes**: eleven races by car, motorbike, bicycle, boat and on foot against rivals who drive them; a shooting range with medals; darts, hoops, arm wrestling, fishing and golf for a stake
- **Things to find**: radio parts, painted cabinets to photograph, message bottles and stunt jumps, and a list on the phone of how much of it all you have done
- **Money that means something**: shops you can buy pay you every week; tills and an armoured van can be robbed, and are remembered
- **Pedestrians** stroll the blocks and cross the street at zebra crossings when the cars have red
- **No inventory screens, no button prompts**: you carry things in your hands, food is eaten on the spot, sellers talk to you, and whatever you can use glows softly
- **Earn and spend**: deliver parcels by carrying them to the drop-off, buy hot dogs and coffee from street vendors
- **Your world, saved locally**: only what changed is saved (a few KB), in eight slots and an autosave, works offline
- **Regions**: Bayport is the default; a Jakarta-inspired district shows how the community can add their own cities

| | |
|---|---|
| ![Street vendor](docs/screenshots/vendor.png) | ![Carrying a parcel](docs/screenshots/carrying.png) |
| ![Riding a scooter](docs/screenshots/riding.png) | ![Night](docs/screenshots/night.png) |
| ![Phone: jobs](docs/screenshots/phone_jobs.png) | ![Phone: map](docs/screenshots/phone_map.png) |
| ![Countryside and mountains](docs/screenshots/countryside.png) | ![Beach](docs/screenshots/beach.png) |

![A street in Bayport](docs/screenshots/street.png)

## Play it

1. Download **Godot 4.7** (free, no install needed): https://godotengine.org/download
2. Clone this repo, open Godot, choose **Import**, and select `project.godot`.
3. Press **F5** (or the ▶ button) to play.

| Action | Keys |
|---|---|
| Move / run / jump | WASD · Shift · Space |
| Crouch (running: slide; swimming: dive; from behind: take someone down with F) | C |
| Vault, climb, pull up from a ledge | Space at it |
| Whistle, crouched | Q |
| Aim · fire · reload · next weapon | right mouse button · left mouse button or F · R · X or the wheel |
| Behind cover and away from it | Z |
| Slow time for a few seconds | T |
| Camera: nearer, further, first person, cinematic at the wheel · look behind | V · B |
| Radio, at the wheel | R |
| Handbrake (at the wheel) | Space |
| Look | Mouse (click to capture) |
| Use whatever glows (buy, pick up, ride, take a car, get off) | E |
| Ask a seller about something else · honk while driving | Q |
| Put down what you carry | G |
| Check money and time | Tab |
| Phone (map, work, messages, bank, camera) | P |
| On the phone's map | drag, wheel, click to mark a place (keys: I J K L, + −, Enter; gamepad: right stick, triggers, X) |
| Pause | Esc |
| Save · load | F5 · F9 |
| What every key does, and moving them | H |

A gamepad does all of it too: the left stick walks, the right one looks, Start pauses. Any action can go on another key or button in the settings.

Other regions: `godot --path . -- --region=jakarta`. How much is drawn follows what your device can do by itself; to hold it to the lighter graphics: `-- --quality=low` (or a step of `core/quality.gd` by name: `least`, `phone`, `browser`, `laptop`, `full`). In the browser: `?quality=low&region=jakarta`.

On a phone or a tablet the controls are on the screen: the left thumb walks or steers, the right one looks round and has the buttons. The browser version can be installed (Add to Home Screen) and played without a connection after the first visit.

## Contribute

The easiest way to help is adding **content**: a new item, vehicle or vendor is one JSON file, no programming needed. A whole new city is a folder. See [CONTRIBUTING.md](CONTRIBUTING.md).

```text
content/
  palette.json        shared colors
  ui/strings.json     UI text per language
  base/               items and vehicles used everywhere
  regions/<region>/   a city: region.json (layout, building style, spawns) + local items and vehicles
core/                 engine code (GDScript)
addons/               what is done when the game is exported
tests/                headless tests and screenshot tool
tools/                content validator (runs in CI)
prototypes/           experiments, like the art style comparison
```

## Export

Openville reads its content (JSON and WAV files) at runtime, so exports must include them: in **Project → Export**, add `content/*` to *Filters to export non-resource files/folders*. The shapes of vehicles and other models are worked out while the game is exported (`addons/at_export`), so that no player waits for that; it adds about 2 MB.

The published browser version runs on an engine of our own build: Godot's own source, made for speed instead of size and without the parts the game does not use (`tools/build_template.sh`; CI builds it when that file changes and keeps it). It differs from Godot's in two places (`tools/web_engine.patch`, which says why): the programs of the graphics card, for which the page waits, are made when something is drawn with them and not four at a time for every new shader; and what scripts ask of each other is read once and kept, not anew for every one that asks, which makes the title come sooner. Delete the patch and its two lines in the script to do without; for another version of Godot the build stops if the patch does not fit. The official web template works as well, a little slower.

## Run the tests

```bash
python tools/validate_content.py
godot --headless --path . res://tests/test_runner.tscn
```

## License

Code: [MIT](LICENSE). Content (`content/`, screenshots): [CC BY 4.0](LICENSE-CONTENT.md).
