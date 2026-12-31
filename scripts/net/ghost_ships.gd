class_name GhostShips
extends Node3D

## The other players' ships in a match: drawn from the server's position reports,
## smoothed, wrapped to the side of the torus nearest this player, ringed and labelled in
## their colour. They are pictures only: no collisions.

const SMOOTH := 10.0
const MAX_EXTRAPOLATE := 0.35
## Ships come first: a rival's name shows only when it says something. For a few seconds
## when the ship first appears, when that pilot takes your planet or bumps you
## (flash_name), and while it is close; never when zoomed out (unless flashed), and never
## on top of a nearer pilot's name.
const NAME_START_S := 4.0
const NAME_FLASH_S := 2.5
const NAME_NEAR_M := 16.0
const NAME_ZOOMED_OUT := 1.35 # view scale above which near pilots lose their names
const NAME_ALPHA := 0.85
const NAME_FONT := 30
## "YOU ▼" is big for the first seconds of a match, then only a small ▼.
const YOU_BIG_S := 4.0

var _anchor: Node3D
## For the planets near a ship (set by GameManager): rival ships hover on a surface the way
## yours does, never sunk into it, and stand upright when they sit on one.
var universe: UniverseManager
const HOVER := 0.52      # your own ship's height over a surface (AstronautController)
var _ghosts: Dictionary = {} # slot -> {node, pivot, ship, label, ring, pos, vel, t, shown}
var _names: Dictionary = {}  # slot -> name
var _looks: Dictionary = {}  # slot -> [ship id, colour index]
var _view_scale: float = 1.0
## Your own ship in a match: "YOU" over it and a pulsing ring in your colour, so you can
## pick yourself out among the others.
var _me: Dictionary = {}
var _me_since: float = -1.0


func setup(anchor: Node3D) -> void:
	_anchor = anchor


func set_players(players: Array) -> void:
	for p in players:
		var slot := int(p["slot"])
		_names[slot] = MatchHud.display_name(p)
		_looks[slot] = [str(p.get("ship", ShipCatalog.DEFAULT)), Factions.color_index(slot)]
		if _ghosts.has(slot):
			_dress(_ghosts[slot], slot)


