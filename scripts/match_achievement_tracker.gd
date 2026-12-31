class_name MatchAchievementTracker
extends Node

## Watches a match and tells Achievements what happened (AchievementTracker does the same
## for solo play). GameManager calls start / on_scores / finish / abandon. Ownership comes
## from the server, so a planet or cluster counts once the referee has said so. Nothing here
## changes the game, and nothing is sent.

const FULL_START_MS := 5000    # joined within this of the start: was there from the start
const FAST_START_MS := 30000
const FAST_START_PLANETS := 5
const FAST_RACE_MS := 300000
const LEAD_FROM_MS := 60000
const BUZZER_MS := 5000
const KEEP_MS := 300000
const SLIP_GAP_MS := 3000      # weaving in and out of one slipstream is one ride
const REMATCHES := 3
const HARD := 2                # MatchBot.SKILLS

var _gm: GameManager
var _ach: Achievements
var _universe: UniverseManager

var _goal: String = "clusters"
var _race_target: int = 0
var _size: int = -1
var _duration_ms: int = 0
var _ends_ms: int = 0
var _ai_skill: int = -1
var _hosting: bool = false
var _from_start: bool = false
var _away := PackedInt32Array()

var _planets: int = 0          # this match
var _taken: int = 0
var _defended: int = 0
var _lost: int = 0
var _early: int = 0
var _buzzer: bool = false
var _was_last: bool = false
var _half_seen: bool = false
var _led: bool = false         # seen in front at least once after the first minute
var _behind: bool = false      # and seen behind
var _held_since: Dictionary = {} # cluster id -> msec, for the clusters held now
var _blown_up: Dictionary = {}   # clusters of ours a rival blew up
var _losing: Array = [-1, Factions.NONE] # the cluster changing hands and who had it
var _slip_ms: int = -100000

var _room: String = ""         # rematches in a row in one room, with someone
var _room_run: int = 0


func setup(gm: GameManager, ach: Achievements) -> void:
	_gm = gm
	_ach = ach
	_universe = gm._universe
	_universe.planet_claimed.connect(_on_planet_claimed)
	_universe.planet_lost.connect(func(_p: int, _c: int, by: int) -> void:
		if _on() and by != Factions.NONE:
			_lost += 1)
	_universe.cluster_lost.connect(_on_cluster_lost)
	_universe.cluster_captured.connect(_on_cluster_captured)
	_universe.beacon_awakened.connect(func(_c: int, _n: String, _t: int, _p: Vector3) -> void: _count("m_beacons"))
	_universe.supernova.connect(_on_supernova)
	var ship := gm._astronaut
	ship.bumped.connect(func(_p: Vector3, _s: int) -> void: _count("m_bumps"))
	ship.slipstream_started.connect(_on_slipstream)
	ship.well_flung.connect(func(by_tap: bool, rival: bool) -> void:
		if by_tap and rival:
			_count("m_escape"))
	ship.shield_absorbed.connect(_on_shielded)
	ship.aegis_absorbed.connect(_on_shielded)


func _on() -> bool:
	return _gm._in_match and _gm.state == GameManager.GameState.PLAYING


func _count(id: String) -> void:
	if _on():
		_ach.add(id)


func _elapsed_ms() -> int:
	return _duration_ms - _remaining_ms()


func _remaining_ms() -> int:
	return _ends_ms - GameClock.msec()


# --- The match -------------------------------------------------------------------------

## The server's start message, once the match universe is ready. resumed: the same match
## again after a dropped connection.
func start(info: Dictionary, resumed: bool) -> void:
	sync_clock(int(info.get("remaining_ms", 0)))
	if resumed:
		_catch_up()
		return
	_goal = str(info.get("goal", "clusters"))
	_race_target = int(info.get("race_target", 0))
	_size = int(info.get("size", UniverseManager.SIZE_MEDIUM))
	_duration_ms = int(info.get("duration_s", 0)) * 1000
	_ai_skill = int(info.get("ai_skill", -1))
	_from_start = _elapsed_ms() <= FULL_START_MS
	_hosting = false
	for p in info.get("players", []):
		if int(p["slot"]) == Factions.me:
			_hosting = bool(p.get("host", false))
	_away = PackedInt32Array()
	_planets = 0
	_taken = 0
	_defended = 0
	_lost = 0
	_early = 0
	_buzzer = false
	_was_last = false
	_half_seen = false
	_led = false
	_behind = false
	_held_since.clear()
	_blown_up.clear()
	_slip_ms = -100000


