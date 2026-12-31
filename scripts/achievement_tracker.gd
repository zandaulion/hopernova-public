class_name AchievementTracker
extends Node

## Watches a solo game and tells Achievements what happened. A child of GameManager, so it
## runs after it each frame and stops with the pause card. Nothing here changes the game,
## and nothing counts in a match.

const VOID_TIME_S := 10.0
const FUMES := 0.05
const LOW_HULL := 10.0
const REPAIR_GOAL := 50.0
const MAGNET_GOAL := 5
const DIZZY_LAPS := 10
const PING_PONG_GOAL := 5
const STARGAZE_S := 30.0
const BAD_DAY_MS := 10000

var _gm: GameManager
var _ach: Achievements
var _ship: AstronautController
var _universe: UniverseManager
var _ink: InkManager
var _prog: ProgressionManager

var _auto_fling: bool = false      # the next hopped signal is a vortex fling, not a hop
var _crystal_run: int = 0
var _trip_from: int = -1           # the cluster a jet trip left, or -1
var _trip_fuel: float = 1.0        # share of the tank left, last seen in the void
var _void_s: float = 0.0
var _rest_planet: int = -1         # the planet of this stay
var _rest_hull: float = 0.0
var _rest_mended: float = 0.0
var _rest_pulled: int = 0
var _rest_was_low: bool = false    # the tank had room at some point of this stay
var _lap_planet: int = -1
var _lap_angle: float = 0.0
var _lap_turned: float = 0.0
var _pair: int = -1
var _pair_uses: int = 0
var _still_s: float = 0.0
var _mine_ms: int = -100000
var _meteor_ms: int = -100000


func setup(gm: GameManager, ach: Achievements) -> void:
	_gm = gm
	_ach = ach
	_ship = gm._astronaut
	_universe = gm._universe
	_ink = gm._ink_manager
	_prog = gm._progression

	_universe.planet_claimed.connect(_on_planet_claimed)
	_universe.cluster_captured.connect(_on_cluster_captured)
	_universe.supernova.connect(_on_supernova)
	_universe.relic_collected.connect(_on_relic_collected)
	_universe.orb_collected.connect(func(_p: Vector3) -> void: _on_pulled_in())
	_universe.slingshot_boosted.connect(func(_p: Vector3, _v: Vector3) -> void: _count("s_rings"))
	_universe.comet_harvested.connect(func(_p: Vector3) -> void: _count("s_comets"))

	_ship.hopped.connect(_on_hopped)
	_ship.well_flung.connect(_on_well_flung)
	_ship.channel_caught.connect(_on_channel_caught)
	_ship.jet_boosted.connect(_on_jet_boosted)
	_ship.warped.connect(_on_warped)
	_ship.planet_landed.connect(func(_p: Planetoid) -> void: _crystal_run = 0)
	_ship.crystal_bounced.connect(_on_crystal_bounced)
	_ship.crimson_escaped.connect(func(_p: Vector3) -> void: _once("s_fx_heavy"))
	_ship.sticky_freed.connect(func() -> void: _once("s_fx_sticky"))
	_ship.repelled.connect(_on_repelled)
	_ship.shield_absorbed.connect(func(_p: Vector3) -> void: _once("s_fx_shield"))
	_ship.teleported.connect(_on_teleported)
	_ship.universe_wrapped.connect(func(_s: Vector3, _p: Vector3) -> void: _once("s_wrap"))

	var obstacles := gm._obstacle_manager
	obstacles.meteor_vortexed.connect(func(_p: Vector3) -> void: _count("s_meteor_catch"))
	obstacles.meteor_blocked.connect(func(_p: Vector3) -> void: _count("s_meteor_block"))

	gm.mines_harvested.connect(func(n: int) -> void: _count("s_mines", n))
	gm.hazard_struck.connect(_on_hazard_struck)
	gm.hull_breached.connect(_on_hull_breached)
	gm.rescue_used.connect(func() -> void: _break_streak())
	_prog.relics_banked.connect(_on_relics_banked)
	_prog.upgrade_bought.connect(_on_upgrade_bought)


