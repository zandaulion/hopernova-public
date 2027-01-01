class_name AstronautController
extends CharacterBody3D

## Omnidirectional 2.5D Explorer Controller for the Closed Toroidal Universe:
## - Free Gold Ramps & Blue Singularity Loops inside planet clusters
## - Fuel-powered Cyan Jet engages Hyper-Coast (25.5 m/s) to rocket across Deep Void between clusters
## - Soft Cluster-Edge Tether prevents drifting out of a cluster without using the Jet
## - Seamless toroidal universe wrapping on all 4 edges (zero visual pop!)

signal gravity_flipped(new_planet: Planetoid, world_pos: Vector3)
signal jet_boosted(world_pos: Vector3, dir: Vector3)
signal crystal_bounced(world_pos: Vector3)
signal crimson_escaped(world_pos: Vector3)
signal hopped(world_pos: Vector3)
signal universe_wrapped(shift: Vector3, new_pos: Vector3)
signal cluster_edge_tethered(world_pos: Vector3)
signal stranded_state_changed(is_stranded: bool)
signal aegis_absorbed(world_pos: Vector3)
## Planet effects (PlanetEffects): a new landing on a planet, a teleport, a hit the shield took.
signal planet_landed(planet: Planetoid)
signal teleported(from_pos: Vector3, to_pos: Vector3, twin: int)
signal shield_absorbed(world_pos: Vector3)
## Moves the achievements count: out of a vortex (by a tap, or as it faded), into a gold
## path, loose from sticky goo, off a reverse gravity planet, moved by a warp or a rescue.
signal well_flung(by_tap: bool, rival: bool)
signal channel_caught(stroke: InkStroke)
signal sticky_freed
signal repelled
signal warped
## Ship-to-ship (matches): a rival's ship knocked this one; riding in a rival's wake.
signal bumped(world_pos: Vector3, rival_slot: int)
signal slipstream_started(rival_slot: int)

@export var base_run_speed: float = 9.2
@export var max_run_speed: float = 13.8
@export var jet_speed: float = 25.5
@export var hop_speed: float = 11.6

var is_active: bool = false
## The hull broke and the ship is not back yet: nothing is pulled to it.
var is_broken: bool = false
var current_gravity_dir: Vector3 = Vector3.DOWN
var current_up: Vector3 = Vector3.UP
var active_planet: Planetoid = null
var distance_traveled: float = 0.0

var _universe: UniverseManager
var _progression: ProgressionManager
var _ink_manager: InkManager
var _obstacle_manager: ObstacleManager
var _fx_manager: Node
var _audio_manager: Node

var _visual_pivot: Node3D
var _visual_root: Node3D
var _aegis_bubble: MeshInstance3D
var _ship: ShipVisual
var _look_ship: String = ShipCatalog.DEFAULT
var _look_color: int = -1


## The ship to fly and its colour (an index into Factions.COLORS).
func set_ship_look(ship_id: String, color_index: int) -> void:
	_look_ship = ship_id
	_look_color = color_index
	if _ship:
		_ship.set_look(ship_id, color_index)
var _claim_pid: int = -1
var _claim_touch_ms: int = -100000
const CLAIM_NEW_CONTACT_MS := 400

var _orbit_sign: float = 1.0
var _travel_dir_x: float = 1.0
var _coyote_timer: float = 0.0
var _air_hops_remaining: int = 1
var _facing_x: float = 1.0 # which way the ship faces along the surface (ShipVisual.set_facing)
## A tap with no hop left (in the air, the air hop used) is kept this long: touching down
## within it hops at once, so a tap a moment before landing is never lost. If it runs out
## the tap fizzles, visibly, so a dead tap never looks like a missed touch.
const HOP_BUFFER_S := 0.2
var _hop_buffer: float = 0.0
var _grounded_on_planet: bool = false
var _last_planet_for_flip: Planetoid = null
var _spin_boost_timer: float = 0.0
var _active_ink_stroke: InkStroke = null
var _active_ink_dir: float = 1.0
var _ink_surf_grace: float = 0.0 # > 0 while riding a channel (hops and the visuals read it)
var _channel_ignore: Dictionary = {} # InkStroke -> seconds before it may catch the ship again
var _channel_clear: Dictionary = {} # InkStroke -> seconds the ship has been well clear of it
## A stroke the ship has left re-arms once the ship has been this far from it (× the catch
## distance) for CHANNEL_REARM_S: crossing your own trail later catches you again.
const CHANNEL_REARM_DIST := 1.6
const CHANNEL_REARM_S := 0.15
var _channel_landed: Dictionary = {} # InkStroke -> the planet it set the ship down on
## A stroke behind the planet the ship stands on is not reached for through the ground: it
## waits, and takes the ship when the ship runs into it. "Behind" is when the way to it
## passes closer to the planet's centre than this share of the radius.
const CHANNEL_BEHIND := 0.7
## Close enough to have run into the line itself, even its last metre.
const CHANNEL_TOUCH := 1.0
var _channel_speed: float = 0.0
var _channel_leash: float = 0.0 # how far off the line before it lets go (wider while steering on)
var _ink_speed_bias: float = 0.0
## Channels: how far from the stroke the ship is caught, at the default zoom (it grows
## when zoomed out, where a fingertip covers more of the world), and how far a stroke
## that STARTS near the ship reaches out for it.
const CHANNEL_CATCH := 2.3
const CHANNEL_CATCH_START := 3.4
const CHANNEL_LOOKAHEAD := 1.7
## A stroke started this close to the ship is aimed at it: the ship keeps running while the
## finger draws, so it is caught from up to CHANNEL_AIM_REACH from the stroke's start.
const CHANNEL_AIM_START := 4.5
const CHANNEL_AIM_REACH := 12.0
const CHANNEL_SPEED := 14.5
const CHANNEL_EXIT_SPEED := 15.5
## A planet's pull while riding ink: along the line it slows a climb out (about 11 m/s on a
## planet of 29 gravity, against 14.5) and speeds a fall in (about 18); across it the ship
## sags toward the planet, about half a metre off the line (0.8 on the heaviest).
## Fractions of the planet's gravity; INK_SPEED_SPRING fades the speed change away again.
const INK_GRAVITY_ALONG := 0.3
const INK_GRAVITY_ACROSS := 1.6
const INK_SPEED_SPRING := 2.5
const CHANNEL_SPEED_MIN := 8.0
const CHANNEL_SPEED_MAX := 21.0
var _in_jet_stream: bool = false
var _jet_warp_timer: float = 0.0 # Hyper-Coast timer allowing Deep Void inter-cluster crossing!
var _jet_warp_total: float = 3.8 # length of the current coast (set from the thruster level)
var _jet_spark_timer: float = 0.0
var _hazard_invuln_timer: float = 0.0
var _launch_timer: float = 0.0 # after a hop/bounce: skip floor stick so the launch isn't cancelled
var _launch_assist_timer: float = 0.0 # after an aimed hop/bounce: weaker pull from the planet left behind
var _launch_from: Planetoid = null
var _well_hold: float = 0.0 # inside a vortex's pull: it lifts you off the ground and outweighs the planet
var _held_well: SingularityWell = null # the vortex holding you in orbit, if any
var _well_ignore: float = 0.0 # after a fling, vortices leave you alone for a moment
const WELL_FLING_SPEED := 19.0
var _hop_marker: MeshInstance3D
var _hop_marker_phase: float = 0.0
var _view_scale: float = 1.0 # camera zoom relative to the default; markers grow with it
var _locator: MeshInstance3D
var _aegis_cooldown: float = 0.0
var _landed_planet: Planetoid = null  # the planet of the current landing, null in the air
var _sticky_taps: int = 0             # taps left before a hop leaves a sticky planet
var _effect_shield: float = 0.0       # seconds of shield-planet protection left
var _teleport_cooldown: float = 0.0
## Bumps: a rival ship within contact distance pushes this one away (each client moves its
## own ship, so both ships bounce apart without any message between them).
const BUMP_COOLDOWN := 0.35
const BUMP_PUSH := 16.0
const BUMP_CARRY := 0.5
const BUMP_MAX := 32.0
## For a moment after a bump the ship may fly faster than its usual top speed, so the knock
## really sends it flying; the limit eases back over this many seconds.
const BUMP_FLING_TIME := 0.8
var _bump_cooldown: float = 0.0
var _bump_fling: float = 0.0
## Slipstream: flying close behind a fast rival pulls the ship along and lifts its top speed.
## The game manager sets it every check; it lapses SLIP_HOLD seconds after the last one.
const SLIP_ACCEL := 9.0
const SLIP_TOP_BONUS := 3.5
const SLIP_HOLD := 0.3
var _slip_dir: Vector3 = Vector3.ZERO
var _slip_strength: float = 0.0
var _slip_time: float = 0.0
var _slip_slot: int = -1
var _shield_bubble: MeshInstance3D
var _safe_bubble: float = 0.0         # seconds the bubble shows that nothing harms the hull yet
var _tether_toast_cooldown: float = 0.0
var _void_stranded_timer: float = 0.0
var _is_stranded: bool = false
var _pass_through_strokes: Dictionary = {}
var _jet_particles: CPUParticles3D
var _trail_points: Array[Vector3] = []
var _trail_mesh_instance: MeshInstance3D
var _trail_array_mesh: ArrayMesh
var _trail_sample_timer: float = 0.0


