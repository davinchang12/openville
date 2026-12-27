# Openville design notes

## Vision

An open-world modern city that anyone can play for free on the devices they already own, and that grows through community contributions, region by region.

The default region is **Bayport**, a fictional sunny coastal city. Prices are in US dollars everywhere. Other regions (like the Jakarta-inspired district) show how communities can add their own cities.

It is not trying to match AAA games on graphics or cinematic story. Its strengths are different: accessible to almost everyone, owned by its community, and impossible to shut down.

## Pillars

### 1. Modern city, open world
Streets, shops, vehicles and people. A shared **core** provides universal mechanics (movement, vehicles, economy, NPCs); **region packs** provide local cities, items and rules.

### 2. Feels like a real place: no inventory screens, no button prompts
Inspired by big open-world games: the player carries one thing at a time, visible in their hands; food is eaten on the spot; street vendors call out what they sell (subtitles); deliveries complete when you walk up with the parcel. Usable things glow softly instead of showing "press E" text. The HUD stays out of the way: money and the clock appear only when money changes (or on Tab), the energy bar only when it matters.

### 3. Do (almost) anything, through systems instead of scripts
Instead of hand-writing each activity, items carry **tags** (properties) and the player has a few general **verbs** (pick up, use, buy, deliver, ride, drop). Activities emerge from combinations. A new item with existing tags automatically creates new possibilities without any code.

### 4. Your world, saved locally (local-first)
- The world runs entirely on the device: offline, no account, no server costs.
- The city is regenerated deterministically from region data, so saves store only the **delta**: removed spawns, items the player added, vehicle positions, player state. Typical size: well under 1 KB.
- There are eight slots, and one the game keeps by itself when nothing is going on that a save would spoil. What is in a region is saved under a stable key, never its place in a list. A save has a version; an older one is brought up to date a version at a time, and one that is damaged is said to be, never played (`core/save_file.gd`).
- Each player's world diverges based on what they do.
- Later: export/import worlds as files, visit a friend's world. Real-time multiplayer is intentionally last.

### 5. Light enough for any device
- Low-poly primitives and a single shared palette (also solves visual consistency across contributors).
- Forward+ renderer on desktop ("High": SSAO, SSIL, glow, fog); GL Compatibility on phones and the web ("Low": no screen-space effects, and no normal maps but the one relief that all people share).
- Device profile: 30 pictures a second at most on what is held in the hand, 60 elsewhere (`core/screen.gd`). Where there are 30 and the device cannot keep up even so, the game goes from 60 physics steps a second to 30, one a picture, while you play. So write what moves by `delta`, never by the step.
- Static geometry is merged per city block (`core/mesh_batcher.gd`): thousands of parts become one mesh and a few dozen draw calls.
- Cheap NPCs (no physics bodies, sleep when far away), MultiMesh for repeated details, one collider body for the whole city, parked vehicles skip physics.
- Performance target: smooth on a MacBook Air M1 (8 GB) and a mid-range phone.

## Art direction: semi-realistic

Chosen after comparing six styles on the same street (see `docs/art-styles/comparison.png` and `prototypes/style_showcase/`).

- Real-world materials (painted plaster, asphalt, glass, metal, plastic) with grime and normal detail, instead of flat colors.
- Dense street detail is the signature: shop signs, awnings, window grilles, AC units, water tanks, tangled power lines, parked scooters, street vendors.
- Warm, atmospheric lighting: golden hour, long soft shadows, aerial haze in the distance.
- Quality tiers keep it playable everywhere:
  - **High** (laptops/desktops): Forward+ renderer, soft shadows, SSAO, SSIL, glow, fog.
  - **Low** (phones, browser): Compatibility renderer, same scene with simpler lighting and fewer effects; by day houses and trees throw their shade by way of maps of the ground (sun_shade.gd).
- Contributor rules follow from this: models need realistic proportions and a material `kind` per part, and they still respect the polygon budget.

