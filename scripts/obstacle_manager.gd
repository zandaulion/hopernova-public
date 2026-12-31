class_name ObstacleManager
extends Node3D

## Manages interactive space obstacles & currents in the closed toroidal universe:
## - Drifting Star-Meteors (blockable with Free Gold Ramps, trappable in Blue Loops!)
## - Solar Wind Columns (updrafts & downdrafts inside clusters)
## - Dark-Matter Void Mines (floating spiked hazards inside clusters)

signal meteor_blocked(world_pos: Vector3)
signal meteor_vortexed(world_pos: Vector3)
signal hazard_hit_player(world_pos: Vector3, impulse: Vector3, label: String)

var active_winds: Array[SolarWindColumn] = []
var _active_meteors: Array[MeteorHazard] = []

# Cluster hazards (winds & mines) are streamed by UniverseManager, keyed by hazard id.
var _hazard_nodes: Dictionary = {} # int hazard_id -> SolarWindColumn | VoidMine
var _spent_mines: Dictionary = {}  # int hazard_id -> msec until the mine may respawn

const MINE_RESPAWN_MSEC := 30000
const MINE_HARVEST_RESPAWN_MSEC := 90000 # a harvested mine stays gone longer than a detonated one

var _ink_manager: InkManager
var _meteor_timer: float = 6.5
var _active_spawning: bool = false
const VIEW_FOV_DEG := 52.0 # CameraRig's vertical field of view
var _cleanup_radius := 48.0 # meteors farther than this from the player are removed

# Defense comets: a captured cluster's beacon fires them at players who don't own it.
const DEFENSE_RANGE := 40.0        # the beacon fires only at a player this close
const DEFENSE_GRACE := 1.4         # seconds after entering before the first shot
const DEFENSE_MAX_ACTIVE := 3
const DEFENSE_SPEED := 7.2
var _defense_timer: float = DEFENSE_GRACE


func initialize(ink_mgr: InkManager) -> void:
	_ink_manager = ink_mgr
	reset_obstacles()


func reset_obstacles() -> void:
	for id in _hazard_nodes.keys():
		var n: Node = _hazard_nodes[id]
		if is_instance_valid(n):
			n.queue_free()
	_hazard_nodes.clear()
	_spent_mines.clear()
	active_winds.clear()

	for met in _active_meteors:
		if is_instance_valid(met):
			met.queue_free()
	_active_meteors.clear()

	_meteor_timer = 6.5
	_defense_timer = DEFENSE_GRACE
	_active_spawning = false


func set_spawning_enabled(enabled: bool) -> void:
	_active_spawning = enabled


func sync_hazards(wanted: Dictionary) -> void:
	## wanted: hazard_id -> {"kind": "wind"|"mine", "pos": Vector3 render position, "updraft": bool}
	## Spawns hazards that came into range, frees those that left, and re-anchors the rest
	## so they always sit on the same image of the torus as the planets around them.
	var rem: Array[int] = []
	for id in _hazard_nodes.keys():
		if not wanted.has(id) or not is_instance_valid(_hazard_nodes[id]):
			rem.append(int(id))
	for id in rem:
		var n: Node = _hazard_nodes[id]
		if is_instance_valid(n):
			n.queue_free()
		_hazard_nodes.erase(id)

	var now := GameClock.msec()
	for id in wanted.keys():
		var h: Dictionary = wanted[id]
		var pos := h["pos"] as Vector3
		if _hazard_nodes.has(id):
			var existing: Node = _hazard_nodes[id]
			if existing is SolarWindColumn:
				(existing as SolarWindColumn).reanchor_position(pos)
			elif existing is VoidMine:
				(existing as VoidMine).reanchor_position(pos)
			continue
		if str(h["kind"]) == "wind":
			var wind := SolarWindColumn.new()
			wind.setup(pos, bool(h["updraft"]), 3.2, 11.5)
			add_child(wind)
			_hazard_nodes[id] = wind
		else:
			if _spent_mines.has(id):
				if now < int(_spent_mines[id]):
					continue
				_spent_mines.erase(id)
			var mine := VoidMine.new()
			mine.setup(pos)
			mine.detonated.connect(_on_mine_detonated.bind(int(id)))
			add_child(mine)
			_hazard_nodes[id] = mine

	active_winds.clear()
	for id in _hazard_nodes.keys():
		var n: Node = _hazard_nodes[id]
		if n is SolarWindColumn and is_instance_valid(n):
			active_winds.append(n as SolarWindColumn)


