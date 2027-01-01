class_name HullBreak
extends Control

## What you see when the hull gives out: light breaks through the ship and it bursts into
## pieces (BREAK), its light flies to the beacon it comes back at (TRIP), and the pieces
## close up into the ship again (RETURN). Ink and starlight, no fire.
## This only keeps the time, draws, and says where the camera looks. The rules have moved
## everything already; the game manager moves the ship on `departed` and wakes it on `finished`.
## It keeps real time, so slowing the world (solo) does not make it longer.

signal burst
signal departed
signal arrived
signal finished

enum Phase { NONE, BREAK, TRIP, DIVE, RETURN }

const BREAK_S := 1.0
const TRIP_S := 1.0
const RETURN_S := 0.5
const OPEN_S := 0.28 # a far trip: the map grows out of its corner, at the start of TRIP
const DIVE_S := 0.7 # a far trip: the map zooms in on the beacon and becomes the world
const DIVE_Z := 85.0 # how high the camera waits behind the map: as far as a player can zoom out
const BURST_AT := 0.32 # seconds into BREAK: until then the ship only cracks
const SKIP_AFTER := 0.8 # a tap before this is a tap that was meant for the game
const PIECES := 16
const CLOSE_Z := 15.0

var phase: Phase = Phase.NONE
var _t := 0.0
var _burst_done := false
var _solo := true
var _far := false
var _from := Vector3.ZERO
var _dest := Vector3.ZERO
var _cam_from := Vector2.ZERO
var _user_z := 18.6
## How many times bigger the world is drawn at the player's zoom than on the open map. The map
## and the camera both follow it, so one melts into the other without a jump.
var dive_ratio := 70.0
var _color := Color.WHITE
var _relics: Array[Vector3] = [] # the way each lost relic flies, in metres
var _pieces: Array[Dictionary] = []
var _cracks: Array[PackedVector2Array] = []
var _shine: Control # the additive half: light, line, flash
var _spot: Texture2D
var _dice := RandomNumberGenerator.new() # its own, so the game's seeded dice are left alone


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spot = CollectLights.spot_texture()
	_shine = Control.new()
	_shine.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_shine.material = add
	_shine.draw.connect(_draw_shine)
	add_child(_shine)
	visible = false


func is_running() -> bool:
	return phase != Phase.NONE


## from: where the ship broke. dest: where it comes back. When far, the map shows the trip and
## the camera cuts over behind it; otherwise dest is the copy nearest to from, and it flies.
func start(from: Vector3, dest: Vector3, far: bool, solo: bool, color: Color, relics: Array[Vector3], cam_from: Vector2, user_z: float) -> void:
	_from = from
	_dest = dest
	_far = far
	_solo = solo
	_color = color
	_relics = relics
	_cam_from = cam_from
	_user_z = user_z
	_t = 0.0
	_burst_done = false
	phase = Phase.BREAK
	visible = true
	_make_pieces()


func shift_for_wrap(shift: Vector3) -> void:
	_from += shift
	_dest += shift


func stop() -> void:
	phase = Phase.NONE
	visible = false


func is_far() -> bool:
	return _far


## 0..1 of the way along the trip.
func trip_share() -> float:
	if phase == Phase.TRIP:
		return smoothstep(0.0, 1.0, (_t - OPEN_S) / (TRIP_S - OPEN_S) if _far else _t / TRIP_S)
	return 1.0 if phase == Phase.DIVE or phase == Phase.RETURN else 0.0


## 0..1: the map growing from its corner to the middle.
func open_share() -> float:
	return smoothstep(0.0, 1.0, _t / OPEN_S) if phase == Phase.TRIP else trip_share()


## 0..1: from the whole map down to the player's own view.
func dive_share() -> float:
	return smoothstep(0.0, 1.0, _t / DIVE_S) if phase == Phase.DIVE else (1.0 if phase == Phase.RETURN else 0.0)


## Solo only: how fast the world runs. Slowest as the ship cracks, normal when it leaves.
func world_speed() -> float:
	return lerpf(0.3, 1.0, smoothstep(0.55, 1.0, _t / BREAK_S)) if phase == Phase.BREAK else 1.0


func camera_at() -> Vector2:
	var a := Vector2(_from.x, _from.y)
	var b := Vector2(_dest.x, _dest.y)
	match phase:
		Phase.BREAK:
			return _cam_from.lerp(a, smoothstep(0.0, 0.6, _t))
		Phase.TRIP:
			if _far:
				return a if trip_share() < 0.5 else b
			return a.lerp(b, trip_share())
	return b


