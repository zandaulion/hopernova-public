class_name Planetoid
extends StaticBody3D

## Miniature 3D planetoid supporting 4 distinct gameplay archetypes:
## - NORMAL: Balanced sanctuary world (Cerulean Ice / Gilded Ringed)
## - HEAVY_CRIMSON: 2x Heavy-G Crimson Dwarf requiring ramp/vortex/slipstream escape
## - CRYSTAL_BOUNCER: Elastic Amethyst Crystal world that catapults you like a bumper
## - MOVING_ORBITAL: Gently oscillating orbital world with subtle vertical guide shimmer

enum PlanetType {
	NORMAL,
	HEAVY_CRIMSON,
	CRYSTAL_BOUNCER,
	MOVING_ORBITAL,
}

const ATMOSPHERE_SHADER: Shader = preload("res://shaders/planet_atmosphere.gdshader")
const EFFECT_SHADER: Shader = preload("res://shaders/planet_effect.gdshader")
const GRAVITY_RING_SHADER: Shader = preload("res://shaders/gravity_ring.gdshader")

var planet_id: int = -1
var cluster_id: int = -1
var planet_type: PlanetType = PlanetType.NORMAL
var radius: float = 2.8
var gravity_radius: float = 7.6
var gravity_strength: float = 29.0
var theme: int = ModelLibrary.PlanetTheme.GILDED_RINGED
var spin_axis: Vector3 = Vector3(0.15, 0.92, 0.36).normalized()
var spin_speed: float = 0.28
var escaped_bonus_awarded: bool = false

## What it does to a ship (PlanetEffects.Effect); set before setup(). Teleport planets name
## their twin's planet id.
var effect: int = PlanetEffects.Effect.NONE
var twin_id: int = -1
var twin_index: int = 0
var _effect_mat: ShaderMaterial
var _effect_flash: float = 0.0
## TRAP: its charge (PlanetEffects.TRAP_RESTING, or loops so far), and the heat the aura shows,
## eased towards charge / (TRAP_LOOPS - 1).
var trap_charge: int = 0
var _trap_heat: float = 0.0
var _trap_rest: float = 0.0
## TRAP: a warning over it (readable at any zoom) and a red halo that pulses faster as it heats.
var _trap_label: Label3D
var _trap_halo_mat: StandardMaterial3D
# One of the last few planets of its cluster not yet yours: a white halo and an arrow that
# stays readable at any zoom (UniverseManager decides, set_wanted()).
var _want_halo: MeshInstance3D
var _want_halo_mat: StandardMaterial3D
var _want_label: Label3D
var _want_t: float = 0.0
var _trap_halo: MeshInstance3D
var _jiggle: float = 0.0
var _anim_t: float = 0.0

# Moving planetoid oscillation
var _base_pos: Vector3 = Vector3.ZERO
var _move_amp: float = 0.0
var _move_speed: float = 1.25
var _move_phase: float = 0.0

var _visual_pivot: Node3D
var _ring_mat: ShaderMaterial
var _active_weight: float = 0.0
var _target_active_weight: float = 0.0
var _last_bounce_time: float = -10.0
var _claim_flash: float = 0.0

## Unowned planets show their own painting, muted (little colour, a bit darker); an owned
## one is in full colour, with its owner's rim and flag. 0 = muted, 1 = colour.
## (Until 1.0.6 they were see-through grey glass, which made every planet the same marble.)
const GREY_SATURATION := 0.3
const GREY_BRIGHTNESS := 0.62
const COLOUR_IN_SPEED := 1.4 # a claimed planet takes ~0.7 s to fill with colour
var _colour: float = 0.0
var _colour_target: float = 0.0
var _surface_mat: ShaderMaterial
var _atmo_mat: ShaderMaterial
var _atmo_rim: Color
var _atmo_intensity: float = 1.7
var _accents: Array = [] # [material, albedo, emission]
var _rings: Array = [] # gold rings (planet_ring.gdshader): [material, colour, emission]

