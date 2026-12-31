class_name SingularityWell
extends Node3D

## Temporary Blue Singularity Well created by sketching a closed loop (O)
## with the single calligraphy brush.
## Catches the astronaut in a tight orbit; a tap (or the vortex fading) flings it out
## along the orbit, so the release moment aims the throw. Also pulls in meteors.
## In a match the other phones get it too (rival = true there), in its owner's colour.

const VORTEX_SHADER: Shader = preload("res://shaders/singularity_well.gdshader")

var pull_radius: float = 5.4
var pull_strength: float = 34.0
var lifetime: float = 3.4
var age: float = 0.0

var _mat: ShaderMaterial
var _core_mesh: MeshInstance3D
var _core_mat: StandardMaterial3D
var _pulse: float = 1.0
var _fx_manager: Node
var _audio_manager: Node
## A well a rival drew in a match (it arrives through the server): it holds and flings your
## ship like your own, but catches no meteors and wakes no beacons for you.
var rival: bool = false


func setup(center_pos: Vector3, loop_radius: float, fx_mgr: Node, audio_mgr: Node, custom_lifetime: float = 3.4, radius_mult: float = 1.0) -> void:
	position = Vector3(center_pos.x, center_pos.y, 0.0)
	lifetime = custom_lifetime
	pull_radius = clampf((loop_radius * 2.5 + 3.0) * radius_mult, 4.4, 9.8)
	pull_strength = clampf((28.0 + loop_radius * 5.0) * (0.85 + 0.15 * radius_mult), 30.0, 52.0)
	_fx_manager = fx_mgr
	_audio_manager = audio_mgr

	# Swirling accretion disk quad
	var quad_mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(pull_radius * 2.0, pull_radius * 2.0)
	quad_mi.mesh = quad
	quad_mi.position = Vector3(0.0, 0.0, -0.08)
	quad_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_mat = ShaderMaterial.new()
	_mat.shader = VORTEX_SHADER
	_mat.set_shader_parameter("fade", 1.0)
	_mat.set_shader_parameter("pulse", 1.0)
	quad_mi.material_override = _mat
	add_child(quad_mi)

	# Dark glossy singularity orb at the heart of the vortex
	_core_mesh = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.42
	sphere.height = 0.84
	sphere.radial_segments = 16
	sphere.rings = 10
	_core_mesh.mesh = sphere
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(0.02, 0.04, 0.14)
	core_mat.roughness = 0.12
	core_mat.metallic = 0.65
	core_mat.emission_enabled = true
	core_mat.emission = Color(0.18, 0.46, 1.0)
	core_mat.emission_energy_multiplier = 1.65
	_core_mesh.material_override = core_mat
	_core_mat = core_mat
	add_child(_core_mesh)

	if _fx_manager and _fx_manager.has_method("spawn_shockwave"):
		_fx_manager.spawn_shockwave(position, Color(0.28, 0.54, 1.0), pull_radius * 0.72, 0.4)
	if _audio_manager and _audio_manager.has_method("play_sfx"):
		_audio_manager.play_sfx("well")


## A rival's well, in their colour (call after setup).
func make_rival(col: Color) -> void:
	rival = true
	if _mat:
		_mat.set_shader_parameter("rim_color", col)
		_mat.set_shader_parameter("core_color", col.lerp(Color.WHITE, 0.55))
	if _core_mat:
		_core_mat.emission = col


func trigger_capture_pulse() -> void:
	_pulse = 1.0


func is_active_well() -> bool:
	return age < lifetime * 0.9


const HOLD_RADIUS := 1.25 # the astronaut is held in an orbit this far from the core
const HOLD_SPEED := 7.5   # orbit speed while held


func compute_slingshot_accel(pos: Vector3, current_vel: Vector3) -> Vector3:
	## Catch-and-launch: pulls the astronaut in, damps the fall so it does not overshoot,
	## and settles it into a tight orbit round the core. Letting go (a tap, or the vortex
	## fading) is the astronaut's job; see AstronautController._apply_singularity_wells.
	var to_center := Vector3(position.x - pos.x, position.y - pos.y, 0.0)
	var dist := to_center.length()
	if dist > pull_radius or dist < 0.05:
		return Vector3.ZERO
	var dir := to_center / dist
	var norm_d := dist / pull_radius
	var tang_cw := Vector3(dir.y, -dir.x, 0.0)
	var tang := tang_cw if current_vel.dot(tang_cw) >= 0.0 else -tang_cw

	# Pull toward the holding orbit: strong outside it, a push back out inside it.
	var radial := (dist - HOLD_RADIUS)
	var pull := pull_strength * clampf(radial / 2.0, -1.0, 1.0) * lerpf(1.0, 0.55, norm_d)
	var accel := dir * pull
	# Damp in/out motion so it spirals in instead of whipping through.
	var v_rad := current_vel.dot(dir)
	accel -= dir * v_rad * 3.2
	# Bring the orbit speed to HOLD_SPEED.
	var v_tan := current_vel.dot(tang)
	accel += tang * (HOLD_SPEED - v_tan) * 2.4
	return accel


func holds(pos: Vector3) -> bool:
	return Vector2(position.x - pos.x, position.y - pos.y).length() < HOLD_RADIUS + 1.2


func _process(delta: float) -> void:
	age += delta
	_pulse = maxf(0.0, _pulse - delta * 2.8)

	var fade := 1.0
	if age > lifetime * 0.7:
		fade = clampf(1.0 - (age - lifetime * 0.7) / (lifetime * 0.3), 0.0, 1.0)

	if _mat:
		_mat.set_shader_parameter("fade", fade)
		_mat.set_shader_parameter("pulse", _pulse)

	if _core_mesh:
		var s := clampf(fade * (1.0 + _pulse * 0.28), 0.05, 1.4)
		_core_mesh.scale = Vector3.ONE * s

	if age >= lifetime:
		queue_free()