## The world

A region can describe a generated world around its city (`"world"` in `region.json`). The generator is deterministic: the same seed always produces the same island, so save files still only store what the player changed. The island combines a warped coastline, small offshore islands, rolling hills, ridged mountain ranges, rivers carved below sea level (so the sea fills them), flat swamps at the water line, and flattened ground for the city.

Towns and villages (`"world.settlements"`) sit on flat, dry ground and are linked to the city by roads: a spanning tree plus one loop, each road an A* path that avoids steep ground and water and pays for sharp turns, then smoothed and graded to at most 10 %. The ground is shaped to fit them (`RoadNetwork.shape()`), so terrain, collision, trees and the map follow without extra work. Where a road crosses water for 24 m or more it becomes a bridge and the water stays underneath. A few cars drive the roads near the player (`"world.traffic"`), and a pier off the city's sea side has a boat moored at it.

What people have put beside the roads goes by the region too (`"world.roadsides"`: `{"by_town": {"lay_by": 3, "stall": 3, "bales": 2, "trail": 1}, "country": {...}}`, how often each comes against the others, within 420 m of a town and further out). Each piece of road (128 m) gets one of them; what its land has no room for is not drawn again; without the table there is none, and no gates, culverts, kilometre stones or signs before bends either.

A region can ask for level yards beside those roads (`"world.yards"`: `{id: {"size": [along the road, away from it], "from": [nearest, furthest from the city]}}`, in metres): each is the first place that far out where the land is dry and nearly level. What stands on one is another line: `"world.zones"` (a base, a customs yard: places you may not be), `"world.helipads"` and `"world.paint_shops"`, each naming its `"yard"`.

Terrain streams in 256 m tiles: a coarse version of every tile (one vertex every 16 m) is built at start for the horizon; the 3x3 tiles around the player are rebuilt in detail (one vertex every 4 m) with collision and trees, computed on a worker thread.

What grows there is in the way (`core/trunks.gd`). A plant's file says how: `"solid"` (how thick its trunk is, and up to where), `"lies"` (a fallen one: from where to where along it), `"gives"` (how wide a bush or a sapling is, and what share of the speed it costs to run it down). A trunk has a shape only while something that moves is near it; for shots, looks and whoever walks, the list of where they stand will do. No tree stands on the line of a race once it is laid.

## Architecture

