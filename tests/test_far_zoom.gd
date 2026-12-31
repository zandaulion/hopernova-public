extends "res://tests/test_case.gd"

# Far-zoom test: at the zoom-out level (camera z 58), a slightly sloppy tap still hops,
# meteors start off-screen, the ship is drawn larger, and the zoom survives a save.

var frame := 0
var hops := 0
var void_warnings := 0
var t := {}

func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())

func strokes(ink) -> int:
	var n := 0
	for c in ink.get_children():
		if c is InkStroke and not c.is_queued_for_deletion():
			n += 1
	return n

## A spot on screen inside a cluster (where ramps can be drawn), or in the empty space outside.
func find_spot(main, in_cluster: bool) -> Vector2:
	var u = main.get_node("UniverseManager")
	var ink = main.get_node("InkManager")
	for x in range(10, 1270, 20):
		for y in range(10, 1270, 20):
			var hit = ink._screen_to_world_xy(Vector2(x, y))
			if hit != null and u.is_in_cluster_ramp_zone(hit) == in_cluster:
				return Vector2(x, y)
	return Vector2(-1, -1)

func meteor_offscreen_share(om, a, cam) -> Array:
	# Spawn 40 meteors; how many start outside the visible rectangle, and how far from the player?
	var outside := 0
	var dmin := INF
	var dmax := 0.0
	var half: Vector2 = om._view_half_extents(cam.global_position)
	for i in range(40):
		om._spawn_drifting_meteor(a.global_position, cam.global_position)
		var m = om._active_meteors[om._active_meteors.size() - 1]
		var rel: Vector3 = m.position - cam.global_position
		if absf(rel.x) > half.x or absf(rel.y) > half.y:
			outside += 1
		var d: float = m.position.distance_to(a.global_position)
		dmin = minf(dmin, d)
		dmax = maxf(dmax, d)
	for m in om._active_meteors:
		if is_instance_valid(m):
			m.queue_free()
	om._active_meteors.clear()
	return [outside, dmin, dmax]

func _process(_delta: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null:
		return false
	var gm = main.get_node("GameManager")
	var a = main.get_node("Astronaut")
	var ink = main.get_node("InkManager")
	var cam = main.get_node("CameraRig")
	var om = main.get_node("ObstacleManager")
	var prog = main.get_node("ProgressionManager")

	match frame:
		5:
			gm._start_new_universe()
			a.hopped.connect(func(_p): hops += 1)
			ink.void_ramp_blocked.connect(func(_p): void_warnings += 1)
			om.set_spawning_enabled(false)
		60:
			var r: Array = meteor_offscreen_share(om, a, cam)
			check(r[0] == 40, "default zoom: meteors start off-screen (%d/40)" % r[0])
			check(r[1] >= 15.9 and r[2] <= 30.1, "default zoom: meteors start %.1f-%.1f m away (was 16-21)" % [r[1], r[2]])
			cam.set_user_zoom(cam.far_toggle_z)
		120:
			check(absf(cam.get_zoom_scale() - cam.far_toggle_z / cam.base_distance_z) < 0.05, "camera at far zoom (%.2fx)" % cam.get_zoom_scale())
			var ship = a._ship
			check(ship.scale.x > 1.7 and ship.scale.x <= 1.8, "ship drawn larger at far zoom (%.2fx)" % ship.scale.x)
			check(InkStroke.view_scale > 3.0, "ramps told the zoom (%.2f)" % InkStroke.view_scale)
			var r: Array = meteor_offscreen_share(om, a, cam)
			check(r[0] == 40, "far zoom: meteors start off-screen (%d/40, %.0f-%.0f m)" % [r[0], r[1], r[2]])
			t["n0"] = strokes(ink)
			t["h0"] = hops
			# A tap that drifts 12 px: worth ~0.9 m at this zoom, over the old 0.65 m limit.
			ink._handle_single_touch_down(0, Vector2(900, 420))
			ink._extend_stroke(Vector2(906, 424))
			ink._extend_stroke(Vector2(912, 420))
		124:
			ink._handle_single_touch_up(Vector2(912, 420))
		130:
			check(hops == int(t["h0"]) + 1, "far zoom: a 12 px tap hops (hops %d -> %d)" % [t["h0"], hops])
			check(strokes(ink) == int(t["n0"]), "far zoom: that tap leaves no ramp behind")
		134:
			# Go to the start cluster's outermost planet, so empty space is in view.
			var u = main.get_node("UniverseManager")
			var c0: Dictionary = u.clusters[0]
			var best := -1
			var bd := -1.0
			for pid in c0["planet_ids"]:
				var d: float = UniverseManager.wrapped_dist(c0["center"], u.planets[pid]["pos"])
				if d > bd:
					bd = d
					best = pid
			var pd: Dictionary = u.planets[best]
			var out: Vector3 = UniverseManager.shortest_delta(c0["center"], pd["pos"]).normalized()
			var dest: Vector3 = pd["pos"] + out * (float(pd["radius"]) + 0.5)
			a.warp_rescue_to(dest)
			u.update_streaming(dest, dest, true)
			cam.snap_to_target()
		140:
			t["void_pt"] = find_spot(main, false)
			check(t["void_pt"].x >= 0, "found empty space on screen at far zoom (%s)" % str(t["void_pt"]))
		200:
			t["grounded"] = a.is_on_floor()
			t["h2"] = hops
			t["w2"] = void_warnings
			ink._void_toast_cooldown = 0.0
			ink._handle_single_touch_down(0, t["void_pt"])
		203:
			ink._handle_single_touch_up(t["void_pt"])
		230:
			check(hops == int(t["h2"]) + 1, "tapping empty space hops (ship grounded: %s)" % t["grounded"])
			check(void_warnings == int(t["w2"]), "tapping empty space shows no void warning")
			ink._void_toast_cooldown = 0.0
			t["void_pt"] = find_spot(main, false) # the hop moved the camera
			var p0: Vector2 = t["void_pt"]
			ink._handle_single_touch_down(0, p0)
			for k in range(1, 8):
				ink._extend_stroke(p0 + Vector2(k * 14, 0))
		240:
			ink._handle_single_touch_up(t["void_pt"] + Vector2(98, 0))
			check(void_warnings == int(t["w2"]) + 1, "dragging in empty space still warns once")
		300:
			# A real swipe still draws.
			t["n1"] = strokes(ink)
			t["h1"] = hops
			t["ramp_pt"] = find_spot(main, true)
			ink._handle_single_touch_down(0, t["ramp_pt"])
			for k in range(1, 12):
				ink._extend_stroke(t["ramp_pt"] + Vector2(k * 22, k * 6))
		330:
			ink._handle_single_touch_up(t["ramp_pt"] + Vector2(242, 66))
		336:
			check(hops == int(t["h1"]), "far zoom: a swipe does not hop")
			check(strokes(ink) >= int(t["n1"]) + 1, "far zoom: a swipe draws a ramp")
			gm._save_now()
		340:
			var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProgressionManager.SAVE_PATH))
			check(absf(float(d.get("camera_zoom", 0.0)) - cam.far_toggle_z) < 0.01, "zoom is saved (%s)" % str(d.get("camera_zoom")))
			cam.set_user_zoom(cam.base_distance_z)
			prog.load_from_disk()
			check(absf(prog.camera_zoom - cam.far_toggle_z) < 0.01, "zoom is read back from the save")
			done()
	return false
