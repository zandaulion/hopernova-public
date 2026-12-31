class_name VoidMine
extends Area3D

## Floating Dark-Matter Void Mine hovering inside tempting gaps & orb lines.
## Forces curved Gold Matter ramps or Blue Singularity slingshots to weave around it!

signal detonated(world_pos: Vector3, impulse: Vector3)

var _visual: Node3D
var _base_pos: Vector3
var _phase: float = 0.0
var _detonated: bool = false


func setup(pos: Vector3) -> void:
	position = Vector3(pos.x, pos.y, 0.0)
	_base_pos = position
	_phase = randf_range(0.0, TAU)

	# Layer 6 (bit 32) = Hazards; Mask = Player (1)
	collision_layer = 32
	collision_mask = 1
	monitoring = true
	monitorable = false

	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.72
	col.shape = sphere
	add_child(col)

	_build_visual()
	body_entered.connect(_on_body_entered)


func reanchor_position(pos: Vector3) -> void:
	_base_pos = Vector3(pos.x, pos.y, 0.0)
	position = Vector3(_base_pos.x, _base_pos.y + sin(_phase) * 0.28, 0.0)


## An armoured mine: riveted dark plates with a glowing seam, six metal spikes with hot
## blinking tips, a pink haze and a dashed ring turning round it (circle it for fuel).
const DANGER := Color(1.0, 0.16, 0.38)


func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var shell := MeshInstance3D.new()
	shell.mesh = HazardLooks.sphere(0.44, 28)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.material_override = HazardLooks.shader_mat(HazardLooks.MINE, {"danger": DANGER})
	_visual.add_child(shell)
	var dirs: Array[Vector3] = [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.11
	cone.height = 0.54
	cone.radial_segments = 10
	cone.rings = 1
	for i in dirs.size():
		var spike := MeshInstance3D.new()
		spike.mesh = cone
		spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spike.material_override = HazardLooks.shader_mat(HazardLooks.MINE, {"danger": DANGER, "is_spike": true, "phase": float(i) * 1.05})
		spike.position = dirs[i] * 0.56
		spike.quaternion = Quaternion(Vector3.UP, dirs[i])
		_visual.add_child(spike)
	HazardLooks.glow(self, 2.4, DANGER, 0.45, 0.5)
	HazardLooks.warning_ring(self, 2.1, DANGER)


func _process(delta: float) -> void:
	if _detonated:
		return
	_phase += delta * 2.2
	position.y = _base_pos.y + sin(_phase) * 0.28
	if _visual:
		_visual.rotate_y(delta * 1.4)
		_visual.rotate_z(delta * 0.85)


func _on_body_entered(body: Node3D) -> void:
	if _detonated:
		return
	if body is AstronautController:
		_detonated = true
		var push := (body.global_position - global_position)
		push.z = 0.0
		if push.length_squared() < 0.01:
			push = Vector3(0.0, 1.0, 0.0)
		else:
			push = push.normalized()
		detonated.emit(global_position, push * 14.0)
		queue_free()
