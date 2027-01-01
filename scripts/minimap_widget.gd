class_name MinimapWidget
extends Control

## The star map, in two modes:
## - Compact (top-left corner): a radar centred on the ship that scrolls with it, wrap-aware,
##   so the clusters around you are big enough to read. Things outside the window (rivals,
##   the waypoint) sit on its edge as arrows.
## - Expanded (tap the radar): the whole toroidal universe, opened centred on the ship. Drag
##   to pan (it wraps round, like the universe), pinch / wheel / the − + pills to zoom, ● ME to
##   come back. Tap a cluster to set a waypoint; tap a gold ★ (awakened) cluster to warp there.
## Both show each cluster's owners as a ring split by planet share, the beacon's holder, a
## planet count, rival ships, the camera's real view rectangle and the waypoint.

signal map_tapped_toggle
signal warp_to_cluster_requested(cluster_id: int)
signal waypoint_requested(cluster_id: int)
signal cluster_picked(cluster_id: int)

## How many metres the compact radar spans, side to side.
const COMPACT_SPAN := 340.0
const WAYPOINT_COL := Color(0.4, 1.0, 0.86)
const HOME_COL := Color(0.55, 1.0, 0.66)
const ZOOM_MIN := 1.0
const ZOOM_MAX := 4.0
## A touch that moves further than this (px) is a drag, not a tap.
const TAP_SLOP := 14.0
## Longer than this is a hold, not a tap; two taps closer than TAP_GAP_MS are one.
const TAP_MAX_MS := 600
const TAP_GAP_MS := 350

var _universe: UniverseManager
var _astronaut: Node3D
var _camera_rig: Node3D
var is_expanded: bool = false
## Returns [{slot, pos}] for the other players (empty in solo).
var rival_source: Callable
var waypoint_cid: int = -1
## A map jump: the next tap on a cluster says where to.
var picking := false
## Clusters a conquest is going on in: id -> the colour of who takes it.
var alerts: Dictionary = {}
const PICK_COL := Color(1.0, 0.56, 0.9)
const WARP_COL := Color(1.0, 0.86, 0.38)
## Where a broken hull takes you back to (INF: nowhere yet): marked with a small house.
var home_pos := Vector3.INF
## The trip back after a hull break: from, the way it goes, and how far along it is (0..1).
var _trip_from := Vector3.INF
var _trip_way := Vector3.ZERO
var _trip_t := 0.0
var _trip_zoom := 1.0 # the zoom to go back to
var _trip_px := 0.0 # pixels per metre while the map moves by itself (0: the usual)
var _trip_dive := 0.0
var _t: float = 0.0
## Expanded view: the world point in the middle of the map, and the zoom (1 = whole universe).
var _view_centre := Vector3(UniverseManager.UNIVERSE_W, UniverseManager.UNIVERSE_H, 0.0) * 0.5
var _zoom: float = 1.0
var _touches: Dictionary = {} # index -> position
var _press_pos := Vector2.ZERO
var _press_ms: int = 0
var _last_tap_ms: int = -100000
var _dragged: bool = false
var _pinch_d: float = 0.0
## The clusters are drawn into a cached layer, redrawn only when what it shows changes or the
## view drifts far from where it was drawn; in between it just slides. A thousand planets
## redrawn every frame cost more than the rest of the game together, in a browser most of all.
var _bg: Control # background and grid, behind everything
var _layer: Control # clusters and planets, cached
var _layer_centre := Vector3.ZERO
var _layer_key: Array = []
var _labels: Array = [] # [layer point, text, colour, font size, ring radius]


func setup(universe_mgr: UniverseManager, astronaut_ref: Node3D, cam_rig: Node3D) -> void:
	_universe = universe_mgr
	_astronaut = astronaut_ref
	_camera_rig = cam_rig
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_bg = Control.new()
	_layer = Control.new()
	for c in [_bg, _layer]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.show_behind_parent = true
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(c)
	_bg.draw.connect(_draw_bg)
	_layer.draw.connect(_draw_layer)


## The full map opens centred on the ship (the zoom is kept from last time).
func reset_view() -> void:
	_view_centre = _home_world()
	_touches.clear()
	_dragged = false


