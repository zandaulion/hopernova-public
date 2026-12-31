extends "res://tests/test_case.gd"

# Capture test: touching the start planet claims it; a cluster is captured only with every
# planet and its beacon; rings stream in and show progress; owners survive a save round trip.

var frame := 0
var t := {}
var captured_events: Array = []
var claimed_events := 0

func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())

func _process(_delta: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null:
		return false
	var gm = main.get_node("GameManager")
	var u = main.get_node("UniverseManager")
	var prog = main.get_node("ProgressionManager")

	match frame:
		5:
			gm._start_new_universe()
			u.cluster_captured.connect(func(cid, _n, owner): captured_events.append([cid, owner]))
			u.planet_claimed.connect(func(_p, _c, _o, _w, _prev): claimed_events += 1)
		90:
			var start_pid: int = u.spawn_planet_id
			check(int(u.planets[start_pid]["owner"]) == Factions.PLAYER, "resting on the start planet claims it")
			check(u.claimed_planet_count >= 1, "claimed count counts it (%d)" % u.claimed_planet_count)
			var others := 0
			for p in u.planets:
				if int(p["owner"]) != Factions.NONE and int(p["id"]) != start_pid:
					others += 1
			check(others == 0 or others <= 3, "only planets actually touched are claimed (%d others)" % others)
			var ring = u._spawned_capture_rings.get(0)
			check(ring != null and is_instance_valid(ring), "the start cluster's capture ring is streamed in")
			var c0: Dictionary = u.clusters[0]
			check(float(c0["ring_radius"]) > float(c0["radius"]), "ring sits outside the cluster (%.1f > %.1f)" % [c0["ring_radius"], c0["radius"]])
			# Ring must clear every planet's gravity ring.
			var clear := true
			for pid in c0["planet_ids"]:
				var pd: Dictionary = u.planets[pid]
				var reach: float = UniverseManager.shortest_delta(c0["center"], pd["pos"]).length() + float(pd["radius"]) + float(pd["gravity_range"])
				if reach >= float(c0["ring_radius"]):
					clear = false
			check(clear, "ring clears every gravity ring in the cluster")
		100:
			# Claim every planet but one: not captured, even with the beacon.
			var ids: Array = u.clusters[0]["planet_ids"]
			for i in range(ids.size() - 1):
				u.claim_planet(int(ids[i]))
			var p0: Dictionary = u.get_capture_progress(0)
			check(int(p0["owned"]) == ids.size() - 1 and not bool(p0["captured"]), "all planets but one: not captured (%d/%d)" % [p0["owned"], p0["total"]])
			u._on_beacon_awakened_internal(0, Vector3.ZERO)
			p0 = u.get_capture_progress(0)
			check(bool(p0["beacon"]) and not bool(p0["captured"]), "beacon + all but one planet: still not captured")
			check(captured_events.is_empty(), "no capture event yet")
		110:
			var ids: Array = u.clusters[0]["planet_ids"]
			var before: int = prog.relics
			u.claim_planet(int(ids[ids.size() - 1]))
			check(u.is_cluster_captured(0) and int(u.clusters[0]["owner"]) == Factions.PLAYER, "last planet captures the cluster")
			check(captured_events.size() == 1 and captured_events[0] == [0, Factions.PLAYER], "one capture event, for the player")
			check(u.captured_cluster_count == 1, "captured count is 1")
			t["relics_before"] = before
			# Claiming it again is a no-op.
			var n: int = claimed_events
			u.claim_planet(int(ids[0]))
			check(claimed_events == n, "claiming an owned planet again does nothing")
		120:
			check(prog.relics == int(t["relics_before"]) + 1, "capture pays 1 star (%d -> %d)" % [t["relics_before"], prog.relics])
			var ring = u._spawned_capture_rings.get(0)
			check(ring != null and ring._complete_target == 1.0, "capture ring closes")
			# A cluster with its planets but no beacon is not captured.
			var ids1: Array = u.clusters[1]["planet_ids"]
			for pid in ids1:
				u.claim_planet(int(pid))
			check(not u.is_cluster_captured(1), "all planets without the beacon: not captured")
			t["claimed"] = u.claimed_planet_count
			gm._save_now()
		130:
			# Round trip: reload the save into a fresh universe state.
			prog.load_from_disk()
			u.generate_universe(prog.universe_seed)
			u.apply_saved_state(prog)
			check(u.claimed_planet_count == int(t["claimed"]), "claimed planets survive a reload (%d)" % u.claimed_planet_count)
			check(u.is_cluster_captured(0) and u.captured_cluster_count == 1, "the captured cluster survives a reload")
			check(not u.is_cluster_captured(1), "the beaconless cluster is still not captured after reload")
			check(captured_events.size() == 1, "reloading emits no capture events")
		140:
			# Saves from version 2 have no owners: they load with nothing claimed.
			var f := FileAccess.open("user://hopernova_universe.json", FileAccess.READ)
			var d: Dictionary = JSON.parse_string(f.get_as_text())
			f.close()
			d.erase("planet_owners")
			d["save_version"] = 2
			f = FileAccess.open("user://hopernova_universe.json", FileAccess.WRITE)
			f.store_string(JSON.stringify(d))
			f.close()
			prog.load_from_disk()
			u.generate_universe(prog.universe_seed)
			u.apply_saved_state(prog)
			check(u.claimed_planet_count <= 1 and u.captured_cluster_count == 0, "a version 2 save loads with nothing captured (%d claimed)" % u.claimed_planet_count)
			check(bool(u.clusters[0]["awakened"]) and int(u.clusters[0]["beacon_owner"]) == Factions.PLAYER, "its awakened beacons count as the player's")
			done()
	return false
