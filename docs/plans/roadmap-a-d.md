# Roadmap: phases A to D

What comes after Phase R, and where items 8 to 18 below now sit, is in
`mechanics-parity.md`: the same items placed in milestones, measured against the
genre's benchmark.

Four phases after world phase 3. Each line is one PR: small, tested, with screenshots,
merged once CI is green. Order is by dependency, not by phase letter: the calendar and
weather come first because opening hours, events and police shifts all hang off them.

## Data shapes first

- **Calendar** (`GameState.date`): day count since the start, so a save knows the date;
  day of week, month and season derive from it. Time of day stays where it is.
- **Weather** (`Weather` node): one current state (clear, cloudy, rain, storm, fog) with a
  0–1 intensity, changing on a seeded schedule per region climate. Everything that cares
  (sky, road grip, NPCs, events) reads it; nothing else owns weather.
- **Heat** (`Wanted` node): 0–5 stars plus a "last seen" position. Crimes add heat with a
  witness check; police and later the military respond by star level.
- **Health** (`GameState.health`): player and NPCs; zero means "wasted": wake at the
  nearest hospital minus a fee. Arrested means "busted": wake at the police station
  minus a fine.

## Phase B, daily life (with the calendar and weather foundation)

1. [x] `feat(world): calendar and weather` (#17): date and day of week on the phone, weather
   states with rain, fog and storms, wet roads lose grip, saved with the game.
2. [x] `feat(shops): opening hours and shops you can walk into` (#18): hours from region data,
   shutters down when closed, a counter inside where you buy (snacks, drinks, clothes).
3. [x] `feat(vehicles): fuel and gas stations` (#19): cars burn fuel, stations in the city and
   the towns, refuel by stopping at a pump.
4. [x] `feat(life): rent a room`: a motel room to sleep (skip to morning) and save.
5. Traffic tickets: moved into PR 7, since tickets need police.

Also done along the way: `perf(render): occlusion culling behind buildings` (#20).

## Phase R, real-world logic (before weapons)

Asked for after playing: things should behave the way they would in real life. Weapons
and robberies come after, because they lean on collisions, injuries and doors.

R1. ✅ `feat(vehicles): lights and speedometer`: brake lights, reverse lights, turn signals
    (traffic signals before its turns too), a headlight beam for your car at night,
    speedometer in the region's unit.
R2. ✅ `feat(vehicles): collisions and damage`: crashes slow you by how hard you hit, with
    sound and a camera shake, and hurt the driver; signs and bins get knocked over; cars
    scuff, smoke, burn and explode, leaving a wreck that is towed home out of sight;
    repairs at the gas station pumps; condition saved. Not in this PR: flat tyres (they
    need wheels that exist on their own, so after R3) and poles that fall (they carry the
    street's cables and lamps).
R3. ✅ `feat(vehicles): suspension`: each wheel follows the ground, so curbs and bumps don't
    snag the car and the body tilts with the road.
R4. ✅ `feat(world): water is water`: shallow water slows a car, water over its wheels
    floods it: it sinks and is towed home dry out of sight. You wade and swim; swimming
    costs energy and out of energy you drown. Officers and pedestrians stop at the
    water's edge, and nobody is arrested while they swim. Not in this PR: a way round
    for an officer whose straight line to you crosses water; ladders up onto piers.
R5. ✅ `feat(people): hits and injuries`: a blow is a closing speed, and one rule says what
    it costs. A car throws whoever it runs into, pedestrian, officer or you, and running
    someone over in front of a witness is a crime; falls hurt by the speed you land at;
    a hard crash throws a scooter's rider off; cars are damaged by hard landings; a
    blast throws people outward. Not in this PR: traffic that runs pedestrians over
    (it waits for them, as before); people who see a car coming and jump clear; a
    driverless car that rolls into someone being anyone's crime.
R6. `feat(vehicles): doors`: walk to the driver's door, open it, pull the driver out (who
    may fight, flee or lock the doors); parked cars are locked: break a window, set off
    the alarm; your own car also through the door.
R7. `feat(buildings): homes`: a home of your own (safe, sleep, save), locked homes you can
    break into (a crime), visible doors and simple interiors.
R8. `feat(world): street life`: more building variety and street props you can bump into.

## Phase D, a world where anything goes

Violence is GTA-style and semi-realistic: people stagger, fall and get up or stay down;
no gore.

6. ✅ `feat(combat): fists`: punch, NPCs react (flee, fight back, call the police).
7. ✅ `feat(police): wanted level`: stars, officers on foot chase (backup arrives out of
   sight), bust, lose them out of sight; hospital and police station respawns.
7b. ✅ `feat(police): patrol cars and tickets`: patrol cars in traffic respond and chase,
   officers get out; carjacking is a crime; tickets for running red lights near a
   patrol car.
7c. ✅ `fix(minimap): match the world`: sharper island picture, every road (towns,
   villages, bridges) drawn from the road network, parks.
8. `feat(combat): weapons`: a gun store with opening hours; pistol and ammo; aiming.
9. `feat(crime): robberies`: hold up a shop's register for cash and heat.
10. `feat(crime): heists`: a planned bank job in steps (scout, gear, getaway car,
    vault, escape) with a big payout.
11. `feat(police): military`: at 5 stars, roadblocks and army trucks.
12. `feat(world): random events`: street encounters (a fender-bender, a mugging, a
    broken-down car, a street performer).
13. `feat(world): events calendar`: festivals and markets on dates, with crowds and
    stalls.

## Phase A, characters and models

14. `feat(models): .glb support with polygon budgets`: content can reference a glTF
    model; the validator rejects models over the budget for their kind.
15. `feat(people): character models and animations`: CC0 humanoids with walk, run,
    sit, drive and fall animations, replacing the block people.

## Phase C, community

16. `docs: contributing guide and templates`: step by step for items, vehicles,
    models and regions.
17. `feat(tools): OpenStreetMap import`: turn a user-supplied `.osm` extract into a
    region's road layout (data stays ODbL with attribution).
18. `feat(save): world export and import`: share a world (region plus save) as one
    file.

## Not planned

Multiplayer (each player owns their world locally).
