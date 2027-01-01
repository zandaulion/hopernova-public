class_name InkManager
extends Node3D

## Single-Brush + Fuel-Powered Inter-Cluster Jet:
## - FREE Ramps & Loops inside planet clusters (zero fuel cost!):
##     * Open stroke -> Gold Matter Bridge / Ramp / Meteor Shield
##     * Closed loop -> Blue Singularity Well (orbital slingshot + meteor trap)
## - Deep Void between clusters: Gold ramps cannot solidify in empty void —
##   tap ⚡ JET to arm it (or hold it) and swipe the way you want to go: the FUEL-CONSUMING
##   Cyan Jet starts at the ship, wherever the swipe is, and rockets it across deep space
##   to another planet cluster!
## - 2-finger pinch zooms the camera (it always follows the astronaut).

signal fuel_changed(current: float, maximum: float, jet_active_or_armed: bool)
signal singularity_created(world_pos: Vector3)
## The same well, with what a rival's phone needs to make it too (see spawn_rival_well).
signal well_drawn(world_pos: Vector3, loop_r: float, life: float, radius_mult: float)
signal jet_fired(world_pos: Vector3)
signal void_ramp_blocked(world_pos: Vector3)
signal out_of_fuel(world_pos: Vector3)

@export var max_fuel: float = 100.0
@export var start_fuel: float = 0.0
## What one jet costs, however long the swipe: a jump to the next cluster.
@export var jet_cost: float = 50.0
## A match can make the jet cheaper or dearer (MatchTuning).
var jet_cost_share := 1.0
@export var max_stroke_points: int = 48
@export var max_jet_length: float = 12.0

var current_fuel: float = 0.0
var drawing_enabled: bool = false

var _universe: UniverseManager
var _progression: ProgressionManager
var _camera_rig: CameraRig
var _camera: Camera3D
var _fx_manager: Node
var _audio_manager: Node
var _astronaut: Node

var _jet_held: bool = false
var _jet_armed: bool = false
var _jet_press_time: float = 0.0
var _used_jet_while_held: bool = false
## A jet swipe is drawn from the ship: every point is the finger's, moved by this offset
## (from where the finger went down to where the ship was), so no fuel goes on a stream
## the ship never touches.
var _jet_offset := Vector3.ZERO
var _jet_was_armed := false

# Multi-touch tracking
var _touches: Dictionary = {} # int touch_index -> Vector2 screen_pos
var _active_touch_index: int = -1
var _pressed_in_void := false # this touch began outside every cluster (no ramp allowed)
var _active_stroke: InkStroke = null
var _touch_start_time: float = 0.0
var _touch_start_world: Vector3 = Vector3.ZERO
var _stroke_drawn_length: float = 0.0
var _stroke_fuel_spent: float = 0.0
var _void_toast_cooldown: float = 0.0
var _last_drag_time: float = 0.0
var _is_multi_panning: bool = false
# Called with (center, radius) when a loop closes; returns true if the loop caught something
# (a mine), in which case it is a capture and no vortex is made.
var loop_catcher: Callable
var _suppress_draw_until_released: bool = false
var _last_two_finger_mid: Vector2 = Vector2.ZERO
var _last_two_finger_dist: float = 0.0
var _gameplay_plane := Plane(Vector3.BACK, 0.0)


func initialize(universe_mgr: UniverseManager, cam_rig: CameraRig, fx_mgr: Node, audio_mgr: Node, astronaut: Node, prog: ProgressionManager = null) -> void:
	_universe = universe_mgr
	_progression = prog
	_camera_rig = cam_rig
	_camera = cam_rig.get_camera()
	_fx_manager = fx_mgr
	_audio_manager = audio_mgr
	_astronaut = astronaut
	sync_upgrade_stats()
	reset_ink()


func sync_upgrade_stats() -> void:
	if _progression == null:
		return
	max_fuel = _progression.get_max_fuel()
	jet_cost = _progression.get_jet_cost() * jet_cost_share
	current_fuel = minf(current_fuel, max_fuel)
	fuel_changed.emit(current_fuel, max_fuel, _is_jet_active())


