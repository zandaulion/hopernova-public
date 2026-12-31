extends "res://tests/test_case.gd"

# MICRO universe test: 2 clusters on a 300 m torus; only phones that know it (caps 2) may
# be in a MICRO room; spawns fill both clusters evenly; FIRST TO N is at most 2; counted.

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


func _initialize() -> void:
	var net := FakeNet.new()
	root.add_child(net)
	var sv := MatchServer.new(net)
	var dir := OS.get_user_data_dir()
	if dir != "":
		sv.stats.configure(dir)

	# --- The universe ---------------------------------------------------------------------
	var ok_gen := true
	for seed_val in [1, 2, 3, 7, 42, 1234, 99999, 31337, 5, 6, 8, 9]:
		var g := UniverseGenerator.new()
		g.generate_sized(seed_val, UniverseManager.SIZE_MICRO)
		if g.clusters.size() != 2 or UniverseManager.UNIVERSE_W != 300.0:
			ok_gen = false
			print("  seed %d: %d clusters, side %d" % [seed_val, g.clusters.size(), UniverseManager.UNIVERSE_W])
		for p in g.planets:
			var pos: Vector3 = p["pos"]
			if pos.x < 0.0 or pos.y < 0.0 or pos.x >= 300.0 or pos.y >= 300.0:
				ok_gen = false
	check(ok_gen, "12 seeds: always 2 clusters on a 300 m torus, every planet inside")
	var med := UniverseGenerator.new()
	med.generate_sized(7, UniverseManager.SIZE_MEDIUM)
	check(UniverseManager.UNIVERSE_W == 980.0 and med.clusters.size() >= 20, "MEDIUM is unchanged after it")

	# --- Who may play MICRO -------------------------------------------------------------------
	sv.on_caps(1001, 2)
	sv.on_hello(1001, "host", "HOST", "dev-1001", "")
	var room: MatchServer.Room = sv._room_of(1001)
	check(room.goal == "planets" and room.size_id == UniverseManager.SIZE_MICRO and room.pilots == 10 and room.duration_s == 600 and room.late_join and room.ai_skill == 1,
		"a new app hosts with today's defaults: most planets, micro, 10 min, late join, 10 pilots, normal")
	sv.on_hello(1009, "host", "OLD HOST", "dev-1009", "") # an app from before micro: the old defaults
	var old_room: MatchServer.Room = sv._room_of(1009)
	check(old_room.goal == "clusters" and old_room.size_id == UniverseManager.SIZE_MEDIUM and old_room.pilots == 4,
		"an old app hosts with the old defaults (most clusters, medium, 4 pilots)")
	sv.on_settings_v2(1001, {"size": UniverseManager.SIZE_MEDIUM})
	sv.on_hello(1002, "join", "OLD PHONE", "dev-1002", room.code) # 1.0.2 and older send no caps first
	sv.on_settings_v2(1001, {"size": UniverseManager.SIZE_MICRO})
	check(room.size_id == UniverseManager.SIZE_MEDIUM and str(net.last(1001, "_cl_message")[0]) == "SOMEONE HERE NEEDS THE LATEST HOPERNOVA FOR MICRO",
		"an old phone in the lobby: MICRO is refused and the host is told")
	sv.on_leave(1002)
	sv.on_settings_v2(1001, {"size": UniverseManager.SIZE_MICRO, "pilots": 10, "goal": "race", "race_target": 5})
	check(room.size_id == UniverseManager.SIZE_MICRO, "once it has gone, MICRO is set")
	sv.on_hello(1003, "join", "OLD AGAIN", "dev-1003", room.code)
	check(sv._slot_of(room, 1003) == -1 and str(net.last(1003, "_cl_message")[0]) == "UPDATE HOPERNOVA TO JOIN THIS GAME",
		"an old phone cannot join a MICRO lobby")
	for peer in [1004, 1005, 1006]:
		sv.on_caps(peer, 2)
		sv.on_hello(peer, "join", "NEW %d" % peer, "dev-%d" % peer, room.code)
	check(sv._slot_of(room, 1004) >= 0 and sv._slot_of(room, 1006) >= 0, "new phones join it")

	# --- The match -------------------------------------------------------------------------
	sv.on_start_v2(1001, {})
	check(room.state == "playing" and room.gen.clusters.size() == 2, "it starts with 2 clusters")
	var per := {}
	for s in room.spawn_cluster.keys():
		var c := int(room.spawn_cluster[s])
		per[c] = int(per.get(c, 0)) + 1
	check(room.spawn_cluster.size() == 10 and per.get(0, 0) == 5 and per.get(1, 0) == 5,
		"10 pilots start 5 and 5 in the two clusters (%s)" % [per])
	check(sv.race_target_of(room) == 2, "FIRST TO 5 plays as FIRST TO 2 (%d)" % sv.race_target_of(room))
	var info: Dictionary = net.last(1004, "_cl_start")[0]
	check(int(info.get("size", -1)) == UniverseManager.SIZE_MICRO and int(info.get("race_target", 0)) == 2,
		"the phones get size MICRO and race target 2")
	sv.on_hello(1007, "join", "LATE OLD", "dev-1007", room.code)
	check(sv._slot_of(room, 1007) == -1 and str(net.last(1007, "_cl_message")[0]) == "UPDATE HOPERNOVA TO JOIN THIS GAME",
		"an old phone cannot join the running MICRO match")
	sv.on_caps(1008, 2)
	sv.on_hello(1008, "join", "LATE NEW", "dev-1008", room.code)
	check(sv._slot_of(room, 1008) >= 0, "a new phone joins it late (taking over an AI pilot)")
	for i in 30:
		sv.tick(0.5)
	check(true, "it runs for 15 s of server ticks")

	# --- Other sizes still spread starts ---------------------------------------------------
	sv.on_caps(2001, 2)
	sv.on_hello(2001, "host", "SMALL HOST", "dev-2001", "")
	var r2: MatchServer.Room = sv._room_of(2001)
	sv.on_settings_v2(2001, {"size": UniverseManager.SIZE_SMALL, "pilots": 3})
	sv.on_start_v2(2001, {})
	var cl: Array = r2.spawn_cluster.values()
	check(r2.gen.clusters.size() >= 8 and cl.size() == 3 and cl[0] != cl[1] and cl[1] != cl[2] and cl[0] != cl[2],
		"SMALL: 3 pilots start in 3 different clusters (%s)" % [cl])

	if dir != "":
		sv.tick(11.0)
		var hist = JSON.parse_string(FileAccess.get_file_as_string(dir + "/history.json"))
		var day: Dictionary = (hist["days"] as Dictionary).get(ServerStats.today(), {})
		var sizes: Array = day.get("sizes", [])
		check(sizes.size() == 4 and int(sizes[3]) == 1 and int(sizes[0]) == 1, "the day counts 1 MICRO and 1 SMALL match (%s)" % [sizes])
	done()