## A solo game is on: matches and menus never count.
func _on() -> bool:
	return _gm.state == GameManager.GameState.PLAYING and not _gm._in_match


func _once(id: String) -> void:
	if _on():
		_ach.unlock(id)


func _count(id: String, n: int = 1) -> void:
	if _on():
		_ach.add(id, n)


## Called when a solo universe is loaded or made, before play starts.
func enter_universe() -> void:
	_ach.start_universe(_prog.universe_seed)
	_reset_moment()


## The first start with achievements: credit what an older save shows.
func credit_save() -> void:
	_ach.start_universe(_prog.universe_seed)
	for p in _universe.planets:
		if int(p["owner"]) == Factions.me:
			_ach.mark("planets", int(p["id"]))
			_ach.add("s_planets")
	for c in _universe.clusters:
		if int(c["owner"]) == Factions.me:
			_credit_cluster(int(c["id"]))
	_ach.raise_to("s_relics", _prog.total_relics_found)
	for key in _prog.upgrades:
		_credit_upgrade(str(key), int(_prog.upgrades[key]))
	_ach.save()


# --- Every frame -----------------------------------------------------------------------

func _process(delta: float) -> void:
	if not _on():
		return
	var in_void := not _universe.is_in_cluster_ramp_zone(_ship.position)
	_watch_void(delta, in_void)
	_watch_stay()
	_watch_laps()
	_still_s = _still_s + delta if _gm._camera_rig.is_far() else 0.0
	if _still_s >= STARGAZE_S:
		_ach.unlock("s_stargazer")


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag \
			or event is InputEventMouseButton or event is InputEventKey or event is InputEventGesture:
		_still_s = 0.0


func _watch_void(delta: float, in_void: bool) -> void:
	if in_void:
		_void_s += delta
		_trip_fuel = _ink.current_fuel / maxf(_ink.max_fuel, 1.0)
	else:
		if _void_s >= VOID_TIME_S:
			_ach.unlock("s_deep_void")
		_void_s = 0.0
	if _trip_from < 0:
		return
	if _universe.current_cluster_id != _trip_from:
		_trip_from = -1
		_ach.add("s_jets")
		if _trip_fuel < FUMES:
			_ach.unlock("s_fumes")
	elif _ship.is_grounded_on_planet() and not _ship.is_jet_coasting():
		_trip_from = -1 # came down where it started


## One stay on a repair, charge or magnet planet.
func _watch_stay() -> void:
	var p := _ship.active_planet
	var pid := p.planet_id if _ship.is_grounded_on_planet() and p != null and is_instance_valid(p) else -1
	if pid != _rest_planet:
		_rest_planet = pid
		_rest_hull = _prog.hull
		_rest_mended = 0.0
		_rest_pulled = 0
		_rest_was_low = false
	if pid < 0:
		return
	if p.has_effect(PlanetEffects.Effect.REPAIR):
		_rest_mended += maxf(0.0, _prog.hull - _rest_hull)
		_rest_hull = _prog.hull
		if _rest_mended >= REPAIR_GOAL:
			_ach.unlock("s_fx_repair")
	elif p.has_effect(PlanetEffects.Effect.CHARGE):
		if _ink.current_fuel < _ink.max_fuel - 1.0:
			_rest_was_low = true
		elif _rest_was_low and _ink.current_fuel >= _ink.max_fuel - 0.01:
			_ach.unlock("s_fx_charge")


## Laps round the planet whose gravity holds the ship.
func _watch_laps() -> void:
	var p := _ship.active_planet
	if p == null or not is_instance_valid(p):
		_lap_planet = -1
		return
	var d := _ship.global_position - p.global_position
	var ang := atan2(d.y, d.x)
	if p.planet_id != _lap_planet:
		_lap_planet = p.planet_id
		_lap_angle = ang
		_lap_turned = 0.0
		return
	_lap_turned += wrapf(ang - _lap_angle, -PI, PI)
	_lap_angle = ang
	if absf(_lap_turned) >= TAU * DIZZY_LAPS:
		_ach.unlock("s_dizzy")