## Shows the whole trip, the map already open. Touches pass through until it is over.
func start_trip(from: Vector3, way: Vector3) -> void:
	_trip_from = from
	_trip_way = way
	_trip_t = 0.0
	_trip_zoom = _zoom
	_zoom = ZOOM_MIN
	_view_centre = UniverseManager.wrap_pos(from + way * 0.5)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func move_trip(t: float) -> void:
	_trip_t = t


## The map moves by itself: it covers `rect` (on the screen), at px pixels per metre, with the
## world point `world` at the screen point `at`. dive: 0..1, how far into the zoom at the end.
func place_trip(rect: Rect2, px: float, world: Vector3, at: Vector2, dive: float) -> void:
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = rect.size
	global_position = rect.position
	_trip_px = px
	_trip_dive = dive
	var off := (at - rect.get_center()) / px
	_view_centre = UniverseManager.wrap_pos(world - Vector3(off.x, -off.y, 0.0))


func is_on_trip() -> bool:
	return _trip_from.is_finite()


func end_trip() -> void:
	_trip_px = 0.0
	_trip_dive = 0.0
	if not _trip_from.is_finite():
		return
	_trip_from = Vector3.INF
	_zoom = _trip_zoom
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	# Touches only: emulated mouse clicks would act twice. On a desktop, mouse clicks arrive
	# as touches too (emulate_touch_from_mouse); the wheel zooms.
	if event is InputEventScreenTouch:
		accept_event()
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() == 1:
				_press_pos = st.position
				_press_ms = GameClock.msec()
				_dragged = false
			else:
				_dragged = true # a second finger: pinch, never a tap
				_pinch_d = _pinch_distance()
		else:
			_touches.erase(st.index)
			# Some phones end an ordinary tap as "cancelled" (seen on a Motorola, at random),
			# and some then send the same tap again. So a short touch that did not move is a
			# tap however it ended, and a second one straight after is dropped.
			var now := GameClock.msec()
			if _touches.is_empty() and not _dragged and now - _press_ms <= TAP_MAX_MS and now - _last_tap_ms > TAP_GAP_MS:
				_last_tap_ms = now
				_on_tap(_press_pos)
			else:
				_pinch_d = _pinch_distance()
		return
	if event is InputEventScreenDrag:
		accept_event()
		var sd := event as InputEventScreenDrag
		var prev: Vector2 = _touches.get(sd.index, sd.position)
		_touches[sd.index] = sd.position
		if not is_expanded:
			return
		if _touches.size() >= 2:
			var d := _pinch_distance()
			if _pinch_d > 1.0 and d > 1.0:
				_zoom_at(_zoom * d / _pinch_d, _pinch_mid())
			_pinch_d = d
		else:
			if sd.position.distance_to(_press_pos) > TAP_SLOP:
				_dragged = true
			if _dragged:
				_pan_px(sd.position - prev)
		return
	if event is InputEventMouseButton and is_expanded:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			accept_event()
			_zoom_at(_zoom * (1.2 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2), mb.position)


func _on_tap(pos: Vector2) -> void:
	if not is_expanded:
		map_tapped_toggle.emit()
		return
	var pills := _pill_rects()
	if (pills["out"] as Rect2).has_point(pos):
		_zoom_at(_zoom / 1.5, _inner().get_center())
		return
	if (pills["in"] as Rect2).has_point(pos):
		_zoom_at(_zoom * 1.5, _inner().get_center())
		return
	if (pills["me"] as Rect2).has_point(pos):
		_view_centre = _ship_world()
		return
	var cid := _hit_test_cluster(pos)
	if cid == -1:
		return # empty space: nothing (the backdrop outside the map closes it)
	if picking:
		cluster_picked.emit(cid)
		return
	if bool(_universe.clusters[cid]["awakened"]) and cid != _universe.current_cluster_id:
		warp_to_cluster_requested.emit(cid)
	else:
		waypoint_requested.emit(cid)


func _pinch_distance() -> float:
	var pts: Array = _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1] as Vector2) if pts.size() >= 2 else 0.0


func _pinch_mid() -> Vector2:
	var pts: Array = _touches.values()
	return ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5 if pts.size() >= 2 else _inner().get_center()


