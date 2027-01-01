class_name UniverseManager
extends Node3D

## Procedural toroidal universe: the data comes from UniverseGenerator (20-28 clusters of
## varying size, layout, biome and rare traits); this node streams the nearby part of it in
## as 3D nodes and tracks discovery, awakening and collection.

signal orb_collected(world_pos: Vector3)
signal relic_collected(relic_id: int, world_pos: Vector3)
signal beacon_awakened(cluster_id: int, cluster_name: String, total_awakened: int, world_pos: Vector3)
signal slingshot_boosted(world_pos: Vector3, boost_vel: Vector3)
signal comet_harvested(world_pos: Vector3)
signal planet_discovered(planet_id: int, cluster_id: int, total_planets: int)
signal cluster_discovered(cluster_id: int, cluster_name: String, total_clusters: int)
signal beacon_touched(cluster_id: int, world_pos: Vector3)
## A planet changed hands. world_pos is where it is drawn, or Vector3.INF when it is not streamed in.
signal planet_claimed(planet_id: int, cluster_id: int, owner: int, world_pos: Vector3, prev_owner: int)
signal cluster_captured(cluster_id: int, cluster_name: String, owner: int)
## Only rivals can take planets away, so nothing emits this yet.
signal cluster_lost(cluster_id: int, cluster_name: String, prev_owner: int)
## Match only: a rival took one of this player's planets or its beacon.
signal planet_lost(planet_id: int, cluster_id: int, new_owner: int)
signal beacon_lost(cluster_id: int, cluster_name: String, new_owner: int)
## Match only: this player touched a planet or beacon; the server decides who gets it.
signal claim_requested(planet_id: int)
signal beacon_requested(cluster_id: int)
## Trap planets (PlanetEffects.Effect.TRAP). Match: a loop round one is reported to the server.
signal trap_loop_requested(planet_id: int)
## Its charge changed: 1..TRAP_LOOPS-1 after a loop (by: who looped it), 0 cooled down or rested,
## TRAP_RESTING just after a supernova.
signal trap_heated(planet_id: int, cluster_id: int, charge: int, by: int)
## It blew: the cluster is nobody's now. prev_owner: whose cluster it was.
signal supernova(planet_id: int, cluster_id: int, by: int, prev_owner: int, world_pos: Vector3)

enum ClusterBiome {
	SANCTUARY_NEBULA,
	AMETHYST_PINBALL,
	CRIMSON_FORGE,
	TEMPEST_BELT,
	CLOCKWORK_ORBIT,
}

const BIOME_META := {
	ClusterBiome.SANCTUARY_NEBULA: {"label": "Sanctuary Nebula", "color": Color(0.38, 0.92, 1.0)},  # i18n
	ClusterBiome.AMETHYST_PINBALL: {"label": "Amethyst Pinball", "color": Color(0.84, 0.44, 1.0)},  # i18n
	ClusterBiome.CRIMSON_FORGE:    {"label": "Crimson Forge",    "color": Color(1.0, 0.36, 0.28)},  # i18n
	ClusterBiome.TEMPEST_BELT:     {"label": "Tempest Belt",     "color": Color(0.32, 0.96, 0.78)},  # i18n
	ClusterBiome.CLOCKWORK_ORBIT:  {"label": "Clockwork Orbit",  "color": Color(1.0, 0.76, 0.36)},  # i18n
}

## The torus the current universe lives on. Solo is always MEDIUM; a match can pick another
## size, and the server switches to each room's size before it works on that room.
static var UNIVERSE_W: float = 980.0
static var UNIVERSE_H: float = 980.0
## Universe sizes for matches: the side of the torus and how many clusters it gets. The
## space grows with the count so the gaps between clusters stay about the same. MEDIUM is
## the solo universe (changing it changes what every saved seed makes). MICRO came last, so
## the older ids keep their meaning; phones before it read it as LARGE, so the server keeps
## them out of MICRO matches (MatchServer.CAPS_MICRO).
const SIZE_SMALL := 0
const SIZE_MEDIUM := 1
const SIZE_LARGE := 2
const SIZE_MICRO := 3
const SIZES: Array[Dictionary] = [
	{"side": 640.0, "clusters": Vector2i(9, 12)},
	{"side": 980.0, "clusters": Vector2i(20, 28)},
	{"side": 1150.0, "clusters": Vector2i(30, 36)},
	{"side": 300.0, "clusters": Vector2i(2, 2)},
]
const SIZE_NAMES: Array[String] = ["SMALL", "MEDIUM", "LARGE", "MICRO"]  # i18n
## The order the lobby offers them in, smallest first.
const SIZE_ORDER: Array[int] = [SIZE_MICRO, SIZE_SMALL, SIZE_MEDIUM, SIZE_LARGE]
const RAMP_ZONE_SURFACE_DIST: float = 13.5
const STREAM_RADIUS_CAM: float = 64.0
const STREAM_RADIUS_PLAYER: float = 34.0
## Capturing a cluster takes its beacon and this share of its planets (touched), all by one owner.
const CAPTURE_PLANET_SHARE: float = 1.0

var clusters: Array[Dictionary] = []
var planets: Array[Dictionary] = []
var orbs: Array[Dictionary] = []
var relics: Array[Dictionary] = []
var rings_data: Array[Dictionary] = []
var hazards_data: Array[Dictionary] = [] # Solar Wind columns & Void Mines, streamed via ObstacleManager
var constellation_links: Array = [] # Array of [from_cid, to_cid]
var sky_palette: Dictionary = {}

var active_planetoids: Array[Planetoid] = []
var _spawned_planets: Dictionary = {} # int planet_id -> Planetoid
var _spawned_orbs: Dictionary = {}    # int orb_id -> StarOrb
var _spawned_relics: Dictionary = {}  # int relic_id -> StarRelic
var _spawned_beacons: Dictionary = {} # int cluster_id -> ClusterBeacon
var _spawned_rings: Dictionary = {}   # int ring_id -> SlingshotRing
var _spawned_comets: Dictionary = {}  # int cluster_id -> GoldenComet
var _spawned_capture_rings: Dictionary = {} # int cluster_id -> CaptureRing

var discovered_cluster_count: int = 0
var awakened_cluster_count: int = 0
var visited_planet_count: int = 0
var claimed_planet_count: int = 0   # by the player
var captured_cluster_count: int = 0 # by the player

## In a match the server owns every claim: touches become requests, and its answers come
## back through apply_planet_owner / apply_beacon_owner. A cluster this phone sees as
## "awakened" is one whose beacon this player holds.
var match_mode: bool = false
var capture_share: float = CAPTURE_PLANET_SHARE
## Solo: a capture also needs the beacon. A match captures on planets alone.
var capture_needs_beacon: bool = true
var _pending_claims: Dictionary = {}  # planet_id -> msec of the last request
var _pending_beacons: Dictionary = {} # cluster_id -> msec of the last request
## Solo trap timers (in a match the server keeps them): planet_id -> msec.
var _trap_last_ms: Dictionary = {}
var _trap_rest_until: Dictionary = {}
const REQUEST_RETRY_MS := 1200
var collected_orb_count: int = 0
## A collected orb grows back after this long, so a swept cluster is never out of fuel for good.
const ORB_REGROW_MS := 300000
var orb_regrow_ms := ORB_REGROW_MS # a match can have another (MatchTuning)
var current_cluster_id: int = 0
## Bumped whenever something the star map shows changes (owners, beacons, discovery, relics),
## so the map redraws its clusters only then.
var map_version: int = 0
var last_awakened_cluster_id: int = -1
var spawn_world_pos: Vector3 = Vector3.ZERO
var spawn_planet_id: int = 0

