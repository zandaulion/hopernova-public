class_name StarRelic
extends Area3D

## Rare collectible Star Relic tucked in high-interest / hazardous pockets of each cluster.
## Spend Star Relics in the Suit Upgrade Drawer to upgrade Fuel Tank, Jet Thruster,
## Starlight Brush, and Aegis Shield!

signal collected(relic_id: int, world_pos: Vector3)

var relic_id: int = -1
var _base_pos: Vector3 = Vector3.ZERO
var _visual: Node3D
var _phase: float = 0.0
var _collected: bool = false
var _magnet_target: Node3D = null
## Set by GameManager while the ship rests on a magnet planet (PlanetEffects.MAGNET_RADIUS).
static var magnet_radius: float = 0.0
var _pull: Vector3 = Vector3.ZERO # how far a magnet has drawn it from its anchor (kept across re-anchoring)


func setup(rid: int, pos: Vector3, player_ref: Node3D) -> void:
	relic_id = rid
	position = Vector3(pos.x, pos.y, 0.0)
	_base_pos = position
	_magnet_target = player_ref
	_phase = randf_range(0.0, TAU)

	collision_layer = 16
	collision_mask = 1
	monitoring = true
	monitorable = false

	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.92
	col.shape = sphere
	add_child(col)

	_build_visual()
	body_entered.connect(_on_body_entered)


func reanchor_position(new_pos: Vector3) -> void:
	_base_pos = Vector3(new_pos.x, new_pos.y, 0.0)
	position = Vector3(_base_pos.x, _base_pos.y + sin(_phase) * 0.25, 0.0) + _pull


func get_base_pos() -> Vector3:
	return _base_pos


func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)

	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(1.0, 0.72, 0.95)
	core_mat.roughness = 0.1
	core_mat.metallic = 0.5
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.38, 0.86)
	core_mat.emission_energy_multiplier = 2.6

	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.92, 0.55)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.82, 0.34)
	ring_mat.emission_energy_multiplier = 2.2

	# Dual pointed diamond crystal
	for s in [-1.0, 1.0]:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.02 if s > 0.0 else 0.34
		cm.bottom_radius = 0.34 if s > 0.0 else 0.02
		cm.height = 0.52
		cm.radial_segments = 4
		cone.mesh = cm
		cone.position = Vector3(0.0, s * 0.26, 0.0)
		cone.material_override = core_mat
		_visual.add_child(cone)

	# Crossed golden halo rings
	for rot_deg in [Vector3(45.0, 0.0, 35.0), Vector3(-45.0, 60.0, -35.0)]:
		var r := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.54
		tm.outer_radius = 0.60
		tm.rings = 20
		tm.ring_segments = 6
		r.mesh = tm
		r.rotation_degrees = rot_deg
		r.material_override = ring_mat
		_visual.add_child(r)


func _process(delta: float) -> void:
	if _collected:
		return
	_phase += delta * 2.5
	if _visual:
		_visual.rotation.y += delta * 2.2
		_visual.rotation.z = sin(_phase * 0.8) * 0.25

	if _magnet_target and is_instance_valid(_magnet_target):
		var tpos := Vector3(_magnet_target.global_position.x, _magnet_target.global_position.y, 0.0)
		var d := global_position.distance_to(tpos)
		if d < maxf(3.0, magnet_radius):
			global_position = global_position.move_toward(tpos, delta * maxf(15.0, d * 2.0))
			_pull = position - _base_pos
			if d < 0.85:
				_collect()
			return

	_pull = Vector3.ZERO
	position.y = _base_pos.y + sin(_phase) * 0.25
	position.x = _base_pos.x


func _on_body_entered(body: Node3D) -> void:
	if not _collected and body is AstronautController:
		_collect()


func _collect() -> void:
	if _collected:
		return
	_collected = true
	collected.emit(relic_id, global_position)
	queue_free()