## Drags the map by a screen-pixel delta (the view centre moves the other way, wrapping).
func _pan_px(d: Vector2) -> void:
	var k := px_per_m()
	_view_centre = UniverseManager.wrap_pos(_view_centre - Vector3(d.x, -d.y, 0.0) / k)


## Zooms keeping the world point under `anchor` where it is.
func _zoom_at(z: float, anchor: Vector2) -> void:
	z = clampf(z, ZOOM_MIN, ZOOM_MAX)
	var c := _inner().get_center()
	var off := anchor - c
	var k0 := px_per_m()
	var world := _view_centre + Vector3(off.x, -off.y, 0.0) / k0
	_zoom = z
	var k1 := px_per_m()
	_view_centre = UniverseManager.wrap_pos(world - Vector3(off.x, -off.y, 0.0) / k1)


## The − / + / ● ME pills, bottom-right of the full map.
func _pill_rects() -> Dictionary:
	var inner := _inner()
	var h := 34.0
	var y := inner.end.y - h - 6.0
	var me := Rect2(Vector2(inner.end.x - 6.0 - 74.0, y), Vector2(74.0, h))
	var zin := Rect2(Vector2(me.position.x - 8.0 - 44.0, y), Vector2(44.0, h))
	var zout := Rect2(Vector2(zin.position.x - 6.0 - 44.0, y), Vector2(44.0, h))
	return {"out": zout, "in": zin, "me": me}


func _hit_test_cluster(local_pos: Vector2) -> int:
	if _universe == null:
		return -1
	var best_cid := -1
	var best_d := INF
	for c in _universe.clusters:
		var pt := _to_map(c["center"] as Vector3)
		var reach := maxf(float(c["radius"]) * px_per_m(), 10.0) + 14.0
		var d := local_pos.distance_to(pt)
		if d < reach and d < best_d:
			best_d = d
			best_cid = int(c["id"])
	return best_cid


func _process(delta: float) -> void:
	_t += delta
	if _universe == null or _layer == null or not is_visible_in_tree():
		return
	var k := px_per_m()
	var key := [is_expanded, snappedf(k, 0.0001), size, _universe.map_version, _universe.clusters.size(),
		_universe.current_cluster_id, Factions.me, _universe.match_mode]
	var d := UniverseManager.shortest_delta(_layer_centre, _centre_world())
	var off := Vector2(d.x, -d.y) * k
	if key != _layer_key or absf(off.x) > _drift_px() or absf(off.y) > _drift_px():
		_layer_key = key
		_layer_centre = _centre_world()
		off = Vector2.ZERO
		_layer.queue_redraw()
	_layer.position = -off
	_bg.queue_redraw()
	queue_redraw()


## How far the cached layer may slide before it is drawn again (it is drawn this much wider).
func _drift_px() -> float:
	# A universe barely bigger than the window has nothing past its edges to slide in: the
	# seam would show, so it is redrawn as the ship moves (a MICRO map has two clusters).
	var window := _inner().size.x / px_per_m()
	if UniverseManager.UNIVERSE_W < window * 1.7 and not is_expanded:
		return 2.0
	return _inner().size.x * 0.3


## World position → pixel in the cached layer (drawn around _layer_centre).
func _to_layer(world: Vector3) -> Vector2:
	var d := UniverseManager.shortest_delta(_layer_centre, UniverseManager.wrap_pos(world))
	return _inner().get_center() + Vector2(d.x, -d.y) * px_per_m()


# --- Mapping -------------------------------------------------------------------------------

func _pad() -> float:
	return 14.0 if is_expanded else 6.0


func _inner() -> Rect2:
	var p := _pad()
	return Rect2(Vector2(p, p), size - Vector2(p * 2.0, p * 2.0))


func px_per_m() -> float:
	if _trip_px > 0.0:
		return _trip_px
	var inner := _inner()
	if is_expanded:
		return inner.size.x / UniverseManager.UNIVERSE_W * _zoom
	# Never wider than the universe (a MICRO match is 300 m across): past that the radar
	# would show the same places twice, cut at the seam.
	return inner.size.x / minf(COMPACT_SPAN, UniverseManager.UNIVERSE_W)