## Who holds it shows on the planet itself: its glowing rim takes the owner's colour, and a
## small flag in that colour stands where they landed. Taking it from someone else floods
## the planet with the new colour from the landing point (play_takeover).
const OWNER_RIM := 0.85 # how far the rim moves from the theme's colour to the owner's
const SWEEP_TIME := 1.1
var _owned := false
var _owner_col: Color = Factions.UNCLAIMED_COLOR
var _rim_from: Color = Factions.UNCLAIMED_COLOR
var _sweep: float = -1.0
var _flag: Node3D
var _flag_mat: StandardMaterial3D
var _flag_cloth: MeshInstance3D
var _flag_dir := Vector2.ZERO
var _flag_t := 0.0


func setup(p_radius: float, p_gravity_range: float, p_theme: int, p_type: PlanetType = PlanetType.NORMAL, p_move_amp: float = -1.0, p_move_speed: float = -1.0, p_move_phase: float = -1.0) -> void:
	radius = p_radius
	planet_type = p_type
	theme = p_theme

	match planet_type:
		PlanetType.HEAVY_CRIMSON:
			gravity_strength = 52.0
			gravity_radius = p_radius + p_gravity_range + 1.4
		PlanetType.CRYSTAL_BOUNCER:
			gravity_strength = 21.0
			gravity_radius = p_radius + p_gravity_range
		PlanetType.MOVING_ORBITAL:
			gravity_strength = 29.0
			gravity_radius = p_radius + p_gravity_range
			_move_amp = p_move_amp if p_move_amp >= 0.0 else randf_range(1.8, 2.8)
			_move_speed = p_move_speed if p_move_speed >= 0.0 else randf_range(1.05, 1.45)
			_move_phase = p_move_phase if p_move_phase >= 0.0 else randf_range(0.0, TAU)
		_:
			gravity_strength = 29.0
			gravity_radius = p_radius + p_gravity_range

	# Layer 2 (bit 2) = Planetoids
	collision_layer = 2
	collision_mask = 0

	var col := CollisionShape3D.new()
	var sphere_shape := SphereShape3D.new()
	sphere_shape.radius = radius
	col.shape = sphere_shape
	add_child(col)

	var palette := ModelLibrary.get_theme_palette(theme)

	_visual_pivot = Node3D.new()
	_visual_pivot.name = "VisualPivot"
	var model := ModelLibrary.create_planetoid_visual(theme, radius)
	_visual_pivot.add_child(model)
	add_child(_visual_pivot)
	_collect_colour_parts(model)

	# Glowing Fresnel atmospheric shell
	var atmo := MeshInstance3D.new()
	var atmo_mesh := SphereMesh.new()
	atmo_mesh.radius = radius * 1.25 # the glow ends inside it, at 1.2
	atmo_mesh.height = radius * 2.5
	atmo_mesh.radial_segments = 24
	atmo_mesh.rings = 12
	atmo.mesh = atmo_mesh
	atmo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var atmo_mat := ShaderMaterial.new()
	atmo_mat.shader = ATMOSPHERE_SHADER
	atmo_mat.set_shader_parameter("rim_color", palette["rim"])
	atmo_mat.set_shader_parameter("planet_radius", radius)
	atmo_mat.set_shader_parameter("intensity", 2.05 if planet_type == PlanetType.HEAVY_CRIMSON else 1.7)
	atmo.material_override = atmo_mat
	add_child(atmo)
	_atmo_mat = atmo_mat
	_atmo_rim = palette["rim"]
	_atmo_intensity = 2.05 if planet_type == PlanetType.HEAVY_CRIMSON else 1.7
	_apply_colour(_colour)

	# Calligraphic orbital gravity field ring on XY plane
	var ring_mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(gravity_radius * 2.0, gravity_radius * 2.0)
	ring_mi.mesh = quad
	ring_mi.position = Vector3(0.0, 0.0, -0.35)
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = GRAVITY_RING_SHADER
	# Grey until someone claims it; set_owner_color() recolours it.
	_ring_mat.set_shader_parameter("ring_color", Factions.UNCLAIMED_COLOR)
	_ring_mat.set_shader_parameter("active_color", _active_color_for(Factions.UNCLAIMED_COLOR))
	_ring_mat.set_shader_parameter("active_weight", 0.0)
	_ring_mat.set_shader_parameter("dash_count", clampf(roundf(gravity_radius * 3.2), 16.0, 36.0))
	var r_spin := 0.95 if planet_type == PlanetType.HEAVY_CRIMSON else 0.35
	_ring_mat.set_shader_parameter("spin_speed", r_spin if randf() > 0.5 else -r_spin)
	ring_mi.material_override = _ring_mat
	add_child(ring_mi)

	# Subtle vertical harmonic track indicator for Moving Orbital planetoids
	if planet_type == PlanetType.MOVING_ORBITAL:
		var track := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.035
		cyl.bottom_radius = 0.035
		cyl.height = _move_amp * 2.2
		cyl.radial_segments = 6
		track.mesh = cyl
		track.position = Vector3(0.0, 0.0, -0.5)
		track.top_level = true
		var t_mat := StandardMaterial3D.new()
		t_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		t_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		t_mat.albedo_color = Color(0.45, 0.95, 1.0, 0.38) * 1.5
		t_mat.albedo_color.a = 0.38
		track.material_override = t_mat
		track.name = "OrbitTrack"
		add_child(track)

	if effect != PlanetEffects.Effect.NONE:
		_build_effect_overlay()

	# A slow globe turn (one revolution every 25-50 s) from a random starting angle, so
	# planets sharing a painted surface never show the same face.
	spin_axis = Vector3(randf_range(-0.35, 0.35), randf_range(0.6, 1.0), randf_range(-0.35, 0.35)).normalized()
	spin_speed = randf_range(0.125, 0.25) * (1.0 if randf() > 0.5 else -1.0)
	_visual_pivot.rotate(spin_axis, randf_range(0.0, TAU))


