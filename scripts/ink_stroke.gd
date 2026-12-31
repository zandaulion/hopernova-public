class_name InkStroke
extends StaticBody3D

## Procedural 3D Starlight Calligraphy ribbon stroke. Gold strokes are channels the ship is
## drawn into (see channel_sample); their capsule colliders only stop meteors. Bounce pulse
## feedback and a 2-3 s evaporation dissolve.

enum InkType {
	MATTER,
	REPULSOR,
}

const INK_SHADER: Shader = preload("res://shaders/ink_stroke.gdshader")

var ink_type: InkType = InkType.MATTER
var lifetime: float = 3.0
var age: float = 0.0
var is_drawing: bool = true
## Started on or beside the ship (InkManager asks it at touch-down): the ship steers onto it
## even if it has run on since, once.
var aimed: bool = false
var _aim_left: float = 1.0 # seconds the aim lasts once the finger lifts
var total_length: float = 0.0
var last_bounce_time: float = -10.0
var slipstream_radius: float = 2.15

## Camera zoom relative to the default, set by InkManager. Zoomed out, ribbons are drawn
## wider (up to 2.2x) so they stay visible; their collision does not change.
static var view_scale: float = 1.0

var _points: Array[Vector3] = []
var _widths: Array[float] = []
var _cum: Array[float] = [] # arc length from the first point to each point
var _riding: bool = false # the ship is in this channel: it glows a little
var _mesh_instance: MeshInstance3D
var _array_mesh: ArrayMesh
var _shader_mat: ShaderMaterial
var _bounce_flash: float = 0.0
var _collision_disabled: bool = false
var _fx_manager: Node
var _audio_manager: Node
var _evap_spark_timer: float = 0.0
var _played_evap_sfx: bool = false


func setup(type: InkType, fx_mgr: Node, audio_mgr: Node, custom_lifetime: float = -1.0) -> void:
	ink_type = type
	_fx_manager = fx_mgr
	_audio_manager = audio_mgr
	if custom_lifetime > 0.0:
		lifetime = custom_lifetime
	else:
		lifetime = 3.0 if ink_type == InkType.MATTER else 2.8

	# MatterInk is solid (Layer 3 / bit 4).
	# Repulsor/Slipstream Ink is a NON-SOLID directional energy jet field (Layer 0) — zero bounce-back!
	collision_layer = 4 if ink_type == InkType.MATTER else 0
	collision_mask = 0

	_array_mesh = ArrayMesh.new()
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.mesh = _array_mesh
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = INK_SHADER
	if ink_type == InkType.MATTER:
		_shader_mat.set_shader_parameter("core_color", Color(1.0, 0.98, 0.88, 1.0))
		_shader_mat.set_shader_parameter("edge_color", Color(1.0, 0.72, 0.28, 1.0))
		_shader_mat.set_shader_parameter("ember_color", Color(1.0, 0.44, 0.65, 1.0))
		_shader_mat.set_shader_parameter("glow_intensity", 2.55)
		_shader_mat.set_shader_parameter("is_repulsor", 0.0)
	else:
		_shader_mat.set_shader_parameter("core_color", Color(0.86, 1.0, 1.0, 1.0))
		_shader_mat.set_shader_parameter("edge_color", Color(0.12, 0.92, 1.0, 1.0))
		_shader_mat.set_shader_parameter("ember_color", Color(0.45, 0.48, 1.0, 1.0))
		_shader_mat.set_shader_parameter("glow_intensity", 2.45)
		_shader_mat.set_shader_parameter("is_repulsor", 1.0)

	_shader_mat.set_shader_parameter("evaporation", 0.0)
	_shader_mat.set_shader_parameter("bounce_flash", 0.0)
	_mesh_instance.material_override = _shader_mat
	add_child(_mesh_instance)


