extends "res://tests/test_case.gd"

# The server's side of powers (MatchPowers): one relic for the first ship, banking, regrowing,
# the wave and the nova, older phones, and AI pilots that use them.

class FakeNet extends Node:
	var sent: Array = []
	@warning_ignore("native_method_override")
	func rpc_id(peer: int, method: StringName, ...args: Array) -> Error:
		sent.append([peer, str(method), args])
		return OK
	func all(peer: int, method: String) -> Array:
		return sent.filter(func(s: Array) -> bool: return s[0] == peer and s[1] == method).map(func(s: Array) -> Array: return s[2])

var net: FakeNet
var sv: MatchServer
var room: MatchServer.Room


func game(caps_b: int, settings := {}) -> void:
	net = FakeNet.new()
	root.add_child(net)
	sv = MatchServer.new(net)
	sv.on_caps(1001, 4)
	sv.on_hello(1001, "host", "ANNA", "a", "")
	room = sv._rooms.values()[0]
	sv.on_caps(1002, caps_b)
	sv.on_hello(1002, "join", "BORIS", "b", room.code)
	var s := {"pilots": 2, "size": UniverseManager.SIZE_SMALL, "goal": "planets"}
	s.merge(settings, true)
	sv.on_start_v2(1001, s)


func stand(peer: int, at: Vector3) -> void:
	sv.on_pos(peer, at.x, at.y, 0, 0)


func owned(slot: int) -> int:
	return Array(room.planet_owner).count(slot)


