class_name Achievements
extends Node

## The achievements: what they are (LIST), how far the player is, and what is earned.
## Everything stays on the device, in its own file, so a new universe never erases it.
## AchievementTracker (solo) and MatchAchievementTracker (matches) turn game events into add / raise_to / unlock calls; the HUD shows
## `earned` as a pop-up and AchievementsScreen lists them.
##
## A goal with steps is one row here and one achievement per step ("Planet Hopper III").
## Ids are saved: never rename or reuse one. Goals with a number are written "what: %d", so no
## language has to bend a plural round it.

signal earned(id: String, step: int)

enum Rim { NONE, BRONZE, SILVER, GOLD }
enum Icon { PLANET, CLUSTER, EFFECT, PLACE, FLY, DRAW, RELIC, UPGRADE, SURVIVE, SECRET, TROPHY, ROBOT, PEOPLE }

const PATH := "user://achievements.json"
const TMP_PATH := "user://achievements.json.tmp"
const FILE_VERSION := 1

## Group -> [title, icon], in the order the screen shows them.
const GROUPS := {
	"planets": ["Planets, clusters and universes", Icon.PLANET],  # i18n
	"effects": ["Planet effects", Icon.EFFECT],  # i18n
	"places": ["Places to capture", Icon.PLACE],  # i18n
	"flying": ["Flying", Icon.FLY],  # i18n
	"drawing": ["Drawing", Icon.DRAW],  # i18n
	"relics": ["Relics and comets", Icon.RELIC],  # i18n
	"upgrades": ["Upgrades", Icon.UPGRADE],  # i18n
	"survival": ["Survival", Icon.SURVIVE],  # i18n
	"secret": ["Secret", Icon.SECRET],  # i18n
	"m_play": ["Playing and winning", Icon.TROPHY],  # i18n
	"m_ai": ["Beating AI pilots", Icon.ROBOT],  # i18n
	"m_goals": ["Winning each goal", Icon.TROPHY],  # i18n
	"m_kinds": ["Winning every kind of match", Icon.CLUSTER],  # i18n
	"m_planets": ["Planets in matches", Icon.PLANET],  # i18n
	"m_clusters": ["Clusters and beacons", Icon.PLACE],  # i18n
	"m_defend": ["Defending", Icon.SURVIVE],  # i18n
	"m_novas": ["Supernovas", Icon.EFFECT],  # i18n
	"m_ships": ["Ship to ship", Icon.FLY],  # i18n
	"m_feats": ["Match feats", Icon.TROPHY],  # i18n
	"m_people": ["Playing with people", Icon.PEOPLE],  # i18n
}