var _player: Node3D
## Match: where another pilot's ship is drawn (slot -> render position, or Vector3.INF), so a
## planet they take gets its flag where they landed. Set by GameManager.
var pilot_pos_of: Callable
var _obstacle_manager: ObstacleManager
var _ink_manager: InkManager
var _stream_timer: float = 0.0


## Switches the torus to one of SIZES (anything else counts as MEDIUM).
static func use_size(size_id: int) -> void:
	var s: Dictionary = SIZES[clampi(size_id, 0, SIZES.size() - 1)]
	UNIVERSE_W = float(s["side"])
	UNIVERSE_H = float(s["side"])


static func wrap_pos(p: Vector3) -> Vector3:
	return Vector3(fposmod(p.x, UNIVERSE_W), fposmod(p.y, UNIVERSE_H), 0.0)


static func shortest_delta(from_p: Vector3, to_p: Vector3) -> Vector3:
	var dx := to_p.x - from_p.x
	var dy := to_p.y - from_p.y
	if dx > UNIVERSE_W * 0.5:
		dx -= UNIVERSE_W
	elif dx < -UNIVERSE_W * 0.5:
		dx += UNIVERSE_W
	if dy > UNIVERSE_H * 0.5:
		dy -= UNIVERSE_H
	elif dy < -UNIVERSE_H * 0.5:
		dy += UNIVERSE_H
	return Vector3(dx, dy, 0.0)


static func wrapped_dist(a: Vector3, b: Vector3) -> float:
	return shortest_delta(a, b).length()


func initialize(player_ref: Node3D, obstacle_mgr: ObstacleManager = null, ink_mgr: InkManager = null) -> void:
	_player = player_ref
	_obstacle_manager = obstacle_mgr
	_ink_manager = ink_mgr


func generate_universe(seed_val: int, size_id: int = SIZE_MEDIUM) -> void:
	map_version += 1
	_clear_all_live_nodes()
	discovered_cluster_count = 0
	awakened_cluster_count = 0
	visited_planet_count = 0
	claimed_planet_count = 0
	captured_cluster_count = 0
	collected_orb_count = 0
	last_awakened_cluster_id = -1
	constellation_links.clear()

	var gen := UniverseGenerator.new()
	gen.generate_sized(seed_val, size_id)
	clusters = gen.clusters
	planets = gen.planets
	orbs = gen.orbs
	relics = gen.relics
	rings_data = gen.rings
	hazards_data = gen.hazards
	sky_palette = gen.sky
	_init_ownership()
	_trap_last_ms.clear()
	_trap_rest_until.clear()

	# Opening spawn sits atop the core planet of the starting cluster.
	var start_pid: int = (clusters[0]["planet_ids"] as Array)[0]
	var start_p := planets[start_pid]
	spawn_planet_id = start_pid
	spawn_world_pos = (start_p["pos"] as Vector3) + Vector3(0.0, float(start_p["radius"]) + 0.52, 0.0)
	current_cluster_id = 0
	mark_planet_visited(start_pid)
	update_streaming(spawn_world_pos, spawn_world_pos, true)


func apply_saved_state(prog: ProgressionManager) -> void:
	map_version += 1
	## Replays saved discovery/awakening/collection flags onto the generated seed universe,
	## then recounts every counter from the flags. generate_universe() has already marked the
	## start planet & cluster, so counting while setting flags would come out one short.
	constellation_links = prog.saved_constellation_links.duplicate(true)

	for cid in prog.saved_discovered_clusters:
		if cid >= 0 and cid < clusters.size():
			clusters[cid]["discovered"] = true

	for cid in prog.saved_awakened_clusters:
		if cid >= 0 and cid < clusters.size():
			clusters[cid]["awakened"] = true
			clusters[cid]["beacon_owner"] = Factions.PLAYER # beacons are only lit by the player so far
			last_awakened_cluster_id = cid

	for pair in prog.saved_planet_owners:
		var pid := int(pair[0])
		var owner := int(pair[1])
		if pid >= 0 and pid < planets.size() and owner >= 0 and owner < Factions.MAX:
			planets[pid]["owner"] = owner

	for pid in prog.saved_visited_planets:
		if pid >= 0 and pid < planets.size():
			planets[pid]["visited"] = true

	# The time away counts, so after five minutes everything is back.
	var orb_wait := ORB_REGROW_MS - clampi(int(prog.saved_away_s * 1000.0), 0, ORB_REGROW_MS)
	for oid in prog.saved_collected_orbs:
		if oid >= 0 and oid < orbs.size() and orb_wait > 0:
			orbs[oid]["collected"] = true
			orbs[oid]["back_ms"] = GameClock.msec() + orb_wait

	for rid in prog.saved_collected_relics:
		if rid >= 0 and rid < relics.size():
			relics[rid]["collected"] = true

	_recount_progress()

	if prog.has_saved_player_pos:
		spawn_world_pos = wrap_pos(prog.saved_player_pos)

	_clear_all_live_nodes()
	update_streaming(spawn_world_pos, spawn_world_pos, true)


func _recount_progress() -> void:
	map_version += 1
	discovered_cluster_count = 0
	awakened_cluster_count = 0
	visited_planet_count = 0
	collected_orb_count = 0
	for c in clusters:
		c["visited_count"] = 0
		if bool(c["discovered"]):
			discovered_cluster_count += 1
		if bool(c["awakened"]):
			awakened_cluster_count += 1
	for p in planets:
		if bool(p["visited"]):
			visited_planet_count += 1
			var c_idx := int(p["cluster_id"])
			clusters[c_idx]["visited_count"] = int(clusters[c_idx]["visited_count"]) + 1
	for o in orbs:
		if bool(o["collected"]):
			collected_orb_count += 1
	claimed_planet_count = 0
	for p in planets:
		if int(p["owner"]) == Factions.me:
			claimed_planet_count += 1
	captured_cluster_count = 0
	for c in clusters:
		c["owner"] = Factions.NONE
		_refresh_cluster_owner(int(c["id"]), true)


