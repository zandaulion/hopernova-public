extends "res://tests/test_case.gd"

# Ship-to-ship test.
# Server (fake network): defend by presence, wells relayed to rivals, caps gating.
# Client (main scene): bumps, slipstream, planet shields, rival wells.

class FakeNet extends Node:
	var sent: Array = []
	@warning_ignore("native_method_override")
	func rpc_id(peer: int, method: StringName, ...args: Array) -> Error:
		while args.size() < 6:
			args.append(null)
		sent.append([peer, str(method), args])
		return OK
	func last(peer: int, method: String) -> Array:
		for i in range(sent.size() - 1, -1, -1):
			if int(sent[i][0]) == peer and sent[i][1] == method:
				return sent[i][2]
		return []
	func count(peer: int, method: String) -> int:
		return sent.filter(func(s): return int(s[0]) == peer and s[1] == method).size()

var frame := 0
var main
var gm
var u
var a
var ink
var step := 0
var t0 := 0
var mark := {}
var bumps := 0

func _at(sv: MatchServer, peer: int, p: Vector3) -> void:
	sv.on_pos(peer, p.x, p.y, 0.0, 0.0)

func _initialize() -> void:
	_server_checks()
	var scene: PackedScene = load("res://scenes/main.tscn")
	root.add_child(scene.instantiate())


