class_name MatchServer
extends RefCounted

## The referee. Rooms have a 4-letter invite code and up to Factions.MAX players. The first
## player hosts, picks the settings (goal, universe size, length, pilots, late joiners) and
## starts the match; everyone then plays the same seed. A match ends when the clock runs out,
## when one player holds every cluster, or (goal "race") when someone holds race_target
## clusters. Most clusters wins (goal "planets": most planets), ties go to the other count. Phones fly their own ships: the server only decides ownership, checks
## that a claim came from near the planet, and relays positions.
##
## AI pilots (MatchBot) fill the spots people leave free, up to the host's number of pilots,
## when the match starts; they live here, play by the same rules, and stay for the rematch.

## Codes are two spoken syllables, consonant + vowel twice ("BALO", "MIKU"): easy to say
## across the room and to remember. 14 × 5 × 14 × 5 = 4900 of them. No C, H, J, Q, W, X or Y
## (letters that read differently in different languages).
const CODE_CONSONANTS := "BDFGKLMNPRSTVZ"
const CODE_VOWELS := "AEIOU"
const CODE_LEN := 4
## Syllable pairs that spell something rude (English or Romanian) or unfortunate.
const CODE_BLOCKLIST: Array[String] = ["PULA", "PULE", "PULI", "FUTE", "FUTI", "FUTU",
	"FUKA", "FUKE", "FUKI", "FUKO", "FUKU", "SUGE", "SUGI", "LABA", "MATA", "NAZI", "NIGA",
	"NIGE", "RAPE", "PENI", "PIPI", "KAKA", "SIDA", "GOLA", "GOLI", "GOLU", "GAGU", "TITA",
	"TITE", "PUTA", "PUTO"]
const DURATIONS: Array[int] = [300, 600, 900]
const DEFAULT_DURATION := 600
const CLAIM_SLACK := 10.0   # metres beyond a planet's gravity reach a claim may come from
const BEACON_SLACK := 40.0  # loops drawn round a beacon count from further away
const GHOST_INTERVAL := 0.15
const LOBBY_IDLE_MS := 30 * 60 * 1000
## A phone that drops out (app in the background, screen locked, bad signal) keeps its slot
## this long: in the lobby, and after a match so it can still see the results.
const AWAY_GRACE_MS := 10 * 60 * 1000
## A host who drops out of the lobby stays host this long before a connected player takes over.
const HOST_AWAY_MS := 60 * 1000
## In a match, a phone that has not reported its position for this long shows as away.
const STALE_POS_MS := 5000
## How often every phone hears the clock and who is away (also its proof the link is alive).
const TICK_INTERVAL := 1.0
const MAX_ROOMS := 200
## Pilots in a match (people + AI): the host's number caps the people too.
const PILOTS_MIN := 2
const DEFAULT_PILOTS := 4
## Goals: most clusters at time-up, first to race_target clusters, most planets at time-up.
const GOAL_CLUSTERS := "clusters"
const GOAL_RACE := "race"
const GOAL_PLANETS := "planets"
const GOALS: Array[String] = [GOAL_CLUSTERS, GOAL_RACE, GOAL_PLANETS]
const RACE_TARGETS: Array[int] = [3, 5, 8]
const DEFAULT_RACE_TARGET := 5
const DEFAULT_AI_SKILL := 1
const BOT_STEP := 0.1
## Rival wells (a loop a phone drew) go to the others, so they pull their ships too. Limits
## on what a phone may send: how often, how big, how long, how far from its ship.
const WELL_MIN_MS := 400
const WELL_MAX_LOOP_R := 8.0
const WELL_MAX_LIFE := 8.0
const WELL_SLACK := 60.0

var _net # the Net autoload (untyped so a test can stand in for it)
var _rooms: Dictionary = {}      # code -> Room
var _peer_room: Dictionary = {}  # peer id -> code
## What each phone understands beyond the oldest protocol (it says so after joining): 1 =
## defended planets and rival wells. Phones that never say get none of those messages.
var _caps: Dictionary = {}       # peer id -> level
## The caps level from which a phone knows the MICRO universe (older ones read it as LARGE).
const CAPS_MICRO := 2
## From this level a phone hears when its ship stopped a rival taking a planet.
const CAPS_GUARDED := 3
## From this level a phone knows shared relics and powers (MatchPowers). A room with an older
## phone in it plays without them.
const CAPS_POWERS := 4
## From this level a phone takes the match's numbers from the server (MatchTuning). With an older
## one in the room, those that phones show stay as usual.
const CAPS_TUNING := 5
## From here on a game says which running copy of itself it is (on_run).
const CAPS_RUN := 7
## The first that can open a game and close it again.
const CAPS_OPEN := 6
## Connection -> {run, back}: which running copy of the game it is (a browser can have one in
## each tab, all with the same device id), and whether its next hello is an automatic return.
var _runs: Dictionary = {}
## The oldest game this server still plays with. Below it a phone is told to update instead of
## failing in odd ways. Raise it only for a change older games cannot follow (0: all may play).
const OLDEST_CAPS := 0
var oldest_caps := OLDEST_CAPS
## The same rival at the same planet is one attempt for this long (phones keep asking).
const GUARDED_GAP_MS := 10000
var _ghost_timer: float = 0.0
var _tick_timer: float = 0.0
var _bot_timer: float = 0.0
var _rng := RandomNumberGenerator.new()
## The file with the changed numbers of MatchTuning (server flag --tuning=), read again
## whenever a game opens or starts.
var tuning_path: String = ""
var _tuning := MatchTuning.new()
var _tuning_text: String = "not read yet"
## Testing only (server flag --test-duration=N): every match lasts N seconds.
var duration_override: int = 0

## All-time leaderboard: device id -> {name, matches, wins, clusters, planets, best}.
## Device ids never leave the server; phones only see names and numbers.
var board_path: String = ""
var _board: Dictionary = {}
## The board as phones see it, best first, and each device's place in it. Sorting 3000 pilots
## takes long enough to hold up every match, so it happens once per change, not per question.
var _board_rows: Array = []
var _board_place: Dictionary = {} # device id -> index in _board_rows
var _board_sorted := false
## Anonymous counts for the public dashboard (--stats=<dir>); see ServerStats.
var stats := ServerStats.new()
const BOARD_ROWS := 20
## Phones send places on the map (a few hundred to a few thousand units wide).
const POS_MAX := 100000.0
## The leaderboard file keeps at most this many pilots (the least played go first), so made-up
## device ids cannot grow it without end.
const BOARD_MAX := 3000

## Limits on connections, messages, new games and code guessing (see ServerGuard).
var guard := ServerGuard.new()


class Room:
	var code: String = ""
	var state: String = "lobby" # lobby | playing
	var host_slot: int = 0
	var duration_s: int = DEFAULT_DURATION
	## slot -> {name, device, peer, x, y, vx, vy, pos_ms, away_ms, left, seen_over, ai}
	## peer 0 = not connected right now; away_ms = when it dropped; left = said goodbye.
	## ai = an AI pilot (peer always 0, never away).
	var players: Dictionary = {}
	var bots: Dictionary = {} # slot -> MatchBot, during a match
	var pilots: int = DEFAULT_PILOTS
	var ai_skill: int = DEFAULT_AI_SKILL
	var goal: String = GOAL_CLUSTERS
	var race_target: int = DEFAULT_RACE_TARGET
	var size_id: int = UniverseManager.SIZE_MEDIUM
	var late_join: bool = true
	var want_powers: bool = true # the host's setting; see _powers_on
	## Listed for everyone to join. Only the host turns it on, and a new host starts with it off.
	var open: bool = false
	var opened_ms: int = 0
	var removed: Dictionary = {} # device ids the host sent away: they cannot come back
	var powers: MatchPowers # during a match with powers, else null
	var tuning := MatchTuning.new() # of the match in play; before one, as the file was when it opened
	## Set by an old phone's host (it sends an AI count, not pilots): that many AI pilots,
	## and people are not capped. -1 = the pilots rule.
	var legacy_ai: int = -1
	var guarded_ms: Dictionary = {} # Vector2i(planet, rival slot) -> when its owner last heard
	var well_ms: Dictionary = {} # slot -> when its last well was passed on
	var seed_val: int = 0
	var ends_ms: int = 0
	var started_ms: int = 0 # when the match began (for the dashboard's minutes played)
	var touched_ms: int = 0
	var gen: UniverseGenerator
	var planet_owner := PackedInt32Array()
	var beacon_owner := PackedInt32Array()
	var cluster_owner := PackedInt32Array()
	var spawn_cluster: Dictionary = {} # slot -> cluster id
	## Trap planets (PlanetEffects): planet id -> charge, when it last heated or cooled (msec),
	## and when a resting one wakes up. Per slot, when its last loop counted.
	var trap_charge: Dictionary = {}
	var trap_ms: Dictionary = {}
	var trap_rest_until: Dictionary = {}
	var trap_loop_ms: Dictionary = {}
	var last_ranking: Array = [] # the last match's results, for phones that missed them


