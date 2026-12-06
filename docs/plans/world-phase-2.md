# World phase 2: towns, villages and the roads between them

Goal: leaving Bayport by car leads somewhere. Highways run from the city's edge across the
island to towns and villages, and other cars drive them.

## Data shape

Everything new hangs off one deterministic structure, built once from the region's
`world.settlements` settings and read by every other piece:

```
RoadNetwork
  settlements: Array[Settlement]   # {name, kind: "town" | "village", center: Vector2,
                                   #  radius, height}
  nodes:       Array[Vector2]      # city gates first, then settlement centers
  edges:       Array[Road]         # {a, b: node index, points: PackedVector3Array}
                                   # points every 8 m; y is the graded road surface
  index:       Dictionary          # Vector2i(64 m bucket) -> [edge, segment] pairs
```

- Settlements are picked from flat, dry land, kept apart from the city and from each other.
- Roads link the city and every settlement (a minimum spanning tree plus one loop). Each road
  is an A* path over a 24 m grid that avoids steep ground and water, smoothed, then graded so
  no stretch is steeper than 10 % and none dips below the sea.
- `WorldGen.height()` reads the network: settlements are flattened like the city is, and the
  ground eases into each road's surface. Terrain, collision, trees and the map all follow,
  because they already ask `height()`.

## PRs, in landing order

Stacked: each PR branches from the one before it.

| PR | Change | Depends on |
| --- | --- | --- |
| 1 | `feat(world): RoadNetwork` settlements, graded roads, terrain shaping, roads on the map | trunk |
| 2 | `feat(world): road surface` asphalt ribbons with markings over the graded roads | 1 |
| 3 | `feat(world): villages and towns` houses, shop rows, lamps and name signs | 2 |
| 4 | `feat(traffic): highway traffic` cars driving the roads between towns near the player | 3 |

### PR 1: RoadNetwork

- [ ] Files: `core/road_network.gd` (new), `core/world_gen.gd`, `core/main.gd`,
      `content/regions/bayport/region.json`, `tests/test_runner.gd`, `tests/bench_startup.gd`
- [ ] Builds: the data shape above, wired into `WorldGen.height()` and `map_image()`
- [ ] Result: the minimap and phone map show roads leaving the city and settlement spots
- [ ] Unit: every settlement reachable from the city; no road stretch steeper than 10 %; no
      road point below sea level + 0.5; the terrain under every road point matches its
      surface; same seed gives the same network
- [ ] Live: screenshot of the island map with roads and settlements
- [ ] Perf: boot time from `tests/bench_startup.gd`, trunk baseline first; fails if boot
      grows by more than 1.5 s

### PR 2: Road surface

- [ ] Files: `core/road_mesh.gd` (new), `core/world_gen.gd` (shoulder color), `core/main.gd`,
      tests, screenshot script
- [ ] Builds: asphalt ribbons with a dashed center line and edge lines, in 256 m chunks
- [ ] Result: a two-lane road leaves the city gate and runs into the countryside
- [ ] Unit: a car placed on the road far from the city stands on it and drives 100 m along it
- [ ] Live: screenshot from the road outside the city
- [ ] Perf: boot time; fails if it grows by more than 0.5 s over PR 1

### PR 3: Villages and towns

- [ ] Files: `core/settlement_builder.gd` (new), `core/mesh_batcher.gd` (prism for roofs),
      `core/street_kit.gd` (house), `core/main.gd`, `core/phone_map.gd` (names), tests
- [ ] Builds: villages of detached houses along the road, towns with shop rows at the center
      and houses around them, street lamps, a name sign where the road enters
- [ ] Result: driving out of Bayport you reach a village, then a town
- [ ] Unit: each settlement has buildings; no building overlaps a road
- [ ] Live: screenshots of one village and one town
- [ ] Perf: boot time and frame time standing in a town

### PR 4: Highway traffic

- [ ] Files: `core/highway_traffic.gd` (new), `core/traffic_car.gd` (route hook),
      `core/main.gd`, tests
- [ ] Builds: a few cars on the roads near the player, in both directions, kept on the
      region's driving side; they appear and vanish out of sight
- [ ] Result: other cars pass you on the highway; you can take one with E
- [ ] Unit: cars spawn on roads near the player and make progress along them; a car blocked
      by the player stops; carjacking works out here
- [ ] Live: screenshot of oncoming traffic on the highway
- [ ] Perf: frame time with traffic near the player

## Not in this phase

Bridges and boats (roads cross water on a raised causeway for now), vehicles tilting on
slopes, delivery jobs to villages, saving active jobs.
