class_name ModelLibrary
extends RefCounted

## Auto-loads Meshy.ai exported .glb models from res://assets/models/ when available,
## and falls back to vibrant stylized multi-part 3D procedural meshes so the game
## looks polished out-of-the-box and upgrades seamlessly when Meshy assets are added.

enum PlanetTheme {
	AMETHYST_CRYSTAL,
	CERULEAN_ICE,
	GILDED_RINGED,
	SOLAR_AMBER,
	CRIMSON_DWARF,
}

const PLANET_SURFACE_SHADER: Shader = preload("res://shaders/planet_surface.gdshader")
const PLANET_RING_SHADER: Shader = preload("res://shaders/planet_ring.gdshader")

const MODEL_PATHS := {
	"astronaut": "res://assets/models/astronaut.glb",
	"ship": "res://assets/models/ship.glb",
	"planet_0": "res://assets/models/planet_crystal.glb",
	"planet_1": "res://assets/models/planet_ice.glb",
	"planet_2": "res://assets/models/planet_ringed.glb",
	"planet_3": "res://assets/models/planet_amber.glb",
	"planet_4": "res://assets/models/planet_crimson.glb",
	"star_orb": "res://assets/models/star_orb.glb",
	"asteroid_bg": "res://assets/models/asteroid_bg.glb",
}


static func try_load_glb(asset_key: String, target_diameter: float, y_bottom_aligned: bool = false) -> Node3D:
	return _load_glb_path(MODEL_PATHS.get(asset_key, ""), asset_key, target_diameter, y_bottom_aligned)


static func _load_glb_path(path: String, asset_key: String, target_diameter: float, y_bottom_aligned: bool) -> Node3D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var res := ResourceLoader.load(path)
	if not (res is PackedScene):
		return null
	var instance := (res as PackedScene).instantiate()
	if not (instance is Node3D):
		instance.queue_free()
		return null

	var wrapper := Node3D.new()
	wrapper.name = "MeshyModel_" + asset_key
	wrapper.add_child(instance)
	_normalize_model_bounds(instance as Node3D, target_diameter, y_bottom_aligned)
	return wrapper


static func _normalize_model_bounds(root: Node3D, target_size: float, y_bottom_aligned: bool) -> void:
	var aabb := _compute_combined_aabb(root)
	if aabb.size.length_squared() < 0.0001:
		return
	var max_dim := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
	if max_dim <= 0.0001:
		return
	var scale_factor := target_size / max_dim
	root.scale = Vector3.ONE * scale_factor
	var center := aabb.get_center() * scale_factor
	if y_bottom_aligned:
		root.position = Vector3(-center.x, -aabb.position.y * scale_factor, -center.z)
	else:
		root.position = -center


static func _compute_combined_aabb(node: Node3D) -> AABB:
	var result := AABB()
	var has_any := false
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is MeshInstance3D:
			var mi := current as MeshInstance3D
			var local_aabb := mi.get_aabb()
			var xf := _relative_transform(node, mi)
			var transformed := xf * local_aabb
			if not has_any:
				result = transformed
				has_any = true
			else:
				result = result.merge(transformed)
		for child in current.get_children():
			stack.append(child)
	return result