func _ready() -> void:
	# Layer 1 (Player), Mask = Planetoids (2). Gold ink is a channel the ship is drawn
	# into (see _update_channel), not a solid rail; meteors still hit it (layer 4).
	collision_layer = 1
	collision_mask = 2
	floor_max_angle = deg_to_rad(84.0)
	floor_snap_length = 0.52
	floor_stop_on_slope = false

	_build_collider_and_visuals()
	_build_jetpack_trail()
	_build_hop_marker()
	_build_locator()


func initialize(universe_mgr: UniverseManager, fx_mgr: Node, audio_mgr: Node, ink_mgr: InkManager = null, obstacle_mgr: ObstacleManager = null, prog: ProgressionManager = null) -> void:
	_universe = universe_mgr
	_fx_manager = fx_mgr
	_audio_manager = audio_mgr
	_ink_manager = ink_mgr
	_obstacle_manager = obstacle_mgr
	_progression = prog
	if _ship:
		_ship.fx = fx_mgr
	sync_upgrade_stats()
	reset_to_start()


func sync_upgrade_stats() -> void:
	if _progression:
		jet_speed = _progression.get_jet_speed()
	_update_aegis_visual()


func reset_to_start() -> void:
	is_active = false
	is_broken = false
	visible = true
	collision_layer = 1
	_safe_bubble = 0.0
	var start_pos := _universe.spawn_world_pos if _universe else Vector3(430.0, 430.0, 0.0)
	position = Vector3(start_pos.x, start_pos.y, 0.0)
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	_held_well = null
	_well_hold = 0.0
	_bump_cooldown = 0.0
	_bump_fling = 0.0
	_slip_time = 0.0
	_slip_slot = -1
	current_gravity_dir = Vector3.DOWN
	current_up = Vector3.UP
	up_direction = Vector3.UP
	distance_traveled = 0.0
	_orbit_sign = 1.0
	_travel_dir_x = 1.0
	_coyote_timer = 0.0
	_air_hops_remaining = 1
	_hop_buffer = 0.0
	_spin_boost_timer = 0.0
	_grounded_on_planet = true
	_active_ink_stroke = null
	_active_ink_dir = 1.0
	_ink_surf_grace = 0.0
	_channel_ignore.clear()
	_channel_clear.clear()
	_channel_landed.clear()
	_in_jet_stream = false
	_jet_warp_timer = 0.0
	_hazard_invuln_timer = 0.0
	_void_stranded_timer = 0.0
	_landed_planet = null
	_sticky_taps = 0
	_effect_shield = 0.0
	_teleport_cooldown = 0.0
	_set_stranded(false)
	_clear_all_pass_throughs()

	if active_planet and is_instance_valid(active_planet):
		active_planet.set_gravity_active(false)
	active_planet = null
	_last_planet_for_flip = null

	if _universe and not _universe.active_planetoids.is_empty():
		var nearest := _universe.get_nearest_live_planet(position)
		if nearest["planet"] != null:
			active_planet = nearest["planet"] as Planetoid
			_last_planet_for_flip = active_planet
			active_planet.set_gravity_active(true)

	if _visual_pivot:
		_visual_pivot.rotation = Vector3.ZERO
		_visual_pivot.scale = Vector3.ONE
		_facing_x = 1.0
		if _ship:
			_ship.set_facing(1.0, true)
		if _jet_particles:
			_jet_particles.direction = Vector3(-1.0, 0.0, 0.0)

	# A saved spot can be anywhere round the planet: stand the ship on the surface there,
	# upright to it. Until play starts nothing else turns it, and standing straight up on
	# the side of a planet it cut into the globe (seen behind the title screen).
	if active_planet:
		var off := Vector3(position.x - active_planet.global_position.x, position.y - active_planet.global_position.y, 0.0)
		if off.length() > 0.01 and off.length() < active_planet.radius + 2.0:
			var up := off.normalized()
			position = active_planet.global_position + up * (active_planet.radius + 0.52)
			position.z = 0.0
			reset_physics_interpolation()
			current_up = up
			current_gravity_dir = -up
			up_direction = up
			if _visual_pivot:
				_visual_pivot.rotation.z = atan2(-up.x, up.y)

	_trail_points.clear()
	if _trail_array_mesh:
		_trail_array_mesh.clear_surfaces()
	if _jet_particles:
		_jet_particles.emitting = false


func warp_rescue_to(safe_pos: Vector3) -> void:
	position = Vector3(safe_pos.x, safe_pos.y, 0.0)
	reset_physics_interpolation()
	velocity = Vector3(base_run_speed * 0.5, 0.0, 0.0)
	_held_well = null
	_well_hold = 0.0
	_jet_warp_timer = 0.0
	_void_stranded_timer = 0.0
	_set_stranded(false)
	_trail_points.clear()
	if _fx_manager and _fx_manager.has_method("spawn_shockwave"):
		_fx_manager.spawn_shockwave(position, Color(0.45, 0.96, 1.0), 4.0, 0.45)
	warped.emit()


## The hull broke: the ship takes no part in anything until come_back(). It is still drawn;
## whoever shows it breaking hides it.
func break_apart() -> void:
	is_active = false
	is_broken = true
	collision_layer = 0 # no orb, relic or beacon feels it
	velocity = Vector3.ZERO
	if active_planet and is_instance_valid(active_planet):
		active_planet.set_gravity_active(false)
	active_planet = null # or the camera would look back to it after the return
	_grounded_on_planet = false
	_leave_channel()
	_held_well = null
	_in_jet_stream = false
	_jet_warp_timer = 0.0
	_effect_shield = 0.0
	_slip_time = 0.0
	_slip_slot = -1
	_hop_buffer = 0.0
	_sticky_taps = 0
	_void_stranded_timer = 0.0
	_set_stranded(false)
	if _hop_marker:
		_hop_marker.visible = false
	if _shield_bubble:
		_shield_bubble.visible = false
	if _jet_particles:
		_jet_particles.emitting = false


## Whole again, where it is now. safe_s: how long the bubble shows.
func come_back(safe_s: float) -> void:
	is_broken = false
	visible = true
	collision_layer = 1
	_safe_bubble = safe_s
	start_run()


func start_run() -> void:
	is_active = true
	velocity = Vector3(base_run_speed * 0.75, 0.0, 0.0)
	if _jet_particles:
		_jet_particles.emitting = true


func is_grounded_on_planet() -> bool:
	return _grounded_on_planet


func is_jet_coasting() -> bool:
	return _in_jet_stream or _jet_warp_timer > 0.0


func apply_slingshot_boost(boost_vel: Vector3) -> void:
	_air_hops_remaining = 1
	_spin_boost_timer = 0.3
	if _active_ink_stroke != null:
		# A drawn line holds on to the ship: the ring only speeds it up along it.
		_channel_speed = maxf(_channel_speed, boost_vel.length())
		return
	velocity = Vector3(boost_vel.x, boost_vel.y, 0.0)
	if absf(velocity.x) > 1.0:
		_travel_dir_x = 1.0 if velocity.x >= 0.0 else -1.0


func apply_hazard_knockback(impulse: Vector3) -> bool:
	if not is_active or _hazard_invuln_timer > 0.0:
		return false
	if _effect_shield > 0.0:
		_hazard_invuln_timer = 0.5
		shield_absorbed.emit(global_position)
		return false
	# Aegis Shield absorbs the impact with zero knockback & converts it into Fuel!
	if _progression and _progression.has_aegis_shield() and _aegis_cooldown <= 0.0:
		_aegis_cooldown = _progression.get_aegis_recharge_time()
		_hazard_invuln_timer = 0.5
		_update_aegis_visual()
		aegis_absorbed.emit(global_position)
		return false
	_hazard_invuln_timer = 0.85
	if _ship:
		_ship.on_hit()
	_leave_channel()
	_spin_boost_timer = 0.45
	velocity = (velocity * 0.35 + impulse).limit_length(20.0)
	velocity.z = 0.0
	return true


## Thrown clear by a blast (a supernova): off the planet and the path, no shield in the way.
func apply_blast(impulse: Vector3) -> void:
	if not is_active:
		return
	_leave_channel()
	_launch_from = active_planet
	_launch_timer = 0.35
	_launch_assist_timer = 0.8
	_hazard_invuln_timer = maxf(_hazard_invuln_timer, 0.85)
	if _ship:
		_ship.on_hit()
	velocity = impulse
	velocity.z = 0.0


