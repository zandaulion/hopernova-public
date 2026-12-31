extends "res://tests/test_case.gd"
# Match achievements: a match played through Net's signals, as the server would send them.
var frame := 0
var gm; var u; var s; var net; var a; var t
func _initialize() -> void:
	for f in ["achievements.json", "hopernova_universe.json"]:
		if FileAccess.file_exists("user://" + f): DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + f))
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
func start(o: Dictionary = {}) -> void:
	var g := UniverseGenerator.new()
	var size: int = o.get("size", UniverseManager.SIZE_SMALL)
	g.generate_sized(o.get("seed", 4242), size)
	var info := {"seed": o.get("seed", 4242), "slot": 0, "remaining_ms": 300000, "duration_s": 300, "goal": "planets", "race_target": 5,
		"size": size, "ai_skill": 2, "share": 0.6, "beacon_needed": true, "spawn_cluster": 0,
		"planet_count": g.planets.size(), "cluster_count": g.clusters.size(), "players": [
		{"slot": 0, "name": "ME", "host": true, "ai": false, "color": 0}, {"slot": 1, "name": "ANNA", "host": false, "ai": false, "color": 1},
		{"slot": 2, "name": "BOT", "ai": true, "color": 2}, {"slot": 3, "name": "BOT2", "ai": true, "color": 3}, {"slot": 4, "name": "BOT3", "ai": true, "color": 4}]}
	info.merge(o, true)
	net.room_code = o.get("room", "BALO")
	net.match_started.emit(info)
func clock(ms: int, away := PackedInt32Array()) -> void: net.clock_tick.emit(ms, away)
func own(pid: int, who: int) -> void: net.planet_owner_changed.emit(pid, who)
func rank(rows: Array) -> void: # [slot, clusters, planets, ai]
	net.match_over.emit(rows.map(func(r): return {"slot": r[0], "name": "P%d" % r[0], "clusters": r[1], "planets": r[2], "ai": r[3], "color": r[0], "ship": "dart"}))
func take_cluster(cid: int, who: int) -> void:
	for p in u.clusters[cid]["planet_ids"]: own(int(p), who)
	net.beacon_owner_changed.emit(cid, who)