```text
core/
  materials.gd     autoload: quality tier, shared materials per kind (color by vertex) or per (color, kind)
  sky.gd           the sky you see, and apart from it the light it gives (made anew only when it changes)
  content.gd       autoload: loads palette, items, vehicles, regions, UI strings; builds models
  game_state.gd    autoload: money, energy, carried item, subtitles, which file the game is saved to
  save_file.gd     a save as a file: written whole or not at all, read only as far as it has the shape it should, older versions brought up to date
  saving.gd        the slots, what is on their cards, and the game keeping itself when it is safe to
  settings.gd      what the player chose for themselves, as one table: language, picture, loudness of each audio bus, look speed, keys
  input_setup.gd   every action and what it is on, for keyboard, mouse and pad; moving them, and which are in each other's way
  pad_look.gd      looking about with a pad's right stick
  menu.gd          the title over the living city, the pause, saved games and settings: pages of lines
  menu_row.gd      one line of a menu, drawn whole; menu_card.gd is the card of a save
  wordmark.gd      the game's name, drawn as strokes
  nearby.gd        autoload: who in a scene group is near a point or along a line
  ways.gd          where one kind of mover can go, as points and links; the one on foot is built from the streets, roads, bridges and pier
  main.gd          boots a region, environment, spawns everything, builds/applies save deltas
  city_plan.gd     where a city's streets and blocks lie: a grid, or a plan with bent lines, streets of different widths, merged blocks and shores; everyone who asks about a street asks this
  street_mesh.gd   a city's streets as one mesh and one draw, each piece told what it is; road.gdshader paints the lanes, arrows, bays and crossings of region "city.streets" on it
  street_sheet.gd  what years have done to the asphalt (patches, tar, cracks, manholes), drawn once at the start as a picture that repeats; a road in the country has one of its own, laid along it
  plates.gd        what is on a vehicle's number plate, by what the vehicle is, and how plates look there
  parked.gd        the cars people have parked, by district and hour: vehicles near you, their stand-ins further off; one stock with the traffic: a car that parks hands its body over and stands here from then on, and the other way round
  city_builder.gd  a city from region "city" settings: a grid built whole, or a plan handed to city_stream.gd
  city_lots.gd     what stands on every block of a planned city, every address and landmark, worked out at the start and not built yet
  city_stream.gd   a planned city coming and going around you: blocks in full near by, a few milliseconds of work a frame, silhouettes beyond
  city_block.gd    one block built in steps, and what is solid on it; city_buildings.gd and city_pieces.gd are its buildings and what is no building (villas.gd houses in gardens, yards.gd sheds and containers, office_towers.gd offices and towers, all made of city_parts.gd); city_far.gd its silhouette, change_over.gd how one gives way to the other
  population.gd    how many people and cars are around you, and which, by district, hour and quality step
  district_name.gd the name of the district or town you come into, said once
  old_places.gd    a save from before the city had its shape of today: what would stand in a wall is put on the street
  street_kit.gd    shophouses, towers, power poles, lamps, trees, parked scooters
  shop_window.gd   what stands in a shop's window: what the shop of that name sells ("city.buildings.sells")
  posters.gd       the prints at clubs, cinemas and bus shelters
  cottage.gd       what a house in a village looks like: its roof, porch or veranda, shutters, garden
  home.gd          the player's home: the garage's rolling shutter (up while they are near, down once nothing is under it) and its lights
  house.gd         someone else's home: its locked front door, forced the way a car is got into (a crime), and the burglar alarm some have
  mesh_batcher.gd  merges static parts into one mesh per block
  day_night.gd     sun, sky, light colors, window and street light glow
  weather.gd       what the sky does: a kind of content/weather.json for each three hours, drawn from the region's climate and its seed; how it comes, soaks the ground and goes; the forecast
  wind.gd          the one wind everything asks; wind.gdshaderinc has the same for palms, cloth and leaves, wind_cloth.gd makes flags and windsocks
  car_shade.gd     the hull a parked car further off throws its shadow with, made from its own shape
  night_lights.gd  what lamps do beyond themselves: a haze round them, their image in a wet street, cones in damp air, headlights and spray of whoever drives, water off the awnings; two draws, no light to the engine, each quad worked out in night_lights.gdshader
  in_the_air.gd    rain, its splashes, steam and leaves on the wind, one mesh in one draw, and how it sounds; wet.gdshaderinc is where the ground is wet
  humanoid.gd      a person's body: how they look (core/wardrobe.gd, from their colours and a number of their own), poses, walking, swimming, carrying, and the stages of a climb, a vault, a roll; what the face shows (`show_mood`, `speak`, `watch`: the head and eyes go to whoever they talk to) and how far the hands are closed (`grip`)
  wardrobe.gd      who somebody is to look at when no file says: build, age, hair, and what they wear and carry by where they are met (`npc_wardrobe` of a region, `dress` of a district), the hour and the rain
  body_mesh.gd     the skin of a body, bent by a skeleton, put together from pieces that are kept (tops, legs, hands; body_head.gd: faces and hats, body_hair.gd: hair in locks; loft.gd puts the points down). Everybody has two: a light one from afar and a fine one close by; person.gdshader paints both (eyes, brows, mouth and hairline by each one's own `features`, and blinks, glances and talks without a script; the relief of skin, hair and folds comes out of `content/base/people.sheet`, one look a pixel, which tools/make_people_sheet.py draws and people_sheet.gd reads); after_dark.gdshaderinc lights people and vehicles by the lamps of the yard they are in and, away from all lamps, by the moon
  up_close.gd      who is drawn with the fine body: you and the few nearest the camera, made a piece at a time; people nearby look at each other; on a phone, which one vehicle has its finest parts
  body_motion.gd   how a body stands, walks (in one of several manners: old, heavy, brisk...) and runs: tables worked out once, from the feet up (heel first, over a nearly straight leg, off the toes); a body comes round to where its owner looks by stepping
  world_item.gd    behaviour for every item, driven by tags
  vehicle.gd       arcade driving from JSON stats; its door (`door`, `door_tried`, `entry_seconds`, `got_in`, as every vehicle has)
  vehicle_security.gd  locked or not and the alarm, by where it is parked; the window broken to get in
  vehicle_handling.gd  which way a vehicle on wheels really moves: speed along the nose and slip sideways, grip per axle (front: how sharp it turns; rear: whether the tail follows), the handbrake, the wet road
  vehicle_gears.gd     which gear, how fast the engine turns, and so its note
  vehicle_contact.gd   two vehicles meeting: found by their hulls, parted and shoved by their weights, whichever kind they are
  vehicle_body.gd      the bodywork: dents pushed into its mesh where it was hit, and the panels that come off
  vehicle_wear.gd      what is broken besides: tyres, tank, glass, lamps; what a blow of so many m/s does, and what a shot at a point hits
  vehicle_fittings.gd  what a workshop put into it, and the numbers it drives by for that
  loose_panel.gd   a bumper or door lying in the road until it is swept away
  fuel_trail.gd    what a holed tank leaves behind, and the fire that runs along it
  driver_mind.gd   what a driver makes of the road: the gap ahead, going round, giving way to sirens, patience, fright and temper
  car_trade.gd     the workshop and the car dealer, where the region has landmarks for them; car_counter.gd is who stands there
  taxi_ride.gd     being the passenger: wave a taxi down, sit in the back, pay at the end, or skip the way
  siren.gd         a siren's sound and lamps
  skid_marks.gd    rubber a sliding tyre leaves on the road: one MultiMesh for the world
  lanes.gd         where wheels go: junctions joined by one-way lanes, built from the streets and the roads between towns, which meet at the city's gates; and the shortest way along them to anywhere
  traffic.gd       city traffic: spawning cars, which lane a car takes at a junction, traffic lights, red-light tickets; at a gate, cars change places with the roads' one for one (one out when the streets are full, then one in)
  trips.gd         why some of the cars of a street are on it: near you, now and then, one of them is handed a reason (content/base/trips, by hour, district and weight), to park, to be fetched, to deliver, to set somebody down; the one place that says no (while you are wanted, near a mission, a race, a roadblock or a chase)
  trip.gd          one such story from end to end: who gets out, where they walk, what they carry, and what they do when they find you in their car
  errand.gd        how the car drives for it: slower and signalling up to its place, off the lane, into a bay, standing, waiting for a gap, out again; into_bay.gd: the way between a lane and a bay, one lock and the other, round the car ahead
  transit.gd       you aboard a train or a bus: on through a door, a seat, a ticket or the inspector, off at a stop, skip to the next, wait for one; what a taxi shares with it is passenger.gd
  railway.gd       the trains: numbers on a timetable (timetable.gd), with a body (train.gd) only near you; shuts the level crossings (level_crossing.gd), brakes for what is on the track
  rail_line.gd     where the track runs (region `world.railway`), laid by the road network's rules; rail_track.gd draws it, rail_station.gd builds its stations
  buses.gd         the buses: lines (bus_line.gd, region `world.buses`) driven by a car of the traffic near you (bus.gd: its doors and seats), numbers elsewhere
  passengers.gd    those who wait at a stop, get on and get off
  traffic_car.gd   one traffic car, in the streets or between towns: drives its lane, asks its traffic for the next, brakes, can be taken over; the lane under its wheels says whether it stops for lights and follows the road's surface. A patrol car is one of these: on a chase it takes the shortest way to you, out of town too, stops where the lanes lead no nearer, and drives home afterwards
  route.gd         the way to where you are going: the place you marked, a job's or a fare's goal; asked of the lanes at the wheel and of the ways on foot, and drawn by both maps
  ride_plan.gd     is a train or a bus faster than walking there: from which stop to which, and when; the phone's map offers it
  map_sheet.gd     the map of the region as one picture of heights and one mesh in world metres: laid out once by each map, then only moved, turned and scaled
  map_icons.gd     the signs on the maps and the phone, drawn from shapes in code
  ui_style.gd      the colours, type and panels everything over the game shares
  minimap.gd       round window on the map that turns with the camera, with signs and the way ahead; while you are wanted, the officers' view cones and the search circle round where you were last seen
  world_gen.gd     deterministic island: height, what the ground is made of at each point (sand, wood, mud, how far off paving), and which places are kept clear of plants
  road_network.gd  towns, villages and the graded roads between them (bridges flagged)
  road_mesh.gd     asphalt ribbons with markings, curved, and the corners where they meet (road.gdshader keeps far roads visible)
  settlement_builder.gd  houses, shop rows, lamps and name signs in towns and villages
  bridge_builder.gd      bridge decks, railings and piers
  pier_builder.gd        a pier from the shore out to deep water
  highway_traffic.gd     cars on the roads between towns, near the player; takes over a car that drives out of the city
  terrain.gd       terrain streaming: coarse tiles everywhere, detailed tiles near the player, and a patch of ground at once where one of those is late
  terrain_tile.gd  one tile of the ground being worked out: whole on a worker thread, or a few rows a frame in the browser
  plants.gd        what grows on the island, from content/base/plants: a kind of tree is one mesh close by, its crown a small dark core with sprays of leaves round it, and from afar all kinds together are one draw of the same lobes with one spray each
  leaves.gd        the pictures of leaves, needles and bark, and of what lies on the ground (blades, fallen leaves, grit), drawn once at the start; where a crown's sprays sit. leaves.gdshaderinc turns them to the eye
  trunks.gd        which trunks, fallen ones and boulders are in the way of whom: shapes near what moves, a way round them for whoever walks or drives off the road, and what a shot or a look meets
  fallen.gd        who lies on the ground, and a way round them for whoever walks there
  slack.gd         what falls and what it falls on: points, the lengths between them, ground, walls, cars and water, and the rest at the end. Whose points they are is said by the two below; the nearest few at a time, and nothing once it lies still
  limp.gd          a person falling: fourteen points, and joints that bend as real ones do
  limp_animal.gd   an animal falling: its points and how far its joints go come out of what its kind says of its body, legs, neck, tail and wings; people come first
  going_down.gd    the few seconds in which you are seen to go down, or are cuffed and led off, before the hospital or the station has you: the slower clock, the camera, the line of text; any key ends it
  undergrowth.gd   grass, ferns, palmettos, flowers, reeds and stones about you: a fixed number of each in a window that goes with the eye, put in their places by the graphics card
  roadside.gd      beside the roads out of town: rails at bends and drops, reflector posts, a power line, fences along fields, boards that say where a road goes, and by the region's "world.roadsides" what people put there
  roadside_things.gd  how those look: a lay-by with a bench, a stall, a trail post, a field gate, bales, a culvert at the foot of a bank, a kilometre stone; the ground worn bare there is drawn over the land, of the same gravel as the road's edge (track.gdshader)
  quality.gd       how much is drawn: a table of steps from an old phone to a good laptop, the step a device starts on, and going down or up by how long its frames take
  ground_shade.gd  the soft dark patch where things meet the ground, on the steps with no shadow map
  sun_shade.gd     the shade the sun throws by day on those steps: two maps from above that say up to what height it reaches, drawn a tile at a time as the sun goes on by sun_shade.gdshader; sunlight.gdshaderinc reads one of them, once, where the lamps' map is read by night, and takes the sun down by it
  water.gd         the sea (rivers and swamps are carved below sea level and share it)
  swell.gd         how high the sea stands at a place and a moment: the same sum for the hulls here and for the surface in swell.gdshaderinc
  boat.gd          a hull on the swell: lifted and tipped, planing, sliding in a turn, aground, holed and sinking; the engine and the dash are vehicle.gd's
  submarine.gd     what a boat needs to go under: tanks, air, lamps, what the hull says beyond its depth
  lamp_beam.gdshader  its lamps' light in dark water, with no edge to it
  wakes.gd         the foam behind whatever moves on the water, one mesh for all of it
  phone.gd         in-game phone (P): home screen, map, and an app per script (phone_work, _messages, _people, _bank, _market, _photos, _weather on phone_app.gd); on its side on a small screen
  phone_camera.gd  the phone held up: a viewfinder with a zoom, small pictures kept in user://photos
  phone_map.gd     north-up map of the whole region: drag, pinch, wheel or stick; tap to mark a place
  jobs.gd          delivery jobs between shops (and out to towns), paid by distance
  taxi_fares.gd    taxi fares: someone hails, you pull up, they pay at the curb
  objective.gd     a list of steps with a goal and what ends it: under a delivery, a fare and a mission
  missions.gd      the work people have for you (docs/missions.md): what is open, who waits where, calls, medals, what is so
  mission_run.gd   one go at a mission: its cast, cars and things, what is said, checkpoints; mission_steps.gd has the kinds of step
  mission_card.gd  what a mission has on the screen: the task, the clock, a choice, the medal
  company.gd       a friend who comes along because you rang them up
  cast_member.gd   someone with a part: they follow, ride along, wait, walk somewhere or fight, by hand or with a gun; no wall is in their way that they do not go round (way_round.gd: a few places a frame are looked at)
  watchman.gd      one of them who minds a place: a beat, what they see, how sure they are of you; mission_pilot.gd: who flies a plane on once you have jumped
  street_talk.gd   what people you pass have to say about what you did (content/regions/<region>/talk)
  scene_player.gd  a staged scene from data: shots, marks, poses, lines
  places.gd        where something is by what it is called, for missions
  robbery.gd       holding up a till; cash_van.gd: the van on its rounds
  businesses.gd    shops you can buy, and what they pay a week
  races.gd         races (docs/games.md): who waits where and when, the grid, the countdown, places, prizes and records; score_board.gd shows them
  race_course.gd   the line a race is run along, laid from its places by street, over land or over water, and its gates (race_gate.gd)
  race_hand.gd     a rival who drives: racer.gd: on wheels; race_boat.gd: afloat; race_runner.gd: one on foot or swimming
  race_pilot.gd    a rival who flies, by the same three controls as you: race_plane.gd, race_helicopter.gd; race_ring.gd: a gate that hangs in the air
  shooting_range.gd  the range out of town: a course for each class of weapon, medals, cheaper rounds
  pastimes.gd      who plays what where, and for how much; pastime.gd is one game, with its rules in pastime_darts, _hoops, _arms, _fishing and _golf
  finds.gd         what lies about to be picked up or photographed, with a glint and a sound near by; stunt_jumps.gd: the ramps, and the camera that films you
  completion.gd    how much of it all is done, summed from whatever system has a `tally()`; reward.gd: what finishing something brings
  town_places.gd   the parts of the land by their own names: a corner, a kerb, a promenade, a village's edge, the coast
  market.gd        a small stock market, seeded by the hour and moved by what happens
  interior.gd      a room of the city furnished from a file (the bank)
  rooms.gd         the rooms off the street: built a little each frame as you come near, drawn only from where one sees in; room.gd is one of them, from its file, with who works and sits there
  furniture.gd     what can stand in a room, piece by piece; room_mesh.gd gathers it into a few meshes, room.gdshader has the room's own light in it (no shadow map, no lightmap)
  wares.gd         what stands on a shop's shelves, by what the shop sells
  indoors.gd       what you do in a room: sit and order, train, dance, play, watch, rent, take the lift; and what a drink does. rhythm.gd is anything done in time
  dressing.gd      before a mirror: clothes, hair, ink, one after the other on yourself, paid for or taken off again
  clothes.gd       what you wear and own piece by piece, your hair and beard, the ink in your skin
  film.gd          three short films, drawn as they are watched
  touch_controls.gd  on-screen joystick, look drag and round buttons for touch screens; which ones depends on what you are doing
  touch_icons.gd   the signs on those buttons, as strokes
  screen.gd        how big a finger is on this screen, and how much of its edge a notch takes; what is left of the time of one picture, and how that is shared out among whoever builds in it
  audio.gd         autoload: loads WAVs from content/sounds, positional and UI playback
  player.gd        movement, glow focus, carrying, vehicles (getting in takes time at the door: `get_in`)
  weapon.gd        one weapon in anyone's hands: magazine, reload, how far its shots stray, what one does
  weapon_in_hand.gd  the weapons on a body: in the hand, along the aim, out of a seat, being loaded, and worn at the belt and on the back
  attachments.gd   what is fitted to a weapon, and the definition the two make together; gun_bench.gd: where it is done
  hit_volumes.gd   what a straight line touches first: a wall, a part of a person, a part of a vehicle
  shots.gd         what a shot or a blast does, whoever's it is: harm, tracer, puff, sound, and the crime
  gunplay.gd       you and your weapons: what you carry, aiming, firing, the help a thumb gets, the save
  cover.gd         behind a wall or down behind a car: along it, up or out to aim, blind fire, on to the next
  reticle.gd       the marks in the middle of the picture while a weapon is up, the rounds left, where you were hit from
  gun_marks.gd     the holes and the shells a shot leaves
  car_window.gd    where a weapon can point from a seat, and whom a shot through the glass finds
  drive_by.gd      you with a weapon at the wheel; car_gunner.gd: anyone else in a seat; car_crew.gd: who rides along in a car of the traffic
  hunters.gd       who comes after you by car and is not the police
  brawl.gd         fists against more than one: whom you are squared up to, and the last blow
  gunman.gd        how anyone else fights with a weapon: police, gangs and jobs use the same one
  thrown_weapon.gd, ground_fire.gd  what is thrown, lobbed or stuck somewhere, and ground that burns
  weapon_rack.gd, gun_store.gd, weapon_pickup.gd  the locker and the trunk, the shop, one lying on the ground
  wanted.gd        the stars: who noticed a crime, what the police know, where they look, when they give up
  crimes.gd        what is a crime, as a table: its heat, from how far it is reported and heard
  response.gd      what each star sends besides officers on foot, as a table, from out of sight and back again; and the patrols out of town
  pursuit.gd       a patrol car with you in front of it: its place round you, and what it keeps clear of
  roadblock.gd     cars across the road ahead of you, with a gap (spike_strip.gd: what lies before the rest)
  helicopter.gd    a vehicle that one rotor holds up: lift, tilt, drag; flown by you, or by spotter.gd, the police's eyes in the air
  patrol_boat.gd   the police at sea
  harbour.gd       where the boats you may take lie: marina, quay and pier, with fuel, and the research barge with the submarine
  sea_traffic.gd   the boats that go about by themselves, how many by the hour; skipper.gd: the hands at the helm of one
  light_bar.gd     the lights on a police vehicle; armour.gd: what a tactical team wears
  zones.gd         places you may not be: a yard with a fence.gd, a gate_boom.gd and a guard (yard.gd: what stands on a levelled yard is built from)
  helipads.gd      where the helicopters you may fly stand
  paint_shop.gd    another colour and other plates, if nobody sees you go in
  impound.gd       the car you were arrested in, until you pay for it
  around.gd        for whoever is sent somewhere: in the city or out of it, how high the ground is, would anyone see it appear
  description.gd   someone as seen from outside (shirt, on foot or in which vehicle, which way): what an officer sees, and what the police know
  person.gd        everyone on foot who is not you: one script, a role each (pedestrian, officer, clerk) that is data: how they start out and what they may do after what; a clerk has a place of their own, behind a till; a driver is data on their car until they get out
  camera_rig.gd    the camera: styles (behind, aim, first person, cinematic) and the views one key goes through
  camera_wood.gd   the camera behind you in a wood: past the trunks, under the crowns, and bushes it stands in are drawn in
  cockpit.gd       a car from its driver's seat, measured from its shell and there only while the camera is in it
  systems.gd       what the world runs besides itself, by name: `setup(world)`, and `save()`/`restore()` where there is something to keep
  climbing.gd      over, up and down things, found by rays against the shapes there are: vault, climb, hang, ladders
  ladder.gd        a ladder: `Ladder.build(bottom, top, out)`
  stealth.gd       how far you are heard, how well seen when crouched, the whistle, the takedown from behind
  diving.gd        under water: breath, swimming where you look, how it looks and sounds down there
  sea_bed.gd       the sea floor round a diver, which the ground's own tiles leave out
  sea_floor.gd     the wreck off the pier with its crates, coral and fish
  sea_life.gd      what grows and swims off this coast: reefs, kelp, meadows, shoals that part, a few shy big ones, there only near a diver
  sea_plants.gd    the meshes of what grows down there, one each
  sea_sites.gd     the wrecks, the plane and the statues on the bottom (content/base/sites) and the relics in them
  salvage.gd       the net on your belt, and the dive shop on the pier that buys what is in it and sells the tank
  skills.gd        what you get better at by doing it, and the seconds each of the two has that are special
  leads.gd         the two people you can be: whose state is whose, where the other one is by the hour, changing over (lead_flight.gd: the way over the city; lead_card.gd: whose turn it is; lead_ride.gd: the other one drives)
  radio.gd         the stations, the dial and the hosts; songs from content/radio, fetched when first tuned to on the web
  hud.gd           minimal HUD: money corner, subtitles, notices, controls card
  input_setup.gd   input actions (keyboard + gamepad); gameplay never reads raw keys
content/           all data (see CONTRIBUTING.md)
web/               the page the browser build loads in (shell.html), its offline page and the icon
```