func try_jetpack_hop() -> void:
	if not is_active:
		return
	if _held_well != null:
		# A tap while a vortex holds you lets go: flung along the orbit.
		_fling_from_well(true)
		return
	var can_ground_hop := is_on_floor() or _coyote_timer > 0.0 or _ink_surf_grace > 0.0
	if not can_ground_hop and _air_hops_remaining <= 0:
		_hop_buffer = HOP_BUFFER_S
		return
	_hop_buffer = 0.0
	if _sticky_taps > 0 and _grounded_on_planet and is_instance_valid(_landed_planet) \
			and _landed_planet.has_effect(PlanetEffects.Effect.STICKY):
		# Goo: the first taps only pull you loose.
		_sticky_taps -= 1
		_landed_planet.poke_effect()
		if _ship:
			_ship.on_hop(0.5)
		if _fx_manager and _fx_manager.has_method("spawn_stardust_burst"):
			_fx_manager.spawn_stardust_burst(global_position - current_up * 0.4, PlanetEffects.color_of(PlanetEffects.Effect.STICKY), 10, 3.0)
		if _audio_manager and _audio_manager.has_method("play_sfx"):
			_audio_manager.play_sfx("sticky")
		return
	if _grounded_on_planet and is_instance_valid(_landed_planet) and _landed_planet.has_effect(PlanetEffects.Effect.STICKY):
		sticky_freed.emit()

	if not can_ground_hop:
		_air_hops_remaining -= 1
	_coyote_timer = 0.0
	_leave_channel()

	var forward_dir := _run_forward()
	var target := _pick_launch_target(HOP_REACH, forward_dir, null)
	if target != null:
		# Aimed hop: leap to the next planet ahead.
		_aimed_launch(target, HOP_BASE_SPEED, 0.45)
	else:
		var hop_vec := current_up * hop_speed + forward_dir * 2.8
		var radial_v := velocity.dot(current_up)
		if radial_v < 0.0:
			velocity -= current_up * radial_v
		velocity += hop_vec * (0.72 if not can_ground_hop else 1.0)
		velocity.z = 0.0
	_launch_timer = 0.15
	if _ship:
		_ship.on_hop(1.0)

	if _fx_manager and _fx_manager.has_method("spawn_stardust_burst"):
		_fx_manager.spawn_stardust_burst(global_position - current_up * 0.35, Color(0.38, 0.95, 1.0), 14, 5.0)
	if _audio_manager and _audio_manager.has_method("play_sfx"):
		_audio_manager.play_sfx("hop")
	hopped.emit(global_position)


## A tap that could not hop: a small grey puff and a dull click.
func _fizzle_hop() -> void:
	if _fx_manager and _fx_manager.has_method("spawn_stardust_burst"):
		_fx_manager.spawn_stardust_burst(global_position - current_up * 0.35, Color(0.62, 0.66, 0.74), 6, 2.0)
	if _audio_manager and _audio_manager.has_method("play_sfx"):
		_audio_manager.play_sfx("fizzle")


const HOP_REACH := 7.5 # surface-to-surface reach of an aimed hop (gaps are 3.1-6.4 m)
const BOUNCE_REACH := 13.0 # crystal worlds fling you further
const HOP_BASE_SPEED := 9.0
const BOUNCE_BASE_SPEED := 12.5


func _build_hop_marker() -> void:
	# Ring on the planet an aimed hop would take you to.
	_hop_marker = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.6
	ring.rings = 24
	ring.ring_segments = 6
	_hop_marker.mesh = ring
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.55, 0.95, 1.0, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Drawn over the planet: it sits on the rim, and the sphere used to hide half of it.
	mat.no_depth_test = true
	mat.render_priority = 4
	_hop_marker.material_override = mat
	_hop_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hop_marker.top_level = true
	_hop_marker.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_hop_marker.visible = false
	add_child(_hop_marker)


func _build_locator() -> void:
	# "You are here" ring, shown only when the camera is zoomed far out.
	_locator = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 1.0
	ring.outer_radius = 1.18
	ring.rings = 32
	ring.ring_segments = 6
	_locator.mesh = ring
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0) # white: planets' gravity rings are gold and cyan
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true # over the planets, or a globe cuts it in half
	mat.render_priority = 3
	_locator.material_override = mat
	_locator.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_locator.top_level = true
	_locator.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # placed every frame
	_locator.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_locator.visible = false
	add_child(_locator)


func set_view_scale(s: float) -> void:
	_view_scale = s
	if _ship:
		_ship.set_view_scale(s)
	if _locator == null:
		return
	# Fades in from 1.8x to 2.6x zoom; stays the same size on screen.
	var a := clampf((s - 1.8) / 0.8, 0.0, 1.0) * 0.9
	_locator.visible = a > 0.01 and is_active
	if _locator.visible:
		(_locator.material_override as StandardMaterial3D).albedo_color.a = a
		var sc := 0.9 * s * (1.0 + 0.08 * sin(GameClock.msec() * 0.006))
		_locator.scale = Vector3(sc, sc, sc)
		var drawn := get_global_transform_interpolated().origin
		_locator.global_position = Vector3(drawn.x, drawn.y, 0.4)


func _update_hop_marker(delta: float, grounded: bool) -> void:
	if _hop_marker == null:
		return
	var target: Planetoid = null
	if is_active and grounded and _jet_warp_timer <= 0.0:
		target = _pick_launch_target(HOP_REACH, _run_forward(), null)
	if target == null:
		_hop_marker.visible = false
		return
	var to_me := Vector3(global_position.x - target.global_position.x, global_position.y - target.global_position.y, 0.0).normalized()
	_hop_marker.global_position = target.global_position + to_me * (target.radius + 0.35) + Vector3(0.0, 0.0, 0.3)
	_hop_marker_phase += delta * 6.0
	var sc := (1.0 + 0.15 * sin(_hop_marker_phase)) * maxf(1.0, _view_scale * 0.6)
	_hop_marker.scale = Vector3(sc, sc, sc)
	_hop_marker.visible = true


func has_hop_target() -> bool:
	return _hop_marker != null and _hop_marker.visible


func _run_forward() -> Vector3:
	# The way you're actually running round the planet, else the facing direction.
	var t_cw := Vector3(current_up.y, -current_up.x, 0.0).normalized()
	var along := velocity.dot(t_cw)
	if absf(along) > 1.0:
		return t_cw if along > 0.0 else -t_cw
	return _compute_forward_tangent(current_up)


func _pick_launch_target(reach: float, forward: Vector3, exclude: Planetoid) -> Planetoid:
	# Best planet above the horizon and ahead of you, within reach of the surface.
	if _universe == null:
		return null
	var best: Planetoid = null
	var best_score := INF
	for p in _universe.active_planetoids:
		if not is_instance_valid(p) or p == active_planet or p == exclude:
			continue
		var to_p := Vector3(p.global_position.x - global_position.x, p.global_position.y - global_position.y, 0.0)
		var gap := to_p.length() - p.radius
		if gap > reach or gap < 0.5:
			continue
		var dir := to_p.normalized()
		var up_dot := dir.dot(current_up)
		var fwd_dot := dir.dot(forward)
		if up_dot < -0.15 or fwd_dot < -0.1:
			continue
		var score := gap - fwd_dot * 3.0 - up_dot * 1.0
		if score < best_score:
			best_score = score
			best = p
	return best


func _aimed_launch(target: Planetoid, base_speed: float, assist: float) -> void:
	var to_p := Vector3(target.global_position.x - global_position.x, target.global_position.y - global_position.y, 0.0)
	var gap := to_p.length() - target.radius
	var dir := (to_p.normalized() + current_up * 0.45).normalized()
	var speed := base_speed + gap * 1.15
	if target.has_effect(PlanetEffects.Effect.REPEL):
		# Its gravity pushes instead of catching you: aim straight at it, harder.
		dir = to_p.normalized()
		speed += 3.0
	velocity = dir * speed
	velocity.z = 0.0
	_launch_from = active_planet
	_launch_assist_timer = assist
	_coyote_timer = 0.0
	if _fx_manager and _fx_manager.has_method("spawn_gravity_tether"):
		_fx_manager.spawn_gravity_tether(global_position, target.global_position, Color(0.55, 0.95, 1.0))


## A rival's ship touched this one: pushed away from it, carrying a little of its speed.
## Not while riding ink or held by a vortex (those own the ship's motion).
func apply_bump(away: Vector3, rival_vel: Vector3, rival_slot: int) -> bool:
	if not is_active or _bump_cooldown > 0.0:
		return false
	if _active_ink_stroke != null or _held_well != null:
		return false
	away.z = 0.0
	away = away.normalized() if away.length_squared() > 0.0001 else current_up
	rival_vel.z = 0.0
	var impulse := away * BUMP_PUSH + rival_vel * BUMP_CARRY
	if _grounded_on_planet:
		impulse += current_up * 7.0
		_launch_from = active_planet
		_launch_timer = 0.25
	velocity = (velocity * 0.6 + impulse).limit_length(BUMP_MAX)
	velocity.z = 0.0
	_bump_cooldown = BUMP_COOLDOWN
	_bump_fling = BUMP_FLING_TIME
	bumped.emit(global_position, rival_slot)
	return true


## In a rival's wake: `dir` is the way it flies, `strength` 0..1 (closer and straighter
## behind is stronger). Call it again within SLIP_HOLD seconds to keep it going.
func set_slipstream(dir: Vector3, strength: float, rival_slot: int) -> void:
	if not is_active:
		return
	dir.z = 0.0
	if dir.length_squared() < 0.0001 or strength <= 0.0:
		return
	if _slip_time <= 0.0 or _slip_slot != rival_slot:
		slipstream_started.emit(rival_slot)
	_slip_dir = dir.normalized()
	_slip_strength = clampf(strength, 0.0, 1.0)
	_slip_time = SLIP_HOLD
	_slip_slot = rival_slot


