class_name JetCoach
extends Control

## Shows when and how to use the jet. When the jet is the way on (GameManager decides: the
## cluster is captured, or the ship is out at the edge), a dotted cyan arrow runs from the
## ship towards the next cluster. While coaching (the first crossings, or after waiting a
## while at the edge) it also shows the two steps: a pointer on ⚡ JET with "TAP ⚡ JET",
## then, once armed, a fingertip swiping along the arrow with "SWIPE THIS WAY".
## Screen space, drawn over the game, never takes input.

const CYAN := Color(0.37, 0.92, 1.0)
const ARROW_LEN := 280.0

var _show := false
var _coach := false
var _armed := false
var _ship := Vector2.ZERO
var _dir := Vector2.RIGHT
var _btn := Rect2()
var _t := 0.0
var _tap_label: Label
var _swipe_label: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tap_label = _make_label(I18n.k("TAP ⚡ JET"))
	_swipe_label = _make_label(I18n.k("SWIPE THIS WAY"))


func _make_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", HUDController.font_px(22))
	l.add_theme_color_override("font_color", Color(0.85, 0.99, 1.0))
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.08, 0.12, 0.95))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = false
	add_child(l)
	return l


## show: draw the arrow. coach: also the two steps. armed: the jet is armed (step two).
## ship and dir in this control's coordinates; jet_btn: the button's rect, the same.
func update_state(show: bool, coach: bool, armed: bool, ship: Vector2, dir: Vector2, jet_btn: Rect2) -> void:
	_show = show
	_coach = show and coach
	_armed = armed
	_ship = ship
	if dir.length_squared() > 0.0001:
		_dir = dir.normalized()
	_btn = jet_btn
	visible = show
	_tap_label.visible = _coach and not armed
	_swipe_label.visible = _coach and armed
	if _tap_label.visible:
		var s := _tap_label.get_minimum_size()
		_tap_label.size = s
		_tap_label.position = Vector2(maxf(12.0, _btn.position.x + _btn.size.x * 0.35 - s.x * 0.3), _btn.position.y - s.y - 62.0)
	if _swipe_label.visible:
		var s2 := _swipe_label.get_minimum_size()
		_swipe_label.size = s2
		var mid := _ship + _dir * (ARROW_LEN * 0.55)
		# Beside the arrow, on the side away from its tip's turn, kept on screen.
		var side := Vector2(-_dir.y, _dir.x) * 44.0
		if side.y > 0.0:
			side = -side
		var p := mid + side - s2 * 0.5
		var r := get_parent_area_size()
		_swipe_label.position = Vector2(clampf(p.x, 12.0, r.x - s2.x - 12.0), clampf(p.y, 12.0, r.y - s2.y - 12.0))
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	if not _show:
		return
	# The dotted arrow: dots marching out from the ship, then a chevron tip.
	var start := _ship + _dir * 34.0
	var tip := _ship + _dir * ARROW_LEN
	var step := 18.0
	var phase := fmod(_t * 60.0, step)
	var n := int((ARROW_LEN - 34.0) / step)
	for i in range(n):
		var d := phase + i * step
		if d > ARROW_LEN - 34.0 - 16.0:
			break
		var a := 0.35 + 0.55 * (d / (ARROW_LEN - 34.0))
		draw_circle(start + _dir * d, 5.5, Color(0.0, 0.1, 0.14, 0.5 * a))
		draw_circle(start + _dir * d, 4.5, Color(CYAN.r, CYAN.g, CYAN.b, a))
	var perp := Vector2(-_dir.y, _dir.x)
	var back := tip - _dir * 22.0
	draw_polyline(PackedVector2Array([back + perp * 16.0, tip, back - perp * 16.0]), CYAN, 6.0, true)

	if not _coach:
		return
	if not _armed:
		# Step one: a ring pulsing round ⚡ JET and a pointer bobbing down at it.
		var c := _btn.get_center()
		var pulse := 0.5 + 0.5 * sin(_t * 6.0)
		var rr := maxf(_btn.size.x, _btn.size.y) * 0.5 + 8.0 + 10.0 * pulse
		draw_arc(c, rr, 0.0, TAU, 48, Color(CYAN.r, CYAN.g, CYAN.b, 0.9 - 0.5 * pulse), 4.0, true)
		var bob := 10.0 * sin(_t * 5.0)
		var pt := Vector2(_btn.position.x + _btn.size.x * 0.35, _btn.position.y - 10.0 + bob)
		draw_colored_polygon(PackedVector2Array([pt, pt + Vector2(-16, -24), pt + Vector2(16, -24)]), CYAN)
		draw_rect(Rect2(pt + Vector2(-6, -48), Vector2(12, 26)), CYAN)
	else:
		# Step two: a fingertip sliding along the arrow, leaving a fading trail.
		var cycle := fmod(_t, 1.4) / 1.0
		if cycle <= 1.0:
			var e := ease(cycle, 0.6)
			var from := _ship + _dir * 20.0
			var at := from + _dir * (ARROW_LEN - 40.0) * e
			for k in range(10):
				var back_e := maxf(0.0, e - k * 0.035)
				var tp := from + _dir * (ARROW_LEN - 40.0) * back_e
				draw_circle(tp, 13.0 - k, Color(1, 1, 1, 0.28 * (1.0 - k / 10.0)))
			draw_circle(at, 17.0, Color(1, 1, 1, 0.92))
			draw_arc(at, 23.0, 0.0, TAU, 32, Color(CYAN.r, CYAN.g, CYAN.b, 0.9), 3.0, true)