func update_streaming(player_pos: Vector3, camera_pos: Vector3, force: bool = false) -> void:
	_stream_timer -= 0.016
	if not force and _stream_timer > 0.0:
		return
	_stream_timer = 0.09

	# Zoomed out, the view is wider than the default streaming circle: widen it to match.
	var cam_r := maxf(STREAM_RADIUS_CAM, camera_pos.z * 1.25 + 8.0)
	var wanted_planets: Dictionary = {}
	var wanted_orbs: Dictionary = {}
	var wanted_relics: Dictionary = {}
	var wanted_beacons: Dictionary = {}
	var wanted_rings: Dictionary = {}
	var wanted_comets: Dictionary = {}
	var wanted_capture_rings: Dictionary = {}
	var wanted_hazards: Dictionary = {}

	for c in clusters:
		var cid: int = c["id"]
		var c_center := c["center"] as Vector3
		var c_rad := float(c["radius"])
		var d_cam := wrapped_dist(camera_pos, c_center)
		var d_pl := wrapped_dist(player_pos, c_center)

		if d_cam > c_rad + cam_r and d_pl > c_rad + STREAM_RADIUS_PLAYER:
			continue

		# Stream cluster's Hero Beacon & Golden Comet
		var b_pos := c["beacon_pos"] as Vector3
		if wrapped_dist(camera_pos, b_pos) <= cam_r or wrapped_dist(player_pos, b_pos) <= STREAM_RADIUS_PLAYER:
			wanted_beacons[cid] = true
		wanted_comets[cid] = true
		wanted_capture_rings[cid] = true

		for pid in (c["planet_ids"] as Array):
			var p_pos := planets[int(pid)]["pos"] as Vector3
			if wrapped_dist(camera_pos, p_pos) <= cam_r or wrapped_dist(player_pos, p_pos) <= STREAM_RADIUS_PLAYER:
				wanted_planets[int(pid)] = true

		for oid in (c["orb_ids"] as Array):
			var o_data := orbs[int(oid)]
			if bool(o_data["collected"]):
				if is_orb_gone(int(oid)):
					continue
				o_data["collected"] = false
				o_data["grow"] = true
				collected_orb_count -= 1
			var o_pos := o_data["pos"] as Vector3
			if wrapped_dist(camera_pos, o_pos) <= cam_r * 0.9 or wrapped_dist(player_pos, o_pos) <= STREAM_RADIUS_PLAYER:
				wanted_orbs[int(oid)] = true

		for rid in (c["relic_ids"] as Array):
			var r_data := relics[int(rid)]
			if bool(r_data["collected"]):
				continue
			var r_pos := r_data["pos"] as Vector3
			if wrapped_dist(camera_pos, r_pos) <= cam_r or wrapped_dist(player_pos, r_pos) <= STREAM_RADIUS_PLAYER:
				wanted_relics[int(rid)] = true

		for srid in (c["ring_ids"] as Array):
			var sr_pos := rings_data[int(srid)]["pos"] as Vector3
			if wrapped_dist(camera_pos, sr_pos) <= cam_r or wrapped_dist(player_pos, sr_pos) <= STREAM_RADIUS_PLAYER:
				wanted_rings[int(srid)] = true

		for hid in (c["hazard_ids"] as Array):
			var h_data := hazards_data[int(hid)]
			var h_pos := h_data["pos"] as Vector3
			if wrapped_dist(camera_pos, h_pos) <= cam_r or wrapped_dist(player_pos, h_pos) <= STREAM_RADIUS_PLAYER:
				wanted_hazards[int(hid)] = {
					"kind": h_data["kind"],
					"updraft": h_data["updraft"],
					"pos": player_pos + shortest_delta(player_pos, h_pos),
				}

	_sync_planets(wanted_planets, player_pos)
	_sync_orbs(wanted_orbs, player_pos)
	_sync_relics(wanted_relics, player_pos)
	_sync_beacons(wanted_beacons, player_pos)
	_sync_rings(wanted_rings, player_pos)
	_sync_comets(wanted_comets, player_pos)
	_sync_capture_rings(wanted_capture_rings, player_pos)
	if _obstacle_manager:
		_obstacle_manager.sync_hazards(wanted_hazards)


func _sync_planets(wanted: Dictionary, anchor: Vector3) -> void:
	var rem: Array[int] = []
	for pid in _spawned_planets.keys():
		if not wanted.has(pid):
			rem.append(int(pid))
	for pid in rem:
		var node: Planetoid = _spawned_planets[pid]
		if is_instance_valid(node):
			planets[pid]["escaped_bonus"] = node.escaped_bonus_awarded
			active_planetoids.erase(node)
			node.queue_free()
		_spawned_planets.erase(pid)

	for pid in wanted.keys():
		var p_data := planets[int(pid)]
		var render_pos := anchor + shortest_delta(anchor, p_data["pos"] as Vector3)
		if not _spawned_planets.has(pid):
			var p := Planetoid.new()
			p.planet_id = int(pid)
			p.cluster_id = int(p_data["cluster_id"])
			p.escaped_bonus_awarded = bool(p_data["escaped_bonus"])
			p.effect = int(p_data.get("effect", PlanetEffects.Effect.NONE))
			p.twin_id = int(p_data.get("twin", -1))
			p.twin_index = int(p_data.get("twin_index", 0))
			p.setup(
				float(p_data["radius"]),
				float(p_data["gravity_range"]),
				int(p_data["theme"]),
				p_data["type"] as Planetoid.PlanetType,
				float(p_data["move_amp"]),
				float(p_data["move_speed"]),
				float(p_data["move_phase"])
			)
			add_child(p)
			p.set_owner_color(int(p_data["owner"]), false, p_data.get("flag_dir", Vector2.ZERO))
			if p.effect == PlanetEffects.Effect.TRAP:
				p.set_trap_charge(int(p_data.get("trap_charge", 0)))
			p.set_anchor_position(render_pos)
			_spawned_planets[pid] = p
			p.set_wanted(_is_wanted(pid))
			active_planetoids.append(p)
		else:
			var existing: Planetoid = _spawned_planets[pid]
			if is_instance_valid(existing):
				existing.set_anchor_position(render_pos)


func _sync_orbs(wanted: Dictionary, anchor: Vector3) -> void:
	var rem: Array[int] = []
	for oid in _spawned_orbs.keys():
		if not wanted.has(oid) or not is_instance_valid(_spawned_orbs[oid]):
			rem.append(int(oid))
	for oid in rem:
		var node: StarOrb = _spawned_orbs[oid]
		if is_instance_valid(node):
			node.queue_free()
		_spawned_orbs.erase(oid)

	for oid in wanted.keys():
		var render_pos := anchor + shortest_delta(anchor, orbs[int(oid)]["pos"] as Vector3)
		if not _spawned_orbs.has(oid):
			var orb := StarOrb.new()
			orb.orb_id = int(oid)
			orb.setup(render_pos, _player)
			orb.collected.connect(_on_orb_collected_internal.bind(int(oid)))
			add_child(orb)
			_spawned_orbs[oid] = orb
			if orbs[int(oid)].get("grow", false):
				orbs[int(oid)]["grow"] = false
				orb.grow_in()
		else:
			(_spawned_orbs[oid] as StarOrb).reanchor_position(render_pos)


func _sync_relics(wanted: Dictionary, anchor: Vector3) -> void:
	var rem: Array[int] = []
	for rid in _spawned_relics.keys():
		if not wanted.has(rid) or not is_instance_valid(_spawned_relics[rid]):
			rem.append(int(rid))
	for rid in rem:
		var node: StarRelic = _spawned_relics[rid]
		if is_instance_valid(node):
			node.queue_free()
		_spawned_relics.erase(rid)

	for rid in wanted.keys():
		var render_pos := anchor + shortest_delta(anchor, relics[int(rid)]["pos"] as Vector3)
		if not _spawned_relics.has(rid):
			var relic := StarRelic.new()
			relic.setup(int(rid), render_pos, _player)
			relic.collected.connect(_on_relic_collected_internal)
			add_child(relic)
			_spawned_relics[rid] = relic
		else:
			(_spawned_relics[rid] as StarRelic).reanchor_position(render_pos)


func _sync_beacons(wanted: Dictionary, anchor: Vector3) -> void:
	var rem: Array[int] = []
	for cid in _spawned_beacons.keys():
		if not wanted.has(cid) or not is_instance_valid(_spawned_beacons[cid]):
			rem.append(int(cid))
	for cid in rem:
		var node: ClusterBeacon = _spawned_beacons[cid]
		if is_instance_valid(node):
			node.queue_free()
		_spawned_beacons.erase(cid)

	for cid in wanted.keys():
		var c := clusters[int(cid)]
		var render_pos := anchor + shortest_delta(anchor, c["beacon_pos"] as Vector3)
		if not _spawned_beacons.has(cid):
			var beacon := ClusterBeacon.new()
			beacon.setup(int(cid), render_pos, bool(c["awakened"]), _ink_manager)
			beacon.set_holder(int(c["beacon_owner"]))
			beacon.awakened.connect(_on_beacon_awakened_internal)
			beacon.touched.connect(func(touched_cid: int, wpos: Vector3) -> void:
				beacon_touched.emit(touched_cid, wpos)
			)
			add_child(beacon)
			_spawned_beacons[cid] = beacon
		else:
			(_spawned_beacons[cid] as ClusterBeacon).reanchor_position(render_pos)


