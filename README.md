# Kota

**A free, open source, modern-city sandbox that runs on the devices people already own, and that anyone can help build.**

![Buying bakso from a street cart](docs/screenshots/bakso_cart.png)

> *Kota* is Indonesian for "city". The name is a placeholder until the community picks a real one.

## Why

Big open-world games are amazing, but playing them means owning a recent console or gaming PC *and* buying the game. Most people in the world have a phone or an ordinary laptop instead.

Kota is for them: an open world you can play for free on modest hardware, where the world grows through contributions from people who know their own cities best.

## What works today (v0.1 prototype)

- A procedurally laid out city grid (deterministic, built from region data)
- Walking, running (uses energy), jumping, third-person camera
- Riding a scooter or driving a small car (arcade handling)
- Pedestrians walking around the blocks
- **Data-driven items**: buy bakso and iced tea from vendors, eat to restore energy, pick up parcels and deliver them for money, drop things anywhere
- **Delta save files**: only what changed from the starting world is saved (a typical save is under 1 KB)
- UI text in English and Indonesian, picked from the system language
- Headless test suite plus a content validator, both run in CI

| | |
|---|---|
| ![Riding a scooter](docs/screenshots/riding.png) | ![City overview](docs/screenshots/overview.png) |

## The four pillars

1. **Modern city, open world**: streets, shops, vehicles, people.
2. **Do (almost) anything**: behaviour comes from *systems* (item tags + player verbs), not hand-scripted missions, so every new item adds new possibilities.
3. **Your world, saved locally**: local-first, works offline, no account, no server.
4. **Light enough for any device**: low-poly style, one shared color palette, GL Compatibility renderer, lighter settings on phones and the web.

Read more in [docs/DESIGN.md](docs/DESIGN.md).

## Play it

1. Download **Godot 4.7** (free, no install needed): https://godotengine.org/download
2. Clone this repo, open Godot, choose **Import**, and select `project.godot`.
3. Press **F5** (or the ▶ button) to play.

| Action | Keys |
|---|---|
| Move / run / jump | WASD · Shift · Space |
| Look | Mouse (click to capture, Esc to release) |
| Interact, ride, get off | E |
| Next item at a vendor | Q |
| Select slot · use or eat · drop | 1–6 · U · G |
| Save · load | F5 · F9 |

A gamepad works for movement and the main actions too.

## Contribute

The easiest way to help is adding **content**: a new item is one JSON file, and no programming is needed. See [CONTRIBUTING.md](CONTRIBUTING.md).

```text
content/
  palette.json        shared colors (every model uses these)
  ui/strings.json     UI text per language
  base/               items and vehicles used everywhere
  regions/<region>/   a city: region.json (currency, layout, spawns) + local items
core/                 engine code (GDScript)
tests/                headless tests and screenshot tool
tools/                content validator (runs in CI)
```

## Run the tests

```bash
python tools/validate_content.py
godot --headless --path . res://tests/test_runner.tscn
```

## License

Code: [MIT](LICENSE). Content (`content/`, screenshots): [CC BY 4.0](LICENSE-CONTENT.md).

---

### Bahasa Indonesia

Kota adalah game sandbox kota modern yang **gratis, open source, dan ringan**. Bisa dimainkan di laptop atau HP biasa tanpa konsol, dan dunianya dibangun bareng komunitas. Mau nambah barang atau kotamu sendiri? Cukup satu file JSON, lihat [CONTRIBUTING.md](CONTRIBUTING.md).