func _init(net) -> void:
	_net = net
	_rng.seed = _fresh_seed()


## From the engine's generator, which starts random; a test can fix it with seed().
static func _fresh_seed() -> int:
	return (randi() << 32) | randi()


func log_line(text: String) -> void:
	print("[%s] %s" % [Time.get_datetime_string_from_system(true), text])


# --- Connection and lobby ------------------------------------------------------------

func on_hello(peer: int, action: String, player_name: String, device_id: String, code: String) -> void:
	guard.ensure(peer)
	# A hello for the room this link is already in is a resync (the phone came back to the
	# app): it keeps its place. Anything else first leaves the old room.
	if _peer_room.has(peer) and not (action == "join" and str(_peer_room[peer]) == code.to_upper().strip_edges()):
		_detach(peer, true)
	if int(_caps.get(peer, 0)) < oldest_caps:
		_tell(peer, "UPDATE HOPERNOVA TO JOIN THIS GAME")  # i18n
		return
	device_id = device_id.left(64)
	player_name = _clean_name(player_name, device_id)
	var room: Room
	if action == "host":
		if _rooms.size() >= MAX_ROOMS:
			_tell(peer, "THE SERVER IS FULL — TRY AGAIN LATER")  # i18n
			return
		if not guard.can_host(peer):
			_tell(peer, "TOO MANY NEW GAMES — TRY AGAIN IN A MINUTE")  # i18n
			return
		room = Room.new()
		room.code = _new_code()
		# The usual settings. An app from before micro (caps < CAPS_MICRO) keeps the old ones,
		# which it can show.
		room.tuning = tuning()
		if int(_caps.get(peer, 0)) >= CAPS_MICRO:
			var usual := room.tuning.usual_settings()
			room.duration_s = usual["duration_s"]
			room.pilots = usual["pilots"]
			room.ai_skill = usual["ai_skill"]
			room.goal = usual["goal"]
			room.race_target = usual["race_target"]
			room.size_id = usual["size"]
			room.late_join = usual["late_join"]
			room.want_powers = usual["powers"]
		_rooms[room.code] = room
		log_line("room %s opened" % room.code)
	elif action == "join":
		code = code.to_upper().strip_edges()
		if not _rooms.has(code):
			if guard.codes_paused():
				_tell(peer, "TOO MANY TRIES — WAIT A MINUTE AND TRY AGAIN")  # i18n
			else:
				_tell(peer, "NO GAME WITH CODE %s" % code if code.length() == CODE_LEN else "CODES HAVE 4 LETTERS")  # i18n
			if not guard.bad_code(peer): # counted during a pause too, or guessing would be free then
				_kick(peer)
			return
		room = _rooms[code]
	else:
		return

	if device_id != "" and room.removed.has(device_id):
		_tell(peer, "THE HOST REMOVED YOU FROM THIS GAME")  # i18n
		return

	# A phone that was here before (same device) gets its old slot back.
	var slot := -1
	var newcomer_in_match := false
	var took_over := false
	for s in room.players.keys():
		if str(room.players[s]["device"]) == device_id and device_id != "":
			slot = int(s)
			break
	if slot == -1:
		if room.size_id == UniverseManager.SIZE_MICRO and int(_caps.get(peer, 0)) < CAPS_MICRO:
			_tell(peer, "UPDATE HOPERNOVA TO JOIN THIS GAME")  # i18n
			return
		if room.state == "playing" and room.tuning.needs_new_apps() and int(_caps.get(peer, 0)) < CAPS_TUNING:
			_tell(peer, "UPDATE HOPERNOVA TO JOIN THIS GAME")  # i18n
			return
		if room.powers != null and int(_caps.get(peer, 0)) < CAPS_POWERS:
			_tell(peer, "UPDATE HOPERNOVA TO JOIN THIS GAME")  # i18n
			return
		newcomer_in_match = room.state == "playing"
		if room.state == "playing" and not room.late_join:
			_tell(peer, "THAT GAME HAS ALREADY STARTED")  # i18n
			return
		if room.legacy_ai < 0 and _human_count(room) >= room.pilots:
			_tell(peer, "THAT GAME IS FULL")  # i18n
			return
		if room.state == "lobby":
			var spots := Factions.MAX if room.legacy_ai >= 0 else mini(room.pilots, Factions.MAX)
			while room.players.size() >= spots and not _ai_slots(room).is_empty():
				_drop_one_bot(room) # people come before AI pilots
		elif not _ai_slots(room).is_empty():
			slot = _take_over_bot(room, peer, player_name, device_id, _slot_left_by(room, device_id))
			took_over = slot != -1
		if slot == -1:
			if room.players.size() >= Factions.MAX:
				_tell(peer, "THAT GAME IS FULL")  # i18n
				return
			for s in range(Factions.MAX):
				if not room.players.has(s):
					slot = s
					break
			room.players[slot] = {"name": player_name, "device": device_id, "peer": peer,
				"x": 0.0, "y": 0.0, "vx": 0.0, "vy": 0.0, "pos_ms": 0, "away_ms": 0, "left": false, "seen_over": true,
				"ai": false, "ship": ShipCatalog.DEFAULT, "look_set": false}
			room.players[slot]["color"] = _free_color(room, slot, slot)
			if room.state == "playing":
				_use_room(room)
				room.spawn_cluster[slot] = _pick_spawn(room)
	else:
		var old_peer := int(room.players[slot]["peer"])
		var seat_run := int(room.players[slot].get("run", 0))
		var me: Dictionary = _runs.get(peer, {})
		var other_tab := old_peer != 0 and old_peer != peer and seat_run != 0 \
				and not me.is_empty() and int(me["run"]) != seat_run
		if other_tab and bool(me["back"]):
			# The same player went on in another tab: only a person's choice moves the seat,
			# or the two tabs would take it from each other for ever.
			_net.rpc_id(peer, "_zf_elsewhere")
			return
		if old_peer != 0 and old_peer != peer:
			_peer_room.erase(old_peer) # its old link is dead; this one replaces it
			guard.set_in_room(old_peer, false) # and is dropped if it stays on, like any idle one
			if other_tab and int(_caps.get(old_peer, 0)) >= CAPS_RUN:
				_net.rpc_id(old_peer, "_zf_elsewhere")
		room.players[slot]["peer"] = peer
		room.players[slot]["name"] = player_name
		room.players[slot]["away_ms"] = 0
		room.players[slot]["left"] = false
	room.players[slot]["name"] = _unique_name(room, slot, player_name)
	room.players[slot]["caps"] = int(_caps.get(peer, 0))
	room.players[slot]["run"] = int(_runs.get(peer, {}).get("run", 0))
	if newcomer_in_match:
		stats.late_join(took_over)
	_peer_room[peer] = room.code
	guard.set_in_room(peer, true)
	room.touched_ms = GameClock.msec()
	if _human_count(room) == 1 or not room.players.has(room.host_slot) or _is_ai(room, room.host_slot):
		_set_host(room, slot) # a new room, or its host is long gone
	log_line("room %s: slot %d joined (%d players)" % [room.code, slot, room.players.size()])

	_net.rpc_id(peer, "_cl_joined", room.code, slot)
	_send_lobby(room)
	if room.state == "playing":
		_net.rpc_id(peer, "_cl_start", _start_info(room, slot))
	elif not bool(room.players[slot].get("seen_over", true)) and not room.last_ranking.is_empty():
		# The match ended while this phone was away: it still gets the results.
		room.players[slot]["seen_over"] = true
		_net.rpc_id(peer, "_cl_over", room.last_ranking)
	_net.rpc_id(peer, "_cl_tick", _remaining_ms(room), _away_slots(room))


## The link dropped without a goodbye: keep the slot, the phone will most likely be back.
func on_peer_left(peer: int) -> void:
	_caps.erase(peer)
	_runs.erase(peer)
	_detach(peer, false)


## A phone tells what it understands (see _caps).
func on_caps(peer: int, level: int) -> void:
	_caps[peer] = clampi(level, 0, 9)


