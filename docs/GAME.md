# How Hopernova plays

The rules in detail, with the names the code uses. For the short version, see the
[README](../README.md).

## The universe
- **Every universe is generated from a seed** (`UniverseGenerator`). It is a 980 m × 980 m
  space that wraps at all four edges.
  - **Clusters:** 20–28, placed with 41 m or more of empty void between them.
  - **Planets:** 13–85 per cluster, about 700–1,100 per universe.
  - **Layouts:** Bloom, Ring, Spiral, Chain or Archipelago. Each cluster's name says which.
  - **Biomes:** each cluster has one of five, and the start cluster is always calm:
    - *Sanctuary Nebula*: more fuel orbs.
    - *Amethyst Pinball*: crystal planets.
    - *Crimson Forge*: heavy-gravity planets that heat the hull, and extra relics.
    - *Tempest Belt*: solar winds and frequent meteors.
    - *Clockwork Orbit*: moving planets.
    - Biomes get harder the further a cluster is from the start, and every biome appears in
      every universe.
  - **Rare traits:** at most one per cluster: Relic Hoard, Rich Veins, Dead Calm, Storm Cell
    or Giant Heart.
  - **Sky:** each universe has its own sky colours.
- **Rifts:** clusters with 20 or more planets have a band cleared through them. Every gap
  across a rift is 10–14 m, which is too wide for any hop or crystal fling but bridgeable
  with a drawn path.
  - The cluster's **beacon always waits across the rift**, along with at least one relic.
  - **Another relic hangs over the narrowest crossing.**
  - In the start cluster, the rift and its beacon are only 19–31 m away.
- **Open-space orbs:** ribbons of fuel orbs float 6–9.5 m from every surface. A hop never
  reaches them; a path drawn through them does.

## Moving
- **Tap anywhere to hop.** A cyan ring marks the planet the hop will reach. An aimed hop
  reaches about 7.5 m; with no target ahead, you hop straight up.
- **Crystal planets** fling you at a planet up to 13 m ahead when you land on them.
- **Jet:** tap **⚡ JET**, then swipe the way you want to go (or hold it and swipe). The
  fuel-burning jet stream always starts at your ship, wherever on the screen the swipe is,
  and carries you across the deep void to another cluster. It is the only ink that costs fuel.
  - **Cost:** one jet takes 50 fuel, half of the first tank, however long the swipe (less with
    the Jet Thruster, down to 22). The fuel bar is marked into jumps. A new game or match
    starts with an empty tank.
  - **Refuelling:** half of a cluster's orbs fill an empty first tank. An orb gives 2 to 5,
    so clusters with very few orbs give less in all and rich ones more. A collected orb grows
    back after 5 minutes (time away from the game counts).
  When the jet is the way on (your cluster is captured, or you are out at its edge) the
  button wakes: it throbs with a GO! badge (NEED FUEL when it is too low), and a dotted
  arrow points from the ship to the nearest cluster not yet yours. Until the first jet
  crossing, and again after 20 s waiting with it wanted, a coach shows the two steps
  (`scripts/jet_coach.gd`).

## Planet effects
Some planets do something to your ship. Each one wears an animated aura in its effect's
colour, and the planet itself moves with it. The first time you meet an effect in a session,
a callout says what it does.

| Effect | Aura | What it does |
| --- | --- | --- |
| Bounce (crystal planets) | violet pulse leaping off the rim; the planet springs | flings you at a planet up to 13 m ahead |
| Heavy (crimson dwarfs) | red rings sinking in; the planet throbs | strong pull, and its heat burns the hull while you stand on it |
| Repair | green crosses drifting out | mends the hull, 8 per second, while you rest on it |
| Charge | crackling cyan arcs; spins fast | refills jet fuel, 8% per second, while you rest on it |
| Teleport | a turning portal spiral; twins share a colour | touching it sends you to its twin in the same cluster. You arrive just above the twin, which claims it, and resting there does not send you back. Hop off and land again to go back |
| Magnet | field lines drawn in, red and blue | pulls in orbs and relics within 12 m while you rest on it |
| Shield | a hexagon shell with a light sweeping round | landing gives 8 s of protection: meteors, mines and defense comets do nothing (a gold bubble, blinking at the end) |
| Sticky | wobbling goo with drips | you crawl slowly, and the first 2 taps only pull you loose |
| Reverse gravity | orange rings pushed outward | pushes you away; touching it claims it but springs you off, so you can't rest on it. Aimed hops at it fly straight and harder, so they still reach it |
| Unstable star (trap, one per cluster) | a warm rim with drifting embers; it flares and breathes faster as it heats, white-hot at the end | circle it 3 times and it goes supernova: every planet, the beacon and the capture of its cluster go back to nobody (0%) |

