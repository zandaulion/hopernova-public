class_name CameraRig
extends Node3D

## Comfort-Tuned 2D-in-3D Universe Camera Rig:
## - Always follows the astronaut. Pinch (or the mouse wheel) only changes how far out it
##   sits, from close-up to a wide view of several clusters; the zoom you pick is kept.
## - Deadzone window + Planet-Anchor stabilization: when the astronaut loops a planetoid,
##   the camera stays calm and steady (no circular motion or horizon roll). The deadzone
##   scales with the zoom so the framing feels the same at every distance.
## - Widens a little more on its own during fast Jet flight across the Deep Void.
## - Shifts in lockstep on toroidal universe edge wrap with zero visual jump.

signal zoomed_out_changed(is_far: bool)

@export var base_distance_z: float = 18.6
@export var min_zoom_z: float = 11.5
@export var max_zoom_z: float = 95.0
@export var far_toggle_z: float = 58.0 # where the ZOOM button takes you
@export var deadzone_half_x: float = 4.4
@export var deadzone_half_y: float = 2.6
@export var follow_smooth_speed: float = 4.6

const FAR_THRESHOLD_Z := 30.0
## The view is framed for 16:9: a vertical FOV of 52 deg. A squarer screen (a tablet, 4:3)
## keeps the 16:9 width instead and gains height, rather than losing a third of the sides.
const BASE_FOV_V := 52.0
const BASE_ASPECT := 16.0 / 9.0

var _target: AstronautController
var _camera: Camera3D
var _shake_trauma: float = 0.0
var _time: float = 0.0

var _focus_pos: Vector2 = Vector2.ZERO
var _smooth_lead: Vector2 = Vector2.ZERO
var _zoom_z: float = 18.6
var _user_zoom_z: float = 18.6
var _speed_widen: float = 0.0
var _was_far: bool = false
## Held: something else says where the camera looks and from how far (the hull break).
var _held := false
var _held_at := Vector2.ZERO
var _held_z := 18.6


func _ready() -> void:
	_camera = get_node_or_null("Camera3D") as Camera3D
	if _camera == null:
		_camera = Camera3D.new()
		_camera.name = "Camera3D"
		_camera.fov = 52.0
		add_child(_camera)
	_camera.far = 300.0
	_camera.current = true
	get_viewport().size_changed.connect(_fit_aspect)
	_fit_aspect()
	_user_zoom_z = base_distance_z
	_zoom_z = base_distance_z


func _fit_aspect() -> void:
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	if aspect < BASE_ASPECT - 0.01:
		_camera.keep_aspect = Camera3D.KEEP_WIDTH
		_camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(BASE_FOV_V) * 0.5) * BASE_ASPECT))
	else:
		_camera.keep_aspect = Camera3D.KEEP_HEIGHT
		_camera.fov = BASE_FOV_V


## The camera's vertical field of view in degrees, whichever way it keeps its aspect.
func vertical_fov() -> float:
	if _camera.keep_aspect == Camera3D.KEEP_HEIGHT:
		return _camera.fov
	var vp := get_viewport().get_visible_rect().size
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(_camera.fov) * 0.5) * vp.y / maxf(vp.x, 1.0)))


## Pixels a metre takes on the screen, seen from this height.
func px_per_m(z: float) -> float:
	return get_viewport().get_visible_rect().size.y / (2.0 * z * tan(deg_to_rad(vertical_fov()) * 0.5))


func get_camera() -> Camera3D:
	if _camera == null:
		_camera = get_node_or_null("Camera3D") as Camera3D
	return _camera


func get_zoom_scale() -> float:
	return _zoom_z / base_distance_z


func set_target(astronaut: AstronautController) -> void:
	_target = astronaut
	snap_to_target()


