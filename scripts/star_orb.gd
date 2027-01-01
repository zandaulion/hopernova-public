class_name StarOrb
extends Area3D

## Collectible glowing Starlight Orb that refills ink energy and awards bonus score.

signal collected(orb_pos: Vector3)

var orb_id: int = -1
var _visual: Node3D
var _base_pos: Vector3
var _phase: float = 0.0
var _collected: bool = false
var _magnet_target: Node3D = null
## Set by GameManager while the ship rests on a magnet planet (PlanetEffects.MAGNET_RADIUS).
static var magnet_radius: float = 0.0
var _pull: Vector3 = Vector3.ZERO # how far a magnet has drawn it from its anchor (kept across re-anchoring)


func setup(pos: Vector3, player_ref: Node3D) -> void:
	position = Vector3(pos.x, pos.y, 0.0)
	_base_pos = position
	_magnet_target = player_ref
	_phase = randf_range(0.0, TAU)

	# Layer 5 (bit 16) = Collectibles, Mask 1 (bit 1) = Player
	collision_layer = 16
	collision_mask = 1
	monitoring = true
	monitorable = true

	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.72
	col.shape = shape
	add_child(col)

	_visual = ModelLibrary.create_star_orb_visual()
	add_child(_visual)

	body_entered.connect(_on_body_entered)


func reanchor_position(new_base: Vector3) -> void:
	_base_pos = Vector3(new_base.x, new_base.y, 0.0)
	position = Vector3(_base_pos.x, _base_pos.y + sin(_phase) * 0.22, 0.0) + _pull


## One that was collected before grows back instead of popping up.
func grow_in() -> void:
	_visual.scale *= 0.05
	create_tween().tween_property(_visual, "scale", _visual.scale * 20.0, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func get_base_pos() -> Vector3:
	return _base_pos


func _process(delta: float) -> void:
	if _collected:
		return
	_phase += delta * 2.8
	if _visual:
		_visual.rotation.y += delta * 2.1
		_visual.rotation.x = sin(_phase * 0.7) * 0.35

	# Gentle magnetic pull toward nearby astronaut for crisp arcade feel
	if _magnet_target and is_instance_valid(_magnet_target) and _magnet_target.get("is_broken") != true:
		var target_pos := Vector3(_magnet_target.global_position.x, _magnet_target.global_position.y, 0.0)
		var dist := global_position.distance_to(target_pos)
		if dist < maxf(2.8, magnet_radius):
			global_position = global_position.move_toward(target_pos, delta * maxf(14.5, dist * 2.0))
			_pull = position - _base_pos
			if dist < 0.75:
				_collect()
			return

	_pull = Vector3.ZERO
	position.y = _base_pos.y + sin(_phase) * 0.22
	position.x = _base_pos.x


func _on_body_entered(body: Node3D) -> void:
	if _collected:
		return
	if body is CharacterBody3D:
		_collect()


func _collect() -> void:
	if _collected:
		return
	_collected = true
	collected.emit(global_position)
	queue_free()
