class_name MenuIcon
extends Control

## Small line icons for the menus, drawn rather than taken from a font (the symbol fonts
## are cut to the characters the translations use). `value` is the filled share of RING.

enum Kind { BACK, PLAY, STAR, PLANET, FRIENDS, KEY, REFRESH, DELETE, HELP, RING, TROPHY }

var kind: Kind = Kind.PLAY
var color := Color.WHITE
var value := 0.0
var width := 3.0


static func make(p_kind: Kind, p_color: Color, side: float, p_width: float = 3.0) -> MenuIcon:
	var icon := MenuIcon.new()
	icon.kind = p_kind
	icon.color = p_color
	icon.width = p_width
	icon.custom_minimum_size = Vector2(side, side)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return icon


func _draw() -> void:
	var s := minf(size.x, size.y)
	var o := (size - Vector2(s, s)) * 0.5
	var p := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
	var c: Vector2 = p.call(0.5, 0.5)
	match kind:
		Kind.BACK:
			draw_polyline(PackedVector2Array([p.call(0.62, 0.2), p.call(0.32, 0.5), p.call(0.62, 0.8)]), color, width, true)
		Kind.PLAY:
			draw_colored_polygon(PackedVector2Array([p.call(0.25, 0.14), p.call(0.86, 0.5), p.call(0.25, 0.86)]), color)
		Kind.STAR:
			var pts := PackedVector2Array()
			for i in range(11):
				var r := 0.46 if i % 2 == 0 else 0.2
				var a := -PI * 0.5 + i * PI / 5.0
				pts.append(c + Vector2(cos(a), sin(a)) * r * s)
			draw_polyline(pts, color, width, true)
		Kind.PLANET:
			draw_arc(c, s * 0.22, 0.0, TAU, 40, color, width, true)
			var ring := PackedVector2Array()
			for i in range(41):
				var a := i * TAU / 40.0
				ring.append(c + Vector2(cos(a) * 0.46, sin(a) * 0.16).rotated(-0.35) * s)
			draw_polyline(ring, color, width, true)
		Kind.FRIENDS:
			draw_arc(p.call(0.35, 0.36), s * 0.14, 0.0, TAU, 32, color, width, true)
			draw_arc(p.call(0.7, 0.4), s * 0.11, 0.0, TAU, 32, color, width, true)
			draw_arc(p.call(0.35, 0.92), s * 0.27, PI * 1.08, PI * 1.92, 24, color, width, true)
			draw_arc(p.call(0.72, 0.9), s * 0.2, PI * 1.15, PI * 1.85, 20, color, width, true)
		Kind.KEY:
			draw_arc(p.call(0.32, 0.5), s * 0.18, 0.0, TAU, 32, color, width, true)
			draw_line(p.call(0.5, 0.5), p.call(0.92, 0.5), color, width, true)
			draw_line(p.call(0.75, 0.5), p.call(0.75, 0.66), color, width, true)
			draw_line(p.call(0.88, 0.5), p.call(0.88, 0.62), color, width, true)
		Kind.REFRESH:
			draw_arc(c, s * 0.34, -PI * 0.2, PI * 1.45, 32, color, width, true)
			var tip: Vector2 = c + Vector2(cos(-PI * 0.2), sin(-PI * 0.2)) * s * 0.34
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-0.16, -0.05) * s, tip + Vector2(0.1, -0.12) * s, tip + Vector2(0.06, 0.14) * s]), color)
		Kind.DELETE:
			draw_polyline(PackedVector2Array([p.call(0.92, 0.22), p.call(0.38, 0.22), p.call(0.1, 0.5), p.call(0.38, 0.78), p.call(0.92, 0.78), p.call(0.92, 0.22)]), color, width, true)
			draw_line(p.call(0.5, 0.36), p.call(0.76, 0.64), color, width, true)
			draw_line(p.call(0.76, 0.36), p.call(0.5, 0.64), color, width, true)
		Kind.HELP:
			draw_arc(c, s * 0.44, 0.0, TAU, 40, color, width, true)
			draw_arc(p.call(0.5, 0.4), s * 0.12, PI, TAU + PI * 0.35, 20, color, width, true)
			draw_line(p.call(0.53, 0.51), p.call(0.5, 0.62), color, width, true)
			draw_circle(p.call(0.5, 0.75), width * 0.7, color)
		Kind.TROPHY:
			draw_polyline(PackedVector2Array([p.call(0.28, 0.12), p.call(0.72, 0.12), p.call(0.69, 0.42),
				p.call(0.58, 0.58), p.call(0.42, 0.58), p.call(0.31, 0.42), p.call(0.28, 0.12)]), color, width, true)
			draw_arc(p.call(0.28, 0.3), s * 0.13, PI * 0.5, PI * 1.5, 16, color, width, true)
			draw_arc(p.call(0.72, 0.3), s * 0.13, -PI * 0.5, PI * 0.5, 16, color, width, true)
			draw_line(p.call(0.5, 0.58), p.call(0.5, 0.84), color, width, true)
			draw_line(p.call(0.3, 0.87), p.call(0.7, 0.87), color, width, true)
		Kind.RING:
			draw_arc(c, s * 0.42, 0.0, TAU, 48, Color(color, 0.22), s * 0.12, true)
			if value > 0.0:
				draw_arc(c, s * 0.42, -PI * 0.5, -PI * 0.5 + TAU * clampf(value, 0.0, 1.0), 48, color, s * 0.12, true)
