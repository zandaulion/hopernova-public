class_name HowToScene
extends Control

## One small moving picture of the How to play page: the gesture and what comes of it, in a
## loop, with the pilot's own ship and colour. Drawn in a 340×140 space fitted to the card.

enum Kind { HOP, PATH, LOOP, CAPTURE, RELIC, JET }

const SPACE := Vector2(340, 140)
const PLANETS: Array[Texture2D] = [
	preload("res://assets/textures/planet_amber_0.jpg"),
	preload("res://assets/textures/planet_ice_1.jpg"),
	preload("res://assets/textures/planet_ringed_0.jpg"),
	preload("res://assets/textures/planet_amber_1.jpg"),
	preload("res://assets/textures/planet_ice_0.jpg"),
	preload("res://assets/textures/planet_ringed_1.jpg"),
]
const INK_GOLD := Color(1.0, 0.8, 0.35)
const VORTEX := Color(0.66, 0.5, 1.0)
const RELIC := Color(1.0, 0.56, 0.92)
const GREY := Color(0.55, 0.62, 0.68)
const LOOP_S: Array[float] = [3.0, 3.8, 6.6, 5.0, 4.6, 4.0] # by Kind

var kind: Kind = Kind.HOP
var ship: Texture2D
var ship_tint := Color.WHITE
var mine := Color(0.4, 0.9, 1.0) # the pilot's colour
var _t := 0.0
var _fit := Transform2D.IDENTITY


static func make(p_kind: Kind) -> HowToScene:
	var s := HowToScene.new()
	s.kind = p_kind
	s.custom_minimum_size = Vector2(200, 104)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.clip_contents = true
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


func restart() -> void:
	_t = 0.0


## Shows one moment of the loop (0..1), for screenshots.
func show_at(share: float) -> void:
	_t = share * LOOP_S[kind]
	queue_redraw()


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_t = fmod(_t + delta, LOOP_S[kind])
		queue_redraw()


func _draw() -> void:
	var u := minf(size.x / SPACE.x, size.y / SPACE.y)
	_fit = Transform2D(0.0, Vector2(u, u), 0.0, (size - SPACE * u) * 0.5)
	draw_set_transform_matrix(_fit)
	match kind:
		Kind.HOP: _draw_hop()
		Kind.PATH: _draw_path()
		Kind.LOOP: _draw_loop()
		Kind.CAPTURE: _draw_capture()
		Kind.RELIC: _draw_relic()
		Kind.JET: _draw_jet()


# --- The six pictures ----------------------------------------------------------------

func _draw_hop() -> void:
	var a := Vector2(88, 100)
	var b := Vector2(238, 84)
	var fly := _span(0.9, 1.7)
	_planet(a, 30, 0, 1.0)
	_planet(b, 25, 1, _span(1.7, 2.1))
	if fly < 1.0:
		draw_arc(b, 33.0 + 1.5 * sin(_t * 7.0), 0.0, TAU, 48, MenuKit.CYAN, 2.5, true)
	var from := a + Vector2(8, -42)
	var to := b + Vector2(-8, -36)
	var top := Vector2(166, -8)
	_ship(_bezier(from, top, to, fly), _bezier_dir(from, top, to, fly).angle() if fly > 0.0 and fly < 1.0 else 0.0)
	_finger(Vector2(172, 112), 0.25, 0.45, 0.9)


func _draw_path() -> void:
	_planet(Vector2(38, 92), 27, 2, 1.0)
	_planet(Vector2(302, 88), 27, 3, _span(3.0, 3.4))
	var pts := PackedVector2Array()
	for i in 41:
		pts.append(_cubic(Vector2(52, 52), Vector2(120, -14), Vector2(196, 112), Vector2(292, 50), i / 40.0))
	var drawn := _span(0.4, 1.9)
	var ride := _span(0.8, 3.0)
	var n := int(drawn * 40.0) + 1
	if n > 1:
		var fade := 1.0 - _span(3.0, 3.5)
		draw_polyline(pts.slice(0, n), Color(INK_GOLD, 0.25 * fade), 12.0, true)
		draw_polyline(pts.slice(0, n), Color(INK_GOLD, fade), 4.0, true)
	var i0 := mini(int(ride * 40.0), 39)
	_ship(pts[i0].lerp(pts[i0 + 1], ride * 40.0 - i0), (pts[i0 + 1] - pts[i0]).angle() if ride > 0.0 and ride < 1.0 else 0.0)
	if drawn < 1.0:
		_touch(pts[n - 1], _span(0.1, 0.4))