func camera_z() -> float:
	var close := minf(_user_z * 0.72, CLOSE_Z)
	match phase:
		Phase.BREAK:
			return lerpf(_user_z, close, smoothstep(0.0, 0.7, _t))
		Phase.TRIP:
			if _far:
				return close if trip_share() < 0.5 else maxf(DIVE_Z, _user_z)
			return lerpf(close, _user_z, smoothstep(0.0, 0.6, _t / TRIP_S)) * (1.0 + 0.25 * sin(PI * _t / TRIP_S))
		Phase.DIVE:
			return minf(_user_z * pow(dive_ratio, 1.0 - dive_share()), maxf(DIVE_Z, _user_z))
	return _user_z


## A tap or the space bar goes straight to the return. In a match the wait is the penalty.
func skip() -> bool:
	if not _solo or phase == Phase.NONE or phase == Phase.RETURN:
		return false
	if phase == Phase.BREAK:
		if _t < SKIP_AFTER:
			return false
		_go(Phase.TRIP)
	_go(Phase.RETURN)
	return true


func _unhandled_input(event: InputEvent) -> void:
	if phase == Phase.NONE:
		return
	var touch := event as InputEventScreenTouch
	var key := event as InputEventKey
	if (touch and touch.pressed) or (key and key.pressed and not key.echo and key.keycode == KEY_SPACE):
		skip()


func _process(delta: float) -> void:
	if phase != Phase.NONE:
		advance(delta / maxf(Engine.time_scale, 0.01))


func advance(seconds: float) -> void:
	_t += seconds
	if phase == Phase.BREAK and not _burst_done and _t >= BURST_AT:
		_burst_done = true
		burst.emit()
	if phase == Phase.BREAK and _t >= BREAK_S:
		_go(Phase.TRIP, _t - BREAK_S)
	if phase == Phase.TRIP and _t >= TRIP_S:
		_go(Phase.DIVE if _far else Phase.RETURN, _t - TRIP_S)
	if phase == Phase.DIVE and _t >= DIVE_S:
		_go(Phase.RETURN, _t - DIVE_S)
	if phase == Phase.RETURN and _t >= RETURN_S:
		stop()
		finished.emit()
	queue_redraw()
	_shine.queue_redraw()


func _go(next: Phase, over: float = 0.0) -> void:
	phase = next
	_t = over
	if next == Phase.TRIP:
		departed.emit()
	elif next == Phase.RETURN:
		arrived.emit()


func _make_pieces() -> void:
	_pieces.clear()
	_cracks.clear()
	for i in PIECES:
		var a := TAU * (i + _dice.randf_range(-0.3, 0.3)) / PIECES
		var out := Vector2.from_angle(a)
		var r := _dice.randf_range(0.18, 0.4)
		var shape := PackedVector2Array()
		var corners := _dice.randi_range(3, 4)
		for k in corners:
			shape.append(Vector2.from_angle(TAU * k / corners + _dice.randf_range(-0.35, 0.35)) * r * _dice.randf_range(0.7, 1.25))
		_pieces.append({"rest": Vector2(out.x * 0.75, out.y * 0.4) * _dice.randf_range(0.35, 1.0), "fly": out * _dice.randf_range(1.6, 4.2),
			"spin": _dice.randf_range(-5.0, 5.0), "shape": shape, "shade": _dice.randf_range(-0.35, 0.45)})
	for i in 6:
		var line := PackedVector2Array([Vector2.ZERO])
		var dir := Vector2.from_angle(TAU * (i + _dice.randf_range(-0.3, 0.3)) / 6.0)
		for k in 4:
			line.append(line[-1] + dir.rotated(_dice.randf_range(-0.7, 0.7)) * 0.28)
		_cracks.append(line)


# --- Drawing: everything hangs on the world and is drawn over it ---------------------------

func _screen(world: Vector3) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	return cam.unproject_position(world) - global_position if cam else size * 0.5


## Pixels per metre where the ship flies.
func _scale_px() -> float:
	return maxf(8.0, _screen(_from + Vector3.RIGHT).distance_to(_screen(_from)))


## The pieces: how far out they are, 0 (the whole ship) to 1.
func _draw() -> void:
	match phase:
		Phase.BREAK:
			if _burst_done:
				var t := (_t - BURST_AT) / (BREAK_S - BURST_AT)
				_draw_pieces(_screen(_from), 1.0 - exp(-3.2 * t), t, 1.0)
		Phase.TRIP: # drawn into the light as it leaves
			var t := _t / (TRIP_S * 0.3)
			if t < 1.0 and not _far:
				_draw_pieces(_screen(_from.lerp(_dest, trip_share())), 1.0 - t * t, 1.0 + t, 1.0 - t)
		Phase.RETURN:
			var t := _t / RETURN_S
			if t < 0.8:
				_draw_pieces(_screen(_dest), pow(1.0 - t / 0.8, 1.6), 1.0 - t / 0.8, minf(1.0, t * 5.0))


