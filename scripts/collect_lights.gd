class_name CollectLights
extends Control

## What you collect flies to what it fills: lights to the fuel and hull bars, a star to the
## relic counter. A bar that fills steadily (a charge or repair planet) shimmers. Only the picture takes time: the rules have given everything already, and the HUD
## asks on_the_way(), relics_on_the_way() and relics_to_fill() for what not to show yet.
## Lights are drawn by hand in one node, so a row of orbs costs next to nothing.

signal bars_changed()
signal relics_changed()

const MAX_LIGHTS := 20
const FLIGHT_S := 0.7
const STAGGER_S := 0.045
const FLASH_S := 0.55
const FILL_EVERY_S := 0.22
const TRAIL := 12
const BEAT_S := 1.5 # the counter's heartbeat while relics are on board
const RELIC := Color(1.0, 0.5, 0.9)
const RELIC_CORE := Color(1.0, 0.93, 0.98)

var _fuel_bar: ProgressBar
var _hull_bar: ProgressBar
var _counter: Control
var _lights: Array[Dictionary] = []
var _falling: Array[Dictionary] = []
var _flashes: Array[Dictionary] = [] # parts of a bar just filled: {bar, a, b, t, color}
var _glows := {} # bar -> [strength, color]
var _shimmer := {} # bar -> seconds left
var _drain := 0.0 # seconds left of the hull bar losing light
var _counter_glow := 0.0
var _carried := 0
var _beat := 0.0 # where in the heartbeat, 0..1
var _pop: Tween
var _ring := StyleBoxFlat.new()
var _to_fill := 0
var _fill_t := 0.0
var _clock := 0.0
var _spot: GradientTexture2D
var _dice := RandomNumberGenerator.new() # its own, so the game's seeded dice are left alone


func setup(fuel_bar: ProgressBar, hull_bar: ProgressBar, counter: Control) -> void:
	_fuel_bar = fuel_bar
	_hull_bar = hull_bar
	_counter = counter
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = add
	_spot = spot_texture()
	_ring.draw_center = false
	_ring.set_border_width_all(3)


## A round soft light, white: tinted where it is drawn.
static func ring_texture() -> GradientTexture2D:
	var tex := spot_texture()
	var band := Gradient.new()
	band.offsets = PackedFloat32Array([0.0, 0.72, 0.88, 0.95, 1.0])
	band.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0)])
	tex.width = 128
	tex.height = 128
	tex.gradient = band
	return tex


static func spot_texture() -> GradientTexture2D:
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.3, Color(1, 1, 1, 0.5))
	var tex := GradientTexture2D.new()
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.gradient = fade
	return tex


## Everything lands at once (a new universe, the title).
func clear() -> void:
	_lights.clear()
	_falling.clear()
	_flashes.clear()
	_glows.clear()
	_shimmer.clear()
	_drain = 0.0
	_counter_glow = 0.0
	_to_fill = 0
	bars_changed.emit()
	relics_changed.emit()


## gained: what really went in, in the bar's units; 0 when it was full already.
func fuel(from: Vector2, gained: float, color: Color, lights: int) -> void:
	_fill(_fuel_bar, from, gained, color, lights)


func hull(from: Vector2, gained: float, color: Color, lights: int) -> void:
	_fill(_hull_bar, from, gained, color, lights)


## Called every frame while a bar fills by itself.
func shimmer(hull_bar: bool) -> void:
	_shimmer[_hull_bar if hull_bar else _fuel_bar] = 0.3


## Called every frame while the hull wears away (the void, a crimson planet): the other way round.
func drain() -> void:
	_drain = 0.3


func _fill(bar: ProgressBar, from: Vector2, gained: float, color: Color, lights: int) -> void:
	var n := clampi(lights, 1, maxi(1, MAX_LIGHTS - _lights.size()))
	if _lights.size() >= MAX_LIGHTS: # a crowd: the last light takes it along
		for l in _lights:
			if l.get("bar") == bar:
				l["gain"] += gained
				return
	for i in n:
		_send(from, color, i * STAGGER_S, 20.0, {"bar": bar, "gain": gained / n})