## A game says, before each hello, which running copy of itself it is (any number, new at each
## start), and whether it comes back by itself after a lost link or a player asked to join.
func on_run(peer: int, run: int, back: bool) -> void:
	_runs[peer] = {"run": run, "back": back}


## Could this be a room code? Right length, consonant + vowel twice.
static func is_code(code: String) -> bool:
	if code.length() != CODE_LEN:
		return false
	for i in range(CODE_LEN):
		if not (CODE_CONSONANTS if i % 2 == 0 else CODE_VOWELS).contains(code[i]):
			return false
	return true


## The player pressed LEAVE.
func on_leave(peer: int) -> void:
	_detach(peer, true)


func _detach(peer: int, explicit: bool) -> void:
	if not _peer_room.has(peer):
		return
	var code: String = _peer_room[peer]
	_peer_room.erase(peer)
	guard.set_in_room(peer, false)
	if not _rooms.has(code):
		return
	var room: Room = _rooms[code]
	var slot := _slot_of(room, peer)
	if slot < 0:
		return
	if explicit and room.state == "lobby":
		room.players.erase(slot) # nothing of theirs on the board yet
	else:
		room.players[slot]["peer"] = 0 # keeps the slot (and, in a match, its planets)
		room.players[slot]["away_ms"] = GameClock.msec()
		room.players[slot]["left"] = explicit
		if explicit and room.powers != null:
			room.powers.drop(slot)
		if explicit and room.open and _human_count(room) > 1:
			_hand_to_bot(room, slot) # the seat is free for the next one
	log_line("room %s: slot %d %s" % [code, slot, "left" if explicit else "dropped out"])
	if _human_count(room) == 0 or _everyone_left(room):
		_close(room) # only AI pilots would be left playing
		return
	if explicit and room.host_slot == slot:
		_pass_host(room)
	_send_lobby(room)


## Hands the host role to a connected player, if there is one.
func _pass_host(room: Room) -> void:
	for s in _sorted_slots(room):
		if int(room.players[s]["peer"]) != 0:
			_set_host(room, int(s))
			return


## A game is open because its host said so: a new host decides anew. Where games are usually
## open (usual_open), an open one stays open, if the new host's phone can show and change that.
func _set_host(room: Room, slot: int) -> void:
	if room.host_slot != slot:
		room.host_slot = slot
		room.open = room.open and _usually_open() and int(room.players[slot].get("caps", 0)) >= CAPS_OPEN


func _usually_open() -> bool:
	return tuning().yes("open_games") and tuning().yes("usual_open")


## The host opens the game to everyone, or closes it again, at any time.
func on_open(peer: int, on: bool) -> void:
	var room := _room_of(peer)
	if room == null or _slot_of(room, peer) != room.host_slot or room.open == on:
		return
	if on and not tuning().yes("open_games"):
		return
	room.open = on
	room.opened_ms = GameClock.msec()
	log_line("room %s: %s" % [room.code, "open to everyone" if on else "friends only"])
	_send_lobby(room)


## The host sends a player away, in the lobby or in a match. The phone's link is cut; when it
## tries to come back it hears why (so this works with every older game too).
func on_remove(peer: int, slot: int) -> void:
	var room := _room_of(peer)
	if room == null or _slot_of(room, peer) != room.host_slot or slot == room.host_slot:
		return
	if not room.players.has(slot) or _is_ai(room, slot):
		return
	var gone := int(room.players[slot]["peer"])
	var device := str(room.players[slot]["device"])
	if device != "":
		room.removed[device] = true
	if room.state == "playing":
		if room.powers != null:
			room.powers.drop(slot)
		_hand_to_bot(room, slot, false)
	else:
		room.players.erase(slot)
	log_line("room %s: slot %d removed by the host" % [room.code, slot])
	if gone != 0:
		_peer_room.erase(gone)
		guard.set_in_room(gone, false)
		guard.kicked[gone] = "removed by the host"
		_kick(gone)
	_send_lobby(room)


## The games anyone may join, the best first: those waiting to start, then those with the most
## people, then the newest. No names and no device ids, only what there is to choose by.
func open_games() -> Array:
	var now := tuning()
	if not now.yes("open_games"):
		return []
	var rows: Array = []
	for r in _rooms.values():
		var room := r as Room
		var people := _human_count(room)
		if not room.open or not _host_connected(room) or people >= room.pilots:
			continue
		var playing := room.state == "playing"
		if playing and (not room.late_join or _remaining_ms(room) < now.ms("open_games_left_s") \
				or (_ai_slots(room).is_empty() and room.players.size() >= Factions.MAX)):
			continue
		rows.append({"code": room.code, "goal": room.goal, "race_target": race_target_of(room), "size": room.size_id,
			"people": people, "pilots": room.pilots, "playing": playing, "duration_s": room.duration_s,
			"left_s": int(_remaining_ms(room) / 1000), "at": room.opened_ms})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["playing"] != b["playing"]:
			return b["playing"]
		if a["people"] != b["people"]:
			return a["people"] > b["people"]
		return a["at"] > b["at"])
	rows = rows.slice(0, now.count("open_games_shown"))
	for row in rows:
		row.erase("at")
	return rows


## A phone on the friends screen asks what it could join.
func on_games(peer: int) -> void:
	guard.ensure(peer)
	if guard.can_ask_games(peer):
		_net.rpc_id(peer, "_zb_games", {"on": tuning().yes("open_games"), "games": open_games(),
			"usual": _usually_open(), "again_s": tuning().count("open_games_again_s")})


## The host changed the match settings in the lobby: everyone sees them. This is the old
## phones' form (length, AI pilots wanted, skill); new ones send a dictionary (on_settings_v2).
func on_settings(peer: int, duration_s: int, ai_count: int, ai_skill: int) -> void:
	var room := _host_room(peer)
	if room == null:
		return
	_apply_settings(room, duration_s, ai_count, ai_skill)
	_after_settings(room)


## {duration_s, pilots, ai_skill, goal, race_target, size, late_join}; missing keys stay.
func on_settings_v2(peer: int, settings: Dictionary) -> void:
	var room := _host_room(peer)
	if room == null:
		return
	_apply_settings_v2(room, settings)
	_after_settings(room)


func _host_room(peer: int) -> Room:
	var room := _room_of(peer)
	if room == null or room.state != "lobby" or _slot_of(room, peer) != room.host_slot:
		return null
	return room


func _after_settings(room: Room) -> void:
	# More AI pilots in the lobby (from the last match) than spots: the extra ones go now.
	while _ai_slots(room).size() > ai_wanted(room):
		_drop_one_bot(room)
	_send_lobby(room)


func _apply_settings(room: Room, duration_s: int, ai_count: int, ai_skill: int) -> void:
	room.duration_s = duration_s if DURATIONS.has(duration_s) else DEFAULT_DURATION
	room.legacy_ai = clampi(ai_count, 0, Factions.MAX - 1)
	room.pilots = clampi(_human_count(room) + room.legacy_ai, 1, Factions.MAX)
	room.ai_skill = clampi(ai_skill, 0, MatchBot.SKILL_NAMES.size() - 1)


func _apply_settings_v2(room: Room, s: Dictionary) -> void:
	if s.size() > 16:
		return # not from a phone of ours
	room.legacy_ai = -1
	if s.has("duration_s"):
		var d := int(s["duration_s"]) if (s["duration_s"] is int or s["duration_s"] is float) else 0
		room.duration_s = d if DURATIONS.has(d) else DEFAULT_DURATION
	if s.has("pilots") and (s["pilots"] is int or s["pilots"] is float):
		room.pilots = clampi(int(s["pilots"]), maxi(PILOTS_MIN, _human_count(room)), Factions.MAX)
	if s.has("ai_skill") and (s["ai_skill"] is int or s["ai_skill"] is float):
		room.ai_skill = clampi(int(s["ai_skill"]), 0, MatchBot.SKILL_NAMES.size() - 1)
	if s.has("goal") and s["goal"] is String and GOALS.has(s["goal"]):
		room.goal = s["goal"]
	if s.has("race_target") and (s["race_target"] is int or s["race_target"] is float) and RACE_TARGETS.has(int(s["race_target"])):
		room.race_target = int(s["race_target"])
	if s.has("size") and (s["size"] is int or s["size"] is float):
		var size_id := clampi(int(s["size"]), 0, UniverseManager.SIZES.size() - 1)
		if size_id == UniverseManager.SIZE_MICRO and not _all_know_micro(room):
			var host_peer := int(room.players.get(room.host_slot, {}).get("peer", 0))
			if host_peer != 0:
				_tell(host_peer, "SOMEONE HERE NEEDS THE LATEST HOPERNOVA FOR MICRO")  # i18n
		else:
			room.size_id = size_id
	if s.has("late_join") and s["late_join"] is bool:
		room.late_join = s["late_join"]
	if s.has("powers") and s["powers"] is bool:
		room.want_powers = s["powers"]