func set_fuel_exact(amount: float) -> void:
	current_fuel = clampf(amount, 0.0, max_fuel)
	fuel_changed.emit(current_fuel, max_fuel, _is_jet_active())


func reset_ink() -> void:
	clear_all_strokes()
	current_fuel = start_fuel
	_jet_held = false
	_jet_armed = false
	_touches.clear()
	_active_touch_index = -1
	_active_stroke = null
	_is_multi_panning = false
	_suppress_draw_until_released = false
	fuel_changed.emit(current_fuel, max_fuel, false)


## Lets go of whatever the fingers were doing; a path half drawn stays as far as it got.
func drop_touches() -> void:
	if _active_stroke and is_instance_valid(_active_stroke):
		_finalize_stroke(_active_stroke)
	_active_stroke = null
	_stroke_fuel_spent = 0.0
	_touches.clear()
	_active_touch_index = -1
	_is_multi_panning = false
	_suppress_draw_until_released = false


func clear_all_strokes() -> void:
	if _active_stroke and is_instance_valid(_active_stroke):
		_active_stroke.queue_free()
	_active_stroke = null
	_active_touch_index = -1
	for child in get_children():
		if child is InkStroke or child is SingularityWell:
			child.queue_free()


func shift_for_wrap(shift: Vector3) -> void:
	for child in get_children():
		if child is Node3D:
			(child as Node3D).position += shift


func set_jet_button_held(held: bool) -> void:
	var now := GameClock.sec()
	if held:
		_jet_held = true
		_jet_press_time = now
		_used_jet_while_held = false
	else:
		var press_dur := now - _jet_press_time
		_jet_held = false
		if not _used_jet_while_held and press_dur < 0.28:
			if current_fuel >= jet_cost:
				_jet_armed = not _jet_armed
			else:
				_jet_armed = false
				out_of_fuel.emit(Vector3.ZERO)
	fuel_changed.emit(current_fuel, max_fuel, _is_jet_active())


func add_fuel(amount: float) -> void:
	current_fuel = clampf(current_fuel + amount, 0.0, max_fuel)
	fuel_changed.emit(current_fuel, max_fuel, _is_jet_active())


func get_active_slipstreams() -> Array[InkStroke]:
	var streams: Array[InkStroke] = []
	for child in get_children():
		if child is InkStroke:
			var s := child as InkStroke
			if s.is_slipstream_active():
				streams.append(s)
	return streams


## Gold strokes the ship can ride, newest first (the one being drawn wins a tie).
func get_active_channels() -> Array[InkStroke]:
	var out: Array[InkStroke] = []
	for child in get_children():
		if child is InkStroke:
			var s := child as InkStroke
			if s.is_channel_live():
				out.push_front(s)
	return out


## A rival's well (in a match): it pulls your ship like your own.
func spawn_rival_well(center: Vector3, loop_r: float, life: float, radius_mult: float, col: Color) -> void:
	var well := SingularityWell.new()
	well.setup(center, loop_r, _fx_manager, null, life, radius_mult)
	add_child(well)
	if _audio_manager and _audio_manager.has_method("play_sfx"):
		_audio_manager.play_sfx("well", -2.0, 0.94, center) # from its own side of the screen
	well.make_rival(col)


## Your own wells only: rivals' ones catch no meteors and wake no beacons for you.
func get_own_singularities() -> Array[SingularityWell]:
	var own: Array[SingularityWell] = []
	for w in get_active_singularities():
		if not w.rival:
			own.append(w)
	return own


func get_active_singularities() -> Array[SingularityWell]:
	var wells: Array[SingularityWell] = []
	for child in get_children():
		if child is SingularityWell:
			var w := child as SingularityWell
			if w.is_active_well():
				wells.append(w)
	return wells


func is_jet_armed() -> bool:
	return _is_jet_active()


