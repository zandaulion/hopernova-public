class_name GameManager
extends Node

## Central orchestrator for Hopernova's Persistent Toroidal Universe Adventure:
## - 20-28 procedurally generated clusters (5 layouts, 5 biomes, rare traits) per seed
## - Constellation Awakening (Cluster Beacons + Warp Waypoints + Star Map Constellation Lines)
## - Star Relic Hunting + 4 Suit Upgrades (Fuel Tank, Jet Thruster, Starlight Brush, Aegis Shield)
## - Slingshot Rings, Drifting Golden Comets, Free Ramps, Fuel-Powered Inter-Cluster Jet
## - Auto-saving across sessions!

## For the achievements: things only this script knows happened.
signal mines_harvested(count: int)
signal hazard_struck(label: String)
signal hull_breached(lost_relics: Array)
signal rescue_used

enum GameState {
	MENU,
	PLAYING,
}

@export var astronaut_path: NodePath
@export var ink_manager_path: NodePath
@export var universe_manager_path: NodePath
@export var obstacle_manager_path: NodePath
@export var progression_manager_path: NodePath
@export var camera_rig_path: NodePath
@export var fx_manager_path: NodePath
@export var audio_manager_path: NodePath
@export var parallax_path: NodePath
@export var hud_path: NodePath

var state: GameState = GameState.MENU
var _autosave_timer: float = 15.0

# --- Stakes tuning (first pass; needs playtesting on a phone) ---
const HULL_MINE_DAMAGE := 30.0
const HULL_METEOR_DAMAGE := 20.0
var _effects_seen: Dictionary = {} # PlanetEffects.Effect -> true, once its callout has shown
const HULL_DEFENSE_DAMAGE := 10.0 # a comet from someone else's captured cluster
const VOID_RADIATION_BASE := 0.8      # hull/s anywhere in the void
const VOID_RADIATION_DEEP := 3.7      # extra hull/s once far from every cluster
const VOID_SAFE_DEPTH := 25.0         # metres from the nearest cluster edge before it ramps up
const VOID_DEEP_DEPTH := 75.0         # metres from the nearest cluster edge where it peaks
const CRIMSON_HEAT := 2.5             # hull/s while standing on a heavy crimson planet
const AWAKENED_REPAIR := 1.5          # hull/s regained inside an awakened cluster
const BREACH_GRACE := 3.0             # seconds of no hull damage once back from a breach
const MEND_REACH := 150.0             # metres: a beacon further than this is no help to a weak hull
const BREAK_FAR := 130.0              # metres: a longer trip back is drawn on the map
const MINE_HARVEST_FUEL := 8.0        # fuel per mine caught inside a drawn loop
const HOP_HINT_HOPS := 5              # the tap-to-hop hint shows until this many hops

var _breach_grace: float = 0.0
## While a broken hull is on its way back: where to ({cid, pos, beacon}, see _home()).
var _break_home: Dictionary = {}
## Laps round the current cluster's trap planet: the planet being circled, the ship's last
## angle round it, the angle turned since the last counted loop, when that loop was.
var _trap_pid: int = -1
var _trap_warned: Dictionary = {} # planet id -> true: warned about this trap already
var _trap_angle: float = 0.0
var _trap_turned: float = 0.0
var _trap_loop_ms: int = -100000
const TRAP_NEAR := 45.0  # metres: close enough to see a trap's warnings and blast
var _hops_done: int = 0
var _rift_hinted: Dictionary = {} # cluster ids whose rift hint has been shown
## The jet guide (HUD.set_jet_state): when the jet is the way on, the button wakes and an
## arrow points to the next cluster; the two-step coach shows until the first crossing (kept
## in hud.cfg), and again after waiting this long with the jet wanted.
const JET_COACH_AGAIN_S := 20.0
const JET_EDGE_HOLD_MS := 4000
var _jet_learned := false
var _jet_want_s := 0.0
var _edge_tether_ms := -100000
var _hull_warned: bool = false

var _astronaut: AstronautController
var _ink_manager: InkManager
var _universe: UniverseManager
var _obstacle_manager: ObstacleManager
var _progression: ProgressionManager
var _camera_rig: CameraRig
var _fx_manager: FXManager
var _audio_manager: AudioManager
var _parallax: BackgroundParallax
var _hud: HUDController
var _achievements: Achievements
var _tracker: AchievementTracker
var _match_tracker: MatchAchievementTracker
## What is hitting the ship while a hit is worked out (a shield may take it).
var hit_label: String = ""

# --- Match (multiplayer) state ---
var _net: Node
var _identity: PlayerIdentity
var _in_match: bool = false
## A game opened from here whose first lobby message is still to come.
var _new_game := false
var _server_has_powers := true
## Shared relics and powers (MatchPowers): this match has them; answers about our relics still
## on their way; planets a power is taking right now (one message for all of them).
var _powers := false
## The match's numbers, from the server. In solo play the usual ones.
var _rules := MatchTuning.new()
var _purse_wait := 0
var _power_planets := {}
var _power_hinted := false
var _warp_hinted := false
var _power_show: PowerShow
## Clusters a rival cleared out: id -> {until, slot}. Our ship is kept off until then.
var _closed := {}
var _conquered_ms := -100000
var _thrown := {} # the flight out: {from, to, t}
var _closed_said_ms := -100000
var _conquests := {} # cluster -> {slot, at_ms, said}
var _match_seed: int = -1
## The match goal from the server ("clusters", "race" or "planets") and the race target.
var _match_goal: String = "clusters"
var _match_race_target: int = 0
var _match_players: Array = []
var _ghosts: GhostShips
var _score_timer: float = 0.0
## Set while the link is down mid-room, so getting back in can say so.
var _link_dropped: bool = false
## Cluster picked on the star map (-1: none). Not saved.
var _waypoint_cid: int = -1


func _ready() -> void:
	_astronaut = get_node(astronaut_path) as AstronautController
	_ink_manager = get_node(ink_manager_path) as InkManager
	_universe = get_node(universe_manager_path) as UniverseManager
	_load_jet_learned()
	_obstacle_manager = get_node(obstacle_manager_path) as ObstacleManager
	_progression = get_node(progression_manager_path) as ProgressionManager
	_camera_rig = get_node(camera_rig_path) as CameraRig
	_fx_manager = get_node(fx_manager_path) as FXManager
	_audio_manager = get_node(audio_manager_path) as AudioManager
	_parallax = get_node(parallax_path) as BackgroundParallax
	_hud = get_node(hud_path) as HUDController
	# Physics interpolation, for the ship only: it moves in the 60 Hz physics step, and on a
	# faster screen (90-144 Hz, most phones and browsers) every other frame would show it
	# standing still while the camera moves on, which reads as stutter. Everything else
	# moves per frame already, so it stays off for the rest of the scene.
	get_tree().physics_interpolation = true
	if get_parent():
		get_parent().physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_astronaut.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	if PerfProbe.wanted():
		add_child(PerfProbe.new())

	_hud.hull_break.burst.connect(_on_break_burst)
	_hud.hull_break.departed.connect(_on_break_departed)
	_hud.hull_break.arrived.connect(_on_break_arrived)
	_hud.hull_break.finished.connect(_on_break_finished)

	# Wire subsystems
	_obstacle_manager.initialize(_ink_manager)
	_universe.initialize(_astronaut, _obstacle_manager, _ink_manager)

	var has_save := _progression.load_from_disk()
	if not has_save:
		_progression.reset_new_universe()

	_universe.generate_universe(_progression.universe_seed)
	_set_waypoint(-1)
	if has_save:
		_universe.apply_saved_state(_progression)
	else:
		_universe.grant_starter_planets()
	_apply_sky(_universe.sky_palette)

	_astronaut.initialize(_universe, _fx_manager, _audio_manager, _ink_manager, _obstacle_manager, _progression)
	_camera_rig.set_target(_astronaut)
	if _progression.camera_zoom > 0.0:
		_camera_rig.set_user_zoom(_progression.camera_zoom)
	_ink_manager.initialize(_universe, _camera_rig, _fx_manager, _audio_manager, _astronaut, _progression)
	if has_save:
		_ink_manager.set_fuel_exact(_progression.saved_fuel)
	_parallax.initialize(_camera_rig)
	_hud.bind_minimap(_universe, _astronaut, _camera_rig)
	_hud.update_progression(_progression)
	_hud.update_hull(_progression.hull, _progression.get_max_hull())

	# Connect signals
	_astronaut.gravity_flipped.connect(_on_gravity_flipped)
	_astronaut.hopped.connect(func(_p: Vector3) -> void: _hops_done += 1)
	_astronaut.jet_boosted.connect(_on_jet_boosted)
	_astronaut.crystal_bounced.connect(_on_crystal_bounced)
	_astronaut.crimson_escaped.connect(_on_crimson_escaped)
	_astronaut.aegis_absorbed.connect(_on_aegis_absorbed)
	_astronaut.teleported.connect(_on_teleported)
	_astronaut.shield_absorbed.connect(_on_shield_absorbed)
	_astronaut.planet_landed.connect(_on_planet_landed)
	_astronaut.universe_wrapped.connect(_on_universe_wrapped)
	_astronaut.cluster_edge_tethered.connect(_on_cluster_edge_tethered)
	_astronaut.stranded_state_changed.connect(_hud.set_stranded_visible)
	_astronaut.bumped.connect(_on_bumped)
	_astronaut.slipstream_started.connect(_on_slipstream_started)

	_universe.orb_collected.connect(_on_orb_collected)
	_universe.relic_collected.connect(_on_relic_collected)
	_universe.beacon_touched.connect(_on_beacon_touched)
	_universe.beacon_awakened.connect(_on_beacon_awakened)
	_universe.slingshot_boosted.connect(_on_slingshot_boosted)
	_universe.comet_harvested.connect(_on_comet_harvested)
	_universe.cluster_discovered.connect(_on_cluster_discovered)
	_universe.planet_claimed.connect(_on_planet_claimed)
	_universe.cluster_captured.connect(_on_cluster_captured)
	_universe.trap_heated.connect(_on_trap_heated)
	_universe.supernova.connect(_on_supernova)

	_obstacle_manager.meteor_blocked.connect(_on_meteor_blocked)
	_obstacle_manager.meteor_vortexed.connect(_on_meteor_vortexed)
	_obstacle_manager.hazard_hit_player.connect(_on_hazard_hit_player)

	_ink_manager.fuel_changed.connect(func(current: float, maximum: float, armed: bool) -> void:
		_hud.set_jet_cost(_ink_manager.jet_cost)
		_hud.update_fuel(current, maximum, armed))
	_ink_manager.singularity_created.connect(_on_singularity_created)
	_ink_manager.well_drawn.connect(func(center: Vector3, loop_r: float, life: float, rmult: float) -> void:
		if _in_match and _net and state == GameState.PLAYING:
			_net.send_well(UniverseManager.wrap_pos(center), loop_r, life, rmult))
	_ink_manager.loop_catcher = _catch_in_loop
	_ink_manager.void_ramp_blocked.connect(_on_void_ramp_blocked)
	_ink_manager.out_of_fuel.connect(_on_out_of_fuel)
	_camera_rig.zoomed_out_changed.connect(_hud.update_zoom_mode)

	_progression.progression_changed.connect(func() -> void:
		_ink_manager.sync_upgrade_stats()
		_astronaut.sync_upgrade_stats()
		_hud.update_progression(_progression)
		_hud.update_hull(_progression.hull, _progression.get_max_hull())
	)

	_progression.relics_banked.connect(_hud.bank_relics)
	_hud.continue_pressed.connect(_start_continue)
	_hud.new_universe_pressed.connect(_start_new_universe)
	_hud.jet_held_changed.connect(func(held: bool) -> void: _ink_manager.set_jet_button_held(held))
	_hud.zoom_toggle_pressed.connect(func() -> void: _camera_rig.toggle_zoom())
	_hud.rescue_pressed.connect(_on_rescue_pressed)
	_hud.mute_toggled.connect(_on_mute_toggled)
	_hud.set_muted_label(_audio_manager.is_muted())
	_hud.set_volumes(_audio_manager.effects_volume, _audio_manager.atmosphere_volume)
	_hud.volumes_changed.connect(_audio_manager.set_volumes)
	_hud.upgrade_requested.connect(_on_upgrade_requested)
	_hud.warp_cluster_requested.connect(_on_warp_to_cluster)
	_hud.jump_cluster_picked.connect(_on_jump_picked)
	_hud.waypoint_requested.connect(_on_waypoint_requested)
	_hud.set_map_rivals(func() -> Array: return _ghosts.get_map_positions() if _in_match and _ghosts else [])
	_setup_multiplayer()
	_setup_back_and_pause()
	_setup_achievements(has_save)

	state = GameState.MENU
	_ink_manager.drawing_enabled = false
	_obstacle_manager.set_spawning_enabled(false)
	_hud.show_title_screen(has_save, _universe.captured_cluster_count, _universe.clusters.size())
	_follow_invite.call_deferred()


## Achievements live in their own file. The first start with them credits what the save
## shows, so nobody starts from nothing.
func _setup_achievements(has_save: bool) -> void:
	_achievements = Achievements.new()
	_achievements.name = "Achievements"
	add_child(_achievements)
	_tracker = AchievementTracker.new()
	_tracker.name = "AchievementTracker"
	add_child(_tracker)
	_tracker.setup(self, _achievements)
	_match_tracker = MatchAchievementTracker.new()
	_match_tracker.name = "MatchAchievementTracker"
	add_child(_match_tracker)
	_match_tracker.setup(self, _achievements)
	_hud.bind_achievements(_achievements)
	_hud.achievement_shown.connect(func() -> void: _audio_manager.play_sfx("achievement"))
	if _achievements.load_from_disk() or not has_save:
		_tracker.enter_universe()
	else:
		_tracker.credit_save()


