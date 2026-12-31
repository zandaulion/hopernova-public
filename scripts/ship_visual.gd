extends Node3D
class_name ShipVisual
## The player's ship: the model plus everything it does to show what is happening to it.
## The controller sends one state snapshot per frame (update_ship) and a few one-off
## events (on_hop, on_hit). Nothing here touches gameplay.

const COL_CRUISE := Color(0.35, 0.92, 1.0)
const COL_RAMP := Color(1.0, 0.8, 0.35)
const COL_VORTEX := Color(0.28, 0.54, 1.0)
const COL_JET := Color(0.88, 0.97, 1.0)
const COL_HEAT := Color(1.0, 0.42, 0.12)
const COL_ALARM := Color(1.0, 0.18, 0.12)
const CAMERA_TILT := 0.42 # roll the ship toward the camera so its top and wings show
const HOVER_Y := 0.06 # the collider sphere touches the ground; the ship floats just above it
const SHIP_SCALE := 1.33 # drawn larger than the collider so it reads at the default zoom
## On a planet the ship hovers: its hull floats this far above the ground, bobbing.
const HOVER_LIFT := 0.38
## The collider's lowest point, in the ship's frame: a hull reaching below it is lifted.
const GROUND_Y := -0.48 - HOVER_Y

var fx: Node = null
var is_meshy: bool = false
## Which ship and which Factions colour index to show; set before it enters the tree, or
## change later with set_look(). A colour of -1 leaves the model untinted.
var ship_id: String = ShipCatalog.DEFAULT
var color_index: int = -1

var _tilt: Node3D # pitch, squash and stretch
var _roll: Node3D # banking and vortex barrel rolls
var _model: Node3D
var _flame_root: Node3D
var _flame_outer_mat: StandardMaterial3D
var _flame_core_mat: StandardMaterial3D
var _engine_light: OmniLight3D
var _alarm: MeshInstance3D
var _alarm_light: OmniLight3D
var _dust: CPUParticles3D
var _sparks: CPUParticles3D
var _smoke: CPUParticles3D
var _overlay_mat: StandardMaterial3D

var _t: float = 0.0
var _mode: String = "idle"
var _color: Color = COL_CRUISE
var _flame_len: float = 0.3
var _boost: float = 0.0 # hop flare, decays
var _flash: float = 0.0 # hit flash, decays
var _heat: float = 0.0
var _squash: float = 0.0
var _hover: float = 0.0
var _stretch: float = 0.0
var _pitch: float = 0.0
var _spin: float = 0.0
## Facing: the parent calls set_facing(); the model is yawed about its own up axis, 0 for
## facing right and -PI for facing left, swinging between the two in TURN_TIME with the nose
## passing the camera. The ship is never mirrored: a negative scale turned double-sided
## hulls (the shuttle) black on phones, whose GPUs then light the back of every face.
var _turn: float = 0.0
var _turn_from: float = 0.0
var _turn_to: float = 0.0
var _turn_t: float = 1.0
var _face: float = 1.0
const TURN_TIME := 0.32
var _was_grounded: bool = true
var _air_time: float = 0.0


func _ready() -> void:
	position.y = HOVER_Y
	_tilt = Node3D.new()
	_tilt.name = "Tilt"
	add_child(_tilt)
	_roll = Node3D.new()
	_roll.name = "Roll"
	_roll.rotation.x = CAMERA_TILT
	_roll.scale = Vector3.ONE * SHIP_SCALE
	_tilt.add_child(_roll)

	var nozzle := _build_model()
	_build_flame(nozzle)
	_build_alarm()
	_build_overlay()
	_dust = _make_particles(18, 0.45, Vector3(-1.0, 0.7, 0.0), 30.0, 1.5, 3.2, 0.06, 0.13, true)
	_dust.position = Vector3(-0.1, -0.42, 0.0)
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(0.35, 0.04, 0.2)
	add_child(_dust)
	_sparks = _make_particles(26, 0.32, Vector3(-1.0, 0.5, 0.0), 45.0, 3.0, 6.5, 0.03, 0.07, true)
	_sparks.position = Vector3(0.0, -0.3, 0.0)
	_sparks.gravity = Vector3(0.0, -6.0, 0.0)
	_sparks.color = COL_RAMP * 1.6
	add_child(_sparks)
	_smoke = _make_particles(14, 1.0, Vector3(-1.0, 0.4, 0.0), 20.0, 0.6, 1.4, 0.12, 0.26, false)
	_smoke.position = Vector3(-0.2, 0.1, 0.0)
	_smoke.color = Color(0.25, 0.24, 0.27, 0.55)
	var smoke_curve := Curve.new()
	smoke_curve.add_point(Vector2(0.0, 0.5))
	smoke_curve.add_point(Vector2(1.0, 1.6))
	_smoke.scale_amount_curve = smoke_curve
	add_child(_smoke)