### Money
Prices are in dollars (`$4` hot dog, `$15` per delivery). Internally they are "credits" with a region `currency` block, so a region could display another currency later without touching item files.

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
- [x] v0.2: semi-realistic look with quality tiers, shophouse generator, day/night, animated people, riders on scooters, no-inventory/no-prompt interactions, Bayport as the default city
- [x] v0.3: traffic that keeps to the region's driving side, taking cars from traffic, GTA-style minimap
- [x] v0.4: sound (engines, horns, footsteps, day/night ambience, cash), traffic lights with per-region compliance, drivers who honk and complain
- [x] v0.5: pedestrians crossing at zebra crossings on red (cars yield), in-game phone with a city map and delivery jobs
- [x] World phase 1: generated island (mountains, hills, rivers, swamps, beaches, small islands), streaming terrain, sea, forests
- [x] World phase 2: towns, villages, highways and traffic between them (`docs/plans/world-phase-2.md`)
- [x] World phase 3: bridges, boats, vehicles that tilt with slopes (`docs/plans/world-phase-3.md`)
- [x] Taxi fares, delivery runs out of town, saved jobs, touch controls, web build for GitHub Pages
- [ ] Phases A to D: daily life, a world where anything goes (police, heists, military, weather, events), character models, community tools (`docs/plans/roadmap-a-d.md`)
- [ ] Mechanical parity with the genre's benchmark, milestone by milestone, with a scorecard (`docs/plans/mechanics-parity.md`)