## One relic from where it was. carried: it still has to reach a beacon.
func relic(from: Vector2, carried: bool) -> void:
	_send(from, RELIC, 0.0, 32.0, {"relic": true, "carried": carried})
	relics_changed.emit()


## Carried relics were banked: the hollow stars on the counter fill one by one.
func bank(count: int) -> void:
	for l in _lights:
		if l.get("carried", false):
			l["carried"] = false
			count -= 1 # still flying: it lands as a full one
	_to_fill += maxi(0, count)
	_fill_t = FILL_EVERY_S
	relics_changed.emit()


## The hull broke: the carried stars drop off the counter.
func lose(count: int) -> void:
	_lights = _lights.filter(func(l: Dictionary) -> bool: return not l.get("carried", false))
	var at := _target(_counter)
	for i in mini(count, 8):
		_falling.append({"p": at + Vector2(_dice.randf_range(-24, 24), 0), "v": Vector2(_dice.randf_range(-170, 20), _dice.randf_range(-150, -60)),
			"t": -0.12 * i, "turn": _dice.randf_range(-3.0, 3.0)})
	relics_changed.emit()


func on_the_way(bar: ProgressBar) -> float:
	var sum := 0.0
	for l in _lights:
		if l.get("bar") == bar:
			sum += float(l["gain"])
	return sum


func relics_on_the_way(carried: bool) -> int:
	return _lights.filter(func(l: Dictionary) -> bool: return l.has("relic") and l["carried"] == carried).size()


func relics_to_fill() -> int:
	return _to_fill


## How many hollow stars the counter shows: while there are any its
## heart beats, as a reminder to take them to a beacon.
func set_carried(count: int) -> void:
	if _carried == 0 and count > 0:
		_beat = 0.0
	_carried = count


func _send(from: Vector2, color: Color, delay: float, size_px: float, what: Dictionary) -> void:
	var to := _target(what.get("bar", _counter))
	var away := (from - to).normalized() if from.distance_to(to) > 1.0 else Vector2.UP
	# First a little outwards, each its own way, then over to the target.
	var out := away.rotated(_dice.randf_range(-1.1, 1.1)) * _dice.randf_range(60.0, 130.0)
	var l := {"from": from, "bend": from + out, "t": -delay / FLIGHT_S, "color": color, "size": size_px}
	l.merge(what)
	_lights.append(l)


## Where lights land: the end of the bar's filled part, or the counter's star.
func _target(c: Control) -> Vector2:
	if c == null or not c.is_inside_tree():
		return size * 0.5
	var r := c.get_global_rect()
	var at := r.get_center()
	if c is ProgressBar:
		at.x = _bar_x(c, c.value)
	return at - global_position


func _bar_x(bar: ProgressBar, value: float) -> float:
	var r := bar.get_global_rect()
	var share := clampf(value / maxf(bar.max_value, 1.0), 0.0, 1.0)
	return r.end.x - r.size.x * share if bar.is_layout_rtl() else r.position.x + r.size.x * share