## Powers need every person's phone to know them; an older one turns them off for the room.
func _powers_on(room: Room) -> bool:
	return room.want_powers and _all_know_powers(room)


func _all_know_powers(room: Room) -> bool:
	return _all_know(room, CAPS_POWERS)


func _all_know(room: Room, level: int) -> bool:
	return _human_slots(room).all(func(s: int) -> bool: return int(room.players[s].get("caps", 0)) >= level)


## The numbers as they are in the file now. A file that cannot be read changes nothing.
func tuning() -> MatchTuning:
	var text := MatchTuning.read_text(tuning_path)
	if text == _tuning_text:
		return _tuning
	_tuning_text = text
	var values: Variant = MatchTuning.parse(text)
	if values == null:
		log_line("tuning: the file cannot be read (a comma, quote or bracket is wrong); the numbers stay as they were")
		return _tuning
	_tuning = MatchTuning.from_values(MatchTuning.with_machine(values, MatchTuning.machine_opens_all()))
	for wrong in _tuning.problems:
		log_line("tuning: left out, %s" % wrong)
	log_line("tuning: new matches have %s" % (str(_tuning.changed()) if not _tuning.changed().is_empty() else "the usual numbers"))
	return _tuning


## Whether every person in the room has a phone that knows the MICRO universe.
func _all_know_micro(room: Room) -> bool:
	for s in _human_slots(room):
		var p := int(room.players[s]["peer"])
		if p != 0 and int(_caps.get(p, 0)) < CAPS_MICRO:
			return false
	return true


## How many AI pilots the match starts with: the spots people leave free.
func ai_wanted(room: Room) -> int:
	var free := Factions.MAX - _human_count(room)
	if room.legacy_ai >= 0:
		return clampi(room.legacy_ai, 0, free)
	return clampi(room.pilots - _human_count(room), 0, free)


func _settings_of(room: Room) -> Dictionary:
	return {"duration_s": room.duration_s, "ai_count": ai_wanted(room), "ai_skill": room.ai_skill,
		"pilots": room.pilots, "goal": room.goal, "race_target": room.race_target,
		"size": room.size_id, "late_join": room.late_join,
		"powers": room.want_powers, "powers_ok": _all_know_powers(room),
		"open": room.open, "open_ok": tuning().yes("open_games"),
		"usual": room.tuning.usual_settings()}


func on_start(peer: int, duration_s: int, ai_count: int, ai_skill: int) -> void:
	var room := _host_room(peer)
	if room == null:
		return
	_apply_settings(room, duration_s, ai_count, ai_skill)
	_start(room, peer)


func on_start_v2(peer: int, settings: Dictionary) -> void:
	var room := _host_room(peer)
	if room == null:
		return
	_apply_settings_v2(room, settings)
	_start(room, peer)


## Switches the torus to this room's universe size (rooms can differ; one runs at a time).
func _use_room(room: Room) -> void:
	UniverseManager.use_size(room.size_id)


func _start(room: Room, peer: int) -> void:
	var playing := 0
	for r in _rooms.values():
		if (r as Room).state == "playing":
			playing += 1
	if playing >= ServerGuard.MAX_PLAYING:
		_tell(peer, "THE SERVER IS BUSY — TRY AGAIN IN A FEW MINUTES")  # i18n
		return
	_fill_bots(room)
	room.tuning = tuning()
	if room.tuning.needs_new_apps() and not _all_know(room, CAPS_TUNING):
		room.tuning = room.tuning.for_old_apps()
		log_line("room %s: an older game is in it, so what phones show stays as usual" % room.code)
	room.seed_val = _rng.randi() & 0x7fffffff
	room.gen = UniverseGenerator.new()
	room.gen.generate_sized(room.seed_val, room.size_id)
	room.planet_owner = PackedInt32Array()
	room.planet_owner.resize(room.gen.planets.size())
	room.planet_owner.fill(Factions.NONE)
	room.beacon_owner = PackedInt32Array()
	room.beacon_owner.resize(room.gen.clusters.size())
	room.beacon_owner.fill(Factions.NONE)
	room.cluster_owner = room.beacon_owner.duplicate()
	room.trap_charge.clear()
	room.trap_ms.clear()
	room.trap_rest_until.clear()
	room.trap_loop_ms.clear()
	room.guarded_ms.clear()
	for c in room.gen.clusters:
		if int(c.get("trap", -1)) >= 0:
			room.trap_charge[int(c["trap"])] = 0
	room.spawn_cluster.clear()
	for s in _sorted_slots(room):
		room.spawn_cluster[s] = _pick_spawn(room)
	room.bots.clear()
	for s in _ai_slots(room):
		var centre := room.gen.clusters[int(room.spawn_cluster[s])]["center"] as Vector3
		room.bots[s] = MatchBot.new(int(s), room.tuning.ai_skill(room.ai_skill), centre)
		_sync_bot(room, room.bots[s])
	room.powers = MatchPowers.new(self, room) if _powers_on(room) else null
	room.state = "playing"
	if duration_override > 0:
		room.duration_s = duration_override
	room.ends_ms = GameClock.msec() + room.duration_s * 1000
	room.started_ms = GameClock.msec()
	stats.match_started(_connected_count(room), room.bots.size(), room.goal, room.size_id)
	log_line("room %s: match started, %d players (%d AI, skill %d), %d s, %d clusters, goal %s%s, late joiners %s" % [room.code,
		room.players.size(), room.bots.size(), room.ai_skill, room.duration_s, room.gen.clusters.size(), room.goal,
		" %d" % race_target_of(room) if room.goal == GOAL_RACE else "", "yes" if room.late_join else "no"])
	for s in room.players.keys():
		var p: int = room.players[s]["peer"]
		if p != 0:
			_net.rpc_id(p, "_cl_start", _start_info(room, int(s)))


func _start_info(room: Room, slot: int) -> Dictionary:
	var info := {
		"seed": room.seed_val,
		"slot": slot,
		"remaining_ms": maxi(0, room.ends_ms - GameClock.msec()),
		"duration_s": room.duration_s,
		"goal": room.goal,
		"race_target": race_target_of(room),
		"size": room.size_id,
		"ai_skill": room.ai_skill,
		"share": room.tuning.num("capture_share"),
		"beacon_needed": true,
		"tuning": room.tuning.for_app(),
		"spawn_cluster": int(room.spawn_cluster.get(slot, 0)),
		"planet_count": room.gen.planets.size(),
		"cluster_count": room.gen.clusters.size(),
		"planet_owners": room.planet_owner,
		"beacon_owners": room.beacon_owner,
		"cluster_owners": room.cluster_owner,
		"trap_charge": room.trap_charge,
		"players": _player_list(room),
	}
	if room.powers != null:
		info["powers"] = room.powers.picture(slot)
	return info


## The race goal, never more than the universe has clusters.
func race_target_of(room: Room) -> int:
	return mini(room.race_target, room.gen.clusters.size()) if room.gen else room.race_target


## Spreads players out: each new one starts in the cluster furthest from everyone else's.
## The emptiest cluster, and of those the one farthest from where others start. Once every
## cluster has someone (a MICRO universe has only 2), they fill up evenly.
func _pick_spawn(room: Room) -> int:
	var taken: Array = room.spawn_cluster.values()
	if taken.is_empty():
		return 0
	var count := {}
	for t in taken:
		count[int(t)] = int(count.get(int(t), 0)) + 1
	var least := taken.size()
	for c in room.gen.clusters:
		least = mini(least, int(count.get(int(c["id"]), 0)))
	var best := 0
	var best_d := -1.0
	for c in room.gen.clusters:
		var cid := int(c["id"])
		if int(count.get(cid, 0)) != least:
			continue
		var nearest := INF
		for t in taken:
			nearest = minf(nearest, UniverseManager.wrapped_dist(c["center"] as Vector3, room.gen.clusters[int(t)]["center"] as Vector3))
		if nearest > best_d:
			best_d = nearest
			best = cid
	return best


# --- Play ----------------------------------------------------------------------------

func on_claim(peer: int, planet_id: int) -> void:
	var room := _room_of(peer)
	if room != null:
		_claim(room, _slot_of(room, peer), planet_id)