func _build_effect_overlay() -> void:
	var mi := MeshInstance3D.new()
	var half := radius * 2.4 # the aura reaches 1.95 radii along the line of sight
	var quad := QuadMesh.new()
	quad.size = Vector2(half * 2.0, half * 2.0)
	mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "EffectAura"
	_effect_mat = ShaderMaterial.new()
	_effect_mat.shader = EFFECT_SHADER
	_effect_mat.set_shader_parameter("effect", effect)
	_effect_mat.set_shader_parameter("tint", PlanetEffects.color_of(effect, twin_index))
	_effect_mat.set_shader_parameter("planet_radius", radius)
	mi.material_override = _effect_mat
	add_child(mi)
	_anim_t = randf_range(0.0, 10.0)
	if effect == PlanetEffects.Effect.TRAP:
		_build_trap_marks()


func _build_trap_marks() -> void:
	_trap_halo = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius * 1.28
	torus.outer_radius = radius * 1.28 + 0.32
	torus.rings = 48
	torus.ring_segments = 4
	_trap_halo.mesh = torus
	_trap_halo.rotation.x = PI * 0.5
	_trap_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trap_halo_mat = StandardMaterial3D.new()
	_trap_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_trap_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trap_halo.material_override = _trap_halo_mat
	_trap_halo.name = "TrapHalo"
	add_child(_trap_halo)

	_trap_label = Label3D.new()
	_trap_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_trap_label.fixed_size = true
	_trap_label.pixel_size = 0.0011
	_trap_label.font_size = 40
	_trap_label.outline_size = 14
	_trap_label.outline_modulate = Color(0.06, 0.0, 0.0, 0.95)
	_trap_label.no_depth_test = true
	_trap_label.position = Vector3(0.0, radius * 1.28 + 1.4, 0.0)
	_trap_label.name = "TrapLabel"
	add_child(_trap_label)
	_refresh_trap_label()


