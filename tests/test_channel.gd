extends "res://tests/test_case.gd"

# Channel test on a fixed universe.
# escape: on a planet, draw a sloppy stroke (starts 1.3 m to the side of the ship, wobbles
#   0.6 m) toward the nearest other planet of the cluster. Caught? Arrived there?
# void: same, but drawn straight out into empty space. How far from the surface did it get?
# live: the stroke grows under a "finger" at 8 m/s for 1.2 s; does the ship follow the tip?
# far: a stroke 7 m off to the side must not catch the ship (for the first 20 frames).
# land: a stroke drawn straight into the neighbour planet lands the ship there.
# hop: a tap while riding leaves the channel and is not caught straight back.

var frame := 0
var main
var gm
var u
var a
var ink
var prog
var cases: Array = []
var ci := -1
var cur := {}
var lines: Array = []

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	root.add_child(scene.instantiate())

func new_stroke() -> InkStroke:
	var s := InkStroke.new()
	s.setup(InkStroke.InkType.MATTER, null, null, prog.get_ramp_lifetime())
	ink.add_child(s)
	return s

func sloppy(from: Vector3, to: Vector3, n: int) -> Array:
	var d := (to - from)
	var side := Vector3(-d.y, d.x, 0.0).normalized()
	var pts: Array = []
	for t in range(n + 1):
		var f := float(t) / n
		pts.append(from.lerp(to, f) + side * sin(f * TAU * 1.5) * 0.6)
	return pts

# The direction out of planet pid with the most room: no other planet near a 16 m ray.
func clear_dir(pid: int) -> Vector3:
	var p0: Vector3 = u.planets[pid]["pos"]
	var r0: float = u.planets[pid]["radius"]
	var best := Vector3.UP
	var best_room := -INF
	for i in range(24):
		var d := Vector3(cos(TAU * i / 24.0), sin(TAU * i / 24.0), 0.0)
		var room := INF
		for q in u.planets:
			if q["id"] == pid:
				continue
			var rel: Vector3 = UniverseManager.shortest_delta(p0, q["pos"])
			if rel.length() > 40.0:
				continue
			var t := clampf(rel.dot(d), r0, r0 + 16.0)
			room = minf(room, rel.distance_to(d * t) - float(q["radius"]))
		if room > best_room:
			best_room = room
			best = d
	return best

func stand_on(pid: int, out: Vector3) -> void:
	var p = u.planets[pid]
	u.current_cluster_id = p["cluster_id"]
	a.warp_rescue_to(p["pos"] + out * (float(p["radius"]) + 0.5))
	a.velocity = Vector3.ZERO
	u.update_streaming(a.position, a.position, true)

func build_cases() -> void:
	for c in u.clusters:
		var ids: Array = c["planet_ids"]
		if ids.size() < 2:
			continue
		var p0 = u.planets[ids[0]]
		var best = -1
		var bg := INF
		for j in ids:
			if j == ids[0]:
				continue
			var gap: float = UniverseManager.wrapped_dist(p0["pos"], u.planets[j]["pos"]) - p0["radius"] - u.planets[j]["radius"]
			if gap > 2.5 and gap < bg:
				bg = gap
				best = j
		if best >= 0 and bg < 9.0:
			cases.append({"kind": "escape", "from": ids[0], "to": best, "gap": bg})
		if cases.size() >= 8:
			break
	if not cases.is_empty():
		var k0 = cases[0]
		cases.append({"kind": "void", "from": k0["from"], "to": k0["to"]})
		cases.append({"kind": "live", "from": k0["from"], "to": k0["to"]})
		cases.append({"kind": "far", "from": k0["from"], "to": k0["to"]})
		cases.append({"kind": "hop", "from": k0["from"], "to": k0["to"]})
		cases.append({"kind": "aimed", "from": k0["from"], "to": k0["to"]})
		cases.append({"kind": "recross", "from": k0["from"], "to": k0["to"]})
		for kk in cases.duplicate():
			if kk["kind"] == "escape" and u.planets[kk["to"]]["type"] != Planetoid.PlanetType.CRYSTAL_BOUNCER:
				cases.append({"kind": "land", "from": kk["from"], "to": kk["to"]}) # bouncers fling you off
				break