func _draw_loop() -> void:
	var c := Vector2(170, 68)
	if _t < 2.8: # round a mine: fuel
		var closed := _span(0.4, 1.6)
		var boom := _span(1.6, 2.5)
		_ship(Vector2(52, 78), 0.0)
		if boom <= 0.0:
			_mine(c)
		_circle_stroke(c, 38.0, closed, INK_GOLD, 1.0 - boom)
		if closed < 1.0:
			_touch(c + Vector2.from_angle(-PI * 0.5 + TAU * closed) * 38.0, _span(0.1, 0.4))
		if boom > 0.0:
			draw_arc(c, 12.0 + 44.0 * boom, 0.0, TAU, 48, Color(MenuKit.CYAN, 0.8 * (1.0 - boom)), 3.0, true)
			for i in 5: # the fuel flies to the ship
				var from := c + Vector2.from_angle(i * TAU / 5.0) * 16.0
				draw_circle(from.lerp(Vector2(58, 78), ease(boom, 1.6)), 4.5, Color(MenuKit.CYAN, 1.0 - _span(2.4, 2.6)))
		return
	# Anywhere else: a vortex holds the ship until a tap flings it out.
	var drawn := _span(3.0, 3.8)
	var spin := _span(3.8, 5.7)
	var gone := _span(5.7, 6.4)
	_circle_stroke(c, 34.0, drawn, INK_GOLD, 1.0 - _span(3.8, 4.0))
	if spin > 0.0:
		for arm in 3:
			var pts := PackedVector2Array()
			for i in 19:
				pts.append(c + Vector2.from_angle(_t * 5.0 + arm * TAU / 3.0 + i * 0.16) * (6.0 + i * 1.7))
			draw_polyline(pts, Color(VORTEX, 0.85 * (1.0 - gone)), 3.0, true)
	var turn := PI + spin * TAU * 2.125 # ends above left, moving up and to the right
	var hold := c + Vector2.from_angle(turn) * 30.0
	if drawn < 1.0:
		_touch(c + Vector2.from_angle(-PI * 0.5 + TAU * drawn) * 34.0, 1.0)
	if spin <= 0.0:
		_ship(Vector2(52, 78).lerp(c + Vector2(-30, 0), _span(3.4, 3.8)), 0.0)
	elif gone <= 0.0:
		_ship(hold, turn + PI * 0.5)
	else:
		var out := Vector2.from_angle(turn + PI * 0.5)
		draw_line(hold, hold + out * 190.0 * gone, Color(VORTEX, 0.5 * (1.0 - gone)), 6.0, true)
		_ship(hold + out * 190.0 * gone, out.angle())
	_finger(Vector2(282, 104), 5.2, 5.5, 5.9)


func _draw_capture() -> void:
	var c := Vector2(170, 70)
	var spots: Array[Vector2] = [Vector2(104, 98), Vector2(112, 40), Vector2(228, 38), Vector2(238, 96)]
	var stops: Array[Vector2] = []
	for s in spots:
		stops.append(s + Vector2(0, -21))
	stops.append(c + Vector2(0, -4))
	var won := _span(3.4, 3.8)
	# The cluster ring: a part for each planet and one for the beacon.
	for i in 5:
		var on := _span(0.4 + i * 0.7, 0.6 + i * 0.7)
		var a0 := PI * 0.75 + i * TAU / 5.0
		var gap := 0.07 * (1.0 - won)
		_oval_arc(c, Vector2(128, 65), a0 + gap, a0 + TAU / 5.0 - gap, GREY.lerp(mine, on), 3.0 + 2.0 * won)
	if won > 0.0:
		_oval_arc(c, Vector2(128, 65), 0.0, TAU, Color(mine, 0.25 * won), 12.0)
	for i in 4:
		_planet(spots[i], 15, i + 1, _span(0.4 + i * 0.7, 0.8 + i * 0.7))
	_beacon(c, _span(3.2, 3.5))
	var leg := clampf((_t - 0.5) / 0.7, 0.0, 4.0)
	var k := mini(int(leg), 3)
	var part := ease(clampf((leg - k) * 1.5, 0.0, 1.0), -1.8)
	if won < 1.0:
		_ship(stops[k].lerp(stops[k + 1], part), 0.0, 24.0)