func set_wanted(on: bool) -> void:
	if not on:
		if _want_halo:
			_want_halo.visible = false
			_want_label.visible = false
		return
	if _want_halo == null:
		_want_halo = MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = radius * 1.45
		torus.outer_radius = radius * 1.45 + 0.4
		torus.rings = 48
		torus.ring_segments = 4
		_want_halo.mesh = torus
		_want_halo.rotation.x = PI * 0.5
		_want_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_want_halo_mat = StandardMaterial3D.new()
		_want_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_want_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_want_halo_mat.albedo_color = Color(1, 1, 1, 0.8)
		_want_halo.material_override = _want_halo_mat
		_want_halo.name = "WantHalo"
		add_child(_want_halo)
		_want_label = Label3D.new()
		_want_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_want_label.fixed_size = true
		_want_label.pixel_size = 0.0011
		_want_label.font_size = 64
		_want_label.outline_size = 18
		_want_label.outline_modulate = Color(0.02, 0.04, 0.1, 0.95)
		_want_label.no_depth_test = true
		_want_label.render_priority = 8
		_want_label.outline_render_priority = 7
		# Above the planet; under it on an unstable star, whose warning sits on top.
		if effect == PlanetEffects.Effect.TRAP:
			_want_label.text = "▲"
			_want_label.position = Vector3(0.0, -(radius * 1.45 + 1.2), 0.0)
		else:
			_want_label.text = "▼"
			_want_label.position = Vector3(0.0, radius * 1.45 + 1.2, 0.0)
		_want_label.name = "WantLabel"
		add_child(_want_label)
	_want_halo.visible = true
	_want_label.visible = true


func is_wanted() -> bool:
	return _want_label != null and _want_label.visible


func _refresh_trap_label() -> void:
	if _trap_label == null:
		return
	if trap_charge < 0:
		_trap_label.text = I18n.k("SPENT")
	elif trap_charge == 0:
		_trap_label.text = I18n.k("⚠ UNSTABLE STAR")
	elif trap_charge >= PlanetEffects.TRAP_LOOPS - 1:
		_trap_label.text = I18n.t("⚠ %d/%d — LAST LAP!") % [trap_charge, PlanetEffects.TRAP_LOOPS]
	else:
		_trap_label.text = I18n.t("⚠ %d/%d LAPS") % [trap_charge, PlanetEffects.TRAP_LOOPS]


## Something happened on it (a landing, a bounce, a teleport): the aura flashes and the
## planet wobbles.
func poke_effect() -> void:
	_effect_flash = 1.0
	_jiggle = 1.0


## TRAP: how hot it is now. Each new loop jolts it and flashes the aura.
func set_trap_charge(charge: int, jolt: bool = false) -> void:
	trap_charge = charge
	_refresh_trap_label()
	if _effect_mat:
		_effect_mat.set_shader_parameter("tint", PlanetEffects.trap_color(charge))
	if jolt:
		poke_effect()