func _ship_world() -> Vector3:
	if _astronaut and is_instance_valid(_astronaut):
		return UniverseManager.wrap_pos(_astronaut.global_position)
	return Vector3(UniverseManager.UNIVERSE_W, UniverseManager.UNIVERSE_H, 0.0) * 0.5


## The world point in the middle of the map: the ship on the radar, wherever you panned to
## on the full map.
func _centre_world() -> Vector3:
	return _view_centre if is_expanded else _home_world()


## A universe no wider than the radar (MICRO) is shown whole and still, centred between its
## clusters so each sits in one piece; the ship's dot moves. Otherwise: the ship.
func _home_world() -> Vector3:
	if UniverseManager.UNIVERSE_W > COMPACT_SPAN or _universe == null or _universe.clusters.is_empty():
		return _ship_world()
	var first := UniverseManager.wrap_pos(_universe.clusters[0]["center"] as Vector3)
	var sum := Vector3.ZERO
	for c in _universe.clusters:
		sum += UniverseManager.shortest_delta(first, UniverseManager.wrap_pos(c["center"] as Vector3))
	return UniverseManager.wrap_pos(first + sum / float(_universe.clusters.size()))


## World position → map pixel, by the shortest wrapped path from the map's centre.
func _to_map(world: Vector3) -> Vector2:
	var d := UniverseManager.shortest_delta(_centre_world(), UniverseManager.wrap_pos(world))
	return _inner().get_center() + Vector2(d.x, -d.y) * px_per_m()


## Where a ray from the map centre to pt leaves the inner rect (minus a margin).
func _edge_point(pt: Vector2, margin: float) -> Vector2:
	var inner := _inner().grow(-margin)
	var c := inner.get_center()
	var dir := pt - c
	if dir.length_squared() < 0.01:
		return c
	var tx := (inner.size.x * 0.5) / maxf(absf(dir.x), 0.001)
	var ty := (inner.size.y * 0.5) / maxf(absf(dir.y), 0.001)
	return c + dir * minf(minf(tx, ty), 1.0)


# --- Drawing -------------------------------------------------------------------------------

func _draw_bg() -> void:
	if _universe == null:
		return
	var rect := Rect2(Vector2.ZERO, size)
	var inner := _inner()
	_bg.draw_rect(rect, Color(0.04, 0.09, 0.12, 0.9 if is_expanded else 0.78), true)

	# Grid lines that scroll with the view: 100 m on the radar, quarters (then eighths) of the
	# universe on the full map.
	var grid_col := Color(0.39, 0.64, 0.78, 0.14)
	var k := px_per_m()
	var cw := _centre_world()
	var gc := inner.get_center()
	var step := 100.0
	if is_expanded:
		step = UniverseManager.UNIVERSE_W * (0.25 if _zoom < 2.0 else 0.125)
	var ox := fposmod(cw.x, step)
	var oy := fposmod(cw.y, step)
	var n := int(ceil(inner.size.x / k / step * 0.5)) + 1
	for i in range(-n, n + 1):
		var gx := gc.x + (float(i) * step - ox) * k
		var gy := gc.y - (float(i) * step - oy) * k
		_bg.draw_line(Vector2(gx, 0.0), Vector2(gx, size.y), grid_col, 1.0)
		_bg.draw_line(Vector2(0.0, gy), Vector2(size.x, gy), grid_col, 1.0)


func _draw_layer() -> void:
	_labels.clear()
	if _universe == null:
		return
	if is_expanded:
		_draw_constellations()
	for c in _universe.clusters:
		_draw_cluster(c)


func _draw() -> void:
	if _universe == null:
		return
	var font := get_theme_default_font()
	# Cluster counts: drawn here, not in the layer, so one shows only while its cluster's
	# centre is inside the window (a count poking in from outside would read as yours).
	var inner := _inner()
	for l in _labels:
		var pt: Vector2 = (l[0] as Vector2) + _layer.position
		if not inner.has_point(pt):
			continue
		var txt: String = l[1]
		var fs: int = l[3]
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var tp := pt + Vector2(-tw * 0.5, float(l[4]) + fs + 2.0)
		draw_string_outline(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.01, 0.03, 0.05, 0.9))
		draw_string(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, l[2])

	_draw_home()
	if _trip_from.is_finite():
		_draw_trip()
	else:
		_draw_ways()
		_draw_waypoint()
		_draw_view_rect()
		_draw_rivals(font)
		_draw_player()

	if is_expanded and not _trip_from.is_finite():
		_draw_pills(font)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.42, 0.76, 1.0, 0.62 if is_expanded else 0.45), false, 2.0)


