class_name HUDController
extends CanvasLayer

## Every 2D text size in the game goes through font_px, so one number sizes all of it.
## Headings were already big: they grow only up to HEADING_CAP_PX (a bigger one keeps its size).
const TEXT_SCALE := 1.5
const HEADING_CAP_PX := 60.0


static func font_px(px: float) -> int:
	return roundi(minf(px * TEXT_SCALE, maxf(px, HEADING_CAP_PX)))

## Full Closed-Universe Exploration & Progression HUD:
## - Interactive Organic Star Map (tap radar to expand; tap any Awakened Cluster to Warp!)
## - Cluster Name, Biome, Awakened Clusters (X/N), Planets Visited, and Toroidal Coords
## - Smart Compass (guides to dormant ★ Cluster Beacon inside cluster, or nearest cluster in Void)
## - JET FUEL Gauge + ⚡ JET (Fuel) + ⊖ ZOOM toggle + ▲ HOP (pinch zooms too)
## - Suit Upgrades Drawer (spend Star Relics on Fuel Tank, Jet Thruster, Starlight Brush, Aegis Shield)
## - Title Screen with Continue Expedition + New Universe

signal continue_pressed
signal new_universe_pressed
signal jet_held_changed(held: bool)
signal zoom_toggle_pressed
signal rescue_pressed
signal mute_toggled
## The pause card's sliders, 0..1; `save` when the finger lets go.
signal volumes_changed(effects: float, atmosphere: float, save: bool)
signal upgrade_requested(upgrade_key: String)
signal warp_cluster_requested(cluster_id: int)
signal jump_cluster_picked(cluster_id: int)
signal friends_pressed
signal hangar_pressed
signal waypoint_requested(cluster_id: int)
signal pause_pressed
signal pause_closed
signal pause_title_pressed
signal pause_leave_pressed
signal achievement_shown
## The trophy button during a game.
signal achievements_pressed

var _minimap: MinimapWidget
var _map_backdrop: ColorRect
var _map_title_label: Label
var _cluster_label: Label
var _biome_label: Label
var _progress_label: Label
var _coords_label: Label
var _callout_label: Label
var _fuel_bar: ProgressBar
var _fuel_bar_fill: StyleBoxFlat
var _fuel_title_label: Label
var _fuel_marks: Control # one line per jump the tank holds
var _jet_cost := 50.0
var _hull_bar: ProgressBar
var _hull_bar_fill: StyleBoxFlat
var _hull_label: Label
var _last_hull_text: String = ""
var _last_hull := 100.0
## The hull is broken and the ship not back yet: the bar shows 0, whatever it will come back with.
var hull_gone := false
var hull_break: HullBreak # the break, the trip back and the return, drawn over the world
var _danger: DangerGlass
## The map during a long trip back: where it was and its scale before (the corner) and when open.
var _trip_corner := Rect2()
var _trip_panel := Rect2()
var _trip_corner_px := 1.0
var _trip_px := 1.0
var _trip_ship := Vector3.ZERO
var _trip_home := Vector3.ZERO
var _compass_label: Label
var _capture_label: Label

var _jet_btn: Button
## When the jet is the way on: the button wakes (pulses, with a GO! badge, or NEED FUEL) and
## the coach draws the way (JetCoach). GameManager calls set_jet_state every frame.
var _jet_coach: JetCoach
var _jet_badge: PanelContainer
var _jet_badge_label: Label
var _jet_badge_box: StyleBoxFlat
var _jet_wanted := false
var _jet_need_fuel := false
var _jet_armed_now := false
var _jet_pulse_t := 0.0
var _hop_hint: Label
var _follow_btn: Button
var _upgrades_btn: Button
var _lights: CollectLights # what you collect, flying to the bar or counter it fills
var _mute_btn: Button
var _offscreen_btn: Button
var _rescue_btn: Button

var _gameplay_hud: Control
var _title_overlay: Control
var _continue_btn: Button
var _new_btn: Button
var _friends_btn: Button
var _continue_card: Control
var _continue_sub: Label
var _captured_shown := Vector2i.ZERO # clusters captured, of how many: the line under CONTINUE
var _continue_ring: MenuIcon
var _new_title: Label
var _new_sub: Label
var _new_armed_ms := -100000
var how_to: HowToScreen
var _pause_overlay: Control
var _pause_title: Label
var _pause_sub: Label
var _pause_exit: Button
var _vol_effects: HSlider
var _vol_atmosphere: HSlider
var _vol_kept := Vector2.ONE # effects, atmosphere: the volumes behind the sliders, which show 0 while muted
var _pause_btn: Button
var _trophy_btn: Button
var _pause_in_match: bool = false
var match_hud: MatchHud
var hangar: Hangar
var achievements: AchievementsScreen
var credits: CreditsScreen
var _achievement_toast: AchievementToast
var _achievement_count: Label
var _pause_achievements: Button
var _look_buttons: Array[Button] = []
var _upgrade_look_btn: Button
var _upgrade_overlay: Control
var _upgrade_relics_label: Label
var _upgrade_carried_label: Label
## In a match with powers the relic counter opens these; the upgrades are one tap further.
var power_panel: PowerPanel
var _powers_on := false
var _upgrade_rows: Dictionary = {} # key -> { "pips": Label, "btn": Button }

var _callout_timer: float = 0.0
var _banner: VBoxContainer
var _beacon_pointer: Label
var _beacon_pointer_box: StyleBoxFlat
var _pointer_t: float = 0.0
var _banner_title: Label
var _banner_sub: Label
var _banner_tween: Tween
var _map_expanded: bool = false
var _map_opened_ms: int = 0
var _backdrop_down: bool = false
var _waypoint_pointer: Label
var _waypoint_box: StyleBoxFlat

## Compact HUD (the default): the info column shrinks to the guidance lines, the buttons to
## symbols, the fuel panel to two thin bars. MORE / LESS switches; the choice is kept.
const HUD_CFG := "user://hud.cfg"
const TAP_AGAIN_MS := 5000 # how long a button that asks TAP AGAIN waits for the second tap
const HUD_GAP := 18.0 # what the HUD keeps from the sides by itself
var _compact: bool = true
var _hud_toggle_btn: Button
var _info_box: VBoxContainer
var _bar_holder: Panel
var _tool_row: HBoxContainer
var _last_prog: ProgressionManager
var _is_far: bool = false
var _muted: bool = false
var _last_capture: Array = []
var _last_compass: Array = []
var _last_fuel: Array = [70.0, 100.0, false]


func _ready() -> void:
	_build_ui()
	show_title_screen(false, 0, 25)


func bind_minimap(universe_mgr: UniverseManager, astronaut_ref: Node3D, cam_rig: Node3D) -> void:
	if _minimap:
		_minimap.setup(universe_mgr, astronaut_ref, cam_rig)


func set_map_rivals(source: Callable) -> void:
	if _minimap:
		_minimap.rival_source = source


func set_map_waypoint(cid: int) -> void:
	if _minimap:
		_minimap.waypoint_cid = cid


func _process(delta: float) -> void:
	if _jet_btn and _jet_wanted and not _jet_need_fuel and not _jet_armed_now:
		# Awake: a gentle throb so the eye goes to it.
		_jet_pulse_t += delta
		_jet_btn.pivot_offset = _jet_btn.size * 0.5
		_jet_btn.scale = Vector2.ONE * (1.0 + 0.06 * (0.5 + 0.5 * sin(_jet_pulse_t * 5.5)))
	elif _jet_btn and _jet_btn.scale != Vector2.ONE:
		_jet_btn.scale = Vector2.ONE
	if _callout_timer > 0.0:
		_callout_timer -= delta
		if _callout_label:
			var a := clampf(_callout_timer / 0.45, 0.0, 1.0)
			_callout_label.modulate.a = a
			_callout_label.position.y -= delta * 15.0


func show_title_screen(has_save: bool, captured_count: int, total_clusters: int) -> void:
	_title_overlay.visible = true
	how_to.close()
	_pause_overlay.visible = false
	_gameplay_hud.visible = false
	_danger.clear()
	_upgrade_overlay.visible = false
	_set_map_expanded(false)
	_continue_card.visible = has_save
	if has_save:
		_captured_shown = Vector2i(captured_count, total_clusters)
		_refresh_continue_line()
		_continue_ring.value = float(captured_count) / maxf(1.0, float(total_clusters))
		_continue_ring.queue_redraw()
	_disarm_new_universe()
	_refresh_achievement_count()


## A new universe replaces the saved one, so with a save it takes two taps.
func _on_new_universe_tapped() -> void:
	if not _continue_card.visible or GameClock.msec() - _new_armed_ms < TAP_AGAIN_MS:
		_disarm_new_universe()
		new_universe_pressed.emit()
		return
	_new_armed_ms = GameClock.msec()
	_new_title.text = I18n.k("TAP AGAIN")
	_new_sub.text = I18n.k("YOUR UNIVERSE WILL BE REPLACED")
	for l in [_new_title, _new_sub]:
		l.add_theme_color_override("font_color", Color(1.0, 0.7, 0.45)) # as every other warning
	var armed := _new_armed_ms
	get_tree().create_timer(TAP_AGAIN_MS / 1000.0).timeout.connect(func() -> void:
		if _new_armed_ms == armed:
			_disarm_new_universe())


func _disarm_new_universe() -> void:
	_new_armed_ms = -100000
	_new_title.text = I18n.k("NEW UNIVERSE") if _continue_card.visible else I18n.k("EXPLORE THE UNIVERSE")
	_new_sub.text = I18n.k("SOLO  •  WORKS OFFLINE")
	# One gold button on the screen: CONTINUE, or the solo universe when there is no save.
	_style_title_tile(_new_btn, not _continue_card.visible)


func _refresh_continue_line() -> void:
	_continue_sub.text = I18n.t("%d/%d CLUSTERS CAPTURED") % [_captured_shown.x, _captured_shown.y]


func show_gameplay_hud() -> void:
	_title_overlay.visible = false
	_upgrade_overlay.visible = false
	_gameplay_hud.visible = true
	_lights.clear()
	_danger.clear()
	_callout_label.modulate.a = 0.0
	_offscreen_btn.visible = false
	_rescue_btn.visible = false
	if _beacon_pointer:
		_beacon_pointer.visible = false
	if _waypoint_pointer:
		_waypoint_pointer.visible = false
	_set_map_expanded(false)


func close_overlays() -> void:
	power_panel.visible = false
	_set_map_expanded(false)
	_upgrade_overlay.visible = false


func update_universe_stats(cluster_name: String, biome_label: String, captured_clusters: int, total_clusters: int, claimed_planets: int, total_planets: int, world_pos: Vector3) -> void:
	if _cluster_label:
		_cluster_label.text = cluster_name.to_upper()
	if _biome_label:
		_biome_label.text = biome_label.to_upper()
	if _progress_label:
		_progress_label.text = I18n.t("★ %d/%d CLUSTERS  •  %d/%d PLANETS") % [captured_clusters, total_clusters, claimed_planets, total_planets]
	if _coords_label:
		var wp := UniverseManager.wrap_pos(world_pos)
		_coords_label.text = I18n.t("COORDS (%d, %d)") % [int(wp.x), int(wp.y)]


