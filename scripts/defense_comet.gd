class_name DefenseComet
extends MeteorHazard

## A comet that a captured cluster's beacon fires at intruders. It wears the owner's colour,
## steers toward its target for a short while, then flies straight on. The owner is never a
## target. Matter ink shatters it and blue wells swallow it, like any meteor.

var tint: Color = Color.WHITE
var target: Node3D
var homing_time: float = 1.6
const TURN_RATE := 2.6 # radians a second while homing

func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var seed_v := randf() * 100.0
	var head := HazardLooks.nucleus(_visual, 0.5, tint.darkened(0.3), tint, seed_v)
	(head.material_override as ShaderMaterial).set_shader_parameter("energy", 1.3)
	HazardLooks.glow(self, 2.3, tint, 1.0)
	_tail = HazardLooks.tail(self, 3.6, 1.0, tint.lerp(Color.WHITE, 0.55), tint, 2.4, seed_v, 1.6)
	HazardLooks.embers(self, tint, 10, 0.6, 0.15)
	_aim()


func _physics_process(delta: float) -> void:
	if not _destroyed and _life < homing_time and is_instance_valid(target):
		var to_t := Vector2(target.global_position.x - global_position.x, target.global_position.y - global_position.y)
		var v := Vector2(velocity.x, velocity.y)
		if to_t.length_squared() > 0.01 and v.length_squared() > 0.01:
			var turn := clampf(v.angle_to(to_t), -TURN_RATE * delta, TURN_RATE * delta)
			v = v.rotated(turn)
			velocity = Vector3(v.x, v.y, 0.0)
	super(delta)