func is_slipstreaming() -> bool:
	return _slip_time > 0.0


func slipstream_slot() -> int:
	return _slip_slot if _slip_time > 0.0 else -1


func _physics_process(delta: float) -> void:
	position.z = 0.0
	velocity.z = 0.0

	if not is_active:
		_animate_idle(delta)
		return

	if _hazard_invuln_timer > 0.0:
		_hazard_invuln_timer = maxf(0.0, _hazard_invuln_timer - delta)
	if _launch_timer > 0.0:
		_launch_timer = maxf(0.0, _launch_timer - delta)
	if _hop_buffer > 0.0:
		if is_on_floor() or _ink_surf_grace > 0.0:
			try_jetpack_hop() # landed with a tap waiting: hop now
		else:
			_hop_buffer = maxf(0.0, _hop_buffer - delta)
			if _hop_buffer <= 0.0:
				_fizzle_hop()
	if _launch_assist_timer > 0.0:
		_launch_assist_timer = maxf(0.0, _launch_assist_timer - delta)
	if _well_hold > 0.0:
		_well_hold = maxf(0.0, _well_hold - delta)
	if _well_ignore > 0.0:
		_well_ignore = maxf(0.0, _well_ignore - delta)
	if _bump_cooldown > 0.0:
		_bump_cooldown = maxf(0.0, _bump_cooldown - delta)
	if _bump_fling > 0.0:
		_bump_fling = maxf(0.0, _bump_fling - delta)
	if _slip_time > 0.0:
		_slip_time = maxf(0.0, _slip_time - delta)
		if _slip_time <= 0.0:
			_slip_slot = -1
	if _aegis_cooldown > 0.0:
		_aegis_cooldown = maxf(0.0, _aegis_cooldown - delta)
		if _aegis_cooldown <= 0.0:
			_update_aegis_visual()
	if _teleport_cooldown > 0.0:
		_teleport_cooldown = maxf(0.0, _teleport_cooldown - delta)
	if _effect_shield > 0.0:
		_effect_shield = maxf(0.0, _effect_shield - delta)
	if _safe_bubble > 0.0:
		_safe_bubble = maxf(0.0, _safe_bubble - delta)
	if _shield_bubble:
		# Blinks through its last two seconds (the last one after a hull break).
		_shield_bubble.visible = (_effect_shield > 0.0 and (_effect_shield > 2.0 or fmod(_effect_shield, 0.3) > 0.12)) \
			or (_safe_bubble > 0.0 and (_safe_bubble > 1.0 or fmod(_safe_bubble, 0.3) > 0.12))
	if _tether_toast_cooldown > 0.0:
		_tether_toast_cooldown = maxf(0.0, _tether_toast_cooldown - delta)
	if _jet_warp_timer > 0.0:
		_jet_warp_timer = maxf(0.0, _jet_warp_timer - delta)

	_update_pass_through_timers()
	_update_gravity_field(delta)

	for st in _channel_landed.keys():
		if not is_instance_valid(st) or not is_instance_valid(_channel_landed[st]):
			_channel_landed.erase(st)
	for st in _channel_ignore.keys():
		if not is_instance_valid(st) or not (st as InkStroke).is_channel_live():
			_channel_ignore.erase(st)
			_channel_clear.erase(st)
			continue
		_channel_ignore[st] = float(_channel_ignore[st]) - delta
		var away := float((st as InkStroke).channel_sample(global_position, 0.0)["dist"]) > _channel_catch() * CHANNEL_REARM_DIST
		_channel_clear[st] = (float(_channel_clear.get(st, 0.0)) + delta) if away else 0.0
		if float(_channel_ignore[st]) <= 0.0 or float(_channel_clear[st]) >= CHANNEL_REARM_S:
			_channel_ignore.erase(st)
			_channel_clear.erase(st)

	var target_speed := base_run_speed
	var on_floor := is_on_floor() and _launch_timer <= 0.0 and _well_hold <= 0.0
	if on_floor and is_instance_valid(_landed_planet) and _landed_planet.has_effect(PlanetEffects.Effect.STICKY):
		target_speed *= 0.4

	# Check fuel-powered Cyan Jet streams first!
	_in_jet_stream = _apply_jet_streams(delta)

	var surfing_ink := (not _in_jet_stream) and _update_channel(delta)

	if _in_jet_stream:
		_grounded_on_planet = false
		_leave_channel()
		_jet_warp_total = _progression.get_jet_warp_duration() if _progression else 3.8
		_jet_warp_timer = _jet_warp_total
	elif surfing_ink:
		_ride_channel(delta, target_speed)
	elif on_floor:
		_coyote_timer = 0.18
		_air_hops_remaining = 1
		_jet_warp_timer = 0.0 # Landed safely in a cluster!
		var floor_n := get_floor_normal()
		floor_n = Vector3(floor_n.x, floor_n.y, 0.0).normalized()
		if floor_n.length_squared() < 0.01:
			floor_n = current_up

		var tangent := _compute_surface_tangent(floor_n)
		if absf(tangent.x) > 0.15:
			_travel_dir_x = 1.0 if tangent.x >= 0.0 else -1.0
		var tang_speed := velocity.dot(tangent)
		var new_tang_speed := move_toward(tang_speed, target_speed, delta * 34.0)
		var norm_speed := velocity.dot(floor_n)
		norm_speed = minf(norm_speed, -1.8)
		velocity = tangent * new_tang_speed + floor_n * norm_speed
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
		_grounded_on_planet = false
		if _coyote_timer <= 0.0:
			_landed_planet = null

		if active_planet and is_instance_valid(active_planet) and active_planet.has_effect(PlanetEffects.Effect.REPEL):
			# Reverse gravity pushes you away from the planet.
			velocity -= current_gravity_dir * (active_planet.gravity_strength * PlanetEffects.REPEL_PUSH) * delta
		elif active_planet and is_instance_valid(active_planet):
			# Inside a planetoid's gravity field: reduce pull gently during active Jet escape
			# Reduced pull during the first 0.7 s of a jet launch so you can leave the planet.
			var g_scale := 0.25 if _jet_warp_timer > _jet_warp_total - 0.7 else 1.0
			if _launch_assist_timer > 0.0 and active_planet == _launch_from:
				g_scale = minf(g_scale, 0.3)
			if _well_hold > 0.0:
				g_scale = minf(g_scale, 0.3)
			velocity += current_gravity_dir * (active_planet.gravity_strength * g_scale) * delta
		elif _jet_warp_timer > 0.0:
			# Deep Void Hyper-Coast! Almost zero drag so the Jet rockets cleanly across to the next cluster!
			velocity = velocity.lerp(velocity.normalized() * maxf(velocity.length(), 19.5), delta * 0.4)
			_jet_spark_timer -= delta
			if _jet_spark_timer <= 0.0:
				_jet_spark_timer = 0.08
				if _fx_manager and _fx_manager.has_method("spawn_stardust_burst"):
					_fx_manager.spawn_stardust_burst(global_position, Color(0.28, 0.96, 1.0), 4, 3.2)
		else:
			# Deep Void WITHOUT Jet: soft Cluster-Edge Tether gently pulls back toward nearest planetoid!
			_apply_cluster_edge_tether(delta)

	# Apply Blue Singularity slingshots & Solar Winds when not locked to a Jet stream
	if not _in_jet_stream:
		_apply_singularity_wells(delta)
		if not on_floor and not surfing_ink and _obstacle_manager:
			velocity += _obstacle_manager.sample_wind_accel(global_position) * delta

	var max_spd := 27.5 if (_in_jet_stream or _jet_warp_timer > 0.0) else 22.0
	if _slip_time > 0.0 and not on_floor and not surfing_ink and _held_well == null:
		velocity += _slip_dir * (SLIP_ACCEL * _slip_strength) * delta
		max_spd += SLIP_TOP_BONUS * _slip_strength
	if _bump_fling > 0.0:
		max_spd = maxf(max_spd, lerpf(max_spd, BUMP_MAX, _bump_fling / BUMP_FLING_TIME))
	if velocity.length() > max_spd:
		velocity = velocity.normalized() * max_spd
	velocity.z = 0.0

	var prev_pos := position
	var pre_move_vel := velocity
	up_direction = current_up
	move_and_slide()
	position.z = 0.0

	distance_traveled += Vector2(position.x - prev_pos.x, position.y - prev_pos.y).length()

	_handle_slide_collisions(pre_move_vel, target_speed)
	if surfing_ink and _active_ink_stroke != null:
		_land_from_channel(pre_move_vel)
	_check_universe_wrap()
	_update_stranded_check(delta)

	var visual_grounded := (not _in_jet_stream) and (on_floor or surfing_ink or _ink_surf_grace > 0.0)
	_update_visual_orientation_and_anim(delta, visual_grounded)
	_update_ship_state(delta, visual_grounded, surfing_ink)
	_update_starlight_trail(delta)
	_update_hop_marker(delta, visual_grounded)


