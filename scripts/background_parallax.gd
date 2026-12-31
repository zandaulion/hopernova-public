class_name BackgroundParallax
extends Node3D

## Seamless 2D omnidirectional 3D parallax cosmos (wraps in BOTH X and Y
## as you explore the closed toroidal universe in any direction!).

const BACKDROP_SHADER: Shader = preload("res://shaders/backdrop.gdshader")
const STAR_DUST_SHADER: Shader = preload("res://shaders/star_dust.gdshader")
## Painted nebulae per region (ClusterBiome order): assets/textures/backdrop_<name>.jpg.
const BACKDROP_NAMES := ["sanctuary", "amethyst", "crimson", "tempest", "clockwork"]
const BACKDROP_Z := -120.0 # about a tenth of the planets' on-screen speed at the default zoom
const STAR_DUST_Z := -40.0 # about a third
const CROSSFADE_TIME := 2.5
## Distant landmarks: painted cut-outs pinned to fixed spots of the universe, in front of
## the star dust and the nebula, so they drift past at about a sixth of the planets' speed.
const LANDMARK_Z := -90.0
## [image, x, y, height in world units, spin in rad/s]; each spot repeats every 980 like the map.
const LANDMARKS := [
	["giant", 560.0, 520.0, 46.0, 0.0], # in view from the start (490, 490)
	["galaxy", 310.0, 260.0, 40.0, 0.03],
	["moon", 60.0, 90.0, 30.0, -0.02],
	["comet", 820.0, 330.0, 26.0, 0.0],
	["galaxy", 150.0, 610.0, 34.0, -0.025],
	["giant", 420.0, 800.0, 38.0, 0.0],
	["moon", 700.0, 560.0, 26.0, 0.015],
	["comet", 900.0, 860.0, 24.0, 0.0],
	["pulsar", 640.0, 140.0, 32.0, 0.05],
	["rose", 60.0, 350.0, 30.0, 0.0],
	["pulsar", 240.0, 900.0, 28.0, -0.06],
	["rose", 720.0, 740.0, 26.0, 0.0],
]

var _camera_rig: Node3D
var _props: Array[Dictionary] = []
var _backdrop: MeshInstance3D
var _backdrop_mat: ShaderMaterial
var _star_dust: MeshInstance3D
var _backdrop_tex: Array = [] # Texture2D or null, by biome
var _biome := -1
var _fade := 0.0 # > 0 while crossfading to tex_b
var _landmarks: Array[Dictionary] = [] # {node, x, y, spin}


func initialize(cam_rig: Node3D) -> void:
	_camera_rig = cam_rig
	_build_backdrop()
	_build_landmarks()
	_spawn_initial_cosmos()


func _build_backdrop() -> void:
	for n in BACKDROP_NAMES:
		var path := "res://assets/textures/backdrop_%s.jpg" % n
		_backdrop_tex.append(load(path) if ResourceLoader.exists(path) else null)

	_backdrop = MeshInstance3D.new()
	_backdrop.name = "Backdrop"
	var quad := QuadMesh.new()
	quad.size = Vector2(800.0, 420.0) # covers the view at the farthest zoom
	_backdrop.mesh = quad
	_backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_backdrop_mat = ShaderMaterial.new()
	_backdrop_mat.shader = BACKDROP_SHADER
	# It writes no depth, so it sorts with the see-through layers: it has to come first of all.
	_backdrop_mat.render_priority = -4
	_backdrop.material_override = _backdrop_mat
	_backdrop.visible = false # until a region with a painting is set
	add_child(_backdrop)

	_star_dust = MeshInstance3D.new()
	_star_dust.name = "StarDust"
	var dq := QuadMesh.new()
	dq.size = Vector2(440.0, 230.0)
	_star_dust.mesh = dq
	_star_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dm := ShaderMaterial.new()
	dm.shader = STAR_DUST_SHADER
	dm.render_priority = -3 # over the nebula, behind the landmarks
	_star_dust.material_override = dm
	add_child(_star_dust)


func _build_landmarks() -> void:
	var mats := {}
	for spec in LANDMARKS:
		var img: String = spec[0]
		if not mats.has(img):
			var path := "res://assets/textures/landmark_%s.png" % img
			if not ResourceLoader.exists(path):
				continue
			var tex: Texture2D = load(path)
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_texture = tex
			# Dim and sky-tinted: far away, not a planet to reach. The globes are solid and drawn over
			# the star dust: stars shining through a planet look like a rendering fault.
			var globe := img in ["giant", "moon"]
			m.albedo_color = Color(0.40, 0.44, 0.55) if globe else Color(0.46, 0.5, 0.62, 0.85)
			m.render_priority = -2 if globe else -3
			m.disable_fog = true
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			mats[img] = m
		var mat: StandardMaterial3D = mats[img]
		var t: Texture2D = mat.albedo_texture
		var h: float = spec[3]
		var quad := QuadMesh.new()
		quad.size = Vector2(h * float(t.get_width()) / float(t.get_height()), h)
		var node := MeshInstance3D.new()
		node.name = "Landmark_%s" % img
		node.mesh = quad
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_landmarks.append({"node": node, "x": float(spec[1]), "y": float(spec[2]), "spin": float(spec[4])})


func _texture_for(biome: int) -> Texture2D:
	var t: Texture2D = null
	if biome >= 0 and biome < _backdrop_tex.size():
		t = _backdrop_tex[biome]
	if t == null:
		t = _backdrop_tex[0] # regions without their own painting borrow the first one
	return t


