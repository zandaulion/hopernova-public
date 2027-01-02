# Working on Hopernova

How the game is built, tested and put together. To run a server of your own, see
[SELF_HOSTING.md](SELF_HOSTING.md); for an app of your own, [BUILD_APPS.md](BUILD_APPS.md).

## Running on desktop

Open `project.godot` in Godot 4.8 (Standard edition) and press **F5**.

## Tests

`tools/run-tests.sh` plays the game without a screen and checks its rules: 33 tests in
`tests/`, plus the translation check, in under half a minute. GitHub runs it on every push
([.github/workflows/tests.yml](../.github/workflows/tests.yml)).

```bash
GODOT_BIN=godot4 tools/run-tests.sh              # everything
GODOT_BIN=godot4 tools/run-tests.sh traps ships  # only these
```

- A test extends `tests/test_case.gd`, calls `check()` for each thing it proves and `done()`
  at the end. The dice are fixed, so it does the same every time.
- Timers in the game's rules read `GameClock` (`scripts/game_clock.gd`), not the system time.
  It is the real time in the game; in tests it counts frames and can `skip()` ahead.
- `tests/` is left out of every build.

## Building for Android

[tools/build-android.sh](../tools/build-android.sh) exports, and optionally signs and
installs, an APK headlessly. It is configured entirely through environment variables:

```bash
# Unsigned release APK:
GODOT_BIN=godot4 ./tools/build-android.sh

# Export, zipalign, sign, verify, and optionally install over ADB:
GODOT_BIN=godot4 \
ANDROID_SDK_ROOT=/path/to/android-sdk \
KEYSTORE_PATH=/path/to/release.keystore \
KEYSTORE_ALIAS=your_alias \
KEYSTORE_PASS_FILE=/path/to/pass.txt \
ADB_SERIAL=<device-serial> \
./tools/build-android.sh
```

**Requirements:**
- Godot 4.8 with the Android export templates.
- The Android SDK (`build-tools` and `platform-tools`) for signing and installing.
- The export preset may need `export/android/android_sdk_path` and `java_sdk_path` set in the
  editor settings. On a fresh machine, running the editor once headless usually detects them.

The output goes to `build/outputs/apk/release/`.

