# LAN Bike Race (Godot 4)

The motorcycle racing game from `../BikeRaceUE`, ported to Godot 4.7 so it's small and runs on phones.
Same game: home page, PLAY SOLO, HOST A RACE or FIND RACES on the same Wi-Fi, lobby with race numbers,
six bikes to pick, a choice of three tracks (Downtown Loop, Riverside Sprint, Hill Country) and 1–10 laps, picked by the host in the lobby, on city + countryside loops with three one-way lanes and traffic,
3 s of invincibility after a crash, troll brawling (bikes top out at 86 km/h; ram a slower rider
to send them flying, or kick the nearest rider with **SPACE** / gamepad X / the KICK pad), start lights with the starting grid, and results with gaps and best laps.

## Run it

```bash
godot --path ~/Downloads/Claude-dev/BikeRaceGodot
```

Or open `project.godot` in the Godot editor and press Play. Keys: **W/S** or arrows for throttle and
brake, **A/D** or arrows to steer, **SPACE** to kick. Gamepads work (triggers and left stick). On phones, use the
on-screen pads.

## Files

| File | What it does |
| --- | --- |
| `scripts/main.gd` | Builds the world, rides your bike, shows the other riders, chase camera, test switches |
| `scripts/bike.gd` | Bike physics, lean, wheels, crash and invincibility, engine and wind sound |
| `scripts/track.gd` | Road, city and countryside scenery (cards in MultiMeshes), lighting, traffic |
| `scripts/net.gd` | Home and room flow, Wi-Fi room discovery (UDP 7001), ENet race (UDP 7000), host referee |
| `scripts/hud.gd` | Everything drawn on screen |
| `scripts/catalog.gd` | The six bikes and the credits |
| `tools/make_icon.py` | Blender script that renders the app icon (rounded tile, plus Android adaptive layers) |
| `tools/make_music.py` | Blender-Python script that synthesizes the calm menu music (53 s seamless loop) |
| `tools/make_engine_sounds.py` | Blender-Python script that synthesizes the engine: four rev layers each for a four-cylinder and a twin, plus a backfire pop |
| `tools/decimate.py` | Blender script that cuts bikes to 28k triangles, wheels to 2.5k and riders to 18k |
| `tools/build_all.sh` | Exports all four builds into `../BikeRaceBuild` |
| `tools/build_engines.sh` + `tools/engine_custom.py` | Compiles the slim Godot engines (only the features the game uses) and packs them as export templates |
| `tools/slim_torso.py` | Blender script that slims each rider's upper body so the head shows from behind |
| `tools/split_head.py` | Blender script that splits each rider's helmet off at the neck, so the head can turn |
| `tools/dedupe_textures.py` | Moves textures out of the GLBs into `assets/bikes/textures`, each one once, at most 512 px |

## Test switches

Arguments after `--`: `--solo`, `--host`, `--find`, `--autojoin`, `--autostart=S`, `--laps=N`, `--track=N`, `--autoride`, `--autokick`, `--touch` (phone buttons),
`--bike=N`, `--startat=M` (metres into the lap), `--name=X`, `--shot=S` and `--shotname=F` (saves
`shots/F.png` after S seconds, prints fps and standings, then quits).

A two-window LAN race on one machine:

```bash
godot --path . -- --host --name=HOST --autostart=15 --autoride --shot=60 --shotname=host &
godot --path . -- --autojoin --name=GUEST --autoride --shot=55 --shotname=guest
```

## Credits

Bike and rider models are CC BY 4.0. Their authors are listed in `CREDITS.md` and shown in the game under the bike picker.

## Builds

Builds use slim engines compiled from Godot 4.7.2 source with only the features this game needs (no physics, navigation, VR, video or editor importers). Build them once with `tools/build_engines.sh` (2-3 hours; it lists the compilers it needs), then run `tools/build_all.sh`. It uses the four presets in `export_presets.cfg` and writes to `../BikeRaceBuild`:

| Build | File | Notes |
| --- | --- | --- |
| Mac (Apple Silicon) | `LAN-Bike-Race-Mac.dmg` | Godot ships only a universal Mac template: export it, then `lipo -thin arm64`, `codesign -s -` and `hdiutil create`. Unsigned, so the first launch needs right-click → Open |
| Windows (x64) | `LAN-Bike-Race-Windows.zip` | One .exe with the game data embedded. Windows asks to allow it through the firewall the first time it hosts |
| Android (arm64) | `LAN-Bike-Race.apk` | Signed with `../BikeRaceKeys/bikerace.keystore`. Pass its path, user `bikerace` and password through `GODOT_ANDROID_KEYSTORE_RELEASE_PATH/USER/PASSWORD` |
| Web | `web/` folder | Solo only: browsers can't send the UDP packets Wi-Fi races use. Serve the folder from any web host |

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

- **traffic_test:** cars stop behind a rider in their lane.
- **speed_test:** 150cc acceleration (110 km/h top), and turning that gets much harder at speed.
- **interp_test:** other riders move evenly even when their packets arrive unevenly.