static func _relative_transform(ancestor: Node3D, desc: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = desc
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func create_ship_visual(ship_id: String = ShipCatalog.DEFAULT) -> Dictionary:
	# Returns { "root": Node3D, "is_meshy": bool, "nozzle": Vector3 }.
	# The ship's nose points +X, its cockpit +Y; it is centred on the origin.
	# Every model is 1.6 m along its longest side, turned by its catalogue yaw so the nose
	# faces +X. The shuttle's nozzle was measured; the others' sits at the tail's centre.
	if not ShipCatalog.is_known(ship_id):
		ship_id = ShipCatalog.DEFAULT
	var meshy := _load_glb_path(ShipCatalog.path_of(ship_id), "ship_" + ship_id, 1.6, false)
	if meshy == null and ship_id != ShipCatalog.DEFAULT:
		return create_ship_visual(ShipCatalog.DEFAULT)
	if meshy != null:
		meshy.rotation.y = ShipCatalog.yaw_of(ship_id)
		var box := Transform3D(meshy.basis, Vector3.ZERO) * _compute_combined_aabb(meshy)
		if ship_id == ShipCatalog.DEFAULT:
			return {"root": meshy, "is_meshy": true, "nozzle": Vector3(-0.7, -0.08, 0.0), "bottom": box.position.y}
		var nozzle := Vector3(box.position.x + 0.06, box.get_center().y, 0.0)
		return {"root": meshy, "is_meshy": true, "nozzle": nozzle, "bottom": box.position.y}

	var root := Node3D.new()
	root.name = "ProceduralShip"
	# Kept mid-grey: the scene's bloom turns anything near white into a blob.
	var hull_mat := _make_pbr_mat(Color(0.58, 0.63, 0.74), 0.45, 0.6)
	var dark_mat := _make_pbr_mat(Color(0.1, 0.12, 0.26), 0.5, 0.5)
	var glass_mat := _make_emissive_mat(Color(0.2, 0.7, 0.9), Color(0.25, 0.85, 1.0), 1.1, 0.08, 0.2)
	var accent_mat := _make_emissive_mat(Color(1.0, 0.7, 0.3), Color(1.0, 0.62, 0.2), 1.2, 0.3, 0.3)

	# Fuselage: a capsule along X with a cone nose.
	var body := MeshInstance3D.new()
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.2
	body_mesh.height = 0.95
	body.mesh = body_mesh
	body.material_override = hull_mat
	body.rotation.z = PI * 0.5
	body.scale = Vector3(1.0, 1.0, 0.85)
	root.add_child(body)

	var nose := MeshInstance3D.new()
	var nose_mesh := CylinderMesh.new()
	nose_mesh.top_radius = 0.0
	nose_mesh.bottom_radius = 0.15
	nose_mesh.height = 0.36
	nose.mesh = nose_mesh
	nose.material_override = accent_mat
	nose.rotation.z = -PI * 0.5
	nose.position = Vector3(0.55, -0.01, 0.0)
	root.add_child(nose)

	# Cockpit bubble on top, toward the nose.
	var canopy := MeshInstance3D.new()
	var canopy_mesh := SphereMesh.new()
	canopy_mesh.radius = 0.16
	canopy_mesh.height = 0.32
	canopy.mesh = canopy_mesh
	canopy.material_override = glass_mat
	canopy.position = Vector3(0.17, 0.13, 0.0)
	canopy.scale = Vector3(1.5, 0.85, 0.9)
	root.add_child(canopy)

	# Swept wings, left and right, with glowing tips.
	for side in [-1.0, 1.0]:
		var wing := MeshInstance3D.new()
		var wing_mesh := BoxMesh.new()
		wing_mesh.size = Vector3(0.46, 0.05, 0.62)
		wing.mesh = wing_mesh
		wing.material_override = dark_mat
		wing.position = Vector3(-0.12, -0.05, side * 0.36)
		wing.rotation.y = side * 0.45
		root.add_child(wing)
		var tip := MeshInstance3D.new()
		var tip_mesh := BoxMesh.new()
		tip_mesh.size = Vector3(0.3, 0.07, 0.06)
		tip.mesh = tip_mesh
		tip.material_override = accent_mat
		tip.position = Vector3(-0.26, -0.05, side * 0.64)
		root.add_child(tip)

	# Tail fin: the side-view silhouette.
	var fin := MeshInstance3D.new()
	var fin_mesh := BoxMesh.new()
	fin_mesh.size = Vector3(0.3, 0.3, 0.04)
	fin.mesh = fin_mesh
	fin.material_override = dark_mat
	fin.position = Vector3(-0.38, 0.2, 0.0)
	fin.rotation.z = -0.55
	root.add_child(fin)

	# Engine bell at the back.
	var bell := MeshInstance3D.new()
	var bell_mesh := CylinderMesh.new()
	bell_mesh.top_radius = 0.13
	bell_mesh.bottom_radius = 0.18
	bell_mesh.height = 0.18
	bell.mesh = bell_mesh
	bell.material_override = dark_mat
	bell.rotation.z = PI * 0.5
	bell.position = Vector3(-0.6, 0.0, 0.0)
	root.add_child(bell)

	return {"root": root, "is_meshy": false, "nozzle": Vector3(-0.7, 0.0, 0.0), "bottom": -0.3}


static func create_astronaut_visual() -> Dictionary:
	# Returns { "root": Node3D, "is_meshy": bool, "limbs": Dictionary }
	var meshy := try_load_glb("astronaut", 1.55, true)
	if meshy != null:
		# Face +X direction (Meshy humanoids typically face +Z or -Z; rotate to +X)
		meshy.rotation.y = PI * 0.5
		return {
			"root": meshy,
			"is_meshy": true,
			"limbs": {},
		}

	var root := Node3D.new()
	root.name = "ProceduralAstronaut"

	var suit_mat := _make_pbr_mat(Color(0.93, 0.95, 1.0), 0.28, 0.15)
	var trim_mat := _make_pbr_mat(Color(0.14, 0.18, 0.36), 0.35, 0.45)
	var visor_mat := _make_emissive_mat(Color(1.0, 0.8, 0.32), Color(1.0, 0.72, 0.22), 2.3, 0.1, 0.85)
	var accent_mat := _make_emissive_mat(Color(0.32, 0.95, 1.0), Color(0.25, 0.92, 1.0), 2.8, 0.2, 0.3)

	# Torso
	var torso := MeshInstance3D.new()
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.24
	torso_mesh.height = 0.62
	torso.mesh = torso_mesh
	torso.material_override = suit_mat
	torso.position = Vector3(0.0, 0.72, 0.0)
	root.add_child(torso)

	# Chest starlight core badge
	var badge := MeshInstance3D.new()
	var badge_mesh := BoxMesh.new()
	badge_mesh.size = Vector3(0.08, 0.12, 0.18)
	badge.mesh = badge_mesh
	badge.material_override = accent_mat
	badge.position = Vector3(0.22, 0.78, 0.0)
	root.add_child(badge)

	# Helmet
	var helmet := MeshInstance3D.new()
	var helmet_mesh := SphereMesh.new()
	helmet_mesh.radius = 0.29
	helmet_mesh.height = 0.58
	helmet.mesh = helmet_mesh
	helmet.material_override = suit_mat
	helmet.position = Vector3(0.03, 1.18, 0.0)
	root.add_child(helmet)

	# Glowing Golden Visor (faces +X)
	var visor := MeshInstance3D.new()
	var visor_mesh := SphereMesh.new()
	visor_mesh.radius = 0.24
	visor_mesh.height = 0.38
	visor.mesh = visor_mesh
	visor.material_override = visor_mat
	visor.position = Vector3(0.16, 1.19, 0.0)
	visor.scale = Vector3(0.85, 0.9, 1.05)
	root.add_child(visor)

	# Jetpack
	var pack := MeshInstance3D.new()
	var pack_mesh := BoxMesh.new()
	pack_mesh.size = Vector3(0.22, 0.42, 0.34)
	pack.mesh = pack_mesh
	pack.material_override = trim_mat
	pack.position = Vector3(-0.26, 0.78, 0.0)
	root.add_child(pack)

	# Dual jetpack glow nozzles
	for z_sign in [-1.0, 1.0]:
		var nozzle := MeshInstance3D.new()
		var n_mesh := CylinderMesh.new()
		n_mesh.top_radius = 0.055
		n_mesh.bottom_radius = 0.08
		n_mesh.height = 0.14
		nozzle.mesh = n_mesh
		nozzle.material_override = accent_mat
		nozzle.position = Vector3(-0.28, 0.54, z_sign * 0.1)
		root.add_child(nozzle)

	# Articulated Limbs
	var limbs := {}
	var leg_offsets := {"left_leg": 0.11, "right_leg": -0.11}
	for leg_name in leg_offsets.keys():
		var pivot := Node3D.new()
		pivot.name = leg_name
		pivot.position = Vector3(0.0, 0.44, leg_offsets[leg_name])
		var leg := MeshInstance3D.new()
		var lm := CapsuleMesh.new()
		lm.radius = 0.085
		lm.height = 0.42
		leg.mesh = lm
		leg.material_override = suit_mat
		leg.position = Vector3(0.0, -0.18, 0.0)
		pivot.add_child(leg)

		var boot := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.22, 0.11, 0.14)
		boot.mesh = bm
		boot.material_override = trim_mat
		boot.position = Vector3(0.04, -0.38, 0.0)
		pivot.add_child(boot)

		var sole := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.23, 0.03, 0.15)
		sole.mesh = sm
		sole.material_override = accent_mat
		sole.position = Vector3(0.04, -0.43, 0.0)
		pivot.add_child(sole)

		root.add_child(pivot)
		limbs[leg_name] = pivot

	var arm_offsets := {"left_arm": 0.27, "right_arm": -0.27}
	for arm_name in arm_offsets.keys():
		var pivot := Node3D.new()
		pivot.name = arm_name
		pivot.position = Vector3(0.0, 0.9, arm_offsets[arm_name])
		var arm := MeshInstance3D.new()
		var am := CapsuleMesh.new()
		am.radius = 0.07
		am.height = 0.36
		arm.mesh = am
		arm.material_override = suit_mat
		arm.position = Vector3(0.0, -0.15, 0.0)
		pivot.add_child(arm)
		root.add_child(pivot)
		limbs[arm_name] = pivot

	return {
		"root": root,
		"is_meshy": false,
		"limbs": limbs,
	}


