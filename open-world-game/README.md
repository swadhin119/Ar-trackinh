# Open World Game (Godot 4.8)

Built step by step. **Step 1: the main character** – a realistic, rigged, motion-captured
human with a third-person controller. **Step 2: his house** – a small furnished home with a
garden, doors that open by themselves, touch controls and an Android build.

## Run

Open this folder (`open-world-game/project.godot`) in Godot 4.8 and press F5.

| Input | Keyboard / mouse | Gamepad |
|---|---|---|
| Move | WASD / arrows | Left stick |
| Look | Mouse | Right stick |
| Sprint / walk | Shift / Ctrl | L3 / tilt the stick less |
| Jump | Space | A |
| Zoom | Wheel (all the way in for the face) | – |
| Free the mouse | Esc, click to capture again | – |

On a touchscreen: left side is a joystick (push it gently to walk, far up to run; let go up there and he keeps
running), drag on the right to look, pinch there to zoom, and use the buttons. In a car a thumb can slide between
gas and brake. Settings > Controls has the camera speed, steering by wheel, arrows or tilting the phone, a second
fire button, vibration, the size of the buttons, and "Move the buttons" to put each one anywhere
(`ui/control_settings.gd`, `ui/touch_controls.gd`, `ui/icons/`).

## The open world

**Step 3**: a valley of 1 x 1 km between snowy mountains, with a 1.5 km ring road, street lamps,
5,200 trees, rocks, and a day that lasts 16 real minutes. Tap the clock to skip three hours.

- `world/terrain/` - height map, ground shader, solid ground. `Terrain.height_at(x, z)` gives the height.
- `world/plants/` - near trees are models, far ones are pictures baked from the models.
- `world/road/`, `world/grass/`, `world/sky/` - street lamps, grass around the camera, sky and `DayNight`.
  A node in the group `night_lights` gets its `night` property set from 0 (day) to 1 (night).

`tools/build_world.py` makes the land, road and plant positions; `tools/build_props.py` and
`tools/bake_trees.gd` make the models and tree pictures. Change them and run them again to reshape the world.

## Cars: any GLB file

**Step 4**: drop in any 3D model of a car and it drives. There are two ways:

- **In the game** (phone or PC): CARS > "+ Add GLB file". On a PC the file can also be dropped onto the window.
  It is copied to `user://cars` and stays there.
- **In the project**: put the file into `cars/`; it is then part of the next build.

The model needs no preparation. `vehicles/car_builder.gd` splits it into connected pieces and finds the wheels
(round, low, at the sides; also when an axle is one piece), the size (from the wheels), the front (names,
outline, open load beds) and the lamps, then merges everything into few draw calls with levels of detail and
textures of at most 1024 px. Where the guess is wrong, the menu has Turn, - and +.
Wheels that are one piece with the body are found by their round outline and cut out; where that does not work
(half a wheel, or none), the car gets plain wheels. All wheels are seen rolling and steering.
GLB files with Draco, Meshopt or Basis compression cannot be read.

| Input | Keyboard | Gamepad | Touch |
|---|---|---|---|
| Get in / out | E | Y | DRIVE / OUT |
| Accelerate, brake and reverse, steer | WASD | Left stick | GAS, BRAKE, steering wheel |
| Handbrake / horn | Space / H | A / X | - / HORN |
| Garage | C | Back | CARS |
| Map | M | D-pad down | tap the mini map |

- `vehicles/car.gd` - driving, camera, lights, sound. Handling follows from the size of the model.
- `vehicles/garage.gd` - files, building in a thread, saved settings. A file that crashes the game is skipped next time.

## Village, traffic and maps

**Step 5**: 16 houses along the road, cars that drive on it, and maps.

- `world/village/` - four designs (villa, bungalow, cottage, shop), made by `tools/build_village.py`. One can enter all of
  them and walk up to the flat roofs. Where they stand, and their colours, is the list `HOUSES` in `tools/build_world.py`;
  that script also levels the ground and keeps trees away.
- `vehicles/traffic.gd` - 4 to 10 cars, depending on the quality, drive on the left around the player. They keep their distance,
  stop for people, honk, and pass parked cars. When hit, or when the hero gets in (DRIVE / E at a standing car), they become
  ordinary cars. Which models take part is the list `FILES`. `count = 0` switches the traffic off.
- `world/road/road.gd` - places on the road as "how far along" and "how far beside".
- `ui/mini_map.gd` - the round map turns with the view. Tap it (or M) for the whole world; a tap there sets a marker,
  whose distance is then shown under the small map.