### The trap planet
Every cluster has one unstable star, one of its bigger planets (never its first, never a
moving one, and one with no other effect; in the rare cluster where every planet has one, its
biggest that is not a teleport twin). It is marked: "⚠ UNSTABLE STAR" floats over it (then
"⚠ 1/3 LAPS", "⚠ 2/3 — LAST LAP!", "SPENT" while it rests), a red halo pulses round it,
faster as it heats, and the first time you come near one a callout says what it does. A lap round it counts as circling it: running on
it, orbiting or flying round it within its gravity reach, or drawing a loop round it.
After the first loop it flares (a callout says 2 more loops to go), after the second it
turns white-hot (one more and it blows), and the third sets off a supernova: a blast that
throws nearby ships clear and resets the whole cluster to nobody's. Running on it takes about
2 s a lap, so a ship that lands on it has a few seconds to hop off. A trap left alone cools a
stage every 20 s, and after a supernova it rests (a grey ember) for 40 s. In a match the
server keeps the count, so everyone sees the same star: circling a rival's trap wipes their
cluster, and the cluster's owner is warned wherever they are. Tuning is in `PlanetEffects`
(`TRAP_*`); the pick is `UniverseGenerator._assign_trap_planets`, from its own random
stream, so it moves nothing else. AI pilots never circle it (they fly straight and land still).
A phone from before traps can still play a match but never hears of a supernova, so it
shows the old owners of a wiped cluster until its planets are claimed again.

About a quarter of ordinary planets get one of the last six (a cluster's first planet never
does), and about half the clusters with 8 or more planets get a teleport pair, on the same
side of any rift. Nothing by a rift edge can carry you or a relic across it. Effects are
rolled from their own random stream (`UniverseGenerator._assign_planet_effects`), so
universes and saves from before effects keep exactly the same layout; old phones in a match
simply don't see them. AI pilots ignore effects. Values live in `PlanetEffects`, the aura
in `shaders/planet_effect.gdshader`.

## Drawing
| Shape | What it does |
|---|---|
| **Open stroke** | A gold path the ship follows (see below). It is free inside clusters and fades after about 3 s. It lifts you out of a planet's pull, bridges rifts, reaches open-space orbs and blocks meteors. |
| **Loop around a mine** | Harvests the mine: +8 fuel, and the mine stays gone for 90 s. |
| **Loop around anything else** | A violet vortex. It pulls you in, even off the ground, and holds you in a tight orbit. **Tap to let go:** you are flung out at speed in the direction you are moving, so the timing of the tap aims the throw. If you don't tap, the vortex flings you when it fades. It also catches meteors (+6 fuel). |
| **Loop around a beacon** | Awakens it, the same as touching it. |

**Gold paths are channels, not rails.** Zoomed out, a fingertip is a metre or two wide, so the
ship does not have to land on the line:
- **It is caught** whenever it is within about 2.3 m of a path (more when zoomed out), or when a
  path *starts* within about 3.4 m of it. So start a stroke on or beside the ship and drag
  where you want it to go.
- **A stroke started on the ship is aimed at it.** The ship keeps running while the finger
  draws, so a stroke that began within 4.5 m of it catches it from up to 12 m away (more when
  zoomed out), once, and until a second after the finger lifts (`CHANNEL_AIM_*`).
- **Crossing your own trail catches you again.** Once the ship leaves a path (its end, a
  hop, a landing), that path leaves it alone only until the ship has been clear of it,
  more than 1.6× the catch distance, for 0.15 s (`CHANNEL_REARM_*`); after that, crossing
  it again rides it, the way it was drawn.
- **A line on the far side of a planet waits for the ship.** The one behind the planet does not
  pull the ship through the ground; it takes the ship when the ship runs into it, for as long as
  it is drawn. A line that ends in the planet the ship stands on has nothing to ride.
- **A slingshot ring on the way** speeds the ship up along the line; it does not throw it off.
- **It steers** toward a point 1.7 m ahead on the line, so it settles onto the line from
  wherever it was caught and a shaky finger comes out smooth. It always runs the way the
  line was drawn.
