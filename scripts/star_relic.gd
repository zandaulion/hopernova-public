class_name StarRelic
extends Area3D

## Rare collectible Star Relic tucked in high-interest / hazardous pockets of each cluster.
## Spend Star Relics in the Suit Upgrade Drawer to upgrade Fuel Tank, Jet Thruster,
## Starlight Brush, and Aegis Shield!

signal collected(relic_id: int, world_pos: Vector3)

## Something rare is here: a soft pink halo with a slowly turning star of light, and now and
## then a ring that spreads and fades. Seen from a screen away, but no beacon.
const LIGHT := Color(1.0, 0.45, 0.88)
const PING_EVERY_S := 2.8
static var _halo_tex: GradientTexture2D
static var _ring_tex: GradientTexture2D

var relic_id: int = -1
var _halo: MeshInstance3D
var _rays: Node3D
var _ping: MeshInstance3D
var _base_pos: Vector3 = Vector3.ZERO
var _visual: Node3D
var _light_t: float = 0.0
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
	_light_t = _phase # not all at the same beat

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
	_visual.scale = Vector3.ONE * 1.3
	_build_light()


func _build_light() -> void:
	if _halo_tex == null:
		_halo_tex = CollectLights.spot_texture()
		_ring_tex = CollectLights.spot_texture()
		var band := Gradient.new()
		band.offsets = PackedFloat32Array([0.0, 0.72, 0.88, 0.95, 1.0])
		band.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0)])
		_ring_tex.width = 128
		_ring_tex.height = 128
		_ring_tex.gradient = band
	_halo = _light_quad(_halo_tex, Vector2(3.8, 3.8), 0.28)
	add_child(_halo)
	_rays = Node3D.new()
	add_child(_rays)
	for size in [Vector2(4.6, 0.34), Vector2(0.34, 4.6)]:
		_rays.add_child(_light_quad(_halo_tex, size, 0.9))
	_ping = _light_quad(_ring_tex, Vector2(2.0, 2.0), 0.0)
	add_child(_ping)


func _light_quad(tex: Texture2D, size: Vector2, alpha: float) -> MeshInstance3D:
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = size
	quad.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = tex
	mat.albedo_color = Color(LIGHT, alpha)
	quad.material_override = mat
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return quad


func _update_light(delta: float) -> void:
	_light_t += delta
	# Zoomed out it shrinks less than the world does, so it still reads as a spark.
	var big := clampf(1.0 + (InkStroke.view_scale - 1.0) * 0.3, 1.0, 1.9)
	_halo.scale = Vector3.ONE * big * (1.0 + 0.12 * sin(_light_t * 2.2))
	_rays.scale = Vector3.ONE * big * (0.85 + 0.25 * sin(_light_t * 3.1))
	_rays.rotation.z = _light_t * 0.35
	var t := fposmod(_light_t, PING_EVERY_S) / 1.3
	_ping.visible = t < 1.0
	if _ping.visible:
		_ping.scale = Vector3.ONE * big * (0.6 + 2.2 * (1.0 - pow(1.0 - t, 2.0)))
		(_ping.material_override as StandardMaterial3D).albedo_color.a = 0.75 * (1.0 - t)


func _process(delta: float) -> void:
	if _collected:
		return
	_phase += delta * 2.5
	_update_light(delta)
	if _visual:
		_visual.rotation.y += delta * 2.2
		_visual.rotation.z = sin(_phase * 0.8) * 0.25

	if _magnet_target and is_instance_valid(_magnet_target) and _magnet_target.get("is_broken") != true:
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
