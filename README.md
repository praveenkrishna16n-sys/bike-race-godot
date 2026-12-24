# LAN Bike Race

A motorcycle race for friends on the same Wi-Fi, made with Godot 4.7. Up to 8 riders, six bikes, three tracks
through town and countryside, real traffic to weave through, and a bit of trolling: kick your rivals off line.
It runs on Mac (Apple Silicon), Windows, Android and in a browser (solo), at under 40 MB per download.

**[Website and downloads](https://praveenkrishna16n-sys.github.io/bike-race-godot/)** · **[Play in your browser](https://praveenkrishna16n-sys.github.io/bike-race-godot/play/)** · **[Latest release](https://github.com/praveenkrishna16n-sys/bike-race-godot/releases/latest)**

## The race

### Getting a race going

The menu works in screens, like most games: the main menu has **RACE**, **GARAGE** (pick your bike, with the
camera circling it), **PROFILE** (rider name, career points, best lap on each track) and **QUIT GAME**. Your rider name and bike are remembered
between launches. **BACK**, Esc or the phone's back gesture goes up one screen; in a room it leaves the lobby, and
mid-race it opens the pause menu.

1. Set your rider name in **PROFILE**.
2. Open **RACE** and choose a mode:
   - **PLAY SOLO**: race alone (traffic still runs).
   - **HOST ON WI-FI**: open a room on your Wi-Fi.
   - **FIND ON WI-FI**: opens **RACES TO JOIN**, listing the rooms on your Wi-Fi; **JOIN** one.
   - **No app? Use a browser.** While an app hosts, its lobby shows an address such as `http://192.168.1.20:7080`.
     Anyone on the same Wi-Fi opens it in a browser and taps **JOIN THE WI-FI RACE**.
3. In the **lobby**, every rider gets a race number (#7, #12, #21, ...) and waits on the grid. **CHANGE BIKE**
   picks from the six bikes:

   | Bike | Engine | Top speed | Torque | Handling | Engine sound |
   | --- | --- | --- | --- | --- | --- |
   | Grand Prix | 1000cc V4 | 118 km/h | 0.98 | 0.90 | Big-bang V4: a growling bark |
   | Superbike 750 | 750cc inline four | 114 km/h | 0.95 | 1.00 | Inline four: smooth, a high scream |
   | Naked Triple | 900cc triple | 107 km/h | 1.15 | 0.98 | Triple: a howl |
   | Street 125 | 125cc single | 100 km/h | 0.92 | 1.22 | Small single: a light put-put |
   | Enduro | 450cc single | 102 km/h | 1.12 | 1.10 | Big single: deep thumps |
   | Classic 750 | 750cc inline four | 110 km/h | 1.06 | 0.94 | Old four: mellow and warm |

   Torque multiplies how hard the bike pulls, handling how much grip it has in bends (1.00 = the plain 110 km/h
   bike). The garage shows them as bars. Fast bikes pull or turn worse, so none is best everywhere.

4. The host (or the solo rider) picks the **track** and the number of **laps** (1-10, 3 by default):

   | Track | Length | Character |
   | --- | --- | --- |
   | Downtown Loop | 2.8 km | A long city section, then countryside |
   | Riverside Sprint | 1.9 km | Short, half town, half country |
   | Hill Country | 3.0 km | Almost all countryside |

   They also pick the **time of day**: **Day**, **Sunset** (low, warm sun and long shadows) or **Night** (moonlight,
   glowing street lamps, and a headlight on every bike).

5. The host presses **START RACE**. The grid is drawn at random for the first race; after that it follows the
   previous race's finishing order. Three red lights come on, one a second, then **GO**. You can't move before GO.

### Riding

- **Controls:**

  | | Throttle / brake | Steer | Kick |
  | --- | --- | --- | --- |
  | Keyboard | W / S or the arrow keys | A / D or the arrow keys | SPACE |
  | Gamepad | Right / left trigger | Left stick | X |
  | Phone | On-screen GAS / BRAKE | On-screen arrows | KICK |

- **A 150cc feel:** 0-60 km/h in about 5 s, 0-100 in about 12 s, and a top speed of 110 km/h that takes a long
  time to reach.
- **Corners:** turning is limited by grip, like a real bike. Full lock at walking pace turns a tight circle, but
  at 108 km/h it's a 200 m arc, and the handlebar tips in more slowly the faster you go. Brake before sharp
  bends.
- **Off the tarmac** your top speed drops to under half.
- **Barriers:** railings line the city kerbs and guard rails line the countryside.
  - Glancing off a barrier scrapes some speed off.
  - Riding straight into one is a crash.

### Traffic

- About one car every 90 m, in three one-way lanes. Each lane has its own speed: fast on the left, slow on the
  right.
- There's no traffic from 60 m before the start line to 100 m after it, so the start is clean.
- **Cars brake and stop behind riders in their lane.** A car that catches you from behind only nudges you.
- **Running into a car:**
  - Closing speed **under 50 km/h** (your speed relative to the car): you bounce off and lose half your speed.
  - **50 km/h or more:** you crash.
- **After a crash** you're invincible for 3 s and your bike blinks. You ride through traffic, and you can't
  crash or be kicked again until it stops.

### Bumping and kicking other riders

- **Bikes never crash into each other.** They bump:

  | Contact | Speed kept |
  | --- | --- |
  | Nose to tail | Bike behind keeps 55%, bike in front keeps 88% |
  | Side by side | Both keep 80% |

- **Kicking:** the rider kicks towards the side the nearest rider is on. The leg winds up, snaps out sideways
  and pulls back.
  - **It only lands if the boot actually reaches the other bike.** A kick into thin air does nothing.
  - A kicked rider is thrown sideways and drops to about a third of their speed, then gets the 3 s of
    invincibility.
  - You can kick again 0.8 s later.
- Riders **turn their heads** towards the nearest rider within 12 m.

### Laps, finish and results

- The grid is behind the line, so crossing it the first time starts lap 1.
- Riding back over the line can't count a fake lap.
- After your last lap you stop accelerating and brake gently to a halt.
- The panel top left shows your **lap**, **position** and **time**, with a live leaderboard under it. The minimap
  shows every rider in their number colour.
- **Results** show:
  - the winner's time
  - everyone else's **gap** to the winner
  - each rider's **best lap**, with the fastest of the race in purple
  - podium colours for the top three
- While the results show, the camera circles your bike. Crossing the line cuts to a trackside camera first (in slow
  motion when you race alone).
- From the results the host can start another race (the grid follows this finishing order), and everyone can
  change bike.

### Points, records and the ghost

- **Points** during a race: **NEAR MISS** +50 for riding past a car close alongside, **OVERTAKE** +100 for moving
  up a place, **CLEAN LAP** +200 for a lap without a crash. Events within 4 seconds of each other build a
  **combo** (x2 up to x5); a crash breaks it.
- **Slipstream:** tuck in 3-18 m behind another rider and you accelerate harder and reach a little more than the
  normal top speed.
- Your points from each race add up to your **career points**, shown on the main menu and in PROFILE. Your **best lap** on each track
  is kept on the device and shown on the results.
- **Ghost:** in a solo race, your fastest lap on that track is replayed by a see-through bike, from lap 2 on (or
  from lap 1 once a ghost is saved).
- Sparks fly when you scrape a railing, the rear tyre smokes under hard braking, and streaks rush past above about
  80 km/h.

### Leaving

- **PAUSE** (top right, mid-race, or Esc) opens a menu with **RESUME**, **RESTART RACE** (host only) and
  **QUIT RACE**. A solo race freezes, clock included; with friends the race goes on behind the menu.
- **QUIT RACE** takes you back to the home page. Tap it twice within 3 s, so a stray touch can't end your race.
- When the **host** quits or closes the room, the race ends for everyone.
- On phones the game closes completely when you leave the app.

### How multiplayer works

The host's game is the referee: race numbers, the grid, lap counting, finish times and the traffic. Every rider
steers their own bike and sends its position 30 times a second. The host relays the whole race to everyone,
and other riders are drawn 0.08 s behind so they move smoothly.

| Port | Use |
| --- | --- |
| UDP 7001 | Apps find rooms by broadcast |
| TCP 7071 | The race itself, over WebSockets (apps and browsers alike) |
| TCP 7080 | The host app serves the browser version, so browsers can join |

Everyone must be on the same Wi-Fi, running the same version. Browsers can't search the Wi-Fi themselves, so they
load the game from the host's address. That address is plain `http`, which browsers treat as not secure, so the
copy the host serves skips Godot's secure-context check and uses the older Web Audio path.

`server/` holds a ready-to-deploy relay for **online** rooms (a Cloudflare Worker; `node test.mjs` checks it
against `npx wrangler dev`). It isn't deployed: set `ONLINE_SERVER` in `scripts/net.gd` once it has a home, and
HOST ONLINE / FIND ONLINE appear.

## Install

Builds go to `../BikeRaceBuild` (see **Builds** below for how to make them):

| Device | File | How |
| --- | --- | --- |
| Mac (Apple Silicon) | `LAN-Bike-Race-Mac.dmg` | Drag **LAN Bike Race** to Applications. First launch: right-click → **Open** (not signed with an Apple ID) |
| Android (64-bit) | `LAN-Bike-Race.apk` | Tap the file, allowing installs from that app if asked |
| Windows (64-bit) | `LAN-Bike-Race-Windows.zip` | Unzip and run `LAN Bike Race.exe`. SmartScreen: **More info** → **Run anyway**. Allow it through the firewall to host |
| Web | `web/` folder | Upload to any web host for solo play. To join a Wi-Fi race, open the address the host's lobby shows instead |

## Run from source

```bash
godot --path ~/Downloads/Claude-dev/BikeRaceGodot
```

Or open `project.godot` in the Godot 4.7 editor and press Play.

## Files

| File | What it does |
| --- | --- |
| `scripts/main.gd` | Builds the world, rides your bike, shows the other riders, bumps and kicks, chase camera, music, test switches |
| `scripts/bike.gd` | Bike physics, lean, wheels, the rider's kick, head turn, crashes and invincibility, engine and wind sound |
| `scripts/track.gd` | The three tracks, city and countryside scenery (models from `assets/world` in MultiMeshes), railings, lighting for day, sunset and night, traffic |
| `scripts/net.gd` | Home and room flow, Wi-Fi room discovery, the host referee, network sync and smoothing |
| `scripts/web_host.gd` | While hosting, serves the browser version on port 7080 (game data packed from the app's own copy) |
| `scripts/relay_peer.gd` | Godot multiplayer over the online relay in `server/` (ready, not deployed) |
| `scripts/hud.gd` | Everything drawn on screen: menus, lobby, race panel, lights, results, minimap, speedometer, phone buttons |
| `scripts/ui_kit.gd` | The drawing kit under the HUD: plates, buttons, icons, text |
| `shaders/` | How everything looks: road, ground, walls of windows, shops, leaves, sky, the riders' leathers, lamps. `colour.gdshaderinc` keeps the web's renderer in step with the others |
| `scripts/catalog.gd` | The six bikes, how each rider sits, and the credits |
| `scripts/score.gd` | Points, combos and the near miss / overtake / clean lap pop-ups |
| `scripts/profile.gd` | Career points and best laps, saved on the device |
| `scripts/ghost.gd` | Records solo laps and replays the best one as a see-through bike |
| `tools/build_all.sh` | Exports all four builds into `../BikeRaceBuild` |
| `tools/build_engines.sh` + `tools/engine_custom.py` | Compiles the slim Godot engines (only the features the game uses) and packs them as export templates |
| `tools/mesh_kit.gd` | Builds models from boxes, extrusions, turned shapes, tubes and leaf cards; the next four use it |
| `tools/make_props.gd` | Lamps, traffic lights, railings, guard rails, the start gantry, grandstand, people, signs, trees, bushes, rocks |
| `tools/make_buildings.gd` | Four styles of building in three sizes, each with a simpler version for the distance |
| `tools/make_cars.gd` | The traffic: saloon, hatchback, van and bus |
| `tools/make_rider.gd` | The riders' helmet, and each bike's shadow and lamps |
| `tools/make_textures.gd` | Paints the world's textures (`tools/textures.gdshader`, lettering from `tools/fonts`) |
| `tools/make_cards.gd` | Takes the garage's pictures of the bikes and draws the app icon with its Android layers |
| `tools/make_engine_sounds.py` | Synthesizes the engines: one per bike (V4, inline four, triple, 125 single, 450 single, classic four), four rev layers each, plus a backfire pop |
| `tools/make_music.py` | Synthesizes the pre-race music for the menus and lobby: a driving electronic loop at 112 bpm (34 s, seamless) |
| `tools/decimate.py` | Cuts bikes to 28k triangles, wheels to 2.5k and riders to 18k |
| `tools/split_head.py` | Splits each rider's helmet off at the neck, so the head can turn |
| `tools/dedupe_textures.py` | Moves textures out of the GLBs into `assets/bikes/textures`, each one once, at most 512 px |
| `tools/ready_bikes.py` | Takes loose rims, spokes and stands off the bike frames, straightens steering and lean, centres each bike |
| `tools/pose_riders.py` | Sits a rider on each bike: hands closed round the grips, boots on the pegs, back bent to suit |
| `tools/drop_helmet.py` | Takes the old helmet and unused pictures out of the rider files |

Run the `tools/*.gd` scripts as their first lines say, then `godot --headless --path . --import`. `decimate.py` and
`split_head.py` made the first cut of the bike and rider files in Blender
(`blender -b --factory-startup --python tools/<script>.py -- <folder>`); the other `.py` scripts are plain Python.

## Builds

Builds use slim engines compiled from Godot 4.7.2 source with only the features this game needs: no physics,
navigation, VR, video or editor importers. Build them once with `tools/build_engines.sh`; it takes 2-3 hours and
lists the compilers it needs. Then run `tools/build_all.sh`, which uses the four presets in `export_presets.cfg`:

| Build | Size | Notes |
| --- | --- | --- |
| Mac (Apple Silicon) | 32 MB dmg, 70 MB installed | Signed ad hoc |
| Windows (x64) | 32 MB zip | One .exe with the game data inside |
| Android (arm64) | 35 MB | Signed with `../BikeRaceKeys/bikerace.keystore`. Pass its path, user `bikerace` and password through `GODOT_ANDROID_KEYSTORE_RELEASE_PATH/USER/PASSWORD` |
| Web | 38 MB folder (21 MB zipped) | Solo; the apps also carry the browser engine to serve Wi-Fi guests (about +7 MB per download) |

## Test switches

Arguments after `--`: `--solo`, `--host`, `--find`, `--autojoin`, `--autostart=S`, `--laps=N`, `--track=N`, `--time=N` (0 day, 1 sunset, 2 night),
`--autoride`, `--autokick`, `--touch` (phone buttons), `--bike=N`, `--startat=M` (metres into the lap), `--screen=S` (main, play, join, garage or profile),
`--cam=F,U,R` (camera held at metres forward, up and right of the bike), `--nohud`,
`--name=X`, `--shot=S` and `--shotname=F` (saves `shots/F.png` after S seconds, prints fps and standings, then
quits).

A two-window LAN race on one machine:

```bash
godot --path . -- --host --name=HOST --autostart=15 --autoride --shot=60 --shotname=host &
godot --path . -- --autojoin --name=GUEST --autoride --shot=55 --shotname=guest
```

## Tests

```bash
godot --headless --path . res://tests/traffic_test.tscn
```

```bash
godot --headless --path . res://tests/speed_test.tscn
```

```bash
godot --headless --path . res://tests/interp_test.tscn
```

```bash
godot --headless --path . res://tests/lap_test.tscn
```

```bash
godot --headless --path . res://tests/ghost_test.tscn
```

- **traffic_test:** cars stop behind a rider in their lane, and riding into a car bumps under 50 km/h but crashes
  above it.
- **speed_test:** 150cc acceleration (110 km/h top), turning that gets much harder at speed, and the bikes' stats
  (the 125 is slower but nimbler than the Grand Prix; the triple pulls harder).
- **interp_test:** other riders move evenly even when their packets arrive unevenly.
- **lap_test:** laps count from the first crossing, riding backwards can't time a fake lap, and the race ends after the last lap.
- **ghost_test:** a recorded lap saves and loads back unchanged, and replays positions blended between samples.

## Credits

The bike and rider models are CC BY 4.0. Their authors, and how the models were changed, are listed in
`CREDITS.md` and shown in the game under the bike picker. The fonts are under the SIL Open Font License, also listed
there. Everything else was made for this project.