## The planet itself moves with its effect: bouncers spring, heavy ones throb, goo wobbles.
func _animate_effect(delta: float) -> void:
	_anim_t += delta
	if _effect_flash > 0.0:
		_effect_flash = maxf(0.0, _effect_flash - delta * 1.8)
		_effect_mat.set_shader_parameter("flash", _effect_flash)
	_jiggle = maxf(0.0, _jiggle - delta * 2.2)
	var t := _anim_t
	var sc := Vector3.ONE
	if effect == PlanetEffects.Effect.TRAP:
		var want := 0.0 if trap_charge < 0 else clampf(float(trap_charge) / float(PlanetEffects.TRAP_LOOPS - 1), 0.0, 1.0)
		_trap_heat = move_toward(_trap_heat, want, delta * 1.5)
		_trap_rest = move_toward(_trap_rest, 1.0 if trap_charge < 0 else 0.0, delta * 0.8)
		_effect_mat.set_shader_parameter("heat", _trap_heat)
		_effect_mat.set_shader_parameter("resting", _trap_rest)
		if _trap_halo_mat:
			var beat := 0.5 + 0.5 * sin(t * lerpf(2.0, 7.0, _trap_heat))
			var hot := PlanetEffects.trap_color(maxi(trap_charge, 0)).lerp(Color(1.0, 0.25, 0.15), 0.35)
			var a := lerpf(0.35 + 0.45 * beat, 0.12, _trap_rest)
			_trap_halo_mat.albedo_color = Color(hot.r, hot.g, hot.b, a) if _trap_rest < 0.99 else Color(0.6, 0.6, 0.65, 0.12)
			_trap_halo.scale = Vector3.ONE * (1.0 + 0.05 * beat * (1.0 - _trap_rest))
			var lc := Color(0.7, 0.72, 0.78) if trap_charge < 0 else PlanetEffects.trap_color(trap_charge).lerp(Color.WHITE, 0.2)
			_trap_label.modulate = Color(lc.r, lc.g, lc.b, lerpf(0.75 + 0.25 * beat, 0.5, _trap_rest))
	match effect:
		PlanetEffects.Effect.BOUNCE:
			var s := 0.015 * sin(t * 3.0) + 0.13 * _jiggle * sin(t * 26.0)
			sc = Vector3(1.0 + s, 1.0 - s, 1.0 + s)
		PlanetEffects.Effect.HEAVY:
			var beat := pow(maxf(0.0, sin(t * 2.4)), 12.0)
			sc = Vector3.ONE * (1.0 + 0.03 * beat + 0.05 * _jiggle * sin(t * 18.0))
		PlanetEffects.Effect.STICKY:
			var w := 0.035 + 0.08 * _jiggle
			sc = Vector3(1.0 + w * sin(t * 2.3), 1.0 + w * sin(t * 2.3 + 2.1), 1.0 + w * sin(t * 2.3 + 4.2))
		PlanetEffects.Effect.REPEL, PlanetEffects.Effect.REPAIR, PlanetEffects.Effect.SHIELD:
			sc = Vector3.ONE * (1.0 + 0.015 * sin(t * 2.0) + 0.06 * _jiggle * sin(t * 20.0))
		PlanetEffects.Effect.TRAP:
			# Breathes like the aura, faster and deeper as it heats; shudders when it gains a loop.
			var rate := lerpf(0.7, 3.2, _trap_heat) * TAU
			var breath := 0.012 + 0.035 * _trap_heat
			sc = Vector3.ONE * (1.0 + breath * sin(t * rate) + 0.08 * _jiggle * sin(t * 31.0)) * (1.0 - 0.06 * _trap_rest)
		PlanetEffects.Effect.CHARGE, PlanetEffects.Effect.TELEPORT, PlanetEffects.Effect.MAGNET:
			# They spin faster (see _process), and jolt when touched.
			sc = Vector3.ONE * (1.0 + 0.06 * _jiggle * sin(t * 24.0))
	_visual_pivot.scale = sc


## The gravity ring, the rim and the flag show who owns the planet: grey for nobody, else
## the owner's colour. from_dir: towards where the new owner landed (flat, from the centre),
## or zero when unknown. flash: it changed hands just now, so it animates.
func set_owner_color(owner: int, flash: bool = false, from_dir: Vector2 = Vector2.ZERO) -> void:
	if _ring_mat == null:
		return
	var col := Factions.color_of(owner)
	var was_owned := _owned
	var was_col := _owner_col
	_owned = owner != Factions.NONE
	_owner_col = col
	_ring_mat.set_shader_parameter("ring_color", col)
	_ring_mat.set_shader_parameter("active_color", _active_color_for(col))
	if flash:
		_claim_flash = 1.0
	_colour_target = 0.0 if owner == Factions.NONE else 1.0
	_set_flag(col, from_dir)
	if flash and was_owned and _owned and was_col != col and _colour >= 0.999:
		_play_takeover(was_col, col, from_dir)
	else:
		_rim_from = col
		_sweep = -1.0
		if _surface_mat:
			_surface_mat.set_shader_parameter("sweep", -1.0)
	if not flash:
		_colour = _colour_target
	_apply_colour(_colour)


