extends "res://tests/test_case.gd"

# Stakes test: hull, radiation, crimson heat, carried relics, breach, banking,
# beacon-network warp rule, rescue cost, hazard damage, save round trip.

var frame := 0
var t := {}
var other := 1

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	root.add_child(scene.instantiate())

func deep_void_point(u) -> Vector3:
	# Sample the torus for the point farthest from every cluster edge.
	var best := Vector3.ZERO
	var best_d := -1.0
	for ix in range(0, 980, 20):
		for iy in range(0, 980, 20):
			var p := Vector3(ix, iy, 0)
			var d := INF
			for c in u.clusters:
				d = minf(d, UniverseManager.wrapped_dist(p, c["center"]) - float(c["radius"]))
			if d > best_d:
				best_d = d
				best = p
	t["void_depth"] = best_d
	return best

func _process(_delta: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null:
		return false
	var gm = main.get_node("GameManager")
	var u = main.get_node("UniverseManager")
	var a = main.get_node("Astronaut")
	var prog = main.get_node("ProgressionManager")
	var ink = main.get_node("InkManager")

	match frame:
		5:
			gm._start_new_universe()
			check(is_equal_approx(prog.hull, 100.0), "new universe starts with a full suit")
		60:
			t["hull_start_cluster"] = prog.hull
		120:
			check(is_equal_approx(prog.hull, t["hull_start_cluster"]), "no hull loss while exploring the start cluster (%.1f)" % prog.hull)
			# Drop into the deepest void and hold there.
			var p := deep_void_point(u)
			a.warp_rescue_to(p)
			u.update_streaming(p, p, true)
			t["h0"] = prog.hull
		300:
			var lost: float = t["h0"] - prog.hull
			check(lost > 6.0, "deep void radiation drains the suit: -%.1f in 3 s at %.0f m from any cluster" % [lost, t["void_depth"]])
			# Relic pickup is carried, not banked.
			var rid: int = u.clusters[0]["relic_ids"][0]
			u._on_relic_collected_internal(rid, a.global_position)
			check(prog.carried_relics.size() == 1 and prog.relics == 0, "picked-up relic is carried, not banked")
			t["rid"] = rid
			# Breach.
			gm._damage_hull(1000.0, "")
			check(prog.carried_relics.is_empty(), "breach drops carried relics")
			check(not bool(u.relics[rid]["collected"]), "lost relic is back where it was found")
			check(is_equal_approx(prog.hull, prog.get_max_hull()), "suit restored after breach")
			check(gm.is_breaking() and not a.is_active, "the ship takes no part while it breaks")
			check(prog.relics == 0, "no relics banked")
		496:
			var spawn: Vector3 = u.get_safe_respawn_pos(0)
			check(not gm.is_breaking() and a.is_active, "three seconds later (a long trip) it flies again")
			check(UniverseManager.wrapped_dist(a.position, spawn) < 3.0, "breach respawns at the start (no beacon touched yet)")
			check(prog.carried_relics.is_empty(), "the lost relic did not fly back to the broken ship")
		504:
			check(is_equal_approx(prog.hull, prog.get_max_hull()), "breach grace protects right after respawn")
			# Warp blocked from an un-awakened cluster.

			u.clusters[other]["awakened"] = true
			var before: Vector3 = a.position
			gm._on_warp_to_cluster(other)
			check(a.position.distance_to(before) < 1.0, "warp refused from an un-awakened cluster")
			# Awaken the start cluster through the beacon path, carrying a relic.
			u._on_relic_collected_internal(t["rid"], a.global_position)
			u._on_beacon_awakened_internal(0, a.global_position)
			check(prog.relics == 1 and prog.carried_relics.is_empty(), "awakening a beacon banks carried relics")
			check(prog.safe_cluster_id == 0, "awakened cluster becomes the safe point")
			var fuel_before: float = ink.current_fuel
			gm._on_warp_to_cluster(other)
			check(UniverseManager.wrapped_dist(a.position, u.get_cluster_warp_pos(other)) < 2.0, "warp works from an awakened cluster")
			check(ink.current_fuel <= fuel_before + 0.01, "warp no longer refills fuel")
		564:
			# Hazard damage.
			gm._breach_grace = 0.0
			prog.hull = 100.0
			gm._on_hazard_hit_player(a.global_position, Vector3(0, 5, 0), "VOID MINE!")
			check(is_equal_approx(prog.hull, 70.0), "mine hit costs 30 hull (%.1f)" % prog.hull)
			a._hazard_invuln_timer = 0.0
			gm._on_hazard_hit_player(a.global_position, Vector3(0, 5, 0), "METEOR HIT!")
			check(is_equal_approx(prog.hull, 50.0), "meteor hit costs 20 hull (%.1f)" % prog.hull)
			# Rescue costs hull.
			gm._on_rescue_pressed()
			check(is_equal_approx(prog.hull, 15.0), "emergency warp costs 35 hull (%.1f)" % prog.hull)
			gm._on_rescue_pressed()
			check(is_equal_approx(prog.hull, prog.get_max_hull()) and gm._breach_grace > 0.0, "emergency warp on a weak suit is a breach")
			for i in 4: # through the break, the trip and the return
				gm._hud.hull_break.advance(1.0)
			check(not gm.is_breaking() and a.is_active, "and the ship is back")
			# Banking at an awakened beacon by touch.
			u._on_relic_collected_internal(u.clusters[0]["relic_ids"][1], a.global_position)
			gm._on_beacon_touched(other, Vector3.ZERO)
			check(prog.relics == 2 and prog.safe_cluster_id == other, "touching an awakened beacon banks and sets the safe point")
			# Find a heavy crimson planet and stand on it.
			for c in u.clusters:
				for pid in c["planet_ids"]:
					if int(u.planets[pid]["type"]) == Planetoid.PlanetType.HEAVY_CRIMSON:
						t["crimson"] = pid
						break
				if t.has("crimson"):
					break
			var cp = u.planets[t["crimson"]]
			var dest: Vector3 = cp["pos"] + Vector3(0, float(cp["radius"]) + 0.5, 0)
			a.warp_rescue_to(dest)
			u.update_streaming(dest, dest, true)
			gm._breach_grace = 0.0
			prog.hull = 100.0
		744:
			var on_crimson: bool = a.active_planet != null and a.active_planet.is_heavy_crimson()
			check(on_crimson and prog.hull < 96.0, "standing on a heavy crimson planet burns the suit (on crimson: %s, hull %.1f)" % [on_crimson, prog.hull])
			# Save round trip.
			u._on_relic_collected_internal(u.clusters[2]["relic_ids"][0], a.global_position)
			gm._save_now()
			var d = JSON.parse_string(FileAccess.get_file_as_string(ProgressionManager.SAVE_PATH))
			check(int(d["save_version"]) >= 2 and d.has("hull") and (d["carried_relics"] as Array).size() == 1 and int(d["safe_cluster"]) == 1, "save holds hull, carried relics and safe cluster")
			var p2 := ProgressionManager.new()
			p2.load_from_disk()
			check(p2.carried_relics.size() == 1 and p2.safe_cluster_id == 1 and absf(p2.hull - prog.hull) < 0.01, "load restores them")
			p2.free()
			done()
			return true
	return false
