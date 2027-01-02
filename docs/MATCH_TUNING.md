# The numbers of a match

Whoever runs the server can change these without a new app and without a restart. New matches
have them; a match in play keeps the numbers it started with. Solo play never changes.

```bash
tools/tune.sh                          # shows every setting, changed ones with a *
tools/tune.sh nova_cost=4 guard_s=60   # changes some
tools/tune.sh nova_cost=usual          # back to the usual value
```

With the containers of `server/`, in that folder:

```bash
docker compose exec game godot --headless --no-header --path /app res://scenes/server.tscn -- \
  --tuning=/data/tuning.json --set=nova_cost=4 --set=guard_s=60   # or --list
```

The changes are in a small file (`--tuning=` of the server), which can also be edited by hand:

```json
{ "nova_cost": 4, "guard_s": 60 }
```

- A value that is not allowed is left out and the usual one counts; the server's log says so. A
  file with a comma or bracket wrong changes nothing at all.
- **Games older than 1.0.12** show fixed numbers. With one of them in the match, the settings
  marked • stay as usual for everybody, so nobody sees a wrong price. One that wants to join a
  match that already runs with changed • settings is told to update.
- New powers, new texts and new effects still need a new app.

## Powers and relics

| Setting | Usual | Allowed | What it is |
|---|---|---|---|
| `wave_cost` • | 1 | 1 to 50 | Relics a colour wave costs |
| `wave_planets` • | 4 | 2 to 19 | Planets a colour wave takes |
| `wave_reach_m` | 45.0 | 10.0 to 200.0 | How far a colour wave reaches, in metres |
| `guard_cost` • | 2 | 1 to 50 | Relics a wide guard costs |
| `guard_s` • | 45 | 5 to 300 | Seconds a wide guard lasts |
| `guard_reach_m` • | 25.0 | 8.0 to 60.0 | How far a wide guard reaches, in metres |
| `jump_cost` • | 2 | 1 to 50 | Relics a map jump costs |
| `nova_cost` • | 3 | 1 to 50 | Relics a nova costs |
| `nova_planets` • | 10 | 2 to 19 | Planets a nova takes |
| `nova_reach_m` | 32.0 | 10.0 to 200.0 | How far a nova reaches, in metres |
| `nova_s` • | 3 | 2 to 15 | Seconds of warning before a nova |
| `clear_cost` • | 5 | 1 to 50 | Relics a clear out costs |
| `clear_s` • | 15 | 5 to 120 | Seconds a cleared cluster stays closed |
| `conquest_cost` • | 10 | 1 to 50 | Relics a conquest costs |
| `conquest_s` • | 10 | 3 to 60 | Seconds a conquest takes |
| `conquest_back` | 5 | 0 to 50 | Relics a stopped conquest gives back (never more than it cost) |
| `conquest_once` • | true | true, false | Only one conquest a match for each pilot (false: as many as they can pay) |
| `conquest_touch_m` | 7.0 | 3.0 to 30.0 | How near the beacon a rival stops a conquest, in metres |
| `power_rest_s` | 8 | 0 to 120 | Seconds between two powers of one pilot |
| `relic_back_s` | 120 | 5 to 1800 | Seconds from banking a relic to its return |
| `relics_per_pilot` | 1.5 | 0.0 to 5.0 | Relics in the universe, at least this many for each pilot |

## Fuel and hull

| Setting | Usual | Allowed | What it is |
|---|---|---|---|
| `start_fuel` • | 0 | 0 to 100 | Fuel at the start (a tank holds 100) |
| `jet_cost_pct` • | 100 | 25 to 200 | Fuel a jet takes, in % of the usual |
| `orb_fuel_pct` • | 100 | 0 to 1000 | Fuel in an orb, in % of the usual |
| `orb_back_s` • | 300 | 5 to 1800 | Seconds until a collected orb is back |
| `beacon_fuel` • | 50 | 0 to 100 | Fuel from waking a beacon, in % of the tank |
| `comet_fuel` • | 25 | 0 to 100 | Fuel from a golden comet |
| `cluster_fuel` • | 10 | 0 to 100 | Fuel from finding a new cluster |
| `hull_damage_pct` • | 100 | 0 to 500 | Damage of everything that hurts the hull, in % of the usual |
| `rescue_hull` • | 35 | 0 to 100 | Hull an emergency warp costs |

## Capturing and trap planets

| Setting | Usual | Allowed | What it is |
|---|---|---|---|
| `capture_share` | 0.6 | 0.2 to 1.0 | Share of a cluster's planets that, with its beacon, captures it |
| `trap_cool_s` | 20 | 5 to 600 | Seconds until a trap planet left alone cools by one stage |
| `trap_rest_s` | 40 | 5 to 600 | Seconds a trap planet rests after its supernova |

## What a new game starts with

The host can change all of it in the lobby. Somebody who has chosen settings before gets their
own again.