func _sync_rings(wanted: Dictionary, anchor: Vector3) -> void:
	var rem: Array[int] = []
	for srid in _spawned_rings.keys():
		if not wanted.has(srid) or not is_instance_valid(_spawned_rings[srid]):
			rem.append(int(srid))
	for srid in rem:
		var node: SlingshotRing = _spawned_rings[srid]
		if is_instance_valid(node):
			node.queue_free()
		_spawned_rings.erase(srid)

	for srid in wanted.keys():
		var rd := rings_data[int(srid)]
		var render_pos := anchor + shortest_delta(anchor, rd["pos"] as Vector3)
		if not _spawned_rings.has(srid):
			var ring := SlingshotRing.new()
			ring.setup(render_pos, rd["dir"] as Vector3)
			ring.boosted.connect(func(wpos: Vector3, bvel: Vector3) -> void:
				slingshot_boosted.emit(wpos, bvel)
			)
			add_child(ring)
			_spawned_rings[srid] = ring
		else:
			(_spawned_rings[srid] as SlingshotRing).reanchor_position(render_pos)


func _sync_comets(wanted: Dictionary, anchor: Vector3) -> void:
	var rem: Array[int] = []
	for cid in _spawned_comets.keys():
		if not wanted.has(cid) or not is_instance_valid(_spawned_comets[cid]):
			rem.append(int(cid))
	for cid in rem:
		var node: GoldenComet = _spawned_comets[cid]
		if is_instance_valid(node):
			node.queue_free()
		_spawned_comets.erase(cid)

	for cid in wanted.keys():
		var c := clusters[int(cid)]
		var render_center := anchor + shortest_delta(anchor, c["center"] as Vector3)
		if not _spawned_comets.has(cid):
			var comet := GoldenComet.new()
			comet.setup(int(cid), render_center, float(c["radius"]) + 3.0, float(c["comet_angle"]), bool(c["comet_cw"]))
			comet.harvested.connect(func(wpos: Vector3) -> void:
				comet_harvested.emit(wpos)
			)
			add_child(comet)
			_spawned_comets[cid] = comet
		else:
			(_spawned_comets[cid] as GoldenComet).reanchor_cluster_center(render_center)


func _sync_capture_rings(wanted: Dictionary, anchor: Vector3) -> void:
	var rem: Array[int] = []
	for cid in _spawned_capture_rings.keys():
		if not wanted.has(cid) or not is_instance_valid(_spawned_capture_rings[cid]):
			rem.append(int(cid))
	for cid in rem:
		var node: CaptureRing = _spawned_capture_rings[cid]
		if is_instance_valid(node):
			node.queue_free()
		_spawned_capture_rings.erase(cid)

	for cid in wanted.keys():
		var c := clusters[int(cid)]
		var render_center := anchor + shortest_delta(anchor, c["center"] as Vector3)
		if not _spawned_capture_rings.has(cid):
			var ring := CaptureRing.new()
			ring.setup(int(cid), render_center, float(c["ring_radius"]))
			add_child(ring)
			_spawned_capture_rings[cid] = ring
			_update_capture_ring(int(cid), true)
		else:
			(_spawned_capture_rings[cid] as CaptureRing).reanchor_center(render_center)


func shift_live_nodes_for_wrap(shift: Vector3, new_player_pos: Vector3) -> void:
	for pid in _spawned_planets.keys():
		var p: Planetoid = _spawned_planets[pid]
		if is_instance_valid(p):
			p.set_anchor_position(p.get_anchor_position() + shift)
	for oid in _spawned_orbs.keys():
		var o: StarOrb = _spawned_orbs[oid]
		if is_instance_valid(o):
			o.reanchor_position(o.get_base_pos() + shift)
	for rid in _spawned_relics.keys():
		var r: StarRelic = _spawned_relics[rid]
		if is_instance_valid(r):
			r.reanchor_position(r.get_base_pos() + shift)
	for cid in _spawned_beacons.keys():
		var b: ClusterBeacon = _spawned_beacons[cid]
		if is_instance_valid(b):
			b.reanchor_position(b.get_base_pos() + shift)
	for srid in _spawned_rings.keys():
		var sr: SlingshotRing = _spawned_rings[srid]
		if is_instance_valid(sr):
			sr.reanchor_position(sr.get_base_pos() + shift)
	for cid in _spawned_comets.keys():
		var cm: GoldenComet = _spawned_comets[cid]
		if is_instance_valid(cm):
			var c_center := clusters[int(cid)]["center"] as Vector3
			cm.reanchor_cluster_center(new_player_pos + shortest_delta(new_player_pos, c_center))
	for cid in _spawned_capture_rings.keys():
		var cr: CaptureRing = _spawned_capture_rings[cid]
		if is_instance_valid(cr):
			var cc := clusters[int(cid)]["center"] as Vector3
			cr.reanchor_center(new_player_pos + shortest_delta(new_player_pos, cc))
	update_streaming(new_player_pos, new_player_pos, true)


func is_in_cluster_ramp_zone(world_pos: Vector3) -> bool:
	for p in active_planetoids:
		if not is_instance_valid(p):
			continue
		var surf_d := Vector2(world_pos.x - p.global_position.x, world_pos.y - p.global_position.y).length() - p.radius
		if surf_d <= RAMP_ZONE_SURFACE_DIST:
			return true
	return false


func get_nearest_live_planet(world_pos: Vector3) -> Dictionary:
	var best: Planetoid = null
	var best_surf_dist := INF
	for p in active_planetoids:
		if not is_instance_valid(p):
			continue
		var sd := Vector2(world_pos.x - p.global_position.x, world_pos.y - p.global_position.y).length() - p.radius
		if sd < best_surf_dist:
			best_surf_dist = sd
			best = p
	return {
		"planet": best,
		"surface_dist": best_surf_dist,
	}


func get_nearest_cluster_dir_and_dist(from_pos: Vector3, exclude_cluster_id: int = -1) -> Dictionary:
	var best_c: Dictionary = {}
	var best_delta := Vector3.ZERO
	var best_edge_dist := INF
	for c in clusters:
		var cid: int = c["id"]
		if cid == exclude_cluster_id:
			continue
		var delta := shortest_delta(from_pos, c["center"] as Vector3)
		var edge_d := maxf(0.0, delta.length() - float(c["radius"]))
		if edge_d < best_edge_dist:
			best_edge_dist = edge_d
			best_delta = delta
			best_c = c
	return {
		"cluster": best_c,
		"delta": best_delta,
		"edge_dist": best_edge_dist,
	}


## Where a jet should take you: the nearest cluster that is not yours yet (the nearest of
## all once every one is), never exclude_cluster_id. Same shape as above.
func get_jet_target(from_pos: Vector3, exclude_cluster_id: int = -1) -> Dictionary:
	var best: Dictionary = {}
	var best_edge := INF
	for c in clusters:
		var cid: int = c["id"]
		if cid == exclude_cluster_id or int(c.get("owner", Factions.NONE)) == Factions.me:
			continue
		var delta := shortest_delta(from_pos, c["center"] as Vector3)
		var edge_d := maxf(0.0, delta.length() - float(c["radius"]))
		if edge_d < best_edge:
			best_edge = edge_d
			best = {"cluster": c, "delta": delta, "edge_dist": edge_d}
	if best.is_empty():
		return get_nearest_cluster_dir_and_dist(from_pos, exclude_cluster_id)
	return best