func _is_jet_active() -> bool:
	return current_fuel >= jet_cost and (_jet_held or _jet_armed or Input.is_key_pressed(KEY_SHIFT))


func _process(delta: float) -> void:
	if _camera_rig:
		InkStroke.view_scale = _camera_rig.get_zoom_scale()
	_void_toast_cooldown = maxf(0.0, _void_toast_cooldown - delta)


func _unhandled_input(event: InputEvent) -> void:
	if not drawing_enabled or _camera == null:
		return

	if event is InputEventKey and not event.echo:
		var key_ev := event as InputEventKey
		if key_ev.keycode == KEY_SHIFT:
			fuel_changed.emit(current_fuel, max_fuel, _is_jet_active())
		elif key_ev.pressed:
			if key_ev.keycode == KEY_2:
				if current_fuel >= jet_cost:
					_jet_armed = not _jet_armed
					fuel_changed.emit(current_fuel, max_fuel, _is_jet_active())
				else:
					out_of_fuel.emit(Vector3.ZERO)
			elif key_ev.keycode == KEY_SPACE:
				if _astronaut and _astronaut.has_method("try_jetpack_hop"):
					_astronaut.try_jetpack_hop()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if current_fuel >= jet_cost:
				_jet_armed = not _jet_armed
				fuel_changed.emit(current_fuel, max_fuel, _is_jet_active())
			return

	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_touches[touch.index] = touch.position
			if _touches.size() >= 2:
				_begin_two_finger_pan()
			elif not _suppress_draw_until_released:
				_handle_single_touch_down(touch.index, touch.position)
		else:
			_touches.erase(touch.index)
			if _is_multi_panning:
				if _touches.size() < 2:
					_is_multi_panning = false
				if _touches.is_empty():
					_suppress_draw_until_released = false
					_active_touch_index = -1
			elif touch.index == _active_touch_index:
				_handle_single_touch_up(touch.position)
			if _touches.is_empty():
				_suppress_draw_until_released = false

	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_touches[drag.index] = drag.position
		var now := GameClock.sec()
		var dt := clampf(now - _last_drag_time, 0.008, 0.05)
		_last_drag_time = now

		if _touches.size() >= 2:
			if not _is_multi_panning:
				_begin_two_finger_pan()
			else:
				_update_two_finger_pan(dt)
		elif not _suppress_draw_until_released and drag.index == _active_touch_index:
			_extend_stroke(drag.position)


func _begin_two_finger_pan() -> void:
	_is_multi_panning = true
	_suppress_draw_until_released = true
	if _active_stroke and is_instance_valid(_active_stroke):
		if _stroke_drawn_length < 1.2:
			_active_stroke.queue_free()
			if _stroke_fuel_spent > 0.0:
				add_fuel(_stroke_fuel_spent)
		else:
			_finalize_stroke(_active_stroke)
	_active_stroke = null
	_stroke_fuel_spent = 0.0
	_active_touch_index = -1

	var pair := _get_first_two_touches()
	if pair.size() == 2:
		_last_two_finger_mid = (pair[0] + pair[1]) * 0.5
		_last_two_finger_dist = pair[0].distance_to(pair[1])
		_last_drag_time = GameClock.sec()


func _update_two_finger_pan(_dt: float) -> void:
	if _camera_rig == null:
		return
	var pair := _get_first_two_touches()
	if pair.size() < 2:
		return
	var mid := (pair[0] + pair[1]) * 0.5
	var dist := pair[0].distance_to(pair[1])

	if _last_two_finger_dist > 24.0 and dist > 24.0:
		var ratio := dist / _last_two_finger_dist
		if absf(ratio - 1.0) > 0.003:
			_camera_rig.apply_pinch_zoom(ratio)

	_last_two_finger_mid = mid
	_last_two_finger_dist = dist


func _get_first_two_touches() -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for k in _touches.keys():
		pts.append(_touches[k] as Vector2)
		if pts.size() == 2:
			break
	return pts