func _build_model() -> Vector3:
	var built := ModelLibrary.create_ship_visual(ship_id)
	_model = built["root"]
	is_meshy = built["is_meshy"]
	if color_index >= 0 and color_index < Factions.COLORS.size():
		ModelLibrary.tint_model(_model, Factions.COLORS[color_index])
	_roll.add_child(_model)
	# Tall hulls (pod, lantern, ring wing) would sink into the planet at this size.
	var lift := maxf(0.0, (GROUND_Y + 0.04) / SHIP_SCALE - float(built.get("bottom", 0.0)))
	_model.position.y += lift
	return (built["nozzle"] as Vector3) + Vector3(0.0, lift, 0.0)


## Swaps the model (and its tint) in place; the flame moves to the new tail.
func set_look(new_ship: String, new_color: int) -> void:
	if new_ship == ship_id and new_color == color_index and _model != null:
		return
	ship_id = new_ship
	color_index = new_color
	if _roll == null:
		return # not built yet: _ready uses the new values
	if _model:
		_model.queue_free()
		_roll.remove_child(_model)
	var nozzle := _build_model()
	_flame_root.position = nozzle
	_engine_light.position = nozzle + Vector3(-0.3, 0.0, 0.3)
	_apply_overlay(_model)


## One snapshot per frame. Keys: grounded, hover (on a planet: float above it; defaults to
## grounded), mode ("idle", "cruise", "ramp", "vortex", "jet"), velocity, up, hull_ratio,
## heat, surface_color, world_pos.
func update_ship(delta: float, s: Dictionary) -> void:
	_t += delta
	var grounded: bool = s.get("grounded", true)
	var vel: Vector3 = s.get("velocity", Vector3.ZERO)
	var up: Vector3 = s.get("up", Vector3.UP)
	var speed := vel.length()
	var hull_ratio: float = s.get("hull_ratio", 1.0)
	var surface_col: Color = s.get("surface_color", COL_CRUISE)
	_mode = s.get("mode", "cruise")

	var target_col := COL_CRUISE
	match _mode:
		"ramp": target_col = COL_RAMP
		"vortex": target_col = COL_VORTEX
		"jet": target_col = COL_JET
	_color = _color.lerp(target_col, clampf(delta * 8.0, 0.0, 1.0))

	# Landing: squash, and a ring of dust in the planet's colour.
	if grounded and not _was_grounded and _air_time > 0.3 and _mode != "idle":
		_squash = 1.0
		var p: Vector3 = s.get("world_pos", global_position)
		if fx and fx.has_method("spawn_shockwave"):
			fx.spawn_shockwave(p - up * 0.45, surface_col, 1.5, 0.3)
		if fx and fx.has_method("spawn_stardust_burst"):
			fx.spawn_stardust_burst(p - up * 0.4, surface_col, 10, 3.0)
	_air_time = 0.0 if grounded else _air_time + delta
	_was_grounded = grounded

	_boost = maxf(0.0, _boost - delta * 2.6)
	_flash = maxf(0.0, _flash - delta * 3.5)
	_squash = maxf(0.0, _squash - delta * 4.5)
	var jetting := 1.0 if _mode == "jet" else 0.0
	_stretch = lerpf(_stretch, maxf(jetting, _boost * 0.6), clampf(delta * 6.0, 0.0, 1.0))
	_heat = lerpf(_heat, 1.0 if bool(s.get("heat", false)) else 0.0, clampf(delta * 2.0, 0.0, 1.0))

	# Pitch: on the ground the ship sits level with the surface; in the air the nose
	# follows the flight path (worked out in the pivot's frame, which is already flipped).
	var target_pitch := 0.0
	var parent3d := get_parent() as Node3D
	if not grounded and speed > 1.5 and parent3d:
		var lv := parent3d.global_transform.basis.inverse() * vel
		target_pitch = clampf(atan2(lv.y, absf(lv.x) + 0.6), -1.0, 1.0)
	target_pitch += _boost * 0.25
	_pitch = lerpf(_pitch, target_pitch, clampf(delta * 7.0, 0.0, 1.0))
	if _turn_t < 1.0:
		_turn_t = minf(1.0, _turn_t + delta / TURN_TIME)
		_turn = lerpf(_turn_from, _turn_to, smoothstep(0.0, 1.0, _turn_t))
	# Halfway round the pitch and the camera tilt pass through 0 and come out reversed, so the
	# first frame of the turn looks exactly like the last frame before it.
	var tc := cos(_turn)
	_tilt.rotation.z = _pitch * tc

	# Vortex: barrel rolls while held; otherwise settle back upright with a gentle sway.
	if _mode == "vortex":
		_spin += delta * 11.0
	else:
		_spin = lerp_angle(_spin, 0.0, clampf(delta * 5.0, 0.0, 1.0))
	_roll.rotation = Vector3(CAMERA_TILT * tc + _spin + sin(_t * 2.1) * 0.07, _turn, 0.0)

	var sq := _squash * _squash
	_tilt.scale = Vector3(
		(1.0 + 0.22 * sq) * (1.0 + 0.22 * _stretch),
		(1.0 - 0.3 * sq) * (1.0 - 0.12 * _stretch),
		1.0 + 0.12 * sq)
	var hovering: bool = s.get("hover", grounded)
	_hover = lerpf(_hover, HOVER_LIFT if hovering else 0.0, clampf(delta * 5.0, 0.0, 1.0))
	var bob := 0.035 + 0.035 * (_hover / HOVER_LIFT)
	_tilt.position.y = _hover + sin(_t * 3.1) * bob - 0.08 * sq

	_update_flame(delta, speed)
	_update_overlay()
	_update_alarm(hull_ratio)

	_dust.emitting = grounded and speed > 2.5 and _mode != "idle" and _mode != "ramp"
	if _dust.emitting:
		_dust.color = surface_col.lerp(Color.WHITE, 0.25)
	_sparks.emitting = _mode == "ramp"
	_smoke.emitting = hull_ratio < 0.3 and _mode != "idle"