## Called every frame with the region the player is in; fades to its painting on a change.
func set_biome(biome: int) -> void:
	if biome == _biome:
		return
	var t := _texture_for(biome)
	if t == null:
		return
	if _biome == -1 or not _backdrop.visible:
		_backdrop_mat.set_shader_parameter("tex_a", t)
		_backdrop_mat.set_shader_parameter("tex_b", t)
		_backdrop_mat.set_shader_parameter("mix_t", 0.0)
		_backdrop.visible = true
		_fade = 0.0
	else:
		if _fade > 0.0:
			# Mid-fade: settle on what is showing most before starting the next fade.
			var cur := float(_backdrop_mat.get_shader_parameter("mix_t"))
			if cur > 0.5:
				_backdrop_mat.set_shader_parameter("tex_a", _backdrop_mat.get_shader_parameter("tex_b"))
		_backdrop_mat.set_shader_parameter("tex_b", t)
		_backdrop_mat.set_shader_parameter("mix_t", 0.0)
		_fade = 0.0001
	_biome = biome


func shift_for_wrap(shift: Vector3) -> void:
	for item in _props:
		var node: Node3D = item["node"]
		if is_instance_valid(node):
			node.position += shift


func _spawn_initial_cosmos() -> void:
	for item in _props:
		if is_instance_valid(item["node"]):
			item["node"].queue_free()
	_props.clear()

	var origin := _camera_rig.global_position if _camera_rig else Vector3.ZERO

	# 2. Distant drifting 3D asteroids (Meshy asteroid_bg.glb ready)
	for i in range(18):
		var rock := ModelLibrary.create_bg_asteroid_visual(randf_range(0.7, 2.2))
		rock.position = Vector3(origin.x + randf_range(-48.0, 48.0), origin.y + randf_range(-34.0, 34.0), randf_range(-26.0, -9.0))
		add_child(rock)
		_props.append({
			"node": rock,
			"span_x": 96.0,
			"span_y": 70.0,
			"spin": Vector3(randf_range(-0.5, 0.5), randf_range(-0.6, 0.6), randf_range(-0.4, 0.4)),
		})

	# 3. Floating parallax starlight motes
	var mote_mesh := SphereMesh.new()
	mote_mesh.radius = 0.09
	mote_mesh.height = 0.18
	mote_mesh.radial_segments = 6
	mote_mesh.rings = 4

	var gold_mat := StandardMaterial3D.new()
	gold_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold_mat.albedo_color = Color(1.0, 0.9, 0.65) * 2.4

	var cyan_mat := StandardMaterial3D.new()
	cyan_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cyan_mat.albedo_color = Color(0.45, 0.95, 1.0) * 2.4

	for i in range(44):
		var mote := MeshInstance3D.new()
		mote.mesh = mote_mesh
		mote.material_override = gold_mat if i % 2 == 0 else cyan_mat
		mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mote.position = Vector3(origin.x + randf_range(-38.0, 38.0), origin.y + randf_range(-26.0, 26.0), randf_range(-16.0, -3.5))
		add_child(mote)
		_props.append({
			"node": mote,
			"span_x": 78.0,
			"span_y": 54.0,
			"spin": Vector3.ZERO,
		})


func _process(delta: float) -> void:
	if _camera_rig == null or not is_instance_valid(_camera_rig):
		return
	var cam_x := _camera_rig.global_position.x
	var cam_y := _camera_rig.global_position.y

	# The far layers follow the camera; their shaders pin the pictures to world space.
	var cam3d: Camera3D = _camera_rig.get_camera() if _camera_rig.has_method("get_camera") else null
	var follow := cam3d.global_position if cam3d else _camera_rig.global_position
	_backdrop.global_position = Vector3(follow.x, follow.y, BACKDROP_Z)
	_star_dust.global_position = Vector3(follow.x, follow.y, STAR_DUST_Z)
	if _fade > 0.0:
		_fade = minf(1.0, _fade + delta / CROSSFADE_TIME)
		_backdrop_mat.set_shader_parameter("mix_t", _fade)
		if _fade >= 1.0:
			_backdrop_mat.set_shader_parameter("tex_a", _backdrop_mat.get_shader_parameter("tex_b"))
			_backdrop_mat.set_shader_parameter("mix_t", 0.0)
			_fade = 0.0
	# Each landmark sits at the copy of its spot nearest the camera, so a wrap never moves it.
	var uw := UniverseManager.UNIVERSE_W
	var uh := UniverseManager.UNIVERSE_H
	# A small torus repeats them every few hundred metres: show only the first few there.
	var shown := _landmarks.size() if uw >= 600.0 else 3
	for li in _landmarks.size():
		var lm: Dictionary = _landmarks[li]
		var n: MeshInstance3D = lm["node"]
		n.visible = li < shown
		var lx: float = lm["x"]
		var ly: float = lm["y"]
		lx += uw * roundf((follow.x - lx) / uw)
		ly += uh * roundf((follow.y - ly) / uh)
		n.global_position = Vector3(lx, ly, LANDMARK_Z)
		var spin: float = lm["spin"]
		if spin != 0.0:
			n.rotate_z(spin * delta)
	# The props fill a fixed patch around the camera; zoomed far out its edges would show.
	var show_props := _camera_rig.global_position.z < 40.0
	for item in _props:
		var node: Node3D = item["node"]
		if not is_instance_valid(node):
			continue
		node.visible = show_props
		var spin: Vector3 = item["spin"]
		if spin != Vector3.ZERO:
			node.rotate_x(spin.x * delta)
			node.rotate_y(spin.y * delta)
			node.rotate_z(spin.z * delta)

		var sx: float = item["span_x"]
		var sy: float = item["span_y"]
		if node.position.x < cam_x - sx * 0.5:
			node.position.x += sx
		elif node.position.x > cam_x + sx * 0.5:
			node.position.x -= sx
		if node.position.y < cam_y - sy * 0.5:
			node.position.y += sy
		elif node.position.y > cam_y + sy * 0.5:
			node.position.y -= sy