func _draw_pieces(at: Vector2, out: float, turn: float, alpha: float) -> void:
	var px := _scale_px()
	for p in _pieces:
		var pos: Vector2 = at + ((p["rest"] as Vector2) + (p["fly"] as Vector2) * out) * px
		var shade: float = p["shade"]
		var col := _color.lightened(shade) if shade > 0.0 else _color.darkened(-shade)
		var pts := PackedVector2Array()
		for c in (p["shape"] as PackedVector2Array):
			pts.append(pos + c.rotated(float(p["spin"]) * turn) * px)
		draw_colored_polygon(pts, Color(col, alpha))
		pts.append(pts[0])
		draw_polyline(pts, Color(col.lightened(0.6), alpha), maxf(1.0, px * 0.03), true)


func _draw_shine() -> void:
	var px := _scale_px()
	match phase:
		Phase.BREAK:
			var at := _screen(_from)
			if not _burst_done:
				var g := _t / BURST_AT
				_glow(at, px * (0.8 + 1.4 * g), Color(_color, 0.35 + 0.4 * g))
				for c in _cracks:
					_draw_crack(at, c, g, px)
			else:
				var t := (_t - BURST_AT) / (BREAK_S - BURST_AT)
				_ring(at, px * (0.6 + 5.5 * (1.0 - exp(-3.0 * t))), 1.0 - t)
				_glow(at, px * lerpf(4.5, 1.7, minf(1.0, t * 2.0)), Color(_color.lerp(Color.WHITE, 0.4), lerpf(0.85, 0.6, t)))
				_glow(at, px * 1.1, Color.WHITE)
				_draw_relics(at, t, px)
		Phase.TRIP:
			if not _far:
				_draw_trip(px)
		Phase.DIVE: # the light waits where the map showed it
			var at := _screen(_dest)
			_glow(at, px * 3.0, Color(_color, dive_share()))
			_glow(at, px * 1.3, Color(1, 1, 1, dive_share()))
		Phase.RETURN:
			var t := _t / RETURN_S
			var at := _screen(_dest)
			_ring(at, px * (3.6 * (1.0 - t) + 0.9), t * 0.8)
			_glow(at, px * (1.5 + 1.6 * sin(PI * t)), Color(_color.lerp(Color.WHITE, 0.5), 0.75 * (1.0 - t * t)))


func _draw_crack(at: Vector2, line: PackedVector2Array, grown: float, px: float) -> void:
	var pts := PackedVector2Array()
	for p in line:
		pts.append(at + p * px * grown)
	_shine.draw_polyline(pts, Color(_color.lerp(Color.WHITE, 0.3), 0.5), px * 0.13, true)
	_shine.draw_polyline(pts, Color(1, 1, 1, 0.95), px * 0.045, true)


## Lost relics go back to where they were found: each star leaves that way.
func _draw_relics(at: Vector2, t: float, px: float) -> void:
	for i in _relics.size():
		var go := Vector2(_relics[i].x, -_relics[i].y)
		var dir := go.normalized() if go.length() > 1.0 else Vector2.UP
		var way := dir.rotated(sin(i * 2.4) * 0.35 * (1.0 - t)) * px * 13.0 * t * t + dir * px * 1.2 * t
		var fade := 1.0 - smoothstep(0.75, 1.0, t)
		for k in 5:
			_glow(at + way * (1.0 - k * 0.07), px * 0.42 * (1.0 - k * 0.14), Color(CollectLights.RELIC, 0.4 * fade))
		var star := CollectLights.star_points(at + way, px * 0.45, t * 5.0 + i)
		_shine.draw_colored_polygon(star.slice(0, 8), Color(CollectLights.RELIC, fade))
		_shine.draw_polyline(star, Color(1, 0.9, 1, fade), 2.0, true)


func _draw_trip(px: float) -> void:
	var u := trip_share()
	var a := _screen(_from)
	var b := _screen(_dest)
	var at := a.lerp(b, u)
	_shine.draw_line(a, b, Color(_color, 0.22), px * 0.35, true)
	_shine.draw_line(at, b, Color(_color.lerp(Color.WHITE, 0.5), 0.75), maxf(2.0, px * 0.08), true)
	_glow(b, px * (1.6 + 0.4 * sin(_t * 9.0)), Color(_color, 0.5))
	var tail := (a - at).limit_length(px * 7.0)
	for k in range(14, 0, -1):
		var s := 1.0 - k / 15.0
		_glow(at + tail * (k / 14.0), px * (0.4 + 1.1 * s), Color(_color, 0.75 * s))
	_glow(at, px * 3.0, _color)
	for i in 2:
		_glow(at, px * 1.3, Color.WHITE)


func _ring(at: Vector2, radius: float, strength: float) -> void:
	_shine.draw_arc(at, radius, 0.0, TAU, 56, Color(_color.lerp(Color.WHITE, 0.35), 0.8 * clampf(strength, 0.0, 1.0)), maxf(2.0, radius * 0.05), true)


func _glow(at: Vector2, radius: float, col: Color) -> void:
	_shine.draw_texture_rect(_spot, Rect2(at - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, col)
