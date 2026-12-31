extends "res://tests/test_case.gd"

# Trap planets on the match server: a rival circling a captured cluster's trap three times
# wipes it back to nobody, for everyone.

class FakeNet extends Node:
	var sent: Array = []
	@warning_ignore("native_method_override")
	func rpc_id(peer: int, method: StringName, ...args: Array) -> Error:
		while args.size() < 3:
			args.append(null)
		sent.append([peer, str(method), args])
		return OK


func _at(sv: MatchServer, peer: int, p: Vector3) -> void:
	sv.on_pos(peer, p.x, p.y, 0.0, 0.0)

func _states(net: FakeNet, peer: int) -> Array:
	return net.sent.filter(func(s): return s[0] == peer and s[1] == "_tr_state").map(func(s): return s[2])

func _initialize() -> void:
	var net := FakeNet.new()
	root.add_child(net)
	var sv := MatchServer.new(net)
	sv.on_hello(1001, "host", "ANNA", "dev-a", "")
	var room: MatchServer.Room = sv._rooms.values()[0]
	sv.on_hello(1002, "join", "BORIS", "dev-b", room.code)
	sv.on_start(1001, 600, 0, 1)
	var a := 0
	var b := 1
	var cid := 0
	var trap := int(room.gen.clusters[cid].get("trap", -1))
	check(trap >= 0 and room.trap_charge.get(trap, -9) == 0, "the server knows the cluster's trap (%d) at charge 0" % trap)
	var start_info: Dictionary = net.sent.filter(func(s): return s[1] == "_cl_start")[0][2][0]
	check(start_info.has("trap_charge") and int(start_info["trap_charge"].get(trap, -9)) == 0, "the start info carries trap charges")

	# A captures cluster 0, trap planet included.
	var ids: Array = room.gen.clusters[cid]["planet_ids"]
	for pid in ids:
		_at(sv, 1001, room.gen.planets[int(pid)]["pos"])
		sv.on_claim(1001, int(pid))
	var bpos: Vector3 = room.gen.clusters[cid]["beacon_pos"]
	_at(sv, 1001, bpos)
	sv.on_beacon(1001, cid)
	check(room.cluster_owner[cid] == a, "A holds the cluster")

	# B, far away, cannot heat it.
	var tpos: Vector3 = room.gen.planets[trap]["pos"]
	_at(sv, 1002, UniverseManager.wrap_pos(tpos + Vector3(300, 0, 0)))
	sv.on_trap_loop(1002, trap)
	check(int(room.trap_charge[trap]) == 0, "a loop reported from far away is ignored")
	# Not a trap planet: ignored.
	_at(sv, 1002, room.gen.planets[int(ids[0])]["pos"])
	sv.on_trap_loop(1002, int(ids[0]))
	check(not room.trap_charge.has(int(ids[0])), "a loop round an ordinary planet is ignored")

	_at(sv, 1002, tpos + Vector3(0, float(room.gen.planets[trap]["radius"]) + 0.5, 0))
	sv.on_trap_loop(1002, trap)
	check(int(room.trap_charge[trap]) == 1, "B's first loop: charge 1")
	var sa := _states(net, 1001)
	var sb := _states(net, 1002)
	check(sa.size() == 1 and sb.size() == 1 and sa[0] == [trap, 1, b], "both phones hear it, with who did it (%s)" % [sa])
	sv.on_trap_loop(1002, trap)
	check(int(room.trap_charge[trap]) == 1, "a second loop at once is too soon")
	GameClock.skip(900)
	sv.on_trap_loop(1002, trap)
	check(int(room.trap_charge[trap]) == 2, "second loop: 2")
	GameClock.skip(900)
	sv.on_trap_loop(1002, trap)
	var left := 0
	for pid in ids:
		if room.planet_owner[int(pid)] != Factions.NONE:
			left += 1
	check(left == 0 and room.beacon_owner[cid] == Factions.NONE and room.cluster_owner[cid] == Factions.NONE, "third loop: supernova, the cluster is nobody's (%d planets left)" % left)
	check(int(room.trap_charge[trap]) == PlanetEffects.TRAP_RESTING, "the trap rests")
	check(_states(net, 1001).back() == [trap, PlanetEffects.TRAP_LOOPS, b], "phones hear the supernova")
	GameClock.skip(900)
	sv.on_trap_loop(1002, trap)
	check(int(room.trap_charge[trap]) == PlanetEffects.TRAP_RESTING, "loops while it rests are ignored")

	# The cluster can be captured again from scratch.
	for pid in ids:
		_at(sv, 1002, room.gen.planets[int(pid)]["pos"])
		sv.on_claim(1002, int(pid))
	_at(sv, 1002, bpos)
	sv.on_beacon(1002, cid)
	check(room.cluster_owner[cid] == b, "B can capture the wiped cluster")

	# Rest over: back to 0; left alone after heating: cools a stage.
	var now := GameClock.msec()
	room.trap_rest_until[trap] = now - 1
	sv._cool_traps(room, now)
	check(int(room.trap_charge[trap]) == 0 and _states(net, 1001).back() == [trap, 0, Factions.NONE], "after its rest it wakes at 0")
	GameClock.skip(900)
	_at(sv, 1001, tpos)
	sv.on_trap_loop(1001, trap)
	GameClock.skip(900)
	sv.on_trap_loop(1001, trap)
	check(int(room.trap_charge[trap]) == 2, "A heats it to 2")
	sv._cool_traps(room, GameClock.msec() + 5000)
	check(int(room.trap_charge[trap]) == 2, "not cooled after 5 s")
	sv._cool_traps(room, GameClock.msec() + int(PlanetEffects.TRAP_COOL_S * 1000.0) + 10)
	check(int(room.trap_charge[trap]) == 1, "cooled to 1 after %d s alone" % int(PlanetEffects.TRAP_COOL_S))

	# Every cluster's trap is tracked, and a fresh match starts them cold.
	var traps := 0
	for c in room.gen.clusters:
		if int(c.get("trap", -1)) >= 0:
			traps += 1
	check(room.trap_charge.size() == traps and traps == room.gen.clusters.size(), "all %d traps tracked" % traps)
	done()
