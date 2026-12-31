class_name PlanetEffects
extends RefCounted

## What a planet does to a ship on it, besides holding it with gravity. Every planet has at
## most one effect. BOUNCE and HEAVY belong to the crystal and crimson planet types; the rest
## are rolled onto ordinary planets by UniverseGenerator._assign_planet_effects, from their
## own random stream, so adding effects never moves a planet of an existing universe.

enum Effect {
	NONE,
	BOUNCE,    # crystal worlds: fling you on to the next planet
	HEAVY,     # crimson dwarfs: double gravity, and their heat burns the hull
	REPAIR,    # resting on it mends the hull
	CHARGE,    # resting on it refills jet fuel
	TELEPORT,  # touching it sends you to its twin in the same cluster
	MAGNET,    # resting on it pulls in orbs and relics from round about
	SHIELD,    # landing on it shields you from the next hits for a while
	STICKY,    # goo: it takes a few taps to pull free
	REPEL,     # reverse gravity: it pushes you away, and you bounce off its surface
	TRAP,      # an unstable star: circle it three times and it goes supernova
}

const REPAIR_RATE := 8.0      # hull per second while resting on a repair planet
const CHARGE_RATE := 8.0      # jet fuel (%) per second while resting on a charge planet
const MAGNET_RADIUS := 12.0   # metres round the ship that orbs and relics come from
const SHIELD_TIME := 8.0      # seconds of shield after landing on a shield planet
const STICKY_TAPS := 2        # taps that only pull you loose before a hop works
const REPEL_PUSH := 0.4        # share of the planet's gravity, pushing outward
const TELEPORT_COOLDOWN := 3.0

## The trap planet, one per cluster (UniverseGenerator._assign_trap_planets). Each time a
## ship goes all the way round it (running on it, flying round it, or with a loop drawn round
## it) it heats up a stage; the third time it goes supernova and the cluster is nobody's
## again: every planet, the beacon and the capture. The heat drains away a stage at a time
## if it is left alone, and after a supernova it rests a while before it can blow again.
## In a match the server keeps the count (MatchServer.on_trap_loop), the same for everyone.
const TRAP_LOOPS := 3
const TRAP_COOL_S := 20.0      # seconds left alone before it cools by one stage
const TRAP_REST_S := 40.0      # seconds after a supernova before it can heat up again
const TRAP_MIN_LOOP_S := 0.8   # two loops by one pilot count at least this far apart
const TRAP_REACH := 1.5        # metres beyond its gravity range where circling still counts
const TRAP_RESTING := -1       # the charge while it rests after a supernova
const TRAP_BLAST_PUSH := 22.0  # knockback (m/s) for a ship caught in the blast

## Each effect's colour (the overlay, the callouts, the map).
const COLORS := {
	Effect.BOUNCE: Color(0.9, 0.45, 1.0),
	Effect.HEAVY: Color(1.0, 0.3, 0.22),
	Effect.REPAIR: Color(0.35, 1.0, 0.5),
	Effect.CHARGE: Color(0.35, 0.9, 1.0),
	Effect.TELEPORT: Color(0.75, 0.5, 1.0),
	Effect.MAGNET: Color(0.4, 0.6, 1.0),
	Effect.SHIELD: Color(1.0, 0.85, 0.35),
	Effect.STICKY: Color(0.7, 1.0, 0.25),
	Effect.REPEL: Color(1.0, 0.62, 0.3),
	Effect.TRAP: Color(1.0, 0.55, 0.18),
}

## The trap's colour at each stage of heat: smouldering, hot, white-hot.
const TRAP_STAGE_COLORS: Array[Color] = [
	Color(1.0, 0.55, 0.18),
	Color(1.0, 0.32, 0.12),
	Color(1.0, 0.92, 0.8),
]

## Teleport twins share a colour, so a pair can be told from the next one.
const TWIN_COLORS: Array[Color] = [
	Color(0.75, 0.5, 1.0),
	Color(0.3, 1.0, 0.85),
	Color(1.0, 0.5, 0.75),
	Color(1.0, 0.95, 0.45),
]

## The first time you meet each effect in a run, a callout explains it.
const NAMES := {
	Effect.BOUNCE: "BOUNCE PLANET — IT FLINGS YOU ON",  # i18n
	Effect.HEAVY: "HEAVY PLANET — STRONG PULL, AND IT BURNS",  # i18n
	Effect.REPAIR: "REPAIR PLANET — REST ON IT TO MEND YOUR HULL",  # i18n
	Effect.CHARGE: "CHARGE PLANET — REST ON IT TO REFILL JET FUEL",  # i18n
	Effect.TELEPORT: "TELEPORT PLANET — TOUCH IT TO JUMP TO ITS TWIN",  # i18n
	Effect.MAGNET: "MAGNET PLANET — REST ON IT TO PULL IN ORBS & RELICS",  # i18n
	Effect.SHIELD: "SHIELD PLANET — LANDING SHIELDS YOU FOR 8 s",  # i18n
	Effect.STICKY: "STICKY PLANET — TAP A FEW TIMES TO PULL FREE",  # i18n
	Effect.REPEL: "REVERSE GRAVITY — IT PUSHES YOU AWAY",  # i18n
	Effect.TRAP: "UNSTABLE STAR — CIRCLE IT 3 TIMES AND IT GOES SUPERNOVA",  # i18n
}

## Rolled onto an ordinary planet: [effect, weight].
const ROLL := [
	[Effect.REPAIR, 20],
	[Effect.CHARGE, 20],
	[Effect.MAGNET, 14],
	[Effect.SHIELD, 14],
	[Effect.STICKY, 14],
	[Effect.REPEL, 12],
]
const ROLL_CHANCE := 0.24      # share of ordinary planets that get one
const TWIN_CHANCE := 0.55      # chance a cluster of 8+ planets gets a teleport pair
const TWIN_MIN_DIST := 14.0
const TWIN_MAX_DIST := 50.0


static func color_of(effect: int, twin_index: int = 0) -> Color:
	if effect == Effect.TRAP:
		return TRAP_STAGE_COLORS[0]
	if effect == Effect.TELEPORT:
		return TWIN_COLORS[posmod(twin_index, TWIN_COLORS.size())]
	return COLORS.get(effect, Color.WHITE)


static func trap_color(charge: int) -> Color:
	if charge < 0:
		return Color(0.45, 0.42, 0.5)
	return TRAP_STAGE_COLORS[clampi(charge, 0, TRAP_STAGE_COLORS.size() - 1)]


## How far from a trap planet's centre circling it counts.
static func trap_reach(planet: Dictionary) -> float:
	return float(planet["radius"]) + float(planet["gravity_range"]) + TRAP_REACH


static func pick(roll: float) -> int:
	var total := 0
	for e in ROLL:
		total += int(e[1])
	var x := roll * float(total)
	for e in ROLL:
		x -= float(e[1])
		if x < 0.0:
			return int(e[0])
	return int(ROLL[ROLL.size() - 1][0])