static func get_theme_palette(theme: int) -> Dictionary:
	match theme:
		PlanetTheme.AMETHYST_CRYSTAL:
			return {
				"base": Color(0.16, 0.10, 0.32),
				"accent": Color(0.86, 0.38, 1.0),
				"rim": Color(0.75, 0.42, 1.0),
				"ring": Color(0.78, 0.48, 1.0),
			}
		PlanetTheme.CERULEAN_ICE:
			return {
				"base": Color(0.08, 0.20, 0.34),
				"accent": Color(0.28, 0.94, 1.0),
				"rim": Color(0.32, 0.9, 1.0),
				"ring": Color(0.35, 0.92, 1.0),
			}
		PlanetTheme.GILDED_RINGED:
			return {
				"base": Color(0.12, 0.13, 0.28),
				"accent": Color(1.0, 0.78, 0.36),
				"rim": Color(1.0, 0.82, 0.42),
				"ring": Color(1.0, 0.82, 0.44),
			}
		PlanetTheme.CRIMSON_DWARF:
			return {
				"base": Color(0.24, 0.05, 0.09),
				"accent": Color(1.0, 0.22, 0.18),
				"rim": Color(1.0, 0.32, 0.22),
				"ring": Color(1.0, 0.28, 0.22),
			}
		_:
			return {
				"base": Color(0.24, 0.14, 0.20),
				"accent": Color(1.0, 0.56, 0.32),
				"rim": Color(1.0, 0.62, 0.36),
				"ring": Color(1.0, 0.66, 0.38),
			}


