class_name SolarWindColumn
extends Node3D

## Shimmering vertical Solar Wind current drifting through a gap between planetoids.
## Updrafts (teal-gold) lift the astronaut cleanly toward overhead worlds;
## Downdrafts (amber-coral) challenge you to bridge across with Gold Ink or boost!

const WIND_SHADER: Shader = preload("res://shaders/solar_wind.gdshader")

var half_width: float = 1.65
var half_height: float = 6.2
var flow_dir: float = 1.0 # +1.0 = updraft, -1.0 = downdraft
var wind_accel: float = 25.0


func setup(center_pos: Vector3, is_updraft: bool = true, width: float = 3.2, height: float = 12.5) -> void:
	position = Vector3(center_pos.x, center_pos.y, -0.22)
	flow_dir = 1.0 if is_updraft else -1.0
	half_width = width * 0.5
	half_height = height * 0.5

	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(width, height)
	mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat := ShaderMaterial.new()
	mat.shader = WIND_SHADER
	mat.set_shader_parameter("flow_dir", flow_dir)
	var col := Color(0.32, 0.96, 0.86, 1.0) if is_updraft else Color(1.0, 0.52, 0.36, 1.0)
	mat.set_shader_parameter("wind_color", col)
	mi.material_override = mat
	add_child(mi)


func reanchor_position(center_pos: Vector3) -> void:
	position = Vector3(center_pos.x, center_pos.y, -0.22)


func contains_point(world_pos: Vector3) -> bool:
	return absf(world_pos.x - position.x) <= half_width and absf(world_pos.y - position.y) <= half_height


func get_wind_accel() -> Vector3:
	return Vector3(0.0, flow_dir * wind_accel, 0.0)