func _handle_single_touch_down(touch_index: int, screen_pos: Vector2) -> void:
	if _active_touch_index != -1:
		return
	_pressed_in_void = false
	_active_touch_index = touch_index
	_touch_start_time = GameClock.sec()
	_last_drag_time = _touch_start_time
	_stroke_drawn_length = 0.0
	_stroke_fuel_spent = 0.0

	var hit: Variant = _screen_to_world_xy(screen_pos)
	if hit == null:
		return
	var world_pos := hit as Vector3
	_touch_start_world = world_pos

	# Check if user wants to fire the fuel-consuming Cyan Jet
	var jet_requested := _jet_held or _jet_armed or Input.is_key_pressed(KEY_SHIFT)
	if jet_requested:
		if current_fuel < jet_cost:
			_jet_armed = false
			fuel_changed.emit(current_fuel, max_fuel, false)
			out_of_fuel.emit(world_pos)
			return
		_jet_was_armed = _jet_armed
		_jet_armed = false
		if _jet_held:
			_used_jet_while_held = true
		fuel_changed.emit(current_fuel, max_fuel, _is_jet_active())

		_jet_offset = Vector3.ZERO
		if _astronaut is Node3D:
			var ship := (_astronaut as Node3D).global_position
			_jet_offset = Vector3(ship.x - world_pos.x, ship.y - world_pos.y, 0.0)
		var stream := InkStroke.new()
		stream.setup(InkStroke.InkType.REPULSOR, _fx_manager, _audio_manager)
		add_child(stream)
		stream.add_point(world_pos + _jet_offset)
		_active_stroke = stream
		return

	# FREE Gold Matter Ramp / Blue Loop — only allowed inside a planet cluster's halo!
	# A press out there may just be a tap to hop (zoomed out, most of the screen is void),
	# so the warning waits until the finger actually drags.
	if _universe and not _universe.is_in_cluster_ramp_zone(world_pos):
		_pressed_in_void = true
		return

	var stroke := InkStroke.new()
	var ramp_life := _progression.get_ramp_lifetime() if _progression else 3.0
	stroke.setup(InkStroke.InkType.MATTER, _fx_manager, _audio_manager, ramp_life)
	stroke.aimed = _astronaut != null and _astronaut.has_method("is_aim_start") and _astronaut.is_aim_start(world_pos)
	add_child(stroke)
	stroke.add_point(world_pos)
	_active_stroke = stroke


func _handle_single_touch_up(screen_pos: Vector2) -> void:
	var elapsed := GameClock.sec() - _touch_start_time
	var hit: Variant = _screen_to_world_xy(screen_pos)
	var drag_dist := 0.0
	if hit != null:
		drag_dist = (hit as Vector3).distance_to(_touch_start_world)

	# Tap limits are in world metres at the default zoom; zoomed out, one finger-width covers
	# more of the world, so they grow with the zoom. A still press up to 0.45 s is a tap too.
	var zs := _camera_rig.get_zoom_scale() if _camera_rig else 1.0
	var is_quick_tap := elapsed < 0.45 and _stroke_drawn_length < 0.55 * zs and drag_dist < 0.65 * zs

	if _active_stroke and is_instance_valid(_active_stroke):
		if is_quick_tap:
			# A tap is a hop, not a jet: an armed jet stays armed for the swipe.
			if _active_stroke.ink_type == InkStroke.InkType.REPULSOR and _jet_was_armed:
				_jet_armed = true
			_active_stroke.queue_free()
			if _stroke_fuel_spent > 0.0:
				add_fuel(_stroke_fuel_spent)
			else:
				fuel_changed.emit(current_fuel, max_fuel, _is_jet_active())
		else:
			_finalize_stroke(_active_stroke)

	_active_stroke = null
	_stroke_fuel_spent = 0.0
	_active_touch_index = -1
	_jet_was_armed = false

	if is_quick_tap and _astronaut and _astronaut.has_method("try_jetpack_hop"):
		_astronaut.try_jetpack_hop()


