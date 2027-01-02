class_name MatchTuning
extends RefCounted

## The numbers of a match, which whoever runs the server can change without a new app.
## The server reads them from a file (--tuning=<file.json>, only the changed ones in it, e.g.
## {"nova_cost": 4}) when a match starts, and that match keeps them to its end. Phones get
## those they need (`app`) with the start of the match; a phone never uses its own in a match.
## A value that is not allowed here is left out, and the usual one counts.
##
## New match rules belong in here: see docs/MATCH_TUNING.md, which lists every key.
## The `is` of the fuel and hull keys is also what solo play has.

## is: the usual value. from, to: what is allowed (one_of: a choice). app: phones need it too,
## so it stays as usual while somebody plays with a game older than CAPS_TUNING.
## The smallest numbers are 2 where a text says "%d planets" or "%d seconds".
const RULES: Dictionary = {
	"wave_cost": {"is": 1, "from": 1, "to": 50, "app": true, "what": "Relics a colour wave costs"},
	"wave_planets": {"is": 4, "from": 2, "to": 19, "app": true, "what": "Planets a colour wave takes"},
	"wave_reach_m": {"is": 45.0, "from": 10.0, "to": 200.0, "what": "How far a colour wave reaches, in metres"},
	"guard_cost": {"is": 2, "from": 1, "to": 50, "app": true, "what": "Relics a wide guard costs"},
	"guard_s": {"is": 45, "from": 5, "to": 300, "app": true, "what": "Seconds a wide guard lasts"},
	"guard_reach_m": {"is": 25.0, "from": 8.0, "to": 60.0, "app": true, "what": "How far a wide guard reaches, in metres"},
	"jump_cost": {"is": 2, "from": 1, "to": 50, "app": true, "what": "Relics a map jump costs"},
	"nova_cost": {"is": 3, "from": 1, "to": 50, "app": true, "what": "Relics a nova costs"},
	"nova_planets": {"is": 10, "from": 2, "to": 19, "app": true, "what": "Planets a nova takes"},
	"nova_reach_m": {"is": 32.0, "from": 10.0, "to": 200.0, "what": "How far a nova reaches, in metres"},
	"nova_s": {"is": 3, "from": 2, "to": 15, "app": true, "what": "Seconds of warning before a nova"},
	"clear_cost": {"is": 5, "from": 1, "to": 50, "app": true, "what": "Relics a clear out costs"},
	"clear_s": {"is": 15, "from": 5, "to": 120, "app": true, "what": "Seconds a cleared cluster stays closed"},
	"conquest_cost": {"is": 10, "from": 1, "to": 50, "app": true, "what": "Relics a conquest costs"},
	"conquest_s": {"is": 10, "from": 3, "to": 60, "app": true, "what": "Seconds a conquest takes"},
	"conquest_back": {"is": 5, "from": 0, "to": 50, "what": "Relics a stopped conquest gives back (never more than it cost)"},
	"conquest_once": {"is": true, "one_of": [true, false], "app": true, "what": "Only one conquest a match for each pilot (false: as many as they can pay)"},
	"conquest_touch_m": {"is": 7.0, "from": 3.0, "to": 30.0, "what": "How near the beacon a rival stops a conquest, in metres"},
	"power_rest_s": {"is": 8, "from": 0, "to": 120, "what": "Seconds between two powers of one pilot"},
	"relic_back_s": {"is": 120, "from": 5, "to": 1800, "what": "Seconds from banking a relic to its return"},
	"relics_per_pilot": {"is": 1.5, "from": 0.0, "to": 5.0, "what": "Relics in the universe, at least this many for each pilot"},

	"start_fuel": {"is": 0, "from": 0, "to": 100, "app": true, "what": "Fuel at the start (a tank holds 100)"},
	"jet_cost_pct": {"is": 100, "from": 25, "to": 200, "app": true, "what": "Fuel a jet takes, in % of the usual"},
	"orb_fuel_pct": {"is": 100, "from": 0, "to": 1000, "app": true, "what": "Fuel in an orb, in % of the usual"},
	"orb_back_s": {"is": 300, "from": 5, "to": 1800, "app": true, "what": "Seconds until a collected orb is back"},
	"beacon_fuel": {"is": 50, "from": 0, "to": 100, "app": true, "what": "Fuel from waking a beacon, in % of the tank"},
	"comet_fuel": {"is": 25, "from": 0, "to": 100, "app": true, "what": "Fuel from a golden comet"},
	"cluster_fuel": {"is": 10, "from": 0, "to": 100, "app": true, "what": "Fuel from finding a new cluster"},
	"hull_damage_pct": {"is": 100, "from": 0, "to": 500, "app": true, "what": "Damage of everything that hurts the hull, in % of the usual"},
	"rescue_hull": {"is": 35, "from": 0, "to": 100, "app": true, "what": "Hull an emergency warp costs"},

	"capture_share": {"is": 0.6, "from": 0.2, "to": 1.0, "what": "Share of a cluster's planets that, with its beacon, captures it"},
	"trap_cool_s": {"is": 20, "from": 5, "to": 600, "what": "Seconds until a trap planet left alone cools by one stage"},
	"trap_rest_s": {"is": 40, "from": 5, "to": 600, "what": "Seconds a trap planet rests after its supernova"},

	"usual_goal": {"is": "planets", "one_of": ["planets", "clusters", "race"], "what": "New games: the goal"},
	"usual_race_target": {"is": 5, "one_of": [3, 5, 8], "what": "New games: clusters to win a race"},
	"usual_size": {"is": "small", "one_of": ["micro", "small", "medium", "large"], "what": "New games: the universe"},
	"usual_minutes": {"is": 10, "one_of": [5, 10, 15], "what": "New games: the length"},
	"usual_pilots": {"is": 10, "from": 2, "to": 10, "what": "New games: pilots, people and AI together"},
	"usual_ai": {"is": "normal", "one_of": ["easy", "normal", "hard"], "what": "New games: how good AI pilots are"},
	"usual_late_join": {"is": true, "one_of": [true, false], "what": "New games: late joiners"},
	"usual_powers": {"is": true, "one_of": [true, false], "what": "New games: powers"},

	"open_games": {"is": false, "one_of": [true, false], "what": "Open games: hosts can let everyone join, and the games are listed (false: only by code)"},
	"usual_open": {"is": false, "one_of": [true, false], "what": "New games: open to everyone, unless the host says friends only (needs open_games)"},
	"open_games_shown": {"is": 4, "from": 1, "to": 20, "what": "Open games: the most in the list"},
	"open_games_again_s": {"is": 15, "from": 5, "to": 120, "what": "Open games: seconds until a phone asks for the list again"},
	"open_games_left_s": {"is": 60, "from": 0, "to": 900, "what": "Open games: a match with less time left than this is not listed"},

	"ai_easy_hop": {"is": 4.5, "from": 1.0, "to": 20.0, "what": "EASY pilots: speed between planets, in m/s"},
	"ai_easy_cruise": {"is": 6.5, "from": 1.0, "to": 25.0, "what": "EASY pilots: speed between clusters, in m/s"},
	"ai_easy_land": {"is": 3.6, "from": 0.5, "to": 30.0, "what": "EASY pilots: seconds to take a planet"},
	"ai_easy_loops": {"is": 10.0, "from": 1.0, "to": 60.0, "what": "EASY pilots: seconds to wake a beacon"},
	"ai_easy_think": {"is": 1.8, "from": 0.1, "to": 30.0, "what": "EASY pilots: seconds between two moves"},
	"ai_easy_steal": {"is": 0.05, "from": 0.0, "to": 1.0, "what": "EASY pilots: how gladly they take rivals' planets, 0 to 1"},
	"ai_easy_power": {"is": 0.15, "from": 0.0, "to": 1.0, "what": "EASY pilots: how often they use powers, 0 to 1"},
	"ai_normal_hop": {"is": 5.5, "from": 1.0, "to": 20.0, "what": "NORMAL pilots: speed between planets, in m/s"},
	"ai_normal_cruise": {"is": 8.0, "from": 1.0, "to": 25.0, "what": "NORMAL pilots: speed between clusters, in m/s"},
	"ai_normal_land": {"is": 2.6, "from": 0.5, "to": 30.0, "what": "NORMAL pilots: seconds to take a planet"},
	"ai_normal_loops": {"is": 7.5, "from": 1.0, "to": 60.0, "what": "NORMAL pilots: seconds to wake a beacon"},
	"ai_normal_think": {"is": 1.1, "from": 0.1, "to": 30.0, "what": "NORMAL pilots: seconds between two moves"},
	"ai_normal_steal": {"is": 0.2, "from": 0.0, "to": 1.0, "what": "NORMAL pilots: how gladly they take rivals' planets, 0 to 1"},
	"ai_normal_power": {"is": 0.3, "from": 0.0, "to": 1.0, "what": "NORMAL pilots: how often they use powers, 0 to 1"},
	"ai_hard_hop": {"is": 7.5, "from": 1.0, "to": 20.0, "what": "HARD pilots: speed between planets, in m/s"},
	"ai_hard_cruise": {"is": 11.0, "from": 1.0, "to": 25.0, "what": "HARD pilots: speed between clusters, in m/s"},
	"ai_hard_land": {"is": 1.7, "from": 0.5, "to": 30.0, "what": "HARD pilots: seconds to take a planet"},
	"ai_hard_loops": {"is": 5.5, "from": 1.0, "to": 60.0, "what": "HARD pilots: seconds to wake a beacon"},
	"ai_hard_think": {"is": 0.6, "from": 0.1, "to": 30.0, "what": "HARD pilots: seconds between two moves"},
	"ai_hard_steal": {"is": 0.5, "from": 0.0, "to": 1.0, "what": "HARD pilots: how gladly they take rivals' planets, 0 to 1"},
	"ai_hard_power": {"is": 0.6, "from": 0.0, "to": 1.0, "what": "HARD pilots: how often they use powers, 0 to 1"},
}
const AI_LEVELS: Array[String] = ["easy", "normal", "hard"]
const AI_TRAITS: Array[String] = ["hop", "cruise", "land", "loops", "think", "steal", "power"]
const FILE_MAX := 65536

