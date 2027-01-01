class_name DangerGlass
extends Control

## How close the hull is to giving out, at the edges of the screen: below half, thin cracks
## creep in like on a cockpit window; below DANGER a soft red glow beats like a heart, faster
## the less hull is left. It never covers the middle, and it swells rather than flashes.

const CRACKS_FROM := 0.5
const DANGER := 0.3
const CRACKS := 18

var _shown := 1.0 # the hull share drawn now, easing towards the real one
var _ratio := 1.0
var _beat := 0.0
var _glass: Control
var _lines: Array[Dictionary] = [] # {at: the share it starts at, pts: [..], twig: [..]}, in screen heights
var _drawn := [] # what the cracks were last drawn for
var _red: GradientTexture2D


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color.WHITE)
	fade.add_point(0.62, Color(1, 1, 1, 0))
	fade.add_point(0.85, Color(1, 1, 1, 0.35))
	_red = GradientTexture2D.new()
	_red.width = 128
	_red.height = 128
	_red.fill = GradientTexture2D.FILL_RADIAL
	_red.fill_from = Vector2(0.5, 0.5)
	_red.fill_to = Vector2(1.08, 0.5)
	_red.gradient = fade
	_glass = Control.new()
	_glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glass.draw.connect(_draw_glass)
	add_child(_glass)
	visible = false


## share: hull left, 0..1. Whole again (1) clears the glass.
func set_hull(share: float) -> void:
	_ratio = clampf(share, 0.0, 1.0)


func clear() -> void:
	_ratio = 1.0
	_shown = 1.0
	visible = false


## Beats per second at this hull: a calm pulse at DANGER, twice that near nothing.
static func beats_per_s(share: float) -> float:
	return lerpf(2.0, 0.9, clampf(share / DANGER, 0.0, 1.0))


func glow() -> float:
	if _shown >= DANGER:
		return 0.0
	var s := 0.5 + 0.5 * sin(_beat * TAU)
	return (1.0 - _shown / DANGER * 0.55) * (0.2 + 0.42 * s * s)


func _process(delta: float) -> void:
	_shown = move_toward(_shown, _ratio, delta * maxf(0.25, absf(_ratio - _shown) * 5.0))
	visible = _shown < CRACKS_FROM
	if not visible:
		_beat = 0.0
		return
	_beat = fposmod(_beat + delta * beats_per_s(_shown), 1.0)
	queue_redraw()
	var key := [snappedf(_shown, 0.004), size]
	if key != _drawn:
		_drawn = key
		_glass.queue_redraw()


func _draw() -> void:
	var g := glow()
	if g > 0.0:
		draw_texture_rect(_red, Rect2(Vector2.ZERO, size), false, Color(1.0, 0.14, 0.12, g))


func _draw_glass() -> void:
	if _lines.is_empty():
		_make_lines()
	for l in _lines:
		var grown := smoothstep(0.0, 1.0, (float(l["at"]) - _shown) / 0.07)
		if grown <= 0.0:
			continue
		_crack(l, l["pts"], grown, 2.4)
		if grown > 0.6:
			_crack(l, l["twig"], (grown - 0.6) / 0.4, 1.4)


## A crack is a dark line with a bright edge beside it, as in glass.
func _crack(l: Dictionary, shape: PackedVector2Array, grown: float, width: float) -> void:
	var start := (l["edge"] as Vector2) * size
	var pts := PackedVector2Array()
	var last := grown * (shape.size() - 1)
	for i in shape.size():
		if i <= last:
			pts.append(start + shape[i] * size.y)
		else:
			pts.append(start + shape[i - 1].lerp(shape[i], last - (i - 1)) * size.y)
			break
	if pts.size() < 2:
		return
	var beside := PackedVector2Array()
	for p in pts:
		beside.append(p + Vector2(1.5, 1.5))
	_glass.draw_polyline(beside, Color(0.0, 0.03, 0.06, 0.55), width, true)
	_glass.draw_polyline(pts, Color(0.85, 0.96, 1.0, 0.75), width * 0.6, true)


## Always the same glass: it is drawn from its own seed.
func _make_lines() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	for i in CRACKS:
		# Round the edge of the screen, in an order that jumps about, so no side fills first.
		var side := (i * 3) % 4
		var along := fposmod(0.13 + i * 0.382, 1.0)
		var edge: Vector2 = [Vector2(along, 0), Vector2(1, along), Vector2(along, 1), Vector2(0, along)][side]
		var dir: Vector2 = [Vector2.DOWN, Vector2.LEFT, Vector2.UP, Vector2.RIGHT][side].rotated(dice.randf_range(-0.7, 0.7))
		var pts := PackedVector2Array([Vector2.ZERO])
		for k in dice.randi_range(4, 6):
			pts.append(pts[-1] + dir.rotated(dice.randf_range(-0.65, 0.65)) * dice.randf_range(0.025, 0.058))
		var twig := PackedVector2Array([pts[2]])
		var off := dir.rotated(0.9 if dice.randf() < 0.5 else -0.9)
		for k in 3:
			twig.append(twig[-1] + off.rotated(dice.randf_range(-0.5, 0.5)) * dice.randf_range(0.012, 0.03))
		_lines.append({"edge": edge, "at": lerpf(CRACKS_FROM, 0.1, pow(i / float(CRACKS - 1), 1.7)), "pts": pts, "twig": twig})
