class_name SlingshotRing
extends Area3D

## Glowing 3D Starlight Calligraphy Slingshot Hoop floating inside planet clusters.
## Flying through it boosts your momentum along your travel direction, refills +10% Fuel,
## and refreshes your mid-air hop!

signal boosted(world_pos: Vector3, boost_vel: Vector3)

var _base_pos: Vector3 = Vector3.ZERO
var _ring_mat: StandardMaterial3D
var _ring_mesh: MeshInstance3D
var _cooldown: float = 0.0
var _flash: float = 0.0
var _axis_dir: Vector3 = Vector3.RIGHT


func setup(pos: Vector3, orient_dir: Vector3) -> void:
	position = Vector3(pos.x, pos.y, 0.0)
	_base_pos = position
	_axis_dir = Vector3(orient_dir.x, orient_dir.y, 0.0)
	_axis_dir = _axis_dir.normalized() if _axis_dir.length_squared() > 0.01 else Vector3.RIGHT

	collision_layer = 16
	collision_mask = 1
	monitoring = true
	monitorable = false

	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.9
	col.shape = sphere
	add_child(col)

	_ring_mesh = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.75
	tm.outer_radius = 1.92
	tm.rings = 32
	tm.ring_segments = 8
	_ring_mesh.mesh = tm
	# Orient ring plane perpendicular to _axis_dir (so player flies THROUGH the hoop!)
	_ring_mesh.quaternion = Quaternion(Vector3.UP, _axis_dir)

	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.albedo_color = Color(0.45, 0.96, 1.0) * 1.9
	_ring_mesh.material_override = _ring_mat
	add_child(_ring_mesh)

	# Inner golden accent hoop
	var inner := MeshInstance3D.new()
	var tm2 := TorusMesh.new()
	tm2.inner_radius = 1.48
	tm2.outer_radius = 1.56
	tm2.rings = 28
	tm2.ring_segments = 6
	inner.mesh = tm2
	inner.quaternion = _ring_mesh.quaternion
	var imat := StandardMaterial3D.new()
	imat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	imat.albedo_color = Color(1.0, 0.85, 0.38) * 1.8
	inner.material_override = imat
	add_child(inner)

	body_entered.connect(_on_body_entered)


func reanchor_position(new_pos: Vector3) -> void:
	_base_pos = Vector3(new_pos.x, new_pos.y, 0.0)
	position = _base_pos


func get_base_pos() -> Vector3:
	return _base_pos


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 3.0)
		if _ring_mat:
			_ring_mat.albedo_color = Color(0.45, 0.96, 1.0) * (1.9 + _flash * 2.2)


func _on_body_entered(body: Node3D) -> void:
	if _cooldown > 0.0:
		return
	if body is AstronautController:
		var astro := body as AstronautController
		_cooldown = 0.65
		_flash = 1.0
		var v := Vector3(astro.velocity.x, astro.velocity.y, 0.0)
		var dir := v.normalized() if v.length_squared() > 2.0 else _axis_dir
		var speed := maxf(v.length() * 1.25, 17.5)
		boosted.emit(global_position, dir * minf(speed, 22.5))