func _process(delta: float) -> void:
	_clock += delta
	for bar in _glows:
		_glows[bar][0] = maxf(0.0, _glows[bar][0] - delta * 2.2)
	for bar in _shimmer:
		_shimmer[bar] = maxf(0.0, _shimmer[bar] - delta)
	_drain = maxf(0.0, _drain - delta)
	_counter_glow = maxf(0.0, _counter_glow - delta * 1.8)
	_beat = fposmod(_beat + delta / BEAT_S, 1.0)
	if _pop == null or not _pop.is_running():
		_counter.pivot_offset = _counter.size * 0.5
		_counter.scale = Vector2.ONE * (1.0 + 0.07 * _swell())
	var landed: Array[Dictionary] = []
	for l in _lights:
		l["t"] += delta / FLIGHT_S
		if l["t"] >= 1.0:
			landed.append(l)
	if not landed.is_empty():
		_lights = _lights.filter(func(l: Dictionary) -> bool: return l["t"] < 1.0)
		for l in landed:
			_land(l)
	for f in _flashes:
		f["t"] += delta / FLASH_S
	_flashes = _flashes.filter(func(f: Dictionary) -> bool: return f["t"] < 1.0)
	for f in _falling:
		f["t"] += delta
		if f["t"] > 0.0:
			f["v"] += Vector2(0, 620) * delta
			f["p"] += f["v"] * delta
	_falling = _falling.filter(func(f: Dictionary) -> bool: return f["t"] < 1.0)
	if _to_fill > 0:
		_fill_t -= delta
		if _fill_t <= 0.0:
			_fill_t = FILL_EVERY_S
			_to_fill -= 1
			_pop_counter()
			relics_changed.emit()
	queue_redraw()


func _land(l: Dictionary) -> void:
	if l.has("relic"):
		_pop_counter()
		relics_changed.emit()
		return
	var bar: ProgressBar = l["bar"]
	var before := bar.value
	bars_changed.emit() # the HUD moves the bar by this light's share
	_glows[bar] = [1.0, l["color"] if float(l["gain"]) > 0.01 else Color.WHITE]
	if bar.value > before:
		_flashes.append({"bar": bar, "a": before, "b": bar.value, "t": 0.0, "color": l["color"]})