func bot_claim(room: Room, slot: int, planet_id: int) -> void:
	_claim(room, slot, planet_id)


func _claim(room: Room, slot: int, planet_id: int) -> void:
	if room.state != "playing" or planet_id < 0 or planet_id >= room.planet_owner.size():
		return
	if slot < 0 or room.planet_owner[planet_id] == slot:
		return
	var pd: Dictionary = room.gen.planets[planet_id]
	var cid := int(pd["cluster_id"])
	var reach := float(pd["radius"]) + float(pd["gravity_range"]) + CLAIM_SLACK
	if not _near(room, slot, pd["pos"] as Vector3, reach) or (room.powers != null and room.powers.shut_for(slot, cid)):
		return
	var defender := defender_of(room, planet_id, slot)
	if defender != Factions.NONE:
		var p := int(room.players[slot]["peer"])
		if p != 0 and int(_caps.get(p, 0)) >= 1:
			_net.rpc_id(p, "_xu_defended", planet_id, defender)
		_tell_guard(room, defender, planet_id, slot)
		return
	room.planet_owner[planet_id] = slot
	_broadcast(room, func(p: int) -> void: _net.rpc_id(p, "_cl_planet", planet_id, slot))
	_refresh_cluster(room, cid)


## The owner hears that its ship stopped someone.
func _tell_guard(room: Room, defender: int, planet_id: int, by: int) -> void:
	var p := int(room.players[defender]["peer"])
	if p == 0 or int(_caps.get(p, 0)) < CAPS_GUARDED:
		return
	var key := Vector2i(planet_id, by)
	var now := GameClock.msec()
	if now - int(room.guarded_ms.get(key, -100000)) < GUARDED_GAP_MS:
		return
	room.guarded_ms[key] = now
	_net.rpc_id(p, "_xx_guarded", planet_id, by)


## A planet's owner inside its gravity (or near it with a wide guard) defends it: nobody else can take it then. Returns
## the defender's slot, or Factions.NONE. People count while their position is fresh; AI
## pilots always report.
func defender_of(room: Room, planet_id: int, by_slot: int) -> int:
	var owner := room.planet_owner[planet_id]
	if owner == Factions.NONE or owner == by_slot or not room.players.has(owner):
		return Factions.NONE
	var pl: Dictionary = room.players[owner]
	var ai := bool(pl.get("ai", false))
	if not ai and int(pl["peer"]) == 0:
		return Factions.NONE
	if int(pl["pos_ms"]) == 0 or GameClock.msec() - int(pl["pos_ms"]) > STALE_POS_MS:
		return Factions.NONE
	var pd: Dictionary = room.gen.planets[planet_id]
	if not _near(room, owner, pd["pos"] as Vector3, float(pd["radius"]) + float(pd["gravity_range"])) \
			and not (room.powers != null and room.powers.guards_planet(owner, planet_id)):
		return Factions.NONE
	return owner


## A phone drew a well: the others get it, so it pulls their ships as well.
func on_well(peer: int, x: float, y: float, loop_r: float, life: float, radius_mult: float) -> void:
	var room := _room_of(peer)
	if room == null or room.state != "playing":
		return
	var slot := _slot_of(room, peer)
	if slot < 0 or not (is_finite(x) and is_finite(y) and is_finite(loop_r) and is_finite(life) and is_finite(radius_mult)):
		return
	var now := GameClock.msec()
	if now - int(room.well_ms.get(slot, -100000)) < WELL_MIN_MS:
		return
	if not _near(room, slot, Vector3(x, y, 0.0), WELL_SLACK):
		return
	room.well_ms[slot] = now
	loop_r = clampf(loop_r, 0.5, WELL_MAX_LOOP_R)
	life = clampf(life, 0.5, WELL_MAX_LIFE)
	radius_mult = clampf(radius_mult, 1.0, 2.0)
	for s in room.players.keys():
		var p := int(room.players[s]["peer"])
		if int(s) != slot and p != 0 and int(_caps.get(p, 0)) >= 1:
			_net.rpc_id(p, "_xw_well", slot, x, y, loop_r, life, radius_mult)


func on_beacon(peer: int, cluster_id: int) -> void:
	var room := _room_of(peer)
	if room != null:
		_beacon(room, _slot_of(room, peer), cluster_id)


func bot_beacon(room: Room, slot: int, cluster_id: int) -> void:
	_beacon(room, slot, cluster_id)


func _beacon(room: Room, slot: int, cluster_id: int) -> void:
	if room.state != "playing" or cluster_id < 0 or cluster_id >= room.beacon_owner.size():
		return
	if slot < 0 or room.beacon_owner[cluster_id] == slot:
		return
	if not _near(room, slot, room.gen.clusters[cluster_id]["beacon_pos"] as Vector3, BEACON_SLACK):
		return
	if room.powers != null and room.powers.shut_for(slot, cluster_id):
		return
	room.beacon_owner[cluster_id] = slot
	_broadcast(room, func(p: int) -> void: _net.rpc_id(p, "_cl_beacon", cluster_id, slot))
	_refresh_cluster(room, cluster_id)


## Relics and powers, in a match that has them.
func on_relic(peer: int, what: int, id: int) -> void:
	var room := _room_of(peer)
	var slot := _slot_of(room, peer) if room != null else -1
	if slot >= 0 and room.state == "playing" and room.powers != null:
		room.powers.on_relic(slot, what, id)


func on_power(peer: int, kind: int, at: int = -1) -> void:
	var room := _room_of(peer)
	var slot := _slot_of(room, peer) if room != null else -1
	if slot >= 0 and room.state == "playing" and room.powers != null:
		room.powers.use(slot, kind, at)


## A phone went all the way round a trap planet. The server keeps the count, so everyone
## sees the same one: each loop heats it a stage, the TRAP_LOOPS-th blows it up and the
## cluster goes back to nobody (UniverseManager.apply_trap_state does the same on phones).
func on_trap_loop(peer: int, planet_id: int) -> void:
	var room := _room_of(peer)
	if room != null:
		_trap_loop(room, _slot_of(room, peer), planet_id)


func _trap_loop(room: Room, slot: int, planet_id: int) -> void:
	if room.state != "playing" or slot < 0 or not room.trap_charge.has(planet_id):
		return
	var charge := int(room.trap_charge[planet_id])
	if charge < 0:
		return # resting after a supernova
	var now := GameClock.msec()
	if now - int(room.trap_loop_ms.get(slot, -100000)) < int(PlanetEffects.TRAP_MIN_LOOP_S * 1000.0):
		return
	var pd: Dictionary = room.gen.planets[planet_id]
	# A loop drawn round it counts from as far away as one round a beacon.
	if not _near(room, slot, pd["pos"] as Vector3, maxf(PlanetEffects.trap_reach(pd) + CLAIM_SLACK, BEACON_SLACK)):
		return
	room.trap_loop_ms[slot] = now
	room.trap_ms[planet_id] = now
	charge += 1
	if charge < PlanetEffects.TRAP_LOOPS:
		room.trap_charge[planet_id] = charge
		_broadcast(room, func(p: int) -> void: _net.rpc_id(p, "_tr_state", planet_id, charge, slot))
		return
	var cid := int(pd["cluster_id"])
	for pid in (room.gen.clusters[cid]["planet_ids"] as Array):
		room.planet_owner[int(pid)] = Factions.NONE
	var prev := room.cluster_owner[cid]
	room.beacon_owner[cid] = Factions.NONE
	room.cluster_owner[cid] = Factions.NONE
	room.trap_charge[planet_id] = PlanetEffects.TRAP_RESTING
	room.trap_rest_until[planet_id] = now + int(room.tuning.num("trap_rest_s") * 1000.0)
	log_line("room %s: slot %d set off the supernova in cluster %d (was slot %d's)" % [room.code, slot, cid, prev])
	_broadcast(room, func(p: int) -> void: _net.rpc_id(p, "_tr_state", planet_id, PlanetEffects.TRAP_LOOPS, slot))


## Traps left alone cool a stage at a time; resting ones wake up.
func _cool_traps(room: Room, now: int) -> void:
	for pid in room.trap_charge.keys():
		var charge := int(room.trap_charge[pid])
		var next := charge
		if charge < 0:
			if now >= int(room.trap_rest_until.get(pid, 0)):
				next = 0
		elif charge > 0 and now - int(room.trap_ms.get(pid, now)) >= int(room.tuning.num("trap_cool_s") * 1000.0):
			next = charge - 1
			room.trap_ms[pid] = now
		if next != charge:
			room.trap_charge[pid] = next
			var id := int(pid)
			_broadcast(room, func(p: int) -> void: _net.rpc_id(p, "_tr_state", id, next, Factions.NONE))