func _server_checks() -> void:
	var net := FakeNet.new()
	root.add_child(net)
	var sv := MatchServer.new(net)
	sv.on_hello(1001, "host", "ANNA", "dev-a", "")
	var room: MatchServer.Room = sv._room_of(1001)
	sv.on_hello(1002, "join", "BORIS", "dev-b", room.code)
	sv.on_hello(1003, "join", "OLDIE", "dev-c", room.code)
	sv.on_caps(1001, 1)
	sv.on_caps(1002, 1) # 1003 is an old phone: no caps
	sv.on_settings_v2(1001, {"pilots": 4})
	sv.on_start_v2(1001, {})
	room.bots.clear()
	var A := sv._slot_of(room, 1001)
	var B := sv._slot_of(room, 1002)
	var C := sv._slot_of(room, 1003)
	var ai := int(sv._ai_slots(room)[0])
	check(room.state == "playing" and sv._ai_slots(room).size() == 1, "a match: three people and one AI")

	var pid := int(room.gen.clusters[0]["planet_ids"][0])
	var ppos: Vector3 = room.gen.planets[pid]["pos"]
	var far := UniverseManager.wrap_pos(ppos + Vector3(200.0, 0.0, 0.0))
	_at(sv, 1001, ppos)
	sv.on_claim(1001, pid)
	check(room.planet_owner[pid] == A, "A claims a planet")
	_at(sv, 1002, ppos)
	sv.on_claim(1002, pid)
	check(room.planet_owner[pid] == A, "with A's ship on it, B cannot take it")
	var msg: Array = net.last(1002, "_xu_defended")
	check(msg.size() > 0 and int(msg[0]) == pid and int(msg[1]) == A, "B hears it is defended, and by whom")
	_at(sv, 1003, ppos)
	sv.on_claim(1003, pid)
	check(room.planet_owner[pid] == A and net.count(1003, "_xu_defended") == 0, "an old phone is refused too, without the new message")
	var edge := ppos + Vector3(float(room.gen.planets[pid]["radius"]) + float(room.gen.planets[pid]["gravity_range"]) - 0.3, 0.0, 0.0)
	_at(sv, 1001, edge)
	sv.on_claim(1002, pid)
	check(room.planet_owner[pid] == A, "still defended from the edge of its pull")
	_at(sv, 1001, far)
	sv.on_claim(1002, pid)
	check(room.planet_owner[pid] == B, "A flies off: B takes it")
	# A stale position does not defend.
	_at(sv, 1001, ppos)
	room.players[B]["pos_ms"] = GameClock.msec() - MatchServer.STALE_POS_MS - 100
	sv.on_claim(1001, pid)
	check(room.planet_owner[pid] == A, "an owner whose position is stale does not defend")
	# A dropped-out owner does not defend.
	_at(sv, 1001, ppos)
	room.players[A]["peer"] = 0
	_at(sv, 1002, ppos)
	sv.on_claim(1002, pid)
	check(room.planet_owner[pid] == B, "an owner who dropped out does not defend")
	room.players[A]["peer"] = 1001
	# An AI pilot defends too.
	room.planet_owner[pid] = ai
	room.players[ai]["x"] = ppos.x
	room.players[ai]["y"] = ppos.y
	room.players[ai]["pos_ms"] = GameClock.msec()
	_at(sv, 1001, ppos)
	sv.on_claim(1001, pid)
	check(room.planet_owner[pid] == ai, "an AI pilot sitting on its planet defends it")
	check(sv.defender_of(room, pid, A) == ai and sv.defender_of(room, pid, ai) == Factions.NONE, "defender_of: the owner, never for itself")

	# Wells.
	_at(sv, 1001, ppos)
	var before_b := net.count(1002, "_xw_well")
	sv.on_well(1001, ppos.x + 3.0, ppos.y, 99.0, 99.0, 9.0)
	var w: Array = net.last(1002, "_xw_well")
	check(net.count(1002, "_xw_well") == before_b + 1 and int(w[0]) == A, "B gets A's well")
	check(float(w[3]) <= MatchServer.WELL_MAX_LOOP_R and float(w[4]) <= MatchServer.WELL_MAX_LIFE and float(w[5]) <= 3.0, "its size, life and reach are clamped (%s)" % [w.slice(3, 6)])
	check(net.count(1001, "_xw_well") == 0, "A does not get its own well back")
	check(net.count(1003, "_xw_well") == 0, "an old phone does not get it")
	sv.on_well(1001, ppos.x, ppos.y, 1.5, 3.4, 1.0)
	check(net.count(1002, "_xw_well") == before_b + 1, "a second well within %d ms is dropped" % MatchServer.WELL_MIN_MS)
	GameClock.skip(MatchServer.WELL_MIN_MS + 10)
	sv.on_well(1001, far.x, far.y, 1.5, 3.4, 1.0)
	check(net.count(1002, "_xw_well") == before_b + 1, "a well far from A's ship is dropped")
	sv.on_well(1001, NAN, ppos.y, 1.5, 3.4, 1.0)
	check(net.count(1002, "_xw_well") == before_b + 1, "a NaN well is dropped")
	sv.on_well(1001, ppos.x, ppos.y, 1.5, 3.4, 1.0)
	check(net.count(1002, "_xw_well") == before_b + 2, "a proper one later goes through")
	sv.on_peer_left(1002)
	check(not sv._caps.has(1002), "caps are forgotten when a phone leaves")
	sv.tick(0.5)
	check(true, "the room ticks with the new rules")
	net.queue_free()