## Collected, and not yet due to grow back.
func is_orb_gone(oid: int) -> bool:
	return bool(orbs[oid]["collected"]) and GameClock.msec() < int(orbs[oid].get("back_ms", 0))


## What one orb is worth in this cluster: half of its orbs fill an empty first tank. Clusters
## poor in orbs give less than that in all, rich ones more.
func get_orb_fuel(cid: int) -> float:
	if cid < 0 or cid >= clusters.size():
		return 3.0
	return clampf(200.0 / maxf(1.0, (clusters[cid]["orb_ids"] as Array).size()), 2.0, 5.0)


func get_current_cluster_beacon_delta(from_pos: Vector3) -> Dictionary:
	if current_cluster_id < 0 or current_cluster_id >= clusters.size():
		return {"valid": false}
	var c := clusters[current_cluster_id]
	if bool(c["awakened"]):
		return {"valid": false}
	var delta := shortest_delta(from_pos, c["beacon_pos"] as Vector3)
	return {
		"valid": true,
		"delta": delta,
		"dist": delta.length(),
	}


## A planet's node if it is spawned near the player, else null.
func get_spawned_planet(pid: int) -> Planetoid:
	if _spawned_planets.has(pid) and is_instance_valid(_spawned_planets[pid]):
		return _spawned_planets[pid]
	return null


## Where a planet is drawn relative to world_pos (the nearest image of it on the torus).
func planet_render_pos(pid: int, world_pos: Vector3) -> Vector3:
	var n := get_spawned_planet(pid)
	if n != null:
		return n.global_position
	return world_pos + shortest_delta(world_pos, planets[pid]["pos"] as Vector3)


## Where the beacon of a cluster is drawn now (near the player), or INF when it isn't spawned.
func get_beacon_render_pos(cid: int) -> Vector3:
	if _spawned_beacons.has(cid) and is_instance_valid(_spawned_beacons[cid]):
		return (_spawned_beacons[cid] as Node3D).global_position
	return Vector3.INF


## How far from its centre a cluster goes, its outermost planets and a little air included.
static func cluster_reach(c: Dictionary, all_planets: Array) -> float:
	if not c.has("reach"):
		var far := float(c["radius"])
		for pid in c["planet_ids"]:
			var pd: Dictionary = all_planets[int(pid)]
			far = maxf(far, wrapped_dist(c["center"], pd["pos"]) + float(pd["radius"]) + 3.0)
		c["reach"] = far
	return c["reach"]


func get_cluster_warp_pos(cluster_id: int) -> Vector3:
	if cluster_id < 0 or cluster_id >= clusters.size():
		return spawn_world_pos
	var c := clusters[cluster_id]
	return wrap_pos((c["beacon_pos"] as Vector3) + Vector3(0.0, 1.8, 0.0))


func can_warp_from(world_pos: Vector3) -> bool:
	## The beacon network only works from inside an awakened cluster.
	if current_cluster_id < 0 or current_cluster_id >= clusters.size():
		return false
	return bool(clusters[current_cluster_id]["awakened"]) and is_in_cluster_ramp_zone(world_pos)


func get_safe_respawn_pos(cluster_id: int) -> Vector3:
	## Where a suit breach sends the player: the safe cluster's beacon if it is awakened,
	## otherwise the original spawn on the starting cluster's core.
	if cluster_id >= 0 and cluster_id < clusters.size() and bool(clusters[cluster_id]["awakened"]):
		return get_cluster_warp_pos(cluster_id)
	var start_p := planets[spawn_planet_id]
	return wrap_pos((start_p["pos"] as Vector3) + Vector3(0.0, float(start_p["radius"]) + 0.52, 0.0))


## A match with powers: the server says where every relic is, and whether someone has it.
## A crowded match has more of them than the universe came with.
func set_relic(relic_id: int, pos: Vector3, free: bool, cid: int = -1) -> void:
	map_version += 1
	if relic_id == relics.size() and cid >= 0 and cid < clusters.size():
		relics.append({"id": relic_id, "cluster_id": cid, "pos": pos, "collected": not free})
		(clusters[cid]["relic_ids"] as Array).append(relic_id)
	if relic_id < 0 or relic_id >= relics.size():
		return
	relics[relic_id]["pos"] = pos
	relics[relic_id]["collected"] = not free
	var node: StarRelic = _spawned_relics.get(relic_id)
	_spawned_relics.erase(relic_id) # drawn again at its new place if it is free
	if is_instance_valid(node):
		node.queue_free()


func restore_relic(relic_id: int) -> void:
	map_version += 1
	## A relic lost in a suit breach goes back where it was found.
	if relic_id >= 0 and relic_id < relics.size():
		relics[relic_id]["collected"] = false


func get_rescue_position_near(world_pos: Vector3) -> Vector3:
	var best_p: Dictionary = planets[spawn_planet_id]
	var best_d := INF
	for c in clusters:
		if wrapped_dist(world_pos, c["center"] as Vector3) > 260.0:
			continue
		for pid in (c["planet_ids"] as Array):
			var pd := planets[int(pid)]
			var d := wrapped_dist(world_pos, pd["pos"] as Vector3)
			if d < best_d:
				best_d = d
				best_p = pd
	var base := best_p["pos"] as Vector3
	return wrap_pos(base + Vector3(0.0, float(best_p["radius"]) + 0.55, 0.0))


func mark_planet_visited(planet_id: int) -> void:
	if planet_id < 0 or planet_id >= planets.size():
		return
	var pd := planets[planet_id]
	var cid: int = pd["cluster_id"]
	current_cluster_id = cid
	var c := clusters[cid]
	if not bool(c["discovered"]):
		c["discovered"] = true
		map_version += 1
		discovered_cluster_count += 1
		cluster_discovered.emit(cid, str(c["name"]), discovered_cluster_count)
	if not bool(pd["visited"]):
		pd["visited"] = true
		visited_planet_count += 1
		c["visited_count"] = int(c["visited_count"]) + 1
		planet_discovered.emit(planet_id, cid, visited_planet_count)


func get_current_cluster_name() -> String:
	if current_cluster_id >= 0 and current_cluster_id < clusters.size():
		return str(clusters[current_cluster_id]["name"])
	return I18n.t("Deep Void")


func get_current_cluster_biome_label() -> String:
	if current_cluster_id >= 0 and current_cluster_id < clusters.size():
		var c := clusters[current_cluster_id]
		var label := I18n.t(str(BIOME_META.get(int(c["biome"]), {"label": "Cosmos"})["label"]))  # i18n
		var trait_key := str(c.get("trait", ""))
		if trait_key != "":
			label += "  •  " + I18n.t(str(UniverseGenerator.TRAITS[trait_key]["label"]))
		return label
	return I18n.t("Inter-Cluster Void")


func is_current_cluster_tempest() -> bool:
	if current_cluster_id >= 0 and current_cluster_id < clusters.size():
		return int(clusters[current_cluster_id]["biome"]) == int(ClusterBiome.TEMPEST_BELT)
	return false


func count_remaining_relics_in_cluster(cid: int) -> int:
	if cid < 0 or cid >= clusters.size():
		return 0
	var rem := 0
	for rid in (clusters[cid]["relic_ids"] as Array):
		if not bool(relics[int(rid)]["collected"]):
			rem += 1
	return rem