## The current cluster's capture progress, under the compass line.
func update_capture(progress: Dictionary, in_void: bool) -> void:
	if _capture_label == null:
		return
	_last_capture = [progress, in_void]
	if in_void or progress.is_empty():
		_capture_label.visible = false
		return
	_capture_label.visible = true
	if bool(progress["captured"]):
		_capture_label.text = I18n.k("★ CLUSTER CAPTURED")
		_capture_label.add_theme_color_override("font_color", Factions.color_of(Factions.me))
		return
	var need := int(progress["needed"])
	var total := int(progress["total"])
	var planets_txt := "%d/%d" % [int(progress["owned"]), total]
	if need < total:
		planets_txt += " " + I18n.t("(%d NEEDED)") % need
	if _compact:
		_capture_label.text = _compact_capture(progress, need, total)
		var owner_col := Factions.color_of(int(progress["owner"])).lerp(Color.WHITE, 0.2) if progress.has("owner_name") else Color(0.81, 0.90, 0.95, 0.9)
		_capture_label.add_theme_color_override("font_color", owner_col)
		return
	if progress.has("owner_name"):
		# Someone else's: what it takes to make it yours (their defenses fire at you here).
		_capture_label.text = I18n.t("%s'S — TAKE IT: PLANETS %s") % [str(progress["owner_name"]), planets_txt] + "  •  " + _beacon_state(progress)
		_capture_label.add_theme_color_override("font_color", Factions.color_of(int(progress["owner"])).lerp(Color.WHITE, 0.2))
		return
	if bool(progress.get("needs_beacon", true)):
		_capture_label.text = I18n.t("CAPTURE: PLANETS %s") % planets_txt + "  •  " + _beacon_state(progress)
	else:
		_capture_label.text = I18n.t("CAPTURE: PLANETS %s") % planets_txt
	_capture_label.add_theme_color_override("font_color", Color(0.81, 0.90, 0.95, 0.9))


func _beacon_state(progress: Dictionary) -> String:
	return I18n.t("BEACON LIT") if bool(progress["beacon"]) else I18n.t("BEACON DARK")


func update_compass(beacon_info: Dictionary, neighbor_info: Dictionary, in_void: bool) -> void:
	if _compass_label == null:
		return
	_last_compass = [beacon_info, neighbor_info, in_void]
	if not in_void and bool(beacon_info.get("valid", false)):
		var b_delta := beacon_info["delta"] as Vector3
		var b_dist := int(roundf(float(beacon_info["dist"])))
		_compass_label.text = (I18n.t("★ BEACON %s %dm") if _compact else I18n.t("★ BEACON %s %dm — TOUCH OR CIRCLE IT")) % [_dir_to_arrow(b_delta), b_dist]
		_compass_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.44))
		_compass_label.visible = true
		return

	var c: Dictionary = neighbor_info.get("cluster", {})
	if c.is_empty():
		_compass_label.visible = false
		return
	var delta := neighbor_info["delta"] as Vector3
	var dist := int(roundf(float(neighbor_info["edge_dist"])))
	var arrow := _dir_to_arrow(delta)
	_compass_label.text = I18n.t("%s NEAREST: %s %dm") % [arrow, str(c["name"]).to_upper(), dist]
	_compass_label.add_theme_color_override("font_color", Color(0.35, 0.96, 1.0) if in_void else Color(0.76, 0.88, 1.0, 0.85))
	_compass_label.visible = true


func update_progression(prog: ProgressionManager) -> void:
	if prog == null:
		return
	_last_prog = prog
	var can_buy := prog.can_afford_any_upgrade()
	var banked := prog.relics
	var carried := prog.carried_relics.size()
	if _lights: # those still flying, and those about to turn from carried to banked
		banked = maxi(0, banked - _lights.relics_on_the_way(false) - _lights.relics_to_fill())
		carried = maxi(0, carried - _lights.relics_on_the_way(true)) + _lights.relics_to_fill()
		_lights.set_carried(carried)
	if _upgrades_btn:
		if _compact:
			_upgrades_btn.text = "✦ %d" % banked if carried == 0 else "✦ %d  ✧ %d" % [banked, carried]
		elif carried == 0:
			_upgrades_btn.text = I18n.t("✦ %d  SHIP") % banked
		else:
			_upgrades_btn.text = I18n.t("✦ %d (+%d CARRIED)  SHIP") % [banked, carried]
		if can_buy:
			_style_pill_button(_upgrades_btn, Color(1.0, 0.52, 0.9), Color(0.28, 0.1, 0.24, 0.92), 2)
		else:
			_style_pill_button(_upgrades_btn, Color(0.64, 0.83, 0.95, 0.7), Color(0.10, 0.16, 0.20, 0.78), 1)
	if _upgrade_relics_label:
		_upgrade_relics_label.text = I18n.t("STAR RELICS AVAILABLE:  ✦ %d") % prog.relics
		_upgrade_carried_label.visible = not prog.carried_relics.is_empty()
		power_panel.set_purse(prog.relics, prog.carried_relics.size())
		_upgrade_carried_label.text = I18n.t("On board:  ✧ %d.  Take them to a lit beacon to use them for upgrades.") % prog.carried_relics.size()

	for key in _upgrade_rows.keys():
		var row: Dictionary = _upgrade_rows[key]
		var lvl := prog.get_upgrade_level(str(key))
		var cost := prog.get_upgrade_cost(str(key))
		var pips := ""
		for i in range(ProgressionManager.MAX_LEVEL):
			pips += "■ " if i < lvl else "□ "
		(row["pips"] as Label).text = pips.strip_edges()
		var btn := row["btn"] as Button
		if cost < 0:
			btn.text = I18n.k("MAXED")
			btn.disabled = true
			_style_pill_button(btn, Color(0.45, 0.85, 0.65), Color(0.08, 0.2, 0.16, 0.85), 1)
		else:
			btn.text = I18n.t("UPGRADE  (✦ %d)") % cost
			btn.disabled = prog.relics < cost
			if prog.relics >= cost:
				_style_pill_button(btn, Color(1.0, 0.82, 0.36), Color(0.26, 0.18, 0.06, 0.94), 2)
			else:
				_style_pill_button(btn, Color(0.45, 0.57, 0.64, 0.55), Color(0.07, 0.13, 0.16, 0.75), 1)


## What a jump costs now: the fuel bar is marked into jumps.
func set_jet_cost(cost: float) -> void:
	if not is_equal_approx(cost, _jet_cost):
		_jet_cost = cost
		_fuel_marks.queue_redraw()


func _draw_fuel_marks() -> void:
	var w := _fuel_marks.size.x
	for i in range(1, int(ceilf(_fuel_bar.max_value / _jet_cost))):
		var x := w * i * _jet_cost / _fuel_bar.max_value
		if _fuel_marks.is_layout_rtl():
			x = w - x
		_fuel_marks.draw_line(Vector2(x, 0), Vector2(x, _fuel_marks.size.y), Color(0.01, 0.04, 0.07, 0.95), 4.0)
		_fuel_marks.draw_line(Vector2(x, 0), Vector2(x, _fuel_marks.size.y), Color(1, 1, 1, 0.9), 1.5)


func update_fuel(current: float, maximum: float, jet_active_or_armed: bool) -> void:
	_last_fuel = [current, maximum, jet_active_or_armed]
	var pct := int(roundf((current / maxf(maximum, 1.0)) * 100.0))
	if _fuel_bar:
		if _fuel_bar.max_value != maximum:
			_fuel_bar.max_value = maximum
			_fuel_marks.queue_redraw()
		_show_fuel()
	if _fuel_title_label:
		if jet_active_or_armed:
			_fuel_title_label.text = I18n.t("» JET ARMED %d/%d — SWIPE THE WAY YOU WANT TO GO") % [int(current), int(maximum)]
		else:
			_fuel_title_label.text = I18n.t("JET FUEL  %d/%d   •   PATHS & LOOPS ARE FREE") % [int(current), int(maximum)]
	if _fuel_bar_fill:
		if current < _jet_cost: # not enough for a jump
			_fuel_bar_fill.bg_color = Color(1.0, 0.36, 0.32, 0.95)
		elif jet_active_or_armed:
			_fuel_bar_fill.bg_color = Color(0.42, 1.0, 1.0, 0.98)
		else:
			_fuel_bar_fill.bg_color = Color(0.18, 0.88, 1.0, 0.95)

	if _jet_btn:
		var lbl := I18n.t("» JET ARMED") if jet_active_or_armed else I18n.t("⚡ JET")
		if _compact:
			_jet_btn.text = "%s %d%%" % ["»" if jet_active_or_armed else "⚡", pct]
		else:
			_jet_btn.text = I18n.t("%s\nFUEL %d%%") % [lbl, pct]
		if current < _jet_cost:
			_style_tool_button(_jet_btn, Color(0.55, 0.38, 0.42), false)
		else:
			# Awake (the jet is the way on) it is drawn as selected, so it stands out.
			_style_tool_button(_jet_btn, Color(0.22, 0.96, 1.0), jet_active_or_armed or _jet_wanted)


## The bar waits for the lights that are still on their way to it.
func _show_fuel() -> void:
	_fuel_bar.value = maxf(0.0, float(_last_fuel[0]) - (_lights.on_the_way(_fuel_bar) if _lights else 0.0))


## Fuel was collected at a place in the world: lights carry it to the bar. gained: what fitted in.
func collect_fuel(world_pos: Vector3, gained: float, color: Color, lights: int) -> void:
	_lights.fuel(_on_screen(world_pos), gained, color, lights)
	_show_fuel()


func _show_hull() -> void:
	_hull_bar.value = maxf(0.0, _last_hull - (_lights.on_the_way(_hull_bar) if _lights else 0.0))


## The hull was mended at once, by a beacon: green lights show from where.
func collect_hull(world_pos: Vector3, gained: float) -> void:
	_lights.hull(_on_screen(world_pos), gained, Color(0.45, 1.0, 0.62), clampi(ceili(gained / 8.0), 2, 8))
	_show_hull()


## A planet fills a bar little by little: called every frame.
func bar_filling(hull: bool) -> void:
	_lights.shimmer(hull)


## The void or a hot planet wears the hull away: called every frame.
func hull_draining() -> void:
	_lights.drain()


## The ship is not there to guide anywhere for a moment.
func hide_guides() -> void:
	_beacon_pointer.visible = false
	_waypoint_pointer.visible = false
	_offscreen_btn.visible = false
	_rescue_btn.visible = false
	_compass_label.visible = false
	set_hop_hint_visible(false)
	set_jet_state(false, false, false, false, Vector2.ZERO, Vector2.ZERO)


## Where a broken hull takes the ship back to, for the house on the map.
func set_map_home(pos: Vector3) -> void:
	_minimap.home_pos = pos


## The trip back is too long to fly past: the map opens and draws it.
## Returns how many pixels a metre takes on it.
func show_trip(from: Vector3, way: Vector3) -> float:
	_trip_corner = _minimap.get_global_rect()
	_trip_corner_px = _minimap.px_per_m()
	_trip_ship = from
	_trip_home = from + way
	_set_map_expanded(true)
	_map_title_label.visible = false
	_map_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE # a tap skips instead of closing
	_minimap.start_trip(from, way)
	_trip_panel = _minimap.get_global_rect()
	_trip_px = _minimap.px_per_m()
	return _trip_px


