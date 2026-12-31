class_name FXManager
extends Node3D

## Spawns high-impact Starlight Calligraphy 3D VFX:
## - Expanding cyan/gold shockwave rings
## - Gravity-flip luminous energy tethers
## - Sparkling stardust particle bursts

var _shockwave_shader: Shader = preload("res://shaders/shockwave_ring.gdshader")
var _spark_texture: GradientTexture2D
var _active_rings: Array[Dictionary] = []
var _active_tethers: Array[Dictionary] = []


func _ready() -> void:
	_spark_texture = GradientTexture2D.new()
	_spark_texture.width = 32
	_spark_texture.height = 32
	_spark_texture.fill = GradientTexture2D.FILL_RADIAL
	_spark_texture.fill_from = Vector2(0.5, 0.5)
	_spark_texture.fill_to = Vector2(0.5, 0.0)
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	grad.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	grad.add_point(0.35, Color(1.0, 1.0, 1.0, 0.65))
	_spark_texture.gradient = grad


func _process(delta: float) -> void:
	# Animate expanding shockwave rings
	for i in range(_active_rings.size() - 1, -1, -1):
		var item := _active_rings[i]
		item["t"] += delta / item["duration"]
		var progress: float = item["t"]
		var mesh_node: MeshInstance3D = item["node"]
		if not is_instance_valid(mesh_node) or progress >= 1.0:
			if is_instance_valid(mesh_node):
				mesh_node.queue_free()
			_active_rings.remove_at(i)
			continue
		var mat := mesh_node.material_override as ShaderMaterial
		if mat:
			mat.set_shader_parameter("progress", progress)

	# Animate fading gravity-flip tether arcs
	for i in range(_active_tethers.size() - 1, -1, -1):
		var item := _active_tethers[i]
		item["t"] += delta / item["duration"]
		var progress: float = item["t"]
		var mesh_node: MeshInstance3D = item["node"]
		if not is_instance_valid(mesh_node) or progress >= 1.0:
			if is_instance_valid(mesh_node):
				mesh_node.queue_free()
			_active_tethers.remove_at(i)
			continue
		var mat := mesh_node.material_override as StandardMaterial3D
		if mat:
			var fade := (1.0 - progress) * (1.0 - progress)
			mat.albedo_color.a = fade
			mat.emission_energy_multiplier = 3.2 * fade


func spawn_shockwave(pos: Vector3, color: Color, max_radius: float = 3.2, duration: float = 0.42) -> void:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(max_radius * 2.0, max_radius * 2.0)
	mi.mesh = quad

	var mat := ShaderMaterial.new()
	mat.shader = _shockwave_shader
	mat.set_shader_parameter("ring_color", color)
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("glow_strength", 3.4)
	mi.material_override = mat

	add_child(mi)
	mi.global_position = Vector3(pos.x, pos.y, 0.15)
	_active_rings.append({
		"node": mi,
		"t": 0.0,
		"duration": duration,
	})


func spawn_gravity_tether(from_pos: Vector3, to_pos: Vector3, color: Color = Color(1.0, 0.85, 0.42)) -> void:
	var delta_v := Vector3(to_pos.x - from_pos.x, to_pos.y - from_pos.y, 0.0)
	var dist := delta_v.length()
	if dist < 0.2:
		return

	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.055
	cyl.bottom_radius = 0.02
	cyl.height = dist
	cyl.radial_segments = 6
	mi.mesh = cyl

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color.r, color.g, color.b, 0.9)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.2
	mi.material_override = mat

	add_child(mi)
	mi.global_position = (from_pos + to_pos) * 0.5 + Vector3(0.0, 0.0, 0.08)
	var dir := delta_v.normalized()
	mi.quaternion = Quaternion(Vector3.UP, dir)

	_active_tethers.append({
		"node": mi,
		"t": 0.0,
		"duration": 0.34,
	})


func spawn_stardust_burst(pos: Vector3, color: Color, amount: int = 20, speed: float = 5.5) -> void:
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.amount = amount
	particles.lifetime = 0.55
	particles.emitting = false
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = 0.25
	particles.direction = Vector3(0.0, 1.0, 0.0)
	particles.spread = 180.0
	particles.gravity = Vector3.ZERO
	particles.initial_velocity_min = speed * 0.45
	particles.initial_velocity_max = speed
	particles.damping_min = 3.0
	particles.damping_max = 5.0
	particles.scale_amount_min = 0.06
	particles.scale_amount_max = 0.16

	var quad := QuadMesh.new()
	quad.size = Vector2(0.52, 0.52)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = _spark_texture
	mat.albedo_color = Color(color.r * 2.4, color.g * 2.4, color.b * 2.4, 1.0)
	quad.material = mat
	particles.mesh = quad

	add_child(particles)
	particles.global_position = Vector3(pos.x, pos.y, 0.1)
	particles.emitting = true

	var particles_id := particles.get_instance_id()
	get_tree().create_timer(0.8).timeout.connect(func() -> void:
		var node := instance_from_id(particles_id) as Node
		if is_instance_valid(node):
			node.queue_free()
	)
