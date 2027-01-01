class_name PowerShow
extends Node3D

## What a power looks like, for everyone near it: a colour wave sends a star to each planet it
## takes; a nova warns for three seconds (a light that swells where it was started, rings that
## close in on it, a blinking halo round every planet it will take) and then goes off.
## Only the picture: the server has the say, and planets change colour when it says so.

const FLIGHT_S := 0.45
## The widest flash; more would white out the screen.
const WIDEST := 32.0

var fx: FXManager
var guard_reach := 25.0
## Where something is drawn now, given its place in the universe / a planet's id.
var place_of: Callable
var planet_at: Callable
## Where a pilot's ship is drawn (INF: not near), and its planets a wide guard covers there.
var ship_of: Callable
var guarded: Callable
var _halo_tex: Texture2D
var _ring_tex: Texture2D
var _stars: Array[Dictionary] = [] # {node, planet, from, t, color}
var _guards := {} # slot -> {left, color, ring, halos: {pid: quad}, look: until the next look round}
var _rims := {} # cluster -> {left, full, color, ring, close: ring or null, core}
var _novas: Array[Dictionary] = [] # {pos, color, t, core, close: ring, halos: {pid: quad}, reach}


func _ready() -> void:
	_halo_tex = CollectLights.spot_texture()
	_ring_tex = CollectLights.ring_texture()


func clear() -> void:
	for c in get_children():
		c.queue_free()
	_stars.clear()
	_novas.clear()
	_guards.clear()
	_rims.clear()


func wave(pos: Vector3, planets: PackedInt32Array, color: Color) -> void:
	var at: Vector3 = place_of.call(pos)
	fx.spawn_shockwave(at, color, 14.0, 0.8)
	fx.spawn_shockwave(at, color.lerp(Color.WHITE, 0.6), 7.0, 0.5)
	for i in planets.size():
		var star := _quad(_halo_tex, 2.6, color.lerp(Color.WHITE, 0.45), 1.0)
		star.position = at
		_stars.append({"node": star, "planet": planets[i], "from": pos, "t": -0.12 * i, "color": color})


func jump(pos: Vector3, color: Color) -> void:
	var at: Vector3 = place_of.call(pos)
	fx.spawn_shockwave(at, color, 7.0, 0.5)
	fx.spawn_stardust_burst(at, color.lerp(Color.WHITE, 0.4), 40, 12.0)


## A wide guard: a thin ring goes with the ship, and every planet it covers wears a shield.
func guard(slot: int, color: Color, seconds: float) -> void:
	_end_guard(slot)
	_guards[slot] = {"left": seconds, "color": color, "halos": {}, "look": 0.0,
		"ring": _thin_ring(guard_reach, color, 0.16)}


func _end_guard(slot: int) -> void:
	if _guards.has(slot):
		for node in [_guards[slot]["ring"]] + (_guards[slot]["halos"] as Dictionary).values():
			(node as Node).queue_free()
		_guards.erase(slot)


func _show_guard(slot: int, delta: float) -> void:
	var g: Dictionary = _guards[slot]
	g["left"] -= delta
	if float(g["left"]) <= 0.0:
		_end_guard(slot)
		return
	var ship: Vector3 = ship_of.call(slot)
	var halos: Dictionary = g["halos"]
	var ring: MeshInstance3D = g["ring"]
	ring.visible = ship.is_finite()
	g["look"] -= delta
	if float(g["look"]) <= 0.0:
		g["look"] = 0.25
		var now: PackedInt32Array = guarded.call(slot, ship) if ship.is_finite() else PackedInt32Array()
		for pid in halos.keys():
			if not now.has(pid):
				(halos[pid] as Node).queue_free()
				halos.erase(pid)
		for pid in now:
			if not halos.has(pid):
				halos[pid] = _quad(_ring_tex, 8.5, (g["color"] as Color).lerp(Color.WHITE, 0.35), 0.0)
	# It blinks for its last five seconds.
	var ending := float(g["left"]) < 5.0
	var beat := 0.5 + 0.5 * sin(float(g["left"]) * (12.0 if ending else 2.5))
	if ring.visible:
		ring.position = ship + Vector3(0, 0, 0.5)
		_alpha(ring, 0.5 + (0.45 if ending else 0.15) * beat)
	for pid in halos:
		(halos[pid] as Node3D).position = (planet_at.call(pid) as Vector3) + Vector3(0, 0, 1.0)
		_alpha(halos[pid], 0.3 + (0.5 if ending else 0.2) * beat)