func _draw_pills(font: Font) -> void:
	var pills := _pill_rects()
	for key in ["out", "in", "me"]:
		var r: Rect2 = pills[key]
		var active: bool = not ((key == "out" and _zoom <= ZOOM_MIN + 0.01) or (key == "in" and _zoom >= ZOOM_MAX - 0.01))
		draw_rect(r, Color(0.07, 0.15, 0.20, 0.92), true)
		draw_rect(r, Color(0.42, 0.76, 1.0, 0.8 if active else 0.3), false, 1.5)
		var txt: String = {"out": "−", "in": "+", "me": "● " + I18n.t("ME")}[key]
		var fs := 22 if key != "me" else 16
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var tp := Vector2(r.get_center().x - tw * 0.5, r.get_center().y + fs * 0.36)
		draw_string(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.92, 0.96, 1.0, 1.0 if active else 0.4))
	var zt := "×%.1f" % _zoom
	var p0: Rect2 = pills["out"]
	draw_string(font, Vector2(p0.position.x - 8.0 - font.get_string_size(zt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, p0.get_center().y + 5.0), zt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.81, 0.90, 0.95, 0.8))


func _draw_constellations() -> void:
	for pair in _universe.constellation_links:
		if pair is Array and (pair as Array).size() == 2:
			var a_id := int((pair as Array)[0])
			var b_id := int((pair as Array)[1])
			if a_id < 0 or a_id >= _universe.clusters.size() or b_id < 0 or b_id >= _universe.clusters.size():
				continue
			var ca := _universe.clusters[a_id]["center"] as Vector3
			var cb := _universe.clusters[b_id]["center"] as Vector3
			var pa := _to_layer(ca)
			var pb := _to_layer(cb)
			var d := UniverseManager.shortest_delta(ca, cb)
			var dv := Vector2(d.x, -d.y) * px_per_m()
			var col := Color(1.0, 0.86, 0.38, 0.6)
			_layer.draw_line(pa, pa + dv, col, 2.0)
			if (pa + dv).distance_to(pb) > 1.0: # the short way wraps: the other half too
				_layer.draw_line(pb - dv, pb, col, 2.0)


