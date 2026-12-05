# World phase 3: tilt, bridges and boats

Goal: the island's water stops being a wall. Roads cross rivers and lakes on bridges you
can see under, boats take you out on the sea, and cars sit on slopes the way cars do.

Stacked on phase 2 (`docs/plans/world-phase-2.md`).

## PRs, in landing order

| PR | Change | Depends on |
| --- | --- | --- |
| 1 | `feat(vehicles): tilt with the ground` the player's vehicle pitches and rolls to the slope | phase 2 |
| 2 | `feat(world): bridges` roads cross water on decks with railings and piers, water flows underneath | 1 |
| 3 | `feat(vehicles): boats` a drivable boat at a pier off Bayport, which floats and stays on water | 2 |

### PR 1: Vehicle tilt

- [ ] Files: `core/vehicle.gd`, tests
- [ ] Builds: the vehicle's body eases toward the floor normal (pitch and roll); steering and
      speed still work in the horizontal plane
- [ ] Unit: on a 10 % road the car's nose points up about 5.7°; on flat ground it is level
- [ ] Live: screenshot of a car on a slope

### PR 2: Bridges

- [ ] Data shape: each road gets `bridge: PackedByteArray`, one flag per point, set where
      the natural ground is under water. The deck stays at least 2.5 m above the sea.
- [ ] Files: `core/road_network.gd` (flags, ground shaping skips bridges),
      `core/bridge_builder.gd` (new), `core/highway_traffic.gd` (cars follow the deck),
      `core/main.gd`, tests
- [ ] Builds: a deck with exact collision per segment, railings, and piers down to the bed
- [ ] Unit: every bridge point has a deck under it; the water under a bridge stays water;
      a car drives across a bridge
- [ ] Live: screenshot of a bridge over water
- [ ] Perf: boot time

### PR 3: Boats

- [ ] Files: `content/base/vehicles/boat.json`, `core/vehicle.gd` (water vehicles),
      `core/city_builder.gd` or a pier builder, region spawn, tests
- [ ] Builds: a boat that floats at sea level with a little bob, can't drive onto land,
      and a wooden pier off Bayport's sea side where it is moored
- [ ] Unit: the boat stays at sea level, moves on water, stops at the shore; the player can
      board it and get off at the pier
- [ ] Live: screenshot of the boat at the pier and out on the sea

## Not in this phase

Ferries, boat traffic, swimming, a GTA-style handover of cars between city and highway
traffic.
