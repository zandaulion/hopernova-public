extends "res://tests/test_case.gd"

# Trap planet test: a real solo game. Every cluster has one trap; capture the start
# cluster, put the ship on its trap and let it run laps: two warnings, then a supernova that
# hands the cluster back to nobody. Then drawn loops, the rest, and the cool-down.

var frame := 0
var gm
var u
var a
var trap := -1
var heats: Array = []      # [charge, frame]
var novas: Array = []      # [cid, by, prev, frame]
var landed_frame := -1
var nova_frame := -1
var captured_before := 0

func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())

func dist_to_trap() -> float:
	var c: Vector3 = u.planet_render_pos(trap, a.global_position)
	return Vector2(a.global_position.x - c.x, a.global_position.y - c.y).length()

func _process(_delta: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null:
		return false
	gm = main.get_node("GameManager")
	u = main.get_node("UniverseManager")
	a = main.get_node("Astronaut")
	match frame:
		5:
			gm._start_new_universe()
		60:
			var traps := 0
			var bad := 0
			for c in u.clusters:
				var tp := int(c.get("trap", -1))
				if tp >= 0:
					traps += 1
					var p: Dictionary = u.planets[tp]
					if int(p["effect"]) != PlanetEffects.Effect.TRAP or int(p["cluster_id"]) != int(c["id"]) or tp == int((c["planet_ids"] as Array)[0]):
						bad += 1
			var tagged := 0
			for p in u.planets:
				if int(p["effect"]) == PlanetEffects.Effect.TRAP:
					tagged += 1
			check(traps == u.clusters.size(), "every cluster has a trap planet (%d/%d)" % [traps, u.clusters.size()])
			check(bad == 0 and tagged == traps, "each trap is in its own cluster, not its first planet, and the only one")
			trap = u.get_cluster_trap(0)
			u.trap_heated.connect(func(_pid: int, _cid: int, charge: int, _by: int) -> void: heats.append([charge, frame]))
			u.supernova.connect(func(_pid: int, cid: int, by: int, prev: int, _w: Vector3) -> void:
				novas.append([cid, by, prev, frame])
				nova_frame = frame)
			# Capture the start cluster: every planet and the beacon.
			for pid in (u.clusters[0]["planet_ids"] as Array):
				u.claim_planet(int(pid), Factions.me)
			u._light_beacon(0, u.get_cluster_warp_pos(0))
			u._refresh_cluster_owner(0)
			check(int(u.clusters[0]["owner"]) == Factions.me, "start cluster captured for the test")
			captured_before = u.captured_cluster_count
		70:
			var p: Dictionary = u.planets[trap]
			var pos: Vector3 = p["pos"] + Vector3(0, float(p["radius"]) + 0.5, 0)
			a.warp_rescue_to(pos)
			u.update_streaming(pos, pos, true)
			a.velocity = Vector3.ZERO
		90:
			var n: Planetoid = u.get_spawned_planet(trap)
			check(n != null and n.get_node_or_null("EffectAura") != null, "the trap planet wears its aura")
			check(a.is_grounded_on_planet() and a.active_planet == n, "landed on the trap planet (r %.1f)" % float(u.planets[trap]["radius"]))
			landed_frame = frame
	if landed_frame > 0 and nova_frame < 0 and frame > landed_frame + 60 * 30:
		check(false, "no supernova within 30 s of running on it (heats %s)" % [heats])
		return _finish()
	if nova_frame > 0 and frame == nova_frame + 1:
		var charges: Array = heats.map(func(h: Array) -> int: return int(h[0]))
		check(charges.slice(0, 2) == [1, 2], "two warnings first, at 1 and 2 loops (%s)" % [charges])
		var lap_s: float = (float(heats[1][1]) - float(heats[0][1])) / 60.0 if heats.size() >= 2 else -1.0
		print("     lap time %.2f s; supernova %.1f s after landing" % [lap_s, float(nova_frame - landed_frame) / 60.0])
		check(novas.size() == 1 and int(novas[0][0]) == 0 and int(novas[0][2]) == Factions.me, "one supernova, in the start cluster, which was mine")
		var owned := 0
		for pid in (u.clusters[0]["planet_ids"] as Array):
			if int(u.planets[int(pid)]["owner"]) != Factions.NONE:
				owned += 1
		check(owned == 0, "every planet of the cluster is nobody's (%d left)" % owned)
		check(int(u.clusters[0]["owner"]) == Factions.NONE and int(u.clusters[0]["beacon_owner"]) == Factions.NONE and not bool(u.clusters[0]["awakened"]), "cluster and beacon are nobody's, beacon dark")
		check(u.captured_cluster_count == captured_before - 1, "captured count went down (%d -> %d)" % [captured_before, u.captured_cluster_count])
		var cap: Dictionary = u.get_capture_progress(0)
		check(int(cap["owned"]) == 0 and not bool(cap["beacon"]), "capture progress is 0%")
		check(u.get_trap_charge(trap) == PlanetEffects.TRAP_RESTING, "the trap rests after blowing")
	if nova_frame > 0 and frame == nova_frame + 45:
		check(dist_to_trap() > float(u.planets[trap]["radius"]) + 1.0 and not (a.is_grounded_on_planet() and a.active_planet == u.get_spawned_planet(trap)), "the blast threw the ship off (%.1f m from centre)" % dist_to_trap())
		# While it rests, loops do nothing.
		GameClock.skip(900) # past the shortest time between two loops
		var c: Vector3 = u.planet_render_pos(trap, a.global_position)
		var r: float = float(u.planets[trap]["radius"]) * 1.5
		gm._catch_in_loop(c, r)
		check(u.get_trap_charge(trap) == PlanetEffects.TRAP_RESTING, "a loop while it rests does nothing")
		# Wake it, then a drawn loop round it counts.
		u._trap_rest_until[trap] = 0
		u.update_traps()
		check(u.get_trap_charge(trap) == 0, "after its rest it is back to 0")
		GameClock.skip(900)
		var caught: bool = gm._catch_in_loop(c, r)
		check(caught and u.get_trap_charge(trap) == 1, "a loop drawn round it counts (charge %d)" % u.get_trap_charge(trap))
		GameClock.skip(900)
		var small: bool = gm._catch_in_loop(c + Vector3(r * 2.5, 0, 0), r * 0.5)
		check(not small and u.get_trap_charge(trap) == 1, "a loop beside it does not")
		GameClock.skip(900)
		gm._catch_in_loop(c, r)
		check(u.get_trap_charge(trap) == 2, "a second drawn loop: 2")
		# Left alone it cools a stage at a time.
		GameClock.skip(int(PlanetEffects.TRAP_COOL_S * 1000.0) + 10)
		u.update_traps()
		check(u.get_trap_charge(trap) == 1, "left alone it cools to 1")
		GameClock.skip(int(PlanetEffects.TRAP_COOL_S * 1000.0) + 10)
		u.update_traps()
		check(u.get_trap_charge(trap) == 0, "and then to 0")
		var n: Planetoid = u.get_spawned_planet(trap)
		check(n != null and n.trap_charge == 0, "the planet node shows it")
		return _finish()
	return false

func _finish() -> bool:
	done()
	return true