func _draw_cluster(c: Dictionary) -> void:
	var cid: int = c["id"]
	var k := px_per_m()
	var pt := _to_layer(c["center"] as Vector3)
	var r := maxf(float(c["radius"]) * k, 4.5)
	# Off the compact window entirely: skip.
	if not Rect2(Vector2.ZERO, size).grow(r + 20.0 + _drift_px()).has_point(pt):
		return
	var is_disc := bool(c["discovered"])
	var is_cur := cid == _universe.current_cluster_id
	var biome := int(c["biome"])
	var bc := UniverseManager.BIOME_META.get(biome, {"color": Color(0.5, 0.75, 1.0)})["color"] as Color
	var owner := int(c["owner"])

	# Disc: the owner's colour when captured, the biome's otherwise.
	if owner != Factions.NONE:
		var oc := Factions.color_of(owner)
		_layer.draw_circle(pt, r, Color(oc.r, oc.g, oc.b, 0.3))
	else:
		_layer.draw_circle(pt, r, Color(bc.r, bc.g, bc.b, 0.16 if is_disc else 0.08))
	_layer.draw_arc(pt, r, 0.0, TAU, 32, Color(bc.r, bc.g, bc.b, 0.9 if is_disc else 0.35), 2.2 if is_cur else 1.0)

	# Planets.
	var counts := {}
	var total := 0
	for pid in (c["planet_ids"] as Array):
		var pd := _universe.planets[int(pid)]
		var po := int(pd["owner"])
		total += 1
		if po != Factions.NONE:
			counts[po] = int(counts.get(po, 0)) + 1
		# From the cluster's own centre, so a cluster stays in one piece across the seam.
		var pdelta := UniverseManager.shortest_delta(UniverseManager.wrap_pos(c["center"] as Vector3), UniverseManager.wrap_pos(pd["pos"] as Vector3))
		var pp := pt + Vector2(pdelta.x, -pdelta.y) * k
		var pc: Color
		if po != Factions.NONE:
			pc = Factions.color_of(po)
		else:
			pc = Color(bc.r, bc.g, bc.b, 0.5 if is_disc else 0.2)
		_layer.draw_circle(pp, (1.9 if po != Factions.NONE else 1.2) * (1.0 if is_expanded else 1.15), pc)

	# Owner ring: one arc per owner, sized by planet share, clockwise from the top; a captured
	# cluster gets a full ring in its owner's colour.
	var ring_r := r + (4.0 if is_expanded else 3.5)
	var ring_w := 3.0 if is_expanded else 2.6
	if owner != Factions.NONE:
		var oc2 := Factions.color_of(owner)
		_layer.draw_arc(pt, ring_r, 0.0, TAU, 40, oc2, ring_w + 0.6)
	elif total > 0 and not counts.is_empty():
		_layer.draw_arc(pt, ring_r, 0.0, TAU, 40, Color(0.62, 0.70, 0.75, 0.22), 1.0)
		var order: Array = counts.keys()
		order.sort_custom(func(a: int, b: int) -> bool:
			if a == Factions.me or b == Factions.me:
				return a == Factions.me
			return a < b)
		var a0 := -PI * 0.5
		for o in order:
			var span := TAU * float(counts[o]) / float(total)
			var gap := 0.05 if order.size() > 1 else 0.0
			_layer.draw_arc(pt, ring_r, a0, a0 + span - gap, maxi(3, int(40.0 * span / TAU)), Factions.color_of(int(o)), ring_w)
			a0 += span

	# Beacon at the centre: hollow when dark, filled in its holder's colour when lit.
	var bo := int(c.get("beacon_owner", Factions.NONE))
	var br := 3.2 if is_expanded else 3.0
	if bo != Factions.NONE:
		_layer.draw_circle(pt, br + 1.2, Color(0.01, 0.03, 0.05, 0.85))
		_layer.draw_circle(pt, br, Factions.color_of(bo))
	else:
		_layer.draw_arc(pt, br, 0.0, TAU, 12, Color(0.85, 0.92, 1.0, 0.75 if is_disc else 0.35), 1.2)

	# Relics still in the cluster (expanded only).
	if is_expanded and _universe.count_remaining_relics_in_cluster(cid) > 0:
		_layer.draw_circle(pt + Vector2(r * 0.7, -r * 0.7), 2.4, Color(1.0, 0.42, 0.86, 0.95))

	# Count: my planets / total, or the owner's star once captured. Expanded: every cluster you
	# have seen (all of them in a match); compact: the ones in the window.
	var show_count := (is_disc or _universe.match_mode) if is_expanded else true
	if show_count and total > 0:
		var txt: String
		var col: Color
		if owner != Factions.NONE:
			txt = "★ %d/%d" % [int(counts.get(owner, 0)), total]
			col = Factions.color_of(owner).lerp(Color.WHITE, 0.25)
		else:
			var mine := int(counts.get(Factions.me, 0))
			txt = "%d/%d" % [mine, total]
			col = Color(1.0, 0.93, 0.7) if mine > 0 else Color(0.81, 0.90, 0.95, 0.8)
		var fs := HUDController.font_px(12) if is_expanded else 11
		_labels.append([pt, txt, col, fs, ring_r])


func _draw_view_rect() -> void:
	if _camera_rig == null or not is_instance_valid(_camera_rig) or not _camera_rig.has_method("get_camera"):
		return
	var cam := _camera_rig.call("get_camera") as Camera3D
	if cam == null:
		return
	var dist := absf(cam.global_position.z)
	var fov_v := float(_camera_rig.call("vertical_fov")) if _camera_rig.has_method("vertical_fov") else cam.fov
	var vh := 2.0 * dist * tan(deg_to_rad(fov_v) * 0.5)
	var vp := get_viewport().get_visible_rect().size
	var vw := vh * vp.x / maxf(vp.y, 1.0)
	var k := px_per_m()
	var cp := _to_map(cam.global_position)
	var box := Vector2(vw, vh) * k
	draw_rect(Rect2(cp - box * 0.5, box), Color(0.45, 0.92, 1.0, 0.7), false, 1.3)