func _process(_delta: float) -> bool:
	frame += 1
	main = root.get_node_or_null("Main")
	if main == null:
		return false
	gm = main.get_node("GameManager")
	u = main.get_node("UniverseManager")
	a = main.get_node("Astronaut")
	ink = main.get_node("InkManager")
	if frame == 3:
		u.generate_universe(4242)
		gm._start_continue()
		gm._breach_grace = 999.0
		a.bumped.connect(func(_p, _s): bumps += 1)
		return false
	if frame < 10:
		return false
	main.get_node("ProgressionManager").hull = 100.0
	match step:
		0:
			# --- Bump, directly -------------------------------------------------------------
			var p = u.planets[0]
			var pos: Vector3 = UniverseManager.wrap_pos(p["pos"] + Vector3(0.0, float(p["radius"]) + 4.0, 0.0))
			a.warp_rescue_to(pos)
			a.velocity = Vector3.ZERO
			u.update_streaming(pos, pos, true)
			var ok: bool = a.apply_bump(Vector3.RIGHT, Vector3(4.0, 0.0, 0.0), 2)
			check(ok and a.velocity.x > 14.0 and a.velocity.x < 32.1, "a bump pushes the ship away hard (%.1f m/s)" % a.velocity.x)
			check(not a.apply_bump(Vector3.RIGHT, Vector3.ZERO, 2), "not again within the cooldown")
			check(bumps == 1, "and says so once")
			t0 = frame
			step = 1
		1:
			# Wait for the cooldown itself: headless frames run faster than real time.
			if a._bump_cooldown > 0.0 and frame - t0 < 2000:
				return false
			check(a.apply_bump(Vector3.LEFT, Vector3.ZERO, 2), "after the cooldown it bumps again")
			# --- Bump through the match loop: a rival ghost right next to the ship -----------
			gm._in_match = true
			Factions.me = 0
			if gm._ghosts == null:
				gm._ghosts = GhostShips.new()
				main.add_child(gm._ghosts)
				gm._ghosts.setup(a)
			a.velocity = Vector3.ZERO
			a._bump_cooldown = 0.0
			bumps = 0
			t0 = frame
			step = 2
		2:
			if bumps == 0 and frame - t0 < 40:
				# The rival keeps right beside us until it touches.
				var here: Vector3 = UniverseManager.wrap_pos(a.position)
				mark["start"] = here
				var rp := here + Vector3(0.6, 0.0, 0.0)
				gm._ghosts.apply_reports(PackedFloat32Array([3, rp.x, rp.y, 0.0, 0.0]))
				gm._ghosts._ghosts[3]["shown"] = UniverseManager.wrap_pos(rp)
				return false
			if frame - t0 < 60 and bumps > 0 and not mark.has("bumped_at"):
				mark["bumped_at"] = frame
			if frame - int(mark.get("bumped_at", t0)) < 15 and frame - t0 < 60:
				return false
			check(bumps >= 1, "a rival ship touching yours bumps it (%d)" % bumps)
			var moved: Vector3 = UniverseManager.shortest_delta(UniverseManager.wrap_pos(mark["start"]), UniverseManager.wrap_pos(a.position))
			check(moved.x < -0.5, "away from the rival (%.1f m)" % moved.x)
			# --- Slipstream top speed, in the void --------------------------------------------
			gm._ghosts.apply_reports(PackedFloat32Array())
			var spot := _void_spot()
			a.warp_rescue_to(spot)
			u.update_streaming(spot, spot, true)
			t0 = frame
			step = 30
		30:
			if frame - t0 < 30:
				return false
			a.set_slipstream(Vector3.RIGHT, 1.0, 3)
			a.velocity = Vector3(25.0, 0.0, 0.0)
			t0 = frame
			step = 3
		3:
			if frame - t0 < 2:
				return false
			check(a.is_slipstreaming() and a.slipstream_slot() == 3, "in a slipstream")
			var with_slip: float = a.velocity.length()
			check(with_slip > 22.5, "its top speed is above the normal 22 (%.1f)" % with_slip)
			t0 = frame
			step = 4
		4:
			if frame - t0 < 30:
				return false
			check(not a.is_slipstreaming(), "it lapses without a rival in front")
			a.velocity = Vector3(25.0, 0.0, 0.0)
			t0 = frame
			step = 5
		5:
			if frame - t0 < 2:
				return false
			check(a.velocity.length() <= 22.01, "and the top speed is back to 22 (%.1f)" % a.velocity.length())
			# --- Slipstream through the match loop -----------------------------------------
			step = 6
			t0 = frame
		6, 7:
			# A rival 4 m ahead, flying the same way at 15 m/s: we should be in its wake.
			# (step 7: flying the other way: no wake.)
			var dir := Vector3.RIGHT if step == 6 else Vector3.LEFT
			a.velocity = Vector3(14.0, 0.0, 0.0)
			var here: Vector3 = UniverseManager.wrap_pos(a.position)
			var rp := here + Vector3(4.0, 0.3, 0.0)
			gm._ghosts.apply_reports(PackedFloat32Array([3, rp.x, rp.y, dir.x * 15.0, 0.0]))
			gm._ghosts._ghosts[3]["shown"] = UniverseManager.wrap_pos(rp)
			a._slip_time = 0.0
			gm._update_ship_contacts(1.0 / 60.0)
			if step == 6:
				check(a.is_slipstreaming() and a.slipstream_slot() == 3, "close behind a fast rival: slipstream")
				a._slip_time = 0.0
				step = 7
			else:
				check(not a.is_slipstreaming(), "behind one flying the other way: none")
				gm._ghosts.apply_reports(PackedFloat32Array())
				step = 8
		8:
			# --- Shields ------------------------------------------------------------------
			var p = u.planets[0]
			var pid := int(p["id"])
			var ppos: Vector3 = UniverseManager.wrap_pos(p["pos"])
			u.update_streaming(ppos, ppos, true)
			u.claim_planet(pid, 0)
			u.update_shields({0: ppos})
			var node = u._spawned_planets.get(pid)
			check(node != null and node.is_shielded(), "a planet with its owner on it shows a shield")
			u.update_shields({0: UniverseManager.wrap_pos(ppos + Vector3(80.0, 0.0, 0.0))})
			check(node != null and not node.is_shielded(), "and drops it when the owner leaves")
			u.update_shields({5: ppos})
			check(node != null and not node.is_shielded(), "a rival near it raises no shield")
			# --- Rival wells -------------------------------------------------------------
			var p2 = u.planets[1]
			var pos2: Vector3 = UniverseManager.wrap_pos(p2["pos"] + Vector3(0.0, float(p2["radius"]) + 0.7, 0.0))
			a.warp_rescue_to(pos2)
			a.velocity = Vector3.ZERO
			u.update_streaming(pos2, pos2, true)
			var drawn := [0]
			ink.well_drawn.connect(func(_c, _r, _l, _m): drawn[0] += 1)
			mark["drawn"] = drawn
			gm._on_rival_well(3, UniverseManager.wrap_pos(pos2 + Vector3(0.0, 4.0, 0.0)), 1.5, 3.4, 1.0)
			var all: Array = ink.get_active_singularities()
			check(all.size() == 1 and all[0].rival, "a rival's well appears here")
			check(ink.get_own_singularities().is_empty(), "but it is not one of ours (no meteors, no beacons)")
			check(drawn[0] == 0, "and is not sent back to the server")
			gm._on_rival_well(Factions.me, UniverseManager.wrap_pos(pos2), 1.5, 3.4, 1.0)
			check(ink.get_active_singularities().size() == 1, "our own slot's well is ignored")
			mark["closest"] = INF
			mark["c"] = all[0].global_position
			t0 = frame
			step = 9
		9:
			mark["closest"] = minf(mark["closest"], a.global_position.distance_to(mark["c"]))
			if a._held_well != null:
				mark["held"] = true
			if frame - t0 < 120:
				return false
			check(mark.get("held", false) or mark["closest"] < 1.6, "it pulls our ship (closest %.1f m)" % mark["closest"])
			# Our own well is announced for the server.
			var s := InkStroke.new()
			s.setup(InkStroke.InkType.MATTER, null, null, 3.0)
			ink.add_child(s)
			var c: Vector3 = a.global_position + Vector3(0.0, 5.0, 0.0)
			for k in range(0, 26):
				var t := TAU * float(k) / 24.0
				s.add_point(c + Vector3(cos(t), sin(t), 0.0) * 1.5)
			ink._finalize_stroke(s)
			check(mark["drawn"][0] == 1, "drawing our own well announces it")
			done()
			return true
	return false


## A point at least 60 m from every planet.
func _void_spot() -> Vector3:
	for i in range(400):
		var p := Vector3(fmod(37.0 * i, UniverseManager.UNIVERSE_W), fmod(91.0 * i + 13.0, UniverseManager.UNIVERSE_H), 0.0)
		var ok := true
		for pl in u.planets:
			if UniverseManager.wrapped_dist(p, pl["pos"]) < 60.0:
				ok = false
				break
		if ok:
			return p
	return Vector3(1.0, 1.0, 0.0)
