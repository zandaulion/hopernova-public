extends "res://tests/test_case.gd"
# Can an ordinary aimed hop from a neighbour reach (and so claim) a reverse-gravity planet?
var frame := 0
var gm
var u
var a
var trials: Array = []
var ti := -1
var t0 := 0
var touched := 0
var closest := INF
var start_gap := 0.0

func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())

func _process(_d: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null:
		return false
	gm = main.get_node("GameManager")
	u = main.get_node("UniverseManager")
	a = main.get_node("Astronaut")
	if frame == 5:
		gm._start_new_universe()
		gm._breach_grace = 999.0
	if frame == 40:
		for p in u.planets:
			if int(p.get("effect", 0)) != PlanetEffects.Effect.REPEL:
				continue
			# Its nearest neighbour in the cluster.
			var best := -1
			var bd := INF
			for q in u.clusters[int(p["cluster_id"])]["planet_ids"]:
				var qq: Dictionary = u.planets[int(q)]
				if int(q) == int(p["id"]) or int(qq.get("effect", 0)) != 0 or int(qq["type"]) != 0:
					continue
				var gap: float = UniverseManager.wrapped_dist(p["pos"], qq["pos"]) - float(p["radius"]) - float(qq["radius"])
				if gap < bd:
					bd = gap
					best = int(q)
			if best >= 0 and bd < 7.0:
				trials.append([int(p["id"]), best, bd])
		trials = trials.slice(0, 16)
		print("  %d trials" % trials.size())
	if frame < 50:
		return false
	if ti >= 0 and frame - t0 == 150:
		var pid: int = trials[ti][0]
		var ok: bool = int(u.planets[pid]["owner"]) == Factions.me
		touched += 1 if ok else 0
		print("  repel %d from %d gap %.1f start %.1f closest %.2f: %s" % [pid, trials[ti][1], trials[ti][2], start_gap, closest, "touched" if ok else "missed"])
	if ti == -1 or frame - t0 >= 150:
		ti += 1
		if ti >= trials.size():
			print("TOUCHED %d of %d" % [touched, trials.size()])
			check(trials.size() >= 5, "enough reverse-gravity planets to try (%d)" % trials.size())
			check(touched >= trials.size() * 0.8, "an aimed hop reaches a reverse-gravity planet at least 80% of the time")
			done()
			return true
		t0 = frame
		var src: Dictionary = u.planets[trials[ti][1]]
		var dst: Dictionary = u.planets[trials[ti][0]]
		var dir: Vector3 = UniverseManager.shortest_delta(src["pos"], dst["pos"]).normalized()
		var pos: Vector3 = src["pos"] + dir * (float(src["radius"]) + 0.4)
		a.warp_rescue_to(pos)
		u.update_streaming(pos, pos, true)
	if ti >= 0 and frame - t0 > 30 and frame - t0 < 150:
		var c: Vector3 = u.planet_render_pos(trials[ti][0], a.global_position)
		closest = minf(closest, Vector2(a.global_position.x - c.x, a.global_position.y - c.y).length() - float(u.planets[trials[ti][0]]["radius"]))
	if ti >= 0 and frame - t0 == 30:
		closest = INF
		var c0: Vector3 = u.planet_render_pos(trials[ti][0], a.global_position)
		start_gap = Vector2(a.global_position.x - c0.x, a.global_position.y - c0.y).length() - float(u.planets[trials[ti][0]]["radius"])
		var node: Planetoid = u.get_spawned_planet(trials[ti][0])
		if node:
			a._aimed_launch(node, AstronautController.HOP_BASE_SPEED, 0.45)
			a._launch_timer = 0.15 # as try_jetpack_hop does
	return false