## A small house over the place a broken hull takes you back to.
func _draw_home() -> void:
	if not home_pos.is_finite():
		return
	var s := 8.0 if is_expanded else 6.5
	var p := _to_map(home_pos) + Vector2(0.0, -s * 2.0)
	if not _inner().grow(-s).has_point(p):
		return
	var house := PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, -s * 0.05), p + Vector2(s * 0.68, -s * 0.05), p + Vector2(s * 0.68, s * 0.85),
		p + Vector2(-s * 0.68, s * 0.85), p + Vector2(-s * 0.68, -s * 0.05), p + Vector2(-s, -s * 0.05)])
	draw_colored_polygon(house, HOME_COL)
	house.append(house[0])
	draw_polyline(house, Color(0.01, 0.05, 0.04, 0.95), 1.6, true)
	draw_rect(Rect2(p + Vector2(-s * 0.2, s * 0.25), Vector2(s * 0.4, s * 0.6)), Color(0.01, 0.05, 0.04, 0.95))


func _draw_trip() -> void:
	var col := Factions.color_of(Factions.me)
	var a := _to_map(_trip_from)
	var b := a + Vector2(_trip_way.x, -_trip_way.y) * px_per_m()
	var at := a.lerp(b, _trip_t)
	draw_arc(a, 7.0, 0.0, TAU, 20, Color(1.0, 0.4, 0.36, 0.9), 2.0, true)
	_draw_dashed(at, b, Color(col, 0.7))
	draw_line(a, at, Color(col, 0.35), 9.0, true)
	draw_line(a, at, col.lerp(Color.WHITE, 0.4), 3.0, true)
	var pulse := 0.5 + 0.5 * sin(_t * 10.0)
	draw_arc(b, 11.0 + 4.0 * pulse, 0.0, TAU, 32, Color(HOME_COL, 0.9), 2.5, true)
	draw_circle(at, 11.0, Color(col, 0.4))
	draw_circle(at, 6.0, Color.WHITE)
	if _trip_dive > 0.0: # it has landed: one ring runs out as the map comes closer
		draw_arc(b, 12.0 + 260.0 * _trip_dive, 0.0, TAU, 64, Color(HOME_COL, 1.0 - _trip_dive), 4.0, true)


func _draw_player() -> void:
	if _astronaut == null or not is_instance_valid(_astronaut):
		return
	var ap := _to_map(_astronaut.global_position)
	var mc := Factions.color_of(Factions.me) if _universe.match_mode else Color(0.28, 0.96, 1.0)
	draw_circle(ap, 4.5 if is_expanded else 3.8, Color(1.0, 0.98, 0.84, 1.0))
	draw_arc(ap, 7.5 if is_expanded else 6.2, 0.0, TAU, 16, Color(mc.r, mc.g, mc.b, 0.95), 1.8)