func add_point(world_pos: Vector3) -> float:
	var raw := Vector3(world_pos.x, world_pos.y, 0.0)
	if _points.is_empty():
		_points.append(raw)
		_cum.append(0.0)
		_widths.append(0.32 if ink_type == InkType.MATTER else 0.78)
		return 0.0

	var prev := _points[_points.size() - 1]
	# Mild smoothing eliminates noisy finger micro-jags so the curve rides smoothly
	var p := raw
	if _points.size() >= 2:
		var prev_dir := (prev - _points[_points.size() - 2]).normalized()
		var projected := prev + prev_dir * prev.distance_to(raw)
		p = raw.lerp(projected, 0.22)
		p.z = 0.0

	var seg_vec := p - prev
	var seg_len := seg_vec.length()
	if seg_len < 0.38:
		return 0.0

	var base_w := 0.34 if ink_type == InkType.MATTER else 0.82
	var dynamic_w := clampf(base_w * (1.2 - seg_len * 0.18), base_w * 0.72, base_w * 1.25)

	_points.append(p)
	_widths.append(dynamic_w)
	total_length += seg_len
	_cum.append(total_length)

	# Only Matter Ink builds solid physical colliders; Slipstream Ink is a non-solid boost field
	if ink_type == InkType.MATTER:
		_add_segment_collider(prev, p, seg_len)
	_rebuild_ribbon_mesh()
	return seg_len


func finish_stroke() -> void:
	is_drawing = false
	if _points.size() < 2 or total_length < 0.45:
		queue_free()


func detect_closed_loop() -> Dictionary:
	## Detects if a Matter Ink stroke forms a closed loop / circle (O gesture)
	## so InkManager can morph it into a Blue Singularity Well!
	var count := _points.size()
	if ink_type != InkType.MATTER or count < 6 or total_length < 3.0:
		return {"is_loop": false}

	var centroid := Vector3.ZERO
	for p in _points:
		centroid += p
	centroid /= float(count)
	centroid.z = 0.0

	var avg_r := 0.0
	for p in _points:
		avg_r += p.distance_to(centroid)
	avg_r /= float(count)
	if avg_r < 0.42:
		return {"is_loop": false}

	# Cumulative signed turning angle around consecutive stroke segments
	var total_turn := 0.0
	for i in range(1, count - 1):
		var d1 := (_points[i] - _points[i - 1])
		var d2 := (_points[i + 1] - _points[i])
		d1.z = 0.0
		d2.z = 0.0
		if d1.length_squared() < 0.001 or d2.length_squared() < 0.001:
			continue
		var a1 := atan2(d1.y, d1.x)
		var a2 := atan2(d2.y, d2.x)
		total_turn += wrapf(a2 - a1, -PI, PI)

	var end_dist := _points[0].distance_to(_points[count - 1])
	var is_closed := end_dist < maxf(avg_r * 2.15, total_length * 0.44)
	if absf(total_turn) >= 3.35 and is_closed:
		return {
			"is_loop": true,
			"center": centroid,
			"radius": avg_r,
		}
	return {"is_loop": false}


func get_point_count() -> int:
	return _points.size()


func get_tangent_and_u_near(world_pos: Vector3) -> Dictionary:
	## Returns smoothed unit tangent in the stroke's DRAWN order (start -> end),
	## normalized position u in [0.0, 1.0] along the stroke, and closest point.
	## Works identically for forward (+X), backward (-X), vertical, or curved lines.
	var count := _points.size()
	if count < 2:
		return {
			"tangent": Vector3.RIGHT,
			"u": 0.0,
			"closest": _points[0] if count == 1 else world_pos,
		}

	var query := Vector3(world_pos.x, world_pos.y, 0.0)
	var best_idx := 0
	var best_t := 0.0
	var best_pt := _points[0]
	var best_dist_sq := INF

	for i in range(count - 1):
		var a := _points[i]
		var b := _points[i + 1]
		var ab := b - a
		var ab_len_sq := ab.length_squared()
		var t := 0.0
		if ab_len_sq > 0.0001:
			t = clampf((query - a).dot(ab) / ab_len_sq, 0.0, 1.0)
		var closest := a + ab * t
		var d_sq := query.distance_squared_to(closest)
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_idx = i
			best_t = t
			best_pt = closest

	var start_i := maxi(0, best_idx - 1)
	var end_i := mini(count - 1, best_idx + 2)
	var tang := _points[end_i] - _points[start_i]
	tang.z = 0.0
	if tang.length_squared() < 0.0001:
		tang = _points[best_idx + 1] - _points[best_idx]
		tang.z = 0.0
	if tang.length_squared() < 0.0001:
		tang = Vector3.RIGHT
	else:
		tang = tang.normalized()

	var u := (float(best_idx) + best_t) / float(count - 1)
	return {
		"tangent": tang,
		"u": clampf(u, 0.0, 1.0),
		"closest": best_pt,
	}