func _apply_cluster_edge_tether(delta: float) -> void:
	if _universe == null:
		return
	var nearest := _universe.get_nearest_live_planet(global_position)
	var p: Planetoid = nearest["planet"] as Planetoid
	var sd: float = float(nearest["surface_dist"])
	if p != null and is_instance_valid(p):
		var to_p := Vector3(p.global_position.x - global_position.x, p.global_position.y - global_position.y, 0.0)
		if to_p.length_squared() > 0.01:
			var pull_dir := to_p.normalized()
			if sd > UniverseManager.RAMP_ZONE_SURFACE_DIST:
				# Gently brake outward escape and pull back toward cluster halo
				var outward := velocity.dot(-pull_dir)
				if outward > 0.0:
					velocity -= (-pull_dir) * outward * clampf(delta * 5.0, 0.0, 1.0)
				velocity += pull_dir * 26.0 * delta
				if _tether_toast_cooldown <= 0.0:
					_tether_toast_cooldown = 2.0
					cluster_edge_tethered.emit(global_position)
			else:
				velocity += pull_dir * 12.0 * delta
	else:
		# Very deep void after jet expired: gently decelerate
		velocity = velocity.lerp(Vector3.ZERO, delta * 0.65)


func _check_universe_wrap() -> void:
	var shift := Vector3.ZERO
	if position.x < 0.0:
		shift.x = UniverseManager.UNIVERSE_W
	elif position.x >= UniverseManager.UNIVERSE_W:
		shift.x = -UniverseManager.UNIVERSE_W

	if position.y < 0.0:
		shift.y = UniverseManager.UNIVERSE_H
	elif position.y >= UniverseManager.UNIVERSE_H:
		shift.y = -UniverseManager.UNIVERSE_H

	if shift != Vector3.ZERO:
		position += shift
		reset_physics_interpolation()
		for i in range(_trail_points.size()):
			_trail_points[i] += shift
		universe_wrapped.emit(shift, position)


func _update_stranded_check(delta: float) -> void:
	if _universe == null or _ink_manager == null:
		return
	var in_zone := _universe.is_in_cluster_ramp_zone(global_position)
	if in_zone or _jet_warp_timer > 0.0 or _ink_manager.current_fuel >= _ink_manager.jet_cost:
		_void_stranded_timer = 0.0
		_set_stranded(false)
	else:
		_void_stranded_timer += delta
		if _void_stranded_timer > 2.5:
			_set_stranded(true)


func _set_stranded(val: bool) -> void:
	if _is_stranded != val:
		_is_stranded = val
		stranded_state_changed.emit(_is_stranded)


func _apply_jet_streams(delta: float) -> bool:
	if _ink_manager == null:
		return false

	var streams := _ink_manager.get_active_slipstreams()
	if streams.is_empty():
		return false

	var best_stroke: InkStroke = null
	var best_sample: Dictionary = {}
	var best_dist := INF

	for s in streams:
		var sample := s.sample_slipstream(global_position)
		if bool(sample["in_field"]):
			var d := float(sample["dist"])
			if d < best_dist:
				best_dist = d
				best_stroke = s
				best_sample = sample

	if best_stroke == null:
		return false

	var tang := best_sample["tangent"] as Vector3
	var closest := best_sample["closest"] as Vector3
	var u := float(best_sample["u"])
	var field_weight := clampf(1.0 - (best_dist / (best_stroke.slipstream_radius * 1.15)), 0.4, 1.0)

	var to_center := Vector3(closest.x - global_position.x, closest.y - global_position.y, 0.0)
	var perp_center := to_center - tang * to_center.dot(tang)
	var desired_vel := tang * jet_speed + perp_center * 5.0
	if u > 0.84:
		desired_vel = tang * (jet_speed * 1.08)

	velocity = velocity.lerp(desired_vel, clampf(delta * 16.5 * field_weight, 0.0, 1.0))
	velocity.z = 0.0

	if absf(tang.x) > 0.12:
		_travel_dir_x = 1.0 if tang.x >= 0.0 else -1.0
	_air_hops_remaining = 1
	_coyote_timer = 0.22

	_jet_spark_timer -= delta
	if _jet_spark_timer <= 0.0:
		_jet_spark_timer = 0.06
		if _fx_manager and _fx_manager.has_method("spawn_stardust_burst"):
			_fx_manager.spawn_stardust_burst(global_position, Color(0.28, 0.96, 1.0), 6, 4.5)

	if best_stroke.can_bounce_now():
		best_stroke.trigger_bounce_pulse(global_position, tang)
		if _audio_manager and _audio_manager.has_method("play_sfx"):
			_audio_manager.play_sfx("jet", -6.0, 1.15)
		if _ship:
			_ship.on_hop(0.8)
		jet_boosted.emit(global_position, tang)

	return true


func _apply_singularity_wells(delta: float) -> void:
	if _ink_manager == null:
		return
	var wells := _ink_manager.get_active_singularities()
	if _held_well != null and (not is_instance_valid(_held_well) or not wells.has(_held_well)):
		# The vortex faded while holding you: it lets go with the same fling as a tap.
		_fling_from_well()
		return
	if wells.is_empty() or _well_ignore > 0.0:
		return
	for w in wells:
		var accel := w.compute_slingshot_accel(global_position, velocity)
		if accel.length_squared() > 0.01:
			# Without this the ground branch pins you to the surface and the planet's gravity
			# outweighs the pull, so a vortex drawn beside you did nothing.
			_well_hold = 0.12
			if _held_well == null and w.holds(global_position):
				_held_well = w
			velocity += accel * delta
			velocity.z = 0.0
			_air_hops_remaining = 1
			if absf(velocity.x) > 1.5:
				_travel_dir_x = 1.0 if velocity.x >= 0.0 else -1.0


func _fling_from_well(by_tap: bool = false) -> void:
	var w := _held_well
	var rival := is_instance_valid(w) and w.rival
	_held_well = null
	_well_ignore = 0.7
	_well_hold = 0.0
	var dir := Vector3(velocity.x, velocity.y, 0.0)
	if dir.length_squared() < 0.5 and is_instance_valid(w):
		var out := Vector3(global_position.x - w.global_position.x, global_position.y - w.global_position.y, 0.0)
		dir = Vector3(out.y, -out.x, 0.0)
	dir = dir.normalized()
	velocity = dir * WELL_FLING_SPEED
	velocity.z = 0.0
	_launch_timer = 0.15
	_launch_from = active_planet
	_launch_assist_timer = 0.5
	_coyote_timer = 0.0
	if _ship:
		_ship.on_hop(1.5)
	if absf(dir.x) > 0.15:
		_travel_dir_x = 1.0 if dir.x >= 0.0 else -1.0
	if _fx_manager and _fx_manager.has_method("spawn_shockwave"):
		_fx_manager.spawn_shockwave(global_position, Color(0.28, 0.54, 1.0), 2.6, 0.32)
	if _audio_manager and _audio_manager.has_method("play_sfx"):
		_audio_manager.play_sfx("fling")
	well_flung.emit(by_tap, rival)
	hopped.emit(global_position)


func _update_gravity_field(delta: float) -> void:
	if _universe == null:
		return

	var best_planet: Planetoid = null
	var best_score: float = INF

	for p in _universe.active_planetoids:
		if not is_instance_valid(p):
			continue
		var dist := Vector2(global_position.x - p.global_position.x, global_position.y - p.global_position.y).length()
		if dist <= p.gravity_radius:
			var surface_dist := dist - p.radius
			if p == active_planet:
				surface_dist -= 0.55
			if surface_dist < best_score:
				best_score = surface_dist
				best_planet = p

	if best_planet != active_planet:
		if active_planet and is_instance_valid(active_planet):
			active_planet.set_gravity_active(false)
			if active_planet.is_heavy_crimson() and not active_planet.escaped_bonus_awarded:
				active_planet.escaped_bonus_awarded = true
				crimson_escaped.emit(global_position)
		active_planet = best_planet
		if active_planet != null:
			active_planet.set_gravity_active(true)
			_universe.mark_planet_visited(active_planet.planet_id)
			var new_dir := (active_planet.global_position - global_position)
			new_dir.z = 0.0
			if new_dir.length_squared() > 0.001:
				new_dir = new_dir.normalized()
			if _last_planet_for_flip != active_planet:
				_last_planet_for_flip = active_planet
				_on_gravity_flip(active_planet, new_dir)

	if active_planet and is_instance_valid(active_planet):
		var pull := active_planet.global_position - global_position
		pull.z = 0.0
		if pull.length_squared() > 0.001:
			var desired_grav := pull.normalized()
			current_gravity_dir = current_gravity_dir.lerp(desired_grav, clampf(delta * 14.0, 0.0, 1.0)).normalized()
	elif velocity.length_squared() > 4.0 and _jet_warp_timer > 0.0:
		# Align astronaut sleekly perpendicular to high-speed Jet flight vector in deep void
		var flight_up := Vector3(-velocity.y, velocity.x, 0.0).normalized()
		if flight_up.y < 0.0:
			flight_up = -flight_up
		current_gravity_dir = current_gravity_dir.lerp(-flight_up, clampf(delta * 4.0, 0.0, 1.0)).normalized()

	current_up = -current_gravity_dir


