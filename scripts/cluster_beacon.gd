class_name ClusterBeacon
extends Area3D

## Hero Landmark inside every planet cluster!
## Touching it (or circling a Blue Singularity around it!) awakens the cluster:
## ignites its starlight spire, draws a Constellation Line on the Star Map,
## refills Jet Fuel to 100%, and permanently unlocks a Warp Waypoint!

signal awakened(cluster_id: int, world_pos: Vector3)
## Emitted whenever the astronaut touches an already-awakened beacon (bank relics, repair suit).
signal touched(cluster_id: int, world_pos: Vector3)

var cluster_id: int = -1
## Lit for this player: touching it banks relics instead of asking to awaken it.
var is_awakened: bool = false
## Who holds it (Factions id). In a match a rival's beacon glows in their colour and can be
## taken by touching it.
var owner_id: int = Factions.NONE

var _base_pos: Vector3 = Vector3.ZERO
var _spire_mat: StandardMaterial3D
var _ring_outer: MeshInstance3D
var _ring_inner: MeshInstance3D
var _beam: MeshInstance3D
var _phase: float = 0.0
var _halo: MeshInstance3D
var _halo_mat: StandardMaterial3D
var _label: Label3D
var _visual_root: Node3D
const BASE_ZOOM := 18.6
var _ink_manager: InkManager
const DARK_COLOR := Color(0.45, 0.8, 1.0)


func setup(cid: int, pos: Vector3, already_awakened: bool, ink_mgr: InkManager = null) -> void:
	cluster_id = cid
	position = Vector3(pos.x, pos.y, 0.0)
	_base_pos = position
	is_awakened = already_awakened
	_ink_manager = ink_mgr

	# Layer 5 (Collectibles), Mask = Player (1)
	collision_layer = 16
	collision_mask = 1
	monitoring = true
	monitorable = false

	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.65
	col.shape = sphere
	add_child(col)

	if already_awakened:
		owner_id = Factions.me
	_build_visual()
	_apply_visual_state()
	body_entered.connect(_on_body_entered)


func reanchor_position(new_pos: Vector3) -> void:
	_base_pos = Vector3(new_pos.x, new_pos.y, 0.0)
	position = Vector3(_base_pos.x, _base_pos.y + sin(_phase) * 0.2, 0.0)


func get_base_pos() -> Vector3:
	return _base_pos


func _build_visual() -> void:
	# Everything visual hangs off one node, so it can grow when the camera zooms out.
	_visual_root = Node3D.new()
	add_child(_visual_root)

	# A wide pulsing halo round the beacon, so it reads from far away.
	_halo = MeshInstance3D.new()
	var ht := TorusMesh.new()
	ht.inner_radius = 2.3
	ht.outer_radius = 2.6
	ht.rings = 48
	ht.ring_segments = 4
	_halo.mesh = ht
	_halo.rotation.x = PI * 0.5
	_halo_mat = StandardMaterial3D.new()
	_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo.material_override = _halo_mat
	_visual_root.add_child(_halo)

	# "★ BEACON" in screen-sized letters while it is not yours.
	_label = Label3D.new()
	_label.text = I18n.k("★ BEACON")
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.fixed_size = true
	_label.pixel_size = 0.0011
	_label.font_size = 40
	_label.outline_size = 12
	_label.outline_modulate = Color(0.0, 0.01, 0.05, 0.9)
	_label.no_depth_test = true
	_label.position = Vector3(0.0, 2.4, 0.4)
	add_child(_label)

	# Sculpted tall diamond obelisk spire
	var spire := MeshInstance3D.new()
	var prism := CylinderMesh.new()
	prism.top_radius = 0.02
	prism.bottom_radius = 0.42
	prism.height = 1.85
	prism.radial_segments = 6
	spire.mesh = prism
	spire.position = Vector3(0.0, 0.55, 0.0)
	_spire_mat = StandardMaterial3D.new()
	_spire_mat.albedo_color = Color(0.75, 0.85, 1.0)
	_spire_mat.roughness = 0.2
	_spire_mat.metallic = 0.65
	_spire_mat.emission_enabled = true
	spire.material_override = _spire_mat
	_visual_root.add_child(spire)

	# Lower inverted crystal tip
	var tip := MeshInstance3D.new()
	var t_mesh := CylinderMesh.new()
	t_mesh.top_radius = 0.42
	t_mesh.bottom_radius = 0.02
	t_mesh.height = 0.85
	t_mesh.radial_segments = 6
	tip.mesh = t_mesh
	tip.position = Vector3(0.0, -0.78, 0.0)
	tip.material_override = _spire_mat
	_visual_root.add_child(tip)

	# Dual orbiting calligraphy rings
	_ring_outer = MeshInstance3D.new()
	var t1 := TorusMesh.new()
	t1.inner_radius = 1.15
	t1.outer_radius = 1.24
	t1.rings = 28
	t1.ring_segments = 6
	_ring_outer.mesh = t1
	_ring_outer.material_override = _spire_mat
	_visual_root.add_child(_ring_outer)

	_ring_inner = MeshInstance3D.new()
	var t2 := TorusMesh.new()
	t2.inner_radius = 0.78
	t2.outer_radius = 0.85
	t2.rings = 24
	t2.ring_segments = 6
	_ring_inner.mesh = t2
	_ring_inner.material_override = _spire_mat
	_visual_root.add_child(_ring_inner)

	# Vertical starlight beacon pillar (visible once awakened!)
	_beam = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.16
	cyl.bottom_radius = 0.48
	cyl.height = 14.0
	cyl.radial_segments = 10
	_beam.mesh = cyl
	_beam.position = Vector3(0.0, 7.2, -0.1)
	var b_mat := StandardMaterial3D.new()
	b_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	b_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	b_mat.albedo_color = Color(1.0, 0.86, 0.38, 0.42) * 2.0
	b_mat.albedo_color.a = 0.42
	_beam.material_override = b_mat
	_visual_root.add_child(_beam)