## Neon city

**Step 7**: Kata Nagar, a city of 62 towers across the river from the hero's house. The way there leads over the bridge (step 9).

- `tools/build_city_textures.py` paints walls, advertisements and streets; `tools/build_city.py` builds the towers, their solid
  parts, the light of the signs on the ground and the traffic loop. The plan is at the top of that file.
- `world/city/city.gd` - one mesh per block with towers and signs. The small things of a street (`near` parts) are loaded in the
  background only for blocks around the camera, how far depends on `city` in `DETAIL_LEVELS`, and given up again. From far
  away one simple mesh stands for the whole city.
- Everything is one material and needs no lamps: `city.gdshader` lets signs and windows glow, `street.gdshader` adds their
  light and its reflection in puddles from `glow.png`. The flying cars are moved by the graphics card (`flyers.gdshader`).
- `world/sky/day_night.gd` turns sky, fog and light violet while the camera is in the city.
- `Road` knows two loops, the ring and the city's (`s` from 10000); traffic drives on the one nearest to the player.

## Driving, sounds and speed

**Step 8**

- `vehicles/drivetrain.gd` - engine and five-speed automatic. `vehicles/car.gd` - tyres with limited grip (less on grass),
  weight that leans and dives, handbrake (Space, DRIFT on the touchscreen), drag, crash sounds. Low cars are quicker than tall ones.
- `tools/build_sounds.py` calculates every sound into `sounds/`; `sounds/sounds.gd` plays them and keeps the volume;
  `sounds/surroundings.gd` has birds, crickets, city, lake and steps.
- `TREES` in `tools/build_world.py` is the number of trees. After changing it run `tools/bake_world.gd` too.
- `settings/graphics.gd`: phones that miss 40 FPS even at the lowest quality get an even 30.
- Traffic moves in every physics frame but thinks only in every third.

## Bridge, river and mountain road

**Step 9**

- A river separates the house from Kata Nagar. Its north bank is too steep to climb: the bridge (`world/bridge/`) is the only way.
- West of the ring road a road with two hairpin bends climbs 48 m to a turning place. It comes from a scan with a million
  triangles; `tools/import_models.py` turns that into maps, and `tools/build_world.py` makes them part of the ground, so
  that it costs no frame rate. `world/road/mountain_road.gd` adds the stones beside it.
- Order of the tools: `import_models.py`, `build_world.py`, `godot --import`, `bake_world.gd`.
- `tests/test_river.gd` drives a car over the bridge and up the mountain.

## Military base, helicopter and steering wheel

**Step 10**

- East of the ring road lies a military base (`world/base/`). A helicopter stands on its helipad: walk up to it and tap FLY.
- `vehicles/helicopter/helicopter.gd` - a rigid body that is carried by its rotor: it leans to travel, has inertia, drag and ground
  effect, and breaks when it hits something hard (repaired after a few seconds). A flight computer holds height and attitude:
  let go of everything and it hovers; holding DOWN lands it softly.

| Input | Keyboard | Gamepad | Touch |
|---|---|---|---|
| Up / down | Space / Shift | A / L3 | UP / DOWN |
| Lean forward, back, sideways | WASD | Left stick | joystick |
| Turn | Q / R | L1 / R1 | TURN L / TURN R |
| Out, after landing | E | Y | OUT |

- In cars the touchscreen shows a steering wheel (`ui/touch_controls.gd`). `CORNERING` in `vehicles/car.gd` is how hard they turn.
- `tools/import_vehicles.py` makes game models out of heavy ones (hundreds of thousands of triangles, dozens of materials);
  after an import `tools/bake_cars.gd` makes the cars ready, with a simple version for the distance. `tools/import_base.py` does the base.
- `tests/test_helicopter.gd` flies.

## The lands beyond the tunnel

**Step 11**: a map of 4.1 x 2 km. The road through the tunnel leads to an airport, on to Madrid, a town, the desert with its dam and
big bridge, and a jungle with a village and a bandit camp. MAP > "World" shows all of it.

- `world/lands/` - `Lands` holds the ground of the east; reach it through `terrain.lands`. Regions are loaded when they come near.
- `tools/build_lands.py` makes the ground, roads and plants, `tools/build_places.py` the airport and the places in the jungle,
  `tools/import_lands.py` turns the downloaded cities and the tunnel into game regions.
- `tools/fix_lands.py` repairs what is wrong in the downloaded models (closed gate, open bridge ends).
- `tests/test_lands.gd` travels through it.