## Taken from someone: the new colour floods in from the landing point and pushes the old
## one off the far side, while the rim turns from their colour to the new one.
func _play_takeover(old_col: Color, new_col: Color, from_dir: Vector2) -> void:
	_rim_from = old_col
	_sweep = 0.0
	if _surface_mat == null:
		return
	var d := from_dir if from_dir != Vector2.ZERO else _flag_dir
	if d == Vector2.ZERO:
		d = Vector2(0.6, 0.8)
	d = d.normalized()
	_surface_mat.set_shader_parameter("sweep_dir", Vector3(d.x, d.y, 0.0))
	_surface_mat.set_shader_parameter("sweep_old", old_col)
	_surface_mat.set_shader_parameter("sweep_new", new_col)
	_surface_mat.set_shader_parameter("sweep", 0.0)


func _set_flag(col: Color, from_dir: Vector2) -> void:
	if not _owned:
		if _flag:
			_flag.visible = false
		return
	if _flag == null:
		_build_flag()
	if from_dir != Vector2.ZERO:
		_flag_dir = from_dir.normalized()
	elif _flag_dir == Vector2.ZERO:
		_flag_dir = Vector2(0.6, 0.8).normalized()
	_flag.position = Vector3(_flag_dir.x, _flag_dir.y, 0.0) * (radius * 0.97) + Vector3(0.0, 0.0, 0.25)
	_flag.rotation = Vector3(0.0, 0.0, _flag_dir.angle() - PI * 0.5)
	_flag_mat.albedo_color = col
	_flag.visible = true


## A pole standing out of the rim with a pennant in the owner's colour. In the planet's own
## space, not the spinning globe's, so it stays where the owner landed.
func _build_flag() -> void:
	_flag = Node3D.new()
	_flag.name = "OwnerFlag"
	var h := clampf(radius * 0.42, 0.9, 1.6)
	var pole := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.045
	cyl.bottom_radius = 0.06
	cyl.height = h
	cyl.radial_segments = 6
	cyl.rings = 1
	pole.mesh = cyl
	pole.position = Vector3(0.0, h * 0.5, 0.0)
	var pole_mat := StandardMaterial3D.new()
	pole_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pole_mat.albedo_color = Color(0.92, 0.93, 0.96)
	pole.material_override = pole_mat
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flag.add_child(pole)
	# The pennant: a triangle off the top of the pole, facing the camera.
	var w := h * 0.62
	var t := h * 0.4
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3(0, 0, 1))
	st.add_vertex(Vector3(0.0, h, 0.0))
	st.add_vertex(Vector3(0.0, h - t, 0.0))
	st.add_vertex(Vector3(w, h - t * 0.5, 0.0))
	_flag_cloth = MeshInstance3D.new()
	_flag_cloth.mesh = st.commit()
	_flag_mat = StandardMaterial3D.new()
	_flag_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flag_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flag_cloth.material_override = _flag_mat
	_flag_cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flag.add_child(_flag_cloth)
	_flag_t = randf_range(0.0, 10.0)
	add_child(_flag)


## The surface, its crystals / rings and its atmosphere: everything that greys out.
func _collect_colour_parts(model: Node) -> void:
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mat := (n as MeshInstance3D).material_override
			if mat is ShaderMaterial and n.name == "Core":
				_surface_mat = mat
			elif mat is ShaderMaterial and n.name == "GoldRing":
				_rings.append([mat, mat.get_shader_parameter("ring_color"), mat.get_shader_parameter("emission_color")])
			elif mat is StandardMaterial3D:
				# Accent materials can be shared between parts: copy once per planet.
				var own := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				(n as MeshInstance3D).material_override = own
				_accents.append([own, own.albedo_color, own.emission, own.transparency])
		for c in n.get_children():
			stack.append(c)


