extends "res://tests/test_case.gd"

# The hull break: what is lost is lost at once, and for two and a half seconds the ship breaks,
# travels and comes back. Solo may skip it and runs slower meanwhile; a match does neither.

var frame := 0


func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())


## Plays the break on by this many seconds, a frame at a time, the game following.
func play(gm, seconds: float) -> void:
	for i in int(round(seconds * 60.0)):
		if not gm.is_breaking():
			return
		gm._hud.hull_break.advance(1.0 / 60.0)
		gm._process(1.0 / 60.0)
		gm._camera_rig._process(1.0 / 60.0)


func put(gm, at: Vector3) -> void:
	gm._astronaut.warp_rescue_to(at)
	gm._universe.update_streaming(at, at, true)
	gm._camera_rig.snap_to_target()
	gm._breach_grace = 0.0
	gm._progression.hull = 100.0


func _process(_d: float) -> bool:
	frame += 1
	if frame < 20:
		return false
	var gm = root.get_node("Main/GameManager")
	var u: UniverseManager = gm._universe
	var a: AstronautController = gm._astronaut
	var hud: HUDController = gm._hud
	var rig: CameraRig = gm._camera_rig
	var b: HullBreak = hud.hull_break
	var map: MinimapWidget = hud._minimap
	if frame == 20:
		gm._start_new_universe()
		return false
	if frame < 40:
		return false
	for n in [gm, b, rig, a]:
		n.set_process(false)
		n.set_physics_process(false)

	# --- The warnings ---
	var glass: DangerGlass = hud._danger
	hud.update_hull(60.0, 100.0)
	glass._process(5.0)
	check(not glass.visible, "above half the glass is clear")
	hud.update_hull(45.0, 100.0)
	glass._process(5.0)
	check(glass.visible and glass.glow() == 0.0, "below half it cracks, without the red glow")
	hud.update_hull(15.0, 100.0)
	glass._process(5.0)
	glass._process(0.2)
	check(glass.glow() > 0.0, "below 30%% the edges glow")
	check(DangerGlass.beats_per_s(0.05) > DangerGlass.beats_per_s(0.29) and DangerGlass.beats_per_s(0.0) <= 2.0, "faster with less hull, never faster than two a second")
	hud.update_hull(100.0, 100.0)

	# The start cluster's beacon is ours and the last one touched.
	u.clusters[0]["awakened"] = true
	gm._progression.safe_cluster_id = 0
	var home: Vector3 = u.get_cluster_warp_pos(0)
	put(gm, UniverseManager.wrap_pos(home + Vector3(100, 0, 0)))
	check(not gm._mending_beacon(true).is_empty(), "a weak hull is pointed to the beacon that is awake")
	put(gm, UniverseManager.wrap_pos(home + Vector3(300, 200, 0)))
	check(gm._mending_beacon(true).is_empty(), "but not to one it cannot reach")

	# --- Near: the camera flies along ---
	put(gm, UniverseManager.wrap_pos(home + Vector3(60, 0, 0)))
	gm._process(0.016)
	check(map.home_pos.distance_to(home) < 0.01, "the map's house stands where a break leads")
	gm._progression.carry_relic(3)
	u.relics[3]["collected"] = true
	gm._damage_hull(500.0, "", gm.WHY_MINE)
	check(gm.is_breaking() and a.visible and not a.is_active and not gm._ink_manager.drawing_enabled, "the ship cracks first; no flying, no drawing")
	check(hud._banner_sub.text.begins_with(I18n.t("HIT BY A MINE")) and hud._banner_sub.text.contains("1"), "it says why, and how many relics are lost")
	check(hud._hull_bar.value == 0.0 and gm._progression.hull == 100.0, "the bar is empty; the rules have mended the hull already")
	var d = JSON.parse_string(FileAccess.get_file_as_string(ProgressionManager.SAVE_PATH))
	var saved: Array = d["player_pos"] if d.has("player_pos") else []
	check(saved.size() < 2 or Vector2(saved[0], saved[1]).distance_to(Vector2(home.x, home.y)) < 1.0, "closed now, it opens at the beacon")
	gm._on_warp_to_cluster(0)
	gm._on_rescue_pressed()
	check(gm.is_breaking() and not b.skip(), "no warp, no rescue, and a tap in the first moments does nothing")
	play(gm, 0.5)
	check(not a.visible and Engine.time_scale < 0.5, "it has burst, in slow motion")
	var cam0 := rig.global_position
	play(gm, 0.9)
	var cam1 := rig.global_position
	check(not map.is_expanded and cam1.distance_to(cam0) > 5.0 and is_equal_approx(Engine.time_scale, 1.0), "the camera is on its way, at full speed")
	play(gm, 0.8)
	check(b.phase == HullBreak.Phase.RETURN and hud._callout_label.text.contains(str(u.clusters[0]["name"]).to_upper()), "it says where: %s" % hud._callout_label.text)
	play(gm, 1.0)
	check(not gm.is_breaking() and a.is_active and a.visible and UniverseManager.wrapped_dist(a.position, home) < 0.1, "back at the beacon")
	check(absf(a._safe_bubble - gm._breach_grace) < 0.05 and gm._breach_grace > 2.9, "the bubble lasts as long as the protection")
	check(gm._ink_manager.drawing_enabled and a.collision_layer == 1, "and it can draw and touch again")

	# --- Over the universe's edge: the short way, and back inside after it ---
	put(gm, UniverseManager.wrap_pos(Vector3(-20, home.y, 0)))
	u.planets[u.spawn_planet_id]["pos"] = Vector3(20, home.y, 0)
	u.clusters[0]["awakened"] = false
	gm._damage_hull(500.0, "", gm.WHY_VOID)
	play(gm, 1.8)
	check(a.position.x > UniverseManager.UNIVERSE_W and not map.is_expanded, "the light takes the short way, past the edge")
	play(gm, 0.5)
	check(gm.is_breaking() and a.position.x < 60.0 and absf(rig.global_position.x - a.position.x) < 5.0, "then ship and camera are back inside together (%.0f, %.0f)" % [a.position.x, rig.global_position.x])
	play(gm, 1.0)
	check(hud._callout_label.text == I18n.t("BACK WHERE YOU STARTED: %s") % str(u.clusters[0]["name"]).to_upper(), "without a beacon: where you started")
	u.clusters[0]["awakened"] = true

	# --- Far: the map shows it; a tap skips it in solo ---
	put(gm, UniverseManager.wrap_pos(home + Vector3(300, 200, 0)))
	map._zoom = 2.5
	gm._damage_hull(500.0, "", gm.WHY_VOID)
	play(gm, 1.3)
	check(map.is_expanded and map._trip_from.is_finite() and map._trip_t > 0.0, "a long trip is drawn on the map")
	check(b.skip(), "a tap goes straight to the return")
	check(not map.is_expanded and is_equal_approx(map._zoom, 2.5) and map.mouse_filter == Control.MOUSE_FILTER_STOP, "the map closes as it was")
	play(gm, 1.0)
	check(UniverseManager.wrapped_dist(a.position, home) < 0.1 and a.is_active, "and the ship is there")

	# --- Far, to the end: the map dives onto the beacon and becomes the world ---
	put(gm, UniverseManager.wrap_pos(home + Vector3(300, 200, 0)))
	var corner := map.get_global_rect()
	gm._damage_hull(500.0, "", gm.WHY_VOID)
	play(gm, 1.0 + 1.0 / 60.0)
	check(map.get_global_rect().size.x < corner.size.x * 1.5, "the map starts from its corner")
	play(gm, 0.9)
	var whole := map.get_global_rect()
	check(whole.size.x > 500.0 and map.modulate.a == 1.0, "and has grown to the middle")
	play(gm, 0.1)
	check(b.phase == HullBreak.Phase.DIVE, "the light has landed: the dive")
	var px := map.px_per_m()
	play(gm, 0.45)
	check(map.px_per_m() > px * 5.0 and map.size.x > whole.size.x * 1.5, "the map comes closer and fills the screen")
	check(absf(map.px_per_m() / rig.px_per_m(rig.global_position.z) - 1.0) < 0.02, "drawn as big as the world behind it (%.1f, %.1f)" % [map.px_per_m(), rig.px_per_m(rig.global_position.z)])
	var shown := map.get_global_rect().position + map._to_map(home)
	check(shown.distance_to(hud.screen_of(a.position)) < 20.0, "with the beacon in the same place (%.0f px apart)" % shown.distance_to(hud.screen_of(a.position)))
	check(gm.is_breaking(), "a long trip takes a little longer")
	play(gm, 0.25)
	check(not map.is_expanded and map.px_per_m() < 1.0 and b.phase == HullBreak.Phase.RETURN, "then the small map is back in its corner")
	check(is_equal_approx(map.size.x, corner.size.x) and is_equal_approx(hud._map_backdrop.color.a, 0.88), "as it was")
	play(gm, 1.0)
	check(a.is_active and not gm.is_breaking(), "and the ship flies")

	# --- A match: the whole wait, and the world keeps its pace ---
	gm._in_match = true
	put(gm, UniverseManager.wrap_pos(home + Vector3(40, 0, 0)))
	gm._damage_hull(500.0, "", gm.WHY_METEOR)
	play(gm, 0.9)
	check(is_equal_approx(Engine.time_scale, 1.0) and not b.skip() and gm.is_breaking(), "in a match nothing slows down and nothing is skipped")
	play(gm, 1.5)
	check(gm.is_breaking(), "still away after 2.4 seconds")
	play(gm, 0.3)
	check(not gm.is_breaking(), "back after two and a half")
	gm._in_match = false

	# --- Leaving in the middle ---
	put(gm, UniverseManager.wrap_pos(home + Vector3(300, 0, 0)))
	gm._damage_hull(500.0, "", gm.WHY_CRIMSON)
	play(gm, 0.5)
	gm._pause_to_title()
	check(not gm.is_breaking() and not b.visible and Engine.time_scale == 1.0 and not hud.hull_gone, "to the title in the middle: nothing is left of it")
	gm._start_continue()
	check(a.is_active and a.visible and UniverseManager.wrapped_dist(a.position, home) < 6.0, "CONTINUE starts at the beacon (%.1f m)" % UniverseManager.wrapped_dist(a.position, home))
	done()
	return true
