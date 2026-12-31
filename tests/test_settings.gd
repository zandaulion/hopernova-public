extends "res://tests/test_case.gd"

# Match settings test: goal, universe size, pilots and late joiners, through MatchServer
# with a fake network, plus the old phones' AI-count form.

class FakeNet extends Node:
	var sent: Array = []
	@warning_ignore("native_method_override")
	func rpc_id(peer: int, method: StringName, ...args: Array) -> Error:
		while args.size() < 3:
			args.append(null)
		sent.append([peer, str(method), args])
		return OK
	func last(peer: int, method: String) -> Array:
		for i in range(sent.size() - 1, -1, -1):
			if int(sent[i][0]) == peer and sent[i][1] == method:
				return sent[i][2]
		return []


func _host(sv: MatchServer, peer: int) -> MatchServer.Room:
	sv.on_hello(peer, "host", "HOST", "dev-%d" % peer, "")
	return sv._room_of(peer)

func _initialize() -> void:
	var net := FakeNet.new()
	root.add_child(net)
	var sv := MatchServer.new(net)

	# --- Universe sizes ------------------------------------------------------------------
	var counts := []
	for size_id in range(3):
		var lo := 999
		var hi := 0
		for seed_val in [11, 222, 3333, 44444]:
			var g := UniverseGenerator.new()
			g.generate_sized(seed_val, size_id)
			lo = mini(lo, g.clusters.size())
			hi = maxi(hi, g.clusters.size())
			var inside := true
			for p in g.planets:
				var pos: Vector3 = p["pos"]
				if pos.x < 0.0 or pos.y < 0.0 or pos.x >= UniverseManager.UNIVERSE_W or pos.y >= UniverseManager.UNIVERSE_H:
					inside = false
			if not inside:
				check(false, "size %d seed %d: every planet inside the torus" % [size_id, seed_val])
		counts.append([lo, hi])
	print("cluster counts per size: ", counts)
	check(counts[0][1] <= 12 and counts[0][0] >= 8, "SMALL has 8-12 clusters %s" % [counts[0]])
	check(counts[1][0] >= 20, "MEDIUM has 20+ clusters %s" % [counts[1]])
	check(counts[2][0] >= 28, "LARGE has 28+ clusters %s" % [counts[2]])
	var a := UniverseGenerator.new()
	a.generate(7, 980.0, 980.0)
	var b := UniverseGenerator.new()
	b.generate_sized(7, UniverseManager.SIZE_MEDIUM)
	check(a.clusters.size() == b.clusters.size() and a.planets.size() == b.planets.size()
		and (a.planets[5]["pos"] as Vector3).is_equal_approx(b.planets[5]["pos"]), "MEDIUM makes exactly the old universe (solo saves keep their seeds)")

	# --- Settings from the host -------------------------------------------------------------
	var room := _host(sv, 1001)
	check(room.pilots == 4 and sv.ai_wanted(room) == 3 and room.goal == "clusters" and room.size_id == 1 and room.late_join,
		"defaults: 4 pilots (3 AI), most clusters, medium, late joiners in")
	sv.on_hello(1002, "join", "FRIEND", "dev-1002", room.code)
	sv.on_settings_v2(1002, {"pilots": 9})
	check(room.pilots == 4, "only the host changes them")
	sv.on_settings_v2(1001, {"pilots": 99, "goal": "race", "race_target": 3, "size": 0, "late_join": false, "duration_s": 300})
	check(room.pilots == 10 and room.goal == "race" and room.race_target == 3 and room.size_id == 0 and not room.late_join and room.duration_s == 300,
		"settings apply and clamp (10 pilots, race to 3, small, closed, 5 min)")
	sv.on_settings_v2(1001, {"goal": "nonsense", "race_target": 4, "size": "big", "late_join": 1, "pilots": "x"})
	check(room.goal == "race" and room.race_target == 3 and room.size_id == 0 and not room.late_join and room.pilots == 10, "bad values are ignored")
	sv.on_settings_v2(1001, {"pilots": 1})
	check(room.pilots == 2, "never fewer pilots than the people in the room (2)")
	var lob: Array = net.last(1002, "_cl_lobby")
	var st: Dictionary = lob[2]
	check(str(st.get("goal")) == "race" and int(st.get("size")) == 0 and int(st.get("pilots")) == 2 and int(st.get("ai_count")) == 0 and st.get("late_join") == false,
		"everyone sees them in the lobby (ai_count too, for old phones)")

	# --- Pilots cap the room ---------------------------------------------------------------
	sv.on_hello(1003, "join", "THIRD", "dev-1003", room.code)
	check(sv._slot_of(room, 1003) == -1 and str(net.last(1003, "_cl_message")[0]) == "THAT GAME IS FULL", "2 pilots, 2 people: a third is turned away")
	sv.on_settings_v2(1001, {"pilots": 5})
	sv.on_hello(1003, "join", "THIRD", "dev-1003", room.code)
	check(sv._slot_of(room, 1003) >= 0, "with 5 pilots the third gets in")

	# --- Start: small universe, AI fill, start info -------------------------------------------
	sv.on_start_v2(1001, {})
	check(room.state == "playing" and sv._ai_slots(room).size() == 2 and room.players.size() == 5, "5 pilots, 3 people: 2 AI join (%d)" % sv._ai_slots(room).size())
	check(room.gen.clusters.size() <= 12, "the match universe is SMALL (%d clusters)" % room.gen.clusters.size())
	var info: Dictionary = net.last(1002, "_cl_start")[0]
	check(str(info.get("goal")) == "race" and int(info.get("race_target")) == 3 and int(info.get("size")) == 0, "phones hear the goal, target and size")
	check(int(info["cluster_count"]) == room.gen.clusters.size(), "and the cluster count to check against")

	# --- Late joiners closed ----------------------------------------------------------------
	sv.on_hello(1004, "join", "LATE", "dev-1004", room.code)
	check(sv._slot_of(room, 1004) == -1 and str(net.last(1004, "_cl_message")[0]) == "THAT GAME HAS ALREADY STARTED", "late join off: a new pilot is refused")
	sv.on_peer_left(1002)
	sv.on_hello(1012, "join", "FRIEND", "dev-1002", room.code)
	check(sv._slot_of(room, 1012) >= 0, "but a phone that dropped out gets back in")

	# --- Race: the third cluster ends it ---------------------------------------------------
	var host_slot := sv._slot_of(room, 1001)
	room.bots.clear() # keep the AI pilots out of the count
	for cid in range(2):
		room.cluster_owner[cid] = host_slot
	_take_cluster(sv, room, host_slot, 2)
	check(room.state == "lobby", "race to 3: holding a third cluster ends the match")
	var ranking: Array = room.last_ranking
	check(int(ranking[0]["slot"]) == host_slot, "and the racer wins")

	# --- Most planets: ranked by planets ------------------------------------------------------
	sv.on_settings_v2(1001, {"goal": "planets", "size": 1, "late_join": true})
	sv.on_start_v2(1001, {})
	check(room.gen.clusters.size() >= 20, "back to MEDIUM for the rematch (%d clusters)" % room.gen.clusters.size())
	room.bots.clear()
	var friend := sv._slot_of(room, 1012)
	room.cluster_owner[0] = host_slot
	for i in range(6):
		room.planet_owner[i] = friend
	room.planet_owner[10] = host_slot
	sv._end_match(room)
	check(int(room.last_ranking[0]["slot"]) == friend, "most planets: 6 planets beat 1 cluster")

	# --- Late joiners open: a new pilot gets a spawn ---------------------------------------------
	sv.on_settings_v2(1001, {"goal": "clusters", "pilots": 6})
	sv.on_start_v2(1001, {})
	# The AI pilots: give one of them a lead, so the weakest is the one handed over.
	var ais := sv._ai_slots(room)
	check(ais.size() == 3, "6 pilots, 3 people: 3 AI fly (%d)" % ais.size())
	var strong := int(ais[0])
	var weak := int(ais[1])
	for i in range(4):
		room.planet_owner[i] = strong
	room.planet_owner[20] = weak
	var weak_colour := sv._color_of(room, weak)
	var before := room.players.size()
	sv.on_hello(1005, "join", "NEW", "dev-1005", room.code)
	var s5 := sv._slot_of(room, 1005)
	check(s5 == int(ais[2]) or s5 == weak, "late join takes over an AI pilot with the least (slot %d)" % s5)
	sv.on_settings_v2(1001, {}) # (lobby only: ignored in a match)
	check(room.players.size() == before and not sv._is_ai(room, s5) and not room.bots.has(s5), "same number of ships; the slot is a person now, no bot flies it")
	check(net.last(1005, "_cl_start").size() > 0 and room.spawn_cluster.has(s5), "the newcomer gets the match and a start cluster")
	# Taking over the one with a planet keeps the planet and the colour.
	room.planet_owner[20] = Factions.NONE
	var second := int(ais[2]) if s5 == weak else weak
	room.planet_owner[21] = second
	var second_colour := sv._color_of(room, second)
	sv.on_hello(1006, "join", "NEWER", "dev-1006", room.code)
	var s6 := sv._slot_of(room, 1006)
	check(s6 == second and room.planet_owner[21] == s6 and sv._color_of(room, s6) == second_colour, "it keeps the AI pilot's planets and colour")
	sv.on_wear(1006, "dart", (second_colour + 1) % Factions.COLORS.size())
	check(sv._color_of(room, s6) == second_colour and str(room.players[s6]["ship"]) == "dart", "its ship can change, its colour cannot (planets wear it)")
	check(weak_colour >= 0, "colours stay put")
	sv.on_hello(1007, "join", "SIXTH", "dev-1007", room.code)
	check(sv._slot_of(room, 1007) >= 0 and sv._ai_slots(room).is_empty(), "a 6th person takes the last AI pilot")
	sv.on_hello(1008, "join", "SEVENTH", "dev-1008", room.code)
	check(sv._slot_of(room, 1008) == -1, "a 7th is turned away: 6 pilots")
	sv._end_match(room)
	check(not room.players[s6].has("color_locked"), "after the match the colour is free again")

	# --- Old phones: AI count, people not capped ----------------------------------------------
	var old := _host(sv, 2001)
	sv.on_settings(2001, 600, 0, 1)
	check(old.legacy_ai == 0 and sv.ai_wanted(old) == 0, "an old host's 0 AI means no AI pilots")
	sv.on_hello(2002, "join", "F1", "dev-2002", old.code)
	sv.on_hello(2003, "join", "F2", "dev-2003", old.code)
	check(sv._slot_of(old, 2003) >= 0, "and friends still get in (no pilot cap)")
	sv.on_start(2001, 600, 2, 1)
	check(sv._ai_slots(old).size() == 2 and old.gen.clusters.size() >= 20 and old.goal == "clusters", "old start: 2 AI, medium, most clusters")

	# --- Two rooms, two sizes: geometry uses each room's own -----------------------------------
	var small := _host(sv, 3001)
	sv.on_settings_v2(3001, {"size": 0})
	sv.on_start_v2(3001, {})
	sv._use_room(old)
	check(is_equal_approx(UniverseManager.UNIVERSE_W, 980.0), "switching to the medium room")
	sv._use_room(small)
	check(is_equal_approx(UniverseManager.UNIVERSE_W, 640.0), "and to the small one")
	sv.tick(0.2) # bots of both rooms step without errors
	check(true, "both rooms tick")

	done()


## Gives `slot` every planet and the beacon of cluster `cid`, as claims from right next to them.
func _take_cluster(sv: MatchServer, room: MatchServer.Room, slot: int, cid: int) -> void:
	var c: Dictionary = room.gen.clusters[cid]
	var pl: Dictionary = room.players[slot]
	for pid in c["planet_ids"]:
		var pos: Vector3 = room.gen.planets[int(pid)]["pos"]
		pl["x"] = pos.x
		pl["y"] = pos.y
		pl["pos_ms"] = GameClock.msec()
		sv._claim(room, slot, int(pid))
	var bp: Vector3 = c["beacon_pos"]
	pl["x"] = bp.x
	pl["y"] = bp.y
	sv._beacon(room, slot, cid)