func _draw_rivals(font: Font) -> void:
	if not rival_source.is_valid():
		return
	var rivals: Array = rival_source.call()
	var bounds := _inner().grow(-4.0)
	for r in rivals:
		var slot := int(r["slot"])
		var col := Factions.color_of(slot)
		var pt := _to_map(r["pos"] as Vector3)
		if not bounds.has_point(pt):
			# Outside the radar: a small arrow on its edge, pointing their way.
			var e := _edge_point(pt, 6.0)
			var dir := (pt - _inner().get_center()).normalized()
			var side := Vector2(-dir.y, dir.x)
			draw_colored_polygon(PackedVector2Array([e + dir * 6.0, e - dir * 4.0 + side * 5.0, e - dir * 4.0 - side * 5.0]), col)
			continue
		var pulse := 0.5 + 0.5 * sin(_t * 4.0 + float(slot))
		draw_circle(pt, 5.0 + pulse * 1.5, Color(col.r, col.g, col.b, 0.25))
		draw_circle(pt, 4.0, Color(0.01, 0.03, 0.05, 0.9))
		draw_circle(pt, 3.0, col)
		if is_expanded:
			var nm := Factions.name_of(slot)
			var nfs := HUDController.font_px(11)
			draw_string_outline(font, pt + Vector2(7.0, -5.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, 4, Color(0.01, 0.03, 0.05, 0.9))
			draw_string(font, pt + Vector2(7.0, -5.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, col)


## Where a tap takes you at once: rings that spread from every cluster a jump can go to, or
## (with two lit beacons) from those you can warp to for free from here.
func _draw_ways() -> void:
	for cid in alerts:
		var ac := _universe.clusters[int(cid)]
		var ap := _to_map(ac["center"] as Vector3)
		if _inner().has_point(ap):
			var ar := maxf(float(ac["radius"]) * px_per_m(), 4.5)
			draw_circle(ap, ar, Color(alerts[cid], 0.2 + 0.2 * sin(_t * 9.0)))
			draw_arc(ap, ar + 3.0, 0.0, TAU, 36, alerts[cid], 3.5)
	var warp := _universe.can_warp_from(_ship_world())
	if not picking and not warp:
		return
	var col := PICK_COL if picking else WARP_COL
	var t := fposmod(_t * 0.8, 1.0)
	for c in _universe.clusters:
		if int(c["id"]) == _universe.current_cluster_id and (warp or _universe.is_in_cluster_ramp_zone(_ship_world())):
			continue
		if not picking and not bool(c["awakened"]):
			continue
		var pt := _to_map(c["center"] as Vector3)
		if _inner().has_point(pt):
			var r := maxf(float(c["radius"]) * px_per_m(), 4.5)
			draw_circle(pt, r, Color(col, 0.16 + 0.1 * sin(_t * 5.0)))
			draw_arc(pt, r + 2.0, 0.0, TAU, 36, Color(col, 0.9), 2.4)
			draw_arc(pt, r + 3.0 + 14.0 * t, 0.0, TAU, 36, Color(col, 1.0 - t), 4.0)


func _draw_waypoint() -> void:
	if waypoint_cid < 0 or waypoint_cid >= _universe.clusters.size():
		return
	var c := _universe.clusters[waypoint_cid]
	var k := px_per_m()
	var target := _to_map(c["center"] as Vector3)
	var r := maxf(float(c["radius"]) * k, 4.5) + 8.0
	var pulse := 0.5 + 0.5 * sin(_t * 3.5)
	var col := Color(WAYPOINT_COL.r, WAYPOINT_COL.g, WAYPOINT_COL.b, 0.55 + 0.4 * pulse)
	if _astronaut and is_instance_valid(_astronaut):
		var from := _to_map(_astronaut.global_position)
		var d := UniverseManager.shortest_delta(UniverseManager.wrap_pos(_astronaut.global_position), c["center"] as Vector3)
		var tip := from + Vector2(d.x, -d.y) * k
		_draw_dashed(from, tip, Color(col.r, col.g, col.b, 0.7))
		if tip.distance_to(target) > 1.0 and _inner().has_point(target):
			# The short way wraps round the map edge: draw the rest from the other side.
			_draw_dashed(target - Vector2(d.x, -d.y) * k, target, Color(col.r, col.g, col.b, 0.7))
	if not _inner().grow(-4.0).has_point(target):
		var e := _edge_point(target, 9.0)
		draw_circle(e, 6.5, Color(0.01, 0.03, 0.05, 0.9))
		draw_arc(e, 6.5, 0.0, TAU, 16, col, 2.0)
		draw_circle(e, 2.0, col)
		return
	draw_arc(target, r + pulse * 3.0, 0.0, TAU, 36, col, 2.2)
	for i in 4:
		var a := float(i) * PI * 0.5
		var v := Vector2(cos(a), sin(a))
		draw_line(target + v * (r - 3.0), target + v * (r + 6.0), col, 2.0)


func _draw_dashed(a: Vector2, b: Vector2, col: Color) -> void:
	var len := a.distance_to(b)
	if len < 1.0:
		return
	var dir := (b - a) / len
	var s := fposmod(_t * 14.0, 10.0) - 10.0 # dashes crawl towards the target
	while s < len:
		var e := minf(s + 5.0, len)
		if e > 0.0:
			draw_line(a + dir * maxf(s, 0.0), a + dir * e, col, 1.6)
		s += 10.0