func _process(_d: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null: return false
	gm = main.get_node("GameManager"); u = main.get_node("UniverseManager"); s = main.get_node("Astronaut"); net = root.get_node("Net")
	a = gm._achievements; t = gm._match_tracker
	if frame == 10:
		check(Achievements.total(false) == 100 and Achievements.total(true) == 100, "100 solo and 100 match")
		start()
		check(gm._in_match and t._from_start, "match on, from the start")
		var v: int = a.value("s_planets")
		for i in 5: own(i, 0)
		check(a.is_complete("m_fast_start"), "5 planets in 30 s")
		check(a.value("m_planets") == 5 and a.value("s_planets") == v and a.earned_count(false) == 0, "counted for the match, not for solo")
		own(10, 1); own(10, 0)
		check(a.value("m_taken") == 1 and a.steps_done("m_taken") == 1, "taken from a rival")
		check(t._lost == 0, "nothing lost")
		take_cluster(1, 0)
		check(a.value("m_clusters") == 1 and a.value("m_beacons") == 1 and not a.is_complete("m_takeover"), "cluster and beacon")
		take_cluster(2, 1); take_cluster(2, 0)
		check(a.is_complete("m_takeover"), "taken over from a rival")
		check(a.value("m_hold") == 2, "holding 2")
		take_cluster(3, 0)
		check(a.value("m_hold") == 3 and a.steps_done("m_hold") == 1, "holding 3")
		var L := PlanetEffects.TRAP_LOOPS
		net.trap_state_changed.emit(u.get_cluster_trap(3), L, 1)
		check(a.value("m_nova") == 0 and t._blown_up.has(3), "a rival blew mine up")
		take_cluster(3, 0)
		check(a.is_complete("m_nova_back"), "captured back")
		take_cluster(4, 1)
		net.trap_state_changed.emit(u.get_cluster_trap(4), L, 0)
		check(a.value("m_nova") == 1 and a.value("m_nova_rival") == 1, "blew up a rival's")
		for i in 4: net.planet_guarded.emit(5, 1)
		check(not a.is_complete("m_defend_one") and a.value("m_defend") == 4, "4 stops: not yet")
		net.planet_guarded.emit(5, 1)
		check(a.is_complete("m_defend_one"), "5 stops")
		s.bumped.emit(Vector3.ZERO, 1)
		s.slipstream_started.emit(1); s.slipstream_started.emit(1)
		check(a.value("m_bumps") == 1 and a.value("m_slip") == 1, "bump, one slipstream ride")
		s.well_flung.emit(true, false); s.well_flung.emit(false, true)
		check(a.value("m_escape") == 0, "own well, or no tap: no escape")
		s.well_flung.emit(true, true)
		check(a.value("m_escape") == 1, "escape")
		s._effect_shield = 1.0; s._hazard_invuln_timer = 0.0
		gm._on_hazard_hit_player(Vector3.ZERO, Vector3.ONE, "METEOR HIT!")
		check(not a.is_complete("m_comet"), "a meteor is no comet")
		s._effect_shield = 1.0; s._hazard_invuln_timer = 0.0
		gm._on_hazard_hit_player(Vector3.ZERO, Vector3.ONE, "DEFENSE COMET!")
		check(a.is_complete("m_comet"), "shield stopped a defence comet")
		# lead, half time, buzzer, five minutes held
		clock(200000); t.on_scores(gm._live_scores())
		check(t._led and not t._behind, "in the lead")
		for c in t._held_since: t._held_since[c] -= 300001
		clock(3000)
		for p in u.planets:
			if int(p["owner"]) == Factions.NONE: own(int(p["id"]), 0); break
		check(t._buzzer, "claimed in the last seconds")
		rank([[0, 3, 21, false], [1, 0, 20, false], [2, 0, 10, true], [3, 0, 9, true], [4, 0, 8, true]])
		check(not gm._in_match, "back to solo")
		for id in ["m_matches", "m_wins", "m_ai_hard", "m_goal_planets", "m_host"]: check(a.value(id) == 1, id + " 1")
		for id in ["m_ai_three", "m_ai_double", "m_photo", "m_size_small", "m_len_5", "m_wire", "m_buzzer", "m_no_loss", "m_keep", "m_two"]: check(a.is_complete(id), id)
		for id in ["m_ai_easy", "m_comeback", "m_four", "m_no_ai", "m_rematch", "m_streak", "m_all", "m_fast_race", "m_race_5"]: check(not a.is_complete(id), "not " + id)
		check(FileAccess.file_exists("user://achievements.json"), "saved")
	if frame == 20:
		start({"seed": 7, "goal": "race", "race_target": 3, "ai_skill": 1, "duration_s": 900, "remaining_ms": 900000})
		check(t._lost == 0 and t._held_since.is_empty(), "a new match starts clean")
		own(3, 0); own(3, 1)
		check(t._lost == 1, "lost one")
		for c in range(1, 5): take_cluster(c, 1)
		clock(440000); t.on_scores(gm._live_scores())
		check(t._was_last, "level with the bots behind ANNA is last too")
		clock(700000)
		rank([[0, 3, 21, false], [1, 0, 20, false], [2, 0, 10, true]])
		check(a.is_complete("m_race_3") and a.is_complete("m_fast_race") and a.value("m_goal_race") == 1, "race to 3 in 200 s")
		check(a.value("m_ai_normal") == 1 and a.is_complete("m_len_15"), "normal AI, 15 minutes")
		check(a.value("m_streak") == 2 and not a.is_complete("m_streak"), "two wins in a row")
	if frame == 30:
		# late joiner, last at half time, then wins
		start({"seed": 8, "goal": "clusters", "ai_skill": 0, "size": UniverseManager.SIZE_MICRO, "remaining_ms": 200000})
		check(not t._from_start, "joined late")
		for i in range(1, 5): own(i, i)
		clock(140000); t.on_scores(gm._live_scores())
		check(t._was_last, "last at half time")
		clock(100, PackedInt32Array([1]))
		rank([[0, 1, 21, false], [1, 0, 20, false], [2, 0, 10, true]])
		check(a.is_complete("m_comeback") and a.is_complete("m_streak") and a.is_complete("m_ai_easy") and a.is_complete("m_size_micro"), "comeback, hat trick, easy AI, micro")
		check(a.value("m_host") == 2 and t._room_run == 0, "the only other person had gone: not hosted for anyone")
	if frame == 40:
		for i in 3:
			start({"seed": 20 + i})
			clock(100)
			rank([[1, 1, 21, false], [0, 0, 20, false], [2, 0, 10, false]])
		check(a.is_complete("m_no_ai") and a.is_complete("m_rematch"), "people only, three in one room")
		check(a.value("m_sport") == 3 and not a.is_complete("m_sport"), "3 not won")
		check(a.is_complete("m_streak"), "an earned streak stays")
	if frame == 50:
		start({"seed": 30})
		start({"seed": 30, "remaining_ms": 100000})
		check(t._from_start and absi(t._remaining_ms() - 100000) < 100, "a reconnect keeps the match")
		var m: int = a.value("m_matches")
		gm._leave_friends()
		check(a.value("m_matches") == m and not gm._in_match, "leaving finishes nothing")
	if frame == 60:
		# the streak bug of the first build
		var b := Achievements.new()
		b.set_run("s_no_rescue", 1)
		check(not b.is_complete("s_no_rescue"), "one cluster is not five")
		for i in range(2, 6): b.set_run("s_no_rescue", i)
		check(b.is_complete("s_no_rescue"), "five is")
		var f := FileAccess.open("user://achievements.json", FileAccess.WRITE)
		f.store_string(JSON.stringify({"version": 1, "values": {"s_no_rescue": 2, "s_dizzy": 1}, "done": {"s_no_rescue": 1, "s_dizzy": 1}})); f.close()
		var c := Achievements.new(); c.load_from_disk()
		check(not c.is_complete("s_no_rescue") and c.is_complete("s_dizzy") and c.value("s_no_rescue") == 2, "given too early: taken back, progress kept")
		done(); return true
	return false