func snap_to_target() -> void:
	if _target == null:
		return
	_smooth_lead = Vector2.ZERO
	_speed_widen = 0.0
	_zoom_z = _user_zoom_z

	var anchor := Vector2(_target.global_position.x, _target.global_position.y)
	if _target.active_planet and is_instance_valid(_target.active_planet):
		var pc := Vector2(_target.active_planet.global_position.x, _target.active_planet.global_position.y)
		anchor = pc.lerp(anchor, 0.3)

	_focus_pos = anchor
	global_position = Vector3(anchor.x, anchor.y, _zoom_z)
	_shake_trauma = 0.0
	if _camera:
		_camera.position = Vector3.ZERO
		_camera.rotation = Vector3(deg_to_rad(-1.2), 0.0, 0.0)
	_emit_zoom_state(true)


## Call it every frame; release() gives the camera back to the ship, from where it is.
func hold(at: Vector2, z: float) -> void:
	_held = true
	_held_at = at
	_held_z = z


func release() -> void:
	_held = false


func get_focus() -> Vector2:
	return _focus_pos


func shift_for_wrap(shift: Vector3) -> void:
	global_position += shift
	_held_at += Vector2(shift.x, shift.y)
	_focus_pos += Vector2(shift.x, shift.y)


func apply_pinch_zoom(scale_ratio: float) -> void:
	if scale_ratio <= 0.01:
		return
	_user_zoom_z = clampf(_user_zoom_z / scale_ratio, min_zoom_z, max_zoom_z)
	_emit_zoom_state()


## The zoom the player chose (camera height), kept in the save between sessions.
func get_user_zoom() -> float:
	return _user_zoom_z


func set_user_zoom(z: float) -> void:
	_user_zoom_z = clampf(z, min_zoom_z, max_zoom_z)
	_zoom_z = _user_zoom_z
	_emit_zoom_state(true)


func is_far() -> bool:
	return _was_far


func toggle_zoom() -> void:
	_user_zoom_z = base_distance_z if _user_zoom_z >= FAR_THRESHOLD_Z else far_toggle_z
	_emit_zoom_state()


func _emit_zoom_state(force: bool = false) -> void:
	var far := _user_zoom_z >= FAR_THRESHOLD_Z
	if force or far != _was_far:
		_was_far = far
		zoomed_out_changed.emit(far)