## The edge of a cluster for a while. closing: a conquest, a second ring runs in from the edge
## to the beacon, which glows brighter and brighter.
func rim(cid: int, centre: Vector3, reach: float, color: Color, seconds: float, closing := false, beacon := Vector3.ZERO) -> void:
	end_rim(cid, closing)
	_rims[Vector2i(cid, int(closing))] = {"centre": centre, "beacon": beacon, "left": seconds, "full": seconds,
		"ring": _thin_ring(reach, color, 0.5), "reach": reach,
		"close": _thin_ring(reach, color, 1.2) if closing else null, "core": _quad(_halo_tex, 12.0, color, 0.0) if closing else null}


func end_rim(cid: int, closing: bool) -> void:
	var key := Vector2i(cid, int(closing))
	if _rims.has(key):
		for what in ["ring", "close", "core"]:
			if _rims[key][what] != null:
				(_rims[key][what] as Node).queue_free()
		_rims.erase(key)


func _show_rim(key: Vector2i, delta: float) -> void:
	var r: Dictionary = _rims[key]
	r["left"] -= delta
	var left := float(r["left"])
	if left <= -1.5 or (left <= 0.0 and r["close"] == null):
		end_rim(key.x, key.y == 1)
		return
	var centre: Vector3 = place_of.call(r["centre"])
	var beat := 0.5 + 0.5 * sin(left * (12.0 if left < 3.0 else 4.0))
	(r["ring"] as Node3D).position = centre + Vector3(0, 0, 0.5)
	_alpha(r["ring"], 0.55 + 0.35 * beat)
	if r["close"] == null:
		return
	var done := clampf(1.0 - left / float(r["full"]), 0.0, 1.0)
	var beacon: Vector3 = place_of.call(r["beacon"])
	var close: Node3D = r["close"]
	close.position = centre.lerp(beacon, done) + Vector3(0, 0, 0.6)
	close.scale = Vector3.ONE * maxf(0.04, 1.0 - done)
	_alpha(r["close"], 0.9)
	(r["core"] as Node3D).position = beacon + Vector3(0, 0, 1.0)
	(r["core"] as Node3D).scale = Vector3.ONE * (0.6 + 1.8 * done + 0.15 * beat)
	_alpha(r["core"], 0.35 + 0.5 * done)


## Everybody out: a wave from the pilot to the edge of the cluster.
func clear_out(pos: Vector3, centre: Vector3, reach: float, color: Color) -> void:
	var at: Vector3 = place_of.call(pos)
	var wide := reach + at.distance_to(place_of.call(centre))
	fx.spawn_shockwave(at, Color.WHITE, minf(wide, WIDEST) * 0.5, 0.5)
	fx.spawn_shockwave(at, color.darkened(0.35), wide, 0.8)
	fx.spawn_stardust_burst(at, color.lerp(Color.WHITE, 0.4), 60, 22.0)


func nova_warning(pos: Vector3, planets: PackedInt32Array, color: Color, seconds: float) -> void:
	var reach := 8.0
	var halos := {}
	for pid in planets:
		var d: float = (planet_at.call(pid) as Vector3).distance_to(place_of.call(pos))
		reach = maxf(reach, d)
		halos[pid] = _quad(_ring_tex, 9.0, color.lerp(Color.WHITE, 0.25), 0.0)
	_novas.append({"pos": pos, "color": color, "t": 0.0, "for": seconds, "core": _quad(_halo_tex, 6.0, color, 0.8),
		"close": _quad(_ring_tex, reach * 2.0, color, 0.0), "halos": halos, "reach": reach})


