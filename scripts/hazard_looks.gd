class_name HazardLooks
extends RefCounted

## The pieces meteors, comets and mines are drawn with: lumpy lava rock, golden ice, an
## armoured mine shell, flowing tails, soft glows, a dashed warning ring and embers. The
## solid parts are drawn in front of the planets (hazard_common.gdshaderinc), so a planet's
## globe or atmosphere never cuts them; the glowing parts are additive and drawn on top.

const ROCK := preload("res://shaders/meteor_rock.gdshader")
const NUCLEUS := preload("res://shaders/comet_nucleus.gdshader")
const MINE := preload("res://shaders/mine_shell.gdshader")
const TAIL := preload("res://shaders/comet_tail.gdshader")
const GLOW := preload("res://shaders/soft_glow.gdshader")
const RING := preload("res://shaders/hazard_ring.gdshader")

## Above the planets' own labels and rings (4-8 are used by them and the HUD markers).
const PRIORITY_GLOW := 1
const PRIORITY_TAIL := 2


static func sphere(radius: float, segments: int = 22) -> SphereMesh:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = segments
	sm.rings = maxi(6, segments / 2)
	return sm


static func shader_mat(shader: Shader, params: Dictionary, priority: int = 0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.render_priority = priority
	for k in params.keys():
		m.set_shader_parameter(k, params[k])
	return m


static func rock(parent: Node3D, radius: float, lava: Color, seed_v: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = sphere(radius, 24)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = shader_mat(ROCK, {"lava_color": lava, "hot_color": lava.lerp(Color(1.0, 0.95, 0.75), 0.6), "seed": seed_v})
	parent.add_child(mi)
	return mi


static func nucleus(parent: Node3D, radius: float, ice: Color, glow: Color, seed_v: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = sphere(radius, 20)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = shader_mat(NUCLEUS, {"ice_color": ice, "glow_color": glow, "seed": seed_v})
	parent.add_child(mi)
	return mi


## A flat tail quad whose head end sits at the parent's origin; aim it with aim_tail().
static func tail(parent: Node3D, length: float, width: float, head: Color, end: Color, energy: float, seed_v: float, taper: float = 1.3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(length, width)
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = shader_mat(TAIL, {"head_color": head, "tail_color": end, "energy": energy, "seed": seed_v, "taper": taper}, PRIORITY_TAIL)
	mi.set_meta("length", length)
	parent.add_child(mi)
	return mi


## Points a tail away from `dir` (the way the thing moves), in the flat gameplay plane;
## `bend` turns it a little off the straight line (radians).
static func aim_tail(t: MeshInstance3D, dir: Vector3, bend: float = 0.0) -> void:
	if t == null or dir.length_squared() < 0.0001:
		return
	var back := Vector2(-dir.x, -dir.y).normalized().rotated(bend)
	var half := float(t.get_meta("length", 2.0)) * 0.5
	t.position = Vector3(back.x, back.y, 0.0) * half
	t.rotation = Vector3(0.0, 0.0, back.angle())


static func glow(parent: Node3D, size: float, col: Color, energy: float, wisp: float = 0.35) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = shader_mat(GLOW, {"color": col, "energy": energy, "wisp": wisp, "seed": randf() * 10.0}, PRIORITY_GLOW)
	parent.add_child(mi)
	return mi


static func warning_ring(parent: Node3D, size: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = shader_mat(RING, {"color": col}, PRIORITY_GLOW)
	parent.add_child(mi)
	return mi


## Sparks shed behind a moving thing (world space, so they stay where they were dropped).
static func embers(parent: Node3D, col: Color, amount: int, life: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.35
	p.direction = Vector3(0, 0, 0)
	p.spread = 180.0
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.9
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = curve
	# Each ember is a tiny soft glow (billboarded and pulled in front of the planets like the
	# rest), so the rock in front of it still hides it.
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = shader_mat(GLOW, {"color": col, "energy": 2.6, "wisp": 0.0}, PRIORITY_TAIL)
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	return p