For Google Play, `tools/build-aab.sh` makes the App Bundle from the **Android Play** preset.
It installs the Gradle build template into `android/` (git ignores it) on every run, so it
always matches the engine, and signs with `jarsigner` from the same `KEYSTORE_*` variables
(`KEY_PASS_FILE` too, if the key's password differs). It needs JDK 17 and goes to
`build/outputs/bundle/release/`. Both Android presets carry `version/code` and
`version/name`: change them together.

Every build script reads `app.env` if there is one (`tools/app-config.sh`): the match server,
the page for invite links, and an app's own name and id ([BUILD_APPS.md](BUILD_APPS.md)). The
server's address goes into `net_server.cfg` inside the build; both files are ignored by git.
Without an address the browser game uses `/ws` on the site it is opened from, and the apps
look for a server on `ws://127.0.0.1:8130` (reachable from a USB-connected phone with
`adb reverse tcp:8130 tcp:8130`).

## Building for iPhone

```bash
# Exports the Xcode project to build/ios/ (Linux or macOS, with Godot's iOS template):
GODOT_BIN=/path/to/godot HOPERNOVA_SERVER=wss://host/ tools/build-ios.sh

# Compiles and uploads it to TestFlight (a Mac with Xcode, and an App Store Connect API key):
tools/ios-testflight.sh
```

Pushing the `testflight` branch does both on GitHub Actions. The app is iPhone only, for iOS 15
and an A12 chip or newer. `SafeArea` ([scripts/safe_area.gd](../scripts/safe_area.gd)) moves the
menus and the HUD clear of the notch; on Android and in the browser it does nothing. The
version lives in the iOS preset in `export_presets.cfg`; the build number is the workflow's.

## Building for the browser

[tools/build-web.sh](../tools/build-web.sh) makes a single-threaded web build in `build/web/`, so
the server needs no cross-origin isolation headers. It moves the page's start script into
`index.start.js`, so the page runs under a strict Content-Security-Policy, and writes `.br`
and `.gz` copies of every file for a server that serves precompressed files.

```bash
GODOT_BIN=godot4 ./tools/build-web.sh                                    # uses /ws on its own site
GODOT_BIN=godot4 HOPERNOVA_SERVER=wss://your-host/ ./tools/build-web.sh   # a server elsewhere
```

Godot's built-in font has none of the symbols the HUD uses (★ ⚡ ✦ ⚔), and a browser offers
no system fonts to fall back on, so the `SymbolFonts` autoload adds subsets of Noto Sans
Symbols, Symbols 2 and Math from `assets/fonts/` (SIL Open Font License, `OFL-Noto.txt`).
Their line metrics are rewritten to match the main font (ascent 1069, descent 293 per 1000 em):
Godot sizes a line by the tallest font in the fallback chain, and the original Noto metrics
made every line half as tall again, so text spilled out of buttons and cards.

It needs Godot 4.8 with the web export templates. The first load is about 32 MB compressed:
5 MB of engine and 26 MB of game data, which carries textures for desktop (S3TC) and for
phones (ETC2). Its page needs a policy of its own:
`'wasm-unsafe-eval'` for WebAssembly, and connections only to the match server
([server/web/default.conf.template](../server/web/default.conf.template)).

On phones and tablets the page goes full screen and turns to landscape at the first tap
([tools/web/fullscreen.js](../tools/web/fullscreen.js)); browsers allow that only from a tap.
On a computer the window is left alone (F11 still works).
[tools/web/copy.js](../tools/web/copy.js) copies invite links from inside the tap, the only
place Safari allows it.
Held upright, a phone shows a "turn your phone sideways" screen; a tap that leaves it upright
(rotation locked, or an iPhone, which has no full screen for pages) puts that screen away.

On a phone or tablet, in the app and in a browser on a touch screen, the code box opens a
letter pad (a browser there shows no keyboard for the game's text box at all). Codes alternate
consonant and vowel, and the pad lights only the letters that can come next. A keyboard works
on it too, and in the app the Back button closes it.

Players need no account. The game makes a random install id and a pilot name on first run
and keeps them in the browser's storage, the same way the app does.

## Match server

The containers in `server/` are the easy way to run it: [SELF_HOSTING.md](SELF_HOSTING.md).
While working on it, run it in the foreground (it listens on 127.0.0.1 unless `--bind` is given):

```bash
godot --headless --path . res://scenes/server.tscn -- --port=8130
```

Put it behind anything that terminates TLS and passes WebSockets through (a reverse proxy or
a tunnel). `--test-duration=N` makes every match last N seconds, for testing.

`--tuning=<file.json>` has the numbers of matches that differ from the usual:
[MATCH_TUNING.md](MATCH_TUNING.md).

`--stats=<dir>` makes the server write counts for the games page
(hopernova.space/stats.html) into that folder: `live.json` every 10 seconds (matches in play,
with their goal, size, people, AI pilots and time left; lobbies; people online) and
`history.json`, one entry per UTC day for 400 days (matches started and finished, people, late
joiners and how many of them took over an AI pilot, AI pilots, minutes played, peaks, goals and
sizes). No pilot name or install id is written, and no room code but those of games their hosts
opened to everyone (`open_games`, only while the server offers that).

### Limits

The server protects itself from scripts and floods (`scripts/net/server_guard.gd`):

| Limit | Value |
|---|---|
| Connections at once | 300; more are turned away |
| Messages per connection | bursts of 80, then 30 a second; more drops the connection |
| Silent connections | dropped after 30 s without a message |
| New games | 6 per connection, and 0.5 a second across the server (bursts of 20) |
| Wrong room codes | 8 per connection drops it; past 60 across the server, guessing pauses |
| Matches in play | 60 at once |
| Leaderboard | the best 3000 results; 5 questions per connection, then one a second |
| Pilot names | only those the game makes up (`PlayerIdentity`); anything else is replaced |

Behind a tunnel or proxy every connection seems to come from the same address, so per-address
limits belong in front of the server (for example a rate-limiting rule at the CDN).

## Sound

`scripts/audio_manager.gd` holds one table of every sound: its files, volume, pitch spread,
rank and shortest gap. Code says what happened (`play_sfx("claim")`); an optional world position
places it on the screen, for rivals and hazards. Big moments (rank 3) play on their own bus and
turn the rest down for a second. Orbs collected in a row climb a scale, the ink sings while the
stroke grows, and each region type has its own quiet background loop that crosses over with the
painted sky. Every button makes a sound by itself; the `sound` meta changes or silences it.
The pause card has a volume for the sounds and one for the atmosphere, kept in `user://hud.cfg`.

The public repository has simple stand-ins; the official set was made with ElevenLabs.
[SOUNDS.md](SOUNDS.md) explains both and how to make a set of your own.

## 3D models

The game runs with procedural meshes. Drop Meshy `.glb` exports into `assets/models/`, and
`ModelLibrary` swaps them in, centred and scaled to match physics. See
[MESHY_ASSET_GUIDE.md](../MESHY_ASSET_GUIDE.md).

Planets are not models: the game treats them as perfect spheres, so they stay spheres and
wear painted surfaces instead. `assets/textures/planet_<type>_<n>.jpg` (types: crystal, ice,
ringed, amber, crimson) wraps the sphere, and `planet_<type>_<n>_glow.jpg` makes the cracks,
lava or veins glow. Each planet picks one variant, gets its own shade and turns slowly.
`tools/planet_tex.py` turns a generated image into a surface: 2:1, seam blended, poles softened,
glow map extracted.

The sky has three painted layers, each farther back and slower than the one before:

- **Nebula:** one painting per region type, `assets/textures/backdrop_<region>.jpg` (sanctuary,
  amethyst, crimson, tempest, clockwork). It crossfades when you cross into another region.
  It tiles every 490 × 245 units, which divides the 980 × 980 universe, so wrapping never jumps.
  `tools/backdrop_tex.py` makes a painting tile: 2:1, opposite edges blended both ways.
- **Landmarks:** cut-out paintings (`landmark_<name>.png`: a ringed gas giant, a spiral galaxy,
  a shattered moon, a comet, a pulsar, a rose nebula) pinned to twelve fixed places in the universe. You can steer by them.
- **Star dust:** a fine field of twinkling points, drawn by `shaders/star_dust.gdshader`.

## Project structure

```text
hopernova/
├── project.godot
├── export_presets.cfg
├── MESHY_ASSET_GUIDE.md
├── AGENTS.md                    # what an AI helper needs to know
├── docs/                        # game rules, self-hosting, own apps, this page
├── server/                      # a server of your own in containers: setup.sh, check.sh
├── app.env.example              # settings for an app of your own
├── tools/build-android.sh       # headless export / sign / install
├── tools/build-web.sh           # browser build
├── tools/sounds/                # makes the sounds (docs/SOUNDS.md)
├── tools/planet_tex.py, backdrop_tex.py  # turn generated paintings into game textures
├── assets/
│   ├── fonts/                   # Noto symbol and script subsets (fallbacks for symbols and languages)
│   ├── audio/                   # sound effects and region backgrounds (.ogg)
│   ├── models/                  # optional Meshy .glb drop-ins
│   └── textures/                # planet surfaces, region backdrops, landmarks
├── scenes/main.tscn             # root scene: environment, lights, camera, world, HUD
├── scenes/server.tscn           # headless match server
├── i18n/                        # translations, one json per language (English is the key)
├── shaders/                     # sky, ink, planet surface and atmosphere, gravity ring, shockwave,
│                                # vortex, solar wind
└── scripts/
    ├── game_manager.gd          # game states, rewards, hull and stakes, wiring
    ├── universe_generator.gd    # seeded generation: clusters, layouts, biomes, rifts, landmarks
    ├── universe_manager.gd      # universe data, streaming around the player, wrap, progress
    ├── progression_manager.gd   # relics, upgrades, hull, versioned save/load
    ├── achievements.gd, achievement_tracker.gd, match_achievement_tracker.gd
    │                            # the goals and their file; what counts, solo and in matches
    ├── achievements_screen.gd, achievement_toast.gd, achievement_badge.gd  # list, pop-up, medals
    ├── astronaut_controller.gd  # the player: running, radial gravity, hops, gold paths, vortices, jet
    ├── ship_visual.gd           # the ship model and its effects (flame, trail, dust, sparks, alarm)
    ├── ship_catalog.gd          # the 22 ships: ids, names, which way each model faces
    ├── hangar.gd                # choose your ship and colour
    ├── camera_rig.gd            # follow camera and zoom
    ├── ink_manager.gd           # touch input, drawing, loops, jet fuel
    ├── ink_stroke.gd            # path / jet stroke geometry; path sampling for the channel
    ├── singularity_well.gd      # the vortex
    ├── planetoid.gd             # planet types and gravity, effect auras and animation
    ├── planet_effects.gd        # what each planet effect does, its colour and callout
    ├── obstacle_manager.gd      # meteors, solar winds, mines (streamed by id)
    ├── cluster_beacon.gd, star_relic.gd, star_orb.gd, slingshot_ring.gd, golden_comet.gd
    ├── capture_ring.gd, factions.gd   # cluster capture ring; owner ids and colours
    ├── meteor_hazard.gd, defense_comet.gd, solar_wind.gd, void_mine.gd
    ├── hud_controller.gd, minimap_widget.gd
    ├── background_parallax.gd, fx_manager.gd, audio_manager.gd
    ├── model_library.gd         # procedural meshes, Meshy .glb swap-in
    ├── symbol_fonts.gd          # autoload SymbolFonts: symbol fallbacks for the default font
    └── net/
        ├── net.gd               # autoload Net: WebSocket link and every RPC (phone and server)
        ├── match_server.gd      # rooms, invite codes, claim checks, clock, results
        ├── server_guard.gd      # flood, idle, host-rate and code-guessing limits
        ├── server_main.gd       # server entry point
        ├── match_hud.gd         # menu, lobby, clock and scores, results
        ├── ghost_ships.gd       # other players' ships
        └── player_identity.gd   # this device's random id, pilot name, ship and colour (no login)
```
