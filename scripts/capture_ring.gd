class_name CaptureRing
extends MeshInstance3D

## The ring drawn round a planet cluster, showing how much of it its owner holds:
## the beacon's segment at the top, then one segment per planet. Closed and glowing once captured.

const SHADER: Shader = preload("res://shaders/capture_ring.gdshader")
const Z := -0.6 # just behind the planets' gravity rings

var cluster_id: int = -1
var _mat: ShaderMaterial
var _complete := 0.0
var _complete_target := 0.0
var _sweep := 1.0 # < 1 while a capture animation runs
var _flash := 0.0
const SWEEP_TIME := 1.1
const FLASH_TIME := 1.6


func setup(cid: int, center_render: Vector3, ring_radius: float) -> void:
	cluster_id = cid
	name = "CaptureRing_%d" % cid
	var half := ring_radius + 2.5
	var quad := QuadMesh.new()
	quad.size = Vector2(half * 2.0, half * 2.0)
	mesh = quad
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("ring_radius", ring_radius)
	_mat.set_shader_parameter("half_size", half)
	_mat.set_shader_parameter("off_color", Factions.UNCLAIMED_COLOR)
	material_override = _mat
	reanchor_center(center_render)


func reanchor_center(center_render: Vector3) -> void:
	position = Vector3(center_render.x, center_render.y, Z)


## progress: UniverseManager.get_capture_progress() for the owner being shown. held_by: the
## player who owns the cluster when that is someone else (their colour runs all round).
func show_progress(progress: Dictionary, owner: int, instant: bool = false, held_by: int = Factions.NONE) -> void:
	_mat.set_shader_parameter("on_color", Factions.color_of(owner))
	var held := held_by != Factions.NONE
	_mat.set_shader_parameter("off_color", Factions.color_of(held_by) if held else Factions.UNCLAIMED_COLOR)
	_mat.set_shader_parameter("held", 1.0 if held else 0.0)
	var has_beacon := bool(progress.get("needs_beacon", true))
	_mat.set_shader_parameter("beacon_seg", 1.0 if has_beacon else 0.0)
	_mat.set_shader_parameter("segments", float(int(progress["total"]) + (1 if has_beacon else 0)))
	_mat.set_shader_parameter("beacon_lit", 1.0 if bool(progress["beacon"]) else 0.0)
	_mat.set_shader_parameter("planets_lit", float(progress["owned"]))
	var target := 1.0 if bool(progress["captured"]) else 0.0
	if target > _complete_target and not instant:
		play_capture()
	_complete_target = target
	if instant:
		_complete = _complete_target
		_mat.set_shader_parameter("complete", _complete)


## The light runs round the ring, then the whole ring flashes and settles into its glow.
func play_capture() -> void:
	_sweep = 0.0
	_flash = 0.0
	_mat.set_shader_parameter("sweep", 0.0)


func _process(delta: float) -> void:
	if _sweep < 1.0:
		_sweep = minf(1.0, _sweep + delta / SWEEP_TIME)
		_mat.set_shader_parameter("sweep", _sweep)
		if _sweep >= 1.0:
			_flash = 1.0
	elif _flash > 0.0:
		_flash = maxf(0.0, _flash - delta / FLASH_TIME)
		_mat.set_shader_parameter("flash", _flash * _flash)
	if _sweep >= 1.0 and not is_equal_approx(_complete, _complete_target):
		_complete = move_toward(_complete, _complete_target, delta * 0.8)
		_mat.set_shader_parameter("complete", _complete)