var _changed: Dictionary = {} # key -> value, where it is not the usual one
## What was wrong with the values it was made from, one line each.
var problems: Array[String] = []


## values: key -> value, as in the file. What is not allowed goes to `problems`.
static func from_values(values: Dictionary) -> MatchTuning:
	var t := MatchTuning.new()
	for key in values:
		var wrong := problem_with(str(key), values[key])
		if wrong != "":
			t.problems.append("%s: %s" % [str(key).left(40), wrong])
		else:
			t._put(str(key), values[key])
	return t


## On a phone, from the start of a match. What is allowed is the server's business (it may be
## newer); only the kind has to be right. None (an older server): everything as usual.
static func from_server(values: Variant) -> MatchTuning:
	var t := MatchTuning.new()
	if values is Dictionary:
		for key in values:
			if not RULES.has(key) or not RULES[key].get("app", false):
				continue
			if RULES[key]["is"] is bool:
				if values[key] is bool:
					t._put(key, values[key])
			elif _is_number(values[key]):
				t._put(key, maxf(0.0, float(values[key])))
	return t


func _put(key: String, value: Variant) -> void:
	var usual: Variant = RULES[key]["is"]
	if usual is int:
		value = roundi(value)
	elif usual is float:
		value = float(value)
	if value == usual:
		_changed.erase(key)
	else:
		_changed[key] = value