func sync_clock(remaining_ms: int) -> void:
	_ends_ms = GameClock.msec() + remaining_ms


func set_away(slots: PackedInt32Array) -> void:
	_away = slots


## Back after a drop: what the snapshot shows without any event having told us.
func _catch_up() -> void:
	for c in _universe.clusters:
		var cid := int(c["id"])
		if int(c["owner"]) != Factions.me:
			_held_since.erase(cid)
		elif not _held_since.has(cid):
			_held_since[cid] = GameClock.msec()
	if _universe.claimed_planet_count < _planets - _lost:
		_lost += 1 # something went while we were away: not a match without a loss


## The standings, twice a second.
func on_scores(rows: Array) -> void:
	if not _on() or rows.size() < 2:
		return
	var mine := _row_of(rows, Factions.me)
	if mine.is_empty():
		return
	var ahead := 0
	var below := 0
	for r in rows:
		var d := _compare(r, mine)
		if d > 0:
			ahead += 1
		elif d < 0:
			below += 1
	var t := _elapsed_ms()
	@warning_ignore("integer_division")
	if not _half_seen and t >= _duration_ms / 2:
		_half_seen = true
		_was_last = rows.size() >= 3 and below == 0 and ahead > 0
	if t >= LEAD_FROM_MS:
		if ahead > 0:
			_behind = true
		else:
			_led = true


## The player pressed LEAVE before the end: no match finished, and no run of wins survives it.
func abandon() -> void:
	_ach.set_run("m_streak", 0)
	_room_run = 0
	_ach.save()


## The server's final standings, while the match universe is still here.
func finish(ranking: Array) -> void:
	var mine := _row_of(ranking, Factions.me)
	if mine.is_empty():
		return
	var ai: Array = ranking.filter(func(r: Dictionary) -> bool: return bool(r.get("ai", false)))
	var others := 0 # people still here at the end
	for r in ranking:
		if not bool(r.get("ai", false)) and int(r["slot"]) != Factions.me and not _away.has(int(r["slot"])):
			others += 1

	if ranking.size() >= 2:
		_ach.add("m_matches")
	_people(others, ai.size())
	for since in _held_since.values():
		if GameClock.msec() - int(since) >= KEEP_MS:
			_ach.unlock("m_keep")

	# A win needs a rival and something on the board, as on the leaderboard.
	var won: bool = int(ranking[0]["slot"]) == Factions.me and ranking.size() >= 2 \
		and (int(mine["clusters"]) > 0 or int(mine["planets"]) > 0)
	if won:
		_won(ranking, mine, ai)
	elif ranking.size() >= 2:
		_ach.set_run("m_streak", 0)
		_ach.add("m_sport")
	_ach.save()


func _people(others: int, ai: int) -> void:
	var room := str(_gm._net.room_code) if _gm._net else ""
	if others < 1:
		_room_run = 0
		return
	_ach.unlock("m_two")
	if others >= 3:
		_ach.unlock("m_four")
	if others >= 2 and ai == 0:
		_ach.unlock("m_no_ai")
	if _hosting:
		_ach.add("m_host")
	_room_run = _room_run + 1 if room == _room else 1
	_room = room
	if _room_run >= REMATCHES:
		_ach.unlock("m_rematch")


