extends "res://tests/test_case.gd"
# Counts landmark nodes and checks each has a texture and a sane size.
var frame := 0
func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
func _process(_d: float) -> bool:
	frame += 1
	if frame == 30:
		var n := 0
		var bad := 0
		var par = root.get_node("Main").find_children("*", "BackgroundParallax", true, false)[0]
		for lm in par._landmarks:
			var c: MeshInstance3D = lm["node"]
			n += 1
			var m: StandardMaterial3D = c.material_override
			var q: QuadMesh = c.mesh
			if m == null or m.albedo_texture == null or q.size.x < 5.0:
				bad += 1
			print(c.name, " size ", q.size, " at ", c.global_position)
		check(n > 0 and bad == 0, "%d landmarks, all with a texture and a sane size (%d bad)" % [n, bad])
		done()
	return false