func set_holder(owner: int) -> void:
	owner_id = owner
	_apply_visual_state()


func _apply_visual_state() -> void:
	if _spire_mat == null:
		return
	var lit := is_awakened or owner_id != Factions.NONE
	var col := Factions.color_of(owner_id if owner_id != Factions.NONE else Factions.me) if lit else DARK_COLOR
	if _halo_mat:
		_halo_mat.albedo_color = Color(col.r, col.g, col.b, 0.5)
	if _label:
		# Yours needs no reminder; a dark or rival beacon does.
		_label.visible = not is_awakened
		_label.text = I18n.t("★ BEACON") if owner_id == Factions.NONE else I18n.t("★ BEACON  (TAKE IT!)")
		_label.modulate = col.lerp(Color.WHITE, 0.25)
	if _beam:
		# A dark beacon shows its pillar too, fainter, so it can be found.
		_beam.visible = true
		var bm := _beam.material_override as StandardMaterial3D
		if bm:
			var a := 0.42 if lit else 0.22
			bm.albedo_color = Color(col.r * 2.0, col.g * 2.0, col.b * 2.0, a)
	if lit:
		_spire_mat.albedo_color = col.lerp(Color.WHITE, 0.6)
		_spire_mat.emission = col
		_spire_mat.emission_energy_multiplier = 2.6
	else:
		_spire_mat.albedo_color = Color(0.48, 0.65, 1.0)
		_spire_mat.emission = Color(0.32, 0.76, 1.0)
		_spire_mat.emission_energy_multiplier = 1.5


func _process(delta: float) -> void:
	_phase += delta * (2.6 if is_awakened else 1.6)
	position.y = _base_pos.y + sin(_phase) * 0.22
	# Grow with the zoom (up to 2x), like the ship, and pulse the halo while it is not yours.
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam and _visual_root:
		var zs := clampf(absf(cam.global_position.z - global_position.z) / BASE_ZOOM, 1.0, 3.5)
		_visual_root.scale = Vector3.ONE * clampf(1.0 + (zs - 1.0) * 0.5, 1.0, 2.0)
	if _halo:
		if is_awakened:
			_halo.scale = Vector3.ONE
			_halo_mat.albedo_color.a = 0.28
		else:
			var t := fmod(_phase * 0.5, 1.0)
			_halo.scale = Vector3.ONE * (0.8 + t * 0.9)
			_halo_mat.albedo_color.a = 0.75 * (1.0 - t)
	if _ring_outer:
		_ring_outer.rotate_y(delta * (1.8 if is_awakened else 0.7))
		_ring_outer.rotate_x(delta * 0.5)
	if _ring_inner:
		_ring_inner.rotate_z(delta * (-2.2 if is_awakened else -0.9))
		_ring_inner.rotate_y(delta * 0.9)

	# Allow awakening a Beacon by drawing a Blue Singularity Loop around it too!
	if not is_awakened and _ink_manager and is_instance_valid(_ink_manager):
		for w in _ink_manager.get_own_singularities():
			if Vector2(w.position.x - position.x, w.position.y - position.y).length() < 3.6:
				_trigger_awaken()
				break


func _on_body_entered(body: Node3D) -> void:
	if not (body is AstronautController):
		return
	if is_awakened:
		touched.emit(cluster_id, global_position)
	else:
		_trigger_awaken()


func _trigger_awaken() -> void:
	if is_awakened:
		return
	is_awakened = true
	_apply_visual_state()
	awakened.emit(cluster_id, global_position)