## [id, group, name, goal, steps (empty: once), rim of a goal without steps]
const LIST: Array = [
	["s_planets", "planets", "Planet Hopper", "New planets touched: %d", [10, 50, 100, 250, 500, 1000, 2500, 5000], Rim.NONE],  # i18n
	["s_clusters", "planets", "Cluster Keeper", "Clusters captured: %d", [1, 3, 5, 10, 25, 50, 100], Rim.NONE],  # i18n
	["s_uni_share", "planets", "Star Mapper", "Share of one universe captured: %d%%", [25, 50, 75, 100], Rim.NONE],  # i18n
	["s_universes", "planets", "Universe Builder", "Whole universes captured: %d", [2, 3, 5], Rim.NONE],  # i18n
	["s_fx_bounce", "effects", "Crystal Kick", "Bounce off a crystal planet", [], Rim.BRONZE],  # i18n
	["s_fx_heavy", "effects", "Hot Feet", "Escape a crimson dwarf", [], Rim.BRONZE],  # i18n
	["s_fx_repair", "effects", "Pit Stop", "Mend 50 hull in one stay on a repair planet", [], Rim.BRONZE],  # i18n
	["s_fx_charge", "effects", "Full Charge", "Fill your fuel to the top on a charge planet", [], Rim.BRONZE],  # i18n
	["s_fx_teleport", "effects", "Through the Portal", "Teleport to a twin planet", [], Rim.BRONZE],  # i18n
	["s_fx_magnet", "effects", "Loot Magnet", "Pull in 5 orbs or relics in one stay on a magnet planet", [], Rim.SILVER],  # i18n
	["s_fx_shield", "effects", "Bubble Wrapped", "Have a shield planet's bubble stop a hit", [], Rim.SILVER],  # i18n
	["s_fx_sticky", "effects", "Unstuck", "Pull free of a sticky planet", [], Rim.BRONZE],  # i18n
	["s_fx_repel", "effects", "No Welcome Mat", "Touch a reverse gravity planet", [], Rim.BRONZE],  # i18n
	["s_fx_trap", "effects", "Kaboom", "Set off a supernova", [], Rim.SILVER],  # i18n
	["s_fx_all", "effects", "Planet Professor", "Earn all ten planet effect achievements", [], Rim.GOLD],  # i18n
	["s_bio_sanctuary", "places", "Safe Harbour", "Capture a Sanctuary Nebula cluster", [], Rim.BRONZE],  # i18n
	["s_bio_amethyst", "places", "Pinball Pilot", "Capture an Amethyst Pinball cluster", [], Rim.BRONZE],  # i18n
	["s_bio_crimson", "places", "Forged in Fire", "Capture a Crimson Forge cluster", [], Rim.SILVER],  # i18n
	["s_bio_tempest", "places", "Storm Rider", "Capture a Tempest Belt cluster", [], Rim.SILVER],  # i18n
	["s_bio_clockwork", "places", "Like Clockwork", "Capture a Clockwork Orbit cluster", [], Rim.SILVER],  # i18n
	["s_lay_bloom", "places", "In Full Bloom", "Capture a Bloom cluster", [], Rim.BRONZE],  # i18n
	["s_lay_ring", "places", "Ring Master", "Capture a Ring cluster", [], Rim.BRONZE],  # i18n
	["s_lay_spiral", "places", "Spin Doctor", "Capture a Spiral cluster", [], Rim.BRONZE],  # i18n
	["s_lay_chain", "places", "Every Link", "Capture a Chain cluster", [], Rim.BRONZE],  # i18n
	["s_lay_archipelago", "places", "Island Hopper", "Capture an Archipelago cluster", [], Rim.BRONZE],  # i18n
	["s_trait_hoard", "places", "Treasure Trove", "Capture a cluster with a Relic Hoard", [], Rim.SILVER],  # i18n
	["s_trait_veins", "places", "Rich Pickings", "Capture a cluster with Rich Veins", [], Rim.SILVER],  # i18n
	["s_trait_calm", "places", "Peace and Quiet", "Capture a cluster in a Dead Calm", [], Rim.SILVER],  # i18n
	["s_trait_storm", "places", "Eye of the Storm", "Capture a cluster in a Storm Cell", [], Rim.SILVER],  # i18n
	["s_trait_giant", "places", "Big Heart", "Capture a cluster with a Giant's Heart", [], Rim.SILVER],  # i18n
	["s_grand_tour", "places", "Grand Tour", "Capture every biome and every layout at least once", [], Rim.GOLD],  # i18n
	["s_hops", "flying", "Spring in Your Step", "Hops: %d", [100, 1000, 10000], Rim.NONE],  # i18n
	["s_jets", "flying", "Void Crosser", "Jet trips to another cluster: %d", [1, 10, 50, 100], Rim.NONE],  # i18n
	["s_crystal_run", "flying", "Pinball Run", "Crystal planet bounces in a row without tapping: %d", [3, 5], Rim.NONE],  # i18n
	["s_rings", "flying", "Ring Rider", "Slingshot rings flown through: %d", [1, 25], Rim.NONE],  # i18n
	["s_wrap", "flying", "Round Trip", "Fly over the edge of the universe", [], Rim.BRONZE],  # i18n
	["s_paths", "drawing", "Gold Road", "Gold paths ridden: %d", [1, 50, 500], Rim.NONE],  # i18n
	["s_flings", "drawing", "Let Go!", "Flings out of a vortex with a tap: %d", [1, 50], Rim.NONE],  # i18n
	["s_mines", "drawing", "Mine Collector", "Mines harvested: %d", [1, 25, 100], Rim.NONE],  # i18n
	["s_meteor_catch", "drawing", "Meteor Catcher", "Meteors caught in a vortex: %d", [1, 25], Rim.NONE],  # i18n
	["s_meteor_block", "drawing", "Not Today", "Meteors blocked with a gold path: %d", [1, 25], Rim.NONE],  # i18n
	["s_relics", "relics", "Relic Keeper", "Relics banked: %d", [1, 10, 50, 100], Rim.NONE],  # i18n
	["s_relic_haul", "relics", "Heavy Pockets", "Relics banked in one go: %d", [3, 5], Rim.NONE],  # i18n
	["s_comets", "relics", "Comet Chaser", "Golden comets harvested: %d", [1, 10, 50], Rim.NONE],  # i18n
	["s_up_first", "upgrades", "Shiny Parts", "Buy your first upgrade", [], Rim.BRONZE],  # i18n
	["s_up_tank", "upgrades", "Big Tank", "Max out the Fuel Tank", [], Rim.SILVER],  # i18n
	["s_up_jet", "upgrades", "Full Throttle", "Max out the Jet Thruster", [], Rim.SILVER],  # i18n
	["s_up_brush", "upgrades", "Star Painter", "Max out the Starlight Brush", [], Rim.SILVER],  # i18n
	["s_up_aegis", "upgrades", "Tough Shell", "Max out the Aegis Shield", [], Rim.SILVER],  # i18n
	["s_up_all", "upgrades", "Fully Loaded", "Max out all four in one universe", [], Rim.GOLD],  # i18n
	["s_no_damage", "survival", "Not a Scratch", "Capture a cluster without a mine or meteor hitting you in it", [], Rim.GOLD],  # i18n
	["s_low_hull", "survival", "By a Thread", "Bank a relic with less than 10 hull left", [], Rim.SILVER],  # i18n
	["s_lost_found", "survival", "Lost and Found", "Pick up a relic you lost in a hull breach", [], Rim.BRONZE],  # i18n
	["s_fumes", "survival", "Running on Fumes", "Reach another cluster with less than 5% fuel", [], Rim.SILVER],  # i18n
	["s_deep_void", "survival", "Deep Breath", "Spend 10 seconds in the deep void, then reach a cluster", [], Rim.SILVER],  # i18n
	["s_no_rescue", "survival", "Own Two Feet", "Capture 5 clusters in a row with no breach and no emergency warp", [], Rim.GOLD],  # i18n
	["s_dizzy", "secret", "Dizzy", "Circle the same planet 10 times without leaving it", [], Rim.BRONZE],  # i18n
	["s_oops", "secret", "Oops!", "Blow up a cluster you had captured", [], Rim.BRONZE],  # i18n
	["s_ping_pong", "secret", "Ping Pong", "Use the same pair of teleport planets 5 times in a row", [], Rim.BRONZE],  # i18n
	["s_stargazer", "secret", "Stargazer", "Stay zoomed out for 30 seconds without touching the screen", [], Rim.BRONZE],  # i18n
	["s_bad_day", "secret", "Bad Day", "Get hit by a mine and a meteor within 10 seconds", [], Rim.SILVER],  # i18n
	["s_all_ships", "secret", "Full Hangar", "Touch a new planet in every ship", [], Rim.GOLD],  # i18n
	# Matches with friends or AI pilots (ids start with m_).
	["m_matches", "m_play", "Regular", "Matches finished: %d", [1, 5, 10, 25, 50, 100, 250], Rim.NONE],  # i18n
	["m_wins", "m_play", "Victory Lap", "Matches won: %d", [1, 3, 10, 25, 50, 100], Rim.NONE],  # i18n
	["m_ai_easy", "m_ai", "Robot Rookie", "Win a match with an Easy AI pilot in it", [], Rim.BRONZE],  # i18n
	["m_ai_normal", "m_ai", "Robot Rival", "Matches won with a Normal AI pilot in them: %d", [1, 10], Rim.NONE],  # i18n
	["m_ai_hard", "m_ai", "Robot Wrangler", "Matches won with a Hard AI pilot in them: %d", [1, 10, 25], Rim.NONE],  # i18n
	["m_ai_three", "m_ai", "Outnumbered", "Win against 3 or more Hard AI pilots", [], Rim.GOLD],  # i18n
	["m_ai_double", "m_ai", "Short Circuit", "Win with twice as many planets as the best Hard AI pilot", [], Rim.GOLD],  # i18n
	["m_goal_clusters", "m_goals", "Cluster Champion", "Matches won for most clusters: %d", [1, 5, 25], Rim.NONE],  # i18n
	["m_goal_race", "m_goals", "Race Winner", "Races won: %d", [1, 5, 25], Rim.NONE],  # i18n
	["m_goal_planets", "m_goals", "Planet Champion", "Matches won for most planets: %d", [1, 5, 25], Rim.NONE],  # i18n
	["m_size_micro", "m_kinds", "Small World", "Win in a Micro universe", [], Rim.BRONZE],  # i18n
	["m_size_small", "m_kinds", "Cosy Corner", "Win in a Small universe", [], Rim.BRONZE],  # i18n
	["m_size_medium", "m_kinds", "Room to Move", "Win in a Medium universe", [], Rim.BRONZE],  # i18n
	["m_size_large", "m_kinds", "Wide Open Space", "Win in a Large universe", [], Rim.SILVER],  # i18n
	["m_len_5", "m_kinds", "Quick Lunch", "Win a 5-minute match", [], Rim.BRONZE],  # i18n
	["m_len_10", "m_kinds", "Full Course", "Win a 10-minute match", [], Rim.BRONZE],  # i18n
	["m_len_15", "m_kinds", "Long Haul", "Win a 15-minute match", [], Rim.SILVER],  # i18n
	["m_race_3", "m_kinds", "Sprint", "Win a race to 3 clusters", [], Rim.BRONZE],  # i18n
	["m_race_5", "m_kinds", "Middle Distance", "Win a race to 5 clusters", [], Rim.SILVER],  # i18n
	["m_race_8", "m_kinds", "Marathon", "Win a race to 8 clusters", [], Rim.GOLD],  # i18n
	["m_planets", "m_planets", "Land Rush", "Planets claimed in all your matches: %d", [50, 250, 1000, 5000], Rim.NONE],  # i18n
	["m_planets_one", "m_planets", "Speedy Settler", "Planets claimed in one match: %d", [25, 50, 100], Rim.NONE],  # i18n
	["m_taken", "m_planets", "Mine Now", "Planets taken from rivals in all your matches: %d", [1, 25, 100, 500], Rim.NONE],  # i18n
	["m_taken_one", "m_planets", "Busy Hands", "Planets taken from rivals in one match: %d", [5, 10, 25], Rim.NONE],  # i18n
	["m_clusters", "m_clusters", "Flag Planter", "Clusters captured in all your matches: %d", [1, 10, 50, 100], Rim.NONE],  # i18n
	["m_hold", "m_clusters", "Little Empire", "Clusters held at once: %d", [3, 5, 8], Rim.NONE],  # i18n
	["m_beacons", "m_clusters", "Lamplighter", "Beacons awakened in all your matches: %d", [1, 25, 100], Rim.NONE],  # i18n
	["m_takeover", "m_clusters", "New Management", "Take a captured cluster from a rival", [], Rim.SILVER],  # i18n
	["m_defend", "m_defend", "Hands Off", "Times you stopped a rival taking your planet: %d", [1, 25, 100], Rim.NONE],  # i18n
	["m_defend_one", "m_defend", "Guard Duty", "Stop rivals 5 times in one match", [], Rim.SILVER],  # i18n
	["m_keep", "m_defend", "Never Let Go", "Hold one cluster for 5 minutes, up to the end of the match", [], Rim.GOLD],  # i18n
	["m_nova", "m_novas", "Star Breaker", "Supernovas set off: %d", [1, 10], Rim.NONE],  # i18n
	["m_nova_rival", "m_novas", "Clean Slate", "Rivals' clusters blown up: %d", [1, 10], Rim.NONE],  # i18n
	["m_nova_back", "m_novas", "Bounce Back", "Capture a cluster again after a rival blew it up", [], Rim.SILVER],  # i18n
	["m_bumps", "m_ships", "Bumper Ships", "Bumps with rivals: %d", [1, 25, 100], Rim.NONE],  # i18n
	["m_slip", "m_ships", "Slipstreamer", "Rides in a rival's slipstream: %d", [1, 25, 100], Rim.NONE],  # i18n
	["m_escape", "m_ships", "Slip the Net", "Escapes from a rival's vortex with a tap: %d", [1, 10], Rim.NONE],  # i18n
	["m_comet", "m_ships", "Comet Proof", "Have a shield stop a rival's defence comet", [], Rim.SILVER],  # i18n
	["m_photo", "m_feats", "Photo Finish", "Win a planets match by exactly one planet", [], Rim.GOLD],  # i18n
	["m_comeback", "m_feats", "Comeback", "Win after being last at half time, with 3 or more pilots", [], Rim.GOLD],  # i18n
	["m_wire", "m_feats", "Out in Front", "Lead from the end of the first minute to the finish and win", [], Rim.SILVER],  # i18n
	["m_all", "m_feats", "All of It", "Hold every cluster in the universe", [], Rim.GOLD],  # i18n
	["m_buzzer", "m_feats", "Last Second", "Claim a planet in the last 5 seconds and win", [], Rim.SILVER],  # i18n
	["m_fast_start", "m_feats", "Quick Off the Mark", "Claim 5 planets in the first 30 seconds", [], Rim.BRONZE],  # i18n
	["m_no_loss", "m_feats", "Not One Lost", "Win without losing a planet to a rival", [], Rim.GOLD],  # i18n
	["m_fast_race", "m_feats", "Rocket Start", "Win a race to 3 clusters in under 5 minutes", [], Rim.SILVER],  # i18n
	["m_streak", "m_feats", "Hat Trick", "Win 3 matches in a row", [], Rim.SILVER],  # i18n
	["m_sport", "m_feats", "Good Sport", "Finish 5 matches you did not win", [], Rim.BRONZE],  # i18n
	["m_host", "m_people", "Party Host", "Matches hosted with at least one other person: %d", [1, 10], Rim.NONE],  # i18n
	["m_two", "m_people", "Better Together", "Finish a match with at least one other person", [], Rim.BRONZE],  # i18n
	["m_four", "m_people", "Full House", "Finish a match with at least 3 other people", [], Rim.SILVER],  # i18n
	["m_rematch", "m_people", "Best of Three", "Finish 3 matches in a row in the same room with another person", [], Rim.SILVER],  # i18n
	["m_no_ai", "m_people", "People Only", "Finish a match with 3 or more people and no AI pilots", [], Rim.SILVER],  # i18n
]