- **The planet still pulls a little while you are in a path.** A line drawn straight up still
  lifts the ship off, only slower (about 11 m/s against 14.5); falling toward a planet speeds it
  up (about 18). Across the line the ship sags toward the planet, about half a metre (0.8 by the
  heaviest). Tuning: `INK_GRAVITY_*` in `AstronautController`.
- **While your finger is still down**, the ship chases the fingertip and waits just behind it:
  you can lead it around by hand.
- **At the far end** it is flung on along the last stretch at about 15.5 m/s, and the planet
  it left pulls only weakly for a moment, so the throw isn't swallowed straight back.
- **A path drawn into a planet** lands the ship there. A tap while riding hops out of it.

## Capturing clusters
- **The goal is to capture clusters.** A cluster is yours once you have touched every one of its
  planets and awakened its beacon.
- **Planets:** a planet's gravity ring is grey until you touch it (land on it or bounce off it),
  then turns your colour. Passing through its gravity is not enough. Until someone owns it,
  the planet itself is grey glass: see-through, with a bright rim and only a trace of its
  painting, its rings and crystals faded to a ghost (`planet_ghost.gdshader`; owned
  planets go back to the opaque `planet_surface.gdshader`). A claim fills it with colour
  over about a second, so what you hold (or a rival holds) stands out from what is still
  free, even for planets whose painting is pale already.
- **The last few:** once five or fewer planets of a cluster are not yours, each gets a
  pulsing white halo and a white ▼ above it (▲ under an unstable star) that stays the same
  size at any zoom, so they can be found from far out.
- **The cluster ring:** a ring round each cluster, just outside its gravity rings, has one
  segment for the beacon (at the top) and one per planet. Segments light up as you claim them.
  Once the cluster is captured, the ring closes and glows. A cluster another player holds
  (in a match) has its whole ring glowing in their colour, with your own takeover progress
  lit on it in yours.