## t: along the line. open: the map growing out of its corner. dive: zooming in on the beacon,
## until at `ratio` times its size it is drawn exactly as the world behind it, and melts away.
## beacon: where the world shows that beacon on the screen.
func move_trip(t: float, open: float, dive: float, ratio: float, beacon: Vector2) -> void:
	if not _minimap.is_on_trip():
		return
	_minimap.move_trip(t)
	var middle := _trip_ship.lerp(_trip_home, 0.5)
	_map_backdrop.color.a = 0.96 * open * (1.0 - smoothstep(0.45, 0.8, dive))
	_minimap.modulate.a = 1.0 - smoothstep(0.6, 0.88, dive)
	if dive <= 0.0:
		var rect := Rect2(_trip_corner.position.lerp(_trip_panel.position, open), _trip_corner.size.lerp(_trip_panel.size, open))
		_minimap.place_trip(rect, lerpf(_trip_corner_px, _trip_px, open), _trip_ship.lerp(middle, open), rect.get_center(), 0.0)
		return
	var px := _trip_px * pow(ratio, dive)
	var screen := get_viewport().get_visible_rect().size
	var way := (_trip_home - middle) * _trip_px
	var from := _trip_panel.get_center() + Vector2(way.x, -way.y) # where the map showed the beacon
	var k := smoothstep(0.0, 0.6, dive)
	# As big as the universe is at this zoom, up to the whole screen.
	var side := _trip_panel.size.x * px / _trip_px
	var half := Vector2(minf(side, screen.x), minf(side, screen.y)) * 0.5
	var centre := _trip_panel.get_center().lerp(screen * 0.5, k)
	_minimap.place_trip(Rect2(centre - half, half * 2.0), px, _trip_home, from.lerp(beacon, k), dive)


func end_trip() -> void:
	if _minimap.is_on_trip(): # the small map comes back softly
		_minimap.modulate.a = 0.0
		var tw := create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_property(_minimap, "modulate:a", 1.0, 0.35)
	_map_backdrop.color.a = 0.88
	_map_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_minimap.end_trip()
	_set_map_expanded(false)


## A relic flies to its counter; carried: not banked yet.
func collect_relic(world_pos: Vector3, carried: bool) -> void:
	_lights.relic(_on_screen(world_pos), carried)


func bank_relics(count: int) -> void:
	_lights.bank(count)


func lose_relics(count: int) -> void:
	_lights.lose(count)


func screen_of(world_pos: Vector3) -> Vector2:
	return _on_screen(world_pos)


func _on_screen(world_pos: Vector3) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	return cam.unproject_position(world_pos) if cam else _lights.size * 0.5


## wanted: the jet is the way on now. need_fuel: but there is too little fuel. coach: show
## the two steps too. ship / dir: the ship on screen and the way to the next cluster.
func set_jet_state(wanted: bool, need_fuel: bool, coach: bool, armed: bool, ship: Vector2, dir: Vector2) -> void:
	if _jet_btn == null:
		return
	var changed := wanted != _jet_wanted or need_fuel != _jet_need_fuel
	_jet_wanted = wanted
	_jet_need_fuel = need_fuel
	_jet_armed_now = armed
	if changed:
		_jet_badge.visible = wanted
		if need_fuel:
			_jet_badge_label.text = I18n.t("NEED FUEL")
			_jet_badge_box.bg_color = Color(1.0, 0.42, 0.36)
			_jet_badge_label.add_theme_color_override("font_color", Color(0.2, 0.03, 0.02))
		else:
			_jet_badge_label.text = I18n.t("GO!")
			_jet_badge_box.bg_color = Color(0.95, 0.76, 0.31)
			_jet_badge_label.add_theme_color_override("font_color", Color(0.16, 0.10, 0.0))
		if not wanted:
			_jet_btn.scale = Vector2.ONE
		update_fuel(float(_last_fuel[0]), float(_last_fuel[1]), bool(_last_fuel[2]))
	if _jet_badge.visible:
		var bs := _jet_badge.get_combined_minimum_size()
		_jet_badge.size = bs
		_jet_badge.position = Vector2(_jet_btn.size.x - bs.x * 0.3, -bs.y * 0.45)
	var rect := _jet_btn.get_global_rect()
	rect.position -= _jet_coach.get_global_rect().position
	_jet_coach.update_state(wanted and not need_fuel, coach, armed, ship - _jet_coach.get_global_rect().position, dir, rect)


func update_hull(current: float, maximum: float) -> void:
	if _hull_bar == null:
		return
	_hull_bar.max_value = maximum
	if hull_gone:
		current = 0.0
	_last_hull = current
	_show_hull()
	var ratio := current / maxf(maximum, 1.0)
	_danger.set_hull(1.0 if hull_gone else ratio) # broken: the glass clears
	if ratio < 0.3:
		_hull_bar_fill.bg_color = Color(1.0, 0.32, 0.3, 0.98)
	elif ratio < 0.6:
		_hull_bar_fill.bg_color = Color(1.0, 0.78, 0.32, 0.96)
	else:
		_hull_bar_fill.bg_color = Color(0.45, 1.0, 0.62, 0.95)
	var t := I18n.t("HULL %d/%d") % [int(ceilf(current)), int(maximum)]
	if t != _last_hull_text:
		_last_hull_text = t
		_hull_label.text = t


func update_zoom_mode(is_far: bool) -> void:
	if _follow_btn == null:
		return
	_is_far = is_far
	if is_far:
		_follow_btn.text = "⊕" if _compact else I18n.t("⊕ ZOOM IN")
		_style_pill_button(_follow_btn, Color(1.0, 0.82, 0.36), Color(0.24, 0.17, 0.06, 0.92), 2)
	else:
		_follow_btn.text = "⊖" if _compact else I18n.t("⊖ ZOOM OUT")
		_style_pill_button(_follow_btn, Color(0.52, 0.77, 0.92, 0.55), Color(0.08, 0.14, 0.18, 0.68), 1)


func is_compact() -> bool:
	return _compact


## Switches between the compact HUD and the full one; save=true keeps the choice.
func set_compact(on: bool, save: bool) -> void:
	_compact = on
	if save:
		var cfg := ConfigFile.new()
		cfg.load(HUD_CFG)
		cfg.set_value("hud", "compact", on)
		cfg.save(HUD_CFG)
	if _hud_toggle_btn == null:
		return
	_hud_toggle_btn.text = I18n.k("▾ MORE") if on else I18n.k("▴ LESS")
	for l in [_cluster_label, _biome_label, _progress_label]:
		(l as Label).visible = not on
	_compass_label.add_theme_font_size_override("font_size", font_px(16 if on else 19))
	_capture_label.add_theme_font_size_override("font_size", font_px(15 if on else 18))
	_info_box.position = Vector2(166 if on else 208, 12 if on else 16)

	# Minimap: a little smaller (the expanded star map is unchanged).
	if not _map_expanded:
		_minimap.offset_right = 18 + (136 if on else 176)
		_minimap.offset_bottom = 16 + (136 if on else 176)

	var btn_h := 50.0 if on else 60.0
	_upgrades_btn.custom_minimum_size = Vector2(84 if on else 150, btn_h)
	_follow_btn.custom_minimum_size = Vector2(60 if on else 190, btn_h)
	_mute_btn.custom_minimum_size = Vector2(60 if on else 120, btn_h)
	if _pause_btn:
		_pause_btn.custom_minimum_size = Vector2(btn_h, btn_h)
		_trophy_btn.custom_minimum_size = Vector2(60 if on else 64, btn_h)
	for b in [_upgrades_btn, _follow_btn, _mute_btn]:
		(b as Button).add_theme_font_size_override("font_size", font_px(16 if on else 18))
		(b as Button).reset_size()

	# Fuel panel: two thin bars, or the bars with their words.
	_bar_holder.offset_left = -200 if on else -300
	_bar_holder.offset_right = 200 if on else 300
	_bar_holder.offset_top = -52 if on else -124
	_bar_holder.offset_bottom = -16 if on else -20
	_fuel_title_label.visible = not on
	_hull_label.visible = not on
	_fuel_bar.offset_top = 8 if on else 40
	_fuel_bar.offset_bottom = 20 if on else 58
	_hull_bar.offset_left = 14 if on else 196
	_hull_bar.offset_top = 24 if on else 72
	_hull_bar.offset_bottom = 30 if on else 88

	_jet_btn.custom_minimum_size = Vector2(150, 64) if on else Vector2(196, 100)
	_jet_btn.add_theme_font_size_override("font_size", font_px(18 if on else 21))
	_tool_row.offset_top = -86 if on else -124
	_hop_hint.offset_top = -104 if on else -170
	_hop_hint.offset_bottom = -66 if on else -132
	_rescue_btn.offset_top = -170 if on else -250
	_rescue_btn.offset_bottom = -100 if on else -180
	_callout_label.offset_top = 170 if on else 236
	_callout_label.offset_bottom = 264 if on else 330

	# Texts that have a short form.
	update_fuel(float(_last_fuel[0]), float(_last_fuel[1]), bool(_last_fuel[2]))
	update_zoom_mode(_is_far)
	set_muted_label(_muted)
	if _last_prog:
		update_progression(_last_prog)
	if not _last_capture.is_empty():
		update_capture(_last_capture[0], _last_capture[1])
	if not _last_compass.is_empty():
		update_compass(_last_compass[0], _last_compass[1], _last_compass[2])
	if match_hud:
		match_hud.set_compact(on)


## The capture line, short: "● 2/43 · 26 TO GO · BEACON DARK".
func _compact_capture(progress: Dictionary, need: int, total: int) -> String:
	var owned := int(progress["owned"])
	var parts: PackedStringArray = ["● %d/%d" % [owned, total]]
	if need < total and owned < need:
		parts.append(I18n.t("%d TO GO") % (need - owned))
	if bool(progress.get("needs_beacon", true)) or progress.has("owner_name"):
		parts.append(_beacon_state(progress))
	var txt := " · ".join(parts)
	return ("%s'S: " % str(progress["owner_name"]) + txt) if progress.has("owner_name") else txt


func set_stranded_visible(is_stranded: bool) -> void:
	if _rescue_btn:
		_rescue_btn.visible = is_stranded


func update_offscreen_astronaut(cam: Camera3D, astronaut_pos: Vector3) -> void:
	if _offscreen_btn == null or cam == null or not _gameplay_hud.visible or _map_expanded or _upgrade_overlay.visible:
		if _offscreen_btn:
			_offscreen_btn.visible = false
		return
	var vp_size := get_viewport().get_visible_rect().size
	var is_behind := cam.is_position_behind(astronaut_pos)
	var screen_pt := cam.unproject_position(astronaut_pos)

	var margin_x := 28.0
	var margin_y := 28.0
	var in_view := (not is_behind) \
		and screen_pt.x >= margin_x and screen_pt.x <= vp_size.x - margin_x \
		and screen_pt.y >= margin_y and screen_pt.y <= vp_size.y - margin_y

	if in_view:
		_offscreen_btn.visible = false
		return

	if is_behind:
		screen_pt = vp_size - screen_pt

	var center := vp_size * 0.5
	var dir := (screen_pt - center)
	dir = Vector2.LEFT if dir.length_squared() < 1.0 else dir.normalized()

	var room := SafeArea.extra(HUD_GAP)
	var half_w := vp_size.x * 0.5 - 88.0 - room
	var half_h := vp_size.y * 0.5 - 165.0
	var tx := half_w / maxf(absf(dir.x), 0.001)
	var ty := half_h / maxf(absf(dir.y), 0.001)
	var edge_pt := center + dir * minf(tx, ty)

	var dist_m := int(roundf(Vector2(cam.global_position.x - astronaut_pos.x, cam.global_position.y - astronaut_pos.y).length()))
	var arrow := _dir_to_arrow(Vector3(dir.x, -dir.y, 0.0))
	_offscreen_btn.text = "%s  ✦ %dm" % [arrow, dist_m]
	_offscreen_btn.position = edge_pt - _offscreen_btn.size * 0.5 - Vector2(room, 0.0) # the HUD starts at room
	_offscreen_btn.visible = true