## Goals without steps that still take more than one: how many (the goal text says it too).
const NEED := {"s_no_rescue": 5, "m_defend_one": 5, "m_streak": 3, "m_sport": 5}

const EFFECT_IDS: Array[String] = ["s_fx_bounce", "s_fx_heavy", "s_fx_repair", "s_fx_charge",
	"s_fx_teleport", "s_fx_magnet", "s_fx_shield", "s_fx_sticky", "s_fx_repel", "s_fx_trap"]

const ROMAN: Array[String] = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]
const RIM_COLORS := {
	Rim.NONE: Color(0.42, 0.52, 0.58),
	Rim.BRONZE: Color(0.85, 0.55, 0.33),
	Rim.SILVER: Color(0.80, 0.87, 0.93),
	Rim.GOLD: Color(1.0, 0.80, 0.33),
}

static var _index: Dictionary = {} # id -> row of LIST

var _values: Dictionary = {} # id -> how far (a count, or the best so far)
var _done: Dictionary = {}   # id -> steps earned
var _sets: Dictionary = {}   # name -> {value: true}, kept for good (biomes, layouts, ships)
## What this solo universe has already given credit for, so a supernova cannot be farmed.
var _universe_seed: int = -1
var _marks: Dictionary = {}  # name -> {id: true}: planets, clusters, hurt, lost, finished
var _dirty: bool = false