- **Star map:** the corner radar is centred on your ship and scrolls with it (340 m across,
  wrapping round the universe). Tap it for the whole universe, which opens centred on your
  ship: drag to move it (it wraps round, like the universe), pinch or use − / + to zoom up to
  ×4 (the mouse wheel on a desktop), and ● ME to come back. Both views show:
  - each planet as a dot in its owner's colour, and round each cluster a ring split by who
    owns how many planets; a captured cluster is filled with its owner's colour
  - the beacon at the centre: hollow while dark, filled in its holder's colour once lit
  - a count under each cluster: your planets out of the total ("12/20"), or "★ n/N" in the
    owner's colour once captured
  - the camera's real view rectangle
  - in a match, rival ships (with names on the full map; arrows on the radar's edge when out of range)
- **Waypoints:** on the full map, tap a cluster to set a waypoint (tap it again to clear it).
  A dashed line on the map and a pill at the screen edge point to it with the distance; it
  clears when you arrive. Tapping a gold awakened cluster warps there instead, when you can
  warp; from anywhere else it sets a waypoint.
- **Reward:** each capture pays 1 relic (✦).
- **Owners:** planets, beacons and clusters store an owner (`Factions`: up to 10 per
  universe, each with its own colour; solo play is always owner 0). A cluster belongs to
  whoever holds its beacon and all of its planets (`UniverseManager.CAPTURE_PLANET_SHARE`).
  In a match the beacon plus 60% of the planets, both held by the same player, capture it.
- **Finding the beacon:** a beacon nobody holds wears a pulsing halo, a "★ BEACON" label and
  a pale beam (a rival's says "TAKE IT!"); all of it grows as you zoom out. While you are in a
  cluster whose beacon is not yours, a pill at the screen edge points to it with the distance,
  and pulses "★ AWAKEN THE BEACON" once you have enough planets. A lit beacon keeps a beam in
  its owner's colour.
- **Capture animation:** the planets ring out one by one from the centre, the light runs
  round the capture ring, which then flashes and closes, and a wave sweeps out over the
  cluster. Your own captures also get a big banner.

## Playing with friends
- **Matches, not a shared save.** One player taps *Play with friends → Start a new game* and
  gets a 4-letter code made of two spoken syllables (*BALO*, *MIKU*), easy to say across the
  room; rude-sounding ones are left out. Others type it in to join. The host picks the
  settings and starts. Everyone gets the same new universe, each starting in a different
  cluster, as far apart as possible.
- **Match settings** (host only; the others see a summary line). A new game starts with what
  this player last chose on this device (`user://player.cfg`); the first time with MOST
  PLANETS, SMALL, 10 minutes, late join, powers, 10 pilots and NORMAL AI pilots:
  - *Goal:* MOST CLUSTERS when the clock runs out, FIRST TO N clusters (3, 5 or 8; tap the
    button again to change N; the clock still ends it), or MOST PLANETS when the clock runs
    out. Ties go to the other count. Holding every cluster ends any match.
  - *Universe:* MICRO (2 clusters on a 300 m torus: everyone crowds into the same two, for a
    chaotic match), SMALL (about 10 clusters on a 640 m torus), MEDIUM (20–28 on 980 m, the
    solo universe) or LARGE (30–36 on 1150 m). The space grows with the count, so the gaps
    between clusters stay about the same. Rooms of different sizes share one server: it
    switches to a room's size (`MatchServer._use_room`) before it works on that room.
    When there are more pilots than clusters, starts fill the clusters evenly. In MICRO,
    FIRST TO N is at most 2, and the backdrop shows 3 of its landmarks, not all 12.
    MICRO is size id 3 (added after the others); phones before it read 3 as LARGE, so a
    phone says what it understands (`_xs_caps`, level 2) before its hello, and the server
    keeps older phones out of MICRO rooms ("UPDATE HOPERNOVA TO JOIN THIS GAME") and
    refuses MICRO while one is in the lobby.
  - *Match:* 5, 10 or 15 minutes, on the same row as *Late join*.
  - *Late join:* on, people can join a match that is running and start in a free cluster;
    off, they are told the game has started. Phones that dropped out always get back in.
  - *Powers:* on or off; see *Powers* below. They need every phone in the room to know them
    (`_xs_caps`, level 4): with an older one in the lobby they stay off, and the lobby says so;
    an older phone can't join a running match that has them.
  - *Pilots:* 2–10 ships in the match, people and AI together. It caps the people in the
    room, and the AI pilots take the spots left free when the match starts.
  - Phones send the settings as a dictionary (`_xs_settings`, `_xs_start`). Phones from
    before these settings still send an AI count (`_sv_settings`, `_sv_start`): their rooms
    get that many AI pilots, no cap on people, and the default goal and size.
- **Open games.** If the server offers them (`open_games`, off at first), the host can choose
  OPEN TO EVERYONE instead of FRIENDS ONLY, before starting the game or at any time in it.
  Every game starts with FRIENDS ONLY, and a new host starts with it again. Only where the server
  says so (`usual_open`, for a home network) the screen starts with OPEN TO EVERYONE, and an open
  game stays open when its host leaves. Open games are
  listed on PLAY WITH FRIENDS, with JOIN, and in the server's `live.json` for the website:
  code, goal, universe, people and time left, never names. Those waiting to start come first. A
  game is not listed while it is full, in its last minute, without late join, or while its host
  is away. Closing it takes it off the list; who already saw the code can still use it. Phones
  before this (`_xs_caps` under 6) can't open a game, but can join one with its code.
- **Removing a player.** The host can send somebody away: ✕ on their card in the lobby, or
  PEOPLE under the scores in a match, then REMOVE twice. That phone can't come back to this
  game. In a match an AI pilot takes over the ship and planets, and so it does for somebody who
  leaves an open game, so the seat is free for the next one.
- **The numbers below** (prices, times, sizes, fuel, AI pilots, what a new game starts with) are
  the usual ones. The server can have others: [MATCH_TUNING.md](MATCH_TUNING.md).
- **Powers** (`scripts/net/match_powers.gd`; the server decides everything):
  - *Relics are shared:* the first ship to touch one has it. 2 minutes after it is banked it
    is back, at a new spot in the same cluster. If the ship that carries it breaks, it is
    back where it was at once. A crowded universe gets extra ones (1.5 per pilot at least).
  - *Banked relics pay* for powers as well as for upgrades. The relic counter opens the power
    buttons, with the upgrades one tap further. The match goes on meanwhile.
  - *Colour wave* (1 relic): the 4 nearest free planets become yours.
  - *Nova* (3 relics): everyone is warned for 3 seconds, then the 10 nearest planets within
    32 m become yours, rivals' too. A planet whose owner defends it is spared.
  - *Wide guard* (2): for 45 seconds you defend every planet of yours within 25 m of your ship,
    not just the one you are on. The ring goes with the ship, the covered planets wear a
    shield that everyone sees, and both blink for the last 5 seconds.
  - *Map jump* (2): opens the star map; a tap on any cluster lands you on a calm planet at its
    near edge. A cluster you could warp to for free is a free warp instead.
  - *Clear out* (5): throws every rival out of the cluster you are in and shuts it to them for
    15 seconds. They can't fly back in, nor take its planets, beacon or relics.
  - *Conquest* (10, once a match for each pilot): after 10 seconds every planet and the beacon
    of the cluster are yours, defended or not. Everyone is told, and the map shows where. It
    stops if you leave the cluster or a rival touches the beacon (comes within 7 m); then 5
    relics come back, but the one conquest is used. (A server can allow more: `conquest_once`.)
  - A power that can't be used is dim: its price shows what you have of it ("✦ 1/3") or the
    seconds left, and a tap on it says what to do.
  - 8 seconds between two powers of one pilot. AI pilots use them too, EASY ones rarely.
- **AI pilots:** the host's pilots number sets how many, and the host also sets how good
  they are (EASY, NORMAL, HARD). When the match starts they take the free spots, never more
  than 10 ships in all.
  They are marked *· AI* in the lobby, on the scores, on their ships and in the results, and
  are never shown as away. They stay in the room for the rematch with the same names and
  colours; a friend who joins a full lobby takes an AI pilot's place. They run on the server
  (`scripts/net/match_bot.gd`) and play by the phones' rules: they fly to a planet and land on
  it to claim it, circle a beacon to wake it, and the referee checks every claim against
  where they are. Each picks the cluster quickest to capture (travel, planets still needed,
  beacon, rivals already there), spreads out from the other AI pilots, and gives up for a
  minute on a cluster someone keeps taking back. A rival's captured cluster counts as dearer
  (its defences, and the rival's planets to take); HARD pilots go for those readily, EASY
  ones hardly ever. Over 10 minutes a NORMAL pilot takes a
  planet every 8–9 seconds; EASY is slower still and hardly ever takes your planets. AI pilots stay off the all-time
  leaderboard, but they count as rivals for a win. A match ends when every person has
  pressed LEAVE, even if AI pilots are still in it.
  A person who joins a running match takes over the AI pilot with the fewest planets
  (its slot, colour, planets and clusters); with no AI pilot left, they get a free slot.
- **Two tabs, one seat:** two tabs of one browser are the same player. The tab that joined last
  flies the ship; the other goes back to the menu (*YOU ARE PLAYING IN ANOTHER TAB*). A game says
  which running copy it is before each hello (`_ze_run`), and the server refuses an automatic
  return from another copy (`_zf_elsewhere`, games at caps 7); pressing join there moves the seat.
- **Ship to ship:**
  - *Defend by presence:* a planet whose owner's ship (person or AI) is inside its pull
    cannot be taken. The server refuses the claim and tells the claimer who is defending it
    (`_xu_defended`, *DEFENDED BY …*). Phones draw a bubble in the owner's colour round such
    planets. AI pilots leave defended planets alone.
  - *Bump:* touching a rival's ship knocks yours away, carrying a little of its speed (and
    lifts you off a planet). Each phone moves only its own ship, so both bounce apart with
    no message sent. AI ships, flown by the server, don't bounce.
  - *Slipstream:* flying close behind a fast rival (1–9 m back, going the same way) pulls you
    along and raises your top speed from 22 to up to 25.5 m/s.
  - *Wells pull rivals:* a vortex you draw is sent to the other phones (`_xv_well` up,
    `_xw_well` down, at most one every 0.4 s, near your ship, size and life clamped) and
    pulls their ships too. It is drawn in your colour there and catches none of their meteors
    or beacons.
  - Phones say what they understand with `_xs_caps` after joining; the server sends the new
    messages only to phones that can take them, so older phones keep working.
- **Capturing:** holding a cluster's beacon and 60% of its planets captures it. Beacons
  also refuel, repair and open warps. The cluster then stays yours, even if you lose some
  planets or the beacon, until another player holds its beacon and 60% of its planets at
  once: that takes it over (you get a *CLUSTER LOST* banner).
- **Winning:** most clusters captured when the clock runs out; ties go to the most planets.
  The match also ends early if one player holds every cluster.
- **Leaderboard:** the server keeps an all-time table (clusters, planets, wins, matches per
  pilot) in a JSON file (`--data=`). It is reachable from the friends menu and the results
  screen. A win needs at least one rival. Phones only ever see names and numbers.
- **Taking things:** landing on a rival's planet takes it, and touching (or circling) a
  rival's beacon takes the beacon, in captured clusters too.
- **Cluster defences:** a captured cluster defends itself. While you are inside someone
  else's, its beacon fires a comet at you in the owner's colour about every 4 seconds
  (after a short grace on arrival, only within 40 m of the beacon, at most 3 in flight).
  A comet leaves at an angle, homes on you for 1.6 s, then flies straight; a hit knocks you
  back and costs 10 hull. Matter ink shatters it and a violet well swallows it, like any
  meteor. The owner is never fired at, and nobody's or your own cluster fires nothing.
  Comets are drawn and judged on each phone (`DefenseComet`, `ObstacleManager.update_defense`);
  AI pilots, which fly on the server, are not hit but treat rival clusters as slower going.
- **Fair start:** everyone starts without upgrades or relics. Relics found during the match
  can buy upgrades as usual. The solo universe is saved before a match and comes back,
  untouched, afterwards.
- **Your ship and colour:** *Your ship* (on the title screen, in the SHIP upgrades panel
  during solo play, in the friends menu and in the lobby; each button shows your ship in your
  colour) opens the hangar: a turning preview (drag it to turn it), ◀ ▶ through 22 ships and
  10 colour swatches. The hull takes the colour, and so do your planets, beacons and capture
  rings, in solo play as in matches. The choice is kept on the phone. In a game the server
  has the last word on colours: a colour another person already flies stays theirs (you
  keep yours), an AI pilot's is handed over in the lobby, and AI pilots fly a random ship in a
  free colour. Looks can change in the lobby; once a match is running they are fixed,
  except for a phone arriving in it for the first time. Phones from before this change can
  still play; they fly the shuttle in their slot's colour.
- **On screen:** the clock and the scores sit under the top-right buttons (★ clusters,
  ● planets), each pilot with a picture of their ship in their colour (so do the lobby and
  the results). Other players' ships fly in their own ship and colour with their name. Callouts say when
  someone takes your planet or beacon, or captures a cluster.
- **Names:** each install gets its own made-up pilot name once (*Brave Comet*, *Plucky
  Walrus*; about 4,000 combinations), kept until you tap NEW NAME. If two players in a game
  still share one, the later one gets a number (*Plucky Walrus 2*). There is no chat and no account.
- **How it works:** phones fly their own ships, as in solo play. A headless Godot server
  (`scenes/server.tscn`, the same scripts) referees ownership: a claim counts only if the
  phone's reported position is near the planet or beacon. Phones and server talk over a
  WebSocket (`scripts/net/net.gd`, autoload `Net`).
- **Leaving the app:** switching apps, locking the screen or losing signal does not drop you.
  Android freezes a backgrounded game, so the server holds your place instead:
  - The server keeps your slot for 10 minutes, in the lobby as well as in a match. A host who
    steps away (to send the code, say) stays host for a minute before a player who is
    still there takes over.
  - When you come back, the phone resyncs at once (the same room, slot, planets and clock).
    If the link died meanwhile, it rejoins by itself, retrying for up to 9 minutes.
  - The server sends a heartbeat every second; a link that goes quiet for 7 s is replaced.
  - If the match ends while you are away, you get the results when you return.
  - Others see "(AWAY)" next to your score while you are gone.
  - If Android closes the game altogether, typing the same code again within 15 minutes takes
    you back into the same slot. The code box always starts empty (a remembered code was a
    chore to delete on the letter pad).
  - Only LEAVE frees your slot at once.
- **Which one is you:** your ship carries "YOU ▼" and a pulsing ring in your colour (the others
  carry their names), and your score row reads YOU, boxed in your colour, with its place
  (*5. YOU ★0 ●12*).

## Stakes
- **Hull integrity:**
  - **Damage:** mines cost 30, meteors 20, and a rescue from the void 35. The void
    irradiates you more the further you drift from any cluster, and heavy crimson planets
    heat the hull while you sit on them.
  - **Repair:** the hull repairs slowly inside awakened clusters.
  - **Warnings:** below half, cracks creep in at the edges of the screen. Below 30% a soft red
    glow beats there like a heart, faster the less hull is left, and a green arrow points to
    the nearest beacon that can mend it. While something wears the hull away, red light runs
    out of its bar.
- **Breach:** if the hull runs out, the ship bursts into pieces, its light flies to your last
  safe beacon and it comes together again there. Any relics you were carrying drop back where
  you found them.
  - **What it says:** what broke the hull, how many relics were lost, and where you are now.
    If the trip is over 130 m, the map opens and draws it, then zooms in on the beacon until
    it becomes the world around it. The map always marks the place
    you would come back to with a small house.
  - **Time:** two and a half seconds (0.7 more for a trip drawn on the map), in which the ship takes no part. Solo, the world slows
    while the ship breaks and a tap skips ahead. In a match neither happens: the wait is part
    of the penalty.
  - **After it:** a bubble shows the three seconds in which nothing harms the hull.
- **Relics** glow pink, with a slowly turning star of light and a ring that spreads from them
  every few seconds, so they show from a screen away.
- **Relics are carried until banked:**
  - **Banking:** awaken a beacon, or touch one that is already awake, to bank the relics
    you are carrying. That also repairs your hull and sets your respawn point. Awakening
    a beacon also fills half of your fuel tank.
  - **Counter:** ✦ are banked, ✧ are carried. Its heart beats (a swell, a pink glow and
    a spreading ring) while any are on board. Tapping it opens the ship upgrades, where a
    line says how many are on board and that a lit beacon makes them usable.
  - **Spending:** banked relics buy upgrades (Fuel Tank, Jet Thruster, Starlight Brush and
    Aegis Shield, levels 0–5).
- **Warping:** you can only warp between awakened clusters from inside an awakened cluster,
  and a warp does not refill fuel.
  **Hint:** lighting your second beacon says that warp is open, and the clusters you can warp
  to from where you are pulse on the map.
- **Saves:** progress is saved to `user://hopernova_universe.json`, and saves are versioned.
  - **Generator change:** if the generator changes, an old save gets a new universe and
    keeps its relics and upgrades.
  - **Writing:** saves are written to a temporary file first and then swapped in.

## Achievements
- **100 for solo play and 100 for matches**, on two tabs; goals with several steps (I, II, III…) count one per
  step. The list and its numbers are in `scripts/achievements.gd` (`LIST`).
- **Offline:** progress is kept in `user://achievements.json` and never sent anywhere.
- **What counts:** a planet or cluster counts once per universe, starter planets never do,
  and nothing solo counts in a match. The first start with an older save credits what it shows.
- **Where:** the title screen, the trophy button during a game (solo waits behind the page, a
  match goes on) and the pause card.
- **Matches:** each phone counts for itself, from what the server says happened. A win needs a
  rival and something on the board, as on the leaderboard; leaving early ends a run of wins.
  The server tells an owner when its ship stopped a rival (`_xx_guarded`, phones at caps 3).

## Camera
- **Following:** the camera always follows the ship. On planets it stays anchored to
  the planet you are on, so running round a planet doesn't spin the view.
- **Zoom:** pinch to zoom from close-up out to a view of several clusters (11.5–95 m). The
  zoom you pick is kept, also between sessions and across new universes.
  - **⊖ ZOOM OUT / ⊕ ZOOM IN** jumps between the normal view and a wide one (about 3×).
  - **Zoomed out, the game adapts:** a white ring marks the ship and the ship is drawn up to
    1.8× larger; paths are drawn wider and catch the ship from further away; taps are judged
    relative to the screen, so a slightly sloppy tap still hops; meteors start just off-screen
    instead of appearing in view. Only the pictures grow: collisions stay the same.

## The ship
There are 22 to choose from (`scripts/ship_catalog.gd`, models in `assets/models/ships/`,
pictures for menus in `assets/textures/ships/`), each tinted with the pilot's colour and
drawn at 1.75× the collider's scale so it reads at the default zoom (tall hulls are lifted
so they don't sink into the ground). It shows what is happening to it:
- **Engine flame and trail** change colour: cyan in normal flight, gold in a path, violet in a
  vortex, white-hot on a jet crossing. Hops, bounces and flings make the engine flare.
- **Skimming** a planet kicks up dust in that planet's colour; **riding a path** throws gold sparks.
- **Landing** squashes the ship and leaves a ring of dust.
- **In a vortex** the ship barrel-rolls until it is flung out.
- **On a crimson planet** the hull glows with heat. A hit flashes it red.
- **Below 30% hull** a red alarm light blinks and the ship trails smoke.

---

## The screen
- **Compact or full:** the HUD starts compact, to leave the play area clear. MORE (under the
  guidance lines) shows everything, LESS goes back; the choice is kept (`user://hud.cfg`).
  Compact keeps the guidance and capture lines, makes the buttons symbols (✦ relics, ⊖/⊕ zoom,
  ♪ sound), the fuel and hull panel two thin bars, JET smaller and the minimap a little
  smaller, and in a match lists the top three and you.
- **Text size:** every 2D text size goes through `HUDController.font_px`, which scales it by
  `TEXT_SCALE` (1.5). Headings grow only up to 60 px, and a bigger one keeps its size.
- **Layout:** the screen is laid out for 1280 × 720 logical pixels, the narrowest it gets
  (16:9); wider phones only add room at the sides.
  - **Top left:** the minimap, and beside it the cluster, biome, progress, the guidance line
    (beacon or nearest cluster) and the capture line.
  - **Top right:** the SHIP, ZOOM and SFX buttons; in a match the clock and scores below them.
  - **Bottom:** JET on the left, the fuel and hull panel in the middle, with the hop hint
    and the warp-rescue button above it.
  - **Edge pointers** (beacon, waypoint, the ship when it is off-screen) keep clear of the
    top and bottom bands.

## Languages
The game speaks 12 languages: English, Arabic, Chinese (simplified), French, German, Hindi,
Japanese, Korean, Portuguese, Romanian, Spanish and Ukrainian. The first start picks the
device's language (`OS.get_locale_language()`, English when it is not one of them); the globe
button on the title card opens a picker, and the choice is kept in `user://hud.cfg`. Arabic
lays the screens out right to left. Pilot names, room codes and generated cluster names
stay as they are in every language.

- **English is the key.** `i18n/<code>.json` maps each English text to its translation, and
  `I18n` (`scripts/i18n.gd`) loads them into Godot's `TranslationServer`. A Control whose text
  is a key translates itself and switches live; `I18n.k("…")` only marks such a text for the
  key list. Text built at run time goes through `I18n.t("…")`, and formatted text keeps its
  `%` placeholders in the English order (GDScript's `%` has no positional arguments).
  Constant tables whose entries are shown on screen carry a `# i18n` comment on each line.
- **Whole phrases only.** Never translate a fragment and glue it to another: a plural or a
  joined sentence is rewritten as one key (`RELICS BANKED: %d`), or as whole phrases joined
  by `  •  `.
- **Server messages** arrive in English and are translated on the client (`I18n.server`).
- **Check:** `python3 tools/i18n.py check` lists every key in the code and reports any
  missing or extra key, and any translation whose placeholders or line breaks differ.
  `python3 tools/i18n.py keys` prints the key list.
- **Fonts:** Arabic, Devanagari, Chinese, Japanese and Korean come from Noto subsets in
  `assets/fonts/` (SIL Open Font License, `OFL-Noto.txt`) cut to the characters the
  translations use, with the same line metrics as the symbol fonts. After changing a
  translation, cut them again from the full Noto fonts:
  `uv run --no-project --with fonttools python tools/i18n.py fonts <dir-with-the-noto-ttfs>`
  (NotoSansArabic-SemiBold, NotoSansDevanagari-SemiBold, NotoSansSC/JP/KR variable). A

## Controls

| Action | Android (touch) | Desktop and browser (mouse / keyboard) |
|---|---|---|
| Hop (or let go of a vortex) | Tap anywhere | Click, or `Space` |
| Draw a path / loop | Drag | Left-click and drag |
| Jet | Tap **⚡ JET**, then swipe the way to go (holding it and swiping works too) | Hold `Shift` and drag, or right-click / `2` to arm |
| Zoom | Pinch, or **⊖ ZOOM OUT / ⊕ ZOOM IN** | Mouse wheel, `+` / `-`, `Z` or `C` to toggle |
| Star map, waypoint and warp | Tap the minimap; drag / pinch to look round; tap a cluster | Click the minimap; drag / wheel; click a cluster |
| Upgrades | **SHIP** | Click **SHIP** |