func _on_gravity_flip(new_planet: Planetoid, new_grav_dir: Vector3) -> void:
	var new_up := -new_grav_dir
	var t_cw := Vector3(new_up.y, -new_up.x, 0.0).normalized()
	if velocity.length_squared() > 2.0:
		_orbit_sign = 1.0 if velocity.dot(t_cw) >= 0.0 else -1.0
	else:
		_orbit_sign = 1.0 if (t_cw.x * _travel_dir_x) >= 0.0 else -1.0
	_air_hops_remaining = 1
	# Entering a new cluster cleanly ends Hyper-Coast so gravity captures you smoothly
	if _jet_warp_timer > 0.0 and _jet_warp_timer < _jet_warp_total - 0.6:
		_jet_warp_timer = 0.0

	if _fx_manager and _fx_manager.has_method("spawn_gravity_tether"):
		_fx_manager.spawn_gravity_tether(global_position, new_planet.global_position, Color(1.0, 0.86, 0.45))
	if _fx_manager and _fx_manager.has_method("spawn_shockwave"):
		_fx_manager.spawn_shockwave(global_position, Color(1.0, 0.84, 0.42), 2.5, 0.36)
	if _audio_manager and _audio_manager.has_method("play_sfx"):
		_audio_manager.play_sfx("flip")

	gravity_flipped.emit(new_planet, global_position)


## Landing on a planet claims it. Resting on it does not ask again, so two ships parked on
## one planet in a match do not keep taking it from each other.
func _claim_on_landing(pid: int) -> void:
	var now := GameClock.msec()
	# An unowned planet keeps asking (a request can arrive before the server knows where
	# the ship is); the universe spaces the requests out.
	if pid != _claim_pid or now - _claim_touch_ms > CLAIM_NEW_CONTACT_MS or int(_universe.planets[pid]["owner"]) == Factions.NONE:
		_universe.request_claim(pid)
	_claim_pid = pid
	_claim_touch_ms = now


func _handle_slide_collisions(pre_move_vel: Vector3, target_speed: float) -> void:
	_grounded_on_planet = false
	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		var collider := col.get_collider()
		if collider is Planetoid:
			var planet := collider as Planetoid
			if _universe:
				_universe.mark_planet_visited(planet.planet_id)
				_claim_on_landing(planet.planet_id)
			if planet.has_effect(PlanetEffects.Effect.REPEL):
				_repel_bounce(planet, col.get_normal(), pre_move_vel)
				return
			if planet.has_effect(PlanetEffects.Effect.TELEPORT) and planet != _landed_planet \
					and _teleport_cooldown <= 0.0 and planet.twin_id >= 0:
				_teleport_to_twin(planet)
				return
			if planet.is_crystal_bouncer() and planet.can_crystal_bounce_now():
				planet.mark_crystal_bounced()
				planet.poke_effect()
				var bn := col.get_normal()
				bn = Vector3(bn.x, bn.y, 0.0)
				bn = bn.normalized() if bn.length_squared() > 0.01 else current_up
				var tang := Vector3(bn.y, -bn.x, 0.0).normalized()
				var carry := tang * clampf(pre_move_vel.dot(tang), -9.5, 9.5)
				var fwd := tang if pre_move_vel.dot(tang) >= 0.0 else -tang
				var fling := _pick_launch_target(BOUNCE_REACH, fwd, planet)
				if fling != null:
					_aimed_launch(fling, BOUNCE_BASE_SPEED, 0.6)
				else:
					velocity = (bn * 15.8 + carry * 0.75).limit_length(20.5)
					velocity.z = 0.0
				_launch_timer = 0.15
				_air_hops_remaining = 1
				_spin_boost_timer = 0.35
				if _fx_manager and _fx_manager.has_method("spawn_shockwave"):
					_fx_manager.spawn_shockwave(col.get_position(), Color(0.30, 0.55, 1.0), 3.4, 0.36)
				if _fx_manager and _fx_manager.has_method("spawn_stardust_burst"):
					_fx_manager.spawn_stardust_burst(col.get_position(), Color(0.45, 0.68, 1.0), 20, 7.0)
				if _audio_manager and _audio_manager.has_method("play_sfx"):
					_audio_manager.play_sfx("bounce")
				if _ship:
					_ship.on_hop(1.3)
				crystal_bounced.emit(col.get_position())
				return
			_grounded_on_planet = true
			if planet != _landed_planet:
				_on_new_landing(planet)


## A fresh landing (not resting on): sticky goo grabs you, a shield planet shields you.
func _on_new_landing(planet: Planetoid) -> void:
	_landed_planet = planet
	match planet.effect:
		PlanetEffects.Effect.STICKY:
			_sticky_taps = PlanetEffects.STICKY_TAPS
			planet.poke_effect()
		PlanetEffects.Effect.SHIELD:
			_effect_shield = PlanetEffects.SHIELD_TIME
			planet.poke_effect()
		PlanetEffects.Effect.NONE:
			pass
		_:
			planet.poke_effect()
	planet_landed.emit(planet)


## Reverse gravity: touching the surface (which still claims the planet) springs you off.
func _repel_bounce(planet: Planetoid, normal: Vector3, pre_move_vel: Vector3) -> void:
	var n := Vector3(normal.x, normal.y, 0.0)
	n = n.normalized() if n.length_squared() > 0.01 else current_up
	var tang := Vector3(n.y, -n.x, 0.0)
	velocity = n * 9.0 + tang * clampf(pre_move_vel.dot(tang), -8.0, 8.0) * 0.8
	velocity.z = 0.0
	_launch_timer = 0.15
	_air_hops_remaining = 1
	_landed_planet = null
	planet.poke_effect()
	if _fx_manager and _fx_manager.has_method("spawn_shockwave"):
		_fx_manager.spawn_shockwave(global_position, PlanetEffects.color_of(PlanetEffects.Effect.REPEL), 2.6, 0.3)
	if _audio_manager and _audio_manager.has_method("play_sfx"):
		_audio_manager.play_sfx("repel")
	repelled.emit()


## Out of the twin at the same angle you went into this one, just above its surface, so
## its gravity sets you down on it (and claims it).
func _teleport_to_twin(planet: Planetoid) -> void:
	var from := global_position
	var out := Vector3(from.x - planet.global_position.x, from.y - planet.global_position.y, 0.0)
	out = out.normalized() if out.length_squared() > 0.001 else Vector3.UP
	var twin_pos := _universe.planet_render_pos(planet.twin_id, from)
	var twin_r := float(_universe.planets[planet.twin_id]["radius"])
	planet.poke_effect()
	_leave_channel()
	global_position = Vector3(twin_pos.x, twin_pos.y, 0.0) + out * (twin_r + 0.9)
	reset_physics_interpolation()
	velocity = -out * 2.0
	_teleport_cooldown = PlanetEffects.TELEPORT_COOLDOWN
	_landed_planet = null
	_coyote_timer = 0.0
	_launch_timer = 0.0
	var twin := _universe.get_spawned_planet(planet.twin_id)
	if twin:
		twin.poke_effect()
	teleported.emit(from, global_position, planet.twin_id)


func has_effect_shield() -> bool:
	return _effect_shield > 0.0


## Asked by InkManager when a stroke starts: is it on or beside the ship?
func is_aim_start(world_pos: Vector3) -> bool:
	var d := world_pos - global_position
	d.z = 0.0
	return is_active and d.length() < CHANNEL_AIM_START * clampf(_view_scale, 1.0, 2.2)


func _channel_catch() -> float:
	return CHANNEL_CATCH * clampf(_view_scale, 1.0, 2.2)


## Keeps the ship in its channel, or catches it in one nearby. Returns true while riding.
func _update_channel(_delta: float) -> bool:
	if _ink_manager == null or _held_well != null:
		_leave_channel()
		return false
	var cur := _active_ink_stroke
	if cur != null and (not is_instance_valid(cur) or not cur.is_channel_live()):
		# The ink evaporated under the ship: it carries on with what it had.
		_release_channel(false)
		cur = null
	if cur != null:
		var smp := cur.channel_sample(global_position, 0.0)
		var d := float(smp["dist"])
		# Caught from afar (an aimed stroke): the leash only tightens as the ship closes in.
		_channel_leash = maxf(_channel_catch() * 1.7, minf(_channel_leash, d + 2.0))
		if d > _channel_leash:
			_leave_channel()
			return false
		_ink_surf_grace = 0.2
		return true

	var catch_r := _channel_catch()
	var best: InkStroke = null
	var best_score := INF
	for st in _ink_manager.get_active_channels():
		if _channel_ignore.has(st):
			continue
		var smp := st.channel_sample(global_position, 0.0)
		var left := float(smp["length"]) - float(smp["s"])
		var d := float(smp["dist"])
		if left < 1.0 and not st.is_drawing and (d > CHANNEL_TOUCH or left < 0.45):
			continue # only the tail is near: nothing to ride
		if _is_line_behind_planet(smp) or _is_line_into_planet(st, smp):
			continue
		var zoom := clampf(_view_scale, 1.0, 2.2)
		var near_start := float(smp["start_dist"]) < CHANNEL_CATCH_START * zoom
		var aimed := st.aimed and float(smp["start_dist"]) < CHANNEL_AIM_REACH * zoom
		if d > catch_r and not near_start and not aimed:
			continue
		# An aimed stroke wins over one that merely passes by.
		var score := d - (100.0 if aimed else 0.0)
		if score < best_score:
			best_score = score
			best = st
	if best == null:
		return false
	_active_ink_stroke = best
	_active_ink_dir = 1.0
	_ink_surf_grace = 0.2
	best.aimed = false # once
	_channel_leash = float(best.channel_sample(global_position, 0.0)["dist"]) + 2.0
	_channel_speed = maxf(velocity.length(), base_run_speed * 0.8)
	_ink_speed_bias = 0.0
	_launch_timer = 0.0
	_coyote_timer = 0.2
	best.set_riding(true)
	if _audio_manager and _audio_manager.has_method("play_sfx"):
		_audio_manager.play_sfx("slide")
	if _fx_manager and _fx_manager.has_method("spawn_stardust_burst"):
		_fx_manager.spawn_stardust_burst(global_position, Color(1.0, 0.82, 0.4), 10, 4.0)
	channel_caught.emit(best)
	return true