func begin(k: Dictionary) -> void:
	for ch in ink.get_children():
		if ch is InkStroke or ch is SingularityWell:
			ch.queue_free()
	var p0 = u.planets[k["from"]]
	var p1 = u.planets[k["to"]]
	var p0_pos: Vector3 = p0["pos"]
	var p1_pos: Vector3 = p0_pos + UniverseManager.shortest_delta(p0_pos, p1["pos"])
	var dir: Vector3 = (p1_pos - p0_pos).normalized()
	cur = {"k": k, "f": 0, "phase": 0, "caught": false, "p0": p0_pos, "r0": float(p0["radius"]), "p1": p1_pos, "dir": dir, "maxd": 0.0}
	var out := dir
	if not k["kind"] in ["escape", "land"]:
		out = clear_dir(k["from"]) # out into empty space
	stand_on(k["from"], out)
	cur["out"] = out

func step() -> bool:
	var k: Dictionary = cur["k"]
	cur["f"] += 1
	var f: int = cur["f"]
	var dir: Vector3 = cur["out"]
	var side := Vector3(-dir.y, dir.x, 0.0)
	if a._active_ink_stroke != null:
		cur["caught"] = true
	var surf_d: float = a.global_position.distance_to(cur["p0"]) - cur["r0"]
	cur["maxd"] = maxf(cur["maxd"], surf_d)
	if f == 30:
		# Streamed in; the auto-run has carried the ship round the planet, so put it back
		# where the line is meant to leave from, then draw.
		stand_on(k["from"], dir)
		var start: Vector3 = a.global_position + side * 1.3
		match k["kind"]:
			"escape":
				var p1: Vector3 = cur["p1"]
				var end: Vector3 = p1 - dir * (float(u.planets[k["to"]]["radius"]) + 0.3)
				var s := new_stroke()
				for p in sloppy(start, end, 24):
					s.add_point(p)
				ink._finalize_stroke(s)
			"recross":
				var s := new_stroke()
				for p in sloppy(start, start + dir * 7.0, 20):
					s.add_point(p)
				ink._finalize_stroke(s)
				cur["line"] = s
				cur["mid"] = start + dir * 3.5
			"void":
				var s := new_stroke()
				for p in sloppy(start, start + dir * 7.0, 20):
					s.add_point(p)
				ink._finalize_stroke(s)
			"far":
				var s := new_stroke()
				for p in sloppy(a.global_position + side * 7.0 + dir * 1.0, a.global_position + side * 7.0 + dir * 8.0, 20):
					s.add_point(p)
				ink._finalize_stroke(s)
			"land":
				var s := new_stroke()
				var p1: Vector3 = cur["p1"]
				for p in sloppy(start, p1, 24):
					s.add_point(p)
				ink._finalize_stroke(s)
			"aimed":
				# The finger lands on the ship, then the ship runs on before the line grows.
				var s := new_stroke()
				var at: Vector3 = a.global_position
				s.aimed = a.is_aim_start(at)
				s.add_point(at)
				cur["live"] = s
				cur["tip"] = at
				cur["at"] = at
			"live", "hop":
				var s := new_stroke()
				s.add_point(start)
				cur["live"] = s
				cur["tip"] = start
	if k["kind"] in ["live", "hop"] and f > 30 and cur.has("live") and is_instance_valid(cur["live"]):
		var s: InkStroke = cur["live"]
		if f <= 30 + 72:
			cur["tip"] = (cur["tip"] as Vector3) + dir * (8.0 / 60.0)
			s.add_point(cur["tip"])
		if k["kind"] == "live" and f == 30 + 72:
			var tipd: float = a.global_position.distance_to(cur["tip"])
			check(cur["caught"], "live: caught while drawing")
			check(tipd < 2.0, "live: ship %.1f m from the fingertip after 1.2 s (< 2)" % tipd)
			check(surf_d > 5.0, "live: %.1f m above the surface while the finger holds (> 5)" % surf_d)
			cur["held_d"] = surf_d
		if k["kind"] == "live" and f == 30 + 72 + 30:
			check(surf_d > float(cur["held_d"]) - 0.6, "live: waits at the tip, not dropping back (%.1f -> %.1f)" % [cur["held_d"], surf_d])
			s.finish_stroke()
		if k["kind"] == "hop" and f == 30 + 40:
			check(a._active_ink_stroke != null, "hop: riding before the tap")
			a.try_jetpack_hop()
			check(a._active_ink_stroke == null, "hop: tap leaves the channel")
		if k["kind"] == "hop" and f == 30 + 46:
			check(a._active_ink_stroke == null, "hop: not caught straight back")
			s.finish_stroke()
			return true
	if k["kind"] == "aimed" and f > 30 and cur.has("live") and is_instance_valid(cur["live"]):
		var s: InkStroke = cur["live"]
		if f == 31:
			check(s.aimed, "aimed: a stroke started on the ship is marked aimed")
		if f == 30 + 40:
			var ran: float = a.global_position.distance_to(cur["at"])
			check(ran > 3.0, "aimed: the ship ran %.1f m on before the line grew (> 3)" % ran)
			check(not cur["caught"], "aimed: not caught by a single point")
		if f > 30 + 40 and f <= 30 + 40 + 60:
			var d: Vector3 = cur["out"]
			cur["tip"] = (cur["tip"] as Vector3) + d * (8.0 / 60.0)
			s.add_point(cur["tip"])
		if f == 30 + 40 + 60:
			check(cur["caught"], "aimed: caught by the line drawn from where it was")
		if f == 30 + 40 + 60 + 30:
			var tipd: float = a.global_position.distance_to(cur["tip"])
			check(tipd < 2.0, "aimed: ship %.1f m from the held fingertip half a second later (< 2)" % tipd)
			s.finish_stroke()
			return true
	if k["kind"] == "recross" and f > 30:
		var s: InkStroke = cur["line"]
		if not cur.has("left_f") and cur["caught"] and a._active_ink_stroke == null:
			cur["left_f"] = f # flung off the end
		if cur.has("left_f") and not cur.has("back_f") and f > int(cur["left_f"]) + 2 and not a._channel_ignore.has(s):
			# Flown clear of it, it re-arms (inside the old 0.8 s ignore): come back across its middle.
			check(f - int(cur["left_f"]) < 48, "recross: back within %d frames of leaving (< 48, the old ignore)" % (f - int(cur["left_f"])))
			check(is_instance_valid(s) and s.is_channel_live(), "recross: the line is still there")
			a.global_position = (cur["mid"] as Vector3) + side * 3.0
			a.velocity = -side * 10.0
			a._grounded_on_planet = false
			cur["back_f"] = f
		if cur.has("back_f") and f == int(cur["back_f"]) + 20:
			check(a._active_ink_stroke == s, "recross: crossing the trail again catches the ship")
			return true
		if f > 300:
			check(false, "recross: never flung off the end (caught %s)" % cur["caught"])
			return true
	if k["kind"] == "escape":
		if a.active_planet and is_instance_valid(a.active_planet) and a.active_planet.planet_id == k["to"] and f > 40:
			cur["arrived"] = true
		if cur.get("arrived", false) or f > 360:
			lines.append([k["gap"], cur["caught"], cur.get("arrived", false)])
			return true
	if k["kind"] == "void" and f > 240:
		check(cur["caught"], "void: caught by a stroke started 1.3 m to the side")
		check(cur["maxd"] > 6.5, "void: rode %.1f m off the surface (> 6.5)" % cur["maxd"])
		return true
	if k["kind"] == "far" and f > 50:
		# Later the auto-running ship may reach the stroke's foot and take it: that is fine.
		check(not cur["caught"], "far: a stroke 7 m to the side leaves the ship alone")
		return true
	if k["kind"] == "land":
		if a.active_planet and is_instance_valid(a.active_planet) and a.active_planet.planet_id == k["to"] and a._active_ink_stroke == null and a.is_on_floor() and f > 40:
			cur["landed"] = true
		if cur.get("landed", false) or f > 300:
			check(cur.get("landed", false), "land: a stroke into the neighbour lands the ship on it, free of the channel")
			return true
	if k["kind"] == "live" and f > 30 + 72 + 120:
		return true
	return false

func _process(_delta: float) -> bool:
	frame += 1
	main = root.get_node_or_null("Main")
	if main == null:
		return false
	gm = main.get_node("GameManager")
	u = main.get_node("UniverseManager")
	a = main.get_node("Astronaut")
	ink = main.get_node("InkManager")
	prog = main.get_node("ProgressionManager")
	if frame == 3:
		prog.universe_seed = SEED
		u.generate_universe(prog.universe_seed)
		gm._start_continue()
		gm._breach_grace = 999.0
		build_cases()
		return false
	if frame < 10:
		return false
	prog.hull = prog.get_max_hull()
	if ci == -1 or cur.get("done", false):
		ci += 1
		if ci >= cases.size():
			var caught := 0
			var arrived := 0
			for l in lines:
				caught += 1 if l[1] else 0
				arrived += 1 if l[2] else 0
			for l in lines:
				print("  escape gap %.1f m: caught %s, arrived %s" % [l[0], l[1], l[2]])
			check(caught == lines.size(), "escape: caught %d/%d" % [caught, lines.size()])
			check(arrived >= lines.size() - 1, "escape: arrived %d/%d" % [arrived, lines.size()])
			done()
			return true
		begin(cases[ci])
		return false
	if step():
		cur["done"] = true
	return false