# --- The list --------------------------------------------------------------------------

static func row(id: String) -> Array:
	if _index.is_empty():
		for r in LIST:
			_index[r[0]] = r
	return _index[id]


static func steps_of(id: String) -> Array:
	var s: Array = row(id)[4]
	return s if not s.is_empty() else [int(NEED.get(id, 1))]


static func has_steps(id: String) -> bool:
	return not (row(id)[4] as Array).is_empty()


static func icon_of(id: String) -> int:
	return GROUPS[row(id)[1]][1]


## The rim of a step (1 = the first): the first third bronze, the last third gold.
static func rim_of(id: String, step: int) -> int:
	if step <= 0:
		return Rim.NONE
	if not has_steps(id):
		return row(id)[5]
	var n := steps_of(id).size()
	@warning_ignore("integer_division")
	var third := maxi(1, (n + 1) / 3)
	if step > n - third:
		return Rim.GOLD
	return Rim.BRONZE if step <= third else Rim.SILVER


## "Planet Hopper III", in the player's language.
static func title_of(id: String, step: int) -> String:
	var t := I18n.t(str(row(id)[2]))
	return t + " " + ROMAN[clampi(step, 1, ROMAN.size()) - 1] if has_steps(id) else t


static func goal_of(id: String, step: int) -> String:
	var g := I18n.t(str(row(id)[3]))
	return g % int(steps_of(id)[step - 1]) if has_steps(id) else g