func _on_orb_collected_internal(world_pos: Vector3, orb_id: int) -> void:
	if orb_id >= 0 and orb_id < orbs.size():
		if bool(orbs[orb_id]["collected"]):
			return
		orbs[orb_id]["collected"] = true
		orbs[orb_id]["back_ms"] = GameClock.msec() + orb_regrow_ms
	collected_orb_count += 1
	_spawned_orbs.erase(orb_id)
	orb_collected.emit(world_pos)


func _on_relic_collected_internal(relic_id: int, world_pos: Vector3) -> void:
	map_version += 1
	if relic_id >= 0 and relic_id < relics.size():
		if bool(relics[relic_id]["collected"]):
			return
		relics[relic_id]["collected"] = true
	_spawned_relics.erase(relic_id)
	relic_collected.emit(relic_id, world_pos)


func _on_beacon_awakened_internal(cid: int, world_pos: Vector3) -> void:
	if cid < 0 or cid >= clusters.size():
		return
	var c := clusters[cid]
	if match_mode:
		# The beacon lit itself; put it back until the server says whose it is.
		_refresh_beacon_node(cid)
		if int(c["beacon_owner"]) == Factions.me:
			return
		var now := GameClock.msec()
		if now - int(_pending_beacons.get(cid, -100000)) < REQUEST_RETRY_MS:
			return
		_pending_beacons[cid] = now
		beacon_requested.emit(cid)
		return
	if bool(c["awakened"]):
		return
	_light_beacon(cid, world_pos)


## The beacon becomes this player's: counts, constellation line, fanfare.
func _light_beacon(cid: int, world_pos: Vector3) -> void:
	map_version += 1
	var c := clusters[cid]
	c["awakened"] = true
	if not bool(c["discovered"]):
		c["discovered"] = true
		discovered_cluster_count += 1
	awakened_cluster_count += 1
	if last_awakened_cluster_id != -1 and last_awakened_cluster_id != cid:
		constellation_links.append([last_awakened_cluster_id, cid])
	last_awakened_cluster_id = cid
	c["beacon_owner"] = Factions.me
	_refresh_beacon_node(cid)
	beacon_awakened.emit(cid, str(c["name"]), awakened_cluster_count, world_pos)
	_update_capture_ring(cid)
	_refresh_cluster_owner(cid)


func _clear_all_live_nodes() -> void:
	for p in active_planetoids:
		if is_instance_valid(p):
			p.queue_free()
	active_planetoids.clear()
	_spawned_planets.clear()

	for d in [_spawned_orbs, _spawned_relics, _spawned_beacons, _spawned_rings, _spawned_comets, _spawned_capture_rings]:
		for k in (d as Dictionary).keys():
			var n: Node = (d as Dictionary)[k]
			if is_instance_valid(n):
				n.queue_free()
		(d as Dictionary).clear()


# --- Capture --------------------------------------------------------------------------

func _init_ownership() -> void:
	map_version += 1
	## Fresh universe: nobody owns anything. The ring round each cluster sits just outside
	## its outermost gravity ring.
	for p in planets:
		p["owner"] = Factions.NONE
	for c in clusters:
		c["owner"] = Factions.NONE
		c["beacon_owner"] = Factions.NONE
		var center := c["center"] as Vector3
		var reach := float(c["radius"])
		for pid in (c["planet_ids"] as Array):
			var pd := planets[int(pid)]
			var d := shortest_delta(center, pd["pos"] as Vector3).length()
			reach = maxf(reach, d + float(pd["radius"]) + float(pd["gravity_range"]) + 1.4)
		c["ring_radius"] = reach + 2.5


## The player touched a planet. Solo: it is theirs. Match: ask the server, once in a while.
func request_claim(planet_id: int) -> void:
	if planet_id < 0 or planet_id >= planets.size():
		return
	if not match_mode:
		claim_planet(planet_id, Factions.me)
		return
	if int(planets[planet_id]["owner"]) == Factions.me:
		return
	var now := GameClock.msec()
	if now - int(_pending_claims.get(planet_id, -100000)) < REQUEST_RETRY_MS:
		return
	_pending_claims[planet_id] = now
	claim_requested.emit(planet_id)


## Marks a planet as owned. Does nothing if it already is.
## The last few planets of a cluster that are not yours yet get a marker: zoomed out, a gold
## ring and a grey one look alike, and pale planets barely fade when unclaimed.
const WANTED_SHOW := 5

func _cluster_left(cid: int) -> int:
	var left := 0
	for pid in clusters[cid]["planet_ids"]:
		if int(planets[int(pid)]["owner"]) != Factions.me:
			left += 1
	return left


func _is_wanted(pid: int) -> bool:
	if int(planets[pid]["owner"]) == Factions.me:
		return false
	var left := _cluster_left(int(planets[pid]["cluster_id"]))
	return left > 0 and left <= WANTED_SHOW


func _refresh_wanted(cid: int) -> void:
	var left := _cluster_left(cid)
	var show := left > 0 and left <= WANTED_SHOW
	for pid in clusters[cid]["planet_ids"]:
		var node: Planetoid = _spawned_planets.get(int(pid))
		if node and is_instance_valid(node):
			node.set_wanted(show and int(planets[int(pid)]["owner"]) != Factions.me)


func _refresh_all_wanted() -> void:
	var seen := {}
	for pid in _spawned_planets.keys():
		var cid := int(planets[int(pid)]["cluster_id"])
		if not seen.has(cid):
			seen[cid] = true
			_refresh_wanted(cid)


## A brand-new solo universe starts with the home planet and its nearest neighbours yours,
## so the first screen a new player sees already has colour and flags on it (the rest of
## the cluster is grey, waiting). Trap planets are left alone. Call right after
## generate_universe() for a fresh universe, never for a saved one.
const STARTER_PLANETS := 4

func grant_starter_planets(count: int = STARTER_PLANETS) -> void:
	var home: Dictionary = planets[spawn_planet_id]
	var home_pos: Vector3 = home["pos"]
	var pick: Array = []
	for pid in (clusters[int(home["cluster_id"])]["planet_ids"] as Array):
		var p: Dictionary = planets[int(pid)]
		if int(p.get("effect", PlanetEffects.Effect.NONE)) == PlanetEffects.Effect.TRAP:
			continue
		pick.append([wrapped_dist(p["pos"] as Vector3, home_pos), int(pid)])
	pick.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for i in mini(count, pick.size()):
		var pid := int(pick[i][1])
		var pd: Dictionary = planets[pid]
		if int(pd["owner"]) == Factions.PLAYER:
			continue
		pd["owner"] = Factions.PLAYER
		claimed_planet_count += 1
		# The flag stands on the side facing home, as if the pilot had hopped over from there.
		var to_home := shortest_delta(pd["pos"] as Vector3, home_pos)
		var dir := Vector2(to_home.x, to_home.y)
		pd["flag_dir"] = dir.normalized() if dir.length() > 0.01 else Vector2(-0.6, 0.8).normalized()
		if _spawned_planets.has(pid) and is_instance_valid(_spawned_planets[pid]):
			(_spawned_planets[pid] as Planetoid).set_owner_color(Factions.PLAYER, false, pd["flag_dir"])
	map_version += 1
	var cid := int(home["cluster_id"])
	_refresh_wanted(cid)
	_update_capture_ring(cid)
	_refresh_cluster_owner(cid, true)