## Painted planet surfaces: assets/textures/planet_<name>_<n>.jpg (2:1, wraps a sphere) and an
## optional planet_<name>_<n>_glow.jpg emission map. Indexed by PlanetTheme.
const PLANET_TEX_NAMES := ["crystal", "ice", "ringed", "amber", "crimson"]
static var _planet_tex_cache: Dictionary = {}


static func _planet_textures(theme: int) -> Array:
	## [[albedo, glow_or_null], ...] for every variant on disk; cached per theme.
	if _planet_tex_cache.has(theme):
		return _planet_tex_cache[theme]
	var found: Array = []
	var tname: String = PLANET_TEX_NAMES[theme % PLANET_TEX_NAMES.size()]
	for v in range(6):
		var base := "res://assets/textures/planet_%s_%d" % [tname, v]
		if not ResourceLoader.exists(base + ".jpg"):
			break
		var glow: Texture2D = null
		if ResourceLoader.exists(base + "_glow.jpg"):
			glow = load(base + "_glow.jpg")
		found.append([load(base + ".jpg"), glow])
	_planet_tex_cache[theme] = found
	return found


static func create_planetoid_visual(theme: int, radius: float) -> Node3D:
	var key := "planet_%d" % (theme % 5)
	var meshy := try_load_glb(key, radius * 2.0, false)
	if meshy != null:
		return meshy

	var palette := get_theme_palette(theme)
	var root := Node3D.new()
	root.name = "ProceduralPlanetoid"

	# Core sphere with subtle stylized facets
	var core := MeshInstance3D.new()
	core.name = "Core"
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 24
	sphere.rings = 14
	core.mesh = sphere
	core.material_override = _make_pbr_mat(palette["base"], 0.62, 0.25)
	root.add_child(core)

	var rng := RandomNumberGenerator.new()
	rng.seed = int(radius * 1000.0) + theme * 97

	var painted := _planet_textures(theme)
	if not painted.is_empty():
		var pick: Array = painted[rng.randi_range(0, painted.size() - 1)]
		sphere.radial_segments = 56 # a round outline, close up too
		sphere.rings = 28
		# A shader rather than a StandardMaterial3D so Planetoid can drain the colour from
		# unowned planets (saturation / brightness).
		var m := ShaderMaterial.new()
		m.shader = PLANET_SURFACE_SHADER
		m.set_shader_parameter("albedo_tex", pick[0])
		# Each planet gets its own shade, so neighbours sharing a painting don't look copied.
		var shade := rng.randf_range(0.82, 1.12)
		m.set_shader_parameter("albedo_color", Color(shade * rng.randf_range(0.94, 1.06), shade, shade * rng.randf_range(0.94, 1.06)))
		if pick[1] != null:
			m.set_shader_parameter("emission_tex", pick[1])
			m.set_shader_parameter("emission_energy", rng.randf_range(1.4, 2.0))
		core.material_override = m

	var accent_mat := _make_emissive_mat(palette["accent"], palette["accent"], 1.35, 0.25, 0.35)
	var crater_mat := _make_pbr_mat((palette["base"] as Color).darkened(0.35), 0.75, 0.15)

	# Decorative surface crystals / glowing landmarks (purely visual, small protrusion).
	# A painted surface has its own craters and cracks; only crystal worlds keep their spires.
	var feature_count := 8 if theme == PlanetTheme.AMETHYST_CRYSTAL else 6
	if not painted.is_empty() and theme != PlanetTheme.AMETHYST_CRYSTAL:
		feature_count = 0
	for i in range(feature_count):
		var theta := rng.randf_range(0.0, TAU)
		var phi := rng.randf_range(-1.15, 1.15)
		var dir := Vector3(cos(phi) * cos(theta), sin(phi), cos(phi) * sin(theta)).normalized()
		if theme == PlanetTheme.AMETHYST_CRYSTAL or theme == PlanetTheme.CERULEAN_ICE:
			var spire := MeshInstance3D.new()
			var prism := CylinderMesh.new()
			prism.top_radius = 0.0
			prism.bottom_radius = radius * rng.randf_range(0.08, 0.15)
			prism.height = radius * rng.randf_range(0.24, 0.44)
			prism.radial_segments = 5
			spire.mesh = prism
			spire.material_override = accent_mat
			spire.position = dir * (radius * 0.96)
			spire.quaternion = Quaternion(Vector3.UP, dir)
			root.add_child(spire)
		else:
			# Crater rim torus
			var crater := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = radius * rng.randf_range(0.11, 0.18)
			torus.outer_radius = torus.inner_radius * 1.48
			torus.rings = 12
			torus.ring_segments = 8
			crater.mesh = torus
			crater.material_override = crater_mat if i % 2 == 0 else accent_mat
			crater.position = dir * (radius * 0.95)
			crater.quaternion = Quaternion(Vector3.UP, dir)
			root.add_child(crater)

	# Gilded planetoid gets a delicate tilted translucent gold ring. Its shader keeps ships
	# drawn over it (planet_ring.gdshader); Planetoid greys it by the name "GoldRing".
	if theme == PlanetTheme.GILDED_RINGED:
		var sat_ring := MeshInstance3D.new()
		sat_ring.name = "GoldRing"
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = radius * 1.36
		ring_mesh.outer_radius = radius * 1.48
		ring_mesh.rings = 96 # its depth is set at each vertex
		ring_mesh.ring_segments = 8
		sat_ring.mesh = ring_mesh
		sat_ring.scale = Vector3(1.0, 0.06, 1.0)
		sat_ring.rotation_degrees = Vector3(68.0, 22.0, -18.0)
		sat_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ring_mat := ShaderMaterial.new()
		ring_mat.shader = PLANET_RING_SHADER
		var gold: Color = palette["accent"]
		ring_mat.set_shader_parameter("ring_color", Color(gold.r, gold.g, gold.b, 0.72))
		ring_mat.set_shader_parameter("emission_color", gold)
		ring_mat.set_shader_parameter("planet_radius", radius)
		sat_ring.material_override = ring_mat
		root.add_child(sat_ring)

	return root