func add_shake(amount: float) -> void:
	_shake_trauma = minf(1.0, _shake_trauma + amount)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			apply_pinch_zoom(1.1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			apply_pinch_zoom(0.91)
	elif event is InputEventKey and event.pressed and not event.echo:
		var key_ev := event as InputEventKey
		if key_ev.keycode == KEY_C or key_ev.keycode == KEY_Z:
			toggle_zoom()
		elif key_ev.keycode == KEY_EQUAL or key_ev.keycode == KEY_KP_ADD:
			apply_pinch_zoom(1.25)
		elif key_ev.keycode == KEY_MINUS or key_ev.keycode == KEY_KP_SUBTRACT:
			apply_pinch_zoom(0.8)


func _process(delta: float) -> void:
	_time += delta
	if _target == null or not is_instance_valid(_target):
		return

	if _held:
		_focus_pos = _held_at
		_zoom_z = _held_z
		_smooth_lead = Vector2.ZERO
		_speed_widen = 0.0
		global_position = Vector3(_focus_pos.x, _focus_pos.y, _zoom_z)
	else:
		_update_comfort_follow(delta)
	_target.set_view_scale(get_zoom_scale())

	# Impact shake only: no continuous horizon roll, so orbiting planets never feels dizzying
	var shake_offset := Vector3.ZERO
	var shake_roll := 0.0
	if _shake_trauma > 0.0:
		var shake := _shake_trauma * _shake_trauma
		shake_offset = Vector3(
			sin(_time * 58.0) * 0.34 * shake,
			cos(_time * 67.0) * 0.34 * shake,
			0.0
		)
		shake_roll = sin(_time * 49.0) * 0.018 * shake
		_shake_trauma = maxf(0.0, _shake_trauma - delta * 2.8)

	if _camera:
		_camera.position = shake_offset
		_camera.rotation = Vector3(deg_to_rad(-1.2), 0.0, shake_roll)


func _update_comfort_follow(delta: float) -> void:
	# Where the ship is drawn this frame (between physics steps), so the camera glides with it.
	var drawn := _target.get_global_transform_interpolated().origin
	var astro_pos := Vector2(drawn.x, drawn.y)
	var vel := Vector2(_target.velocity.x, _target.velocity.y)
	var speed := vel.length()
	var jet_coasting := _target.is_jet_coasting()
	var has_planet := _target.active_planet != null and is_instance_valid(_target.active_planet)

	# 1. Decide desired reference point:
	#    - While orbiting a planetoid (not Jet-blasting away): anchor softly to the PLANET CENTER
	#      so looping 360° around a planetoid keeps the frame rock-steady (zero dizziness!).
	#    - In open space / Jet flight: track the astronaut directly with gentle directional lead
	#      so you never lose them and can clearly see approaching planet clusters.
	var track_point := astro_pos
	var desired_lead := Vector2.ZERO

	if has_planet and not jet_coasting:
		var planet_c := Vector2(_target.active_planet.global_position.x, _target.active_planet.global_position.y)
		# Weight heavily toward planet center so looping stays calm; shift gently if astronaut leaves surface
		var dist_from_center := astro_pos.distance_to(planet_c)
		var surf_ratio := clampf((dist_from_center - _target.active_planet.radius) / 5.5, 0.0, 1.0)
		track_point = planet_c.lerp(astro_pos, lerpf(0.18, 0.72, surf_ratio))
	else:
		# Outer space / Jet flight: gentle velocity lead ahead of flight path
		if speed > 6.0:
			var lead_mag := clampf((speed - 6.0) * 0.24, 0.0, 4.2)
			desired_lead = vel.normalized() * lead_mag

	_smooth_lead = _smooth_lead.lerp(desired_lead, clampf(delta * 2.6, 0.0, 1.0))
	var desired_point := track_point + _smooth_lead

	# 2. Apply Comfort Deadzone Window:
	#    Camera only nudges when the desired point moves outside the calm inner deadzone box,
	#    or when flying fast in outer space.
	# Deadzone and margins grow with the zoom, so framing feels the same at every distance.
	var zf := _zoom_z / base_distance_z
	var dz_x := deadzone_half_x * zf * (0.45 if jet_coasting else 1.0)
	var dz_y := deadzone_half_y * zf * (0.45 if jet_coasting else 1.0)

	var target_focus := _focus_pos
	var dx := desired_point.x - _focus_pos.x
	var dy := desired_point.y - _focus_pos.y

	if absf(dx) > dz_x:
		target_focus.x = desired_point.x - signf(dx) * dz_x
	if absf(dy) > dz_y:
		target_focus.y = desired_point.y - signf(dy) * dz_y

	# Also guarantee the actual astronaut NEVER drifts past a safe outer framing margin!
	var safe_x := (deadzone_half_x + 2.6) * zf
	var safe_y := (deadzone_half_y + 1.8) * zf
	var adx := astro_pos.x - target_focus.x
	var ady := astro_pos.y - target_focus.y
	if absf(adx) > safe_x:
		target_focus.x = astro_pos.x - signf(adx) * safe_x
	if absf(ady) > safe_y:
		target_focus.y = astro_pos.y - signf(ady) * safe_y

	var rate := follow_smooth_speed * (1.75 if jet_coasting else 1.0)
	_focus_pos = _focus_pos.lerp(target_focus, clampf(delta * rate, 0.0, 1.0))

	# 3. Dynamic zoom: calm view in clusters, slightly wider overview during fast Jet outer-space flight
	var speed_ratio := clampf((speed - 11.0) / 14.0, 0.0, 1.0) if (jet_coasting or not has_planet) else 0.0
	_speed_widen = lerpf(_speed_widen, speed_ratio * 0.26, clampf(delta * 2.8, 0.0, 1.0))
	var target_z := _user_zoom_z * (1.0 + _speed_widen)
	_zoom_z = lerpf(_zoom_z, target_z, clampf(delta * 10.0, 0.0, 1.0))

	global_position = Vector3(_focus_pos.x, _focus_pos.y, _zoom_z)