func is_slipstream_active() -> bool:
	return ink_type == InkType.REPULSOR and not _collision_disabled and _points.size() >= 2


func sample_slipstream(world_pos: Vector3) -> Dictionary:
	## Samples this non-solid cyan Slipstream field at world_pos.
	## Returns tangent pointing strictly in the DRAWN direction (start -> end).
	var info := get_tangent_and_u_near(world_pos)
	var closest := info["closest"] as Vector3
	var query := Vector3(world_pos.x, world_pos.y, 0.0)
	var dist := query.distance_to(closest)
	return {
		"in_field": dist <= slipstream_radius,
		"dist": dist,
		"closest": closest,
		"tangent": info["tangent"] as Vector3,
		"u": float(info["u"]),
	}


## A gold stroke is a channel the ship rides, not a rail it has to land on.
func is_channel_live() -> bool:
	return ink_type == InkType.MATTER and not _collision_disabled and _points.size() >= 2


## Where world_pos sits against the channel: distance to it, arc length s of the closest
## point, the stroke's length, and the point `ahead` metres further along (past the end it
## carries on along the last direction, so the ship keeps heading out).
func channel_sample(world_pos: Vector3, ahead: float) -> Dictionary:
	var count := _points.size()
	var query := Vector3(world_pos.x, world_pos.y, 0.0)
	var best_i := 0
	var best_t := 0.0
	var best_d := INF
	for i in range(count - 1):
		var a := _points[i]
		var ab := _points[i + 1] - a
		var l2 := ab.length_squared()
		var t := 0.0
		if l2 > 0.0001:
			t = clampf((query - a).dot(ab) / l2, 0.0, 1.0)
		var d := query.distance_squared_to(a + ab * t)
		if d < best_d:
			best_d = d
			best_i = i
			best_t = t
	var s := lerpf(_cum[best_i], _cum[best_i + 1], best_t)
	var end_tan := (_points[count - 1] - _points[count - 2]).normalized()
	var start_d := query.distance_to(_points[0])
	return {
		"dist": sqrt(best_d),
		"closest": _points[best_i].lerp(_points[best_i + 1], best_t),
		"s": s,
		"length": total_length,
		"target": point_at(s + ahead),
		"end_tangent": end_tan,
		"start_dist": start_d,
	}


func point_at(s: float) -> Vector3:
	var count := _points.size()
	if s >= total_length:
		var end_tan := (_points[count - 1] - _points[count - 2]).normalized()
		return _points[count - 1] + end_tan * (s - total_length)
	if s <= 0.0:
		return _points[0]
	var i := _cum.bsearch(s) - 1
	i = clampi(i, 0, count - 2)
	var seg := _cum[i + 1] - _cum[i]
	var t := (s - _cum[i]) / seg if seg > 0.0001 else 0.0
	return _points[i].lerp(_points[i + 1], t)


func set_riding(on: bool) -> void:
	_riding = on


func get_closest_point_on_stroke(world_pos: Vector3) -> Vector3:
	return get_tangent_and_u_near(world_pos)["closest"] as Vector3


func trigger_bounce_pulse(hit_pos: Vector3, _normal: Vector3) -> void:
	last_bounce_time = GameClock.sec()
	_bounce_flash = 1.0
	if _fx_manager and _fx_manager.has_method("spawn_shockwave"):
		_fx_manager.spawn_shockwave(hit_pos, Color(0.22, 0.96, 1.0), 3.2, 0.36)
	if _fx_manager and _fx_manager.has_method("spawn_stardust_burst"):
		_fx_manager.spawn_stardust_burst(hit_pos, Color(0.35, 0.98, 1.0), 20, 7.2)


func can_bounce_now() -> bool:
	return GameClock.sec() - last_bounce_time > 0.42