static func create_star_orb_visual() -> Node3D:
	var meshy := try_load_glb("star_orb", 0.95, false)
	if meshy != null:
		return meshy

	var root := Node3D.new()
	root.name = "ProceduralStarOrb"

	var core_mat := _make_emissive_mat(Color(1.0, 0.95, 0.72), Color(1.0, 0.82, 0.34), 3.4, 0.1, 0.2)
	var halo_mat := _make_emissive_mat(Color(0.45, 0.95, 1.0), Color(0.35, 0.9, 1.0), 2.4, 0.15, 0.2)

	var core := MeshInstance3D.new()
	core.name = "Core"
	var sphere := SphereMesh.new()
	sphere.radius = 0.26
	sphere.height = 0.52
	sphere.radial_segments = 6
	sphere.rings = 3
	core.mesh = sphere
	core.material_override = core_mat
	root.add_child(core)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.36
	torus.outer_radius = 0.42
	torus.rings = 18
	torus.ring_segments = 6
	ring.mesh = torus
	ring.material_override = halo_mat
	ring.rotation_degrees = Vector3(55.0, 25.0, 0.0)
	root.add_child(ring)

	return root


static func create_bg_asteroid_visual(size: float) -> Node3D:
	var meshy := try_load_glb("asteroid_bg", size, false)
	if meshy != null:
		return meshy

	var root := Node3D.new()
	var rock := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = size * 0.5
	mesh.height = size
	mesh.radial_segments = 7
	mesh.rings = 4
	rock.mesh = mesh
	rock.scale = Vector3(1.2, 0.85, 0.95)
	rock.material_override = _make_pbr_mat(Color(0.11, 0.12, 0.24), 0.8, 0.2)
	root.add_child(rock)
	return root


static func _make_pbr_mat(albedo: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = roughness
	m.metallic = metallic
	return m


static func _make_emissive_mat(albedo: Color, emission: Color, energy: float, roughness: float, metallic: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = roughness
	m.metallic = metallic
	m.emission_enabled = true
	m.emission = emission
	m.emission_energy_multiplier = energy
	return m


## Tints a model toward a player's colour: every surface's albedo is multiplied by a mix of
## white and the colour, so pearl-white hulls take the colour and dark trim stays dark.
static func tint_model(root: Node, col: Color, strength: float = 0.78) -> void:
	var mul := Color.WHITE.lerp(col, strength)
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				for i in mi.mesh.get_surface_count():
					var base := mi.mesh.surface_get_material(i)
					if base is StandardMaterial3D:
						var m := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
						m.albedo_color = (base as StandardMaterial3D).albedo_color * mul
						mi.set_surface_override_material(i, m)
		for c in n.get_children():
			stack.append(c)