func _start_continue() -> void:
	state = GameState.PLAYING
	_ink_manager.drawing_enabled = true
	_obstacle_manager.set_spawning_enabled(true)
	_hud.show_gameplay_hud()
	_hud.update_progression(_progression)
	_hud.update_hull(_progression.hull, _progression.get_max_hull())
	_breach_grace = 0.0
	_astronaut.start_run()
	if _progression.universe_regenerated:
		_hud.show_callout(I18n.t("THE UNIVERSE HAS SHIFTED — RELICS & UPGRADES KEPT"), Color(0.55, 0.94, 1.0))


func _start_new_universe() -> void:
	_end_break()
	_progression.reset_new_universe()
	_obstacle_manager.reset_obstacles()
	_universe.generate_universe(_progression.universe_seed)
	_set_waypoint(-1)
	_universe.grant_starter_planets()
	_tracker.enter_universe()
	_apply_sky(_universe.sky_palette)
	_astronaut.sync_upgrade_stats()
	_astronaut.reset_to_start()
	_camera_rig.snap_to_target()
	_ink_manager.sync_upgrade_stats()
	_ink_manager.reset_ink()
	_universe.update_streaming(_astronaut.position, _camera_rig.global_position, true)
	_hud.update_progression(_progression)
	_hud.update_hull(_progression.hull, _progression.get_max_hull())
	_breach_grace = 0.0
	_hull_warned = false

	state = GameState.PLAYING
	_ink_manager.drawing_enabled = true
	_obstacle_manager.set_spawning_enabled(true)
	_hud.show_gameplay_hud()
	_astronaut.start_run()
	_save_now()


func _apply_sky(palette: Dictionary) -> void:
	## Each universe gets its own sky colours from the generator.
	var env_node := get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env_node == null or env_node.environment == null or env_node.environment.sky == null:
		return
	var mat := env_node.environment.sky.sky_material as ShaderMaterial
	if mat == null:
		return
	for key in palette.keys():
		mat.set_shader_parameter(key, palette[key])


## Keyboard (browsers, desktops): Space hops, like a tap.
func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if state == GameState.PLAYING and k and k.pressed and not k.echo and k.keycode == KEY_SPACE:
		_astronaut.try_jetpack_hop()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _in_match:
		_process_match(delta)
	var cid := _universe.current_cluster_id if _universe else -1
	if cid >= 0 and cid < _universe.clusters.size():
		_parallax.set_biome(int(_universe.clusters[cid]["biome"]))
		_audio_manager.set_region(int(_universe.clusters[cid]["biome"]))
	if state != GameState.PLAYING:
		return

	_universe.update_streaming(_astronaut.position, _camera_rig.global_position)
	_hud.set_map_home(_home()["pos"])
	if is_breaking():
		_obstacle_manager.update_obstacles(delta, _astronaut.position, _camera_rig.global_position, false)
		_follow_break()
		return
	_obstacle_manager.update_obstacles(delta, _astronaut.position, _camera_rig.global_position, _universe.is_current_cluster_tempest())
	_hud.update_offscreen_astronaut(_camera_rig.get_camera(), _astronaut.global_position)
	_hud.set_hop_hint_visible(_hops_done < HOP_HINT_HOPS and _astronaut.has_hop_target())

	var in_void := not _universe.is_in_cluster_ramp_zone(_astronaut.position)
	var exclude_cid := -1 if in_void else _universe.current_cluster_id
	var neighbor := _universe.get_nearest_cluster_dir_and_dist(_astronaut.position, exclude_cid)
	var beacon := _universe.get_current_cluster_beacon_delta(_astronaut.position)
	_hud.update_compass(beacon, neighbor, in_void)
	var cap := _universe.get_capture_progress(_universe.current_cluster_id)
	if not cap.is_empty() and int(cap["owner"]) != Factions.NONE and int(cap["owner"]) != Factions.me:
		cap["owner_name"] = _player_name(int(cap["owner"]))
	_hud.update_capture(cap, in_void)
	_update_defense(delta, in_void, cap)
	_update_jet_guide(delta, in_void, cap)
	_update_planet_effects(delta)
	_update_trap_laps()
	_universe.update_traps()
	# The beacon pointer: whenever this cluster's beacon is not ours and the cluster is open.
	var want_beacon := not in_void and bool(beacon.get("valid", false)) and not cap.is_empty() \
		and bool(cap["needs_beacon"]) and int(cap["owner"]) != Factions.me
	if not in_void and _conquests.has(_universe.current_cluster_id) and bool(beacon.get("valid", false)) \
			and int(_conquests[_universe.current_cluster_id]["slot"]) != Factions.me:
		want_beacon = true # touching it stops a rival's conquest
	var urgent := want_beacon and int(cap["owned"]) >= int(cap["needed"])
	var bpos := _astronaut.global_position + (beacon.get("delta", Vector3.ZERO) as Vector3)
	var mend := _mending_beacon(in_void) if _hull_warned else {}
	if mend.is_empty():
		_hud.update_beacon_pointer(_camera_rig.get_camera(), bpos, float(beacon.get("dist", 0.0)), want_beacon, urgent, delta)
	else:
		var way := mend["delta"] as Vector3
		_hud.update_beacon_pointer(_camera_rig.get_camera(), _astronaut.global_position + way, way.length(), true, false, delta, true)
	_update_waypoint(in_void)
	_update_hull_environment(delta, in_void, float(neighbor.get("edge_dist", 0.0)))

	_hud.update_universe_stats(
		I18n.t("DEEP VOID") if in_void else _universe.get_current_cluster_name(),
		I18n.t("INTER-CLUSTER VOID") if in_void else _universe.get_current_cluster_biome_label(),
		_universe.captured_cluster_count,
		_universe.clusters.size(),
		_universe.claimed_planet_count,
		_universe.planets.size(),
		_astronaut.position
	)

	_autosave_timer -= delta
	if _autosave_timer <= 0.0:
		_autosave_timer = 14.0
		_save_now()


## Is the ship resting on a planet with this effect?
func _resting_on(effect: int) -> bool:
	var p := _astronaut.active_planet
	return _astronaut.is_grounded_on_planet() and p != null and is_instance_valid(p) and p.effect == effect


## Charge planets refuel and magnet planets pull in orbs and relics while you rest on them
## (repair planets mend the hull in _update_hull_environment).
func _update_planet_effects(delta: float) -> void:
	if _resting_on(PlanetEffects.Effect.CHARGE) and _ink_manager.current_fuel < _ink_manager.max_fuel:
		_ink_manager.add_fuel(PlanetEffects.CHARGE_RATE * delta)
		_hud.bar_filling(false)
	var mag := PlanetEffects.MAGNET_RADIUS if _resting_on(PlanetEffects.Effect.MAGNET) else 0.0
	StarOrb.magnet_radius = mag
	StarRelic.magnet_radius = mag


const LANDING_SOUNDS := {
	ModelLibrary.PlanetTheme.AMETHYST_CRYSTAL: "land_crystal",
	ModelLibrary.PlanetTheme.CERULEAN_ICE: "land_ice",
	ModelLibrary.PlanetTheme.SOLAR_AMBER: "land_lava",
	ModelLibrary.PlanetTheme.CRIMSON_DWARF: "land_lava",
}
const EFFECT_SOUNDS := {
	PlanetEffects.Effect.REPAIR: "repair",
	PlanetEffects.Effect.CHARGE: "charge",
	PlanetEffects.Effect.MAGNET: "magnet",
	PlanetEffects.Effect.SHIELD: "slide",
	PlanetEffects.Effect.STICKY: "sticky",
}


func _on_planet_landed(planet: Planetoid) -> void:
	if state != GameState.PLAYING:
		return
	_audio_manager.play_sfx(str(LANDING_SOUNDS.get(planet.theme, "land")))
	if planet.effect == PlanetEffects.Effect.NONE:
		return
	if EFFECT_SOUNDS.has(planet.effect):
		_audio_manager.play_sfx(str(EFFECT_SOUNDS[planet.effect]))
	# The first time each effect is met this session, say what it does.
	if not _effects_seen.has(planet.effect):
		_effects_seen[planet.effect] = true
		_hud.show_callout(I18n.t(str(PlanetEffects.NAMES[planet.effect])), PlanetEffects.color_of(planet.effect, planet.twin_index).lerp(Color.WHITE, 0.2), 3.2)


## Counts the ship's laps round the trap planet of the cluster it is in: running on it,
## orbiting it or flying round it, anywhere within its reach. Leaving the reach starts over.
func _update_trap_laps() -> void:
	var pid := _universe.get_cluster_trap(_universe.current_cluster_id)
	var node: Planetoid = _universe.get_spawned_planet(pid) if pid >= 0 else null
	if node == null or _universe.get_trap_charge(pid) < 0:
		_trap_pid = -1
		return
	var d := _astronaut.global_position - node.global_position
	d.z = 0.0
	if d.length() > PlanetEffects.trap_reach(_universe.planets[pid]):
		_trap_pid = -1
		return
	var ang := atan2(d.y, d.x)
	if _trap_pid != pid:
		_trap_pid = pid
		_trap_angle = ang
		_trap_turned = 0.0
		if not _trap_warned.has(pid) and _universe.get_trap_charge(pid) == 0:
			# The first time near this one: say what it does before the first lap counts.
			_trap_warned[pid] = true
			_hud.show_callout(I18n.t("⚠ UNSTABLE STAR — CIRCLE IT 3 TIMES AND IT GOES SUPERNOVA"), PlanetEffects.trap_color(0), 2.6)
		return
	_trap_turned += wrapf(ang - _trap_angle, -PI, PI)
	_trap_angle = ang
	if absf(_trap_turned) >= TAU:
		_trap_turned -= signf(_trap_turned) * TAU
		_count_trap_loop(pid)


func _count_trap_loop(pid: int) -> void:
	var now := GameClock.msec()
	if now - _trap_loop_ms < int(PlanetEffects.TRAP_MIN_LOOP_S * 1000.0):
		return
	_trap_loop_ms = now
	_universe.report_trap_loop(pid)


## Is this trap planet drawn near the ship? Its node, or null.
func _near_trap(pid: int) -> Planetoid:
	var node := _universe.get_spawned_planet(pid)
	if node == null:
		return null
	var d := node.global_position - _astronaut.global_position
	d.z = 0.0
	return node if d.length() <= TRAP_NEAR else null


## A trap planet heated up (or cooled): warn whoever can see it, and the cluster's owner.
func _on_trap_heated(pid: int, cid: int, charge: int, by: int) -> void:
	if state != GameState.PLAYING or charge <= 0 or charge >= PlanetEffects.TRAP_LOOPS:
		return
	var node: Planetoid = _near_trap(pid)
	var mine := int(_universe.clusters[cid]["owner"]) == Factions.me
	if node == null and not mine:
		return
	var col := PlanetEffects.trap_color(charge)
	var left := PlanetEffects.TRAP_LOOPS - charge
	if node != null:
		_fx_manager.spawn_shockwave(node.global_position, col, node.radius * (1.8 + 0.5 * charge), 0.5)
		_fx_manager.spawn_stardust_burst(node.global_position, col, 14 + 10 * charge, 5.0 + 2.0 * charge)
		_camera_rig.add_shake(0.12 + 0.14 * charge)
		_audio_manager.play_sfx("heat", 0.0, 1.0 + 0.12 * (charge - 1), node.global_position)
	var who := "" if by == Factions.me or by == Factions.NONE or not _in_match else I18n.t("%s IS HEATING IT") % _player_name(by) + "  •  "
	var cname := str(_universe.clusters[cid]["name"]).to_upper()
	var msg := ""
	if left == 1:
		if node != null:
			msg = I18n.t("STAR CRITICAL — ONE MORE LOOP AND IT BLOWS  %d/%d") % [charge, PlanetEffects.TRAP_LOOPS]
		else:
			msg = I18n.t("STAR CRITICAL IN %s — ONE MORE LOOP AND IT BLOWS  %d/%d") % [cname, charge, PlanetEffects.TRAP_LOOPS]
		_hud.show_callout("⚠⚠ " + who + msg, col, 2.6)
	else:
		if node != null:
			msg = I18n.t("STAR HEATING UP — LOOPS TO SUPERNOVA: %d  %d/%d") % [left, charge, PlanetEffects.TRAP_LOOPS]
		else:
			msg = I18n.t("STAR HEATING UP IN %s — LOOPS TO SUPERNOVA: %d  %d/%d") % [cname, left, charge, PlanetEffects.TRAP_LOOPS]
		_hud.show_callout("⚠ " + who + msg, col, 2.2)


