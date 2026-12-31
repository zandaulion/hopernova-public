extends "res://tests/test_case.gd"

# Minimap test: compact radar centred on the ship, expanded tap → waypoint / clear,
# HUD waypoint pointer, arrival clears it, rivals draw, the backdrop closes the map.

var frame := 0
var t := {}

func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())

func touch(ctrl: Control, pos: Vector2, down: bool, idx: int = 0) -> void:
	var ev := InputEventScreenTouch.new()
	ev.pressed = down
	ev.position = pos
	ev.index = idx
	ctrl._gui_input(ev)

func drag(ctrl: Control, pos: Vector2, idx: int = 0) -> void:
	var ev := InputEventScreenDrag.new()
	ev.position = pos
	ev.index = idx
	ctrl._gui_input(ev)

func tap(ctrl: Control, pos: Vector2) -> void:
	GameClock.skip(1000) # taps here come faster than a person's
	touch(ctrl, pos, true)
	touch(ctrl, pos, false)

func _process(_delta: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null:
		return false
	var gm = main.get_node("GameManager")
	var a = main.get_node("Astronaut")
	var u = gm._universe
	var hud = gm._hud
	var mm: MinimapWidget = hud._minimap
	match frame:
		5:
			gm._start_new_universe()
		40:
			check(absf(mm.size.x - (136.0 if hud.is_compact() else 176.0)) < 0.5, "small map is the right size (%.0f px)" % mm.size.x)
			var c: Vector2 = mm._inner().get_center()
			check(mm._to_map(a.global_position).distance_to(c) < 0.5, "compact radar is centred on the ship")
			# Pick the farthest cluster as the waypoint.
			var best := -1
			var bd := 0.0
			for cl in u.clusters:
				var d: float = UniverseManager.shortest_delta(UniverseManager.wrap_pos(a.global_position), cl["center"]).length()
				if d > bd:
					bd = d
					best = int(cl["id"])
			t["far"] = best
			hud._set_map_expanded(true)
		45:
			var mid: Vector2 = mm._inner().get_center()
			check(mm._to_map(a.global_position).distance_to(mid) < 1.0, "the full map opens centred on the ship")
			# Drag 120 px left: what was 120 px right of centre is now in the middle.
			var k: float = mm._px_per_m()
			var c0: Vector3 = mm._view_centre
			touch(mm, mid, true)
			for i in range(1, 7):
				drag(mm, mid - Vector2(20.0 * i, 0))
			touch(mm, mid - Vector2(120, 0), false)
			var moved: Vector3 = UniverseManager.shortest_delta(c0, mm._view_centre)
			check(absf(moved.x - 120.0 / k) < 1.0 and absf(moved.y) < 0.5, "dragging pans the map (%.1f m)" % moved.x)
			check(gm._waypoint_cid == -1 and hud._map_expanded, "a drag sets no waypoint and keeps the map open")
			# Pinch apart: zoom in round the middle.
			touch(mm, mid - Vector2(50, 0), true, 0)
			touch(mm, mid + Vector2(50, 0), true, 1)
			drag(mm, mid - Vector2(100, 0), 0)
			drag(mm, mid + Vector2(100, 0), 1)
			touch(mm, mid - Vector2(100, 0), false, 0)
			touch(mm, mid + Vector2(100, 0), false, 1)
			check(absf(mm._zoom - 2.0) < 0.05, "pinching zooms (×%.2f)" % mm._zoom)
			var pills: Dictionary = mm._pill_rects()
			tap(mm, (pills["out"] as Rect2).get_center())
			check(mm._zoom < 2.0, "the − pill zooms out (×%.2f)" % mm._zoom)
			tap(mm, (pills["me"] as Rect2).get_center())
			check(mm._to_map(a.global_position).distance_to(mid) < 1.0, "● ME centres on the ship again")
			mm._zoom = 1.0
		50:
			check(mm.size.x > 500.0, "expanded map is bigger (%.0f px)" % mm.size.x)
			var cid: int = t["far"]
			tap(mm, mm._to_map(u.clusters[cid]["center"]))
		55:
			var cid: int = t["far"]
			check(gm._waypoint_cid == cid and mm.waypoint_cid == cid, "tapping a cluster sets the waypoint (%d)" % gm._waypoint_cid)
			check(not hud._map_expanded, "the map closes after setting it")
		70:
			var cid: int = t["far"]
			var nm: String = str(u.clusters[cid]["name"]).to_upper()
			check(hud._waypoint_pointer.visible and hud._waypoint_pointer.text.contains(nm), "HUD points to the waypoint: %s" % hud._waypoint_pointer.text)
			# A rival to draw, both inside the radar and far away.
			mm.rival_source = func() -> Array:
				return [{"slot": 1, "pos": UniverseManager.wrap_pos(a.global_position + Vector3(20, 10, 0))},
					{"slot": 2, "pos": UniverseManager.wrap_pos(a.global_position + Vector3(300, 0, 0))}]
			hud._set_map_expanded(true)
		80:
			var cid: int = t["far"]
			tap(mm, mm._to_map(u.clusters[cid]["center"]))
		85:
			check(gm._waypoint_cid == -1, "tapping the waypoint cluster again clears it")
			hud._set_map_expanded(true)
		90:
			tap(mm, mm._to_map(u.clusters[u.current_cluster_id]["center"]))
		95:
			check(gm._waypoint_cid == -1, "tapping the cluster you are in sets nothing")
			hud._set_map_expanded(true)
		100:
			var ev := InputEventScreenTouch.new()
			ev.pressed = true
			ev.position = Vector2(5, 5)
			hud._map_backdrop.gui_input.emit(ev) # straight after opening: ignored
			var up := InputEventScreenTouch.new()
			up.position = Vector2(5, 5)
			hud._map_backdrop.gui_input.emit(up)
			check(hud._map_expanded, "a touch right after opening does not close it")
			hud._map_opened_ms = 0
			hud._map_backdrop.gui_input.emit(ev)
			hud._map_backdrop.gui_input.emit(up)
			check(not hud._map_expanded, "tapping outside the map closes it")
			# A quick touch that ends "cancelled" (a Motorola does this at random) still opens
			# the map, and the same tap sent again straight after does not close it.
			var c := InputEventScreenTouch.new()
			c.pressed = false
			c.canceled = true
			c.position = Vector2(80, 80)
			GameClock.skip(1000)
			touch(mm, Vector2(80, 80), true)
			mm._gui_input(c)
			check(hud._map_expanded, "a quick touch that ends cancelled still opens the map")
			touch(mm, Vector2(80, 80), true)
			touch(mm, Vector2(80, 80), false)
			check(hud._map_expanded, "the same tap repeated at once does not undo it")
			hud._set_map_expanded(false)
			# Waypoint to a neighbour, then fly there.
			var near := -1
			var nd := INF
			for cl in u.clusters:
				if int(cl["id"]) == u.current_cluster_id:
					continue
				var d: float = UniverseManager.shortest_delta(UniverseManager.wrap_pos(a.global_position), cl["center"]).length()
				if d < nd:
					nd = d
					near = int(cl["id"])
			t["near"] = near
			gm._on_waypoint_requested(near)
		110:
			check(gm._waypoint_cid == t["near"], "waypoint set to the nearest cluster")
			var dest: Vector3 = u.get_cluster_warp_pos(t["near"])
			a.warp_rescue_to(dest)
			gm._camera_rig.snap_to_target()
		170:
			check(u.current_cluster_id == t["near"], "arrived in the waypoint cluster")
			check(gm._waypoint_cid == -1 and not hud._waypoint_pointer.visible, "arriving clears the waypoint")
			gm._on_waypoint_requested(t["far"])
			gm._start_new_universe()
		180:
			check(gm._waypoint_cid == -1, "a new universe clears the waypoint")
			done()
	return false