## Name, colour and ship of a drawn ghost, from what the server last said.
func _dress(g: Dictionary, slot: int) -> void:
	var col := Factions.color_of(slot)
	var label := g["label"] as Label3D
	label.text = str(_names.get(slot, Factions.name_of(slot)))
	label.modulate = Color(col.r, col.g, col.b, label.modulate.a)
	((g["ring"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = col
	var look: Array = _looks.get(slot, [ShipCatalog.DEFAULT, Factions.color_index(slot)])
	(g["ship"] as ShipVisual).set_look(str(look[0]), int(look[1]))


func set_view_scale(s: float) -> void:
	_view_scale = s


func clear() -> void:
	for g in _ghosts.values():
		(g["node"] as Node3D).queue_free()
	_ghosts.clear()
	if not _me.is_empty():
		(_me["node"] as Node3D).queue_free()
		_me.clear()
	_me_since = -1.0
	_names.clear() # until the next match's players arrive (no marker in solo play)
	_looks.clear()


## data: [slot, x, y, vx, vy] per ship.
func apply_reports(data: PackedFloat32Array) -> void:
	var now := GameClock.sec()
	var seen := {}
	var i := 0
	while i + 4 < data.size():
		var slot := int(data[i])
		var pos := Vector3(data[i + 1], data[i + 2], 0.0)
		var vel := Vector3(data[i + 3], data[i + 4], 0.0)
		i += 5
		if slot == Factions.me:
			continue
		seen[slot] = true
		if not _ghosts.has(slot):
			_ghosts[slot] = _make_ghost(slot, pos)
		var g: Dictionary = _ghosts[slot]
		g["pos"] = pos
		g["vel"] = vel
		g["t"] = now
	for slot in _ghosts.keys():
		if not seen.has(slot):
			(_ghosts[slot]["node"] as Node3D).queue_free()
			_ghosts.erase(slot)


## Rivals within `radius` of a world position, for bumps and slipstreams:
## [{slot, delta (from `world_pos` to the rival, the short way round), vel}].
func nearby(world_pos: Vector3, radius: float) -> Array:
	var out: Array = []
	var here := UniverseManager.wrap_pos(world_pos)
	for slot in _ghosts.keys():
		var g: Dictionary = _ghosts[slot]
		var d := UniverseManager.shortest_delta(here, g.get("shown", g["pos"]) as Vector3)
		d.z = 0.0
		if d.length() <= radius:
			out.append({"slot": int(slot), "delta": d, "vel": g["vel"]})
	return out


## Where a rival's ship is drawn now (render space), or Vector3.INF if we do not show it.
func render_pos_of(slot: int) -> Vector3:
	if not _ghosts.has(slot):
		return Vector3.INF
	var n: Node3D = _ghosts[slot]["node"]
	return n.global_position if is_instance_valid(n) and n.visible else Vector3.INF


## Shows a rival's name for a moment (they took your planet, bumped you).
func flash_name(slot: int, secs: float = NAME_FLASH_S) -> void:
	if _ghosts.has(slot):
		var g: Dictionary = _ghosts[slot]
		g["name_until"] = maxf(float(g.get("name_until", 0.0)), GameClock.sec() + secs)


## For the minimap: [{slot, pos}] with each rival's smoothed, wrapped position.
func get_map_positions() -> Array:
	var out: Array = []
	for slot in _ghosts.keys():
		out.append({"slot": int(slot), "pos": _ghosts[slot]["shown"]})
	return out


func _process(delta: float) -> void:
	if _anchor == null or not is_instance_valid(_anchor):
		return
	_update_me()
	var now := GameClock.sec()
	var here := UniverseManager.wrap_pos(_anchor.position)
	var k := clampf(delta * SMOOTH, 0.0, 1.0)
	for slot in _ghosts.keys():
		var g: Dictionary = _ghosts[slot]
		var age := clampf(now - float(g["t"]), 0.0, MAX_EXTRAPOLATE)
		var target := UniverseManager.wrap_pos((g["pos"] as Vector3) + (g["vel"] as Vector3) * age)
		var shown := g["shown"] as Vector3
		shown = UniverseManager.wrap_pos(shown + UniverseManager.shortest_delta(shown, target) * k)
		g["shown"] = shown
		var node := g["node"] as Node3D
		node.position = _anchor.position + UniverseManager.shortest_delta(here, shown)
		var vel := g["vel"] as Vector3
		var pivot := g["pivot"] as Node3D
		var up := _surface_up(node)
		if up != Vector3.ZERO:
			# On a planet (sitting or running round it): feet to the surface like your own
			# ship, facing the way it runs, and turning round in 3D when that changes.
			var right := Vector3(up.y, -up.x, 0.0)
			var along := vel.dot(right)
			var face0 := float(g.get("face", 1.0))
			if face0 > 0.0 and along < -0.4 or face0 < 0.0 and along > 0.4:
				face0 = -face0
				g["face"] = face0
				(g["ship"] as ShipVisual).set_facing(face0)
			pivot.rotation = Vector3(0.0, 0.0, lerp_angle(pivot.rotation.z, atan2(-up.x, up.y), clampf(delta * 12.0, 0.0, 1.0)))
			var boost0 := clampf(1.0 + (_view_scale - 1.0) * 0.4, 1.0, 1.8)
			pivot.scale = Vector3.ONE * boost0
			(g["ring"] as Node3D).scale = Vector3.ONE * boost0
			(g["ship"] as ShipVisual).update_ship(delta, {"grounded": true, "hover": true, "mode": "cruise", "velocity": vel, "up": up})
			(g["label"] as Label3D).position = Vector3(0.0, 1.95 * boost0 + 0.35, 0.0)
			continue
		# Facing: like your own ship, the model swings round in 3D when it changes (never
		# mirrored); the pivot points its tail-to-nose axis along the flight.
		var face := float(g.get("face", 1.0))
		if vel.length() > 0.5:
			if face > 0.0 and vel.x < -0.4 or face < 0.0 and vel.x > 0.4:
				face = -face
				g["face"] = face
				(g["ship"] as ShipVisual).set_facing(face)
			pivot.rotation = Vector3(0.0, 0.0, atan2(vel.y * face, vel.x * face))
		var boost := clampf(1.0 + (_view_scale - 1.0) * 0.4, 1.0, 1.8)
		pivot.scale = Vector3.ONE * boost
		(g["ring"] as Node3D).scale = Vector3.ONE * boost
		(g["ship"] as ShipVisual).update_ship(delta, {"grounded": false, "mode": "cruise", "velocity": vel, "up": Vector3.UP})
		(g["label"] as Label3D).position = Vector3(0.0, 1.95 * boost + 0.35, 0.0)
	_update_names(delta, now, here)


## Pushes a ship drawn inside or too close to a planet out to hover height; returns the
## surface's up there, or ZERO when no planet is close.
func _surface_up(node: Node3D) -> Vector3:
	if universe == null:
		return Vector3.ZERO
	for p in universe.active_planetoids:
		if not is_instance_valid(p):
			continue
		var off := node.position - p.global_position
		off.z = 0.0
		var d := off.length()
		var r: float = p.radius
		if d < 0.01 or d > r + HOVER + 0.5:
			continue
		var up := off / d
		if d < r + HOVER:
			node.position = Vector3(p.global_position.x, p.global_position.y, node.position.z) + up * (r + HOVER)
		return up
	return Vector3.ZERO


## Which names show this frame: wanted ones, nearest pilot first, each dropped if its
## box on screen would overlap a name already placed. Shown names fade in and out.
func _update_names(delta: float, now: float, here: Vector3) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var vh := get_viewport().get_visible_rect().size.y if is_inside_tree() else 720.0
	var wanted: Array = []
	for slot in _ghosts.keys():
		var g: Dictionary = _ghosts[slot]
		var dist := UniverseManager.shortest_delta(here, g["shown"] as Vector3).length()
		var flashed := now < float(g.get("name_until", 0.0))
		var near := dist <= NAME_NEAR_M and _view_scale <= NAME_ZOOMED_OUT
		if flashed or near:
			wanted.append([dist, slot])
	wanted.sort()
	# What a name must not cover: every ship with its ring, and the YOU marker. [rect, slot]
	var blocked: Array = []
	var placed: Array[Rect2] = []
	var show := {}
	if cam != null and not wanted.is_empty():
		var boost := clampf(1.0 + (_view_scale - 1.0) * 0.4, 1.0, 1.8)
		var ships: Array = [[_anchor.global_position, Factions.me]]
		for slot in _ghosts.keys():
			ships.append([(_ghosts[slot]["node"] as Node3D).global_position, slot])
		for sh in ships:
			var p: Vector3 = sh[0]
			if cam.is_position_behind(p):
				continue
			var c := cam.unproject_position(p)
			var rr := c.distance_to(cam.unproject_position(p + Vector3(1.55 * boost, 0.0, 0.0)))
			blocked.append([Rect2(c - Vector2(rr, rr), Vector2(rr, rr) * 2.0), sh[1]])
		if not _me.is_empty():
			var ml := _me["label"] as Label3D
			if not cam.is_position_behind(ml.global_position):
				var mc := cam.unproject_position(ml.global_position)
				var mh := vh * float(ml.font_size) * 0.001 * (2.0 if ml.text.contains("\n") else 1.0)
				placed.append(Rect2(mc - Vector2(mh * 0.6, mh * 0.5), Vector2(mh * 1.2, mh)))
	for w in wanted:
		var g: Dictionary = _ghosts[w[1]]
		var label := g["label"] as Label3D
		if cam == null:
			show[w[1]] = true
			continue
		var wp := label.global_position
		if cam.is_position_behind(wp):
			continue
		var c := cam.unproject_position(wp)
		var h := vh * float(NAME_FONT) * 0.001 * 1.2 # with its outline
		var tw := label.text.length() * h * 0.5
		var r := Rect2(c - Vector2(tw * 0.5, h * 0.5), Vector2(tw, h))
		var clear := true
		for o in placed:
			if o.intersects(r):
				clear = false
				break
		for b in blocked:
			if clear and b[1] != w[1] and (b[0] as Rect2).intersects(r):
				clear = false
		if clear:
			placed.append(r)
			show[w[1]] = true
	var k := clampf(delta * 6.0, 0.0, 1.0)
	for slot in _ghosts.keys():
		var label := (_ghosts[slot] as Dictionary)["label"] as Label3D
		var a := lerpf(label.modulate.a, NAME_ALPHA if show.has(slot) else 0.0, k)
		label.modulate.a = a
		label.outline_modulate.a = a * 0.9
		label.visible = a > 0.02


func _make_ghost(slot: int, pos: Vector3) -> Dictionary:
	var col := Factions.color_of(slot)
	var node := Node3D.new()
	node.name = "Ghost%d" % slot
	add_child(node)
	var pivot := Node3D.new()
	node.add_child(pivot)
	var ship := ShipVisual.new()
	var look: Array = _looks.get(slot, [ShipCatalog.DEFAULT, Factions.color_index(slot)])
	ship.ship_id = str(look[0])
	ship.color_index = int(look[1])
	pivot.add_child(ship)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.35
	torus.outer_radius = 1.52
	torus.rings = 32
	torus.ring_segments = 4
	ring.mesh = torus
	ring.rotation.x = PI * 0.5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	# Over the planets: a ship close to a rim would have the globe cut its ring in half.
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = 2
	ring.material_override = mat
	node.add_child(ring)

	var label := Label3D.new()
	label.text = str(_names.get(slot, Factions.name_of(slot)))
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.font_size = NAME_FONT
	label.outline_size = 10
	label.modulate = Color(col.r, col.g, col.b, 0.0)
	label.outline_modulate = Color(0.0, 0.01, 0.05, 0.0)
	label.no_depth_test = true
	label.position = Vector3(0.0, 2.3, 0.0)
	label.visible = false
	node.add_child(label)
	var now := GameClock.sec()
	return {"node": node, "pivot": pivot, "ship": ship, "label": label, "ring": ring,
		"pos": pos, "vel": Vector3.ZERO, "t": now, "shown": pos, "name_until": now + NAME_START_S}


func _update_me() -> void:
	if not _names.has(Factions.me):
		return
	var col := Factions.color_of(Factions.me)
	if _me.is_empty():
		var node := Node3D.new()
		node.name = "Me"
		add_child(node)
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 1.55
		torus.outer_radius = 1.95
		torus.rings = 40
		torus.ring_segments = 4
		ring.mesh = torus
		ring.rotation.x = PI * 0.5
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = true # over the planets, like the hop marker
		mat.render_priority = 3
		ring.material_override = mat
		node.add_child(ring)
		var label := Label3D.new()
		label.text = I18n.k("YOU\n▼")
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.fixed_size = true
		label.pixel_size = 0.0011
		label.font_size = 66
		label.outline_size = 20
		label.line_spacing = -14.0
		label.outline_modulate = Color(0.0, 0.01, 0.05, 0.95)
		label.no_depth_test = true
		label.render_priority = 10 # over the other pilots' names
		label.outline_render_priority = 9
		node.add_child(label)
		_me = {"node": node, "ring": ring, "label": label, "mat": mat}
	var t := GameClock.sec()
	var boost := clampf(1.0 + (_view_scale - 1.0) * 0.4, 1.0, 1.8)
	var node := _me["node"] as Node3D
	node.position = _anchor.position
	var pulse := 0.5 + 0.5 * sin(t * 4.0)
	(_me["ring"] as Node3D).scale = Vector3.ONE * boost * (1.0 + 0.12 * pulse)
	(_me["mat"] as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 0.55 + 0.4 * pulse)
	var label := _me["label"] as Label3D
	label.modulate = col.lerp(Color.WHITE, 0.25)
	if _me_since < 0.0:
		_me_since = t
	var big := t - _me_since < YOU_BIG_S
	if not big and label.font_size != 40:
		label.text = "▼"
		label.font_size = 40
		label.outline_size = 14
	# Higher when zoomed out, so it stays clear of the ship and the ring on screen.
	var lift := 2.9 if big else 2.45
	label.position = Vector3(0.0, (lift + 0.25 * pulse) * clampf(_view_scale, 1.0, 3.0), 0.0)