func on_pos(peer: int, x: float, y: float, vx: float, vy: float) -> void:
	var room := _room_of(peer)
	if room == null or room.state != "playing":
		return
	var slot := _slot_of(room, peer)
	if slot < 0 or not (is_finite(x) and is_finite(y) and is_finite(vx) and is_finite(vy)):
		return
	if absf(x) > POS_MAX or absf(y) > POS_MAX:
		return # not from a phone of ours; the others would get it as infinity
	_use_room(room)
	var at := UniverseManager.wrap_pos(Vector3(x, y, 0.0))
	var pl: Dictionary = room.players[slot]
	pl["x"] = at.x
	pl["y"] = at.y
	pl["vx"] = clampf(vx, -200.0, 200.0)
	pl["vy"] = clampf(vy, -200.0, 200.0)
	pl["pos_ms"] = GameClock.msec()


## A claim must come from close to the thing claimed (by the phone's last report).
func _near(room: Room, slot: int, target: Vector3, reach: float) -> bool:
	var pl: Dictionary = room.players[slot]
	if int(pl["pos_ms"]) == 0:
		return false
	var here := Vector3(float(pl["x"]), float(pl["y"]), 0.0)
	_use_room(room)
	return UniverseManager.wrapped_dist(here, Vector3(target.x, target.y, 0.0)) <= reach


func _refresh_cluster(room: Room, cid: int) -> void:
	# Captured by whoever holds the beacon AND 60% of the planets. It then stays theirs, even
	# with planets or the beacon lost, until someone else holds both: that takes it over.
	# UniverseManager._refresh_cluster_owner applies the same rule on every phone.
	var ids: Array = room.gen.clusters[cid]["planet_ids"]
	var owners := room.planet_owner
	var holder := UniverseManager.majority_owner(ids, UniverseManager.needed_for(ids.size(), room.tuning.num("capture_share")),
		func(pid: int) -> int: return owners[pid])
	var prev := room.cluster_owner[cid]
	if holder == Factions.NONE or holder != room.beacon_owner[cid] or holder == prev:
		return
	room.cluster_owner[cid] = holder
	if prev == Factions.NONE:
		log_line("room %s: slot %d captured cluster %d" % [room.code, holder, cid])
	else:
		log_line("room %s: slot %d took cluster %d from slot %d" % [room.code, holder, cid, prev])
	if room.powers != null:
		room.powers.captured(holder)
	var owner := holder
	var held := 0
	for c in room.cluster_owner:
		if c == owner:
			held += 1
	if room.goal == GOAL_RACE and held >= race_target_of(room):
		log_line("room %s: slot %d reached %d clusters" % [room.code, owner, held])
		_end_match(room) # the race is won
		return
	if held == room.cluster_owner.size():
		_end_match(room) # one player holds the whole universe


func tick(delta: float) -> void:
	var now := GameClock.msec()
	stats.tick(delta, live_stats)
	for peer in guard.idle_peers():
		_kick(int(peer))
	for code in _rooms.keys():
		var room: Room = _rooms[code]
		if room.state == "playing" and now >= room.ends_ms:
			_end_match(room)
		elif room.state == "playing":
			_cool_traps(room, now)
			if room.powers != null:
				room.powers.step(now)
		elif room.state == "lobby":
			_expire_away(room, now)
			if _rooms.has(code) and now - room.touched_ms > LOBBY_IDLE_MS:
				_close(room)
	_bot_timer -= delta
	if _bot_timer <= 0.0:
		_bot_timer += BOT_STEP
		if _bot_timer < 0.0:
			_bot_timer = BOT_STEP # the server stalled: no catch-up burst
		for code in _rooms.keys():
			var room: Room = _rooms[code]
			if room.state != "playing":
				continue
			_use_room(room)
			for b in room.bots.values():
				var bot := b as MatchBot
				bot.step(self, room, BOT_STEP)
				if room.state != "playing":
					break # a bot took the last cluster
				_sync_bot(room, bot)
	_tick_timer -= delta
	if _tick_timer <= 0.0:
		_tick_timer = TICK_INTERVAL
		for code in _rooms.keys():
			var room: Room = _rooms[code]
			var rem := _remaining_ms(room)
			var away := _away_slots(room)
			_broadcast(room, func(p: int) -> void: _net.rpc_id(p, "_cl_tick", rem, away))
	_ghost_timer -= delta
	if _ghost_timer > 0.0:
		return
	_ghost_timer = GHOST_INTERVAL
	for code in _rooms.keys():
		var room: Room = _rooms[code]
		if room.state != "playing":
			continue
		var data := PackedFloat32Array()
		for s in room.players.keys():
			var pl: Dictionary = room.players[s]
			if (int(pl["peer"]) == 0 and not bool(pl.get("ai", false))) or int(pl["pos_ms"]) == 0 or now - int(pl["pos_ms"]) > 3000:
				continue
			data.append_array([float(s), float(pl["x"]), float(pl["y"]), float(pl["vx"]), float(pl["vy"])])
		_broadcast(room, func(p: int) -> void: _net.rpc_id(p, "_cl_ghosts", data))


func _end_match(room: Room) -> void:
	stats.match_finished((GameClock.msec() - room.started_ms) / 1000.0)
	var ranking := _ranking(room)
	_record_match(room, ranking)
	# Slots and scores only: pilot names stay out of the log (the privacy notice says match
	# data is discarded when the match ends).
	var summary := []
	for r in ranking:
		summary.append("slot %d%s %d/%d" % [int(r["slot"]), " (AI)" if bool(r["ai"]) else "", int(r["clusters"]), int(r["planets"])])
	log_line("room %s: match over: %s" % [room.code, ", ".join(summary)])
	_broadcast(room, func(p: int) -> void: _net.rpc_id(p, "_cl_over", ranking))
	room.state = "lobby"
	room.powers = null
	room.bots.clear() # the AI pilots stay in the room for the rematch, but stop flying
	room.last_ranking = ranking
	room.touched_ms = GameClock.msec()
	# Players who said goodbye go; ones who only dropped out keep their slot for a while,
	# and get the results when they come back.
	for s in room.players.keys():
		var pl: Dictionary = room.players[s]
		if bool(pl.get("left", false)):
			room.players.erase(s)
		elif not bool(pl.get("ai", false)):
			pl["seen_over"] = int(pl["peer"]) != 0
			pl.erase("color_locked") # a taken-over AI colour is free to change in the lobby
	if _human_count(room) == 0:
		_close(room)
		return
	if not room.players.has(room.host_slot) or not _host_connected(room):
		if room.players.has(room.host_slot):
			_pass_host(room)
		else:
			_set_host(room, _human_slots(room)[0])
	_send_lobby(room)


## Lobby upkeep: forget phones that have been gone too long; hand over the host role when
## the host has been away a while and someone else is here.
func _expire_away(room: Room, now: int) -> void:
	var changed := false
	for s in room.players.keys():
		var pl: Dictionary = room.players[s]
		if bool(pl.get("ai", false)):
			continue
		if int(pl["peer"]) == 0 and now - int(pl.get("away_ms", 0)) > AWAY_GRACE_MS:
			room.players.erase(s)
			changed = true
	if _human_count(room) == 0:
		_close(room)
		return
	if room.players.has(room.host_slot):
		var host: Dictionary = room.players[room.host_slot]
		if int(host["peer"]) == 0 and now - int(host.get("away_ms", 0)) > HOST_AWAY_MS and _connected_count(room) > 0:
			_pass_host(room)
			changed = true
	else:
		_set_host(room, _human_slots(room)[0])
		changed = true
	if changed:
		_send_lobby(room)


func _remaining_ms(room: Room) -> int:
	return maxi(0, room.ends_ms - GameClock.msec()) if room.state == "playing" else 0


## Slots not here right now: disconnected, or (in a match) silent for a few seconds.
func _away_slots(room: Room) -> PackedInt32Array:
	var out := PackedInt32Array()
	var now := GameClock.msec()
	for s in _sorted_slots(room):
		var pl: Dictionary = room.players[s]
		if bool(pl.get("ai", false)):
			continue
		if int(pl["peer"]) == 0 or (room.state == "playing" and int(pl["pos_ms"]) != 0 and now - int(pl["pos_ms"]) > STALE_POS_MS):
			out.append(int(s))
	return out


