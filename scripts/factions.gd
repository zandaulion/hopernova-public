class_name Factions
extends RefCounted

## Who owns what. Planets, beacons and clusters store an owner id: NONE, or 0..MAX-1.
## Solo play is always owner PLAYER (0). In a match every player gets a slot from the
## server, and `me` is this phone's slot; code that means "this player" uses `me`.

const NONE := -1
const PLAYER := 0
const MAX := 10

static var me: int = PLAYER

## Unclaimed rings: a quiet grey, so claimed ones stand out.
const UNCLAIMED_COLOR := Color(0.5, 0.54, 0.62)

const COLORS: Array[Color] = [
	Color(1.0, 0.8, 0.34),   # 0 gold (the solo player)
	Color(1.0, 0.34, 0.3),   # 1 red
	Color(0.32, 0.92, 1.0),  # 2 cyan
	Color(0.56, 1.0, 0.42),  # 3 green
	Color(0.86, 0.46, 1.0),  # 4 violet
	Color(1.0, 0.55, 0.2),   # 5 orange
	Color(1.0, 0.45, 0.78),  # 6 pink
	Color(0.4, 0.55, 1.0),   # 7 blue
	Color(0.92, 0.95, 1.0),  # 8 white
	Color(0.3, 1.0, 0.75),   # 9 teal
]


## Each slot's chosen colour (an index into COLORS). Slots not in here use their own number,
## as before players could choose. Solo play maps PLAYER to the pilot's colour; a match maps
## every slot from the server's player list.
static var _slot_color: Dictionary = {}


static func color_index(owner: int) -> int:
	var c := int(_slot_color.get(owner, owner))
	return c if c >= 0 and c < COLORS.size() else posmod(owner, COLORS.size())


static func color_of(owner: int) -> Color:
	if owner < 0 or owner >= MAX:
		return UNCLAIMED_COLOR
	return COLORS[color_index(owner)]


## Solo play: the pilot's own colour on slot PLAYER.
static func use_solo_color(index: int) -> void:
	_slot_color = {PLAYER: index}


## A match: [{slot, color}] from the server. Players from an older server have no colour
## and keep their slot's.
static func use_player_colors(players: Array) -> void:
	_slot_color = {}
	for p in players:
		if (p as Dictionary).has("color"):
			_slot_color[int(p["slot"])] = int(p["color"])


const NAMES: Array[String] = ["GOLD", "RED", "CYAN", "GREEN", "VIOLET", "ORANGE", "PINK", "BLUE", "WHITE", "TEAL"]  # i18n


static func name_of(owner: int) -> String:
	if owner < 0 or owner >= MAX:
		return I18n.t("NOBODY")
	return I18n.t(NAMES[color_index(owner)])