func _draw_relic() -> void:
	var start := Vector2(48, 66)
	var relic := Vector2(150, 50)
	var beacon := Vector2(278, 78)
	var go := _span(0.4, 1.4)
	var carry := _span(1.7, 3.1)
	var paid := _span(3.1, 4.0)
	_planet(Vector2(48, 106), 24, 4, 1.0)
	_beacon(beacon, 1.0)
	if paid > 0.0:
		draw_arc(beacon, 16.0 + 44.0 * paid, 0.0, TAU, 48, Color(RELIC, 0.9 * (1.0 - paid)), 3.0, true)
	var pos := start.lerp(relic, ease(go, -1.8)).lerp(beacon + Vector2(-46, -6), ease(carry, -1.8))
	_ship(pos, 0.0)
	if go < 1.0:
		_sparkle(relic + Vector2(0, 2.0 * sin(_t * 4.0)), 15.0)
	elif carry < 1.0:
		_sparkle(pos + Vector2(0, -27), 11.0)
	elif paid < 1.0:
		_sparkle((pos + Vector2(0, -27)).lerp(beacon, ease(paid, 0.5)), 11.0 * (1.0 - paid * 0.6))


func _draw_jet() -> void:
	var from := Vector2(56, 48)
	var to := Vector2(290, 48)
	for c: Vector2 in [from, to]:
		draw_arc(c, 36.0, 0.0, TAU, 48, Color(mine if c == from else GREY, 0.7), 2.5, true)
	_planet(from + Vector2(-14, 13), 9, 0, 1.0)
	_planet(from + Vector2(-10, -16), 7, 1, 1.0)
	_planet(to + Vector2(12, 14), 9, 2, 0.0)
	_planet(to + Vector2(12, -14), 8, 3, 0.0)
	# Step one: the button.
	var armed := _t > 0.8 and _t < 3.2
	var pill := Rect2(20, 100, 78, 32)
	draw_style_box(_pill_box(armed), pill)
	var bolt := PackedVector2Array()
	for p: Vector2 in [Vector2(3, -11), Vector2(-7, 2), Vector2(-1, 2), Vector2(-3, 11), Vector2(7, -2), Vector2(1, -2)]:
		bolt.append(pill.get_center() + p)
	draw_colored_polygon(bolt, MenuKit.CYAN_INK if armed else MenuKit.CYAN)
	_finger(pill.get_center() + Vector2(14, 6), 0.3, 0.6, 1.0)
	# Step two: the swipe, and the ship goes the same way.
	var swipe := _span(1.3, 2.1)
	var a := Vector2(136, 116)
	var b := Vector2(256, 116)
	if _t > 1.1 and _t < 2.5:
		var tip := a.lerp(b, swipe)
		draw_line(a, tip, Color(MenuKit.CYAN, 0.35), 8.0, true)
		_touch(tip, _span(1.1, 1.3) * (1.0 - _span(2.2, 2.5)))
	var fly := ease(_span(1.6, 3.1), -1.6)
	var pos := (from + Vector2(16, 0)).lerp(to + Vector2(-12, 0), fly)
	if fly > 0.0:
		var fade := 1.0 - _span(3.0, 3.5)
		draw_line(from + Vector2(16, 0), pos, Color(MenuKit.CYAN, 0.25 * fade), 13.0, true)
		draw_line(from + Vector2(16, 0), pos, Color(0.88, 0.97, 1.0, 0.9 * fade), 4.0, true)
	_ship(pos, 0.0, 26.0)


# --- The parts they are made of ------------------------------------------------------

## 0 before `from` seconds of the loop, 1 after `to`.
func _span(from: float, to: float) -> float:
	return clampf((_t - from) / (to - from), 0.0, 1.0)


func _bezier(a: Vector2, top: Vector2, b: Vector2, t: float) -> Vector2:
	return a.lerp(top, t).lerp(top.lerp(b, t), t)


func _bezier_dir(a: Vector2, top: Vector2, b: Vector2, t: float) -> Vector2:
	return (top - a).lerp(b - top, t)


func _cubic(a: Vector2, b: Vector2, c: Vector2, d: Vector2, t: float) -> Vector2:
	return _bezier(a, b, c, t).lerp(_bezier(b, c, d, t), t)