func _pop_counter() -> void:
	_counter_glow = 1.0
	_counter.pivot_offset = _counter.size * 0.5
	if _pop:
		_pop.kill()
	_pop = _counter.create_tween()
	_pop.tween_property(_counter, "scale", Vector2(1.16, 1.16), 0.08).set_ease(Tween.EASE_OUT)
	_pop.tween_property(_counter, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Where a light is at t (0..1): slow at first, fast at the end.
func _at(l: Dictionary, t: float, to: Vector2) -> Vector2:
	var e := t * t * (1.6 - 0.6 * t)
	var from: Vector2 = l["from"]
	var bend: Vector2 = l["bend"]
	return from.lerp(bend, e).lerp(bend.lerp(to, e), e) + (bend - from) * 0.55 * sin(PI * minf(1.0, t * 1.35)) * (1.0 - t)


func _draw() -> void:
	if _fuel_bar == null:
		return
	_draw_bars()
	_draw_counter()
	var goals := {_fuel_bar: _target(_fuel_bar), _hull_bar: _target(_hull_bar), _counter: _target(_counter)}
	for l in _lights:
		var t: float = l["t"]
		if t < 0.0:
			continue
		var to: Vector2 = goals[l.get("bar", _counter)]
		var big: float = l["size"] * (1.0 - 0.35 * t)
		var col: Color = l["color"]
		for k in range(TRAIL, 0, -1):
			var back := t - k * 0.02
			if back > 0.0:
				var share := 1.0 - float(k) / (TRAIL + 1)
				_glow(_at(l, back, to), big * (0.5 + 0.7 * share), Color(col, 0.5 * share))
		var p := _at(l, t, to)
		_glow(p, big * 1.9, Color(col, 0.9))
		if l.has("relic"):
			_star(p, big * (1.0 + 0.5 * sin(PI * minf(1.0, t * 1.6))), _clock * 2.4, col, RELIC_CORE)
		else:
			_glow(p, big * 0.75, Color.WHITE)
	for f in _falling:
		if f["t"] > 0.0:
			var a := 1.0 - float(f["t"])
			_star(f["p"], 15.0, float(f["turn"]) * float(f["t"]), Color(RELIC, a), Color(0, 0, 0, 0))


func _draw_bars() -> void:
	for bar in _glows:
		if _glows[bar][0] > 0.0:
			draw_texture_rect(_spot, _rect(bar).grow_individual(26, 20, 26, 20), false, Color(_glows[bar][1], 0.5 * _glows[bar][0]))
	for bar in _shimmer:
		if _shimmer[bar] > 0.0: # a soft light runs along the filled part
			var r := _rect(bar)
			var from := r.end.x if bar.is_layout_rtl() else r.position.x
			var x := lerpf(from, _bar_x(bar, bar.value) - global_position.x, fposmod(_clock * 0.9, 1.0))
			var fade: float = sin(PI * fposmod(_clock * 0.9, 1.0)) * minf(1.0, _shimmer[bar] / 0.3)
			draw_texture_rect(_spot, Rect2(x - 34, r.position.y - 5, 68, r.size.y + 10), false, Color(1, 1, 1, 0.8 * fade))
	if _drain > 0.0: # red lights run back along the filled part and out of its end
		var r := _rect(_hull_bar)
		var from := r.end.x if _hull_bar.is_layout_rtl() else r.position.x
		var out := -1.0 if _hull_bar.is_layout_rtl() else 1.0
		var end := _bar_x(_hull_bar, _hull_bar.value) - global_position.x
		for k in 2:
			var t := fposmod(_clock * 1.1 + k * 0.5, 1.0)
			var x := lerpf(maxf(from, end - 90.0) if out > 0.0 else minf(from, end + 90.0), end + out * 34.0, t * t)
			var fade := sin(PI * t) * minf(1.0, _drain / 0.3)
			draw_texture_rect(_spot, Rect2(x - 26, r.position.y - 7, 52, r.size.y + 14), false, Color(1.0, 0.3, 0.22, 0.95 * fade))
	for f in _flashes:
		var r := _rect(f["bar"])
		var a := _bar_x(f["bar"], f["a"]) - global_position.x
		var b := _bar_x(f["bar"], f["b"]) - global_position.x
		var left: float = 1.0 - float(f["t"])
		draw_rect(Rect2(minf(a, b), r.position.y + 1, maxf(absf(b - a), 3.0), r.size.y - 2), Color((f["color"] as Color).lerp(Color.WHITE, 0.6), left))


func _rect(c: Control) -> Rect2:
	var r := c.get_global_rect()
	r.position -= global_position
	return r


## 0..1: quickly up at the start of a beat, slowly back, then a rest.
func _swell() -> float:
	if _carried <= 0:
		return 0.0
	return sin(PI * sqrt(minf(1.0, _beat / 0.7)))


func _draw_counter() -> void:
	var r := _rect(_counter)
	var pulse := 0.12 + 0.5 * _swell() if _carried > 0 else 0.0
	var a := maxf(pulse, 0.85 * _counter_glow)
	if a > 0.0:
		draw_texture_rect(_spot, r.grow(22), false, Color(RELIC, a))
	if _carried > 0: # a ring of light leaves its edge with every beat
		var out := 20.0 * (1.0 - pow(1.0 - _beat, 2.0))
		_ring.border_color = Color(RELIC, 0.9 * pow(1.0 - _beat, 1.5))
		_ring.set_corner_radius_all(roundi(16.0 + out))
		draw_style_box(_ring, r.grow(out))


func _glow(p: Vector2, radius: float, col: Color) -> void:
	draw_texture_rect(_spot, Rect2(p - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, col)


## Nine points: the last closes the outline.
static func star_points(p: Vector2, radius: float, turn: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 9:
		pts.append(p + Vector2.from_angle(turn + i * PI / 4.0) * (radius if i % 2 == 0 else radius * 0.36))
	return pts


## The relic's four-pointed star; without a core it is hollow.
func _star(p: Vector2, radius: float, turn: float, col: Color, core: Color) -> void:
	var pts := star_points(p, radius, turn)
	if core.a > 0.0:
		draw_colored_polygon(pts.slice(0, 8), col)
		_glow(p, radius * 0.8, core)
	draw_polyline(pts, col.lerp(Color(1, 1, 1, col.a), 0.45), 2.0, true)