## urgent: the planets are already enough, only the beacon is missing. repair: the hull is low
## and that beacon mends it.
func update_beacon_pointer(cam: Camera3D, beacon_pos: Vector3, dist_m: float, show: bool, urgent: bool, delta: float, repair: bool = false) -> void:
	if _beacon_pointer == null:
		return
	_pointer_t += delta * (7.0 if repair else (5.0 if urgent else 2.5))
	var arrow := _edge_arrow(cam, beacon_pos, show)
	if arrow.is_empty():
		_beacon_pointer.visible = false
		return
	var txt := I18n.t("%s ★ AWAKEN THE BEACON  %dm") if urgent else I18n.t("%s ★ BEACON  %dm")
	if repair:
		txt = I18n.t("%s ★ REPAIR YOUR HULL  %dm")
	_beacon_pointer.text = txt % [arrow, int(dist_m)]
	var col := MinimapWidget.HOME_COL if repair else Color(1.0, 0.84, 0.36)
	_beacon_pointer_box.border_color = col
	_beacon_pointer.add_theme_color_override("font_color", col.lerp(Color.WHITE, 0.3))
	_beacon_pointer.modulate.a = 0.75 + 0.25 * sin(_pointer_t)
	var sc := 1.0 + (0.12 * (0.5 + 0.5 * sin(_pointer_t)) if urgent or repair else 0.0)
	_place_edge_label(_beacon_pointer, cam, beacon_pos, 150.0, sc)


## The waypoint set on the star map: a pill at the screen edge towards it.
func update_waypoint_pointer(cam: Camera3D, target_pos: Vector3, dist_m: float, name_txt: String, show: bool) -> void:
	if _waypoint_pointer == null:
		return
	var arrow := _edge_arrow(cam, target_pos, show)
	if arrow.is_empty():
		_waypoint_pointer.visible = false
		return
	_waypoint_pointer.text = "%s ● %s  %dm" % [arrow, name_txt, int(dist_m)]
	_waypoint_pointer.modulate.a = 0.82 + 0.18 * sin(_pointer_t * 0.8)
	_place_edge_label(_waypoint_pointer, cam, target_pos, 205.0, 1.0)


## "" when the pointer should hide (not wanted, overlay open, or the target is on screen);
## otherwise the arrow for its direction.
func _edge_arrow(cam: Camera3D, pos: Vector3, show: bool) -> String:
	if not show or cam == null or not _gameplay_hud.visible or _map_expanded or _upgrade_overlay.visible:
		return ""
	var vp_size := get_viewport().get_visible_rect().size
	var behind := cam.is_position_behind(pos)
	var pt := cam.unproject_position(pos)
	var m := 40.0
	if not behind and pt.x > m and pt.x < vp_size.x - m and pt.y > m and pt.y < vp_size.y - m:
		return ""
	var dir := _edge_dir(cam, pos)
	return _dir_to_arrow(Vector3(dir.x, -dir.y, 0.0))


func _edge_dir(cam: Camera3D, pos: Vector3) -> Vector2:
	var vp_size := get_viewport().get_visible_rect().size
	var pt := cam.unproject_position(pos)
	if cam.is_position_behind(pos):
		pt = vp_size - pt
	var dir := pt - vp_size * 0.5
	return Vector2.UP if dir.length_squared() < 1.0 else dir.normalized()


## Puts the pill where the ray from the screen centre towards pos leaves a band that keeps
## clear of the top panels and bottom buttons; inset grows for the second pill so the two
## do not sit on each other.
func _place_edge_label(lbl: Label, cam: Camera3D, pos: Vector3, inset: float, sc: float) -> void:
	var vp_size := get_viewport().get_visible_rect().size
	var extra := inset - 150.0
	# Top: the info column (left, ends near y 215; compact: the minimap, near 156) and buttons (right). Bottom: the fuel panel
	# and JET button with the hop hint above them. The band's edge is the pill's centre, so it keeps
	# half a pill clear.
	var top := 190.0 if _compact else 262.0
	var bottom := 130.0 if _compact else 200.0
	var room := SafeArea.extra(HUD_GAP)
	var side := inset + room
	var band := Rect2(Vector2(side, top + extra), Vector2(vp_size.x - side * 2.0, vp_size.y - top - bottom - extra * 2.0))
	var center := band.get_center()
	var dir := _edge_dir(cam, pos)
	var half := band.size * 0.5
	var edge := center + dir * minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
	lbl.reset_size()
	lbl.pivot_offset = lbl.size * 0.5
	lbl.scale = Vector2(sc, sc)
	# A long text keeps inside the screen: its middle moves in, as little as needed.
	var reach := lbl.size.x * 0.5 * sc + 14.0 + room
	edge.x = clampf(edge.x, minf(reach, vp_size.x * 0.5), maxf(vp_size.x - reach, vp_size.x * 0.5))
	lbl.position = edge - lbl.size * 0.5 - Vector2(room, 0.0) # the HUD starts at room
	lbl.visible = true


func show_callout(text: String, color: Color, duration: float = 1.5) -> void:
	if _callout_label == null:
		return
	_callout_label.text = text
	_callout_label.add_theme_color_override("font_color", color)
	var sides := _sides_for(_text_width(_callout_label))
	_callout_label.offset_left = sides.x
	_callout_label.offset_right = -sides.y
	_callout_label.position.y = 236.0
	_callout_label.modulate.a = 1.0
	_callout_timer = duration


func _text_width(l: Label) -> float:
	return l.get_theme_font("font").get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x


## Room to keep at the left and right of a message this wide: in the middle of the screen if it
## fits beside a match's score list there, else in the middle of what the list leaves free.
func _sides_for(width: float) -> Vector2:
	var all := get_viewport().get_visible_rect().size.x
	var list := match_hud.score_list_width() if match_hud else 0.0
	if list <= 0.0 or (all + width) * 0.5 <= all - list - 16.0:
		return Vector2(40.0, 40.0)
	return Vector2(40.0 + SafeArea.side, list + 16.0)