## The planet the ship stands on is in the way of the stroke.
func _is_line_behind_planet(smp: Dictionary) -> bool:
	if not _is_on_active_planet():
		return false
	var c := active_planet.global_position
	var near := Geometry2D.get_closest_point_to_segment(Vector2(c.x, c.y),
		Vector2(global_position.x, global_position.y), Vector2(smp["closest"].x, smp["closest"].y))
	return near.distance_to(Vector2(c.x, c.y)) < active_planet.radius * CHANNEL_BEHIND


## The stroke runs into the planet the ship stands on, or was just set down on by this very
## stroke: it leads here, so there is nothing to ride. Where it comes out again behind the
## planet it counts like any other.
func _is_line_into_planet(st: InkStroke, smp: Dictionary) -> bool:
	var p: Planetoid = active_planet if _is_on_active_planet() else _channel_landed.get(st)
	if p == null or not is_instance_valid(p):
		return false
	var at := smp["closest"] as Vector3
	var out := Vector3(at.x - p.global_position.x, at.y - p.global_position.y, 0.0)
	var on := st.point_at(float(smp["s"]) + 0.5) - at
	if out.length() > p.radius + 2.5 or on.normalized().dot(out.normalized()) > -0.3:
		return false
	# It heads down: does it reach the ground, or only dip?
	var end := st.point_at(minf(float(smp["s"]) + p.radius + 2.5, st.total_length))
	var c := Vector2(p.global_position.x, p.global_position.y)
	return Geometry2D.get_closest_point_to_segment(c, Vector2(at.x, at.y), Vector2(end.x, end.y)).distance_to(c) < p.radius + 0.2


func _is_on_active_planet() -> bool:
	return is_on_floor() and active_planet != null and is_instance_valid(active_planet)


## Steers toward a point a little ahead on the stroke (pure pursuit): it pulls the ship
## onto the line from wherever it was caught and smooths out a shaky finger. The planet
## still pulls a little (INK_GRAVITY_*): a stroke drawn outward lifts the ship off, slower.
func _ride_channel(delta: float, _target_speed: float) -> void:
	var st := _active_ink_stroke
	var smp := st.channel_sample(global_position, CHANNEL_LOOKAHEAD)
	var s := float(smp["s"])
	var left := float(smp["length"]) - s
	_coyote_timer = 0.2
	_air_hops_remaining = 1
	_grounded_on_planet = false

	if not st.is_drawing and left < 0.45:
		_release_channel(true)
		return

	var cap := CHANNEL_SPEED
	if st.is_drawing:
		# Chasing the fingertip: it slows near the tip and waits there for the finger.
		cap = clampf(left * 6.0, 0.0, CHANNEL_SPEED)
	var to_target := smp["target"] as Vector3 - global_position
	to_target.z = 0.0
	var pull := _ink_gravity()
	var along := to_target.normalized() if to_target.length_squared() > 0.0004 else Vector3.ZERO
	# Speed eases back to the channel's own, while the pull along the line works on it.
	_channel_speed = move_toward(_channel_speed, CHANNEL_SPEED, delta * 30.0)
	# What the pull has added to or taken from the speed; it fades when the pull stops.
	_ink_speed_bias += (pull.dot(along) * INK_GRAVITY_ALONG - _ink_speed_bias * INK_SPEED_SPRING) * delta
	var spd := minf(clampf(_channel_speed + _ink_speed_bias, CHANNEL_SPEED_MIN, CHANNEL_SPEED_MAX), cap)

	var want := along * spd
	velocity = velocity.lerp(want, clampf(delta * 12.0, 0.0, 1.0))
	velocity += (pull - along * pull.dot(along)) * INK_GRAVITY_ACROSS * delta
	velocity.z = 0.0

	var dir := Vector3(velocity.x, velocity.y, 0.0)
	if absf(dir.x) > 1.0:
		_travel_dir_x = 1.0 if dir.x >= 0.0 else -1.0


## The pull of the planet whose field the ship is in (reversed by a REPEL planet).
func _ink_gravity() -> Vector3:
	if active_planet == null or not is_instance_valid(active_planet):
		return Vector3.ZERO
	var g := current_gravity_dir * active_planet.gravity_strength
	if active_planet.has_effect(PlanetEffects.Effect.REPEL):
		g = -g * PlanetEffects.REPEL_PUSH
	g.z = 0.0
	return g


## Out of the far end: flung along the last stretch, with the planet left behind pulling
## weakly for a moment so the launch is not swallowed straight back.
func _release_channel(fling: bool) -> void:
	var st := _active_ink_stroke
	if fling and is_instance_valid(st):
		var smp := st.channel_sample(global_position, 0.0)
		var out := smp["end_tangent"] as Vector3
		velocity = out * maxf(CHANNEL_EXIT_SPEED, velocity.length())
		velocity.z = 0.0
		if _fx_manager and _fx_manager.has_method("spawn_shockwave"):
			_fx_manager.spawn_shockwave(global_position, Color(1.0, 0.78, 0.36), 2.4, 0.3)
		if _ship:
			_ship.on_hop(1.2)
		if _audio_manager and _audio_manager.has_method("play_sfx"):
			_audio_manager.play_sfx("fling", -1.0, 1.12)
	_launch_timer = 0.2
	_launch_from = active_planet
	_launch_assist_timer = 0.75
	_air_hops_remaining = 1
	_coyote_timer = 0.0
	_leave_channel()


## A channel drawn into a planet lands the ship on it instead of pinning it to the ground;
## the end of that stroke then leaves it alone (_is_line_into_planet).
func _land_from_channel(pre_move_vel: Vector3) -> void:
	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		if not (col.get_collider() is Planetoid):
			continue
		var n := col.get_normal()
		n = Vector3(n.x, n.y, 0.0)
		var st := _active_ink_stroke
		var tang := st.get_tangent_and_u_near(global_position)["tangent"] as Vector3
		# Head-on: the line itself dives into this planet, not a wobble grazing the one
		# the ship is leaving.
		if pre_move_vel.dot(n) < -2.0 and tang.dot(n) < -0.55:
			_leave_channel()
			if is_instance_valid(st):
				_channel_landed[st] = col.get_collider()
			_launch_timer = 0.0
			return


func _leave_channel() -> void:
	var st := _active_ink_stroke
	if is_instance_valid(st):
		st.set_riding(false)
		_channel_ignore[st] = 0.8
		_channel_clear[st] = 0.0
	_active_ink_stroke = null
	_ink_surf_grace = 0.0


func _surface_up_for_tangent(tang: Vector3) -> Vector3:
	var n1 := Vector3(-tang.y, tang.x, 0.0).normalized()
	return n1 if n1.dot(current_up) >= 0.0 else -n1


func _grant_pass_through(stroke: InkStroke, duration: float) -> void:
	if not is_instance_valid(stroke):
		return
	add_collision_exception_with(stroke)
	_pass_through_strokes[stroke] = GameClock.sec() + duration


func _update_pass_through_timers() -> void:
	if _pass_through_strokes.is_empty():
		return
	var now := GameClock.sec()
	var expired: Array = []
	for stroke in _pass_through_strokes.keys():
		if not is_instance_valid(stroke) or now >= float(_pass_through_strokes[stroke]):
			expired.append(stroke)
	for stroke in expired:
		if is_instance_valid(stroke):
			remove_collision_exception_with(stroke as Node)
		_pass_through_strokes.erase(stroke)


func _clear_all_pass_throughs() -> void:
	for stroke in _pass_through_strokes.keys():
		if is_instance_valid(stroke):
			remove_collision_exception_with(stroke as Node)
	_pass_through_strokes.clear()


func _compute_surface_tangent(surface_normal: Vector3) -> Vector3:
	var t_cw := Vector3(surface_normal.y, -surface_normal.x, 0.0).normalized()
	var t_ccw := -t_cw

	var on_ink := false
	for i in range(get_slide_collision_count()):
		if get_slide_collision(i).get_collider() is InkStroke:
			on_ink = true
			break

	if on_ink:
		return t_cw if (t_cw.x * _travel_dir_x) >= 0.0 else t_ccw

	return t_cw if _orbit_sign >= 0.0 else t_ccw