## Ids and groups of the ones earned in matches start with m_; the rest are solo.
static func is_match(id: String) -> bool:
	return id.begins_with("m_")


static func total(matches: bool) -> int:
	var n := 0
	for r in LIST:
		if is_match(r[0]) == matches:
			n += steps_of(r[0]).size()
	return n


# --- Progress --------------------------------------------------------------------------

func value(id: String) -> int:
	return int(_values.get(id, 0))


func steps_done(id: String) -> int:
	return int(_done.get(id, 0))


func is_complete(id: String) -> bool:
	return steps_done(id) >= steps_of(id).size()


func earned_count(matches: bool) -> int:
	var n := 0
	for r in LIST:
		if is_match(r[0]) == matches:
			n += mini(steps_done(r[0]), steps_of(r[0]).size())
	return n


func add(id: String, amount: int = 1) -> void:
	raise_to(id, value(id) + amount)


## For goals about the best so far: never goes down.
func raise_to(id: String, v: int) -> void:
	if v <= value(id):
		return
	_values[id] = v
	_dirty = true
	var steps := steps_of(id)
	var news := false
	while steps_done(id) < steps.size() and v >= int(steps[steps_done(id)]):
		_done[id] = steps_done(id) + 1
		news = true
		earned.emit(id, steps_done(id))
	if news:
		if EFFECT_IDS.has(id) and EFFECT_IDS.all(func(e: String) -> bool: return is_complete(e)):
			unlock("s_fx_all")
		save()