## Weapons, health, money and people

**Step 12**

| Input | Keyboard / mouse | Gamepad | Touch |
|---|---|---|---|
| Next weapon, then empty hands | Tab (or 1 to 6) | D-pad up | GUN |
| Fire (also tank, rocket truck, helicopter) | Left button / F | R2 | FIRE (drag to look) |
| Aim, sniper scope | Right button | L2 | AIM |
| Reload / grenade | R / G | B / L1 | RELOAD / BOMB |
| Shop, when close to one | B | D-pad left | SHOP |

- `weapons/weapon.gd` - all numbers of the weapons and their prices. `weapons/weapon_pose.gd` puts any of them into the hands of any person.
- `combat/combat.gd` - shots, rockets, explosions, what they look and sound like. `combat/pickup.gd` - dropped weapons and crates.
- `characters/hero/life.gd` - health, money, ammunition; kept in `user://life.cfg`. Health comes back after 6 quiet seconds.
  Who falls wakes up at the nearest refuge and pays the doctor. Clearing a hideout pays Rs 1500, hurting innocent people costs Rs 100.
- `characters/people/` - `Crowd` keeps people around the player: walkers beside the roads, soldiers in the base, bandits in four hideouts
  (red crosses on the map). How many depends on the graphics settings. `Person` is not a physics body, which keeps them cheap.
- `vehicles/army/` - the jeeps, rocket trucks and the tank of the base, all drivable. A coach stands in front of the airport.
- With friends everybody sees the others' weapons and shots. People and bandits live in each game for itself, and players cannot hurt each other.
- `tools/build_hero.py --person NAME`, `build_weapons.py`, `build_sounds.py`, `import_army.py` and `bake_army.gd` make the files.
- `tests/test_fight.gd` plays all of it through.

## Lobby, police, banks, land and customizing

**Step 13**

| Input | Keyboard / mouse | Touch |
|---|---|---|
| Whatever is offered here: shop, ROB, BUY LAND, HOUSE | B | button with its name |
| Aeroplane: power up / down | Space / Shift | PWR+ / PWR- |
| Aeroplane: nose up / down, turn | S / W, A / D | stick |
| Jump out with the parachute | E twice | OUT twice |

- `lobby/lobby.tscn` is the start: character and car on a stage, PLAY, CHARACTER, CAR, FRIENDS. The world loads meanwhile.
  GLB files can be added here too, and the cars of the player are built for the stage as in the garage. Friends see a car as soon as it is there (files up to 100 MB).
- `police/wanted.gd` - six stars, from an officer on foot to the helicopter and tanks. They are lost by keeping out of sight,
  faster in another car changed in a lonely place. `police/base_guard.gd` guards the base: barrier, towers, a warning, then the alarm.
- `world/bank/` - three banks. The vault takes 45 to 75 seconds, the money counts only once the police are lost.
- `world/land/` - `Estate` sells land wherever it is free and fairly level, `OwnHouse` builds the house from `HouseStyle`,
  `user://land.cfg` keeps it. Health comes back there, and who was hurt wakes up there. Friends see the houses of each other.
- `characters/hero/hero_look.gd` - clothes, hair, skin, hats; `vehicles/car_tuning.gd` - paint, rims, neon, wing, engine, tyres,
  armour, number plate. Friends see both. `ui/studio.gd` changes them during the game, `ui/choice_panel.gd` is the list.
- `vehicles/planes/airplane.gd` - lift, drag and stall for the airliner, the F-15 and the Rafale.
- `world/plants/jungle.gd` - undergrowth, only drawn within the jungle; the grass of the valley is only drawn in the valley.
- `tests/test_police.gd`, `test_bank.gd`, `test_planes.gd` and `test_custom.gd` play it through.

## Playing with friends

**Step 6**: up to 6 players in one world.

- **Online, friends anywhere**: FRIENDS > HOST ONLINE shows a code; the others type it under FRIENDS and tap JOIN. This goes
  through the relay in `online-server/`, whose address is `DEFAULT_SERVER` in `net/relay_peer.gd`. To use another one, deploy
  it (see the README there; a free Cloudflare account is enough) and change that address.
- **Same Wi-Fi or hotspot**, without internet: FRIENDS > HOST IN WI-FI; the others tap JOIN next to the game. If it does not
  show up, they type the address that the host's panel shows.

- `net/party.gd` - hosting, joining, all messages. Raise `VERSION` when a message changes. The host runs the traffic and the
  clock; everybody moves his own hero, car and helicopter (there is one). GLB cars that a player added (up to 100 MB) are sent to the others.