## Face right (face > 0) or left. Swings round over TURN_TIME, from wherever the model is
## (a turn started mid-turn carries on from there); instant snaps straight to it.
func set_facing(face: float, instant: bool = false) -> void:
	var f := 1.0 if face >= 0.0 else -1.0
	if f == _face and not instant:
		return
	_face = f
	_turn_to = 0.0 if f > 0.0 else -PI
	if instant:
		_turn = _turn_to
		_turn_t = 1.0
		return
	_turn_from = _turn
	_turn_t = 0.0


func facing() -> float:
	return _face


func is_turning() -> bool:
	return _turn_t < 1.0


## How far the hull floats above where it would sit, in the parent's frame: the trail and
## the jet sparks start from the ship, not from the collider under it.
func hover_offset() -> float:
	return _hover * scale.y


## The engine kicks: hops, bounces and vortex flings. strength 1 is an ordinary hop.
## Zoomed out, the ship is drawn larger (1.8x at about 3x zoom) so it stays easy to follow.
## Only the picture grows; the collider does not. It rises a little so it does not sink in.
func set_view_scale(view_scale: float) -> void:
	var boost := clampf(1.0 + (view_scale - 1.0) * 0.4, 1.0, 1.8)
	scale = Vector3.ONE * boost
	position.y = HOVER_Y + (boost - 1.0) * 0.3


func on_hop(strength: float = 1.0) -> void:
	_boost = clampf(strength, 0.0, 1.6)


func on_hit() -> void:
	_flash = 1.0


func trail_color() -> Color:
	return _color


func trail_width() -> float:
	return 0.3 if _mode == "jet" else 0.22 + _boost * 0.08