func claim_planet(planet_id: int, owner: int = Factions.PLAYER) -> void:
	if planet_id < 0 or planet_id >= planets.size():
		return
	_pending_claims.erase(planet_id)
	var pd := planets[planet_id]
	var prev := int(pd["owner"])
	if prev == owner:
		return
	pd["owner"] = owner
	map_version += 1
	if prev == Factions.me:
		claimed_planet_count -= 1
	if owner == Factions.me:
		claimed_planet_count += 1
	var cid := int(pd["cluster_id"])
	var wpos := Vector3.INF
	if _spawned_planets.has(planet_id) and is_instance_valid(_spawned_planets[planet_id]):
		var node: Planetoid = _spawned_planets[planet_id]
		var dir := _landing_dir(node, owner)
		pd["flag_dir"] = dir
		node.set_owner_color(owner, true, dir)
		wpos = node.global_position
	_refresh_wanted(cid)
	planet_claimed.emit(planet_id, cid, owner, wpos, prev)
	if prev == Factions.me and owner != Factions.me:
		planet_lost.emit(planet_id, cid, owner)
	_update_capture_ring(cid)
	_refresh_cluster_owner(cid)


## Flat direction from a planet's centre to the ship that just took it, or zero if that ship
## is not near (a claim from the server for a ship we do not see).
func _landing_dir(node: Planetoid, owner: int) -> Vector2:
	var at := Vector3.INF
	if owner == Factions.me and _player:
		at = _player.global_position
	elif owner != Factions.NONE and pilot_pos_of.is_valid():
		at = pilot_pos_of.call(owner)
	if at == Vector3.INF:
		return Vector2.ZERO
	var d := Vector2(at.x - node.global_position.x, at.y - node.global_position.y)
	if d.length() < 0.01 or d.length() > node.gravity_radius * 1.6:
		return Vector2.ZERO
	return d.normalized()


## Match: the server says who holds a beacon now.
func apply_beacon_owner(cid: int, owner: int) -> void:
	map_version += 1
	if cid < 0 or cid >= clusters.size():
		return
	_pending_beacons.erase(cid)
	var c := clusters[cid]
	var prev := int(c["beacon_owner"])
	if prev == owner:
		return
	if owner == Factions.me:
		var wpos := get_cluster_warp_pos(cid)
		if _spawned_beacons.has(cid) and is_instance_valid(_spawned_beacons[cid]):
			wpos = (_spawned_beacons[cid] as Node3D).global_position
		_light_beacon(cid, wpos)
	else:
		c["beacon_owner"] = owner
		if prev == Factions.me:
			c["awakened"] = false
			awakened_cluster_count -= 1
			beacon_lost.emit(cid, str(c["name"]), owner)
		_refresh_beacon_node(cid)
	_update_capture_ring(cid)
	_refresh_cluster_owner(cid)


## Match start or rejoin: the server's whole picture at once, without fanfare. Cluster owners
## come too, because a cluster stays its owner's until someone else takes it (a server
## older than that sends none, and they are worked out from planets and beacons instead).
func apply_match_snapshot(planet_owners: PackedInt32Array, beacon_owners: PackedInt32Array, cluster_owners: PackedInt32Array = PackedInt32Array(), trap_charges: Dictionary = {}) -> void:
	map_version += 1
	_pending_claims.clear()
	_pending_beacons.clear()
	for c in clusters:
		var tp := int(c.get("trap", -1))
		if tp >= 0:
			_set_trap_charge(tp, int(trap_charges.get(tp, 0)), false)
	for i in range(mini(planet_owners.size(), planets.size())):
		planets[i]["owner"] = planet_owners[i]
	for i in range(mini(beacon_owners.size(), clusters.size())):
		clusters[i]["beacon_owner"] = beacon_owners[i]
		clusters[i]["awakened"] = beacon_owners[i] == Factions.me
	_recount_progress()
	if cluster_owners.size() == clusters.size():
		captured_cluster_count = 0
		for i in range(clusters.size()):
			clusters[i]["owner"] = cluster_owners[i]
			if cluster_owners[i] == Factions.me:
				captured_cluster_count += 1
	for pid in _spawned_planets.keys():
		var node: Planetoid = _spawned_planets[pid]
		if is_instance_valid(node):
			node.set_owner_color(int(planets[int(pid)]["owner"]))
	for cid in _spawned_beacons.keys():
		_refresh_beacon_node(int(cid))
	for cid in _spawned_capture_rings.keys():
		_update_capture_ring(int(cid), true)
	_refresh_all_wanted()


## Redraws every owner colour on screen (after a player changed colour).
func refresh_owner_colors() -> void:
	for pid in _spawned_planets.keys():
		var node: Planetoid = _spawned_planets[pid]
		if is_instance_valid(node):
			node.set_owner_color(int(planets[int(pid)]["owner"]))
	for cid in _spawned_beacons.keys():
		_refresh_beacon_node(int(cid))
	for cid in _spawned_capture_rings.keys():
		_update_capture_ring(int(cid), true)
	_refresh_all_wanted()


## Puts the spawn on the core planet of a cluster (each match player starts somewhere else).
func set_spawn_cluster(cid: int) -> void:
	if cid < 0 or cid >= clusters.size():
		return
	var pid: int = (clusters[cid]["planet_ids"] as Array)[0]
	var p := planets[pid]
	spawn_planet_id = pid
	spawn_world_pos = (p["pos"] as Vector3) + Vector3(0.0, float(p["radius"]) + 0.52, 0.0)
	current_cluster_id = cid
	mark_planet_visited(pid)


## The cluster's planets that are drawn right now.
func get_live_planets(cid: int) -> Array[Planetoid]:
	var out: Array[Planetoid] = []
	if cid < 0 or cid >= clusters.size():
		return out
	for pid in (clusters[cid]["planet_ids"] as Array):
		if _spawned_planets.has(int(pid)) and is_instance_valid(_spawned_planets[int(pid)]):
			out.append(_spawned_planets[int(pid)])
	return out


func _refresh_beacon_node(cid: int) -> void:
	if not _spawned_beacons.has(cid):
		return
	var b: ClusterBeacon = _spawned_beacons[cid]
	if is_instance_valid(b):
		b.is_awakened = bool(clusters[cid]["awakened"])
		b.set_holder(int(clusters[cid]["beacon_owner"]))


func count_planets_owned(cid: int, owner: int) -> int:
	var n := 0
	for pid in (clusters[cid]["planet_ids"] as Array):
		if int(planets[int(pid)]["owner"]) == owner:
			n += 1
	return n


func planets_needed_to_capture(cid: int) -> int:
	return needed_for((clusters[cid]["planet_ids"] as Array).size(), capture_share)


## Whoever holds at least `needed` of these planets (a share over half, so at most one), or NONE.
static func majority_owner(planet_ids: Array, needed: int, owner_of: Callable) -> int:
	var counts: Dictionary = {}
	for pid in planet_ids:
		var o: int = owner_of.call(int(pid))
		if o == Factions.NONE:
			continue
		counts[o] = int(counts.get(o, 0)) + 1
		if int(counts[o]) >= needed:
			return o
	return Factions.NONE


static func needed_for(total: int, share: float) -> int:
	return clampi(ceili(total * share - 0.0001), 1, total)


## {owned, needed, total, beacon, captured} for one owner (default: this player).
func get_capture_progress(cid: int, owner: int = -2) -> Dictionary:
	if cid < 0 or cid >= clusters.size():
		return {}
	if owner == -2:
		owner = Factions.me
	var c := clusters[cid]
	return {
		"owned": count_planets_owned(cid, owner),
		"needed": planets_needed_to_capture(cid),
		"total": (c["planet_ids"] as Array).size(),
		"beacon": int(c["beacon_owner"]) == owner,
		"captured": int(c["owner"]) == owner,
		"needs_beacon": capture_needs_beacon,
		"owner": int(c["owner"]),
	}