- `net/relay_peer.gd` - carries the same messages through the relay, collected into 20 messages a second.
- `net/friend.gd` - another player: shown 0.13 s late (online 0.26 s), so that he moves smoothly. `net/moment.gd` - what is sent 15 times a second.
- `net/finder.gd` - finds games in the network. `net/session.gd` - menus pause the game only when alone.
- `tests/test_party.gd` starts two copies of the game and lets them play together.

## Looking good on weak phones

What is expensive is worked out beforehand and only shown on the phone:

- `ground_map.png` holds the colour of the whole ground and, in alpha, the shade of trees, hollows and the
  house. Low and Medium use it everywhere (`terrain_light.gdshader`), High and Ultra for the far ground.
- Far trees are pictures. Near ones have a light model for Low and Medium, which also casts the shadows on High.
- Only what the camera sees is drawn. Trees, grass and detailed ground appear around the camera as it moves;
  furniture exists only within 32 m.
- The lake (`world/lake/`) mirrors only the colours of the sky; its depth comes from the height map, so the screen is not read.
- Without real shadows characters get a `BlobShadow`.
- Auto lowers the resolution a little before it touches the preset, and raises it again when there is room.
  "Keep the FPS up" does the same when the player chose the quality; if that is far too much, it becomes automatic.
- Car files that players add may have hundreds of thousands of triangles. `vehicles/car_builder.gd` makes them light:
  few surfaces, a limit of triangles, a simple version for far away. The result is kept in `user://built`; raise
  `BUILDER_VERSION` in `vehicles/garage.gd` when the builder changes.
- `tests/test_controls.gd` checks the screen controls and the light cars.
- The OpenGL renderer calculates in another colour space: shaders use `world/color_space.gdshaderinc`.

After changing the land or plants, run `tools/build_world.py`, then `tools/bake_world.gd` (see the top of the files).

## Shops, phone, work and riding together

**Step 16**

| Input | Keyboard | Touch |
|---|---|---|
| Phone | T | the phone in the upper corner |
| Dances and gestures | N | the dancer beside it |
| Get into a friend's car, and out | E | GET IN / OUT |

- `shops/` - rows of shops (`bazaar_sites.gd` says where): dance studio, fashion, mobile store, pizza. `Goods` keeps what
  was bought and has the list of phones; prices of dances are in `characters/hero/emotes.gd`, of clothes in `PRICES` in `hero_look.gd`.
- `characters/hero/emotes.bin` holds 22 motion-captured clips, made by `tools/build_hero.py --emotes`. A clip becomes an animation
  when somebody first needs it.
- `jobs/jobs.gd` - ten kinds of work, all described as a list of stops. A new one needs an entry in `KINDS` and a few lines in `_plan()`.
- `ui/phone.gd` - calls, jobs, help (mechanic, doctor, lawyer, taxi), bank with a daily present and money for friends, camera, map.
- `net/calls.gd` - calls between friends with their voices, 4 KB a second while somebody speaks. Android asks for the
  microphone at the first call; without it one can still listen.
- Four in a car: the driver's device gives out the seats (`Party.riders`); those beside him send only whose car they sit in.
  All players need the same version of the game.
- `tests/test_shops.gd` tries the shops and the phone, with `-- jobs` every kind of work; `tests/test_party.gd` calls and rides along.

**Step 17**

- The lands are twice as large: a road leads from the highway through the mountains (`PASS` on the map) to the south with Sagar City
  and its beach, pier and big wheel, a cable bridge to an island, a snowy mountain with a road to the top, a raceway, flower
  fields, windmills, farms, a fishing village, a fourth bank, a fifth row of shops and two more hideouts.
- `tools/build_south.py DIR` makes ground, roads and plants of the south. `DIR` holds the files of `world/lands/` as
  `tools/build_lands.py` wrote them (the north alone), so run it after that one. `tools/build_south_places.py sagar|raceway|windmills`
  makes the buildings. Parts named `spin...` turn; pixels of the city's pictures that are not opaque are windows, lit at night.
- Only the half one is in is drawn (`NORTH_ENDS` and `SOUTH_BEGINS` in `world/lands/lands.gd`), except from high up.
- He swims in water deeper than 1.35 m (`_swim()` in `hero.gd`).
- Grass and flowers grow beyond the tunnel too, from the preset Medium on (`world/grass/grass_lands.gdshader`).
- The large map has four views: Valley, North, South, Whole world (`AREAS` in `ui/mini_map.gd`).