# --- Events ----------------------------------------------------------------------------

func _on_planet_claimed(pid: int, _cid: int, owner: int, _wpos: Vector3, _prev: int) -> void:
	if not _on() or owner != Factions.me or not _ach.mark("planets", pid):
		return
	_ach.add("s_planets")
	if _ach.collect("ships", _gm._identity.ship) >= ShipCatalog.count():
		_ach.unlock("s_all_ships")


func _on_cluster_captured(cid: int, _cname: String, owner: int) -> void:
	if not _on() or owner != Factions.me:
		return
	if not _ach.is_marked("hurt", cid):
		_ach.unlock("s_no_damage")
	if _credit_cluster(cid):
		_ach.set_run("s_no_rescue", _ach.value("s_no_rescue") + 1)


## Counts a captured cluster once per universe, and the kind of place it is. True if it was
## new.
func _credit_cluster(cid: int) -> bool:
	var c: Dictionary = _universe.clusters[cid]
	var is_new := _ach.mark("clusters", cid)
	if is_new:
		_ach.add("s_clusters")
	var biomes := {
		UniverseManager.ClusterBiome.SANCTUARY_NEBULA: "s_bio_sanctuary",
		UniverseManager.ClusterBiome.AMETHYST_PINBALL: "s_bio_amethyst",
		UniverseManager.ClusterBiome.CRIMSON_FORGE: "s_bio_crimson",
		UniverseManager.ClusterBiome.TEMPEST_BELT: "s_bio_tempest",
		UniverseManager.ClusterBiome.CLOCKWORK_ORBIT: "s_bio_clockwork",
	}
	var layouts := {
		UniverseGenerator.Layout.BLOOM: "s_lay_bloom",
		UniverseGenerator.Layout.RING: "s_lay_ring",
		UniverseGenerator.Layout.SPIRAL: "s_lay_spiral",
		UniverseGenerator.Layout.CHAIN: "s_lay_chain",
		UniverseGenerator.Layout.ARCHIPELAGO: "s_lay_archipelago",
	}
	var traits := {
		"relic_hoard": "s_trait_hoard",
		"rich_veins": "s_trait_veins",
		"dead_calm": "s_trait_calm",
		"storm_cell": "s_trait_storm",
		"giant_heart": "s_trait_giant",
	}
	_ach.unlock(biomes[int(c["biome"])])
	_ach.unlock(layouts[int(c["layout"])])
	if traits.has(str(c.get("trait", ""))):
		_ach.unlock(traits[str(c["trait"])])
	var places: Array = biomes.values() + layouts.values()
	if places.all(func(id: String) -> bool: return _ach.is_complete(id)):
		_ach.unlock("s_grand_tour")
	var total := _universe.clusters.size()
	var mine := _universe.captured_cluster_count
	@warning_ignore("integer_division")
	_ach.raise_to("s_uni_share", mine * 100 / maxi(total, 1))
	if mine >= total and _ach.mark("finished", 0):
		_ach.add("s_universes")
	return is_new


func _on_supernova(_pid: int, cid: int, by: int, prev_owner: int, _wpos: Vector3) -> void:
	if not _on():
		return
	_ach.unmark("hurt", cid) # a clean slate: the cluster can be captured unhurt after all
	if by == Factions.me:
		_ach.unlock("s_fx_trap")
		if prev_owner == Factions.me:
			_ach.unlock("s_oops")


func _on_relic_collected(rid: int, _wpos: Vector3) -> void:
	if not _on():
		return
	_on_pulled_in()
	if _ach.is_marked("lost", rid):
		_ach.unmark("lost", rid)
		_ach.unlock("s_lost_found")


## An orb or relic came in: on a magnet planet, the magnet brought it.
func _on_pulled_in() -> void:
	if not _on() or not _gm._resting_on(PlanetEffects.Effect.MAGNET) or _rest_planet < 0:
		return
	_rest_pulled += 1
	if _rest_pulled >= MAGNET_GOAL:
		_ach.unlock("s_fx_magnet")