func _won(ranking: Array, mine: Dictionary, ai: Array) -> void:
	_ach.add("m_wins")
	_ach.set_run("m_streak", _ach.value("m_streak") + 1)
	var clusters := int(mine["clusters"])
	var planets := int(mine["planets"])

	if not ai.is_empty():
		match _ai_skill:
			0: _ach.unlock("m_ai_easy")
			1: _ach.add("m_ai_normal")
			HARD:
				_ach.add("m_ai_hard")
				if ai.size() >= 3:
					_ach.unlock("m_ai_three")
				if ai.all(func(r: Dictionary) -> bool: return planets >= 2 * int(r["planets"])):
					_ach.unlock("m_ai_double")

	match _goal:
		"clusters": _ach.add("m_goal_clusters")
		"planets":
			_ach.add("m_goal_planets")
			if planets - int(ranking[1]["planets"]) == 1:
				_ach.unlock("m_photo")
		"race":
			_ach.add("m_goal_race")
			var races := {3: "m_race_3", 5: "m_race_5", 8: "m_race_8"}
			if races.has(_race_target):
				_ach.unlock(races[_race_target])
			if _race_target == 3 and clusters >= 3 and _elapsed_ms() < FAST_RACE_MS:
				_ach.unlock("m_fast_race")
	var sizes := {UniverseManager.SIZE_MICRO: "m_size_micro", UniverseManager.SIZE_SMALL: "m_size_small",
		UniverseManager.SIZE_MEDIUM: "m_size_medium", UniverseManager.SIZE_LARGE: "m_size_large"}
	if sizes.has(_size):
		_ach.unlock(sizes[_size])
	var lengths := {300000: "m_len_5", 600000: "m_len_10", 900000: "m_len_15"}
	if lengths.has(_duration_ms):
		_ach.unlock(lengths[_duration_ms])

	if _was_last:
		_ach.unlock("m_comeback")
	if _from_start and _led and not _behind:
		_ach.unlock("m_wire")
	if _buzzer:
		_ach.unlock("m_buzzer")
	if _from_start and _lost == 0:
		_ach.unlock("m_no_loss")


func _row_of(rows: Array, slot: int) -> Dictionary:
	for r in rows:
		if int(r["slot"]) == slot:
			return r
	return {}


## Above 0 when a stands ahead of b, by the goal of this match and then the other count.
func _compare(a: Dictionary, b: Dictionary) -> int:
	var first := "planets" if _goal == "planets" else "clusters"
	var second := "clusters" if first == "planets" else "planets"
	var d := int(a[first]) - int(b[first])
	return d if d != 0 else int(a[second]) - int(b[second])


# --- Events ----------------------------------------------------------------------------

func _on_planet_claimed(_pid: int, _cid: int, owner: int, _wpos: Vector3, prev: int) -> void:
	if not _on() or owner != Factions.me:
		return
	_planets += 1
	_ach.add("m_planets")
	_ach.raise_to("m_planets_one", _planets)
	if prev != Factions.NONE:
		_taken += 1
		_ach.add("m_taken")
		_ach.raise_to("m_taken_one", _taken)
	if _elapsed_ms() <= FAST_START_MS:
		_early += 1
		if _early >= FAST_START_PLANETS:
			_ach.unlock("m_fast_start")
	if _remaining_ms() <= BUZZER_MS:
		_buzzer = true


## Comes right before cluster_captured when a cluster changes hands.
func _on_cluster_lost(cid: int, _name: String, prev: int) -> void:
	if not _on():
		return
	_losing = [cid, prev]
	if prev == Factions.me:
		_held_since.erase(cid)


func _on_cluster_captured(cid: int, _name: String, owner: int) -> void:
	var from: int = _losing[1] if int(_losing[0]) == cid else Factions.NONE
	_losing = [-1, Factions.NONE]
	if not _on() or owner != Factions.me:
		return
	_held_since[cid] = GameClock.msec()
	_ach.add("m_clusters")
	if from != Factions.NONE:
		_ach.unlock("m_takeover")
	if _blown_up.has(cid):
		_blown_up.erase(cid)
		_ach.unlock("m_nova_back")
	_ach.raise_to("m_hold", _universe.captured_cluster_count)
	if _universe.captured_cluster_count >= _universe.clusters.size():
		_ach.unlock("m_all")


func _on_supernova(_pid: int, cid: int, by: int, prev: int, _wpos: Vector3) -> void:
	if not _on():
		return
	_held_since.erase(cid)
	if by == Factions.me:
		_ach.add("m_nova")
		if prev != Factions.NONE and prev != Factions.me:
			_ach.add("m_nova_rival")
	elif prev == Factions.me and by != Factions.NONE:
		_blown_up[cid] = true


## The server refused a rival's claim because our ship was guarding the planet.
func on_guarded() -> void:
	if not _on():
		return
	_defended += 1
	_ach.add("m_defend")
	_ach.raise_to("m_defend_one", _defended)


func _on_slipstream(_slot: int) -> void:
	var now := GameClock.msec()
	if now - _slip_ms >= SLIP_GAP_MS:
		_count("m_slip")
	_slip_ms = now


func _on_shielded(_wpos: Vector3) -> void:
	if _on() and _gm.hit_label.contains("DEFENSE"):
		_ach.unlock("m_comet")