## A big two-line title that pops in, holds, then fades (cluster captures). raised: higher up,
## when the middle of the screen is what there is to see.
func show_banner(title: String, subtitle: String, color: Color, hold: float = 2.2, raised: bool = false) -> void:
	_banner.offset_top = -290 if raised else -170
	_banner.offset_bottom = -150 if raised else -30
	_banner_title.text = title
	_banner_title.add_theme_color_override("font_color", color)
	_banner_sub.text = subtitle
	_banner_sub.add_theme_color_override("font_color", color.lerp(Color.WHITE, 0.55))
	if _banner_tween:
		_banner_tween.kill()
	var sides := _sides_for(maxf(_text_width(_banner_title), _text_width(_banner_sub)))
	var half := get_viewport().get_visible_rect().size.x * 0.5
	_banner.offset_left = maxf(-560.0, sides.x - half) if sides.y <= 40.0 else sides.x - half
	_banner.offset_right = minf(560.0, half - sides.y)
	_banner.pivot_offset.x = (_banner.offset_right - _banner.offset_left) * 0.5
	_banner.scale = Vector2(0.35, 0.35)
	_banner.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.set_ignore_time_scale(true) # the world slows when a hull breaks
	_banner_tween.set_parallel(true)
	_banner_tween.tween_property(_banner, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_property(_banner, "modulate:a", 1.0, 0.25)
	_banner_tween.chain().tween_interval(hold)
	_banner_tween.chain().tween_property(_banner, "modulate:a", 0.0, 0.6)


func set_hop_hint_visible(show: bool) -> void:
	if _hop_hint:
		_hop_hint.visible = show


func set_muted_label(muted: bool) -> void:
	_muted = muted
	if _mute_btn:
		if _compact:
			_mute_btn.text = I18n.t("♪ OFF") if muted else "♪"
		else:
			_mute_btn.text = I18n.t("SFX OFF") if muted else I18n.t("SFX ON")
	_show_volumes()


func _dir_to_arrow(v: Vector3) -> String:
	var a := atan2(v.y, v.x)
	var oct := int(roundf(a / (PI * 0.25)))
	match oct:
		0: return "→"
		1: return "↗"
		2: return "↑"
		3: return "↖"
		-1: return "↘"
		-2: return "↓"
		-3: return "↙"
		_: return "←"


func _set_map_expanded(expanded: bool) -> void:
	_map_expanded = expanded
	if _minimap == null:
		return
	if expanded and _upgrade_overlay:
		_upgrade_overlay.visible = false
	if expanded and not _minimap.is_expanded:
		_minimap.reset_view()
		_map_opened_ms = GameClock.msec()
		_backdrop_down = false
	_minimap.is_expanded = expanded
	_minimap.picking = false
	_map_title_label.text = I18n.k("STAR MAP — DRAG, PINCH TO ZOOM  •  TAP A CLUSTER: WAYPOINT\nGOLD ●: WARP (FROM AN AWAKENED CLUSTER)  •  TAP OUTSIDE TO CLOSE")
	_map_backdrop.visible = expanded
	_map_title_label.visible = expanded
	if expanded:
		_map_backdrop.move_to_front()
		_map_title_label.move_to_front()
		_minimap.move_to_front()
		_minimap.set_anchors_preset(Control.PRESET_CENTER)
		_minimap.offset_left = -272
		_minimap.offset_right = 272
		_minimap.offset_top = -256
		_minimap.offset_bottom = 288
	else:
		_minimap.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_minimap.offset_left = 18
		_minimap.offset_top = 16
		_minimap.offset_right = 18 + (136 if _compact else 176)
		_minimap.offset_bottom = 16 + (136 if _compact else 176)


func set_map_alerts(alerts: Dictionary) -> void:
	_minimap.alerts = alerts


## The star map, to say where a map jump goes.
func pick_cluster() -> void:
	_set_map_expanded(true)
	_minimap.picking = true
	_map_title_label.text = I18n.k("TAP THE CLUSTER TO JUMP TO\nTAP OUTSIDE TO CANCEL")


func set_powers(on: bool) -> void:
	_powers_on = on
	power_panel.visible = false


func _on_relic_counter() -> void:
	if not _powers_on:
		_toggle_upgrade_drawer()
	elif power_panel.visible:
		power_panel.visible = false
	else:
		_set_map_expanded(false)
		power_panel.open()


func _toggle_upgrade_drawer() -> void:
	if _upgrade_overlay == null:
		return
	var next_vis := not _upgrade_overlay.visible
	if next_vis:
		_set_map_expanded(false)
	_upgrade_overlay.visible = next_vis
	if next_vis:
		_upgrade_overlay.move_to_front()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A dark outline on all text, so it reads over bright planets and rings.
	var hud_theme := Theme.new()
	hud_theme.default_font_size = font_px(16) # text with no size of its own
	for cls in ["Label", "Button"]:
		hud_theme.set_constant("outline_size", cls, 6)
		hud_theme.set_color("font_outline_color", cls, Color(0.01, 0.03, 0.05, 0.9))
	root.theme = hud_theme
	add_child(root)
	var safe := SafeArea.new()
	safe.process_mode = Node.PROCESS_MODE_ALWAYS # menus are up while the game is paused
	add_child(safe)

	# Under the texts and buttons, over the whole screen (the HUD itself keeps clear of a notch).
	_danger = DangerGlass.new()
	hull_break = HullBreak.new()
	root.add_child(hull_break)
	root.add_child(_danger)

	_gameplay_hud = Control.new()
	_gameplay_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gameplay_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_gameplay_hud)
	SafeArea.hold(_gameplay_hud, SafeArea.Edge.BOTH, HUD_GAP)

	# Expanded Star Map dim backdrop
	_map_backdrop = ColorRect.new()
	_map_backdrop.color = Color(0.02, 0.05, 0.07, 0.88)
	_map_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Wider than the HUD it sits in, so it dims the whole screen beside a notch too.
	_map_backdrop.offset_left = -240
	_map_backdrop.offset_right = 240
	_map_backdrop.visible = false
	_map_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	# Closes on a finished tap that also started on the backdrop, and not in the first moments
	# after opening (the touch that opened the map can arrive here too on some phones).
	_map_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if not (ev is InputEventScreenTouch):
			return
		var st := ev as InputEventScreenTouch
		if st.pressed:
			_backdrop_down = GameClock.msec() - _map_opened_ms > 300
		elif _backdrop_down: # cancelled or not: some phones cancel ordinary taps
			_backdrop_down = false
			_set_map_expanded(false)
	)
	_gameplay_hud.add_child(_map_backdrop)

	_map_title_label = Label.new()
	_map_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_map_title_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_map_title_label.offset_left = -620
	_map_title_label.offset_right = 620
	_map_title_label.offset_top = 8
	_map_title_label.add_theme_font_size_override("font_size", font_px(18))
	_map_title_label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	_map_title_label.visible = false
	_gameplay_hud.add_child(_map_title_label)

	# Top-left Universe Minimap
	_minimap = MinimapWidget.new()
	_minimap.map_tapped_toggle.connect(func() -> void: _set_map_expanded(not _map_expanded))
	_minimap.warp_to_cluster_requested.connect(func(cid: int) -> void:
		_set_map_expanded(false)
		warp_cluster_requested.emit(cid)
	)
	_minimap.cluster_picked.connect(func(cid: int) -> void:
		_set_map_expanded(false)
		jump_cluster_picked.emit(cid))
	_minimap.waypoint_requested.connect(func(cid: int) -> void:
		_set_map_expanded(false)
		waypoint_requested.emit(cid)
	)
	_gameplay_hud.add_child(_minimap)
	_set_map_expanded(false)

	# Cluster & Biome readout right beside Minimap
	var info_box := VBoxContainer.new()
	_info_box = info_box
	info_box.position = Vector2(208, 16)
	info_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_box.add_theme_constant_override("separation", 1)
	_gameplay_hud.add_child(info_box)

	_cluster_label = Label.new()
	_cluster_label.text = "AURELIA REACH"
	_cluster_label.add_theme_font_size_override("font_size", font_px(24))
	_cluster_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))
	info_box.add_child(_cluster_label)

	_biome_label = Label.new()
	_biome_label.text = "SANCTUARY NEBULA"
	_biome_label.add_theme_font_size_override("font_size", font_px(17))
	_biome_label.add_theme_color_override("font_color", Color(0.42, 0.94, 1.0, 0.9))
	info_box.add_child(_biome_label)

	_progress_label = Label.new()
	_progress_label.text = "★ 0/0 CLUSTERS  •  0/0 PLANETS"
	_progress_label.add_theme_font_size_override("font_size", font_px(18))
	_progress_label.add_theme_color_override("font_color", Color(0.83, 0.94, 1.00, 0.9))
	info_box.add_child(_progress_label)

	# The guidance lines sit in this column too (the top centre is too narrow for them).
	_compass_label = Label.new()
	_compass_label.add_theme_font_size_override("font_size", font_px(19))
	_compass_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_box.add_child(_compass_label)

	_capture_label = Label.new()
	_capture_label.add_theme_font_size_override("font_size", font_px(18))
	_capture_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_box.add_child(_capture_label)

	var toggle_row := HBoxContainer.new()
	toggle_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_box.add_child(toggle_row)
	_hud_toggle_btn = Button.new()
	_hud_toggle_btn.custom_minimum_size = Vector2(0, 40)
	_hud_toggle_btn.focus_mode = Control.FOCUS_NONE
	_hud_toggle_btn.add_theme_font_size_override("font_size", font_px(13))
	_style_pill_button(_hud_toggle_btn, Color(0.62, 0.86, 1.00, 0.55), Color(0.07, 0.13, 0.16, 0.6), 1)
	_hud_toggle_btn.pressed.connect(func() -> void: set_compact(not _compact, true))
	toggle_row.add_child(_hud_toggle_btn)

	# Top-center JET FUEL Bar
	var bar_holder := Panel.new()
	_bar_holder = bar_holder
	bar_holder.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar_holder.offset_left = -300
	bar_holder.offset_right = 300
	bar_holder.offset_top = -124
	bar_holder.offset_bottom = -20
	bar_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var holder_sb := StyleBoxFlat.new()
	holder_sb.bg_color = Color(0.04, 0.09, 0.12, 0.74)
	holder_sb.border_color = Color(0.32, 0.82, 1.0, 0.38)
	holder_sb.set_border_width_all(1)
	holder_sb.set_corner_radius_all(14)
	SoftGlow.glow_box(holder_sb)
	bar_holder.add_theme_stylebox_override("panel", holder_sb)
	_gameplay_hud.add_child(bar_holder)

	_fuel_title_label = Label.new()
	_fuel_title_label.text = "JET FUEL  70/100   •   PATHS & LOOPS ARE FREE"
	_fuel_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fuel_title_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_fuel_title_label.offset_top = 2
	_fuel_title_label.add_theme_font_size_override("font_size", font_px(17))
	_fuel_title_label.add_theme_color_override("font_color", Color(0.9, 0.96, 1.0, 0.92))
	bar_holder.add_child(_fuel_title_label)

	_fuel_bar = ProgressBar.new()
	_fuel_bar.min_value = 0.0
	_fuel_bar.max_value = 100.0
	_fuel_bar.value = 70.0
	_fuel_bar.show_percentage = false
	_fuel_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_fuel_bar.offset_left = 14
	_fuel_bar.offset_right = -14
	_fuel_bar.offset_top = 40
	_fuel_bar.offset_bottom = 58
	_fuel_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.07, 0.14, 0.18, 0.82)
	bar_bg.border_color = Color(0.35, 0.68, 0.95, 0.45)
	bar_bg.set_border_width_all(2)
	bar_bg.set_corner_radius_all(8)
	_fuel_bar.add_theme_stylebox_override("background", bar_bg)

	_fuel_bar_fill = StyleBoxFlat.new()
	_fuel_bar_fill.bg_color = Color(0.18, 0.88, 1.0, 0.95)
	_fuel_bar_fill.set_corner_radius_all(6)
	_fuel_bar.add_theme_stylebox_override("fill", _fuel_bar_fill)
	_fuel_marks = Control.new()
	_fuel_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fuel_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fuel_marks.draw.connect(_draw_fuel_marks)
	_fuel_bar.add_child(_fuel_marks)
	bar_holder.add_child(_fuel_bar)

	# Suit integrity (hull) bar under the fuel bar
	_hull_label = Label.new()
	_hull_label.text = "HULL 100/100"
	_hull_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_hull_label.offset_left = 16
	_hull_label.offset_top = 62
	_hull_label.add_theme_font_size_override("font_size", font_px(16))
	_hull_label.add_theme_color_override("font_color", Color(0.86, 0.96, 0.9, 0.9))
	bar_holder.add_child(_hull_label)

	_hull_bar = ProgressBar.new()
	_hull_bar.min_value = 0.0
	_hull_bar.max_value = 100.0
	_hull_bar.value = 100.0
	_hull_bar.show_percentage = false
	_hull_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_hull_bar.offset_left = 196
	_hull_bar.offset_right = -14
	_hull_bar.offset_top = 72
	_hull_bar.offset_bottom = 88
	_hull_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hull_bg := bar_bg.duplicate() as StyleBoxFlat
	hull_bg.set_corner_radius_all(5)
	_hull_bar.add_theme_stylebox_override("background", hull_bg)
	_hull_bar_fill = StyleBoxFlat.new()
	_hull_bar_fill.bg_color = Color(0.45, 1.0, 0.62, 0.95)
	_hull_bar_fill.set_corner_radius_all(4)
	_hull_bar.add_theme_stylebox_override("fill", _hull_bar_fill)
	bar_holder.add_child(_hull_bar)

	# Floating Callout Toast
	_callout_label = Label.new()
	_callout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_callout_label.offset_left = 40
	_callout_label.offset_right = -40
	_callout_label.offset_top = 236
	_callout_label.offset_bottom = 330
	_callout_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_callout_label.add_theme_font_size_override("font_size", font_px(28))
	_callout_label.modulate.a = 0.0
	_callout_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameplay_hud.add_child(_callout_label)

	# Capture banner: a big title that pops in mid-screen.
	_banner = VBoxContainer.new()
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_banner.offset_left = -560
	_banner.offset_right = 560
	_banner.offset_top = -170
	_banner.offset_bottom = -30
	_banner.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.pivot_offset = Vector2(560, 70)
	_banner.modulate.a = 0.0
	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_size_override("font_size", font_px(58))
	_banner_title.add_theme_constant_override("outline_size", 12)
	_banner.add_child(_banner_title)
	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_sub.add_theme_font_size_override("font_size", font_px(30))
	_banner.add_child(_banner_sub)
	_gameplay_hud.add_child(_banner)

	# Points at the cluster's beacon from the screen edge while it is off-screen and not yours.
	_beacon_pointer = Label.new()
	_beacon_pointer.add_theme_font_size_override("font_size", font_px(21))
	_beacon_pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beacon_pointer_box = StyleBoxFlat.new()
	_beacon_pointer_box.bg_color = Color(0.16, 0.12, 0.03, 0.88)
	_beacon_pointer_box.set_border_width_all(2)
	_beacon_pointer_box.set_corner_radius_all(14)
	_beacon_pointer_box.content_margin_left = 14
	_beacon_pointer_box.content_margin_right = 14
	_beacon_pointer_box.content_margin_top = 6
	_beacon_pointer_box.content_margin_bottom = 6
	SoftGlow.glow_box(_beacon_pointer_box)
	_beacon_pointer.add_theme_stylebox_override("normal", _beacon_pointer_box)
	_beacon_pointer.visible = false
	_gameplay_hud.add_child(_beacon_pointer)

	_waypoint_pointer = Label.new()
	_waypoint_pointer.add_theme_font_size_override("font_size", font_px(19))
	_waypoint_pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waypoint_box = StyleBoxFlat.new()
	_waypoint_box.bg_color = Color(0.02, 0.14, 0.13, 0.88)
	_waypoint_box.border_color = MinimapWidget.WAYPOINT_COL
	_waypoint_box.set_border_width_all(2)
	_waypoint_box.set_corner_radius_all(14)
	_waypoint_box.content_margin_left = 14
	_waypoint_box.content_margin_right = 14
	_waypoint_box.content_margin_top = 5
	_waypoint_box.content_margin_bottom = 5
	SoftGlow.glow_box(_waypoint_box)
	_waypoint_pointer.add_theme_stylebox_override("normal", _waypoint_box)
	_waypoint_pointer.add_theme_color_override("font_color", MinimapWidget.WAYPOINT_COL.lerp(Color.WHITE, 0.35))
	_waypoint_pointer.visible = false
	_gameplay_hud.add_child(_waypoint_pointer)

	# Top-right Suit Upgrades + Follow + Mute
	var top_right := HBoxContainer.new()
	top_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right.offset_left = -560
	top_right.offset_right = -18
	top_right.offset_top = 14
	top_right.offset_bottom = 74
	top_right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	top_right.alignment = BoxContainer.ALIGNMENT_END
	top_right.add_theme_constant_override("separation", 8)
	_gameplay_hud.add_child(top_right)

	_upgrades_btn = Button.new()
	_upgrades_btn.text = "✦ 0  SHIP"
	_upgrades_btn.custom_minimum_size = Vector2(150, 60)
	_upgrades_btn.focus_mode = Control.FOCUS_NONE
	_upgrades_btn.add_theme_font_size_override("font_size", font_px(18))
	_upgrades_btn.pressed.connect(_on_relic_counter)
	top_right.add_child(_upgrades_btn)

	_follow_btn = Button.new()
	_follow_btn.text = "⊖ ZOOM OUT"
	_follow_btn.custom_minimum_size = Vector2(190, 60)
	_follow_btn.focus_mode = Control.FOCUS_NONE
	_follow_btn.add_theme_font_size_override("font_size", font_px(18))
	_follow_btn.pressed.connect(func() -> void: zoom_toggle_pressed.emit())
	top_right.add_child(_follow_btn)
	update_zoom_mode(false)

	_mute_btn = Button.new()
	_mute_btn.text = "SFX ON"
	_mute_btn.custom_minimum_size = Vector2(120, 60)
	_mute_btn.focus_mode = Control.FOCUS_NONE
	_mute_btn.add_theme_font_size_override("font_size", font_px(18))
	_style_pill_button(_mute_btn, Color(0.61, 0.83, 0.95), Color(0.09, 0.16, 0.20, 0.72))
	_mute_btn.pressed.connect(func() -> void: mute_toggled.emit())
	top_right.add_child(_mute_btn)

	# Achievements: a drawn trophy.
	_trophy_btn = Button.new()
	_trophy_btn.custom_minimum_size = Vector2(64, 60)
	_trophy_btn.focus_mode = Control.FOCUS_NONE
	_style_pill_button(_trophy_btn, Color(0.61, 0.83, 0.95), Color(0.09, 0.16, 0.20, 0.72))
	var cup := MenuIcon.make(MenuIcon.Kind.TROPHY, MenuKit.GOLD, 28, 2.4)
	cup.set_anchors_preset(Control.PRESET_CENTER)
	cup.offset_left = -14
	cup.offset_top = -14
	cup.offset_right = 14
	cup.offset_bottom = 14
	_trophy_btn.add_child(cup)
	_trophy_btn.pressed.connect(func() -> void: achievements_pressed.emit())
	top_right.add_child(_trophy_btn)

	# Pause: two bars drawn by hand (the fonts have no ⏸).
	_pause_btn = Button.new()
	_pause_btn.custom_minimum_size = Vector2(60, 60)
	_pause_btn.focus_mode = Control.FOCUS_NONE
	_style_pill_button(_pause_btn, Color(0.61, 0.83, 0.95), Color(0.09, 0.16, 0.20, 0.72))
	var bars := _PauseBars.new()
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_btn.add_child(bars)
	_pause_btn.pressed.connect(func() -> void: pause_pressed.emit())
	top_right.add_child(_pause_btn)

	# Off-screen Astronaut pointer
	_offscreen_btn = Button.new()
	_offscreen_btn.text = "◀  ✦ 12m"
	_offscreen_btn.size = Vector2(190, 64)
	_offscreen_btn.visible = false
	_offscreen_btn.focus_mode = Control.FOCUS_NONE
	_offscreen_btn.add_theme_font_size_override("font_size", font_px(19))
	_style_pill_button(_offscreen_btn, Color(1.0, 0.84, 0.4), Color(0.16, 0.12, 0.05, 0.92), 2)
	_gameplay_hud.add_child(_offscreen_btn)

	# Stranded Emergency Rescue Button
	_rescue_btn = Button.new()
	_rescue_btn.text = I18n.k("↺ WARP TO NEAREST PLANET")
	_rescue_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_rescue_btn.offset_left = -250
	_rescue_btn.offset_right = 250
	_rescue_btn.offset_top = -250
	_rescue_btn.offset_bottom = -180
	_rescue_btn.visible = false
	_rescue_btn.focus_mode = Control.FOCUS_NONE
	_rescue_btn.add_theme_font_size_override("font_size", font_px(20))
	_style_pill_button(_rescue_btn, Color(1.0, 0.56, 0.36), Color(0.26, 0.1, 0.08, 0.92), 2)
	_rescue_btn.pressed.connect(func() -> void: rescue_pressed.emit())
	_gameplay_hud.add_child(_rescue_btn)

	# Bottom-left Controls (⚡ JET + ✥ PAN CAM)
	var tool_row := HBoxContainer.new()
	_tool_row = tool_row
	tool_row.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	tool_row.offset_left = 22
	tool_row.offset_top = -124
	tool_row.offset_right = 368
	tool_row.offset_bottom = -22
	tool_row.add_theme_constant_override("separation", 12)
	_gameplay_hud.add_child(tool_row)

	_jet_btn = Button.new()
	_jet_btn.set_meta("sound", "") # the jet has its own
	_jet_btn.text = "⚡ JET\nFUEL 70%"
	_jet_btn.custom_minimum_size = Vector2(196, 100)
	_jet_btn.focus_mode = Control.FOCUS_NONE
	_jet_btn.add_theme_font_size_override("font_size", font_px(21))
	_jet_btn.button_down.connect(func() -> void: jet_held_changed.emit(true))
	_jet_btn.button_up.connect(func() -> void: jet_held_changed.emit(false))
	tool_row.add_child(_jet_btn)
	_jet_badge = PanelContainer.new()
	_jet_badge_box = StyleBoxFlat.new()
	_jet_badge_box.set_corner_radius_all(12)
	_jet_badge_box.content_margin_left = 10
	_jet_badge_box.content_margin_right = 10
	_jet_badge_box.content_margin_top = 2
	_jet_badge_box.content_margin_bottom = 2
	_jet_badge.add_theme_stylebox_override("panel", _jet_badge_box)
	_jet_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_jet_badge_label = Label.new()
	_jet_badge_label.add_theme_font_size_override("font_size", font_px(15))
	_jet_badge_label.add_theme_constant_override("outline_size", 0)
	_jet_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_jet_badge.add_child(_jet_badge_label)
	_jet_badge.visible = false
	_jet_btn.add_child(_jet_badge)
	_jet_coach = JetCoach.new()
	_gameplay_hud.add_child(_jet_coach)
	_jet_coach.visible = false

	# Hops come from a tap anywhere; the cyan ring on the target planet is the indicator.
	# This hint teaches it during the first hops of a session.
	_hop_hint = Label.new()
	_hop_hint.text = I18n.k("TAP ANYWHERE TO HOP TO THE RINGED PLANET")
	_hop_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hop_hint.offset_left = -500
	_hop_hint.offset_right = 500
	_hop_hint.offset_top = -170
	_hop_hint.offset_bottom = -132
	_hop_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hop_hint.add_theme_font_size_override("font_size", font_px(19))
	_hop_hint.add_theme_color_override("font_color", Color(0.55, 0.95, 1.0, 0.9))
	_hop_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hop_hint.visible = false
	_gameplay_hud.add_child(_hop_hint)
	_lights = CollectLights.new()
	_gameplay_hud.add_child(_lights)
	_lights.setup(_fuel_bar, _hull_bar, _upgrades_btn)
	_lights.bars_changed.connect(func() -> void:
		_show_fuel()
		_show_hull())
	_lights.relics_changed.connect(func() -> void: update_progression(_last_prog))

	update_fuel(70.0, 100.0, false)
	var cfg := ConfigFile.new()
	var compact := true
	if cfg.load(HUD_CFG) == OK:
		compact = bool(cfg.get_value("hud", "compact", true))
	set_compact(compact, false)

	# Soft dark halos behind the floating text, so it reads over bright planets and nebulae
	# (buttons, pills and panels get theirs from their style boxes).
	SoftGlow.attach(info_box, 0.6, Vector2(6.0, 2.0), 46)
	SoftGlow.attach(_callout_label, 0.65, Vector2(8.0, 0.0), 46)
	SoftGlow.attach(_banner, 0.6, Vector2(12.0, 0.0), 70)
	SoftGlow.attach(_hop_hint, 0.55, Vector2(4.0, 0.0), 40)
	SoftGlow.attach(_minimap, 0.5, Vector2.ZERO, 30)

	# --- SUIT UPGRADES OVERLAY ---
	_upgrade_overlay = _build_modal_backdrop(root, Color(0.02, 0.05, 0.07, 0.72))
	_upgrade_overlay.visible = false
	var u_card := _build_glass_card(_upgrade_overlay, Vector2(1100, 680))
	var uvbox := VBoxContainer.new()
	uvbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	uvbox.offset_left = 28
	uvbox.offset_right = -28
	uvbox.offset_top = 16
	uvbox.offset_bottom = -16
	uvbox.add_theme_constant_override("separation", 10)
	u_card.add_child(uvbox)

	var u_head := HBoxContainer.new()
	uvbox.add_child(u_head)
	var u_title := Label.new()
	u_title.text = I18n.k("SHIP UPGRADES")
	u_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	u_title.add_theme_font_size_override("font_size", font_px(24))
	u_title.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))
	u_head.add_child(u_title)

	# Change the ship's look mid-flight (solo; a match keeps the look fixed).
	var u_look := Button.new()
	u_look.text = I18n.k("YOUR SHIP")
	u_look.custom_minimum_size = Vector2(230, 58)
	u_look.focus_mode = Control.FOCUS_NONE
	u_look.add_theme_font_size_override("font_size", font_px(16))
	_style_pill_button(u_look, Color(0.56, 1.0, 0.42), Color(0.07, 0.2, 0.08, 0.92))
	u_look.pressed.connect(func() -> void: hangar_pressed.emit())
	u_head.add_child(u_look)
	add_look_button(u_look)
	_upgrade_look_btn = u_look

	var u_close := Button.new()
	u_close.text = I18n.k("CLOSE")
	u_close.custom_minimum_size = Vector2(130, 58)
	u_close.focus_mode = Control.FOCUS_NONE
	_style_pill_button(u_close, Color(0.64, 0.87, 1.00), Color(0.10, 0.18, 0.22, 0.85))
	u_close.pressed.connect(func() -> void: _upgrade_overlay.visible = false)
	u_head.add_child(u_close)

	_upgrade_relics_label = Label.new()
	_upgrade_relics_label.text = "STAR RELICS AVAILABLE:  ✦ 0"
	_upgrade_relics_label.add_theme_font_size_override("font_size", font_px(15))
	_upgrade_relics_label.add_theme_color_override("font_color", Color(1.0, 0.56, 0.9))
	uvbox.add_child(_upgrade_relics_label)
	# The counter's hollow stars: why they cannot be spent yet.
	_upgrade_carried_label = Label.new()
	_upgrade_carried_label.visible = false
	_upgrade_carried_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_upgrade_carried_label.add_theme_font_size_override("font_size", font_px(15))
	_upgrade_carried_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))
	uvbox.add_child(_upgrade_carried_label)

	var ordered_keys: Array[String] = ["fuel_tank", "jet_thruster", "starlight_brush", "aegis_hull"]
	for key in ordered_keys:
		var info: Dictionary = ProgressionManager.UPGRADE_INFO[key]
		var row_panel := Panel.new()
		row_panel.custom_minimum_size = Vector2(0, 116)
		var rsb := StyleBoxFlat.new()
		rsb.bg_color = Color(0.09, 0.16, 0.20, 0.82)
		rsb.border_color = Color(0.47, 0.71, 0.85, 0.35)
		rsb.set_border_width_all(1)
		rsb.set_corner_radius_all(14)
		row_panel.add_theme_stylebox_override("panel", rsb)
		uvbox.add_child(row_panel)

		var rhbox := HBoxContainer.new()
		rhbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		rhbox.offset_left = 16
		rhbox.offset_right = -14
		rhbox.offset_top = 8
		rhbox.offset_bottom = -8
		rhbox.add_theme_constant_override("separation", 12)
		row_panel.add_child(rhbox)

		var lbox := VBoxContainer.new()
		lbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbox.alignment = BoxContainer.ALIGNMENT_CENTER
		lbox.add_theme_constant_override("separation", -4)
		rhbox.add_child(lbox)

		var name_lbl := Label.new()
		name_lbl.text = str(info["title"])
		name_lbl.add_theme_font_size_override("font_size", font_px(19))
		name_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88))
		lbox.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = str(info["desc"])
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", font_px(15))
		desc_lbl.add_theme_constant_override("line_spacing", -4)
		desc_lbl.add_theme_color_override("font_color", Color(0.76, 0.89, 0.96, 0.88))
		lbox.add_child(desc_lbl)

		var pips_lbl := Label.new()
		pips_lbl.text = "□ □ □ □ □"
		pips_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pips_lbl.add_theme_font_size_override("font_size", font_px(16))
		pips_lbl.add_theme_color_override("font_color", Color(0.35, 0.96, 1.0))
		rhbox.add_child(pips_lbl)

		var buy_btn := Button.new()
		buy_btn.text = "UPGRADE  (✦ 1)"
		buy_btn.custom_minimum_size = Vector2(230, 64)
		buy_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		buy_btn.focus_mode = Control.FOCUS_NONE
		buy_btn.add_theme_font_size_override("font_size", font_px(17))
		buy_btn.pressed.connect(func() -> void: upgrade_requested.emit(key))
		rhbox.add_child(buy_btn)

		_upgrade_rows[key] = {"pips": pips_lbl, "btn": buy_btn}

	power_panel = PowerPanel.new()
	root.add_child(power_panel)
	power_panel.build()
	power_panel.upgrades_pressed.connect(_toggle_upgrade_drawer)

	# --- TITLE OVERLAY ---
	# No card: the universe shows behind the menu. The name top left, the language and
	# How to play top right, your ship bottom left, and what to do next bottom right: one
	# gold button (CONTINUE, or the solo universe when there is no save) above two tiles.
	_title_overlay = _build_modal_backdrop(root, Color(0.02, 0.05, 0.07, 0.32))
	var title_box := MenuKit.vbox(6)
	title_box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	title_box.offset_left = 64
	title_box.offset_top = 56
	_title_overlay.add_child(title_box)
	SafeArea.hold(title_box, SafeArea.Edge.LEFT, 64)
	var main_title := Label.new()
	main_title.text = str(ProjectSettings.get_setting("application/config/name")).to_upper()
	main_title.add_theme_font_size_override("font_size", 84)
	main_title.add_theme_color_override("font_color", Color.WHITE)
	main_title.add_theme_color_override("font_shadow_color", Color(MenuKit.CYAN, 0.55))
	main_title.add_theme_constant_override("shadow_offset_x", 0)
	main_title.add_theme_constant_override("shadow_offset_y", 0)
	main_title.add_theme_constant_override("shadow_outline_size", 18)
	title_box.add_child(main_title)
	var subtitle := MenuKit.label(I18n.k("PLANET CONQUEST  •  A NEW UNIVERSE EVERY TIME  •  HUNT STAR RELICS"), 19, Color(0.56, 0.84, 0.93), HORIZONTAL_ALIGNMENT_LEFT, true)
	subtitle.custom_minimum_size = Vector2(780, 0)
	title_box.add_child(subtitle)

	var title_corner := MenuKit.hbox(12)
	title_corner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	title_corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	title_corner.offset_right = -28
	title_corner.offset_top = 24
	_title_overlay.add_child(title_corner)
	SafeArea.hold(title_corner, SafeArea.Edge.RIGHT, 28)
	var how_row := MenuKit.hbox(10, BoxContainer.ALIGNMENT_CENTER)
	how_row.add_child(MenuIcon.make(MenuIcon.Kind.HELP, MenuKit.INK, 24, 2.2))
	how_row.add_child(MenuKit.label(I18n.k("HOW TO PLAY"), 17, MenuKit.INK))
	var how := MenuKit.tap_card(how_row, Vector2(18, 0))
	var how_btn: Button = how[1]
	MenuKit.style_outline(how_btn, Color(MenuKit.INK, 0.35))
	(how[0] as Control).custom_minimum_size.y = 54
	how_btn.pressed.connect(func() -> void: how_to.open())
	title_corner.add_child(how[0])
	var lang_btn := LanguagePicker.make_button(self, title_corner, root)
	lang_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# Your ship, bottom left.
	var ship_btn := MenuKit.outline(I18n.k("YOUR SHIP"), Vector2(250, 84), 19, Color(MenuKit.GREEN, 0.6))
	ship_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ship_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ship_btn.offset_left = 64
	ship_btn.offset_bottom = -56
	ship_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	MenuKit.style_outline(ship_btn, Color(MenuKit.GREEN, 0.6), Color(0.04, 0.12, 0.16, 0.78), 22)
	ship_btn.pressed.connect(func() -> void: hangar_pressed.emit())
	_title_overlay.add_child(ship_btn)
	SafeArea.hold(ship_btn, SafeArea.Edge.LEFT, 64)
	add_look_button(ship_btn)

	# Achievements, above it.
	var ach_row := MenuKit.hbox(12, BoxContainer.ALIGNMENT_BEGIN)
	ach_row.add_child(MenuIcon.make(MenuIcon.Kind.STAR, MenuKit.GOLD, 28, 2.4))
	ach_row.add_child(MenuKit.label(I18n.k("ACHIEVEMENTS"), 17, MenuKit.INK))
	_achievement_count = MenuKit.label("", 17, MenuKit.GOLD)
	ach_row.add_child(_achievement_count)
	var ach := MenuKit.tap_card(ach_row, Vector2(18, 0))
	MenuKit.style_outline(ach[1], Color(MenuKit.GOLD, 0.5), Color(0.04, 0.12, 0.16, 0.78), 22)
	var ach_card: Control = ach[0]
	ach_card.custom_minimum_size = Vector2(250, 64)
	ach_card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ach_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ach_card.offset_left = 64
	ach_card.offset_top = -154
	ach_card.offset_bottom = -154
	(ach[1] as Button).pressed.connect(func() -> void: achievements.open())
	_title_overlay.add_child(ach_card)
	SafeArea.hold(ach_card, SafeArea.Edge.LEFT, 64)

	# Credits: a quiet line in the corner under the ship.
	var credits_btn := Button.new()
	credits_btn.text = I18n.k("CREDITS")
	credits_btn.flat = true
	credits_btn.focus_mode = Control.FOCUS_NONE
	credits_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	credits_btn.add_theme_font_size_override("font_size", MenuKit.px(15))
	credits_btn.add_theme_color_override("font_color", MenuKit.MUTED)
	credits_btn.custom_minimum_size = Vector2(120, 48)
	credits_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	credits_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	credits_btn.offset_left = 64
	credits_btn.offset_top = -4
	credits_btn.offset_bottom = -4
	credits_btn.pressed.connect(func() -> void: credits.open())
	_title_overlay.add_child(credits_btn)
	SafeArea.hold(credits_btn, SafeArea.Edge.LEFT, 64)

	# What to do next, bottom right.
	var actions := MenuKit.vbox(16)
	actions.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	actions.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	actions.grow_vertical = Control.GROW_DIRECTION_BEGIN
	actions.offset_right = -64
	actions.offset_bottom = -56
	actions.custom_minimum_size = Vector2(520, 0)
	_title_overlay.add_child(actions)
	SafeArea.hold(actions, SafeArea.Edge.RIGHT, 64)

	var cont_row := MenuKit.hbox(18)
	cont_row.add_child(MenuIcon.make(MenuIcon.Kind.PLAY, MenuKit.GOLD_INK, 40))
	var cont_text := MenuKit.vbox(2, BoxContainer.ALIGNMENT_CENTER)
	cont_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cont_lbl := MenuKit.label(I18n.k("CONTINUE"), 32, MenuKit.GOLD_INK)
	MenuKit.no_outline(cont_lbl)
	cont_text.add_child(cont_lbl)
	_continue_sub = MenuKit.label("", 17, MenuKit.GOLD_INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	MenuKit.no_outline(_continue_sub)
	cont_text.add_child(_continue_sub)
	I18n.setup()
	I18n.events.language_changed.connect(func(_code: String) -> void: _refresh_continue_line())
	cont_row.add_child(cont_text)
	_continue_ring = MenuIcon.make(MenuIcon.Kind.RING, MenuKit.GOLD_INK, 64)
	cont_row.add_child(_continue_ring)
	var cont := MenuKit.tap_card(cont_row, Vector2(26, 18))
	_continue_card = cont[0]
	_continue_card.custom_minimum_size.y = 104
	_continue_btn = cont[1]
	MenuKit.style_solid(_continue_btn, MenuKit.GOLD, MenuKit.GOLD_SHADE, MenuKit.GOLD_INK, 24)
	_continue_btn.pressed.connect(func() -> void: continue_pressed.emit())
	actions.add_child(_continue_card)

	var tiles := MenuKit.hbox(16)
	actions.add_child(tiles)
	var solo := _title_tile(MenuIcon.Kind.PLANET, MenuKit.CYAN, Color(0.04, 0.14, 0.2, 0.86), I18n.k("SOLO  •  WORKS OFFLINE"), Color(0.65, 0.79, 0.84))
	_new_btn = solo[0]
	_new_title = solo[1]
	_new_sub = (_new_btn.get_meta("labels") as Array)[1]
	_new_btn.pressed.connect(_on_new_universe_tapped)
	tiles.add_child(solo[2])
	var friends := _title_tile(MenuIcon.Kind.FRIENDS, MenuKit.PINK, Color(0.2, 0.06, 0.09, 0.86), I18n.k("SAME UNIVERSE  •  RACE THE CLOCK"), Color(0.91, 0.71, 0.79))
	_friends_btn = friends[0]
	(friends[1] as Label).text = I18n.k("PLAY WITH FRIENDS")
	_friends_btn.pressed.connect(func() -> void: friends_pressed.emit())
	tiles.add_child(friends[2])

	_build_pause_card(root)
	how_to = HowToScreen.new()
	root.add_child(how_to)
	how_to.build(self)

	# Multiplayer screens sit above everything else, and the hangar above those.
	match_hud = MatchHud.new()
	root.add_child(match_hud)
	match_hud.build(self)
	match_hud.set_compact(_compact)
	hangar = Hangar.new()
	root.add_child(hangar)
	hangar.build(self)
	achievements = AchievementsScreen.new()
	root.add_child(achievements)
	achievements.build(self)
	credits = CreditsScreen.new()
	root.add_child(credits)
	credits.build(self)
	_achievement_toast = AchievementToast.new()
	root.add_child(_achievement_toast)
	_achievement_toast.shown.connect(func() -> void: achievement_shown.emit())


func hide_title_screen() -> void:
	_title_overlay.visible = false
	how_to.close()


func bind_achievements(ach: Achievements) -> void:
	achievements.bind(ach)
	ach.earned.connect(_achievement_toast.push)
	_refresh_achievement_count()


func _refresh_achievement_count() -> void:
	if achievements.source:
		_achievement_count.text = "%d/%d" % [achievements.source.earned_count(false) + achievements.source.earned_count(true),
			Achievements.total(false) + Achievements.total(true)]


## A tile of the title screen: icon, name, one line under it. Returns [button, name, card].
func _title_tile(kind: MenuIcon.Kind, accent: Color, fill: Color, sub_text: String, sub_col: Color) -> Array:
	var col := MenuKit.vbox(6)
	var icon := MenuIcon.make(kind, accent, 32, 2.4)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	col.add_child(icon)
	var name_lbl := MenuKit.label("", 21, MenuKit.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	col.add_child(name_lbl)
	var sub := MenuKit.label(sub_text, 14, sub_col, HORIZONTAL_ALIGNMENT_LEFT, true)
	col.add_child(sub)
	var tile := MenuKit.tap_card(col, Vector2(18, 14))
	var card: Control = tile[0]
	card.custom_minimum_size = Vector2(252, 118)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b: Button = tile[1]
	b.set_meta("accent", accent)
	b.set_meta("fill", fill)
	b.set_meta("labels", [name_lbl, sub])
	b.set_meta("icon", icon)
	b.set_meta("sub_col", sub_col)
	_style_title_tile(b, false)
	return [b, name_lbl, card]


## A tile in its own colours, or as the screen's gold button.
func _style_title_tile(b: Button, gold: bool) -> void:
	var accent: Color = b.get_meta("accent")
	var labels: Array = b.get_meta("labels")
	var icon: MenuIcon = b.get_meta("icon")
	if gold:
		MenuKit.style_solid(b, MenuKit.GOLD, MenuKit.GOLD_SHADE, MenuKit.GOLD_INK, 22)
	else:
		MenuKit.style_outline(b, Color(accent, 0.75), b.get_meta("fill"), 22)
	(labels[0] as Label).add_theme_color_override("font_color", MenuKit.GOLD_INK if gold else MenuKit.INK)
	(labels[1] as Label).add_theme_color_override("font_color", MenuKit.GOLD_INK if gold else b.get_meta("sub_col"))
	for l in labels:
		if gold:
			MenuKit.no_outline(l)
		else:
			(l as Label).remove_theme_constant_override("outline_size")
	icon.color = MenuKit.GOLD_INK if gold else accent
	icon.queue_redraw()


## The pause card: CONTINUE, HOW TO PLAY, and the way out (the title screen in solo,
## LEAVE MATCH in a game). It works while the tree is paused.
func _build_pause_card(root: Control) -> void:
	_pause_overlay = _build_modal_backdrop(root, Color(0.02, 0.05, 0.07, 0.72))
	_pause_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause_overlay.visible = false
	var card := _build_glass_card(_pause_overlay, Vector2(640, 600))
	var box := MenuKit.vbox(16, BoxContainer.ALIGNMENT_CENTER)
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 48
	box.offset_right = -48
	box.offset_top = 28
	box.offset_bottom = -28
	card.add_child(box)
	_pause_title = MenuKit.label(I18n.k("PAUSED"), 34, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, true)
	box.add_child(_pause_title)
	_pause_sub = MenuKit.label(I18n.k("YOUR UNIVERSE IS SAVED"), 17, Color(0.72, 0.84, 0.92), HORIZONTAL_ALIGNMENT_CENTER, true)
	box.add_child(_pause_sub)
	var go := MenuKit.solid(I18n.k("CONTINUE"), Vector2(360, 72), 24)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.pressed.connect(close_pause)
	box.add_child(go)
	var how := MenuKit.outline(I18n.k("HOW TO PLAY"), Vector2(360, 64), 20, Color(0.62, 0.86, 1.0, 0.6))
	how.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	how.pressed.connect(func() -> void: how_to.open())
	box.add_child(how)
	_pause_achievements = MenuKit.outline(I18n.k("ACHIEVEMENTS"), Vector2(360, 64), 20, Color(MenuKit.GOLD, 0.6))
	_pause_achievements.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_pause_achievements.pressed.connect(func() -> void: achievements.open(_pause_in_match))
	box.add_child(_pause_achievements)
	_pause_exit = MenuKit.outline(I18n.k("MAIN MENU"), Vector2(360, 64), 20, Color(0.62, 0.86, 1.0, 0.6))
	_pause_exit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_pause_exit.pressed.connect(func() -> void:
		_pause_overlay.visible = false
		if _pause_in_match:
			pause_leave_pressed.emit()
		else:
			pause_title_pressed.emit())
	box.add_child(_pause_exit)
	var vols := MenuKit.hbox(28)
	box.add_child(vols)
	_vol_effects = _volume_slider(vols, I18n.k("SOUNDS"))
	_vol_atmosphere = _volume_slider(vols, I18n.k("ATMOSPHERE"))


func _volume_slider(row: Control, text: String) -> HSlider:
	var col := MenuKit.vbox(2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(MenuKit.label(text, 16, MenuKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	var s := MenuKit.slider(Vector2(200, 48))
	s.value_changed.connect(func(_v: float) -> void: _on_volume_moved(s, false))
	s.drag_ended.connect(func(_changed: bool) -> void: _on_volume_moved(s, true))
	col.add_child(s)
	return s


func set_volumes(effects: float, atmosphere: float) -> void:
	_vol_kept = Vector2(effects, atmosphere)
	_show_volumes()


## Muted, both sliders are empty.
func _show_volumes() -> void:
	if _vol_atmosphere:
		_vol_effects.set_value_no_signal(0.0 if _muted else _vol_kept.x)
		_vol_atmosphere.set_value_no_signal(0.0 if _muted else _vol_kept.y)


## Moving a slider while muted turns the sound back on; the other goes back to its volume.
func _on_volume_moved(s: HSlider, save: bool) -> void:
	if _muted and s.value <= 0.0:
		return
	if s == _vol_effects:
		_vol_kept.x = s.value
	else:
		_vol_kept.y = s.value
	if _muted:
		mute_toggled.emit() # comes back as set_muted_label(false)
	volumes_changed.emit(_vol_kept.x, _vol_kept.y, save)


## Opens the pause card; in a match the game goes on behind it.
func open_pause(in_match: bool) -> void:
	_pause_in_match = in_match
	_set_map_expanded(false)
	_upgrade_overlay.visible = false
	_pause_title.text = I18n.k("THE MATCH KEEPS GOING") if in_match else I18n.k("PAUSED")
	_pause_sub.visible = not in_match
	_pause_exit.text = I18n.k("LEAVE MATCH") if in_match else I18n.k("MAIN MENU")
	_pause_overlay.visible = true
	_pause_overlay.move_to_front()


func close_pause() -> void:
	if _pause_overlay.visible:
		_pause_overlay.visible = false
		pause_closed.emit()


func is_pause_open() -> bool:
	return _pause_overlay != null and _pause_overlay.visible


## Back/ESC: closes the top-most card the HUD owns. False when none was open.
func close_top_overlay() -> bool:
	if LanguagePicker.close_open():
		return true
	if hangar and hangar.is_open():
		hangar.close()
		return true
	if achievements and achievements.is_open():
		achievements.close()
		return true
	if credits and credits.is_open():
		credits.close()
		return true
	if how_to.is_open():
		how_to.close()
		return true
	if power_panel.visible:
		power_panel.visible = false
		return true
	if _upgrade_overlay.visible:
		_upgrade_overlay.visible = false
		return true
	if _map_expanded:
		_set_map_expanded(false)
		return true
	if is_pause_open():
		close_pause()
		return true
	return false


## How to play: the tips that used to fill the title card, on a card of their own.
## A "YOUR SHIP" button that shows the pilot's ship in their colour (set_look_icon).
func add_look_button(b: Button) -> void:
	_look_buttons.append(b)
	b.add_theme_constant_override("icon_max_width", 76)
	b.add_theme_constant_override("h_separation", 10)


func set_look_icon(ship: String, col: Color) -> void:
	var tex := ShipCatalog.icon_of(ship)
	var tint := ShipCatalog.icon_tint(col)
	how_to.set_look(ship, col)
	for b in _look_buttons:
		b.icon = tex
		for st in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
			b.add_theme_color_override(st, tint)


## The upgrades panel's look button: hidden in a match, where the look is fixed.
func set_look_editable(on: bool) -> void:
	if _upgrade_look_btn:
		_upgrade_look_btn.visible = on


func build_modal_backdrop(parent: Control, tint: Color) -> Control:
	return _build_modal_backdrop(parent, tint)


func build_glass_card(parent: Control, card_size: Vector2) -> Panel:
	return _build_glass_card(parent, card_size)


func style_pill_button(btn: Button, border: Color, bg: Color, border_w: int = 2) -> void:
	_style_pill_button(btn, border, bg, border_w)


func _build_modal_backdrop(parent: Control, tint: Color) -> Control:
	var bg := ColorRect.new()
	bg.color = tint
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(bg)
	return bg


func _build_glass_card(parent: Control, card_size: Vector2) -> Panel:
	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -card_size.x * 0.5
	panel.offset_right = card_size.x * 0.5
	panel.offset_top = -card_size.y * 0.5
	panel.offset_bottom = card_size.y * 0.5
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.13, 0.16, 0.9)
	sb.border_color = Color(0.62, 0.86, 1.00, 0.45)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(22)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.5)
	sb.shadow_size = 24
	panel.add_theme_stylebox_override("panel", sb)
	parent.add_child(panel)
	return panel


func _style_tool_button(btn: Button, accent: Color, selected: bool) -> void:
	if btn == null:
		return
	var bg := Color(accent.r * 0.28, accent.g * 0.28, accent.b * 0.28, 0.92) if selected else Color(0.08, 0.14, 0.18, 0.72)
	var border := accent if selected else Color(accent.r, accent.g, accent.b, 0.38)
	_style_pill_button(btn, border, bg, 3 if selected else 2)
	btn.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0) if selected else Color(0.81, 0.92, 0.98, 0.86))


func _style_pill_button(btn: Button, border: Color, bg: Color, border_w: int = 2) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg
	normal.border_color = border
	normal.set_border_width_all(border_w)
	normal.set_corner_radius_all(16)
	# Room either side, so a long label never touches the border.
	normal.content_margin_left = 14.0
	normal.content_margin_right = 14.0
	SoftGlow.glow_box(normal)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.14)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.lightened(0.24)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_color_override("font_color", Color(0.98, 0.98, 1.0))


## The two bars of the pause button.
class _PauseBars extends Control:
	func _draw() -> void:
		var h := size.y * 0.38
		var w := size.y * 0.11
		var gap := size.y * 0.09
		var c := size * 0.5
		var col := Color(0.86, 0.94, 1.0)
		draw_rect(Rect2(c.x - gap - w, c.y - h * 0.5, w, h), col)
		draw_rect(Rect2(c.x + gap, c.y - h * 0.5, w, h), col)