func _ranking(room: Room) -> Array:
	var rows: Array = []
	for s in room.players.keys():
		var clusters := 0
		for c in room.cluster_owner:
			if c == int(s):
				clusters += 1
		var planets := 0
		for o in room.planet_owner:
			if o == int(s):
				planets += 1
		rows.append({"slot": int(s), "name": str(room.players[s]["name"]), "clusters": clusters, "planets": planets,
			"ai": bool(room.players[s].get("ai", false)), "color": _color_of(room, int(s)),
			"ship": str(room.players[s].get("ship", ShipCatalog.DEFAULT))})
	var first := "planets" if room.goal == GOAL_PLANETS else "clusters"
	var second := "clusters" if first == "planets" else "planets"
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a[first]) != int(b[first]):
			return int(a[first]) > int(b[first])
		return int(a[second]) > int(b[second]))
	return rows


# --- Leaderboard ---------------------------------------------------------------------

func load_board(path: String) -> void:
	board_path = path
	if path == "" or not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return
	_board = parsed
	_board_sorted = false
	for dev in _board.keys():
		if not _board[dev] is Dictionary:
			_board.erase(dev)
		elif not PlayerIdentity.is_made_up(str(_board[dev].get("name", "")), true):
			_board[dev]["name"] = PlayerIdentity.name_for(str(dev)) # kept before names were checked


func _record_match(room: Room, ranking: Array) -> void:
	var contested := ranking.size() >= 2
	for i in range(ranking.size()):
		var r: Dictionary = ranking[i]
		var dev := str(room.players[int(r["slot"])]["device"])
		if dev == "":
			continue
		var e: Dictionary = _board.get(dev, {"name": "", "matches": 0, "wins": 0, "clusters": 0, "planets": 0, "best": 0})
		e["name"] = str(r["name"])
		e["matches"] = int(e["matches"]) + 1
		e["clusters"] = int(e["clusters"]) + int(r["clusters"])
		e["planets"] = int(e["planets"]) + int(r["planets"])
		e["best"] = maxi(int(e["best"]), int(r["clusters"]))
		# A win needs a rival, and something on the board.
		if i == 0 and contested and (int(r["clusters"]) > 0 or int(r["planets"]) > 0):
			e["wins"] = int(e["wins"]) + 1
		_board[dev] = e
	_board_sorted = false
	_trim_board()
	_save_board()


## Keeps the board under BOARD_MAX pilots: the ones with the fewest matches go first.
func _trim_board() -> void:
	if _board.size() <= BOARD_MAX:
		return
	var devs: Array = _board.keys()
	devs.sort_custom(func(a: String, b: String) -> bool: return int(_board[a]["matches"]) < int(_board[b]["matches"]))
	for i in range(_board.size() - BOARD_MAX):
		_board.erase(devs[i])


func _save_board() -> void:
	if board_path == "":
		return
	var tmp := board_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		log_line("cannot write the leaderboard to %s" % tmp)
		return
	f.store_string(JSON.stringify(_board))
	f.close()
	DirAccess.rename_absolute(tmp, board_path)


func on_board(peer: int, device_id: String) -> void:
	guard.ensure(peer)
	if not guard.can_ask_board(peer):
		return
	_sort_board()
	var out: Array = _board_rows.slice(0, BOARD_ROWS)
	var mine := int(_board_place.get(device_id, -1)) if device_id != "" else -1
	if mine >= 0:
		var me: Dictionary = (_board_rows[mine] as Dictionary).duplicate()
		me["me"] = true
		if mine < out.size():
			out[mine] = me
		else:
			out.append(me)
	_net.rpc_id(peer, "_cl_board", out)


func _sort_board() -> void:
	if _board_sorted:
		return
	_board_sorted = true
	var rows: Array = []
	for dev in _board.keys():
		var e: Dictionary = _board[dev]
		rows.append({"name": str(e["name"]), "matches": int(e["matches"]), "wins": int(e["wins"]),
			"clusters": int(e["clusters"]), "planets": int(e["planets"]), "best": int(e["best"]),
			"me": false, "dev": str(dev)})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["clusters"]) != int(b["clusters"]):
			return int(a["clusters"]) > int(b["clusters"])
		if int(a["wins"]) != int(b["wins"]):
			return int(a["wins"]) > int(b["wins"])
		return int(a["planets"]) > int(b["planets"]))
	_board_place.clear()
	for i in range(rows.size()):
		rows[i]["rank"] = i + 1
		_board_place[rows[i]["dev"]] = i
		rows[i].erase("dev") # device ids never leave the server
	_board_rows = rows


func _close(room: Room) -> void:
	room.powers = null # they point at each other, so they would never be freed
	if room.state == "playing":
		stats.match_finished((GameClock.msec() - room.started_ms) / 1000.0)
		room.state = "lobby"
	for s in room.players.keys():
		var p := int(room.players[s]["peer"])
		if p != 0:
			_peer_room.erase(p)
			guard.set_in_room(p, false)
	_rooms.erase(room.code)
	log_line("room %s closed" % room.code)


## What the dashboard shows of the server right now: counts, no names, no device ids, and no
## room codes (a code lets anyone join) but those of the games their hosts opened to everyone.
func live_stats() -> Dictionary:
	var matches: Array = []
	var lobbies := 0
	var in_lobbies := 0
	var online := 0
	for r in _rooms.values():
		var room := r as Room
		var here := _connected_count(room)
		online += here
		if room.state == "playing":
			matches.append({"people": here, "away": _human_count(room) - here, "ai": room.bots.size(),
				"goal": room.goal, "race_target": race_target_of(room) if room.goal == GOAL_RACE else 0,
				"size": room.size_id, "duration_s": room.duration_s,
				"remaining_s": int(_remaining_ms(room) / 1000)})
		else:
			lobbies += 1
			in_lobbies += here
	# Longest-running first, so the list does not reshuffle between refreshes.
	matches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["duration_s"]) - int(a["remaining_s"]) > int(b["duration_s"]) - int(b["remaining_s"]))
	return {"matches": matches, "lobbies": lobbies, "people_in_lobbies": in_lobbies, "people_online": online,
		"open_on": tuning().yes("open_games"), "open_games": open_games()}


# --- Helpers -------------------------------------------------------------------------

func _send_lobby(room: Room) -> void:
	var list := _player_list(room)
	var settings := _settings_of(room)
	_broadcast(room, func(p: int) -> void: _net.rpc_id(p, "_cl_lobby", list, room.host_slot, settings))


func _player_list(room: Room) -> Array:
	var list: Array = []
	for s in _sorted_slots(room):
		var ai := bool(room.players[s].get("ai", false))
		list.append({"slot": s, "name": str(room.players[s]["name"]), "online": ai or int(room.players[s]["peer"]) != 0,
			"host": int(s) == room.host_slot, "ai": ai, "color": _color_of(room, int(s)),
			"ship": str(room.players[s].get("ship", ShipCatalog.DEFAULT))})
	return list


func _broadcast(room: Room, send: Callable) -> void:
	for s in room.players.keys():
		var p := int(room.players[s]["peer"])
		if p != 0:
			send.call(p)


func _tell(peer: int, text: String) -> void:
	_net.rpc_id(peer, "_cl_message", text)


func _kick(peer: int) -> void:
	var why := str(guard.kicked.get(peer, "limit"))
	guard.kicked.erase(peer)
	if _net.has_method("kick"):
		_net.kick(peer, why)
	guard.on_disconnect(peer)


func _room_of(peer: int) -> Room:
	var code: String = _peer_room.get(peer, "")
	return _rooms.get(code, null)


func _slot_of(room: Room, peer: int) -> int:
	for s in room.players.keys():
		if int(room.players[s]["peer"]) == peer:
			return int(s)
	return -1


func _sorted_slots(room: Room) -> Array:
	var slots: Array = room.players.keys()
	slots.sort()
	return slots


func _connected_count(room: Room) -> int:
	var n := 0
	for s in room.players.keys():
		if int(room.players[s]["peer"]) != 0:
			n += 1
	return n


func _is_ai(room: Room, slot: int) -> bool:
	return room.players.has(slot) and bool(room.players[slot].get("ai", false))


func _ai_slots(room: Room) -> Array:
	return _sorted_slots(room).filter(func(s: int) -> bool: return _is_ai(room, s))


func _human_slots(room: Room) -> Array:
	return _sorted_slots(room).filter(func(s: int) -> bool: return not _is_ai(room, s))


## Every person in a match pressed LEAVE (dropped phones may still come back, so they count).
func _everyone_left(room: Room) -> bool:
	for s in _human_slots(room):
		if not bool(room.players[s].get("left", false)):
			return false
	return true