func is_cluster_captured(cid: int) -> bool:
	return cid >= 0 and cid < clusters.size() and int(clusters[cid]["owner"]) != Factions.NONE


func _refresh_cluster_owner(cid: int, silent: bool = false) -> void:
	## A cluster is captured by holding its beacon and enough of its planets, and then it
	## stays its owner's (even with planets or the beacon lost) until someone else holds both.
	## MatchServer._refresh_cluster applies the same rule, in the same order of events.
	var c := clusters[cid]
	var new_owner := int(c["owner"])
	if capture_needs_beacon:
		var bo := int(c["beacon_owner"])
		if bo != Factions.NONE and count_planets_owned(cid, bo) >= planets_needed_to_capture(cid):
			new_owner = bo
	else:
		new_owner = majority_owner(c["planet_ids"] as Array, planets_needed_to_capture(cid), func(pid: int) -> int: return int(planets[pid]["owner"]))
	var prev := int(c["owner"])
	if new_owner == prev:
		return
	c["owner"] = new_owner
	if prev == Factions.me:
		captured_cluster_count -= 1
	if new_owner == Factions.me:
		captured_cluster_count += 1
	_update_capture_ring(cid, silent)
	if silent:
		return
	if prev != Factions.NONE:
		cluster_lost.emit(cid, str(c["name"]), prev)
	if new_owner != Factions.NONE:
		cluster_captured.emit(cid, str(c["name"]), new_owner)


func _update_capture_ring(cid: int, instant: bool = false) -> void:
	if not _spawned_capture_rings.has(cid):
		return
	var ring: CaptureRing = _spawned_capture_rings[cid]
	if not is_instance_valid(ring):
		return
	# My own cluster: my closed ring. Nobody's: my progress. Someone else's: their colour all
	# round, with my takeover progress lit on it in mine.
	var owner := int(clusters[cid]["owner"])
	if owner == Factions.NONE or owner == Factions.me:
		ring.show_progress(get_capture_progress(cid, Factions.me), Factions.me, instant)
	else:
		ring.show_progress(get_capture_progress(cid, Factions.me), Factions.me, instant, owner)


# --- Trap planets ------------------------------------------------------------------

func get_trap_charge(planet_id: int) -> int:
	return int(planets[planet_id].get("trap_charge", 0))


## A ship of ours went all the way round a trap planet (or drew a loop round it).
## Solo it heats up here; in a match the server decides and answers with apply_trap_state.
func report_trap_loop(planet_id: int) -> void:
	if planet_id < 0 or planet_id >= planets.size() or int(planets[planet_id]["effect"]) != PlanetEffects.Effect.TRAP:
		return
	if match_mode:
		trap_loop_requested.emit(planet_id)
		return
	var charge := get_trap_charge(planet_id)
	if charge < 0:
		return
	_trap_last_ms[planet_id] = GameClock.msec()
	apply_trap_state(planet_id, charge + 1, Factions.me)


## A trap's new charge (from the server in a match, from report_trap_loop or the cool-down
## solo). TRAP_LOOPS or more: it goes supernova.
func apply_trap_state(planet_id: int, charge: int, by: int) -> void:
	if planet_id < 0 or planet_id >= planets.size():
		return
	var cid := int(planets[planet_id]["cluster_id"])
	if charge >= PlanetEffects.TRAP_LOOPS:
		var prev := int(clusters[cid]["owner"])
		var wpos := Vector3.INF
		if _spawned_planets.has(planet_id) and is_instance_valid(_spawned_planets[planet_id]):
			wpos = (_spawned_planets[planet_id] as Node3D).global_position
		reset_cluster_ownership(cid)
		_set_trap_charge(planet_id, PlanetEffects.TRAP_RESTING, true)
		_trap_rest_until[planet_id] = GameClock.msec() + int(PlanetEffects.TRAP_REST_S * 1000.0)
		supernova.emit(planet_id, cid, by, prev, wpos)
		trap_heated.emit(planet_id, cid, PlanetEffects.TRAP_RESTING, by)
		return
	var was := get_trap_charge(planet_id)
	if was == charge:
		return
	_set_trap_charge(planet_id, charge, charge > was)
	trap_heated.emit(planet_id, cid, charge, by)


func _set_trap_charge(planet_id: int, charge: int, jolt: bool) -> void:
	planets[planet_id]["trap_charge"] = charge
	if _spawned_planets.has(planet_id) and is_instance_valid(_spawned_planets[planet_id]):
		(_spawned_planets[planet_id] as Planetoid).set_trap_charge(charge, jolt)


## Solo: a trap left alone cools a stage every TRAP_COOL_S, and wakes up after its rest.
func update_traps() -> void:
	if match_mode:
		return
	var now := GameClock.msec()
	for pid in _trap_rest_until.keys():
		if now >= int(_trap_rest_until[pid]):
			_trap_rest_until.erase(pid)
			apply_trap_state(int(pid), 0, Factions.NONE)
	for pid in _trap_last_ms.keys():
		var charge := get_trap_charge(int(pid))
		if charge <= 0:
			_trap_last_ms.erase(pid)
		elif now - int(_trap_last_ms[pid]) >= int(PlanetEffects.TRAP_COOL_S * 1000.0):
			_trap_last_ms[pid] = now
			apply_trap_state(int(pid), charge - 1, Factions.NONE)


## The trap planet of a cluster, or -1.
func get_cluster_trap(cid: int) -> int:
	if cid < 0 or cid >= clusters.size():
		return -1
	return int(clusters[cid].get("trap", -1))


## A supernova: the cluster's planets, its beacon and the capture all go back to nobody.
## MatchServer.on_trap_loop does the same to the server's arrays.
func reset_cluster_ownership(cid: int) -> void:
	var c := clusters[cid]
	for pid in (c["planet_ids"] as Array):
		var pd := planets[int(pid)]
		_pending_claims.erase(int(pid))
		if int(pd["owner"]) == Factions.NONE:
			continue
		if int(pd["owner"]) == Factions.me:
			claimed_planet_count -= 1
		pd["owner"] = Factions.NONE
		if _spawned_planets.has(int(pid)) and is_instance_valid(_spawned_planets[int(pid)]):
			(_spawned_planets[int(pid)] as Planetoid).set_owner_color(Factions.NONE, true)
	_pending_beacons.erase(cid)
	if int(c["beacon_owner"]) == Factions.me and bool(c["awakened"]):
		awakened_cluster_count -= 1
	c["awakened"] = false
	c["beacon_owner"] = Factions.NONE
	_refresh_beacon_node(cid)
	if int(c["owner"]) == Factions.me:
		captured_cluster_count -= 1
	c["owner"] = Factions.NONE
	_update_capture_ring(cid)


## Matches: a planet whose owner's ship is inside its pull can't be taken (the server rules
## on it; this only draws the bubble). `ships`: slot -> wrapped world position.
func update_shields(ships: Dictionary) -> void:
	for pid in _spawned_planets.keys():
		var node := _spawned_planets[pid] as Planetoid
		if node == null or not is_instance_valid(node):
			continue
		var owner := int(planets[int(pid)]["owner"])
		var on := false
		if owner != Factions.NONE and ships.has(owner):
			var reach := float(planets[int(pid)]["radius"]) + float(planets[int(pid)]["gravity_range"])
			on = wrapped_dist(wrap_pos(node.global_position), ships[owner] as Vector3) <= reach
		if on != node.is_shielded():
			node.set_shield(on, Factions.color_of(owner))