## A painted planet, lit from the top left. `owned` 0..1: from grey to the pilot's colour.
func _planet(c: Vector2, r: float, look: int, owned: float) -> void:
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	for i in 40:
		var d := Vector2.from_angle(i * TAU / 40.0)
		var light := 0.72 + 0.28 * d.dot(Vector2(-0.7, -0.7))
		pts.append(c + d * r)
		uvs.append(Vector2(0.5 + d.x * 0.2, 0.5 + d.y * 0.4))
		cols.append(Color(light, light, light))
	draw_polygon(pts, cols, uvs, PLANETS[look])
	if owned < 1.0:
		draw_circle(c, r, Color(0.2, 0.25, 0.3, 0.68 * (1.0 - owned)))
	draw_arc(c, r + 4.0, 0.0, TAU, 48, GREY.lerp(mine, owned), 2.0, true)


func _ship(at: Vector2, angle: float, height := 32.0) -> void:
	if ship == null:
		return
	# The picture's nose points right: flying left it is mirrored, never upside down.
	var left := absf(wrapf(angle, -PI, PI)) > PI * 0.5
	var turn := Transform2D(angle, Vector2(1, -1 if left else 1), 0.0, at)
	draw_set_transform_matrix(_fit * turn)
	draw_texture_rect(ship, Rect2(-height * 0.8, -height * 0.5, height * 1.6, height), false, ship_tint)
	draw_set_transform_matrix(_fit)


## A fingertip on the screen.
func _touch(at: Vector2, alpha: float) -> void:
	draw_circle(at, 11.0, Color(1, 1, 1, 0.28 * alpha))
	draw_arc(at, 11.0, 0.0, TAU, 32, Color(1, 1, 1, 0.95 * alpha), 2.5, true)


## A tap: the fingertip comes, presses at `down` seconds with a ripple, and goes.
func _finger(at: Vector2, from: float, down: float, to: float) -> void:
	if _t < from or _t > to:
		return
	var press := _span(down, to)
	_touch(at, minf(_span(from, down), 1.0 - press * press))
	if press > 0.0:
		draw_arc(at, 11.0 + 18.0 * press, 0.0, TAU, 40, Color(1, 1, 1, 0.8 * (1.0 - press)), 2.0, true)


func _circle_stroke(c: Vector2, r: float, share: float, col: Color, alpha: float) -> void:
	if share <= 0.0 or alpha <= 0.0:
		return
	var a1 := -PI * 0.5 + TAU * share
	draw_arc(c, r, -PI * 0.5, a1, 56, Color(col, 0.25 * alpha), 11.0, true)
	draw_arc(c, r, -PI * 0.5, a1, 56, Color(col, alpha), 4.0, true)


func _oval_arc(c: Vector2, r: Vector2, a0: float, a1: float, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in 33:
		var a := lerpf(a0, a1, i / 32.0)
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_polyline(pts, col, w, true)


func _mine(c: Vector2) -> void:
	var col := Color(1.0, 0.16, 0.38)
	for i in 8:
		var d := Vector2.from_angle(i * TAU / 8.0 + _t * 0.6)
		draw_line(c + d * 11.0, c + d * 19.0, col, 3.0, true)
	draw_circle(c, 12.0, Color(0.16, 0.05, 0.09))
	draw_arc(c, 12.0, 0.0, TAU, 32, col, 2.5, true)
	draw_circle(c, 4.0 + sin(_t * 8.0), col)


## The ★ beacon: an outline while dark, filled in the pilot's colour once lit.
func _beacon(c: Vector2, lit: float) -> void:
	var pts := PackedVector2Array()
	for i in 11:
		pts.append(c + Vector2.from_angle(-PI * 0.5 + i * PI / 5.0) * (17.0 if i % 2 == 0 else 7.5))
	if lit > 0.0:
		draw_circle(c, 27.0 + 1.5 * sin(_t * 4.0), Color(mine, 0.2 * lit))
		draw_colored_polygon(pts.slice(0, 10), Color(mine, lit))
	draw_polyline(pts, Color.WHITE.lerp(mine.lightened(0.4), lit), 2.5, true)


## The ✦ star relic.
func _sparkle(c: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		pts.append(c + Vector2.from_angle(-PI * 0.5 + i * PI / 4.0) * (r if i % 2 == 0 else r * 0.34))
	draw_circle(c, r * 1.1, Color(RELIC, 0.18))
	draw_colored_polygon(pts, RELIC)


func _pill_box(on: bool) -> StyleBoxFlat:
	if _pills.is_empty():
		_pills = [MenuKit.box(Color(0.04, 0.16, 0.21), MenuKit.CYAN, 16), MenuKit.box(MenuKit.CYAN, Color.WHITE, 16)]
	return _pills[1 if on else 0]


var _pills: Array[StyleBoxFlat] = [] # kept: drawing happens after _draw returns