| Setting | Usual | Allowed | What it is |
|---|---|---|---|
| `usual_goal` | planets | planets, clusters, race | New games: the goal |
| `usual_race_target` | 5 | 3, 5, 8 | New games: clusters to win a race |
| `usual_size` | small | micro, small, medium, large | New games: the universe |
| `usual_minutes` | 10 | 5, 10, 15 | New games: the length |
| `usual_pilots` | 10 | 2 to 10 | New games: pilots, people and AI together |
| `usual_ai` | normal | easy, normal, hard | New games: how good AI pilots are |
| `usual_late_join` | true | true, false | New games: late joiners |
| `usual_powers` | true | true, false | New games: powers |

## Open games

A host can open a game to everyone. It is then in the list on PLAY WITH FRIENDS and in the
server's `live.json` (which the official website shows), with its code. Every game starts for
friends only, unless `usual_open` is on too: then a new game is open, and the one who starts it
can still choose FRIENDS ONLY. That suits a home, a class or a club; on a server the whole internet
can reach, strangers can join. `OPEN_GAMES=yes` in `server/.env` switches both on (this file and
`--set` go before it). Changes count at once, also for games already open.

| Setting | Usual | Allowed | What it is |
|---|---|---|---|
| `open_games` | false | true, false | Hosts can let everyone join, and the games are listed (false: only by code) |
| `usual_open` | false | true, false | New games: open to everyone, unless the host says friends only (needs `open_games`) |
| `open_games_shown` | 4 | 1 to 20 | The most in the list |
| `open_games_again_s` | 15 | 5 to 120 | Seconds until a phone asks for the list again |
| `open_games_left_s` | 60 | 0 to 900 | A match with less time left than this is not listed |

## AI pilots

| Setting | Usual | Allowed | What it is |
|---|---|---|---|
| `ai_easy_hop` | 4.5 | 1.0 to 20.0 | EASY pilots: speed between planets, in m/s |
| `ai_easy_cruise` | 6.5 | 1.0 to 25.0 | EASY pilots: speed between clusters, in m/s |
| `ai_easy_land` | 3.6 | 0.5 to 30.0 | EASY pilots: seconds to take a planet |
| `ai_easy_loops` | 10.0 | 1.0 to 60.0 | EASY pilots: seconds to wake a beacon |
| `ai_easy_think` | 1.8 | 0.1 to 30.0 | EASY pilots: seconds between two moves |
| `ai_easy_steal` | 0.05 | 0.0 to 1.0 | EASY pilots: how gladly they take rivals' planets, 0 to 1 |
| `ai_easy_power` | 0.15 | 0.0 to 1.0 | EASY pilots: how often they use powers, 0 to 1 |
| `ai_normal_hop` | 5.5 | 1.0 to 20.0 | NORMAL pilots: speed between planets, in m/s |
| `ai_normal_cruise` | 8.0 | 1.0 to 25.0 | NORMAL pilots: speed between clusters, in m/s |
| `ai_normal_land` | 2.6 | 0.5 to 30.0 | NORMAL pilots: seconds to take a planet |
| `ai_normal_loops` | 7.5 | 1.0 to 60.0 | NORMAL pilots: seconds to wake a beacon |
| `ai_normal_think` | 1.1 | 0.1 to 30.0 | NORMAL pilots: seconds between two moves |
| `ai_normal_steal` | 0.2 | 0.0 to 1.0 | NORMAL pilots: how gladly they take rivals' planets, 0 to 1 |
| `ai_normal_power` | 0.3 | 0.0 to 1.0 | NORMAL pilots: how often they use powers, 0 to 1 |
| `ai_hard_hop` | 7.5 | 1.0 to 20.0 | HARD pilots: speed between planets, in m/s |
| `ai_hard_cruise` | 11.0 | 1.0 to 25.0 | HARD pilots: speed between clusters, in m/s |
| `ai_hard_land` | 1.7 | 0.5 to 30.0 | HARD pilots: seconds to take a planet |
| `ai_hard_loops` | 5.5 | 1.0 to 60.0 | HARD pilots: seconds to wake a beacon |
| `ai_hard_think` | 0.6 | 0.1 to 30.0 | HARD pilots: seconds between two moves |
| `ai_hard_steal` | 0.5 | 0.0 to 1.0 | HARD pilots: how gladly they take rivals' planets, 0 to 1 |
| `ai_hard_power` | 0.6 | 0.0 to 1.0 | HARD pilots: how often they use powers, 0 to 1 |

## Adding a setting

Every new rule of matches belongs here if the server can decide it: a number, a switch, a choice.

1. Add it to `RULES` in `scripts/net/match_tuning.gd`, and to this page (a test compares them).
2. On the server read it from `room.tuning`, on a phone from `_rules` in `game_manager.gd`; never
   from a constant. If phones need it, give it `"app": true`.
3. Texts take the number with `%d`, worded so that any allowed number reads right in every language.
4. A phone must do something sensible without it: an older server doesn't send it.