func _human_count(room: Room) -> int:
	return _human_slots(room).size()


## Brings the AI pilots up to the host's number, in the spots people left free. The ones
## from the last match keep their names and colours.
func _fill_bots(room: Room) -> void:
	var want := ai_wanted(room)
	while _ai_slots(room).size() > want:
		_drop_one_bot(room)
	var rng := RandomNumberGenerator.new()
	rng.seed = _fresh_seed()
	while _ai_slots(room).size() < want:
		var slot := -1
		for s in range(Factions.MAX):
			if not room.players.has(s):
				slot = s
				break
		if slot < 0:
			return
		var wanted := "%s %s" % [PlayerIdentity.ADJECTIVES[rng.randi_range(0, PlayerIdentity.ADJECTIVES.size() - 1)],
			PlayerIdentity.NOUNS[rng.randi_range(0, PlayerIdentity.NOUNS.size() - 1)]]
		room.players[slot] = {"name": "", "device": "", "peer": 0, "x": 0.0, "y": 0.0, "vx": 0.0, "vy": 0.0,
			"pos_ms": 0, "away_ms": 0, "left": false, "seen_over": true, "ai": true,
			"ship": ShipCatalog.id_at(rng.randi_range(0, ShipCatalog.count() - 1))}
		room.players[slot]["name"] = _unique_name(room, slot, wanted)
		room.players[slot]["color"] = _free_color(room, slot, rng.randi_range(0, Factions.COLORS.size() - 1))


## The colour a player shows (an index into Factions.COLORS).
func _color_of(room: Room, slot: int) -> int:
	return int(room.players[slot].get("color", slot % Factions.COLORS.size()))


## Who else in the room shows colour c, or -1.
func _color_holder(room: Room, slot: int, c: int) -> int:
	for s in room.players.keys():
		if int(s) != slot and _color_of(room, int(s)) == c:
			return int(s)
	return -1


## `prefer` if nobody else has it, else the next free colour after it.
func _free_color(room: Room, slot: int, prefer: int) -> int:
	var n := Factions.COLORS.size()
	for i in range(n):
		var c := posmod(prefer + i, n)
		if _color_holder(room, slot, c) == -1:
			return c
	return posmod(prefer, n)


## A phone's chosen ship and colour. Taken in the lobby, and once when a phone first
## arrives in a match already running (then it is fixed: planets wear the colour). A colour
## another person has is refused (the phone keeps the one it has); an AI pilot's is handed
## over and the pilot gets another.
func on_wear(peer: int, ship: String, color: int) -> void:
	var room := _room_of(peer)
	if room == null:
		return
	var slot := _slot_of(room, peer)
	if slot < 0:
		return
	var pl: Dictionary = room.players[slot]
	if room.state != "lobby" and bool(pl.get("look_set", false)):
		return
	pl["look_set"] = true
	if ShipCatalog.is_known(ship):
		pl["ship"] = ship
	if color >= 0 and color < Factions.COLORS.size() and color != _color_of(room, slot) and not bool(pl.get("color_locked", false)):
		var holder := _color_holder(room, slot, color)
		if holder == -1:
			pl["color"] = color
		elif _is_ai(room, holder) and room.state == "lobby":
			pl["color"] = color
			room.players[holder]["color"] = _free_color(room, holder, color + 1)
	_send_lobby(room)


## Someone joins a match that is running and an AI pilot is flying: the newcomer takes over
## its ship. Same slot, so its colour, planets and clusters, starting at the cluster it was
## nearest. The AI pilot with the least (clusters, then planets) is the one handed over, so a
## late joiner gets a start, not the lead. Returns the slot. `pick`: that one (_slot_left_by).
func _take_over_bot(room: Room, peer: int, player_name: String, device_id: String, pick := -1) -> int:
	var rows := _ranking(room) if pick < 0 else []
	for i in range(rows.size() - 1, -1, -1):
		var r: Dictionary = rows[i]
		if bool(r["ai"]):
			pick = int(r["slot"])
			break
	if pick < 0:
		return -1
	var bot: MatchBot = room.bots.get(pick, null)
	room.bots.erase(pick)
	var old: Dictionary = room.players[pick]
	var here := Vector3(float(old["x"]), float(old["y"]), 0.0)
	if bot:
		here = bot.pos
	_use_room(room)
	var best := int(room.spawn_cluster.get(pick, 0))
	var best_d := INF
	for c in room.gen.clusters:
		var d := UniverseManager.wrapped_dist(here, c["center"] as Vector3)
		if d < best_d:
			best_d = d
			best = int(c["id"])
	room.spawn_cluster[pick] = best
	room.players[pick] = {"name": player_name, "device": device_id, "peer": peer,
		"x": here.x, "y": here.y, "vx": 0.0, "vy": 0.0, "pos_ms": 0, "away_ms": 0, "left": false, "seen_over": true,
		"ai": false, "ship": str(old.get("ship", ShipCatalog.DEFAULT)), "look_set": false, "color": int(old.get("color", pick)),
		"color_locked": true}
	log_line("room %s: slot %d took over from an AI pilot" % [room.code, pick])
	return pick


## The other way round: an AI pilot flies on for a person who left an open game or was removed,
## with the same ship, colour and planets, until somebody else joins (or the same one returns).
func _hand_to_bot(room: Room, slot: int, may_return := true) -> void:
	var old: Dictionary = room.players[slot]
	_use_room(room)
	room.players[slot] = {"name": "", "device": "", "peer": 0, "x": old["x"], "y": old["y"], "vx": 0.0, "vy": 0.0,
		"pos_ms": 0, "away_ms": 0, "left": false, "seen_over": true, "ai": true, "ship": str(old.get("ship", ShipCatalog.DEFAULT)),
		"color": _color_of(room, slot), "was": str(old["device"]) if may_return else ""}
	room.players[slot]["name"] = _unique_name(room, slot, PlayerIdentity.name_for(str(_rng.randi())))
	var from := Vector3(float(old["x"]), float(old["y"]), 0.0)
	if int(old["pos_ms"]) == 0: # it never said where it was
		from = room.gen.clusters[int(room.spawn_cluster.get(slot, 0))]["center"]
	room.bots[slot] = MatchBot.new(slot, room.tuning.ai_skill(room.ai_skill), from)
	_sync_bot(room, room.bots[slot])


## The slot an AI pilot flies for this phone since it left, or -1.
func _slot_left_by(room: Room, device_id: String) -> int:
	for s in _ai_slots(room):
		if device_id != "" and str(room.players[s].get("was", "")) == device_id:
			return int(s)
	return -1


## Takes out the AI pilot in the highest slot (in the lobby only: in a match it holds planets).
func _drop_one_bot(room: Room) -> void:
	var ai := _ai_slots(room)
	if not ai.is_empty():
		room.players.erase(ai[ai.size() - 1])


func _sync_bot(room: Room, bot: MatchBot) -> void:
	var pl: Dictionary = room.players[bot.slot]
	pl["x"] = bot.pos.x
	pl["y"] = bot.pos.y
	pl["vx"] = bot.vel.x
	pl["vy"] = bot.vel.y
	pl["pos_ms"] = GameClock.msec()


func _host_connected(room: Room) -> bool:
	return room.players.has(room.host_slot) and int(room.players[room.host_slot]["peer"]) != 0


func _new_code() -> String:
	while true:
		var c := ""
		for i in range(CODE_LEN):
			var letters := CODE_CONSONANTS if i % 2 == 0 else CODE_VOWELS
			c += letters[_rng.randi_range(0, letters.length() - 1)]
		if not _rooms.has(c) and not CODE_BLOCKLIST.has(c):
			return c
	return ""


## Two phones that happen to share a name: the later one gets a number ("SNEAKY OTTER 2").
func _unique_name(room: Room, slot: int, wanted: String) -> String:
	var taken := {}
	for s in room.players.keys():
		if int(s) != slot:
			taken[str(room.players[s]["name"])] = true
	if not taken.has(wanted):
		return wanted
	var n := 2
	while taken.has("%s %d" % [wanted.left(15), n]):
		n += 1
	return "%s %d" % [wanted.left(15), n]


## Only names the game makes up get through: a changed game could send anything, and others
## (children, many of them) would read it. Whoever sends something else gets a made-up one.
static func _clean_name(raw: String, device_id: String) -> String:
	return raw if PlayerIdentity.is_made_up(raw) else PlayerIdentity.name_for(device_id)
