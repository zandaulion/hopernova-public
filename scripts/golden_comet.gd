class_name GoldenComet
extends Area3D

## Drifting Golden Fuel Comet orbiting lazily around a planet cluster's perimeter.
## Chase it with free Gold Ramps to harvest a rich +28% Jet Fuel surge!

signal harvested(world_pos: Vector3)

var cluster_id: int = -1
var _anchor_center: Vector3 = Vector3.ZERO
var _orbit_radius: float = 48.0
var _orbit_angle: float = 0.0
var _orbit_speed: float = 0.16 # rad/s (~7.6 m/s)
var _recharge_timer: float = 0.0

var _visual: Node3D
var _core_mat: ShaderMaterial
var _tail_mesh: MeshInstance3D # the gold dust tail
var _ion_tail: MeshInstance3D  # the thin blue-white one
var _coma: MeshInstance3D
var _sparkle: CPUParticles3D


func setup(cid: int, cluster_center_render: Vector3, orbit_r: float, start_angle: float, cw: bool = true) -> void:
	cluster_id = cid
	_anchor_center = Vector3(cluster_center_render.x, cluster_center_render.y, 0.0)
	_orbit_radius = orbit_r
	_orbit_angle = start_angle
	_orbit_speed = (0.16 if cw else -0.16)

	collision_layer = 16
	collision_mask = 1
	monitoring = true
	monitorable = false

	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.45
	col.shape = sphere
	add_child(col)

	_build_visual()
	_update_orbit_pos()
	body_entered.connect(_on_body_entered)


func reanchor_cluster_center(new_center: Vector3) -> void:
	_anchor_center = Vector3(new_center.x, new_center.y, 0.0)
	_update_orbit_pos()


## A chunk of golden ice in a glowing coma, with a broad gold dust tail and a thin
## blue-white ion tail beside it, shedding sparkles (HazardLooks).
func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var seed_v := randf() * 100.0
	var head := HazardLooks.nucleus(_visual, 0.6, Color(0.86, 0.66, 0.3), Color(1.0, 0.66, 0.18), seed_v)
	_core_mat = head.material_override
	_core_mat.set_shader_parameter("energy", 0.85)
	_coma = HazardLooks.glow(self, 3.6, Color(1.0, 0.7, 0.25), 0.75, 0.45)
	_tail_mesh = HazardLooks.tail(self, 6.0, 2.0, Color(1.0, 0.8, 0.36), Color(0.95, 0.45, 0.08), 1.05, seed_v, 1.1)
	_ion_tail = HazardLooks.tail(self, 7.2, 0.6, Color(0.7, 0.9, 1.0), Color(0.25, 0.55, 1.0), 0.9, seed_v + 3.0, 0.7)
	_sparkle = HazardLooks.embers(self, Color(1.0, 0.85, 0.4), 12, 1.1, 0.2)


func _process(delta: float) -> void:
	_orbit_angle = fposmod(_orbit_angle + _orbit_speed * delta, TAU)
	_update_orbit_pos()

	if _recharge_timer > 0.0:
		_recharge_timer = maxf(0.0, _recharge_timer - delta)
		if _recharge_timer <= 0.0:
			_set_spent(false)


func _update_orbit_pos() -> void:
	var offset := Vector3(cos(_orbit_angle), sin(_orbit_angle), 0.0) * _orbit_radius
	position = _anchor_center + offset
	var tang := Vector3(-sin(_orbit_angle), cos(_orbit_angle), 0.0) * signf(_orbit_speed)
	# The dust tail curves out a little behind; the ion tail runs straight back.
	HazardLooks.aim_tail(_tail_mesh, tang, 0.16 * signf(_orbit_speed))
	HazardLooks.aim_tail(_ion_tail, tang)


## Harvested: dim and tailless while it recharges.
func _set_spent(spent: bool) -> void:
	if _core_mat:
		_core_mat.set_shader_parameter("spent", 1.0 if spent else 0.0)
	for n in [_tail_mesh, _ion_tail, _coma]:
		if n:
			(n as Node3D).visible = not spent
	if _sparkle:
		_sparkle.emitting = not spent


func _on_body_entered(body: Node3D) -> void:
	if _recharge_timer > 0.0:
		return
	if body is AstronautController:
		_recharge_timer = 40.0
		_set_spent(true)
		harvested.emit(global_position)
