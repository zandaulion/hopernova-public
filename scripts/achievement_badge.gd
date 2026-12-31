class_name AchievementBadge
extends Control

## A round medal, drawn: the group's picture inside a bronze, silver or gold rim, or a dull
## one while the achievement is not earned. `share` lights part of a dull rim: how far along.

var icon: int = Achievements.Icon.PLANET
var rim: int = Achievements.Rim.NONE
var share: float = 0.0


static func make(p_icon: int, p_rim: int, side: float, p_share: float = 0.0) -> AchievementBadge:
	var b := AchievementBadge.new()
	b.icon = p_icon
	b.rim = p_rim
	b.share = p_share
	b.custom_minimum_size = Vector2(side, side)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


func _draw() -> void:
	var s := minf(size.x, size.y)
	var o := (size - Vector2(s, s)) * 0.5
	var c := o + Vector2(s, s) * 0.5
	var p := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
	var on := rim != Achievements.Rim.NONE
	var col: Color = Achievements.RIM_COLORS[rim]
	var w := maxf(1.6, s * 0.045)
	draw_circle(c, s * 0.46, col.darkened(0.74) if on else Color(0.05, 0.10, 0.13))
	draw_arc(c, s * 0.445, 0.0, TAU, 56, col if on else Color(col, 0.45), s * 0.075, true)
	if on:
		draw_arc(c, s * 0.445, PI * 1.05, PI * 1.55, 20, col.lightened(0.55), s * 0.035, true)
	elif share > 0.0:
		draw_arc(c, s * 0.445, -PI * 0.5, -PI * 0.5 + TAU * clampf(share, 0.0, 1.0), 48, MenuKit.CYAN, s * 0.075, true)
	var ink := col.lightened(0.35) if on else Color(col, 0.8)
	match icon:
		Achievements.Icon.PLANET, Achievements.Icon.CLUSTER:
			draw_arc(c, s * 0.14, 0.0, TAU, 36, ink, w, true)
			var ring := PackedVector2Array()
			for i in range(41):
				var a := i * TAU / 40.0
				ring.append(c + Vector2(cos(a) * 0.28, sin(a) * 0.095).rotated(-0.4) * s)
			draw_polyline(ring, ink, w, true)
		Achievements.Icon.EFFECT:
			draw_circle(c, s * 0.10, ink)
			for i in range(8):
				var d := Vector2.from_angle(i * TAU / 8.0)
				draw_line(c + d * s * 0.17, c + d * s * (0.28 if i % 2 == 0 else 0.23), ink, w, true)
		Achievements.Icon.PLACE:
			draw_line(p.call(0.38, 0.26), p.call(0.38, 0.76), ink, w, true)
			draw_colored_polygon(PackedVector2Array([p.call(0.38, 0.27), p.call(0.70, 0.38), p.call(0.38, 0.51)]), ink)
		Achievements.Icon.FLY:
			draw_colored_polygon(PackedVector2Array([p.call(0.74, 0.28), p.call(0.52, 0.72), p.call(0.47, 0.54), p.call(0.29, 0.48)]), ink)
		Achievements.Icon.DRAW:
			var line := PackedVector2Array()
			for i in range(25):
				var t := i / 24.0
				line.append(p.call(0.26 + 0.48 * t, 0.5 - 0.17 * sin(t * TAU)))
			draw_polyline(line, ink, w * 1.3, true)
			draw_circle(line[24], w * 1.5, ink)
		Achievements.Icon.RELIC:
			var star := PackedVector2Array()
			for i in range(9):
				star.append(c + Vector2.from_angle(-PI * 0.5 + i * PI / 4.0) * s * (0.29 if i % 2 == 0 else 0.10))
			draw_polyline(star, ink, w, true)
		Achievements.Icon.UPGRADE:
			for y in [0.42, 0.58]:
				draw_polyline(PackedVector2Array([p.call(0.31, y + 0.08), p.call(0.5, y - 0.12), p.call(0.69, y + 0.08)]), ink, w * 1.3, true)
		Achievements.Icon.SURVIVE:
			draw_polyline(PackedVector2Array([p.call(0.5, 0.23), p.call(0.71, 0.32), p.call(0.68, 0.56),
				p.call(0.5, 0.76), p.call(0.32, 0.56), p.call(0.29, 0.32), p.call(0.5, 0.23)]), ink, w, true)
		Achievements.Icon.TROPHY:
			draw_colored_polygon(PackedVector2Array([p.call(0.36, 0.27), p.call(0.64, 0.27), p.call(0.62, 0.45),
				p.call(0.54, 0.55), p.call(0.46, 0.55), p.call(0.38, 0.45)]), ink)
			draw_arc(p.call(0.36, 0.36), s * 0.075, PI * 0.5, PI * 1.5, 16, ink, w, true)
			draw_arc(p.call(0.64, 0.36), s * 0.075, -PI * 0.5, PI * 0.5, 16, ink, w, true)
			draw_line(p.call(0.5, 0.54), p.call(0.5, 0.68), ink, w * 1.2, true)
			draw_line(p.call(0.38, 0.70), p.call(0.62, 0.70), ink, w * 1.6, true)
		Achievements.Icon.ROBOT:
			draw_polyline(PackedVector2Array([p.call(0.31, 0.38), p.call(0.69, 0.38), p.call(0.69, 0.68),
				p.call(0.31, 0.68), p.call(0.31, 0.38)]), ink, w, true)
			draw_line(p.call(0.5, 0.38), p.call(0.5, 0.28), ink, w, true)
			draw_circle(p.call(0.5, 0.26), w * 1.1, ink)
			draw_circle(p.call(0.42, 0.50), w * 1.2, ink)
			draw_circle(p.call(0.58, 0.50), w * 1.2, ink)
			draw_line(p.call(0.43, 0.60), p.call(0.57, 0.60), ink, w, true)
		Achievements.Icon.PEOPLE:
			for x in [0.38, 0.62]:
				draw_circle(p.call(x, 0.39), s * 0.075, ink)
				draw_arc(p.call(x, 0.66), s * 0.115, PI, TAU, 20, ink, w * 1.3, true)
		Achievements.Icon.SECRET:
			draw_arc(p.call(0.5, 0.40), s * 0.12, PI, TAU + PI * 0.4, 24, ink, w * 1.2, true)
			draw_line(p.call(0.535, 0.51), p.call(0.5, 0.62), ink, w * 1.2, true)
			draw_circle(p.call(0.5, 0.73), w, ink)