func capture_mines_in(center: Vector3, radius: float) -> Array[Vector3]:
	## A drawn loop around a mine harvests it. Returns where each captured mine was.
	var out: Array[Vector3] = []
	var now := GameClock.msec()
	for id in _hazard_nodes.keys():
		var n: Node = _hazard_nodes[id]
		if not (n is VoidMine) or not is_instance_valid(n):
			continue
		var m := n as VoidMine
		var d := Vector2(m.global_position.x - center.x, m.global_position.y - center.y).length()
		if d <= radius * 1.1 + 0.3:
			out.append(m.global_position)
			_spent_mines[int(id)] = now + MINE_HARVEST_RESPAWN_MSEC
			m.queue_free()
			_hazard_nodes.erase(id) # keys() is a copy, so erasing while looping is safe
	return out


func _on_mine_detonated(wpos: Vector3, imp: Vector3, hazard_id: int) -> void:
	# A detonated mine stays gone for a while so it cannot re-spawn on top of the player.
	_spent_mines[hazard_id] = GameClock.msec() + MINE_RESPAWN_MSEC
	_hazard_nodes.erase(hazard_id)
	hazard_hit_player.emit(wpos, imp, "VOID MINE!")  # i18n


func shift_for_wrap(shift: Vector3) -> void:
	for met in _active_meteors:
		if is_instance_valid(met):
			met.position += shift
	# Winds and mines are re-anchored by UniverseManager.shift_live_nodes_for_wrap().


func update_obstacles(delta: float, player_pos: Vector3, camera_pos: Vector3, is_tempest_biome: bool = false) -> void:
	if _active_spawning:
		_meteor_timer -= delta * (1.85 if is_tempest_biome else 1.0)
		if _meteor_timer <= 0.0:
			_meteor_timer = randf_range(3.6, 5.4) if is_tempest_biome else randf_range(5.8, 8.8)
			_spawn_drifting_meteor(player_pos, camera_pos)

	_cleanup_distant(player_pos, camera_pos)


## Runs a hostile beacon's defences. Call every frame with the beacon's render position
## (INF when there is none, or the cluster is ours or nobody's). Returns the position a comet
## was fired from this frame, or INF.
func update_defense(delta: float, beacon_pos: Vector3, owner_color: Color, target: Node3D) -> Vector3:
	if not _active_spawning or not beacon_pos.is_finite() or not is_instance_valid(target):
		_defense_timer = maxf(_defense_timer, DEFENSE_GRACE)
		return Vector3.INF
	var to_t := Vector2(target.position.x - beacon_pos.x, target.position.y - beacon_pos.y)
	if to_t.length() > DEFENSE_RANGE:
		_defense_timer = maxf(_defense_timer, DEFENSE_GRACE)
		return Vector3.INF
	_defense_timer -= delta
	if _defense_timer > 0.0:
		return Vector3.INF
	_defense_timer = randf_range(3.6, 4.4)
	var active := 0
	for m in _active_meteors:
		if is_instance_valid(m) and m is DefenseComet:
			active += 1
	if active >= DEFENSE_MAX_ACTIVE:
		return Vector3.INF
	# Leave the beacon at an angle off the direct line, so the curve gives the player a
	# moment to see it coming and to ink a wall across it.
	var dir2 := to_t.normalized() if to_t.length_squared() > 0.01 else Vector2.UP
	dir2 = dir2.rotated(randf_range(0.5, 0.9) * (1.0 if randf() < 0.5 else -1.0))
	var start := Vector3(beacon_pos.x + dir2.x * 1.6, beacon_pos.y + dir2.y * 1.6, 0.0)
	var com := DefenseComet.new()
	com.tint = owner_color
	com.target = target
	com.setup(start, Vector3(dir2.x, dir2.y, 0.0) * DEFENSE_SPEED, _ink_manager)
	com.max_life = 9.0
	com.blocked_by_ink.connect(func(pos: Vector3) -> void:
		meteor_blocked.emit(pos)
	)
	com.captured_by_vortex.connect(func(pos: Vector3) -> void:
		meteor_vortexed.emit(pos)
	)
	com.hit_astronaut.connect(func(pos: Vector3, imp: Vector3) -> void:
		hazard_hit_player.emit(pos, imp * 0.7, "DEFENSE COMET!")  # i18n
	)
	add_child(com)
	_active_meteors.append(com)
	return start


