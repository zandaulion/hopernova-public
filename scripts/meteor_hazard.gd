class_name MeteorHazard
extends Area3D

## Drifting Star-Meteor that travels across gaps along a telegraphed vector.
## - Blocked & shattered by Gold Matter Ink strokes (+75 pts & Starlight Charge progress!)
## - Pulled in & vaporized by Blue Singularity Wells (+90 pts!)
## - Knocks back the astronaut on direct contact (fair arcade knockback + brief invuln)

signal blocked_by_ink(world_pos: Vector3)
signal captured_by_vortex(world_pos: Vector3)
signal hit_astronaut(world_pos: Vector3, impulse: Vector3)

var velocity: Vector3 = Vector3(-4.5, -2.5, 0.0)
var _visual: Node3D
var _spin: Vector3 = Vector3(1.8, 2.4, -1.5)
var _ink_manager: InkManager
var _destroyed: bool = false
var _life: float = 0.0
var max_life: float = 14.0 # ObstacleManager lengthens it for meteors that start far away


func setup(start_pos: Vector3, vel: Vector3, ink_mgr: InkManager) -> void:
	position = Vector3(start_pos.x, start_pos.y, 0.0)
	velocity = Vector3(vel.x, vel.y, 0.0)
	_ink_manager = ink_mgr

	# Layer 6 (bit 32) = Hazards; Mask = Player (1) + MatterInk (4) = 5
	collision_layer = 32
	collision_mask = 5
	monitoring = true
	monitorable = false

	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.62
	col.shape = sphere
	add_child(col)

	_build_visual()
	body_entered.connect(_on_body_entered)


## The look: a lumpy lava rock (hot on the face it flies into), a heat haze, a flame tail
## streaming behind and embers shed along the way (HazardLooks). Kept in member vars so
## the flight can keep the tail and the hot face pointing the right way.
const LAVA := Color(1.0, 0.42, 0.14)
var _tail: MeshInstance3D
var _rock_mat: ShaderMaterial


func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var seed_v := randf() * 100.0
	var rock := HazardLooks.rock(_visual, 0.56, LAVA, seed_v)
	rock.scale = Vector3(1.18, 0.88, 0.92)
	_rock_mat = rock.material_override
	HazardLooks.glow(self, 2.4, Color(1.0, 0.36, 0.12), 0.9)
	_tail = HazardLooks.tail(self, 3.4, 1.15, Color(1.0, 0.82, 0.45), Color(1.0, 0.22, 0.06), 2.3, seed_v)
	HazardLooks.embers(self, Color(1.0, 0.5, 0.2), 10, 0.7, 0.16)
	_aim()


## Tail behind, hot face in front.
func _aim() -> void:
	if velocity.length_squared() < 0.0001:
		return
	var dir := velocity.normalized()
	HazardLooks.aim_tail(_tail, dir)
	if _rock_mat and _visual:
		# World space: the shader compares it with the world normal, so the spin does not matter.
		_rock_mat.set_shader_parameter("heading", dir)


func _physics_process(delta: float) -> void:
	if _destroyed:
		return
	_life += delta
	if _life > max_life:
		queue_free()
		return

	# Check Blue Singularity Wells — they pull & vaporize meteors!
	if _ink_manager and is_instance_valid(_ink_manager):
		for well in _ink_manager.get_own_singularities():
			var to_w := Vector3(well.position.x - position.x, well.position.y - position.y, 0.0)
			var d := to_w.length()
			if d < well.pull_radius * 1.1:
				if d < 1.05:
					_destroyed = true
					well.trigger_capture_pulse()
					captured_by_vortex.emit(global_position)
					queue_free()
					return
				velocity += to_w.normalized() * 38.0 * delta
				velocity = velocity.limit_length(15.0)

	position += velocity * delta
	position.z = 0.0
	_aim()

	if _visual:
		_visual.rotate_x(_spin.x * delta)
		_visual.rotate_y(_spin.y * delta)
		_visual.rotate_z(_spin.z * delta)


func _on_body_entered(body: Node3D) -> void:
	if _destroyed:
		return
	if body is InkStroke:
		var stroke := body as InkStroke
		if stroke.ink_type == InkStroke.InkType.MATTER:
			_destroyed = true
			blocked_by_ink.emit(global_position)
			queue_free()
	elif body is AstronautController:
		_destroyed = true
		var push_dir := (body.global_position - global_position)
		push_dir.z = 0.0
		if push_dir.length_squared() < 0.01:
			push_dir = Vector3(-0.6, 0.8, 0.0)
		else:
			push_dir = push_dir.normalized()
		hit_astronaut.emit(global_position, push_dir * 12.5)
		queue_free()