func _apply_colour(v: float) -> void:
	var sat := lerpf(GREY_SATURATION, 1.0, v)
	var bright := lerpf(GREY_BRIGHTNESS, 1.0, v)
	if _surface_mat:
		_surface_mat.set_shader_parameter("saturation", sat)
		_surface_mat.set_shader_parameter("brightness", bright)
	for a in _accents:
		var m: StandardMaterial3D = a[0]
		m.albedo_color = _grey(a[1], sat, bright)
		m.emission = _grey(a[2], sat, bright)
	for r in _rings:
		var rm: ShaderMaterial = r[0]
		rm.set_shader_parameter("ring_color", _grey(r[1], sat, bright))
		rm.set_shader_parameter("emission_color", _grey(r[2], sat, bright))
	if _effect_mat and effect != PlanetEffects.Effect.TRAP:
		# Leaves room for the owner's colour, which sits in the same place.
		_effect_mat.set_shader_parameter("strength", 0.65 if _owned else 1.0)
	if _atmo_mat:
		var rim := _atmo_rim
		if _owned:
			var own := _owner_col
			if _sweep >= 0.0:
				own = _rim_from.lerp(_owner_col, smoothstep(0.1, 0.7, _sweep))
			rim = _atmo_rim.lerp(own, OWNER_RIM)
		_atmo_mat.set_shader_parameter("rim_color", _grey(rim, sat, bright))
		# An effect brings its own light: the plain glow steps back until someone owns it.
		var own_light := 0.45 if effect != PlanetEffects.Effect.NONE and not _owned else 1.0
		_atmo_mat.set_shader_parameter("intensity", _atmo_intensity * lerpf(0.55, 1.15, v) * own_light)
		if _surface_mat:
			_surface_mat.set_shader_parameter("rim_color", _grey(rim, sat, bright))
			_surface_mat.set_shader_parameter("rim_strength", _atmo_intensity * lerpf(0.25, 0.7, v))


static func _grey(c: Color, sat: float, bright: float) -> Color:
	var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
	return Color(lerpf(l, c.r, sat) * bright, lerpf(l, c.g, sat) * bright, lerpf(l, c.b, sat) * bright, c.a)


func _active_color_for(base: Color) -> Color:
	# While you are in its gravity the ring brightens; heavy crimson planets warn in red.
	if planet_type == PlanetType.HEAVY_CRIMSON:
		return Color(1.0, 0.35, 0.25, 1.0)
	return base.lerp(Color.WHITE, 0.35)


func set_anchor_position(pos: Vector3) -> void:
	_base_pos = pos
	if planet_type == PlanetType.MOVING_ORBITAL and _move_amp > 0.0:
		position = Vector3(pos.x, pos.y + sin(_move_phase) * _move_amp, pos.z)
	else:
		position = pos
	var track := get_node_or_null("OrbitTrack") as Node3D
	if track:
		track.position = Vector3(pos.x, pos.y, -0.5)


func get_anchor_position() -> Vector3:
	return _base_pos


func is_crystal_bouncer() -> bool:
	return planet_type == PlanetType.CRYSTAL_BOUNCER


func is_heavy_crimson() -> bool:
	return planet_type == PlanetType.HEAVY_CRIMSON


func has_effect(e: int) -> bool:
	return effect == e


func can_crystal_bounce_now() -> bool:
	return GameClock.sec() - _last_bounce_time > 0.25


func mark_crystal_bounced() -> void:
	_last_bounce_time = GameClock.sec()


func set_gravity_active(is_active: bool) -> void:
	_target_active_weight = 1.0 if is_active else 0.0