func _on_relics_banked(n: int) -> void:
	if not _on():
		return
	_ach.add("s_relics", n)
	_ach.raise_to("s_relic_haul", n)
	if _prog.hull < LOW_HULL:
		_ach.unlock("s_low_hull")


func _on_upgrade_bought(key: String, level: int) -> void:
	if _on():
		_credit_upgrade(key, level)


func _credit_upgrade(key: String, level: int) -> void:
	if level > 0:
		_ach.unlock("s_up_first")
	if level >= ProgressionManager.MAX_LEVEL:
		_ach.unlock({"fuel_tank": "s_up_tank", "jet_thruster": "s_up_jet",
			"starlight_brush": "s_up_brush", "aegis_hull": "s_up_aegis"}[key])
	for k in _prog.upgrades:
		if int(_prog.upgrades[k]) < ProgressionManager.MAX_LEVEL:
			return
	_ach.unlock("s_up_all")


func _on_well_flung(by_tap: bool, _rival: bool) -> void:
	_auto_fling = true
	_crystal_run = 0
	if by_tap:
		_count("s_flings")


func _on_hopped(_p: Vector3) -> void:
	_crystal_run = 0
	if _auto_fling:
		_auto_fling = false
		return
	_count("s_hops")


func _on_crystal_bounced(_p: Vector3) -> void:
	if not _on():
		return
	_crystal_run += 1
	_ach.unlock("s_fx_bounce")
	_ach.raise_to("s_crystal_run", _crystal_run)


func _on_repelled() -> void:
	_crystal_run = 0
	_once("s_fx_repel")


## Each path counts once, however often the ship crosses back into it.
func _on_channel_caught(stroke: InkStroke) -> void:
	_crystal_run = 0
	if not stroke.has_meta(&"ridden"):
		stroke.set_meta(&"ridden", true)
		_count("s_paths")


func _on_jet_boosted(_p: Vector3, _dir: Vector3) -> void:
	_crystal_run = 0
	if _on() and _trip_from < 0:
		_trip_from = _universe.current_cluster_id
		_trip_fuel = 1.0


func _on_teleported(_from: Vector3, _to: Vector3, twin: int) -> void:
	_crystal_run = 0
	if not _on():
		return
	_ach.unlock("s_fx_teleport")
	var pair := mini(twin, int(_universe.planets[twin]["twin"]))
	_pair_uses = _pair_uses + 1 if pair == _pair else 1
	_pair = pair
	if _pair_uses >= PING_PONG_GOAL:
		_ach.unlock("s_ping_pong")


## A mine or meteor really struck (no shield took it).
func _on_hazard_struck(label: String) -> void:
	if not _on():
		return
	if _universe.is_in_cluster_ramp_zone(_ship.position) and _universe.current_cluster_id >= 0:
		_ach.mark("hurt", _universe.current_cluster_id)
	var now := GameClock.msec()
	if label.contains("MINE"):
		_mine_ms = now
	elif label.contains("METEOR"):
		_meteor_ms = now
	if _mine_ms > 0 and _meteor_ms > 0 and absi(_mine_ms - _meteor_ms) <= BAD_DAY_MS:
		_ach.unlock("s_bad_day")


func _on_hull_breached(lost: Array) -> void:
	for rid in lost:
		if _on():
			_ach.mark("lost", int(rid))
	_break_streak()


func _break_streak() -> void:
	if _on():
		_ach.set_run("s_no_rescue", 0)


## A rescue, a breach or a Star Map warp moved the ship: no trip and no void time survives.
func _on_warped() -> void:
	_trip_from = -1
	_void_s = 0.0
	_crystal_run = 0


func _reset_moment() -> void:
	_on_warped()
	_auto_fling = false
	_rest_planet = -1
	_lap_planet = -1
	_pair = -1
	_pair_uses = 0
	_still_s = 0.0
	_mine_ms = -100000
	_meteor_ms = -100000