func _compute_forward_tangent(up_vec: Vector3) -> Vector3:
	var t_cw := Vector3(up_vec.y, -up_vec.x, 0.0).normalized()
	return t_cw if (t_cw.x * _travel_dir_x) >= 0.0 else -t_cw


func _update_visual_orientation_and_anim(delta: float, on_floor: bool) -> void:
	if _visual_pivot == null:
		return

	var visual_up := current_up
	if _active_ink_stroke != null and is_instance_valid(_active_ink_stroke) and _ink_surf_grace > 0.0:
		var info := _active_ink_stroke.get_tangent_and_u_near(global_position)
		var tang := (info["tangent"] as Vector3) * _active_ink_dir
		visual_up = _surface_up_for_tangent(tang)

	var target_z_angle := atan2(-visual_up.x, visual_up.y)
	if _spin_boost_timer > 0.0:
		_spin_boost_timer -= delta
		_visual_pivot.rotation.z -= delta * 14.0
	else:
		_visual_pivot.rotation.z = lerp_angle(_visual_pivot.rotation.z, target_z_angle, clampf(delta * 13.0, 0.0, 1.0))

	var right_along_surface := Vector3(visual_up.y, -visual_up.x, 0.0).normalized()
	var dir_dot := velocity.dot(right_along_surface)
	# Turn round only past a margin either way, so a ship hanging still at the apex of a
	# hop does not swing back and forth.
	var facing_x := _facing_x
	if facing_x > 0.0 and dir_dot < -0.4:
		facing_x = -1.0
	elif facing_x < 0.0 and dir_dot > 0.4:
		facing_x = 1.0
	if facing_x != _facing_x:
		_facing_x = facing_x
		# The model turns round (never mirrored); the jet's sparks fly out of its tail.
		if _ship:
			_ship.set_facing(facing_x)
		if _jet_particles:
			_jet_particles.direction = Vector3(-facing_x, 0.0, 0.0)


func _update_ship_state(delta: float, grounded: bool, surfing_ink: bool) -> void:
	if _ship == null:
		return
	var mode := "cruise"
	if _held_well != null:
		mode = "vortex"
	elif is_jet_coasting():
		mode = "jet"
	elif surfing_ink:
		mode = "ramp"
	var hull_ratio := 1.0
	if _progression and _progression.get_max_hull() > 0.0:
		hull_ratio = _progression.hull / _progression.get_max_hull()
	var on_planet := grounded and not surfing_ink and active_planet != null and is_instance_valid(active_planet)
	var surface_col := ShipVisual.COL_CRUISE
	if active_planet != null and is_instance_valid(active_planet):
		surface_col = ModelLibrary.get_theme_palette(active_planet.theme).get("accent", surface_col)
	if _jet_particles:
		_jet_particles.position.y = -0.05 + _ship.hover_offset()
	_ship.update_ship(delta, {
		"grounded": grounded,
		"hover": on_planet,
		"mode": mode,
		"velocity": velocity,
		"up": current_up,
		"hull_ratio": hull_ratio,
		"heat": on_planet and active_planet.is_heavy_crimson(),
		"surface_color": surface_col,
		"world_pos": global_position,
	})


func _animate_idle(delta: float) -> void:
	if _ship:
		_ship.update_ship(delta, {"grounded": true, "mode": "idle", "up": current_up})


func _build_collider_and_visuals() -> void:
	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.48
	col.shape = sphere
	add_child(col)

	_visual_pivot = Node3D.new()
	_visual_pivot.name = "VisualPivot"
	add_child(_visual_pivot)

	_ship = ShipVisual.new()
	_ship.name = "Ship"
	_ship.ship_id = _look_ship
	_ship.color_index = _look_color
	_visual_pivot.add_child(_ship)
	_visual_root = _ship

	var glow_light := OmniLight3D.new()
	glow_light.light_color = Color(0.85, 0.94, 1.0)
	glow_light.light_energy = 0.8
	glow_light.omni_range = 6.5
	glow_light.position = Vector3(0.0, 0.4, 1.4)
	add_child(glow_light)

	# Translucent cyan Aegis Shield bubble (visible whenever Aegis Shield upgrade is charged!)
	_aegis_bubble = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.92
	sm.height = 1.84
	sm.radial_segments = 18
	sm.rings = 10
	_aegis_bubble.mesh = sm
	_aegis_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat.albedo_color = Color(0.28, 0.94, 1.0, 0.22) * 1.4
	bmat.albedo_color.a = 0.22
	# Drawn over the planet: the ship sits close to the surface, and the globe used to hide
	# half of the bubble, leaving a cut-off disc.
	bmat.no_depth_test = true
	bmat.render_priority = 3
	_aegis_bubble.material_override = bmat
	_aegis_bubble.visible = false
	add_child(_aegis_bubble)

	# Gold bubble while a shield planet protects you.
	_shield_bubble = MeshInstance3D.new()
	var ssm := SphereMesh.new()
	ssm.radius = 1.05
	ssm.height = 2.1
	ssm.radial_segments = 18
	ssm.rings = 10
	_shield_bubble.mesh = ssm
	_shield_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var smat := bmat.duplicate() as StandardMaterial3D
	var sc := PlanetEffects.color_of(PlanetEffects.Effect.SHIELD)
	smat.albedo_color = Color(sc.r * 1.3, sc.g * 1.3, sc.b * 1.3, 0.24)
	_shield_bubble.material_override = smat
	_shield_bubble.visible = false
	add_child(_shield_bubble)


func _update_aegis_visual() -> void:
	if _aegis_bubble:
		_aegis_bubble.visible = (_progression != null and _progression.has_aegis_shield() and _aegis_cooldown <= 0.0)


func _build_jetpack_trail() -> void:
	var spark_tex := GradientTexture2D.new()
	spark_tex.width = 32
	spark_tex.height = 32
	spark_tex.fill = GradientTexture2D.FILL_RADIAL
	spark_tex.fill_from = Vector2(0.5, 0.5)
	spark_tex.fill_to = Vector2(0.5, 0.0)
	var spark_grad := Gradient.new()
	spark_grad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	spark_grad.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	spark_grad.add_point(0.35, Color(1.0, 1.0, 1.0, 0.55))
	spark_tex.gradient = spark_grad

	_jet_particles = CPUParticles3D.new()
	_jet_particles.emitting = false
	_jet_particles.amount = 16
	_jet_particles.lifetime = 0.34
	_jet_particles.local_coords = false
	_jet_particles.direction = Vector3(-1.0, 0.0, 0.0)
	_jet_particles.spread = 22.0
	_jet_particles.gravity = Vector3.ZERO
	_jet_particles.initial_velocity_min = 1.2
	_jet_particles.initial_velocity_max = 2.4
	_jet_particles.scale_amount_min = 0.05
	_jet_particles.scale_amount_max = 0.11

	var quad := QuadMesh.new()
	quad.size = Vector2(0.28, 0.28)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = spark_tex
	mat.albedo_color = Color(0.38, 0.94, 1.0, 0.7) * 1.45
	mat.albedo_color.a = 0.7
	quad.material = mat
	_jet_particles.mesh = quad
	_visual_pivot.add_child(_jet_particles)
	_jet_particles.position = Vector3(-0.8, -0.05, 0.0)

	_trail_array_mesh = ArrayMesh.new()
	_trail_mesh_instance = MeshInstance3D.new()
	_trail_mesh_instance.top_level = true
	_trail_mesh_instance.mesh = _trail_array_mesh
	_trail_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var trail_mat := StandardMaterial3D.new()
	trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trail_mat.vertex_color_use_as_albedo = true
	_trail_mesh_instance.material_override = trail_mat
	add_child(_trail_mesh_instance)


func _update_starlight_trail(delta: float) -> void:
	_trail_sample_timer -= delta
	if _trail_sample_timer <= 0.0:
		_trail_sample_timer = 0.025
		var lift := _visual_pivot.global_basis.y.normalized() * _ship.hover_offset() if _ship and _visual_pivot else Vector3.ZERO
		_trail_points.append(global_position + lift)
		if _trail_points.size() > 20:
			_trail_points.pop_front()

	var count := _trail_points.size()
	if count < 2:
		return

	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var indices := PackedInt32Array()

	for i in range(count):
		var t := float(i) / float(count - 1)
		var p := _trail_points[i]
		var tang: Vector3
		if i == 0:
			tang = (_trail_points[1] - _trail_points[0]).normalized()
		else:
			tang = (_trail_points[i] - _trail_points[i - 1]).normalized()
		var norm := Vector3(-tang.y, tang.x, 0.0)
		var half_w := t * (_ship.trail_width() if _ship else 0.22)
		verts.append(p - norm * half_w)
		verts.append(p + norm * half_w)

		var base_c := _ship.trail_color() if _ship else Color(0.28, 0.96, 1.0)
		var c := base_c * (2.6 if is_jet_coasting() else 2.0)
		c.a = t * t * 0.75
		cols.append(c)
		cols.append(c)

	for i in range(count - 1):
		var i0 := i * 2
		indices.append(i0)
		indices.append(i0 + 2)
		indices.append(i0 + 1)
		indices.append(i0 + 1)
		indices.append(i0 + 2)
		indices.append(i0 + 3)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = indices

	_trail_array_mesh.clear_surfaces()
	_trail_array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