## A trap planet went supernova: the cluster is nobody's again.
func _on_supernova(pid: int, cid: int, by: int, prev_owner: int, wpos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	var cname := str(_universe.clusters[cid]["name"]).to_upper()
	var node: Planetoid = _near_trap(pid)
	if node != null:
		var hot := PlanetEffects.TRAP_STAGE_COLORS[PlanetEffects.TRAP_STAGE_COLORS.size() - 1]
		_fx_manager.spawn_shockwave(wpos, hot, node.radius * 7.0, 1.1)
		_fx_manager.spawn_shockwave(wpos, PlanetEffects.TRAP_STAGE_COLORS[1], node.radius * 4.5, 0.8)
		_fx_manager.spawn_shockwave(wpos, PlanetEffects.TRAP_STAGE_COLORS[0], node.radius * 10.0, 1.6)
		_fx_manager.spawn_stardust_burst(wpos, hot, 70, 16.0)
		_fx_manager.spawn_stardust_burst(wpos, PlanetEffects.TRAP_STAGE_COLORS[1], 50, 10.0)
		_camera_rig.add_shake(0.9)
		_audio_manager.play_sfx("supernova", 0.0, 1.0, wpos)
		var away := _astronaut.global_position - wpos
		away.z = 0.0
		if away.length() <= PlanetEffects.trap_reach(_universe.planets[pid]) + 4.0:
			_astronaut.apply_blast((away.normalized() if away.length() > 0.01 else Vector3.UP) * PlanetEffects.TRAP_BLAST_PUSH)
		# The capture ripple in reverse: every planet of the cluster flashes grey.
		for p in _universe.get_live_planets(cid):
			p.poke_effect()
	var col := Color(1.0, 0.62, 0.3)
	if prev_owner == Factions.me:
		var how := I18n.t("YOU BLEW IT UP") if by == Factions.me else (I18n.t("%s BLEW IT UP") % _player_name(by) if _in_match and by != Factions.NONE else I18n.t("THE STAR BLEW"))
		_hud.show_banner(I18n.t("☀ SUPERNOVA ☀"), I18n.t("%s IS NOBODY'S AGAIN") % cname + "  •  " + how, Color(1.0, 0.4, 0.25), 2.8)
	elif node != null or by == Factions.me:
		var whose := "" if prev_owner == Factions.NONE else "  •  " + I18n.t("%s LOST IT") % _player_name(prev_owner)
		_hud.show_banner(I18n.t("☀ SUPERNOVA ☀"), I18n.t("%s RESET TO 0%%") % cname + whose, col, 2.4)
	elif _in_match and prev_owner != Factions.NONE:
		_hud.show_callout(I18n.t("☀ SUPERNOVA IN %s — %s LOST IT") % [cname, _player_name(prev_owner)], col, 2.2)
	if not _in_match:
		_save_now()


func _on_teleported(from_pos: Vector3, to_pos: Vector3, twin: int) -> void:
	var col := PlanetEffects.color_of(PlanetEffects.Effect.TELEPORT, int(_universe.planets[twin]["twin_index"]))
	_fx_manager.spawn_shockwave(from_pos, col, 3.0, 0.35)
	_fx_manager.spawn_shockwave(to_pos, col, 3.0, 0.35)
	_fx_manager.spawn_stardust_burst(to_pos, col, 22, 7.0)
	_audio_manager.play_sfx("teleport")
	# Snap the camera once the twin has become the active planet (next physics step).
	get_tree().create_timer(0.06).timeout.connect(_camera_rig.snap_to_target)
	if not _effects_seen.has(PlanetEffects.Effect.TELEPORT):
		_effects_seen[PlanetEffects.Effect.TELEPORT] = true
		_hud.show_callout(I18n.t(str(PlanetEffects.NAMES[PlanetEffects.Effect.TELEPORT])), col.lerp(Color.WHITE, 0.2), 3.2)


func _on_shield_absorbed(world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	var col := PlanetEffects.color_of(PlanetEffects.Effect.SHIELD)
	_fx_manager.spawn_shockwave(world_pos, col, 3.0, 0.36)
	_audio_manager.play_sfx("absorb")
	_hud.show_callout(I18n.t("SHIELDED!"), col)


## Someone else's captured cluster fires comets from its beacon while we are inside it.
func _update_defense(delta: float, in_void: bool, cap: Dictionary) -> void:
	var holder := Factions.NONE if cap.is_empty() else int(cap["owner"])
	var hostile := not in_void and holder != Factions.NONE and holder != Factions.me
	var bpos := _universe.get_beacon_render_pos(_universe.current_cluster_id) if hostile else Vector3.INF
	var col := Factions.color_of(holder)
	var fired := _obstacle_manager.update_defense(delta, bpos, col, _astronaut)
	if fired.is_finite():
		_fx_manager.spawn_shockwave(fired, col, 2.2, 0.3)
		_audio_manager.play_sfx("fling", -5.0, 0.8, fired)


func _update_hull_environment(delta: float, in_void: bool, void_depth: float) -> void:
	if _breach_grace > 0.0:
		_breach_grace = maxf(0.0, _breach_grace - delta)
		return
	var rate := 0.0 # positive = damage per second, negative = repair
	if in_void:
		var deep := clampf((void_depth - VOID_SAFE_DEPTH) / (VOID_DEEP_DEPTH - VOID_SAFE_DEPTH), 0.0, 1.0)
		rate = VOID_RADIATION_BASE + VOID_RADIATION_DEEP * deep
	elif _resting_on(PlanetEffects.Effect.REPAIR):
		rate = -PlanetEffects.REPAIR_RATE
	elif _astronaut.is_grounded_on_planet() and _astronaut.active_planet != null \
			and is_instance_valid(_astronaut.active_planet) and _astronaut.active_planet.is_heavy_crimson():
		rate = CRIMSON_HEAT
	elif _universe.current_cluster_id >= 0 and bool(_universe.clusters[_universe.current_cluster_id]["awakened"]):
		rate = -AWAKENED_REPAIR
	if rate > 0.0:
		_hud.hull_draining()
		_damage_hull(rate * delta, "", WHY_VOID if in_void else WHY_CRIMSON)
		if is_breaking():
			return
	elif rate < 0.0 and _progression.hull < _progression.get_max_hull():
		_hud.bar_filling(true)
		_progression.hull = minf(_progression.get_max_hull(), _progression.hull - rate * delta)
	_hud.update_hull(_progression.hull, _progression.get_max_hull())


const WHY_MINE := "HIT BY A MINE"  # i18n
const WHY_METEOR := "HIT BY A METEOR"  # i18n
const WHY_COMET := "HIT BY A DEFENSE COMET"  # i18n
const WHY_VOID := "VOID RADIATION"  # i18n
const WHY_CRIMSON := "CRIMSON HEAT"  # i18n
const WHY_WARP := "THE EMERGENCY WARP WAS TOO MUCH"  # i18n


## why: what the player is told if this breaks the hull.
func _damage_hull(amount: float, callout: String, why: String = "") -> void:
	if state != GameState.PLAYING or _breach_grace > 0.0 or amount <= 0.0:
		return
	_progression.hull = maxf(0.0, _progression.hull - amount * _rules.share("hull_damage_pct"))
	_hud.update_hull(_progression.hull, _progression.get_max_hull())
	if _progression.hull <= 0.0:
		_suit_breach(why)
		return
	var ratio := _progression.hull / _progression.get_max_hull()
	if ratio < 0.3 and not _hull_warned:
		_hull_warned = true
		_audio_manager.play_sfx("warning")
		_hud.show_callout(I18n.t("⚠ HULL INTEGRITY LOW — GET TO AN AWAKENED BEACON"), Color(1.0, 0.42, 0.36))
	elif ratio > 0.45:
		_hull_warned = false
	if callout != "":
		_hud.show_callout(callout, Color(1.0, 0.35, 0.5))


## Where a broken hull takes the ship back to: the last beacon touched while it is still
## ours, otherwise the planet we started on.
func _home() -> Dictionary:
	var cid := _progression.safe_cluster_id
	if cid < 0 or cid >= _universe.clusters.size() or not bool(_universe.clusters[cid]["awakened"]):
		cid = int(_universe.planets[_universe.spawn_planet_id]["cluster_id"])
	return {"cid": cid, "pos": _universe.get_safe_respawn_pos(cid), "beacon": bool(_universe.clusters[cid]["awakened"])}


## The beacon that mends a weak hull soonest: this cluster's own (awakening it mends too), or
## from the void the nearest one that is awake. {} when none is within reach: in the void the
## jet guide then shows the way to the nearest cluster, which is what saves the ship.
func _mending_beacon(in_void: bool) -> Dictionary:
	if not in_void:
		var here := _universe.get_current_cluster_beacon_delta(_astronaut.position)
		if bool(here.get("valid", false)):
			return here
	var best := {}
	var at := UniverseManager.wrap_pos(_astronaut.position)
	for c in _universe.clusters:
		if bool(c["awakened"]):
			var d := UniverseManager.shortest_delta(at, c["beacon_pos"] as Vector3)
			if best.is_empty() or d.length() < (best["delta"] as Vector3).length():
				best = {"delta": d}
	return best if not best.is_empty() and (best["delta"] as Vector3).length() <= MEND_REACH else {}


func is_breaking() -> bool:
	return not _break_home.is_empty()


## The hull reached zero: carried relics return to where they were found, and the ship comes
## back at the last beacon it touched. The rules all change now; the next two and a half
## seconds (HullBreak) show it, and the ship takes no part until they are over.
func _suit_breach(why: String = "") -> void:
	if is_breaking():
		return
	var here := UniverseManager.wrap_pos(_astronaut.position)
	var lost := _progression.drop_carried_relics()
	if not lost.is_empty():
		_tell_relics(MatchPowers.DROP)
	var relic_ways: Array[Vector3] = []
	for rid in lost:
		if not _powers: # there the server puts them back
			_universe.restore_relic(rid)
		relic_ways.append(UniverseManager.shortest_delta(here, UniverseManager.wrap_pos(_universe.relics[rid]["pos"] as Vector3)))
	hull_breached.emit(lost)
	_break_home = _home()
	_progression.hull = _progression.get_max_hull()
	_breach_grace = BREACH_GRACE
	_hull_warned = false
	_save_now()

	_ink_manager.drop_touches()
	_ink_manager.drawing_enabled = false
	_astronaut.break_apart()
	StarOrb.magnet_radius = 0.0
	StarRelic.magnet_radius = 0.0
	_hud.hull_gone = true
	_hud.update_hull(0.0, _progression.get_max_hull())
	_hud.lose_relics(lost.size())
	_hud.close_overlays()
	_hud.hide_guides()
	var told := I18n.t(why) if why != "" else ""
	if not lost.is_empty():
		told += ("  •  " if told != "" else "") + I18n.t("RELICS LOST: %d") % lost.size()
	_hud.show_banner(I18n.t("HULL BROKEN"), told, Color(1.0, 0.5, 0.42), 1.0, true)
	_audio_manager.play_sfx("hit")
	_camera_rig.add_shake(0.45)
	var way := UniverseManager.shortest_delta(here, _break_home["pos"])
	var far := way.length() > BREAK_FAR
	_hud.hull_break.start(_astronaut.position, _break_home["pos"] if far else _astronaut.position + way, far, not _in_match,
		Factions.color_of(Factions.me), relic_ways, _camera_rig.get_focus(), _camera_rig.get_user_zoom())
	_follow_break()


## Every frame of a break: the camera, the line on the map, and in solo the slowed world.
func _follow_break() -> void:
	var b := _hud.hull_break
	_camera_rig.hold(b.camera_at(), b.camera_z())
	if b.is_far():
		_hud.move_trip(b.trip_share(), b.open_share(), b.dive_share(), b.dive_ratio, _hud.screen_of(_astronaut.position))
	# Solo only: a match is everyone's world.
	Engine.time_scale = b.world_speed() if not _in_match else 1.0


func _on_break_burst() -> void:
	_astronaut.visible = false
	_audio_manager.play_sfx("breach")
	_camera_rig.add_shake(0.6)


## The ship is at the beacon from now on, unseen; the light is what travels.
func _on_break_departed() -> void:
	_astronaut.visible = false
	var b := _hud.hull_break
	var from := _astronaut.position
	var way := UniverseManager.shortest_delta(UniverseManager.wrap_pos(from), _break_home["pos"])
	if b.is_far():
		b.dive_ratio = _camera_rig.px_per_m(_camera_rig.get_user_zoom()) / _hud.show_trip(from, way)
	_astronaut.warp_rescue_to(_break_home["pos"] if b.is_far() else from + way)
	_universe.current_cluster_id = int(_break_home["cid"])
	_universe.update_streaming(_astronaut.position, _camera_rig.global_position, true)
	_audio_manager.play_sfx("warp")


func _on_break_arrived() -> void:
	_hud.end_trip()
	# It may have come the short way, over the universe's edge: everything goes back inside.
	var inside := UniverseManager.wrap_pos(_astronaut.position)
	var shift := inside - _astronaut.position
	if shift.length() > 1.0:
		_astronaut.position = inside
		_astronaut.reset_physics_interpolation()
		_shift_world(shift, inside)
		_hud.hull_break.shift_for_wrap(shift)
		_follow_break()
	_fx_manager.spawn_shockwave(_astronaut.position, Factions.color_of(Factions.me), 4.0, 0.45)
	var cname := str(_universe.clusters[int(_break_home["cid"])]["name"]).to_upper()
	var where := I18n.t("BACK AT YOUR LAST BEACON: %s") if bool(_break_home["beacon"]) else I18n.t("BACK WHERE YOU STARTED: %s")
	_hud.show_callout(where % cname, MinimapWidget.HOME_COL, 3.0)
	_hud.hull_gone = false
	_hud.update_hull(_progression.hull, _progression.get_max_hull())
	_hud.collect_hull(_astronaut.position, _progression.hull)


func _on_break_finished() -> void:
	_end_break()
	_ink_manager.drawing_enabled = state == GameState.PLAYING
	_astronaut.come_back(BREACH_GRACE)


## Stops showing a break, wherever it was. Leaving the universe needs no more than this.
func _end_break() -> void:
	Engine.time_scale = 1.0
	if not is_breaking():
		return
	_break_home = {}
	_hud.hull_break.stop()
	_hud.end_trip()
	_hud.hull_gone = false
	_camera_rig.release()


func _bank_and_repair(cid: int, beacon_pos: Vector3) -> void:
	## Touching (or awakening) a beacon banks carried relics, repairs the suit and makes
	## this cluster the breach respawn point.
	_progression.safe_cluster_id = cid
	var was_damaged := _progression.hull < _progression.get_max_hull() - 1.0
	var banked := _bank_relics() # before the repair: how low the hull was counts
	_repair_hull(beacon_pos)
	if banked > 0:
		_audio_manager.play_sfx("bank")
		_hud.show_callout(I18n.t("✦ RELICS BANKED: %d  •  HULL REPAIRED") % banked, Color(1.0, 0.56, 0.92))
	elif was_damaged:
		_hud.show_callout(I18n.t("BEACON  •  HULL REPAIRED"), Color(0.55, 0.94, 1.0))


func _repair_hull(from: Vector3) -> void:
	var gained := _progression.get_max_hull() - _progression.hull
	_progression.hull = _progression.get_max_hull()
	_hud.update_hull(_progression.hull, _progression.get_max_hull())
	if gained >= 1.0:
		_hud.collect_hull(from, gained)


func _on_beacon_touched(cid: int, world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_bank_and_repair(cid, world_pos)
	_save_now()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if state == GameState.PLAYING:
			_save_now()
		if _in_match:
			_achievements.save() # a match saves nothing else
	# Back from the home screen finds a solo game waiting on its pause card.
	if what == NOTIFICATION_APPLICATION_PAUSED and state == GameState.PLAYING and not _in_match:
		_open_pause()


# --- Back button & pause -------------------------------------------------------------

## One place decides what Android's Back (and ESC on a keyboard) does; Godot's own
## quit-on-Back is off, so the app only closes from the title screen.
func _setup_back_and_pause() -> void:
	get_tree().quit_on_go_back = false
	var router := _BackRouter.new()
	router.gm = self
	router.process_mode = Node.PROCESS_MODE_ALWAYS # it must hear Back while paused
	add_child(router)
	_hud.pause_pressed.connect(_open_pause)
	_hud.pause_closed.connect(func() -> void: get_tree().paused = false)
	_hud.achievements_pressed.connect(_open_achievements)
	_hud.achievements.closed.connect(func() -> void:
		if not _hud.is_pause_open(): # back to the pause card otherwise
			get_tree().paused = false)
	_hud.pause_title_pressed.connect(_pause_to_title)
	_hud.pause_leave_pressed.connect(_leave_friends)


## Top-most first: the code pad, the HUD's cards (language, ship, how to play, upgrades,
## star map, pause), the friends screens; then a game opens its pause card and the
## title screen closes the app (Android Back only: ESC never quits).
func handle_back(android_back: bool) -> void:
	var mh := _hud.match_hud
	if mh.back_pad() or _hud.close_top_overlay() or mh.back():
		return
	if state == GameState.PLAYING:
		_open_pause()
	elif android_back:
		get_tree().quit()


## Solo stops the world while the card is up; a match cannot stop, so it only covers it.
func _open_pause() -> void:
	if state != GameState.PLAYING or _hud.is_pause_open():
		return
	_hud.achievements.close()
	if not _in_match:
		_save_now()
		get_tree().paused = true
	_hud.open_pause(_in_match)


## The trophy button during a game. Solo waits behind the page, a match goes on.
func _open_achievements() -> void:
	if state != GameState.PLAYING or _hud.is_pause_open():
		return
	if not _in_match:
		_save_now()
		get_tree().paused = true
	_hud.achievements.open(_in_match)


## MAIN MENU on the solo pause card: save, then the title screen as a fresh start shows it
## (the universe reloaded from the save, the ship on its planet). CONTINUE picks it up.
func _pause_to_title() -> void:
	get_tree().paused = false
	_save_now()
	_restore_solo()
	_show_title()


class _BackRouter extends Node:
	var gm: GameManager

	func _notification(what: int) -> void:
		if what == NOTIFICATION_WM_GO_BACK_REQUEST:
			gm.handle_back(true)

	func _input(event: InputEvent) -> void:
		var k := event as InputEventKey
		if k and k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			gm.handle_back(false)


func _save_now() -> void:
	if _in_match:
		return # a match never touches the solo save
	if _progression and _universe and _astronaut and _ink_manager:
		_progression.camera_zoom = _camera_rig.get_user_zoom()
		# Closed in the middle of a hull break, the game opens where the ship was going.
		var at: Vector3 = _break_home["pos"] if is_breaking() else _astronaut.position
		_progression.save_to_disk(_universe, at, _ink_manager.current_fuel)
		_achievements.save()


func _on_upgrade_requested(upgrade_key: String) -> void:
	if _progression.try_buy_upgrade(upgrade_key):
		_tell_relics(MatchPowers.BUY, ProgressionManager.UPGRADE_INFO.keys().find(upgrade_key))
		_audio_manager.play_sfx("upgrade")
		if upgrade_key == "fuel_tank":
			_ink_manager.add_fuel(35.0)
		elif upgrade_key == "aegis_hull":
			_progression.hull = minf(_progression.hull + ProgressionManager.HULL_PER_AEGIS_LEVEL, _progression.get_max_hull())
			_hud.update_hull(_progression.hull, _progression.get_max_hull())
		var title := I18n.t(str(ProgressionManager.UPGRADE_INFO[upgrade_key]["title"]))
		var lvl := _progression.get_upgrade_level(upgrade_key)
		_hud.show_callout(I18n.t("%s UPGRADED TO LV.%d!") % [title, lvl], Color(1.0, 0.88, 0.42))
		_save_now()


func _on_warp_to_cluster(cluster_id: int) -> void:
	if state != GameState.PLAYING or is_breaking():
		return
	if _is_shut(cluster_id):
		_hud.show_callout(PowerPanel.words(MatchPowers.NO_ENTRY, 0), Color(1.0, 0.7, 0.4), 1.6)
		return
	if not _universe.can_warp_from(_astronaut.position):
		# Warps only work from an awakened cluster; from anywhere else the tap sets a waypoint.
		_on_waypoint_requested(cluster_id)
		_hud.show_callout(I18n.t("NO WARP FROM HERE (ONLY FROM AN AWAKENED CLUSTER)  •  WAYPOINT SET"), Color(1.0, 0.8, 0.45))
		return
	if cluster_id == _waypoint_cid:
		_set_waypoint(-1)
	_land_in(cluster_id, _universe.get_cluster_warp_pos(cluster_id))
	_save_now()


## The ship is there at once (a warp, or a map jump).
func _land_in(cluster_id: int, dest: Vector3) -> void:
	_astronaut.warp_rescue_to(dest)
	_universe.current_cluster_id = cluster_id
	_universe.update_streaming(dest, dest, true)
	_camera_rig.snap_to_target()
	_audio_manager.play_sfx("warp")
	var cname := str(_universe.clusters[cluster_id]["name"]).to_upper()
	_hud.show_callout(I18n.t("✦ WARPED TO %s ✦") % cname, Color(0.45, 0.96, 1.0))


func _on_waypoint_requested(cluster_id: int) -> void:
	if state != GameState.PLAYING or cluster_id < 0 or cluster_id >= _universe.clusters.size():
		return
	if cluster_id == _waypoint_cid:
		_set_waypoint(-1)
		_hud.show_callout(I18n.t("WAYPOINT CLEARED"), Color(0.7, 0.85, 0.95))
		return
	if cluster_id == _universe.current_cluster_id and _universe.is_in_cluster_ramp_zone(_astronaut.position):
		_hud.show_callout(I18n.t("YOU ARE HERE"), Color(0.7, 0.85, 0.95))
		return
	_set_waypoint(cluster_id)
	_hud.show_callout(I18n.t("● WAYPOINT: %s") % str(_universe.clusters[cluster_id]["name"]).to_upper(), MinimapWidget.WAYPOINT_COL)


func _set_waypoint(cid: int) -> void:
	_waypoint_cid = cid
	_hud.set_map_waypoint(cid)


## Points the HUD at the waypoint, and clears it once you are inside that cluster.
func _update_waypoint(in_void: bool) -> void:
	var cam := _camera_rig.get_camera()
	if _waypoint_cid < 0 or _waypoint_cid >= _universe.clusters.size():
		_hud.update_waypoint_pointer(cam, Vector3.ZERO, 0.0, "", false)
		return
	var c := _universe.clusters[_waypoint_cid]
	var cname := str(c["name"]).to_upper()
	if not in_void and _universe.current_cluster_id == _waypoint_cid:
		_set_waypoint(-1)
		_hud.show_callout(I18n.t("● ARRIVED AT %s") % cname, MinimapWidget.WAYPOINT_COL)
		_hud.update_waypoint_pointer(cam, Vector3.ZERO, 0.0, "", false)
		return
	var d := UniverseManager.shortest_delta(UniverseManager.wrap_pos(_astronaut.global_position), c["center"] as Vector3)
	var dist := maxf(d.length() - float(c["radius"]), 0.0)
	_hud.update_waypoint_pointer(cam, _astronaut.global_position + d, dist, cname, true)


func _on_beacon_awakened(cid: int, cname: String, total_awakened: int, world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_collect_fuel(_ink_manager.max_fuel * _rules.share("beacon_fuel"), world_pos, Color(1.0, 0.86, 0.36), 10)
	var banked := _bank_relics()
	_progression.safe_cluster_id = cid
	_repair_hull(world_pos)
	_fx_manager.spawn_shockwave(world_pos, Color(1.0, 0.86, 0.36), 6.5, 0.65)
	_fx_manager.spawn_stardust_burst(world_pos, Color(1.0, 0.92, 0.48), 36, 9.5)
	_audio_manager.play_sfx("beacon")
	_camera_rig.add_shake(0.42)
	if GameClock.msec() - _conquered_ms < 1500:
		pass # our conquest lit it: one message is enough
	elif total_awakened >= _universe.clusters.size():
		_hud.show_callout(I18n.t("★★★ ALL %d CLUSTERS AWAKENED! UNIVERSE RESTORED! ★★★") % _universe.clusters.size(), Color(1.0, 0.94, 0.46))
	else:
		var extra := ("  •  " + I18n.t("RELICS BANKED: %d") % banked) if banked > 0 else ""
		_hud.show_callout(I18n.t("★ %s AWAKENED! (%d/%d)  •  +%d%% FUEL, FULL HULL") % [cname.to_upper(), total_awakened, _universe.clusters.size(), _rules.count("beacon_fuel")] + extra, Color(1.0, 0.9, 0.44))
	if total_awakened == 2 and not (_in_match and _warp_hinted):
		_warp_hinted = true
		get_tree().create_timer(2.4).timeout.connect(func() -> void:
			if state == GameState.PLAYING and not is_breaking():
				_hud.show_banner(I18n.t("WARP IS OPEN"), I18n.t("TAP A BEACON ON THE MAP"), Color(1.0, 0.86, 0.38), 2.6, true))
	_save_now()


func _on_planet_claimed(pid: int, cid: int, owner: int, world_pos: Vector3, prev: int) -> void:
	if state != GameState.PLAYING:
		return
	var col := Factions.color_of(owner)
	var taken := prev != Factions.NONE and owner != Factions.NONE and prev != owner
	# Anyone's takeover shows on the planet: the old owner's colour breaks off as sparks and
	# a ring of the new one rolls out (the planet floods itself, see Planetoid).
	if taken and world_pos != Vector3.INF:
		var node := _universe.get_spawned_planet(pid)
		var r := node.radius if node else 2.8
		_fx_manager.spawn_stardust_burst(world_pos, Factions.color_of(prev), 46, 9.0)
		_fx_manager.spawn_shockwave(world_pos, col, r * 2.4, 0.6)
	if _in_match and owner != Factions.NONE:
		_hud.match_hud.update_scores(_live_scores())
		_hud.match_hud.pop_score(owner, 1)
		if _power_planets.has(pid):
			if taken:
				_hud.match_hud.pop_score(prev, -1)
			return # the power says it once for all of them
		if taken:
			_hud.match_hud.pop_score(prev, -1)
			if prev == Factions.me and _ghosts:
				_ghosts.flash_name(owner) # who just took it from you
	if owner != Factions.me:
		return
	if world_pos != Vector3.INF:
		_fx_manager.spawn_shockwave(_astronaut.global_position, col, 3.2, 0.4)
	if taken:
		_audio_manager.play_sfx("take")
		_camera_rig.add_shake(0.25)
	else:
		_audio_manager.play_sfx("claim")
	var prog := _universe.get_capture_progress(cid)
	if bool(prog["captured"]):
		return # the capture callout says the rest
	var left := int(prog["needed"]) - int(prog["owned"])
	var tail := ""
	if left <= 0 and bool(prog["needs_beacon"]) and not bool(prog["beacon"]):
		tail = "  •  " + I18n.t("NOW AWAKEN THE BEACON")
	if taken:
		_hud.show_callout(I18n.t("TAKEN FROM %s!  %d/%d") % [_player_name(prev), int(prog["owned"]), int(prog["total"])] + tail, col, 1.6)
	else:
		_hud.show_callout(I18n.t("PLANET CLAIMED  %d/%d") % [int(prog["owned"]), int(prog["total"])] + tail, col, 1.1)


func _on_cluster_captured(cid: int, cname: String, owner: int) -> void:
	if state != GameState.PLAYING:
		return
	_play_capture_fx(cid, owner)
	if owner != Factions.me:
		return
	var col := Factions.color_of(owner)
	_fx_manager.spawn_stardust_burst(_astronaut.global_position, col, 60, 12.0)
	_audio_manager.play_sfx("cluster" if _universe.captured_cluster_count < _universe.clusters.size() else "win")
	_camera_rig.add_shake(0.5)
	_hud.collect_relic(_astronaut.global_position, false)
	_progression.add_relic(1)
	var total := _universe.clusters.size()
	if _universe.captured_cluster_count >= total:
		_hud.show_banner(I18n.t("★ THE UNIVERSE IS YOURS ★"), I18n.t("ALL %d CLUSTERS CAPTURED") % total, col, 4.0)
	else:
		_hud.show_banner(I18n.t("★ CLUSTER CAPTURED ★"), "%s  •  %d/%d  •  +1 ✦" % [cname.to_upper(), _universe.captured_cluster_count, total], col)
	_save_now()


## A capture ripples out from the cluster's centre: each drawn planet rings in turn, the
## capture ring runs its light round (CaptureRing.play_capture), then one big wave.
func _play_capture_fx(cid: int, owner: int) -> void:
	var col := Factions.color_of(owner)
	var c := _universe.clusters[cid]
	var center_world := c["center"] as Vector3
	var center := _astronaut.global_position + UniverseManager.shortest_delta(UniverseManager.wrap_pos(_astronaut.global_position), center_world)
	var ring_r := float(c["ring_radius"])
	for p in _universe.get_live_planets(cid):
		var d := UniverseManager.wrapped_dist(center_world, UniverseManager.wrap_pos(p.global_position))
		var delay := 0.05 + clampf(d / ring_r, 0.0, 1.0) * 0.9
		# By id, not the node: a lambda that captured a node freed since logs an error.
		var planet_id := p.get_instance_id()
		get_tree().create_timer(delay).timeout.connect(func() -> void:
			var planet := instance_from_id(planet_id) as Planetoid
			if is_instance_valid(planet):
				_fx_manager.spawn_shockwave(planet.global_position, col, planet.radius * 2.4 + 1.5, 0.55)
				_fx_manager.spawn_stardust_burst(planet.global_position, col, 10, 5.0))
	get_tree().create_timer(1.1).timeout.connect(func() -> void:
		_fx_manager.spawn_shockwave(center, col, ring_r * 1.15, 1.3)
		_fx_manager.spawn_shockwave(center, col.lerp(Color.WHITE, 0.5), ring_r * 0.6, 0.9))


func _on_relic_collected(rid: int, world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	if _powers: # one relic for everyone: the server says who was first
		_net.send_relic(MatchPowers.GRAB, rid, UniverseManager.wrap_pos(_astronaut.position), _astronaut.velocity)
		return
	_take_relic(rid, world_pos)


func _take_relic(rid: int, world_pos: Vector3) -> void:
	_hud.collect_relic(world_pos, true)
	_progression.carry_relic(rid)
	_fx_manager.spawn_shockwave(world_pos, Color(1.0, 0.42, 0.88), 4.0, 0.45)
	_fx_manager.spawn_stardust_burst(world_pos, Color(1.0, 0.56, 0.92), 10, 5.0)
	_audio_manager.play_sfx("relic")
	_hud.show_callout(I18n.t("✦ STAR RELIC! BANK IT AT AN AWAKENED BEACON (%d CARRIED)") % _progression.carried_relics.size(), Color(1.0, 0.56, 0.92))
	_save_now()


func _on_slingshot_boosted(world_pos: Vector3, boost_vel: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_astronaut.apply_slingshot_boost(boost_vel)
	_collect_fuel(4.0, world_pos, Color(0.4, 0.96, 1.0), 3)
	_fx_manager.spawn_shockwave(world_pos, Color(0.4, 0.96, 1.0), 3.6, 0.38)
	_audio_manager.play_sfx("sling")
	_camera_rig.add_shake(0.22)


func _on_comet_harvested(world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_collect_fuel(_rules.num("comet_fuel"), world_pos, Color(1.0, 0.76, 0.24), 10)
	_fx_manager.spawn_shockwave(world_pos, Color(1.0, 0.86, 0.36), 4.2, 0.42)
	_fx_manager.spawn_stardust_burst(world_pos, Color(1.0, 0.9, 0.42), 10, 5.0)
	_audio_manager.play_sfx("comet")
	_hud.show_callout(I18n.t("☄ GOLDEN COMET HARVESTED!  +%d%% FUEL") % _rules.count("comet_fuel"), Color(1.0, 0.9, 0.42))


func _on_aegis_absorbed(world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_collect_fuel(5.0, world_pos, Color(0.38, 0.98, 1.0), 3)
	_fx_manager.spawn_shockwave(world_pos, Color(0.32, 0.96, 1.0), 3.8, 0.4)
	_audio_manager.play_sfx("absorb")
	_hud.show_callout(I18n.t("🛡 AEGIS SHIELD ABSORBED THE HIT!"), Color(0.38, 0.98, 1.0))


## The ship went round the universe's edge: everything drawn goes along, so nothing jumps.
func _shift_world(shift: Vector3, new_pos: Vector3) -> void:
	_camera_rig.shift_for_wrap(shift)
	_ink_manager.shift_for_wrap(shift)
	_obstacle_manager.shift_for_wrap(shift)
	_parallax.shift_for_wrap(shift)
	_universe.shift_live_nodes_for_wrap(shift, new_pos)


func _on_universe_wrapped(shift: Vector3, new_pos: Vector3) -> void:
	_shift_world(shift, new_pos)
	_hud.show_callout(I18n.t("✦ UNIVERSE EDGE WRAPPED ✦"), Color(0.55, 0.94, 1.0))


func _on_cluster_discovered(_cid: int, cname: String, total_disc: int) -> void:
	if state != GameState.PLAYING:
		return
	_collect_fuel(_rules.num("cluster_fuel"), _astronaut.global_position, Color(1.0, 0.9, 0.45), 5)
	_audio_manager.play_sfx("discover")
	_hud.show_callout(I18n.t("ENTERED %s  (%d/%d)  +%d%% FUEL") % [cname.to_upper(), total_disc, _universe.clusters.size(), _rules.count("cluster_fuel")], Color(1.0, 0.9, 0.45))


func _on_gravity_flipped(new_planet: Planetoid, _world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_camera_rig.add_shake(0.22)
	# First time at a rift's edge in a cluster: say what it is and what to do.
	var pid := new_planet.planet_id
	if pid >= 0 and pid < _universe.planets.size() and bool(_universe.planets[pid].get("rift_edge", false)):
		var cid := int(_universe.planets[pid]["cluster_id"])
		if not _rift_hinted.has(cid) and not bool(_universe.clusters[cid]["awakened"]):
			_rift_hinted[cid] = true
			_hud.show_callout(I18n.t("RIFT — TOO WIDE TO HOP. DRAW A PATH ACROSS"), Color(1.0, 0.84, 0.42), 3.2)


func _catch_in_loop(center: Vector3, radius: float) -> bool:
	## A loop drawn around a mine harvests it instead of making a vortex; one drawn all the
	## way round the trap planet counts as circling it.
	if state != GameState.PLAYING:
		return false
	var tp := _universe.get_cluster_trap(_universe.current_cluster_id)
	var tnode: Planetoid = _universe.get_spawned_planet(tp) if tp >= 0 else null
	if tnode != null and _universe.get_trap_charge(tp) >= 0:
		var off := tnode.global_position - center
		off.z = 0.0
		if off.length() + tnode.radius * 0.8 <= radius:
			_fx_manager.spawn_shockwave(tnode.global_position, PlanetEffects.trap_color(_universe.get_trap_charge(tp)), tnode.radius * 1.6, 0.4)
			_count_trap_loop(tp)
			return true
	var caught := _obstacle_manager.capture_mines_in(center, radius)
	if caught.is_empty():
		return false
	mines_harvested.emit(caught.size())
	for p in caught:
		_fx_manager.spawn_shockwave(p, Color(1.0, 0.55, 0.3), 3.0, 0.4)
		_fx_manager.spawn_stardust_burst(p, Color(1.0, 0.7, 0.35), 10, 5.0)
		_collect_fuel(MINE_HARVEST_FUEL, p, Color(1.0, 0.62, 0.3), 4)
	_audio_manager.play_sfx("harvest")
	return true


## The jet is the way on when this cluster is already ours, or the ship is out at its edge.
func _update_jet_guide(delta: float, in_void: bool, cap: Dictionary) -> void:
	var mine := not cap.is_empty() and int(cap["owner"]) == Factions.me
	var at_edge := in_void or GameClock.msec() - _edge_tether_ms < JET_EDGE_HOLD_MS
	var target := _universe.get_jet_target(_astronaut.position, -1 if in_void else _universe.current_cluster_id)
	var wanted := (mine or at_edge) and not _astronaut.is_jet_coasting() \
		and not (target.get("cluster", {}) as Dictionary).is_empty() and _astronaut.is_active
	var need_fuel := wanted and _ink_manager.current_fuel < _ink_manager.jet_cost
	_jet_want_s = _jet_want_s + delta if wanted and not need_fuel else 0.0
	var coach := wanted and not need_fuel and (not _jet_learned or _jet_want_s > JET_COACH_AGAIN_S)
	var cam := _camera_rig.get_camera()
	var ship_s := cam.unproject_position(_astronaut.global_position)
	var d := target.get("delta", Vector3.RIGHT) as Vector3
	var flat := Vector3(d.x, d.y, 0.0).normalized()
	var tip_s := cam.unproject_position(_astronaut.global_position + flat * 4.0)
	_hud.set_jet_state(wanted, need_fuel, coach, _ink_manager.is_jet_armed(), ship_s, tip_s - ship_s)


func _load_jet_learned() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(HUDController.HUD_CFG) == OK:
		_jet_learned = bool(cfg.get_value("tips", "jet_learned", false))


func _on_jet_boosted(_world_pos: Vector3, _dir: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_jet_want_s = 0.0
	if not _jet_learned:
		_jet_learned = true
		var cfg := ConfigFile.new()
		cfg.load(HUDController.HUD_CFG)
		cfg.set_value("tips", "jet_learned", true)
		cfg.save(HUDController.HUD_CFG)
	_audio_manager.play_sfx("jet")
	_camera_rig.add_shake(0.28)
	_hud.show_callout(I18n.t("⚡ INTER-CLUSTER JET ENGAGED!"), Color(0.28, 0.96, 1.0))


func _on_singularity_created(_world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_hud.show_callout(I18n.t("BLUE SINGULARITY!"), Color(0.45, 0.68, 1.0))


func _on_void_ramp_blocked(_world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_hud.show_callout(I18n.t("DEEP VOID — TAP ⚡ JET, THEN SWIPE"), Color(0.45, 0.92, 1.0))


func _on_cluster_edge_tethered(_world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_edge_tether_ms = GameClock.msec()
	if not _closed.is_empty():
		return # thrown out a moment ago: there is no need to leave
	_hud.show_callout(I18n.t("CLUSTER EDGE — TAP ⚡ JET, THEN SWIPE TO LEAVE"), Color(0.35, 0.95, 1.0))


func _on_out_of_fuel(_world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_audio_manager.play_sfx("empty")
	_hud.show_callout(I18n.t("NOT ENOUGH FUEL — GATHER ORBS OR CHASE A GOLDEN COMET!"), Color(1.0, 0.48, 0.36))


func _on_rescue_pressed() -> void:
	if state != GameState.PLAYING or is_breaking():
		return
	# The emergency warp strains the suit; if it cannot take the strain it is a breach.
	var strain := _rules.num("rescue_hull")
	if _breach_grace <= 0.0 and _progression.hull <= strain:
		_progression.hull = 0.0
		_suit_breach(WHY_WARP)
		return
	if _breach_grace <= 0.0:
		_progression.hull -= strain
	rescue_used.emit()
	_hud.update_hull(_progression.hull, _progression.get_max_hull())
	var safe_pos := _universe.get_rescue_position_near(_astronaut.position)
	_astronaut.warp_rescue_to(safe_pos)
	_universe.update_streaming(safe_pos, safe_pos, true)
	_camera_rig.snap_to_target()
	_audio_manager.play_sfx("warp", -1.0, 0.9)
	_hud.show_callout(I18n.t("EMERGENCY WARP  •  HULL -%d") % int(strain), Color(1.0, 0.62, 0.4))


func _on_crystal_bounced(_world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_camera_rig.add_shake(0.28)


func _on_crimson_escaped(world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_collect_fuel(8.0, world_pos, Color(1.0, 0.45, 0.32), 4)
	_fx_manager.spawn_shockwave(world_pos, Color(1.0, 0.36, 0.26), 3.6, 0.42)
	_audio_manager.play_sfx("harvest", 0.0, 1.12)


func _on_meteor_blocked(world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_collect_fuel(5.0, world_pos, Color(1.0, 0.72, 0.34), 3)
	_fx_manager.spawn_shockwave(world_pos, Color(1.0, 0.78, 0.34), 2.8, 0.36)
	_fx_manager.spawn_stardust_burst(world_pos, Color(1.0, 0.56, 0.28), 12, 6.0)
	_audio_manager.play_sfx("absorb", 0.0, 1.1, world_pos)
	_camera_rig.add_shake(0.26)


func _on_meteor_vortexed(world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_collect_fuel(6.0, world_pos, Color(0.45, 0.68, 1.0), 3)
	_fx_manager.spawn_shockwave(world_pos, Color(0.28, 0.54, 1.0), 3.2, 0.4)
	_fx_manager.spawn_stardust_burst(world_pos, Color(0.42, 0.66, 1.0), 12, 6.0)
	_audio_manager.play_sfx("harvest", 0.0, 0.94, world_pos)


func _on_hazard_hit_player(world_pos: Vector3, impulse: Vector3, label: String) -> void:
	if state != GameState.PLAYING:
		return
	hit_label = label
	var struck := _astronaut.apply_hazard_knockback(impulse)
	hit_label = ""
	if not struck:
		return
	hazard_struck.emit(label)
	var dmg := HULL_METEOR_DAMAGE
	var why := WHY_METEOR
	if label.contains("MINE"):
		dmg = HULL_MINE_DAMAGE
		why = WHY_MINE
	elif label.contains("DEFENSE"):
		dmg = HULL_DEFENSE_DAMAGE
		why = WHY_COMET
	_damage_hull(dmg, "", why)
	if state != GameState.PLAYING or _breach_grace > 0.0:
		return # the hit caused a breach; the break says what happened
	_fx_manager.spawn_shockwave(world_pos, Color(1.0, 0.22, 0.42), 3.5, 0.42)
	_fx_manager.spawn_stardust_burst(world_pos, Color(1.0, 0.3, 0.45), 26, 8.5)
	_audio_manager.play_sfx("hit")
	_camera_rig.add_shake(0.55)
	_hud.show_callout(I18n.t(label), Color(1.0, 0.35, 0.5))


## Fuel found in the world: it counts at once, and lights show where it goes.
func _collect_fuel(amount: float, world_pos: Vector3, color: Color, lights: int) -> void:
	var before := _ink_manager.current_fuel
	_ink_manager.add_fuel(amount)
	_hud.collect_fuel(world_pos, _ink_manager.current_fuel - before, color, lights)


func _on_orb_collected(world_pos: Vector3) -> void:
	if state != GameState.PLAYING:
		return
	_collect_fuel(_universe.get_orb_fuel(_universe.current_cluster_id) * _rules.share("orb_fuel_pct"), world_pos, Color(1.0, 0.86, 0.36), 2)
	_fx_manager.spawn_stardust_burst(world_pos, Color(1.0, 0.9, 0.42), 6, 3.5)
	_audio_manager.play_sfx("orb")


func _on_mute_toggled() -> void:
	var new_muted := not _audio_manager.is_muted()
	_audio_manager.set_muted(new_muted)
	_hud.set_muted_label(new_muted)


# --- Playing with friends --------------------------------------------------------------
# The phone flies its own ship as always. Touching a planet or beacon becomes a request to
# the server (UniverseManager.match_mode), whose answers come back as ownership changes.
# The solo universe is saved before a match and loaded back after it.

func _setup_multiplayer() -> void:
	_net = get_node_or_null("/root/Net")
	_identity = PlayerIdentity.load_or_create()
	var mh := _hud.match_hud
	_wear_solo_look()
	_hud.set_look_icon(_identity.ship, Factions.COLORS[_identity.color])
	if _net:
		_net.set_look(_identity.ship, _identity.color)
	_hud.hangar_pressed.connect(_open_hangar)
	mh.hangar_pressed.connect(_open_hangar)
	_hud.hangar.look_changed.connect(func(ship: String, color: int) -> void:
		_identity.ship = ship
		_identity.color = color
		_hud.set_look_icon(ship, Factions.COLORS[color])
		if _in_match:
			# The server decides the colour in a game; the ship shows at once.
			_astronaut.set_ship_look(ship, Factions.color_index(Factions.me))
		else:
			_wear_solo_look())
	_hud.hangar.closed.connect(func() -> void:
		_identity.save()
		if _net:
			_net.set_look(_identity.ship, _identity.color))
	_hud.friends_pressed.connect(func() -> void:
		_hud.hide_title_screen()
		mh.show_menu(_identity.pilot_name))
	mh.back_pressed.connect(func() -> void:
		mh.hide_all()
		_show_title())
	mh.rename_pressed.connect(func() -> void:
		_identity.reroll_name()
		_identity.save()
		mh.set_pilot_name(_identity.pilot_name))
	if _net == null:
		return
	mh.host_pressed.connect(func() -> void:
		_new_game = true
		mh.set_busy(true)
		mh.set_status(I18n.t("CONNECTING…"))
		_net.host_room(_identity.pilot_name, _identity.device_id))
	mh.join_pressed.connect(func(code: String) -> void:
		_new_game = false
		mh.set_busy(true)
		mh.set_status(I18n.t("CONNECTING…"))
		_net.join_room(code, _identity.pilot_name, _identity.device_id))
	mh.start_pressed.connect(func(s: Dictionary) -> void: _net.start_match(s))
	mh.settings_changed.connect(func(s: Dictionary) -> void:
		if not _server_has_powers:
			s.erase("powers") # not chosen here: this server has none
		_identity.match_settings.merge(s, true)
		_identity.save()
		_net.send_settings(s))
	mh.board_pressed.connect(func() -> void:
		mh.show_board_loading()
		_net.request_board(_identity.device_id))
	mh.games_wanted.connect(_net.request_games)
	_net.games_received.connect(mh.show_games)
	mh.open_changed.connect(_net.set_open)
	mh.remove_pressed.connect(_net.remove_player)
	_net.board_received.connect(func(rows: Array) -> void: mh.show_board(rows))
	mh.leave_pressed.connect(_leave_friends)

	_net.connection_failed.connect(_on_net_failed)
	_net.server_message.connect(func(text: String) -> void:
		mh.set_busy(false)
		mh.set_status(I18n.server(text)))
	_net.disconnected.connect(_on_net_disconnected)
	_net.room_joined.connect(func(code: String, _slot: int) -> void:
		_identity.remember_room(code)
		if not _in_match and not mh.is_results_open():
			mh.show_lobby(code, _net.invite_url(code)))
	_net.reconnecting.connect(func(attempt: int) -> void:
		_link_dropped = true
		if _in_match:
			if attempt == 1 or attempt % 3 == 0:
				_hud.show_callout(I18n.t("CONNECTION LOST — RECONNECTING…"), Color(1.0, 0.7, 0.4), 2.5)
		else:
			mh.set_lobby_note(I18n.t("CONNECTION LOST — RECONNECTING…")))
	_net.reconnected.connect(func() -> void:
		if _link_dropped and _in_match:
			_hud.show_callout(I18n.t("BACK IN THE GAME"), Color(0.55, 0.94, 1.0), 1.8)
		_link_dropped = false)
	_net.rejoin_failed.connect(_on_rejoin_failed)
	_net.clock_tick.connect(func(remaining: int, away: PackedInt32Array) -> void:
		if _in_match:
			mh.sync_clock(remaining)
			mh.set_away(away)
			_match_tracker.sync_clock(remaining)
			_match_tracker.set_away(away))
	_net.lobby_updated.connect(func(players: Array, host_slot: int, settings: Dictionary) -> void:
		if not _in_match and not _match_players.is_empty() and players.size() > _match_players.size():
			_audio_manager.play_sfx("join")
		_match_players = players
		if _in_match:
			_wear_match_looks()
		if _ghosts:
			_ghosts.set_players(players)
		_server_has_powers = settings.has("powers")
		if _new_game and host_slot == _net.my_slot:
			# A game just opened: it starts with what this player chose last time.
			_new_game = false
			var chosen := MatchHud.starting_settings(_identity.match_settings, settings.get("usual"))
			settings = settings.merged(chosen, true)
			if not _server_has_powers:
				settings.erase("powers")
			_net.send_settings(chosen)
			if mh.wants_open():
				_net.set_open(true)
		mh.update_lobby(players, host_slot, _net.my_slot, settings))
	_net.match_started.connect(_on_match_started)
	_net.planet_owner_changed.connect(func(pid: int, owner: int) -> void:
		if _in_match:
			_universe.claim_planet(pid, owner))
	_net.beacon_owner_changed.connect(func(cid: int, owner: int) -> void:
		if _in_match:
			_universe.apply_beacon_owner(cid, owner))
	_net.ghosts_updated.connect(func(data: PackedFloat32Array) -> void:
		if _ghosts:
			_ghosts.apply_reports(data))
	_net.match_over.connect(_on_match_over)
	_net.planet_defended.connect(_on_planet_defended)
	_net.planet_guarded.connect(func(_pid: int, _by: int) -> void: _match_tracker.on_guarded())
	_net.rival_well.connect(_on_rival_well)
	_net.relic_changed.connect(_on_relic_changed)
	_net.purse_changed.connect(_on_purse)
	_net.power_used.connect(_on_power_used)
	_hud.power_panel.power_pressed.connect(_use_power)
	_net.trap_state_changed.connect(func(pid: int, charge: int, by: int) -> void:
		if _in_match:
			_universe.apply_trap_state(pid, charge, by))
	_universe.trap_loop_requested.connect(func(pid: int) -> void:
		_net.send_trap_loop(pid, UniverseManager.wrap_pos(_astronaut.position), _astronaut.velocity))

	_universe.claim_requested.connect(func(pid: int) -> void:
		_net.send_claim(pid, UniverseManager.wrap_pos(_astronaut.position), _astronaut.velocity))
	_universe.beacon_requested.connect(func(cid: int) -> void:
		_net.send_beacon(cid, UniverseManager.wrap_pos(_astronaut.position), _astronaut.velocity))
	_universe.planet_lost.connect(func(pid: int, _cid: int, by: int) -> void:
		if _in_match and state == GameState.PLAYING and not _power_planets.has(pid):
			_audio_manager.play_sfx("lost", 0.0, 1.0, _place_of(_universe.planets[pid]["pos"]))
			_hud.show_callout(I18n.t("%s TOOK ONE OF YOUR PLANETS") % _player_name(by), Factions.color_of(by), 1.4))
	_universe.beacon_lost.connect(func(cid: int, cname: String, by: int) -> void:
		if _in_match and state == GameState.PLAYING:
			_audio_manager.play_sfx("lost", 1.0, 0.89, _place_of(_universe.clusters[cid]["center"]))
			_hud.show_callout(I18n.t("%s TOOK THE %s BEACON") % [_player_name(by), cname.to_upper()], Factions.color_of(by), 2.0))
	_universe.cluster_captured.connect(func(_cid: int, cname: String, owner: int) -> void:
		if _in_match and state == GameState.PLAYING and owner != Factions.me:
			_hud.show_callout(I18n.t("★ %s CAPTURED %s") % [_player_name(owner), cname.to_upper()], Factions.color_of(owner), 2.4))
	_universe.cluster_lost.connect(func(_cid: int, cname: String, prev: int) -> void:
		if not _in_match or state != GameState.PLAYING or prev != Factions.me:
			return
		var by := int(_universe.clusters[_cid]["owner"])
		_audio_manager.play_sfx("cluster_lost")
		_hud.show_banner(I18n.t("CLUSTER LOST"), I18n.t("%s TOOK %s") % [_player_name(by), cname.to_upper()], Factions.color_of(by), 2.0))


func _on_match_started(info: Dictionary) -> void:
	var seed_val := int(info.get("seed", 0))
	Factions.me = int(info.get("slot", 0))
	_match_players = info.get("players", [])
	Factions.use_player_colors(_match_players)
	_astronaut.set_ship_look(_my_ship(), Factions.color_index(Factions.me))
	_apply_rules(MatchTuning.from_server(info.get("tuning")))
	if _in_match and seed_val == _match_seed:
		# Back after a dropped connection: same universe, just catch up.
		_universe.apply_match_snapshot(info.get("planet_owners", PackedInt32Array()), info.get("beacon_owners", PackedInt32Array()), info.get("cluster_owners", PackedInt32Array()), info.get("trap_charge", {}))
		_apply_powers(info)
		_hud.match_hud.show_match_bar(int(info.get("remaining_ms", 0)))
		_ghosts.set_players(_match_players)
		_match_tracker.start(info, true)
		return
	if state == GameState.PLAYING and not _in_match:
		_save_now()
	_end_break()
	_in_match = true
	_hud.set_look_editable(false)
	_match_seed = seed_val
	_progression.reset_new_universe() # everyone starts equal: no upgrades, no relics
	_obstacle_manager.reset_obstacles()
	_universe.match_mode = true
	_universe.capture_share = float(info.get("share", UniverseManager.CAPTURE_PLANET_SHARE))
	_universe.capture_needs_beacon = bool(info.get("beacon_needed", true))
	_match_goal = str(info.get("goal", "clusters"))
	_match_race_target = int(info.get("race_target", 0))
	_universe.generate_universe(seed_val, int(info.get("size", UniverseManager.SIZE_MEDIUM)))
	_set_waypoint(-1)
	if _universe.planets.size() != int(info.get("planet_count", -1)) or _universe.clusters.size() != int(info.get("cluster_count", -1)):
		push_warning("match universe differs from the server's: %d/%d planets" % [_universe.planets.size(), int(info.get("planet_count", -1))])
	_universe.apply_match_snapshot(info.get("planet_owners", PackedInt32Array()), info.get("beacon_owners", PackedInt32Array()), info.get("cluster_owners", PackedInt32Array()), info.get("trap_charge", {}))
	_universe.set_spawn_cluster(int(info.get("spawn_cluster", 0)))
	_progression.safe_cluster_id = _universe.current_cluster_id
	_power_hinted = false
	_warp_hinted = false
	_apply_powers(info)
	_apply_sky(_universe.sky_palette)
	_astronaut.sync_upgrade_stats()
	_astronaut.reset_to_start()
	_camera_rig.snap_to_target()
	_ink_manager.sync_upgrade_stats()
	_ink_manager.reset_ink()
	_universe.update_streaming(_astronaut.position, _camera_rig.global_position, true)
	_hud.update_progression(_progression)
	_hud.update_hull(_progression.hull, _progression.get_max_hull())
	_breach_grace = 0.0
	_hull_warned = false

	if _ghosts == null:
		_ghosts = GhostShips.new()
		_ghosts.name = "GhostShips"
		get_parent().add_child(_ghosts)
		_ghosts.setup(_astronaut)
		_ghosts.universe = _universe
		_universe.pilot_pos_of = func(slot: int) -> Vector3:
			return _ghosts.render_pos_of(slot) if _ghosts else Vector3.INF
	_ghosts.clear()
	_ghosts.set_players(_match_players)

	state = GameState.PLAYING
	_ink_manager.drawing_enabled = true
	_obstacle_manager.set_spawning_enabled(true)
	_hud.show_gameplay_hud()
	_hud.match_hud.show_match_bar(int(info.get("remaining_ms", 0)))
	_score_timer = 0.0
	_match_tracker.start(info, false)
	_astronaut.start_run()
	_hud.match_hud.set_goal(_match_goal, _match_race_target)
	var go := I18n.t("GO!  TOUCH PLANETS & AWAKEN BEACONS — MOST CLUSTERS WINS")
	if _match_goal == "race":
		go = I18n.t("GO!  FIRST TO HOLD %d CLUSTERS WINS") % _match_race_target
	elif _match_goal == "planets":
		go = I18n.t("GO!  TOUCH PLANETS — MOST PLANETS WINS")
	_last_tick = -1
	_audio_manager.play_sfx("start")
	_hud.show_callout(go, Factions.color_of(Factions.me), 3.0)


func _open_hangar() -> void:
	if _in_match:
		_hud.show_callout(I18n.t("YOUR SHIP IS SET FOR THIS MATCH — CHANGE IT IN THE LOBBY"), Color(0.56, 1.0, 0.42), 2.0)
		return
	_hud.hangar.open(_identity.ship, _identity.color)


## Solo: the pilot's own ship and colour, on the ship and on every claimed planet.
func _wear_solo_look() -> void:
	Factions.use_solo_color(_identity.color)
	_astronaut.set_ship_look(_identity.ship, _identity.color)
	_universe.refresh_owner_colors()


## In a match: everyone's colours as the server has them (they can change while people
## join), and this phone's ship in the colour it was given.
func _wear_match_looks() -> void:
	Factions.use_player_colors(_match_players)
	_astronaut.set_ship_look(_my_ship(), Factions.color_index(Factions.me))
	_universe.refresh_owner_colors()


func _my_ship() -> String:
	for p in _match_players:
		if int(p["slot"]) == Factions.me and (p as Dictionary).has("ship"):
			return str(p["ship"])
	return _identity.ship


## The last ten seconds of a match tick, the last three a little higher.
var _last_tick: int = -1


func _tick_last_seconds() -> void:
	var s := ceili(_hud.match_hud.remaining_ms() / 1000.0)
	if s == _last_tick or s < 1 or s > 10:
		return
	_last_tick = s
	_audio_manager.play_sfx("tick", 0.0 if s > 3 else 3.0, 1.0 if s > 3 else 1.26)


## A place in the universe as the camera sees it: its copy nearest the ship.
func _place_of(pos: Vector3) -> Vector3:
	return _astronaut.global_position + UniverseManager.shortest_delta(UniverseManager.wrap_pos(_astronaut.global_position), pos)


func _process_match(delta: float) -> void:
	if _net and state == GameState.PLAYING:
		_net.report_position(delta, UniverseManager.wrap_pos(_astronaut.position), _astronaut.velocity)
	if _ghosts:
		_ghosts.set_view_scale(_camera_rig.get_zoom_scale())
	_score_timer -= delta
	if _score_timer <= 0.0:
		_score_timer = 0.5
		var scores := _live_scores()
		_hud.match_hud.update_scores(scores)
		_match_tracker.on_scores(scores)
	if state == GameState.PLAYING:
		_tick_last_seconds()
		_keep_off(delta)
		_count_conquest()
	if state != GameState.PLAYING or _ghosts == null:
		return
	if not is_breaking():
		_update_ship_contacts(delta)
	_shield_timer -= delta
	if _shield_timer <= 0.0:
		_shield_timer = 0.2
		var ships := {Factions.me: UniverseManager.wrap_pos(_astronaut.position)}
		for g in _ghosts.get_map_positions():
			ships[int(g["slot"])] = g["pos"]
		_universe.update_shields(ships)


## Ship-to-ship, worked out on each phone for its own ship: touching a rival bumps you
## apart; flying close behind a fast one puts you in its slipstream.
const BUMP_DIST := 1.25
const SLIP_MIN_SPEED := 5.0
const SLIP_BEHIND_MIN := 1.0
const SLIP_BEHIND_MAX := 9.0
const SLIP_SIDE := 2.2
var _shield_timer: float = 0.0
var _slip_fx_timer: float = 0.0
var _slip_callout_ms: int = -100000
var _defended_callout: Dictionary = {} # planet id -> msec of the last "defended" callout


func _update_ship_contacts(delta: float) -> void:
	var my_vel := _astronaut.velocity
	var my_spd := my_vel.length()
	var best := 0.0
	var best_dir := Vector3.ZERO
	var best_slot := -1
	for r in _ghosts.nearby(_astronaut.position, SLIP_BEHIND_MAX + SLIP_SIDE):
		var d := r["delta"] as Vector3 # from this ship to the rival
		var rv := r["vel"] as Vector3
		var dist := d.length()
		if dist < BUMP_DIST:
			var away := -d if dist > 0.05 else (my_vel - rv)
			_astronaut.apply_bump(away, rv, int(r["slot"]))
			continue
		var spd := rv.length()
		if spd < SLIP_MIN_SPEED or my_spd < 3.0:
			continue
		var fwd := rv / spd
		if my_vel.dot(fwd) < my_spd * 0.6:
			continue # not flying the same way
		var along := d.dot(fwd) # how far ahead of us the rival is, along its own path
		if along < SLIP_BEHIND_MIN or along > SLIP_BEHIND_MAX:
			continue
		var side := (d - fwd * along).length()
		if side > SLIP_SIDE:
			continue
		var strength := (1.0 - (along - SLIP_BEHIND_MIN) / (SLIP_BEHIND_MAX - SLIP_BEHIND_MIN) * 0.6) * (1.0 - 0.5 * side / SLIP_SIDE)
		if strength > best:
			best = strength
			best_dir = fwd
			best_slot = int(r["slot"])
	if best_slot >= 0:
		_astronaut.set_slipstream(best_dir, best, best_slot)
	if _astronaut.is_slipstreaming():
		_slip_fx_timer -= delta
		if _slip_fx_timer <= 0.0:
			_slip_fx_timer = 0.09
			var col := Factions.color_of(_astronaut.slipstream_slot())
			_fx_manager.spawn_stardust_burst(_astronaut.global_position, col.lerp(Color.WHITE, 0.35), 3, 2.4)


func _on_bumped(world_pos: Vector3, rival_slot: int) -> void:
	var col := Factions.color_of(rival_slot)
	if _ghosts:
		_ghosts.flash_name(rival_slot)
	_fx_manager.spawn_shockwave(world_pos, col.lerp(Color.WHITE, 0.3), 5.5, 0.45)
	_fx_manager.spawn_shockwave(world_pos, Color.WHITE, 2.8, 0.25)
	_fx_manager.spawn_stardust_burst(world_pos, col, 32, 10.0)
	_audio_manager.play_sfx("bump")
	_camera_rig.add_shake(0.55)


func _on_slipstream_started(rival_slot: int) -> void:
	var now := GameClock.msec()
	if now - _slip_callout_ms < 6000:
		return
	_slip_callout_ms = now
	_audio_manager.play_sfx("slip")
	_hud.show_callout(I18n.t("SLIPSTREAM: %s") % _player_name(rival_slot), Factions.color_of(rival_slot).lerp(Color.WHITE, 0.25), 1.2)


## The server refused our claim: the owner's ship is guarding it.
func _on_planet_defended(planet_id: int, by: int) -> void:
	if not _in_match or state != GameState.PLAYING:
		return
	var now := GameClock.msec()
	if now - int(_defended_callout.get(planet_id, -100000)) < 2000:
		return
	_defended_callout[planet_id] = now
	_hud.show_callout(I18n.t("DEFENDED BY %s") % _player_name(by), Factions.color_of(by), 1.4)
	_audio_manager.play_sfx("defended")


## A rival drew a well: it is made here too, on the side of the torus nearest us, and
## pulls our ship like our own (but feeds nothing of ours: see InkManager).
func _on_rival_well(slot: int, pos: Vector3, loop_r: float, life: float, rmult: float) -> void:
	if not _in_match or state != GameState.PLAYING or slot == Factions.me:
		return
	var d := UniverseManager.shortest_delta(UniverseManager.wrap_pos(_astronaut.position), pos)
	if d.length() > 140.0:
		return # far off screen: it would be gone before we got there
	_ink_manager.spawn_rival_well(_astronaut.position + d, loop_r, life, rmult, Factions.color_of(slot))


# --- Shared relics and powers (MatchPowers) ---------------------------------------------

## The numbers of this match; the usual ones, which solo play has, after it.
func _apply_rules(rules: MatchTuning) -> void:
	_rules = rules
	_ink_manager.start_fuel = rules.num("start_fuel")
	_ink_manager.jet_cost_share = rules.share("jet_cost_pct")
	_ink_manager.sync_upgrade_stats()
	_universe.orb_regrow_ms = rules.ms("orb_back_s")
	_hud.power_panel.set_rules(rules)


## From the match's start info, also after a dropped link. Without "powers": a match (or solo
## play) where relics are everyone's own and only buy upgrades.
func _apply_powers(info: Dictionary) -> void:
	var pic: Dictionary = info.get("powers", {})
	_powers = not pic.is_empty()
	_purse_wait = 0
	_power_planets.clear()
	_closed.clear()
	_thrown.clear()
	_conquests.clear()
	_show_alerts()
	_hud.set_powers(_powers)
	if _power_show == null:
		_power_show = PowerShow.new()
		get_parent().add_child(_power_show)
		_power_show.fx = _fx_manager
		_power_show.place_of = _place_of
		_power_show.guarded = _guarded_planets
		_power_show.ship_of = func(slot: int) -> Vector3:
			return _astronaut.global_position if slot == Factions.me else _ghosts.render_pos_of(slot)
		_power_show.planet_at = func(pid: int) -> Vector3: return _universe.planet_render_pos(pid, _astronaut.global_position)
	_power_show.clear()
	_power_show.guard_reach = _rules.num("guard_reach_m")
	if not _powers:
		return
	var at: PackedFloat32Array = pic["relics"]
	for i in at.size() / 4:
		_universe.set_relic(i, Vector3(at[i * 4], at[i * 4 + 1], 0.0), int(at[i * 4 + 2]) == MatchPowers.FREE, int(at[i * 4 + 3]))
	for key in pic["levels"]:
		_progression.upgrades[key] = int(pic["levels"][key])
	_astronaut.sync_upgrade_stats()
	_ink_manager.sync_upgrade_stats()
	for slot in pic.get("guards", {}):
		if int(pic["guards"][slot]) > 0:
			_power_show.guard(int(slot), Factions.color_of(int(slot)), float(pic["guards"][slot]) / 1000.0)
	for c in pic.get("closed", []):
		_close_cluster(int(c[0]), int(c[1]), int(c[2]))
	for c in pic.get("conquests", []):
		_begin_conquest(int(c[0]), int(c[1]), int(c[2]))
	_on_purse(pic["purse"])


func _tell_relics(what: int, id: int = 0) -> void:
	if _powers:
		_purse_wait += 1
		_net.send_relic(what, id, UniverseManager.wrap_pos(_astronaut.position), _astronaut.velocity)


func _bank_relics() -> int:
	var banked := _progression.bank_carried_relics()
	if banked > 0:
		_tell_relics(MatchPowers.BANK)
		if _powers and not _power_hinted:
			_power_hinted = true
			get_tree().create_timer(2.2).timeout.connect(func() -> void:
				if _powers and state == GameState.PLAYING:
					_hud.show_callout(I18n.t("TAP ✦ TO USE A POWER"), PowerPanel.PINK, 3.0))
	return banked


func _on_relic_changed(id: int, pos: Vector3, holder: int) -> void:
	if not _powers:
		return
	_universe.set_relic(id, pos, holder == MatchPowers.FREE)
	if holder == Factions.me and not _progression.carried_relics.has(id) and state == GameState.PLAYING:
		_take_relic(id, _place_of(pos))


func _on_purse(purse: Dictionary) -> void:
	if not _powers:
		return
	if bool(purse.get("reply", false)):
		_purse_wait = maxi(0, _purse_wait - 1)
	_hud.power_panel.rest(int(purse.get("rest_ms", 0)))
	_hud.power_panel.set_used(bool(purse.get("used", false)))
	if _purse_wait > 0:
		return
	var carried := Array(purse["carried"])
	if _progression.relics != int(purse["banked"]) or _progression.carried_relics != carried:
		_progression.relics = int(purse["banked"])
		_progression.carried_relics.assign(carried)
		_progression.progression_changed.emit()


func _use_power(kind: int, at: int = -1) -> void:
	if not _powers or state != GameState.PLAYING or is_breaking():
		return
	if kind == MatchPowers.JUMP and at < 0:
		_hud.pick_cluster()
		return
	_net.send_power(kind, UniverseManager.wrap_pos(_astronaut.position), _astronaut.velocity, at)


func _on_jump_picked(cid: int) -> void:
	if state != GameState.PLAYING:
		return
	if cid == _universe.current_cluster_id and _universe.is_in_cluster_ramp_zone(_astronaut.position):
		_hud.show_callout(I18n.t("YOU ARE HERE"), Color(0.7, 0.85, 0.95))
	elif bool(_universe.clusters[cid]["awakened"]) and _universe.can_warp_from(_astronaut.position):
		_on_warp_to_cluster(cid) # a beacon of ours takes us there for nothing
	else:
		_use_power(MatchPowers.JUMP, cid)


## A pilot's planets close enough to its ship for a wide guard.
func _guarded_planets(slot: int, ship: Vector3) -> PackedInt32Array:
	var out := PackedInt32Array()
	var here := UniverseManager.wrap_pos(ship)
	for p in _universe.planets:
		if int(p["owner"]) == slot and UniverseManager.wrapped_dist(here, p["pos"]) <= _rules.num("guard_reach_m"):
			out.append(int(p["id"]))
	return out


# Clear out: our ship flies out by itself if it is inside, and is then kept off.

func _close_cluster(cid: int, slot: int, ms: int) -> void:
	var c := _universe.clusters[cid]
	_closed[cid] = {"until": GameClock.msec() + ms, "slot": slot}
	_power_show.rim(cid, c["center"], UniverseManager.cluster_reach(c, _universe.planets), Factions.color_of(slot), ms / 1000.0)


func _is_shut(cid: int) -> bool:
	return _closed.has(cid) and int(_closed[cid]["slot"]) != Factions.me and GameClock.msec() < int(_closed[cid]["until"])


func _on_clear_used(slot: int, info: Dictionary) -> void:
	var cid := int(info["cid"])
	var c := _universe.clusters[cid]
	var at := Vector3(float(info["x"]), float(info["y"]), 0.0)
	var reach := UniverseManager.cluster_reach(c, _universe.planets)
	_close_cluster(cid, slot, int(info["ms"]))
	_power_show.clear_out(at, c["center"], reach, Factions.color_of(slot))
	var inside := UniverseManager.wrapped_dist(UniverseManager.wrap_pos(_astronaut.position), c["center"]) < reach
	if inside:
		_audio_manager.play_sfx("supernova")
		_camera_rig.add_shake(0.6)
	if slot == Factions.me:
		_hud.show_callout(I18n.t("CLOSED FOR %d SECONDS") % int(int(info["ms"]) / 1000.0), Factions.color_of(slot), 2.0)
	elif inside and not is_breaking():
		_closed_said_ms = GameClock.msec()
		_hud.show_banner(I18n.t("THROWN OUT!"), I18n.t("%s CLEARED THE CLUSTER") % _player_name(slot), Factions.color_of(slot), 1.8, true)


func _keep_off(delta: float) -> void:
	if is_breaking():
		_thrown.clear()
		return
	if not _thrown.is_empty():
		_thrown["t"] += delta / 0.7
		var t := minf(float(_thrown["t"]), 1.0)
		var way: Vector3 = _thrown["way"]
		_astronaut.position = UniverseManager.wrap_pos((_thrown["from"] as Vector3) + way * (1.0 - (1.0 - t) * (1.0 - t)))
		_astronaut.velocity = way.normalized() * 10.0
		if t >= 1.0:
			_thrown.clear()
		return
	for cid in _closed.keys():
		if GameClock.msec() >= int(_closed[cid]["until"]):
			_closed.erase(cid)
			continue
		if not _is_shut(cid):
			continue
		var c := _universe.clusters[cid]
		var out := UniverseManager.shortest_delta(c["center"], UniverseManager.wrap_pos(_astronaut.position))
		out.z = 0.0
		var edge := UniverseManager.cluster_reach(c, _universe.planets) + 2.0
		if out.length() >= edge:
			continue
		var dir := out.normalized() if out.length() > 0.5 else Vector3.UP
		if edge - out.length() > 3.0:
			_thrown = {"from": _astronaut.position, "way": dir * (edge + 4.0 - out.length()), "t": 0.0}
		else:
			_astronaut.position = UniverseManager.wrap_pos(_astronaut.position + dir * (edge - out.length()))
			_astronaut.velocity += dir * maxf(0.0, 6.0 - _astronaut.velocity.dot(dir))
		if GameClock.msec() - _closed_said_ms > 3000:
			_closed_said_ms = GameClock.msec()
			_hud.show_callout(I18n.t("CLOSED FOR %d SECONDS") % ceili((int(_closed[cid]["until"]) - GameClock.msec()) / 1000.0), Factions.color_of(int(_closed[cid]["slot"])), 1.6)


# Conquest: ten seconds in which everyone knows.

func _begin_conquest(cid: int, slot: int, ms: int) -> void:
	var c := _universe.clusters[cid]
	_conquests[cid] = {"slot": slot, "at_ms": GameClock.msec() + ms, "said": 0}
	_power_show.rim(cid, c["center"], UniverseManager.cluster_reach(c, _universe.planets), Factions.color_of(slot), ms / 1000.0, true, c["beacon_pos"])
	_show_alerts()


func _end_conquest(cid: int) -> void:
	_conquests.erase(cid)
	_power_show.end_rim(cid, true)
	_show_alerts()


func _show_alerts() -> void:
	var on := {}
	for cid in _conquests:
		on[cid] = Factions.color_of(int(_conquests[cid]["slot"]))
	_hud.set_map_alerts(on)


func _on_conquest_begun(slot: int, cid: int, ms: int) -> void:
	_begin_conquest(cid, slot, ms)
	_audio_manager.play_sfx("warning")
	if slot != Factions.me:
		_hud.show_banner(I18n.t("TOUCH THE BEACON!"), I18n.t("%s IS TAKING %s") % [_player_name(slot), str(_universe.clusters[cid]["name"]).to_upper()], Factions.color_of(slot), 2.4, true)


func _on_conquest_stopped(slot: int, cid: int, by: int) -> void:
	_end_conquest(cid)
	if slot == Factions.me:
		var why := I18n.t("%s TOUCHED THE BEACON") % _player_name(by) if by >= 0 else I18n.t("YOU LEFT THE CLUSTER")
		_hud.show_banner(I18n.t("CONQUEST STOPPED"), why, Color(1.0, 0.7, 0.4), 1.8, true)
		_audio_manager.play_sfx("lost")
	else:
		_hud.show_callout(I18n.t("CONQUEST STOPPED"), Color(0.55, 1.0, 0.66), 2.0)
		if by == Factions.me:
			_audio_manager.play_sfx("discover")


func _count_conquest() -> void:
	for cid in _conquests:
		var q: Dictionary = _conquests[cid]
		var left := ceili((int(q["at_ms"]) - GameClock.msec()) / 1000.0)
		if int(q["slot"]) == Factions.me and left > 0 and left != int(q["said"]):
			q["said"] = left
			_hud.show_callout(I18n.t("CONQUEST: %d  •  STAY IN THE CLUSTER") % left, Factions.color_of(Factions.me), 1.1)


func _on_guard_used(slot: int, secs: float) -> void:
	_power_show.guard(slot, Factions.color_of(slot), secs)
	if slot != Factions.me:
		return
	_audio_manager.play_sfx("beacon")
	_hud.show_callout(I18n.t("WIDE GUARD: %d SECONDS") % int(secs), Factions.color_of(slot), 2.0)


func _on_jump_used(slot: int, info: Dictionary) -> void:
	var col := Factions.color_of(slot)
	_power_show.jump(Vector3(float(info["x"]), float(info["y"]), 0.0), col)
	if slot != Factions.me:
		_power_show.jump(Vector3(float(info["tx"]), float(info["ty"]), 0.0), col)
	elif not is_breaking():
		var cid := int(info["cid"])
		if cid == _waypoint_cid:
			_set_waypoint(-1)
		_land_in(cid, Vector3(float(info["tx"]), float(info["ty"]), 0.0))


func _on_power_used(info: Dictionary) -> void:
	if not _powers or state != GameState.PLAYING:
		return
	if info.has("no"):
		var why := PowerPanel.words(str(info["no"]), _progression.carried_relics.size())
		_hud.show_callout(why, Color(1.0, 0.7, 0.4), 1.6)
		_audio_manager.play_sfx("empty")
		return
	var slot := int(info["slot"])
	if int(info["kind"]) == MatchPowers.GUARD:
		_on_guard_used(slot, float(info["ms"]) / 1000.0)
		return
	if int(info["kind"]) == MatchPowers.JUMP:
		_on_jump_used(slot, info)
		return
	if int(info["kind"]) == MatchPowers.CLEAR:
		_on_clear_used(slot, info)
		return
	if int(info["kind"]) == MatchPowers.CONQUEST and info.has("stopped"):
		_on_conquest_stopped(slot, int(info["cid"]), int(info["stopped"]))
		return
	if int(info["kind"]) == MatchPowers.CONQUEST and int(info["ms"]) > 0:
		_on_conquest_begun(slot, int(info["cid"]), int(info["ms"]))
		return
	var col := Factions.color_of(slot)
	var at := Vector3(float(info["x"]), float(info["y"]), 0.0)
	var ids: PackedInt32Array = info["planets"]
	var far := _place_of(at).distance_to(_astronaut.global_position)
	var mine := slot == Factions.me
	if int(info["kind"]) == MatchPowers.NOVA and int(info.get("ms", 0)) > 0:
		_power_show.nova_warning(at, ids, col, float(info["ms"]) / 1000.0)
		var hits_me := Array(ids).any(func(pid: int) -> bool: return int(_universe.planets[pid]["owner"]) == Factions.me)
		if mine:
			_hud.show_callout(I18n.t("NOVA IN %d SECONDS") % roundi(float(info["ms"]) / 1000.0), col, 2.6)
		elif hits_me:
			_hud.show_banner(I18n.t("GUARD YOUR PLANETS!"), I18n.t("%s STARTS A NOVA") % _player_name(slot), col, 1.6, true)
		if mine or hits_me or far < 90.0:
			_audio_manager.play_sfx("heat", 0.0, 1.0, _place_of(at))
		return
	# The planets themselves come right behind this message.
	var had := {}
	for pid in ids:
		_power_planets[pid] = true
		had[pid] = int(_universe.planets[pid]["owner"])
	if int(info["kind"]) == MatchPowers.CONQUEST:
		_end_conquest(int(info["cid"]))
		if mine:
			_conquered_ms = GameClock.msec()
	if int(info["kind"]) == MatchPowers.WAVE:
		_power_show.wave(at, ids, col)
	else:
		_power_show.nova_blast(at, ids, col)
	if far < 90.0:
		_camera_rig.add_shake(0.2 if int(info["kind"]) == MatchPowers.WAVE else 0.6)
		_audio_manager.play_sfx("discover" if int(info["kind"]) == MatchPowers.WAVE else "supernova", 0.0, 1.0, _place_of(at))
	get_tree().create_timer(0.5).timeout.connect(_sum_up_power.bind(slot, int(info["kind"]), had))


## Half a second on, the server's word on each planet is in: what the power came to.
func _sum_up_power(slot: int, kind: int, had: Dictionary) -> void:
	var won := 0
	var lost := 0
	for pid in had:
		_power_planets.erase(pid)
		if _powers and int(_universe.planets[pid]["owner"]) == slot and int(had[pid]) != slot:
			won += 1
			lost += int(int(had[pid]) == Factions.me)
	if not _powers or state != GameState.PLAYING:
		return
	var what := I18n.t(str(MatchPowers.LIST[kind]["title"]))
	if slot == Factions.me and kind == MatchPowers.CONQUEST:
		return # the capture banner says it
	if slot == Factions.me:
		_hud.show_callout(I18n.t("%s  •  +%d PLANETS") % [what, won], Factions.color_of(slot), 2.0)
	elif kind == MatchPowers.CONQUEST:
		pass
	elif lost > 0:
		_audio_manager.play_sfx("lost")
		_hud.show_banner(I18n.t("-%d PLANETS") % lost, I18n.t("%s USED A NOVA") % _player_name(slot), Factions.color_of(slot), 1.6, true)


func _live_scores() -> Array:
	var rows: Array = []
	for p in _match_players:
		var slot := int(p["slot"])
		var clusters := 0
		for c in _universe.clusters:
			if int(c["owner"]) == slot:
				clusters += 1
		var planets := 0
		for pl in _universe.planets:
			if int(pl["owner"]) == slot:
				planets += 1
		rows.append({"slot": slot, "name": str(p["name"]), "clusters": clusters, "planets": planets,
			"ai": bool(p.get("ai", false)), "color": Factions.color_index(slot),
			"ship": str(p.get("ship", ShipCatalog.DEFAULT))})
	var first := "planets" if _match_goal == "planets" else "clusters"
	var second := "clusters" if first == "planets" else "planets"
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a[first]) != int(b[first]):
			return int(a[first]) > int(b[first])
		return int(a[second]) > int(b[second]))
	return rows


func _player_name(slot: int) -> String:
	for p in _match_players:
		if int(p["slot"]) == slot:
			return str(p["name"])
	return Factions.name_of(slot)


func _on_match_over(ranking: Array) -> void:
	if not _in_match:
		return
	_match_tracker.finish(ranking)
	var first := not ranking.is_empty() and int((ranking[0] as Dictionary).get("slot", -1)) == Factions.me
	_audio_manager.play_sfx("win" if first else "over")
	_restore_solo()
	_show_title()
	_hud.hide_title_screen()
	_hud.match_hud.show_results(ranking)


func _leave_friends() -> void:
	_link_dropped = false
	_identity.remember_room("")
	if _net:
		_net.leave_room()
	if _in_match:
		_match_tracker.abandon()
		_restore_solo()
	_hud.match_hud.hide_all()
	_show_title()


func _on_net_failed(reason: String) -> void:
	if _in_match:
		_on_net_disconnected()
		return
	_hud.match_hud.set_busy(false)
	_hud.match_hud.set_status(I18n.server(reason))
	if _hud.match_hud.is_board_open():
		_hud.match_hud.set_board_status(I18n.server(reason))


## The way back into the room was refused, or never came: back to the friends menu.
func _on_rejoin_failed(text: String) -> void:
	_link_dropped = false
	var why := I18n.t("THAT GAME HAS ENDED") if text.begins_with("NO GAME") else I18n.server(text)
	if _in_match:
		_restore_solo()
	_show_title()
	_hud.hide_title_screen()
	_hud.match_hud.show_menu(_identity.pilot_name, why)


func _on_net_disconnected() -> void:
	# Net only reports this when we were not in a room (it reconnects on its own otherwise).
	var was_in_match := _in_match
	if _in_match:
		_restore_solo()
	_net.room_code = ""
	_net.in_room = false
	_show_title()
	_hud.hide_title_screen()
	_hud.match_hud.show_menu(_identity.pilot_name, I18n.t("LOST THE CONNECTION TO THE GAME") if was_in_match else I18n.t("THE GAME SERVER WENT AWAY"))


## Back to the solo universe exactly as it was saved before the match.
func _restore_solo() -> void:
	_end_break()
	_in_match = false
	_apply_rules(MatchTuning.new())
	_apply_powers({})
	_hud.set_look_editable(true)
	_match_seed = -1
	Factions.me = Factions.PLAYER
	Factions.use_solo_color(_identity.color)
	_astronaut.set_ship_look(_identity.ship, _identity.color)
	if _ghosts:
		_ghosts.clear()
	_universe.match_mode = false
	_universe.capture_share = UniverseManager.CAPTURE_PLANET_SHARE
	_universe.capture_needs_beacon = true
	_obstacle_manager.reset_obstacles()
	_obstacle_manager.set_spawning_enabled(false)
	_ink_manager.drawing_enabled = false
	var has_save := _progression.load_from_disk()
	if not has_save:
		_progression.reset_new_universe()
	_universe.generate_universe(_progression.universe_seed)
	_set_waypoint(-1)
	if has_save:
		_universe.apply_saved_state(_progression)
	else:
		_universe.grant_starter_planets()
	_apply_sky(_universe.sky_palette)
	_astronaut.sync_upgrade_stats()
	_astronaut.reset_to_start()
	_camera_rig.snap_to_target()
	_ink_manager.sync_upgrade_stats()
	_ink_manager.reset_ink()
	if has_save:
		_ink_manager.set_fuel_exact(_progression.saved_fuel)
	_tracker.enter_universe()
	_universe.update_streaming(_astronaut.position, _camera_rig.global_position, true)
	_hud.update_progression(_progression)
	_hud.update_hull(_progression.hull, _progression.get_max_hull())
	state = GameState.MENU


## A browser opened with an invite link (?join=BALO) goes straight into that game.
func _follow_invite() -> void:
	var code: String = _net.invited_code() if _net else ""
	if code == "":
		return
	_hud.hide_title_screen()
	_hud.match_hud.show_menu(_identity.pilot_name)
	_hud.match_hud.prefill_code(code)
	# The first frames are the slowest; connect once the screen is up.
	for i in 10:
		await get_tree().process_frame
	if _hud.match_hud.is_menu_open():
		_hud.match_hud.join_pressed.emit(code)


func _show_title() -> void:
	_hud.show_title_screen(_progression.has_save_file(), _universe.captured_cluster_count, _universe.clusters.size())