func _build_flame(nozzle: Vector3) -> void:
	_flame_root = Node3D.new()
	_flame_root.name = "Flame"
	_flame_root.position = nozzle
	_roll.add_child(_flame_root)
	_flame_outer_mat = _additive_mat(COL_CRUISE)
	_flame_core_mat = _additive_mat(Color(1.0, 1.0, 1.0))
	for layer in [[0.14, _flame_outer_mat, 1.0], [0.07, _flame_core_mat, 0.6]]:
		var cone := MeshInstance3D.new()
		var m := CylinderMesh.new()
		m.top_radius = 0.0
		m.bottom_radius = layer[0]
		m.height = 1.0
		m.radial_segments = 10
		m.rings = 1
		cone.mesh = m
		cone.material_override = layer[1]
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Wide end at the nozzle, tip trailing behind along -X.
		cone.rotation.z = PI * 0.5
		cone.position = Vector3(-0.5 * layer[2], 0.0, 0.0)
		cone.scale = Vector3(1.0, layer[2], 1.0)
		_flame_root.add_child(cone)
	_engine_light = OmniLight3D.new()
	_engine_light.omni_range = 3.0
	_engine_light.light_energy = 1.0
	_engine_light.position = nozzle + Vector3(-0.3, 0.0, 0.3)
	_roll.add_child(_engine_light)


func _update_flame(delta: float, speed: float) -> void:
	var target := 0.22
	match _mode:
		"cruise": target = 0.3 + clampf(speed, 0.0, 12.0) * 0.025
		"ramp": target = 0.65
		"vortex": target = 0.5
		"jet": target = 1.5
	target += _boost * 0.9
	_flame_len = lerpf(_flame_len, target, clampf(delta * 10.0, 0.0, 1.0))
	var flicker := 1.0 + sin(_t * 47.0) * 0.07 + sin(_t * 29.0) * 0.05
	var width := 1.0 + _boost * 0.35 + (0.25 if _mode == "jet" else 0.0)
	_flame_root.scale = Vector3(maxf(0.05, _flame_len * flicker), width, width)
	var energy := 1.6 + _boost * 1.2 + (1.0 if _mode == "jet" else 0.0)
	var c := _color * energy
	c.a = 0.75
	_flame_outer_mat.albedo_color = c
	_engine_light.light_color = _color
	_engine_light.light_energy = 0.8 + _flame_len * 1.2


func _build_alarm() -> void:
	_alarm = MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = 0.06
	m.height = 0.12
	_alarm.mesh = m
	_alarm.material_override = _additive_mat(COL_ALARM * 3.0)
	_alarm.position = Vector3(-0.42, 0.36, 0.0)
	_alarm.visible = false
	_roll.add_child(_alarm)
	_alarm_light = OmniLight3D.new()
	_alarm_light.light_color = COL_ALARM
	_alarm_light.omni_range = 2.5
	_alarm_light.light_energy = 0.0
	_alarm_light.position = Vector3(-0.3, 0.4, 0.3)
	_roll.add_child(_alarm_light)


func _update_alarm(hull_ratio: float) -> void:
	var low := hull_ratio < 0.3 and _mode != "idle"
	var on := low and fmod(_t, 0.6) < 0.3
	_alarm.visible = on
	_alarm_light.light_energy = 2.2 if on else 0.0


## An additive tint over every part of the model: orange heat on crimson worlds and a
## white flash on a hit. material_overlay works on Meshy models as well.
func _build_overlay() -> void:
	_overlay_mat = StandardMaterial3D.new()
	_overlay_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_overlay_mat.albedo_color = Color(0, 0, 0, 0)
	_apply_overlay(_model)


func _apply_overlay(n: Node) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_overlay = _overlay_mat
	for c in n.get_children():
		_apply_overlay(c)


func _update_overlay() -> void:
	var pulse := 0.75 + 0.25 * sin(_t * 6.0)
	var heat_c := COL_HEAT * (_heat * 0.7 * pulse)
	var flash_c := Color(1.0, 0.55, 0.5) * _flash
	var c := Color(heat_c.r + flash_c.r, heat_c.g + flash_c.g, heat_c.b + flash_c.b)
	c.a = clampf(maxf(_heat * 0.7 * pulse, _flash), 0.0, 1.0)
	_overlay_mat.albedo_color = c


static func _additive_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	return m


static func _make_particles(amount: int, life: float, dir: Vector3, spread: float, vmin: float, vmax: float, smin: float, smax: float, additive: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.direction = dir
	p.spread = spread
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = vmin
	p.initial_velocity_max = vmax
	p.scale_amount_min = smin / 0.1
	p.scale_amount_max = smax / 0.1
	var tex := GradientTexture2D.new()
	tex.width = 32
	tex.height = 32
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	tex.gradient = g
	var quad := QuadMesh.new()
	quad.size = Vector2(0.1, 0.1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	quad.material = mat
	p.mesh = quad
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	return p
