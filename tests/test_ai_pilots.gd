extends "res://tests/test_case.gd"

# AI pilots test: drives MatchServer directly with a fake network (records every RPC),
# simulates whole matches at high speed, and checks the lobby / start / rematch rules.

class FakeNet extends Node:
	var sent: Array = [] # [peer, method, args]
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
	func count(method: String) -> int:
		var n := 0
		for s in sent:
			if s[1] == method:
				n += 1
		return n


func _initialize() -> void:
	var net := FakeNet.new()
	root.add_child(net)
	var sv := MatchServer.new(net)

	# --- Lobby settings ------------------------------------------------------------
	sv.on_hello(1001, "host", "HOST PILOT", "dev-host", "")
	var room: MatchServer.Room = sv._rooms.values()[0]
	check(sv.ai_wanted(room) == 3 and room.ai_skill == 1, "a new room asks for 3 NORMAL AI pilots")
	sv.on_hello(1002, "join", "FRIEND", "dev-friend", room.code)
	sv.on_settings(1002, 300, 9, 2)
	check(room.legacy_ai == -1 and room.duration_s == 600, "only the host changes the settings")
	sv.on_settings(1001, 300, 42, 7)
	check(room.legacy_ai == 9 and room.ai_skill == 2 and room.duration_s == 300, "settings clamp (9 AI, HARD, 5 min)")
	var lob: Array = net.last(1002, "_cl_lobby")
	check(lob.size() == 3 and lob[2] is Dictionary and int(lob[2]["ai_count"]) == 8, "everyone sees the settings in the lobby")

	# --- Start: fill the free spots ------------------------------------------------
	sv.on_start(1001, 600, 9, 1)
	check(room.players.size() == 10, "9 AI asked, 2 people: filled to 10 (%d)" % room.players.size())
	check(sv._ai_slots(room).size() == 8 and room.bots.size() == 8, "8 AI pilots fly")
	var info: Dictionary = net.last(1002, "_cl_start")[0]
	var ai_rows := 0
	var names := {}
	for p in info["players"]:
		if bool(p.get("ai", false)):
			ai_rows += 1
		names[str(p["name"])] = true
	check(ai_rows == 8, "phones get the AI pilots in the player list, tagged")
	check(names.size() == 10, "every name is different")
	check(room.host_slot == 0 and not sv._is_ai(room, room.host_slot), "a person stays host")

	# Phones report positions so they are not "away".
	var sim_t := 0.0
	var dt := 0.05
	var checkpoints := {60: [], 180: [], 300: [], 600: []}
	var claims_before := net.count("_cl_planet")
	# Landed bots run round their planet like players: at one height, always moving.
	var land_samples := 0
	var land_bad_height := 0
	var land_still := 0
	var last_pos := {}
	while sim_t < 600.0 and room.state == "playing":
		sv.on_pos(1001, 5.0, 5.0, 0.0, 0.0)
		sv.on_pos(1002, 900.0, 900.0, 0.0, 0.0)
		sv.tick(dt)
		sim_t += dt
		var tick_n := int(round(sim_t / dt))
		if tick_n % 4 != 0:
			continue # bots step at 10 Hz: look every 0.2 s
		for bb in room.bots.values():
			var mb := bb as MatchBot
			if mb.state == "land" and mb._run_planet >= 0:
				var pd: Dictionary = room.gen.planets[mb._run_planet]
				var h := UniverseManager.wrapped_dist(mb.pos, pd["pos"]) - float(pd["radius"])
				land_samples += 1
				if absf(h - MatchBot.RUN_HEIGHT) > 0.05:
					land_bad_height += 1
				if last_pos.has(mb.slot) and UniverseManager.wrapped_dist(mb.pos, last_pos[mb.slot]) < 0.05:
					land_still += 1
			last_pos[mb.slot] = mb.pos
		for cp in checkpoints.keys():
			if absf(sim_t - float(cp)) < dt * 0.5:
				checkpoints[cp] = sv._ranking(room)
	check(land_samples > 100 and land_bad_height == 0, "landed AI pilots stay on the surface (%d of %d samples off)" % [land_bad_height, land_samples])
	check(land_still * 20 < land_samples, "and run round it instead of sitting still (%d still of %d)" % [land_still, land_samples])
	var ghosts: Array = net.last(1001, "_cl_ghosts")
	var ghost_slots := 0
	if not ghosts.is_empty():
		ghost_slots = (ghosts[0] as PackedFloat32Array).size() / 5
	check(ghost_slots == 10, "phones see every ship, AI ones too (%d)" % ghost_slots)
	var tick: Array = net.last(1001, "_cl_tick")
	check(not tick.is_empty() and (tick[1] as PackedInt32Array).is_empty(), "AI pilots are never shown as away")
	for cp in [60, 180, 300, 600]:
		var line := ""
		for r in checkpoints[cp]:
			line += "%s%d/%d " % ["AI" if r["ai"] else "P", r["clusters"], r["planets"]]
		print("  t=%ds clusters/planets: %s" % [cp, line])
	var final: Array = sv._ranking(room)
	var bot_clusters := 0
	for r in final:
		bot_clusters += int(r["clusters"])
	check(net.count("_cl_planet") - claims_before > 100, "AI pilots claim planets (%d claims)" % (net.count("_cl_planet") - claims_before))
	check(bot_clusters >= 8, "AI pilots capture clusters (%d of %d)" % [bot_clusters, room.gen.clusters.size()])

	# Every AI claim was legal: the owner of each planet was near it when it was taken
	# (the referee refuses the rest; count refusals by re-checking a far claim).
	var b: MatchBot = room.bots.values()[0]
	var far_pid := -1
	for pd in room.gen.planets:
		if UniverseManager.wrapped_dist(b.pos, pd["pos"]) > 200.0 and room.planet_owner[int(pd["id"])] == Factions.NONE:
			far_pid = int(pd["id"])
			break
	if far_pid >= 0:
		sv.bot_claim(room, b.slot, far_pid)
		check(room.planet_owner[far_pid] == Factions.NONE, "the referee refuses an AI claim from far away")

	# --- Match over: the AI pilots stay for the rematch ----------------------------
	if room.state == "playing":
		sv._end_match(room)
	check(room.state == "lobby" and room.bots.is_empty(), "match over: AI pilots stop flying")
	check(sv._ai_slots(room).size() == 8, "…but stay in the room for the rematch")
	var over: Array = net.last(1001, "_cl_over")[0]
	var tagged := 0
	for r in over:
		if bool(r.get("ai", false)):
			tagged += 1
	check(tagged == 8, "results tag the AI pilots")
	var keep_names := []
	for s in sv._ai_slots(room):
		keep_names.append(room.players[s]["name"])
	check(not sv._board.has(""), "AI pilots stay off the all-time leaderboard")

	# A third friend arrives: a lobby that is full makes room by dropping an AI pilot.
	sv.on_hello(1003, "join", "LATE FRIEND", "dev-late", room.code)
	check(sv._slot_of(room, 1003) >= 0 and room.players.size() == 10 and sv._ai_slots(room).size() == 7, "a late friend takes an AI pilot's spot")
	sv.on_settings(1001, 600, 2, 0)
	check(sv._ai_slots(room).size() == 2, "fewer AI asked: the extras leave the lobby at once")
	var kept := 0
	for s in sv._ai_slots(room):
		if keep_names.has(room.players[s]["name"]):
			kept += 1
	check(kept == 2, "the AI pilots that stay keep their names")
	sv.on_start(1001, 300, 4, 0)
	check(sv._ai_slots(room).size() == 4 and room.bots.size() == 4, "rematch: topped back up to 4 AI")
	sv._end_match(room)

	# Everyone leaves: the room closes even with AI pilots in it.
	sv.on_leave(1002)
	sv.on_leave(1003)
	sv.on_peer_left(1001) # the host's phone dropped: room stays for a while…
	check(sv._rooms.has(room.code), "host dropped out: the room waits for them")
	sv.on_hello(1001, "join", "HOST PILOT", "dev-host", room.code)
	sv.on_leave(1001)
	check(not sv._rooms.has(room.code), "last person left: the room closes, AI or not")

	# Alone with AI pilots mid-match: pressing LEAVE closes the room; a dropped phone does not.
	var sv3 := MatchServer.new(net)
	sv3.on_hello(3001, "host", "SOLO", "dev-solo", "")
	var r3: MatchServer.Room = sv3._rooms.values()[0]
	sv3.on_start(3001, 300, 3, 1)
	sv3.on_peer_left(3001)
	check(sv3._rooms.has(r3.code) and r3.bots.size() == 3, "phone dropped mid-match: the AI keep playing, the room waits")
	sv3.on_hello(3001, "join", "SOLO", "dev-solo", r3.code)
	sv3.on_leave(3001)
	check(not sv3._rooms.has(r3.code), "pressed LEAVE with only AI left: the room closes")

	# --- Skill levels: 4 bots alone in a 10-minute match -----------------------------
	for skill in [0, 1, 2]:
		var sv2 := MatchServer.new(net)
		sv2.on_hello(2000 + skill, "host", "WATCHER", "w%d" % skill, "")
		var r2: MatchServer.Room = sv2._rooms.values()[0]
		sv2.on_start(2000 + skill, 600, 4, skill)
		var t2 := 0.0
		while t2 < 600.0 and r2.state == "playing":
			sv2.on_pos(2000 + skill, 0.0, 0.0, 0.0, 0.0)
			sv2.tick(0.1)
			t2 += 0.1
		var tot_c := 0
		var tot_p := 0
		var best := 0
		for r in sv2._ranking(r2):
			if bool(r["ai"]):
				tot_c += int(r["clusters"])
				tot_p += int(r["planets"])
				best = maxi(best, int(r["clusters"]))
		print("  %s: 4 AI took %d clusters (best %d), %d planets in 10 min of %d clusters" % [MatchBot.SKILL_NAMES[skill], tot_c, best, tot_p, r2.gen.clusters.size()])

	done()
