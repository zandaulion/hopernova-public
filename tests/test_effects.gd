extends "res://tests/test_case.gd"

# Planet effects test: puts the ship on a planet of each effect in a real game and checks
# what happens.

var frame := 0
var t := {}
var gm
var u
var a
var prog
var ink

func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())

func find(effect: int) -> int:
	# The nearest planet with this effect to the start, not on a moving planet.
	var best := -1
	var best_d := INF
	for p in u.planets:
		if int(p.get("effect", 0)) == effect and int(p["type"]) != Planetoid.PlanetType.MOVING_ORBITAL:
			var d: float = UniverseManager.wrapped_dist(p["pos"], u.spawn_world_pos)
			if d < best_d:
				best_d = d
				best = int(p["id"])
	return best

## Puts the ship just above the planet (on its top, or at `height` above the surface).
func place(pid: int, height: float = 0.5, vel := Vector3.ZERO) -> Vector3:
	var p: Dictionary = u.planets[pid]
	var pos: Vector3 = p["pos"] + Vector3(0, float(p["radius"]) + height, 0)
	a.warp_rescue_to(pos)
	u.update_streaming(pos, pos, true)
	a.velocity = vel
	return pos

func centre(pid: int) -> Vector3:
	return u.planet_render_pos(pid, a.global_position)

func dist_to(pid: int) -> float:
	var c: Vector3 = centre(pid)
	return Vector2(a.global_position.x - c.x, a.global_position.y - c.y).length()

func _process(_delta: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null:
		return false
	gm = main.get_node("GameManager")
	u = main.get_node("UniverseManager")
	a = main.get_node("Astronaut")
	prog = main.get_node("ProgressionManager")
	ink = main.get_node("InkManager")
	var E := PlanetEffects.Effect
	match frame:
		5:
			gm._start_new_universe()
		60:
			for e in [E.REPAIR, E.CHARGE, E.TELEPORT, E.MAGNET, E.SHIELD, E.STICKY, E.REPEL]:
				t[e] = find(e)
			check(not t.values().has(-1), "every effect exists in this universe")
		# --- Repair -------------------------------------------------------------
		70:
			place(t[E.REPAIR])
		100:
			var n: Planetoid = u.get_spawned_planet(t[E.REPAIR])
			check(n != null and n.get_node_or_null("EffectAura") != null, "a repair planet wears its aura")
			check(a.is_grounded_on_planet() and a.active_planet == n, "landed on the repair planet")
			prog.hull = 40.0
		220:
			check(prog.hull > 52.0, "resting on it mends the hull (40 -> %.1f in 2 s)" % prog.hull)
		# --- Charge -------------------------------------------------------------
		230:
			place(t[E.CHARGE])
		260:
			ink.current_fuel = 20.0
		380:
			check(ink.current_fuel > 32.0, "resting on a charge planet refuels (20 -> %.1f in 2 s)" % ink.current_fuel)
		# --- Shield -------------------------------------------------------------
		390:
			place(t[E.SHIELD])
		420:
			print("  shield: planet %d active %s grounded %s landed %s" % [t[E.SHIELD], a.active_planet.planet_id if a.active_planet else -1, a.is_grounded_on_planet(), a._landed_planet.planet_id if is_instance_valid(a._landed_planet) else -1])
			check(a.has_effect_shield(), "landing on a shield planet shields the ship")
			t["h"] = prog.hull
			gm._on_hazard_hit_player(a.global_position, Vector3(5, 0, 0), "METEOR HIT!")
			check(is_equal_approx(prog.hull, t["h"]), "a meteor hit while shielded costs nothing")
		# --- Sticky -------------------------------------------------------------
		430:
			place(t[E.STICKY])
		460:
			var n: Planetoid = u.get_spawned_planet(t[E.STICKY])
			check(a.is_grounded_on_planet() and a.active_planet == n, "landed on the sticky planet")
			a.try_jetpack_hop()
		470:
			a.try_jetpack_hop()
		480:
			check(a.is_grounded_on_planet() and dist_to(t[E.STICKY]) < float(u.planets[t[E.STICKY]]["radius"]) + 1.0, "two taps only pull you loose")
			t["d0"] = dist_to(t[E.STICKY])
			a.try_jetpack_hop()
		500:
			check(dist_to(t[E.STICKY]) > t["d0"] + 0.5, "the third tap hops (%.1f -> %.1f m)" % [t["d0"], dist_to(t[E.STICKY])])
		# --- Teleport -----------------------------------------------------------
		520:
			var twin: int = int(u.planets[t[E.TELEPORT]]["twin"])
			t["twin"] = twin
			check(twin >= 0 and int(u.planets[twin]["twin"]) == t[E.TELEPORT], "teleport planets come in pairs")
			check(int(u.planets[twin]["cluster_id"]) == int(u.planets[t[E.TELEPORT]]["cluster_id"]), "twins share a cluster")
			place(t[E.TELEPORT], 1.2, Vector3(0, -4, 0))
		580:
			var tr: float = float(u.planets[t["twin"]]["radius"])
			print("  teleport: planet %d twin %d active %s landed %s" % [t[E.TELEPORT], t["twin"], a.active_planet.planet_id if a.active_planet else -1, a._landed_planet.planet_id if is_instance_valid(a._landed_planet) else -1])
			check(dist_to(t["twin"]) < tr + 1.5, "touching it sends you to its twin (%.1f m from its centre, r %.1f)" % [dist_to(t["twin"]), tr])
		700:
			var tr: float = float(u.planets[t["twin"]]["radius"])
			check(dist_to(t["twin"]) < tr + 1.5, "resting on the twin does not send you back")
			check(int(u.planets[t["twin"]]["owner"]) == Factions.me, "arriving on the twin claims it")
		# --- Repel --------------------------------------------------------------
		720:
			var p: Dictionary = u.planets[t[E.REPEL]]
			t["rr"] = float(p["radius"])
			place(t[E.REPEL], 1.5) # close in, so no neighbour's pull is the nearer one
			t["rd0"] = dist_to(t[E.REPEL])
		760:
			check(dist_to(t[E.REPEL]) > t["rd0"] + 0.5, "reverse gravity pushes you away (%.1f -> %.1f m)" % [t["rd0"], dist_to(t[E.REPEL])])
		# (Touching and claiming one by an ordinary hop: test_repel_hop.gd.)
		# --- Magnet -------------------------------------------------------------
		820:
			place(t[E.MAGNET])
		850:
			# Count the orbs within the magnet's reach that are still there.
			t["orbs"] = []
			for oid in u._spawned_orbs.keys():
				var o = u._spawned_orbs[oid]
				if is_instance_valid(o):
					var d: float = Vector2(o.global_position.x - a.global_position.x, o.global_position.y - a.global_position.y).length()
					if d > 3.0 and d < PlanetEffects.MAGNET_RADIUS - 1.0:
						t["orbs"].append(o)
			print("  %d orbs within reach" % t["orbs"].size())
		970:
			var left := 0
			for o in t["orbs"]:
				if is_instance_valid(o) and not o._collected:
					left += 1
			check(t["orbs"].is_empty() or left == 0, "a magnet planet pulls in the orbs round it (%d of %d left)" % [left, t["orbs"].size()])
			check(is_equal_approx(StarOrb.magnet_radius, PlanetEffects.MAGNET_RADIUS), "magnet on while resting")
		990:
			place(t[E.REPAIR])
		1020:
			check(StarOrb.magnet_radius == 0.0, "and off on another planet")
			done()
			return true
	return false