static func _is_number(v: Variant) -> bool:
	return v is int or (v is float and is_finite(v))


## "" or why this value cannot be used.
static func problem_with(key: String, value: Variant) -> String:
	if not RULES.has(key):
		return "there is no such setting"
	var rule: Dictionary = RULES[key]
	if rule.has("one_of"):
		for choice in rule["one_of"]:
			if (_is_number(choice) and _is_number(value) and float(choice) == float(value)) \
					or (typeof(choice) == typeof(value) and choice == value):
				return ""
		return "must be %s" % " or ".join((rule["one_of"] as Array).map(func(c: Variant) -> String: return str(c)))
	if not _is_number(value):
		return "must be a number"
	if rule["is"] is int and float(value) != roundf(float(value)):
		return "must be a whole number"
	if float(value) < float(rule["from"]) or float(value) > float(rule["to"]):
		return "must be from %s to %s" % [rule["from"], rule["to"]]
	return ""


func of(key: String) -> Variant:
	return _changed.get(key, RULES[key]["is"])


func count(key: String) -> int:
	return int(of(key))


func num(key: String) -> float:
	return float(of(key))


func ms(key: String) -> int:
	return roundi(num(key) * 1000.0)


func yes(key: String) -> bool:
	return bool(of(key))


## A "..._pct" key as a factor.
func share(key: String) -> float:
	return num(key) / 100.0