func _initialize() -> void:
	game(3)
	check(room.powers == null and not net.all(1001, "_cl_start")[0][0].has("powers"), "with an older phone in the room there are no powers")
	check(net.all(1001, "_cl_lobby").back()[2]["powers_ok"] == false, "and the lobby says so")
	game(4, {"powers": false})
	check(room.powers == null, "the host can turn them off")
	game(4)
	var mp := room.powers
	check(mp != null and net.all(1002, "_cl_start")[0][0]["powers"]["relics"].size() == mp.relics.size() * 4, "with phones that know them, everyone gets the relics")
	sv.on_caps(1003, 3)
	room.pilots = 5
	sv.on_hello(1003, "join", "OLD", "c", room.code)
	check(net.all(1003, "_cl_message").back()[0].begins_with("UPDATE"), "an older phone cannot join it while it runs")

	# One relic, one winner.
	var cid := 1
	var id: int = room.gen.clusters[cid]["relic_ids"][0]
	var at: Vector3 = mp.relics[id]["pos"]
	stand(1001, at + Vector3(60, 0, 0))
	sv.on_relic(1001, MatchPowers.GRAB, id)
	check(mp.relics[id]["state"] == MatchPowers.FREE, "not from far away")
	stand(1001, at)
	stand(1002, at)
	sv.on_relic(1002, MatchPowers.GRAB, id)
	sv.on_relic(1001, MatchPowers.GRAB, id)
	check(mp.relics[id]["state"] == 1 and mp.purse(0)["carried"].is_empty(), "the first one there has it")
	check(net.all(1001, "_yc_relic").back()[3] == 1, "the other hears who")
	sv.on_relic(1002, MatchPowers.BANK, 0)
	check(mp.purse(1)["banked"] == 0, "no banking without a beacon of your own")
	sv.on_relic(1002, MatchPowers.DROP, 0)
	check(mp.relics[id]["state"] == MatchPowers.FREE and mp.purse(1)["carried"].is_empty(), "a broken ship loses it, back where it was")
	sv.on_relic(1002, MatchPowers.GRAB, id)
	stand(1002, room.gen.clusters[cid]["beacon_pos"])
	sv.on_beacon(1002, cid)
	sv.on_relic(1002, MatchPowers.BANK, 0)
	check(mp.purse(1)["banked"] == 1 and mp.relics[id]["state"] == MatchPowers.GONE, "banked at its own beacon")
	GameClock.skip(room.tuning.ms("relic_back_s") - 1000)
	sv.tick(0.01)
	check(mp.relics[id]["state"] == MatchPowers.GONE, "not back yet")
	GameClock.skip(1500)
	sv.tick(0.01)
	var new_at: Vector3 = mp.relics[id]["pos"]
	check(mp.relics[id]["state"] == MatchPowers.FREE and new_at != at and net.all(1001, "_yc_relic").back()[3] == MatchPowers.FREE, "after two minutes it is back, somewhere else")
	check(UniverseManager.wrapped_dist(new_at, room.gen.clusters[cid]["center"]) < float(room.gen.clusters[cid]["radius"]) + 10.0, "in the same cluster")

	# Colour wave.
	var mid: Vector3 = room.gen.clusters[cid]["center"]
	stand(1002, mid)
	sv.on_power(1002, MatchPowers.WAVE)
	check(owned(1) == 4 and mp.purse(1)["banked"] == 0, "a wave: 4 planets for one relic (%d)" % owned(1))
	check(net.all(1001, "_cl_planet").size() == 4 and net.all(1001, "_ye_power").back()[0]["planets"].size() == 4, "everyone sees it")
	sv.on_power(1002, MatchPowers.WAVE)
	check(owned(1) == 4 and net.all(1002, "_ye_power").back()[0]["no"] == MatchPowers.NO_RELICS, "without a relic, nothing")
	mp.purse(1)["banked"] = 5
	sv.on_power(1002, MatchPowers.WAVE)
	check(owned(1) == 4 and net.all(1002, "_ye_power").back()[0]["no"] == MatchPowers.NO_REST, "powers need a rest in between")

	# Nova: takes rivals' planets after a warning, but not a defended one.
	mp.purse(0)["banked"] = 3
	stand(1001, mid)
	stand(1002, mid + Vector3(300, 0, 0))
	sv.on_power(1001, MatchPowers.NOVA)
	var picked: PackedInt32Array = net.all(1002, "_ye_power").back()[0]["planets"]
	check(picked.size() == 10 and owned(0) == 0 and mp.purse(0)["banked"] == 0, "a nova marks 10 planets and waits")
	var mine := -1
	for p in picked:
		if room.planet_owner[p] == 1:
			mine = p
	check(mine >= 0, "some of them a rival's")
	stand(1002, room.gen.planets[mine]["pos"])
	var guarded := Array(picked).filter(func(p: int) -> bool: return sv.defender_of(room, p, 0) == 1).size()
	GameClock.skip(room.tuning.ms("nova_s") + 100)
	stand(1001, mid)
	stand(1002, room.gen.planets[mine]["pos"])
	sv.tick(0.01)
	check(room.planet_owner[mine] == 1 and owned(0) == 10 - guarded and guarded >= 1, "then it takes them, except what the rival defends (%d)" % owned(0))

	# Wide guard: planets near the ship are defended, not just the one it is on.
	GameClock.skip(room.tuning.ms("power_rest_s"))
	stand(1001, mid)
	stand(1002, mid)
	var far_one := -1
	for p in room.gen.planets.size():
		var pd: Dictionary = room.gen.planets[p]
		var d := UniverseManager.wrapped_dist(mid, pd["pos"])
		if room.planet_owner[p] == 0 and d < 24.0 and sv.defender_of(room, p, 1) == Factions.NONE:
			far_one = p
	check(far_one >= 0, "a planet of ours near by has no defender")
	mp.purse(0)["banked"] = 2
	sv.on_power(1001, MatchPowers.GUARD)
	check(mp.purse(0)["banked"] == 0 and sv.defender_of(room, far_one, 1) == 0, "with a wide guard it has")
	check(not mp.targets(1, MatchPowers.NOVA).has(far_one), "a rival's nova spares it")
	check(int(sv._start_info(room, 1)["powers"]["guards"][0]) > 40000, "a phone that comes back knows of the guard")
	stand(1001, mid + Vector3(200, 0, 0))
	check(sv.defender_of(room, far_one, 1) == Factions.NONE, "it goes with the ship")
	GameClock.skip(room.tuning.ms("guard_s"))
	stand(1001, mid)
	stand(1002, mid)
	check(sv.defender_of(room, far_one, 1) == Factions.NONE, "and ends after 45 seconds")

	# Map jump: to the edge of a cluster, on a calm planet; not to where the pilot is.
	mp.purse(0)["banked"] = 2
	var home := 0
	for c in room.gen.clusters:
		if UniverseManager.wrapped_dist(mid, c["center"]) < float(c["radius"]):
			home = int(c["id"])
	for bad in [home, -1, 999]:
		sv.on_power(1001, MatchPowers.JUMP, bad)
	check(mp.purse(0)["banked"] == 2 and net.all(1001, "_ye_power").back()[0]["no"] == MatchPowers.NO_PLACE, "no jump to here or nowhere, and it costs nothing")
	for c in room.gen.clusters:
		if int(c["id"]) == home:
			continue
		var land := mp.landing(int(c["id"]), mid)
		var hits := room.gen.planets.filter(func(pd): return UniverseManager.wrapped_dist(land, pd["pos"]) < float(pd["radius"]) + 0.4).size()
		if hits > 0 or UniverseManager.wrapped_dist(land, c["center"]) > float(c["radius"]) + 12.0:
			check(false, "a jump to cluster %d ends in the open" % int(c["id"]))
	var to := (home + 1) % room.gen.clusters.size()
	sv.on_power(1001, MatchPowers.JUMP, to)
	var jump: Dictionary = net.all(1002, "_ye_power").back()[0]
	check(mp.purse(0)["banked"] == 0 and int(jump["cid"]) == to, "a jump costs 2")
	check(UniverseManager.wrapped_dist(mp._here(0), room.gen.clusters[to]["center"]) < float(room.gen.clusters[to]["radius"]) + 12.0, "and the server has the ship there")

	# Clear out: rivals can take nothing in the cluster for 15 seconds, its pilot can.
	GameClock.skip(room.tuning.ms("power_rest_s"))
	var c0: Dictionary = room.gen.clusters[home]
	var centre: Vector3 = c0["center"]
	var b0: Vector3 = c0["beacon_pos"]
	stand(1001, centre + Vector3(400, 0, 0) if mp.cluster_at(centre + Vector3(400, 0, 0)) < 0 else centre + Vector3(0, 97, 0))
	mp.purse(0)["banked"] = 20
	if mp.cluster_at(mp._here(0)) < 0:
		sv.on_power(1001, MatchPowers.CLEAR)
		check(net.all(1001, "_ye_power").back()[0]["no"] == MatchPowers.NO_CLUSTER and mp.purse(0)["banked"] == 20, "nothing to clear out in the void")
	stand(1001, b0)
	stand(1002, b0)
	room.beacon_owner[home] = Factions.NONE
	sv.on_power(1001, MatchPowers.CLEAR)
	check(mp.purse(0)["banked"] == 15 and mp.shut_for(1, home) and not mp.shut_for(0, home), "a clear out costs 5 and shuts the cluster to rivals")
	sv.on_beacon(1002, home)
	check(room.beacon_owner[home] == Factions.NONE, "a rival can't light its beacon")
	var free := -1
	for p in c0["planet_ids"]:
		if room.planet_owner[int(p)] == Factions.NONE:
			free = int(p)
	stand(1002, room.gen.planets[free]["pos"])
	sv.on_claim(1002, free)
	check(room.planet_owner[free] == Factions.NONE, "nor take a planet")
	GameClock.skip(room.tuning.ms("clear_s") + 100)
	sv.tick(0.01)
	stand(1002, room.gen.planets[free]["pos"])
	sv.on_claim(1002, free)
	check(mp.closed.is_empty() and room.planet_owner[free] == 1, "after 15 seconds it can")

	# Conquest: ten seconds, stopped by a touch of the beacon; half the relics come back.
	stand(1001, room.gen.planets[int(c0["planet_ids"][0])]["pos"])
	stand(1002, b0 + Vector3(30, 0, 0))
	sv.on_power(1001, MatchPowers.CONQUEST)
	check(mp.purse(0)["banked"] == 5 and mp.conquests.size() == 1, "a conquest costs 10")
	sv.tick(0.01)
	check(mp.conquests.size() == 1, "and goes on while nobody is at the beacon")
	check(sv._start_info(room, 1)["powers"]["conquests"].size() == 1, "a phone that comes back knows of it")
	stand(1002, b0 + Vector3(3, 0, 0))
	sv.tick(0.01)
	var stop: Dictionary = net.all(1001, "_ye_power").back()[0]
	check(mp.conquests.is_empty() and mp.purse(0)["banked"] == 10 and int(stop["stopped"]) == 1, "a rival at the beacon stops it; 5 come back")
	GameClock.skip(room.tuning.ms("power_rest_s") + 100)
	stand(1001, b0)
	sv.on_power(1001, MatchPowers.CONQUEST)
	check(mp.purse(0)["banked"] == 10 and net.all(1001, "_ye_power").back()[0]["no"] == MatchPowers.NO_MORE, "only one a match")
	# The rival's own, all the way; and one that leaves.
	mp.purse(1)["banked"] = 10
	stand(1001, b0 + Vector3(40, 0, 0))
	stand(1002, b0)
	sv.on_power(1002, MatchPowers.CONQUEST)
	GameClock.skip(room.tuning.ms("conquest_s") + 100)
	stand(1001, b0 + Vector3(40, 0, 0))
	stand(1002, b0)
	sv.tick(0.01)
	check(c0["planet_ids"].all(func(p): return room.planet_owner[int(p)] == 1) and room.beacon_owner[home] == 1 and room.cluster_owner[home] == 1, "left alone for 10 seconds, all of the cluster is its pilot's")
	mp.purse(0)["used"] = false
	mp.purse(0)["banked"] = 10
	stand(1002, b0 + Vector3(60, 0, 0))
	stand(1001, b0)
	sv.on_power(1001, MatchPowers.CONQUEST)
	stand(1001, centre + Vector3(0, 250, 0) if mp.cluster_at(centre + Vector3(0, 250, 0)) != home else centre + Vector3(250, 0, 0))
	sv.tick(0.01)
	check(mp.conquests.is_empty() and int(net.all(1002, "_ye_power").back()[0]["stopped"]) == -1, "it ends when its pilot leaves the cluster")
	stand(1001, mid)
	GameClock.skip(room.tuning.ms("power_rest_s"))

	# Upgrades are paid from the same purse.
	mp.purse(0)["banked"] = 2
	sv.on_relic(1001, MatchPowers.BUY, 0)
	sv.on_relic(1001, MatchPowers.BUY, 0)
	check(mp.purse(0)["banked"] == 1, "an upgrade costs 1, and the next one 2, which is not there")
	sv.on_relic(1001, 99, -5)
	sv.on_power(1001, -1)
	sv.on_power(1001, 99)
	sv.on_relic(1001, MatchPowers.BUY, 999)
	sv.on_relic(1001, MatchPowers.GRAB, 99999)
	check(mp.purse(0)["banked"] == 1, "nonsense changes nothing")

	# A micro universe full of pilots, all AI but one, each level.
	for skill in 3:
		game(4, {"pilots": 10, "ai_skill": skill, "size": UniverseManager.SIZE_MICRO, "duration_s": 600})
		mp = room.powers
		check(mp.relics.size() == 15, "ten pilots share 15 relics")
		var clear := 0
		for r in mp.relics:
			var ok := true
			for pd in room.gen.planets:
				ok = ok and UniverseManager.wrapped_dist(r["pos"], pd["pos"]) > float(pd["radius"]) + 1.0
			clear += int(ok)
		check(clear == 15, "none of them inside a planet (%d)" % clear)
		while room.state == "playing":
			GameClock.skip(100)
			sv.tick(0.1)
		var used := net.all(1001, "_ye_power").filter(func(a: Array) -> bool: return not a[0].has("no") and int(a[0].get("ms", 1)) != 0)
		check(used.size() >= [1, 4, 4][skill], "level %d: the 8 AI pilots used %d powers in 10 minutes: %s" % [skill, used.size(), [0, 1, 2, 3, 4, 5].map(func(k: int) -> int: return used.filter(func(a: Array) -> bool: return a[0]["kind"] == k).size())])
	done()