func unlock(id: String) -> void:
	raise_to(id, int(steps_of(id).back()))


## A run that can break (clusters in a row): sets the count, up or down.
func set_run(id: String, v: int) -> void:
	if v > value(id):
		raise_to(id, v)
	elif v != value(id) and not is_complete(id):
		_values[id] = v
		_dirty = true


## Adds to a set kept for good; returns how many different ones there are now.
func collect(set_name: String, v: Variant) -> int:
	var s: Dictionary = _sets.get_or_add(set_name, {})
	if not s.has(str(v)):
		s[str(v)] = true
		_dirty = true
	return s.size()


func start_universe(seed_val: int) -> void:
	if seed_val == _universe_seed:
		return
	_universe_seed = seed_val
	_marks.clear()
	_dirty = true


## Marks something in this universe; false when it was marked already.
func mark(mark_name: String, id: int) -> bool:
	var s: Dictionary = _marks.get_or_add(mark_name, {})
	if s.has(id):
		return false
	s[id] = true
	_dirty = true
	return true


func is_marked(mark_name: String, id: int) -> bool:
	return (_marks.get(mark_name, {}) as Dictionary).has(id)


func unmark(mark_name: String, id: int) -> void:
	if is_marked(mark_name, id):
		(_marks[mark_name] as Dictionary).erase(id)
		_dirty = true


# --- The file --------------------------------------------------------------------------

## False when there is no file yet (the tracker then credits what the save shows).
func load_from_disk() -> bool:
	if not FileAccess.file_exists(PATH):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not (parsed is Dictionary):
		push_warning("Could not read the achievements file")
		return false
	var d := parsed as Dictionary
	_values = _ints(d.get("values", {}))
	_done = _ints(d.get("done", {}))
	# The first build gave this one after a single cluster: take back what was not earned.
	if value("s_no_rescue") < int(NEED["s_no_rescue"]):
		_done.erase("s_no_rescue")
	_sets.clear()
	for k in _dict(d.get("sets", {})):
		for v in _list(d["sets"][k]):
			(_sets.get_or_add(k, {}) as Dictionary)[str(v)] = true
	_universe_seed = int(d.get("universe_seed", -1))
	_marks.clear()
	for k in _dict(d.get("marks", {})):
		for v in _list(d["marks"][k]):
			(_marks.get_or_add(k, {}) as Dictionary)[int(v)] = true
	_dirty = false
	return true


## Writes only when something changed. A temp file swapped in, as for the solo save.
func save() -> void:
	if not _dirty:
		return
	var sets := {}
	for k in _sets:
		sets[k] = (_sets[k] as Dictionary).keys()
	var marks := {}
	for k in _marks:
		marks[k] = (_marks[k] as Dictionary).keys()
	var f := FileAccess.open(TMP_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("Could not write achievements: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify({"version": FILE_VERSION, "values": _values, "done": _done,
		"sets": sets, "universe_seed": _universe_seed, "marks": marks}))
	f.close()
	var dir := DirAccess.open("user://")
	if dir == null or dir.rename(TMP_PATH.get_file(), PATH.get_file()) != OK:
		push_warning("Could not replace the achievements file")
		return
	_dirty = false


func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}


func _list(v: Variant) -> Array:
	return v if v is Array else []


func _ints(v: Variant) -> Dictionary:
	var out := {}
	for k in _dict(v):
		out[k] = int(v[k])
	return out