func sample_wind_accel(world_pos: Vector3) -> Vector3:
	var total := Vector3.ZERO
	for w in active_winds:
		if is_instance_valid(w) and w.contains_point(world_pos):
			total += w.get_wind_accel()
	return total


## Half the visible width and height on the play plane, for a camera at camera_pos.
func _view_half_extents(camera_pos: Vector3) -> Vector2:
	var half_h := maxf(camera_pos.z, 1.0) * tan(deg_to_rad(VIEW_FOV_DEG * 0.5))
	var vp := get_viewport().get_visible_rect().size if get_viewport() else Vector2(16.0, 9.0)
	var aspect := vp.x / maxf(vp.y, 1.0)
	if aspect < CameraRig.BASE_ASPECT - 0.01:
		# Squarer than 16:9: the camera keeps the 16:9 width and shows more height.
		var half_w := half_h * CameraRig.BASE_ASPECT
		return Vector2(half_w, half_w / aspect)
	return Vector2(half_h * aspect, half_h)


func _spawn_drifting_meteor(player_pos: Vector3, camera_pos: Vector3) -> void:
	var angle := randf_range(0.0, TAU)
	var dir2 := Vector2(cos(angle), sin(angle))
	# Start just outside the screen in that direction, so a meteor never pops into view,
	# whatever the zoom; at the default zoom that is the old 16-21 m.
	var half := _view_half_extents(camera_pos)
	var rel := Vector2(player_pos.x - camera_pos.x, player_pos.y - camera_pos.y)
	var to_edge := INF
	if absf(dir2.x) > 0.001:
		to_edge = minf(to_edge, ((half.x if dir2.x > 0.0 else -half.x) - rel.x) / dir2.x)
	if absf(dir2.y) > 0.001:
		to_edge = minf(to_edge, ((half.y if dir2.y > 0.0 else -half.y) - rel.y) / dir2.y)
	var dist := maxf(randf_range(16.0, 21.0), to_edge + 3.0)
	_cleanup_radius = maxf(48.0, dist + 22.0)
	var spawn_offset := Vector3(dir2.x, dir2.y, 0.0) * dist
	var spawn_pos := Vector3(player_pos.x + spawn_offset.x, player_pos.y + spawn_offset.y, 0.0)
	var target_pos := Vector3(player_pos.x + randf_range(-3.0, 3.0), player_pos.y + randf_range(-3.0, 3.0), 0.0)
	var dir := (target_pos - spawn_pos).normalized()
	var speed := randf_range(6.0, 8.2)

	var met := MeteorHazard.new()
	met.setup(spawn_pos, dir * speed, _ink_manager)
	met.max_life = maxf(14.0, dist / speed + 7.0) # time to cross the screen and pass the player
	met.blocked_by_ink.connect(func(pos: Vector3) -> void:
		meteor_blocked.emit(pos)
	)
	met.captured_by_vortex.connect(func(pos: Vector3) -> void:
		meteor_vortexed.emit(pos)
	)
	met.hit_astronaut.connect(func(pos: Vector3, imp: Vector3) -> void:
		hazard_hit_player.emit(pos, imp, "METEOR HIT!")  # i18n
	)
	add_child(met)
	_active_meteors.append(met)


func _cleanup_distant(player_pos: Vector3, _camera_pos: Vector3) -> void:
	for i in range(_active_meteors.size() - 1, -1, -1):
		var met := _active_meteors[i]
		if not is_instance_valid(met):
			_active_meteors.remove_at(i)
			continue
		if met.position.distance_to(player_pos) > _cleanup_radius:
			met.queue_free()
			_active_meteors.remove_at(i)
