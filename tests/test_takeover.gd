extends "res://tests/test_case.gd"

# Takeover test: a captured cluster can be taken by whoever then holds its beacon + 60%;
# until then it stays with its owner. Also: the client applies the same rule, a rival's
# beacon fires defense comets, and AI pilots take rivals' clusters in a long match.

class FakeNet extends Node:
	var sent: Array = []
	@warning_ignore("native_method_override")
	func rpc_id(peer: int, method: StringName, ...args: Array) -> Error:
		while args.size() < 3:
			args.append(null)
		sent.append([peer, str(method), args])
		return OK

var frame := 0
var om: ObstacleManager
var target: Node3D
var fired := 0

func _claim_at(sv: MatchServer, room: MatchServer.Room, peer: int, pid: int) -> void:
	var p: Vector3 = room.gen.planets[pid]["pos"]
	sv.on_pos(peer, p.x, p.y, 0.0, 0.0)
	sv.on_claim(peer, pid)

func _initialize() -> void:
	var net := FakeNet.new()
	root.add_child(net)
	var sv := MatchServer.new(net)
	sv.on_hello(1001, "host", "ANNA", "dev-a", "")
	var room: MatchServer.Room = sv._rooms.values()[0]
	sv.on_hello(1002, "join", "BORIS", "dev-b", room.code)
	sv.on_start(1001, 600, 0, 1)
	check(room.state == "playing" and room.bots.is_empty(), "a match with two people and no AI")
	var a := 0
	var b := 1
	var cid := 0
	var ids: Array = room.gen.clusters[cid]["planet_ids"]
	var needed := UniverseManager.needed_for(ids.size(), room.tuning.num("capture_share"))
	var bpos: Vector3 = room.gen.clusters[cid]["beacon_pos"]
	for i in needed:
		_claim_at(sv, room, 1001, int(ids[i]))
	sv.on_pos(1001, bpos.x, bpos.y, 0.0, 0.0)
	sv.on_beacon(1001, cid)
	check(room.cluster_owner[cid] == a, "A captures the cluster (beacon + %d/%d)" % [needed, ids.size()])
	var start_info: Dictionary = net.sent.filter(func(s): return s[1] == "_cl_start")[0][2][0]
	check(start_info.has("cluster_owners"), "the start info carries cluster owners")

	sv.on_pos(1001, 5000.0, 5000.0, 0.0, 0.0) # A flies off, or it would guard what it is near
	# B takes the rest of the planets and then A's planets, one by one.
	var order: Array = []
	for i in range(needed, ids.size()):
		order.append(int(ids[i]))
	for i in needed:
		order.append(int(ids[i]))
	var taken_at := -1
	for k in order.size():
		_claim_at(sv, room, 1002, int(order[k]))
		if k + 1 == needed:
			check(room.cluster_owner[cid] == a, "B with %d planets but no beacon: still A's" % needed)
			sv.on_pos(1002, bpos.x, bpos.y, 0.0, 0.0)
			sv.on_beacon(1002, cid)
			if room.cluster_owner[cid] == b:
				taken_at = k + 1
			break
	check(taken_at == needed, "B's beacon + %d planets takes it (%d)" % [needed, taken_at])
	# A now holds fewer than 60% and no beacon: it stays B's even if A takes some back.
	_claim_at(sv, room, 1001, int(order[0]))
	check(room.cluster_owner[cid] == b, "A taking a planet back does not undo it")
	sv.on_pos(1001, bpos.x, bpos.y, 0.0, 0.0)
	sv.on_beacon(1001, cid)
	check(room.cluster_owner[cid] == b, "A's beacon without 60% does not either")

	# --- AI pilots take rivals' clusters in a long match ----------------------------
	sv._end_match(room)
	var net2 := FakeNet.new()
	root.add_child(net2)
	var sv2 := MatchServer.new(net2)
	sv2.on_hello(2001, "host", "CARLA", "dev-c", "")
	var r2: MatchServer.Room = sv2._rooms.values()[0]
	sv2.on_start(2001, 3600, 6, 2)
	var t := 0.0
	var takes := 0
	var prev := r2.cluster_owner.duplicate()
	while t < 2400.0 and r2.state == "playing":
		sv2.on_pos(2001, 5.0, 5.0, 0.0, 0.0)
		sv2.tick(0.05)
		t += 0.05
		for c in r2.cluster_owner.size():
			if prev[c] != Factions.NONE and r2.cluster_owner[c] != prev[c]:
				takes += 1
		prev = r2.cluster_owner.duplicate()
	var free := 0
	for c in r2.cluster_owner:
		if c == Factions.NONE:
			free += 1
	print("  40 min, 6 HARD AI: %d takeovers, %d clusters still free, state %s" % [takes, free, r2.state])
	check(takes > 0, "AI pilots take clusters from each other (%d)" % takes)
	sv2._end_match(r2)

	# --- Defense comets ------------------------------------------------------------
	om = ObstacleManager.new()
	root.add_child(om)
	var ink := InkManager.new()
	root.add_child(ink)
	om.initialize(ink)
	om.set_spawning_enabled(true)
	target = Node3D.new()
	root.add_child(target)
	target.position = Vector3(10, 0, 0)

func _process(delta: float) -> bool:
	frame += 1
	if om == null:
		return false
	var beacon := Vector3(0, 0, 0)
	if frame < 60 * 12:
		if om.update_defense(1.0 / 60.0, beacon, Color.RED, target).is_finite():
			fired += 1
	elif frame == 60 * 12:
		print("  %d comets in 12 s" % fired)
		check(fired >= 2 and fired <= 4, "a rival beacon fires every ~4 s (%d in 12 s)" % fired)
		var n := 0
		for m in om._active_meteors:
			if is_instance_valid(m) and m is DefenseComet:
				n += 1
		check(n <= ObstacleManager.DEFENSE_MAX_ACTIVE, "never more than %d in flight (%d)" % [ObstacleManager.DEFENSE_MAX_ACTIVE, n])
		fired = 0
	elif frame < 60 * 20:
		if om.update_defense(1.0 / 60.0, Vector3.INF, Color.RED, target).is_finite():
			fired += 1
	else:
		check(fired == 0, "our own / nobody's cluster fires nothing")
		target.position = Vector3(60, 0, 0)
		var far := 0
		for i in 600:
			if om.update_defense(1.0 / 60.0, beacon, Color.RED, target).is_finite():
				far += 1
		check(far == 0, "a player beyond %d m is not fired at" % ObstacleManager.DEFENSE_RANGE)
		done()
		return true
	return false