**Step 18**

- No road slows a car down any more: `Lands.carries()` knows the tunnel and the bridges, which the map of the roads does not show.
- Livelier cities: more traffic and people there (`CITY_COUNTS` in `vehicles/traffic.gd` and `characters/people/crowd.gd`), a seventh
  loop through the inner streets of Sagar City (`tools/build_sagar_road.py`), and parked cars along the streets (`vehicles/parked.gd`).
  Those are drawn together, in simple versions from `tools/bake_parked.gd` (run it after `tools/bake_cars.gd`), and become real
  cars close to the player, who can steal them.
- "Super resolution" in the settings (`settings/sharpen.gdshader`): the world is drawn with fewer pixels and its edges are found
  again when it is enlarged. DLSS itself runs on NVIDIA cards only; this works on every phone. Auto uses it from Medium on.
- Trees throw whole shadows: `tree.gdshader` had measured their distance from the sun instead of from the camera.

**Step 19**

- Whole houses instead of flat fronts: `tools/city_buildings.py` takes single houses out of downloaded cities (CREDITS.md) and finds
  their windows; `tools/build_south_places.py FOLDER sagar` and `tools/build_madrid.py FOLDER` set them up along the streets.
  Before `build_madrid.py` runs again, `ground_map.png` and `plants.bin` must be as they were before it.
- A castle in the sea off Sagar City (`tools/import_castle.py FOLDER`), over a causeway from the beach.
- Reflections (`world/mirror.gdshaderinc`): windows and wet streets mirror the sky as it is and a small picture of the city's
  skyline. Nothing is drawn twice; one look into a picture is all it costs. After changing houses run `tools/bake_skylines.gd`.
  Low draws none (`mirror_power`, set in `settings/graphics.gd`). `tests/test_cities.gd` checks that streets, shops and banks stay free.

**Step 20**

- Every car can be broken: `vehicles/car_parts.gd` cuts the one body mesh of a car into doors, windows, bonnet and the rest. The outlines
  of the game's own cars stand in `KNOWN`; for a GLB file from the player they are worked out from its wheels and size.
  This happens in a thread and only for a car that somebody touches. All others stay one mesh, so they cost what they did before.
- `vehicles/car_damage.gd`: dents, cracks, scratches, bullet holes, loose and torn-off doors, smoke, fire and the explosion.
  `vehicles/bodyshop.gd` holds what all cars share. The mechanic makes a car new; friends see the same damage.
- `vehicles/boarding.gd`: he walks to the door and opens it. A parked car is locked: a kick, a punch through the window, then he tears it open.
- `tools/build_damage.py` paints the marks. `tests/test_damage.gd` checks all of it.

## Graphics quality

SETTINGS (top right) offers Auto, Low, Medium, High, Ultra and custom values, saved per device.
Auto guesses from memory and processor, then steps down if the game stays slow. "Old phone mode"
switches from Vulkan to OpenGL at the next start; phones without Vulkan use OpenGL by themselves.
Presets live in `settings/graphics.gd`. New scenes join in through the groups `sun`, `lamps`, `grass`, `plants`, `terrain`.

## Android

`Project > Export > Android` uses `export_presets.cfg` (Android 7+, 32 and 64 bit ARM, Vulkan with OpenGL fallback). It needs
Godot's export templates and an Android SDK. Sign every release with the same keystore,
otherwise phones refuse to update the installed game. Never commit the keystore.

## Layout

- `characters/hero/hero.tscn` – the player: collision, model, camera. Drop it into any scene.
- `characters/hero/hero.gd` – movement, camera, animation blending, blinking. Speeds are in the inspector.
- `characters/hero/hero.glb` – generated model: 36k triangles, 55 bones with Godot humanoid names,
  7 animations, 6 facial expressions. Do not edit by hand.
- `characters/hero/materials/` – edit these to change skin tone, hair, cloth.
- `world/home.tscn` – the main scene: house, garden, open world, hero.
- `world/house/` – house model (generated by `tools/build_house.py`), materials, doors and lamps.
- `ui/touch_controls.*` – on-screen controls; they appear only on touchscreens.
- `tests/` – automated play-throughs; the command is at the top of each file.
- `world/test_ground.tscn` – placeholder world with steps, a ramp and crates.
- `tools/build_hero.py` – rebuilds the model. Body shape, face mix, clothes and hair are at the top of the file.

See [CREDITS.md](CREDITS.md) for asset sources and licences.