func changed() -> Dictionary:
	return _changed.duplicate()


## Whether a phone has to know these to show the match right.
func needs_new_apps() -> bool:
	return _changed.keys().any(func(key: String) -> bool: return RULES[key].get("app", false))


## The same, with what phones show as usual again: for a match with an older game in it.
func for_old_apps() -> MatchTuning:
	var t := MatchTuning.new()
	for key in _changed:
		if not RULES[key].get("app", false):
			t._changed[key] = _changed[key]
	return t


## What goes to phones: every value they need, not only the changed ones, because the usual
## ones of their version may be others.
func for_app() -> Dictionary:
	var out := {}
	for key in RULES:
		if RULES[key].get("app", false):
			out[key] = of(key)
	return out


## The settings a new game starts with, as the lobby has them.
func usual_settings() -> Dictionary:
	return {"duration_s": count("usual_minutes") * 60, "pilots": count("usual_pilots"),
		"ai_skill": AI_LEVELS.find(str(of("usual_ai"))), "goal": str(of("usual_goal")),
		"race_target": count("usual_race_target"),
		"size": {"micro": UniverseManager.SIZE_MICRO, "small": UniverseManager.SIZE_SMALL,
			"medium": UniverseManager.SIZE_MEDIUM, "large": UniverseManager.SIZE_LARGE}[of("usual_size")],
		"late_join": bool(of("usual_late_join")), "powers": bool(of("usual_powers"))}


## An AI pilot's numbers (see MatchBot).
func ai_skill(level: int) -> Dictionary:
	var out := {}
	for what in AI_TRAITS:
		out[what] = num("ai_%s_%s" % [AI_LEVELS[clampi(level, 0, AI_LEVELS.size() - 1)], what])
	return out


# --- The file ------------------------------------------------------------------------

## The values in a settings file's text, or null if it cannot be read as one.
static func parse(text: String) -> Variant:
	if text.strip_edges() == "":
		return {}
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return null
	return json.data


static func read_text(path: String) -> String:
	if path == "" or not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_buffer(mini(f.get_length(), FILE_MAX)).get_string_from_utf8() if f else ""


## The values of the file with what the machine's settings say. OPEN_GAMES=yes (server/setup.sh
## writes it, for a home network) is open_games and usual_open; the file goes before it.
static func with_machine(values: Dictionary, open_all: bool) -> Dictionary:
	return {"open_games": true, "usual_open": true}.merged(values, true) if open_all else values


static func machine_opens_all() -> bool:
	return OS.get_environment("OPEN_GAMES") == "yes"


## Changes the file for the command line: sets are "key=value", "key=usual" takes one out.
## Returns "" or what is wrong; then the file stays as it was.
static func change_file(path: String, sets: Array[String]) -> String:
	var values: Variant = parse(read_text(path))
	if values == null:
		return "%s cannot be read: a comma, quote or bracket is wrong. Mend it or delete it." % path
	for s in sets:
		var key := s.get_slice("=", 0).strip_edges()
		var word := s.substr(s.find("=") + 1).strip_edges() if "=" in s else ""
		if word == "usual" and (RULES.has(key) or values.has(key)):
			values.erase(key)
			continue
		var value: Variant = word.to_float() if word.is_valid_float() else (word == "true" if word in ["true", "false"] else word)
		var wrong := problem_with(key, value)
		if wrong != "":
			return "%s: %s" % [key, wrong]
		values[key] = roundi(value) if RULES[key]["is"] is int else value
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		return "cannot write to %s" % path
	f.store_string(JSON.stringify(values, "\t") + "\n")
	f.close()
	# One move, so the server never reads half a file.
	return "" if DirAccess.rename_absolute(path + ".new", path) == OK else "cannot write to %s" % path


## Every setting on a line, changed ones marked, for the command line.
func listing() -> String:
	var lines: Array[String] = []
	for key in RULES:
		var rule: Dictionary = RULES[key]
		var allowed := "|".join((rule["one_of"] as Array).map(func(c: Variant) -> String: return str(c))) if rule.has("one_of") \
			else "%s..%s" % [rule["from"], rule["to"]]
		lines.append("%s %-18s %-8s %-28s %s%s" % ["*" if _changed.has(key) else " ", key, str(of(key)), allowed, rule["what"],
			" (usual: %s)" % rule["is"] if _changed.has(key) else ""])
	return "\n".join(lines)