func _process(delta: float) -> void:
	if _riding and _bounce_flash < 0.32:
		_bounce_flash = 0.32
	if _bounce_flash > 0.0:
		_bounce_flash = maxf(0.0, _bounce_flash - delta * 3.8)
		if _shader_mat:
			_shader_mat.set_shader_parameter("bounce_flash", _bounce_flash)

	age += delta * (0.35 if is_drawing else 1.0)
	if aimed and not is_drawing:
		_aim_left -= delta
		if _aim_left <= 0.0:
			aimed = false

	var evap_start := lifetime * 0.55
	var evap := clampf((age - evap_start) / (lifetime - evap_start), 0.0, 1.0)
	if _shader_mat:
		_shader_mat.set_shader_parameter("evaporation", evap)

	if evap > 0.15 and _points.size() >= 2:
		if not _played_evap_sfx and evap > 0.45 and _audio_manager and _audio_manager.has_method("play_sfx"):
			_played_evap_sfx = true
			_audio_manager.play_sfx("inkfade")

		_evap_spark_timer -= delta
		if _evap_spark_timer <= 0.0:
			_evap_spark_timer = 0.14
			var sample_pt := _points[randi() % _points.size()]
			var col := Color(1.0, 0.82, 0.4) if ink_type == InkType.MATTER else Color(0.32, 0.95, 1.0)
			if _fx_manager and _fx_manager.has_method("spawn_stardust_burst"):
				_fx_manager.spawn_stardust_burst(sample_pt, col, 4, 2.2)

	if not _collision_disabled and evap >= 0.86:
		_collision_disabled = true
		collision_layer = 0

	if age >= lifetime:
		queue_free()


func _add_segment_collider(a: Vector3, b: Vector3, seg_len: float) -> void:
	# Rounded CapsuleShape3D segments eliminate 90-degree box corners and jagged
	# segment seams, making running onto and across hand-drawn ink buttery smooth!
	var shape_node := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	var radius := 0.16 if ink_type == InkType.MATTER else 0.24
	cap.radius = radius
	cap.height = seg_len + radius * 2.0
	shape_node.shape = cap

	var mid := (a + b) * 0.5
	var dir := (b - a).normalized()
	shape_node.position = Vector3(mid.x, mid.y, 0.0)
	# CapsuleShape3D aligns along local +Y; rotate around Z so +Y points along dir
	var angle_z := atan2(dir.y, dir.x) - PI * 0.5
	shape_node.rotation = Vector3(0.0, 0.0, angle_z)
	add_child(shape_node)


func _rebuild_ribbon_mesh() -> void:
	var count := _points.size()
	if count < 2:
		return

	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	var accum_len: Array[float] = [0.0]
	for i in range(1, count):
		accum_len.append(accum_len[i - 1] + _points[i].distance_to(_points[i - 1]))
	var inv_total := 1.0 / maxf(accum_len[count - 1], 0.001)

	for pass_idx in range(2):
		var base_vert := vertices.size()
		for i in range(count):
			var p := _points[i]
			var tangent: Vector3
			if i == 0:
				tangent = (_points[1] - _points[0]).normalized()
			elif i == count - 1:
				tangent = (_points[count - 1] - _points[count - 2]).normalized()
			else:
				tangent = (_points[i + 1] - _points[i - 1]).normalized()

			var normal_xy := Vector3(-tangent.y, tangent.x, 0.0)
			var u := accum_len[i] * inv_total
			var taper := sin(clampf(u, 0.0, 1.0) * PI)
			taper = pow(maxf(taper, 0.08), 0.35)
			var half_w := _widths[i] * taper * clampf(1.0 + (view_scale - 1.0) * 0.6, 1.0, 2.2)

			var offset: Vector3
			if pass_idx == 0:
				offset = normal_xy * half_w
			else:
				offset = Vector3(0.0, 0.0, half_w * 0.65)

			vertices.append(p - offset)
			vertices.append(p + offset)
			uvs.append(Vector2(u, 0.0))
			uvs.append(Vector2(u, 1.0))

		for i in range(count - 1):
			var i0 := base_vert + i * 2
			var i1 := i0 + 1
			var i2 := i0 + 2
			var i3 := i0 + 3
			indices.append(i0)
			indices.append(i2)
			indices.append(i1)
			indices.append(i1)
			indices.append(i2)
			indices.append(i3)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	_array_mesh.clear_surfaces()
	_array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if _shader_mat:
		_shader_mat.set_shader_parameter("stroke_length", maxf(total_length, 1.0))