## Defended (matches): the owner's ship is in this planet's pull, so nobody can take it.
## A faint bubble in the owner's colour, fading in and out.
const SHIELD_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;
#include "res://shaders/planet_common.gdshaderinc"
uniform vec4 tint : source_color = vec4(1.0);
uniform float alpha = 0.0;
uniform float planet_radius = 2.8;
void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	rel_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - centre;
	rel_cam = CAMERA_POSITION_WORLD - centre;
}
void fragment() {
	// Brightest near its edge, and faded out before the mesh ends: a round bubble.
	float b = length(nearest_to_centre()) / (planet_radius * 1.42);
	float rim = pow(clamp(b, 0.0, 1.0), 9.0);
	ALBEDO = tint.rgb;
	ALPHA = alpha * (0.07 + 0.85 * rim) * smoothstep(1.0, 0.965, b);
}
"""
static var _shield_shader: Shader
var _shield: MeshInstance3D
var _shield_mat: ShaderMaterial
var _shield_a: float = 0.0
var _shield_target: float = 0.0


func set_shield(on: bool, col: Color = Color.WHITE) -> void:
	_shield_target = 0.55 if on else 0.0
	if not on and _shield == null:
		return
	if _shield == null:
		if _shield_shader == null:
			_shield_shader = Shader.new()
			_shield_shader.code = SHIELD_SHADER
		_shield_mat = ShaderMaterial.new()
		_shield_mat.shader = _shield_shader
		var sphere := SphereMesh.new()
		_shield_mat.set_shader_parameter("planet_radius", radius)
		sphere.radius = radius * 1.44
		sphere.height = radius * 2.88
		sphere.radial_segments = 32
		sphere.rings = 16
		_shield = MeshInstance3D.new()
		_shield.mesh = sphere
		_shield.material_override = _shield_mat
		_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shield.visible = false
		add_child(_shield)
	if on:
		_shield_mat.set_shader_parameter("tint", col)


func is_shielded() -> bool:
	return _shield_target > 0.0


func _process(delta: float) -> void:
	if _shield and not is_equal_approx(_shield_a, _shield_target):
		_shield_a = move_toward(_shield_a, _shield_target, delta * 2.5)
		_shield_mat.set_shader_parameter("alpha", _shield_a)
		_shield.visible = _shield_a > 0.001
	if _visual_pivot:
		var spin_mul := 1.0
		match effect:
			PlanetEffects.Effect.CHARGE:
				spin_mul = 5.0
			PlanetEffects.Effect.TELEPORT:
				spin_mul = 3.5
			PlanetEffects.Effect.MAGNET:
				spin_mul = 2.5
		_visual_pivot.rotate(spin_axis, spin_speed * spin_mul * delta)
		if _effect_mat:
			_animate_effect(delta)

	if _want_label and _want_label.visible:
		_want_t += delta
		var pulse := 0.5 + 0.5 * sin(_want_t * 5.0)
		_want_halo_mat.albedo_color = Color(1, 1, 1, 0.45 + 0.45 * pulse)
		_want_label.modulate = Color(1, 1, 1, 0.7 + 0.3 * pulse)
		var bob := 0.25 * pulse * (-1.0 if effect == PlanetEffects.Effect.TRAP else 1.0)
		var base := radius * 1.45 + 1.2
		_want_label.position.y = (-(base + bob)) if effect == PlanetEffects.Effect.TRAP else base + bob

	if planet_type == PlanetType.MOVING_ORBITAL and _move_amp > 0.0:
		_move_phase += delta * _move_speed
		position.y = _base_pos.y + sin(_move_phase) * _move_amp

	if _ring_mat and not is_equal_approx(_active_weight, _target_active_weight):
		_active_weight = move_toward(_active_weight, _target_active_weight, delta * 4.5)
		_ring_mat.set_shader_parameter("active_weight", _active_weight)
	if not is_equal_approx(_colour, _colour_target):
		_colour = move_toward(_colour, _colour_target, delta * COLOUR_IN_SPEED)
		_apply_colour(_colour)
	if _sweep >= 0.0:
		_sweep += delta / SWEEP_TIME
		if _sweep >= 1.0:
			_sweep = -1.0
		if _surface_mat:
			_surface_mat.set_shader_parameter("sweep", _sweep)
		_apply_colour(_colour)
	if _flag and _flag.visible:
		# The pennant flutters.
		_flag_t += delta
		_flag_cloth.scale = Vector3(0.86 + 0.14 * sin(_flag_t * 5.0), 1.0, 1.0)
	if _ring_mat and _claim_flash > 0.0:
		# A brief over-bright pulse when the planet is claimed.
		_claim_flash = maxf(0.0, _claim_flash - delta * 1.6)
		_ring_mat.set_shader_parameter("active_weight", minf(1.0, _active_weight + _claim_flash))