func _finalize_stroke(stroke: InkStroke) -> void:
	if not is_instance_valid(stroke):
		return
	if stroke.ink_type == InkStroke.InkType.MATTER:
		var loop_info := stroke.detect_closed_loop()
		if bool(loop_info.get("is_loop", false)):
			var center := loop_info["center"] as Vector3
			var radius := float(loop_info["radius"])
			stroke.queue_free()
			if loop_catcher.is_valid() and bool(loop_catcher.call(center, radius)):
				return
			var well := SingularityWell.new()
			var w_life := _progression.get_singularity_lifetime() if _progression else 3.4
			var w_rmult := _progression.get_singularity_radius_mult() if _progression else 1.0
			well.setup(center, radius, _fx_manager, _audio_manager, w_life, w_rmult)
			add_child(well)
			singularity_created.emit(center)
			well_drawn.emit(center, radius, w_life, w_rmult)
			return
	elif stroke.ink_type == InkStroke.InkType.REPULSOR:
		jet_fired.emit(_touch_start_world + _jet_offset)
	stroke.finish_stroke()


## A drag that started outside every cluster: tell the player ramps need a cluster (once).
func _warn_void_drag(screen_pos: Vector2) -> void:
	var hit: Variant = _screen_to_world_xy(screen_pos)
	if hit == null:
		return
	var zs := _camera_rig.get_zoom_scale() if _camera_rig else 1.0
	if (hit as Vector3).distance_to(_touch_start_world) < 0.65 * zs:
		return
	_pressed_in_void = false
	if _void_toast_cooldown <= 0.0:
		_void_toast_cooldown = 1.1
		void_ramp_blocked.emit(_touch_start_world)
		if _fx_manager and _fx_manager.has_method("spawn_stardust_burst"):
			_fx_manager.spawn_stardust_burst(_touch_start_world, Color(0.55, 0.65, 0.95), 8, 3.0)


func _screen_to_world_xy(screen_pos: Vector2) -> Variant:
	var ray_origin := _camera.project_ray_origin(screen_pos)
	var ray_dir := _camera.project_ray_normal(screen_pos)
	return _gameplay_plane.intersects_ray(ray_origin, ray_dir)


func _extend_stroke(screen_pos: Vector2) -> void:
	if _pressed_in_void:
		_warn_void_drag(screen_pos)
		return
	if _active_stroke == null or not is_instance_valid(_active_stroke):
		return
	var hit: Variant = _screen_to_world_xy(screen_pos)
	if hit == null:
		return
	var world_pos := hit as Vector3

	var is_jet := _active_stroke.ink_type == InkStroke.InkType.REPULSOR
	if _active_stroke.get_point_count() >= max_stroke_points or (is_jet and _stroke_drawn_length >= max_jet_length):
		_finalize_stroke(_active_stroke)
		_active_stroke = null
		return

	# Prevent free Gold Ramps from stretching out across the Deep Void between clusters
	if not is_jet and _universe and not _universe.is_in_cluster_ramp_zone(world_pos):
		_finalize_stroke(_active_stroke)
		_active_stroke = null
		if _void_toast_cooldown <= 0.0:
			_void_toast_cooldown = 1.1
			void_ramp_blocked.emit(world_pos)
		return

	if is_jet:
		world_pos += _jet_offset
	var added_len := _active_stroke.add_point(world_pos)
	if added_len > 0.0:
		_stroke_drawn_length += added_len
		if is_jet and _stroke_fuel_spent <= 0.0: # paid whole as it starts; a mere tap gets it back
			_stroke_fuel_spent = jet_cost
			current_fuel = maxf(0.0, current_fuel - jet_cost)
			fuel_changed.emit(current_fuel, max_fuel, _is_jet_active())

		if _audio_manager and _audio_manager.has_method("sing_ink"):
			# A quicker stroke sings a little higher, the jet stream higher still.
			_audio_manager.sing_ink((1.26 if is_jet else 0.94) + clampf(added_len * 0.12, 0.0, 0.18))