func nova_blast(pos: Vector3, planets: PackedInt32Array, color: Color) -> void:
	for n in _novas.duplicate():
		if (n["pos"] as Vector3).distance_to(pos) < 0.5:
			_end(n)
	var at: Vector3 = place_of.call(pos)
	var reach := 10.0
	for pid in planets:
		var p: Vector3 = planet_at.call(pid)
		reach = maxf(reach, p.distance_to(at))
	var wide := minf(reach, WIDEST)
	fx.spawn_shockwave(at, Color.WHITE, wide * 0.6, 0.45)
	fx.spawn_shockwave(at, color, wide * 1.25, 0.9)
	fx.spawn_shockwave(at, color.lerp(Color.WHITE, 0.4), wide, 1.1)
	fx.spawn_stardust_burst(at, color.lerp(Color.WHITE, 0.3), 70, 18.0)
	for pid in planets: # the wave front lights each planet as it passes
		var id := int(pid)
		var delay := 0.05 + 0.5 * (planet_at.call(id) as Vector3).distance_to(at) / reach
		get_tree().create_timer(delay).timeout.connect(func() -> void: _pop(id, color))


func _pop(pid: int, color: Color) -> void:
	var p: Vector3 = planet_at.call(pid)
	fx.spawn_shockwave(p, color, 6.0, 0.5)
	fx.spawn_stardust_burst(p, color.lerp(Color.WHITE, 0.3), 12, 6.0)


func _end(n: Dictionary) -> void:
	for node in [n["core"], n["close"]] + (n["halos"] as Dictionary).values():
		(node as Node).queue_free()
	_novas.erase(n)


func _process(delta: float) -> void:
	for slot in _guards.keys():
		_show_guard(slot, delta)
	for key in _rims.keys():
		_show_rim(key, delta)
	for s in _stars.duplicate():
		s["t"] += delta / FLIGHT_S
		var t: float = s["t"]
		var node: MeshInstance3D = s["node"]
		node.visible = t >= 0.0
		if t >= 1.0:
			_pop(s["planet"], s["color"])
			node.queue_free()
			_stars.erase(s)
		elif t >= 0.0:
			var from: Vector3 = place_of.call(s["from"])
			node.position = from.lerp(planet_at.call(s["planet"]), t * t * (3.0 - 2.0 * t))
			node.position.z = 2.0
	for n in _novas.duplicate():
		n["t"] += delta
		var t: float = n["t"]
		var full: float = n["for"]
		if t > full + 1.5: # the word that it went off never came
			_end(n)
			continue
		var at: Vector3 = place_of.call(n["pos"])
		var grown := clampf(t / full, 0.0, 1.0)
		var beat := fposmod(t, 1.0) # closes in once a second: three, two, one
		var core: MeshInstance3D = n["core"]
		core.position = at + Vector3(0, 0, 2.0)
		core.scale = Vector3.ONE * (0.6 + 1.4 * grown + 0.12 * sin(t * 24.0))
		_alpha(core, 0.55 + 0.4 * grown)
		var close: MeshInstance3D = n["close"]
		close.position = at + Vector3(0, 0, 1.5)
		close.scale = Vector3.ONE * maxf(0.05, 1.0 - beat * beat)
		_alpha(close, 0.75 * beat)
		var blink := 0.35 + 0.6 * absf(sin(t * lerpf(3.0, 9.0, grown)))
		for pid in n["halos"]:
			var halo: MeshInstance3D = n["halos"][pid]
			halo.position = (planet_at.call(pid) as Vector3) + Vector3(0, 0, 1.0)
			_alpha(halo, blink)


func _thin_ring(r: float, color: Color, width: float) -> MeshInstance3D:
	var ring := _quad(null, 1.0, color.lerp(Color.WHITE, 0.2), 0.0)
	var mesh := TorusMesh.new()
	mesh.inner_radius = r - width
	mesh.outer_radius = r
	mesh.rings = 96
	mesh.ring_segments = 4
	ring.mesh = mesh
	ring.rotation.x = PI * 0.5
	return ring


func _alpha(q: MeshInstance3D, a: float) -> void:
	(q.material_override as StandardMaterial3D).albedo_color.a = clampf(a, 0.0, 1.0)


func _quad(tex: Texture2D, across: float, color: Color, alpha: float) -> MeshInstance3D:
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(across, across)
	quad.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = tex
	mat.albedo_color = Color(color, alpha)
	mat.no_depth_test = true
	quad.material_override = mat
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(quad)
	return quad
