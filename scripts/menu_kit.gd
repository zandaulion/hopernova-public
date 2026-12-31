class_name MenuKit
extends RefCounted

## The look of the menus (title, friends, letter pad, lobby): one gold button that means
## "go" on each screen, quieter outlined buttons and cards for the rest, a round back
## arrow at the top left. Sizes are in the 1280×720 layout space.

const GOLD := Color(0.95, 0.76, 0.31)
const GOLD_SHADE := Color(0.70, 0.53, 0.16)
const GOLD_INK := Color(0.16, 0.10, 0.0)
const CYAN := Color(0.37, 0.83, 0.95)
const CYAN_SHADE := Color(0.17, 0.56, 0.66)
const CYAN_INK := Color(0.02, 0.14, 0.18)
const PINK := Color(1.0, 0.44, 0.66)
const GREEN := Color(0.39, 0.85, 0.54)
const INK := Color(0.90, 0.96, 0.98)
const MUTED := Color(0.65, 0.79, 0.84)
const PANEL := Color(0.04, 0.12, 0.16, 0.82)
const WELL := Color(0.02, 0.06, 0.09, 0.88)


## Dark text on a light fill reads clean without the game's dark text outline.
static func no_outline(c: Control) -> void:
	c.add_theme_constant_override("outline_size", 0)


## Text in pixels of the layout (the size drawn), through the game's one text scale.
static func px(drawn: float) -> int:
	return HUDController.font_px(drawn / HUDController.TEXT_SCALE)


static func label(text: String, drawn_px: float, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px(drawn_px))
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func box(fill: Color, border: Color, radius: int, border_w: int = 2, pad := Vector2(0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad.x
	sb.content_margin_right = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_bottom = pad.y
	sb.anti_aliasing = true
	return sb


## A card: a PanelContainer with room inside.
static func card(fill: Color, border: Color, radius: int = 22, pad := Vector2(24, 20)) -> PanelContainer:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", box(fill, border, radius, 2, pad))
	return c


static func _button(text: String, min_size: Vector2, drawn_px: float) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", px(drawn_px))
	return b


## The solid button that moves the game on (gold), or the cyan JOIN: it sits on a darker
## edge and sinks into it when pressed.
static func style_solid(b: Button, fill: Color, shade: Color, ink: Color, radius: int = 22) -> void:
	var normal := box(fill, shade, radius, 0, Vector2(18, 6))
	normal.border_width_bottom = 8
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = fill.lightened(0.12)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = fill.darkened(0.06)
	pressed.border_width_bottom = 2
	pressed.expand_margin_top = -6.0
	var off := normal.duplicate() as StyleBoxFlat
	off.bg_color = Color(fill, 0.35)
	off.border_color = Color(shade, 0.35)
	for st in [["normal", normal], ["hover", hover], ["pressed", pressed], ["hover_pressed", pressed], ["disabled", off]]:
		b.add_theme_stylebox_override(st[0], st[1])
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, ink)
	b.add_theme_color_override("font_disabled_color", Color(ink, 0.5))
	no_outline(b)


## An outlined button on a dark glass fill.
static func style_outline(b: Button, border: Color, fill := Color(0.03, 0.09, 0.12, 0.72), radius: int = 26, ink := INK) -> void:
	var normal := box(fill, border, radius, 2, Vector2(16, 4))
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = fill.lightened(0.1)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = fill.lightened(0.2)
	var off := normal.duplicate() as StyleBoxFlat
	off.border_color = Color(border, 0.25)
	for st in [["normal", normal], ["hover", hover], ["pressed", pressed], ["hover_pressed", pressed], ["disabled", off]]:
		b.add_theme_stylebox_override(st[0], st[1])
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, ink)
	b.add_theme_color_override("font_disabled_color", Color(ink, 0.35))


## One choice of a segmented row: filled cyan when on, bare when off.
static func style_segment(b: Button, on: bool, readonly := false) -> void:
	var fill := CYAN if on else Color(0, 0, 0, 0)
	var normal := box(fill, Color(0, 0, 0, 0), 12, 0, Vector2(8, 2))
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = CYAN.lightened(0.1) if on else Color(1, 1, 1, 0.06)
	for st in [["normal", normal], ["hover", hover if not readonly else normal], ["pressed", hover], ["hover_pressed", hover], ["disabled", normal]]:
		b.add_theme_stylebox_override(st[0], st[1])
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var ink := CYAN_INK if on else Color(0.81, 0.90, 0.94)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(c, ink if (on or not readonly) else Color(ink, 0.6))
	if on:
		no_outline(b)
	else:
		b.remove_theme_constant_override("outline_size")


static func solid(text: String, min_size: Vector2, drawn_px: float, fill := GOLD, shade := GOLD_SHADE, ink := GOLD_INK) -> Button:
	var b := _button(text, min_size, drawn_px)
	style_solid(b, fill, shade, ink)
	b.set_meta("sound", "open")
	return b


static func outline(text: String, min_size: Vector2, drawn_px: float, border := Color(INK, 0.35)) -> Button:
	var b := _button(text, min_size, drawn_px)
	style_outline(b, border)
	return b


static func segment(text: String, drawn_px: float, height: float = 52.0) -> Button:
	var b := _button(text, Vector2(0, height), drawn_px)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.clip_text = false
	style_segment(b, false)
	return b


## A dark well that holds a row of segments (or the − n + stepper).
static func well(sep: int = 4) -> Array:
	var w := PanelContainer.new()
	w.add_theme_stylebox_override("panel", box(WELL, Color(0, 0, 0, 0), 16, 0, Vector2(4, 4)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", sep)
	w.add_child(row)
	return [w, row]


## The round back arrow for the top left of a screen.
static func back_button() -> Button:
	var b := _button("", Vector2(60, 60), 18)
	b.set_meta("sound", "back")
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	style_outline(b, Color(INK, 0.35), Color(0.03, 0.07, 0.10, 0.62), 30)
	var icon := MenuIcon.make(MenuIcon.Kind.BACK, INK, 28, 3.5)
	icon.set_anchors_preset(Control.PRESET_CENTER)
	icon.offset_left = -14
	icon.offset_top = -14
	icon.offset_right = 14
	icon.offset_bottom = 14
	b.add_child(icon)
	return b


## A tappable card that sizes to what it holds: a button stretched under the content (an
## icon, a few lines of text). Style the button; returns [card, button].
static func tap_card(content: Control, margin := Vector2(18, 12)) -> Array:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	pc.add_child(b)
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, int(margin.x))
	for side in ["top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, int(margin.y))
	m.add_child(content)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(m)
	return [pc, b]


## A volume slider: a cyan bar with a knob big enough for a thumb.
static func slider(min_size: Vector2) -> HSlider:
	var s := HSlider.new()
	s.custom_minimum_size = min_size
	s.max_value = 1.0
	s.step = 0.05
	s.focus_mode = Control.FOCUS_NONE
	s.add_theme_stylebox_override("slider", box(WELL, Color(INK, 0.25), 6, 1, Vector2(0, 5)))
	for st in ["grabber_area", "grabber_area_highlight"]:
		s.add_theme_stylebox_override(st, box(CYAN, Color(0, 0, 0, 0), 6, 0, Vector2(0, 5)))
	var img := Image.create(72, 72, false, Image.FORMAT_RGBA8)
	for y in 72:
		for x in 72:
			var d := Vector2(x - 35.5, y - 35.5).length()
			img.set_pixel(x, y, Color(INK if d < 26.0 else CYAN_SHADE, clampf(34.0 - d, 0.0, 1.0)))
	img.resize(36, 36, Image.INTERPOLATE_LANCZOS)
	var knob := ImageTexture.create_from_image(img)
	for ic in ["grabber", "grabber_highlight", "grabber_disabled"]:
		s.add_theme_icon_override(ic, knob)
	return s


static func hbox(sep: int, align := BoxContainer.ALIGNMENT_BEGIN) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", sep)
	r.alignment = align
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func vbox(sep: int, align := BoxContainer.ALIGNMENT_BEGIN) -> VBoxContainer:
	var r := VBoxContainer.new()
	r.add_theme_constant_override("separation", sep)
	r.alignment = align
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A full-screen margin box for a screen's layout.
static func screen(parent: Control, margins := Vector4(48, 28, 48, 32)) -> MarginContainer:
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", int(margins.x))
	m.add_theme_constant_override("margin_top", int(margins.y))
	m.add_theme_constant_override("margin_right", int(margins.z))
	m.add_theme_constant_override("margin_bottom", int(margins.w))
	parent.add_child(m)
	SafeArea.hold(m, SafeArea.Edge.BOTH, margins.x) # every screen has the same margin left and right
	return m


## One letter box of a game code.
static func letter_box(min_size: Vector2, drawn_px: float, ink := Color.WHITE) -> Label:
	var l := label("", drawn_px, ink, HORIZONTAL_ALIGNMENT_CENTER)
	l.custom_minimum_size = min_size
	l.add_theme_stylebox_override("normal", box(Color(0.02, 0.06, 0.09, 0.88), Color(INK, 0.3), 16, 2))
	return l


static func set_letter_box(l: Label, ch: String, active: bool, filled_border: Color) -> void:
	l.text = ch
	var sb := l.get_theme_stylebox("normal") as StyleBoxFlat
	sb.border_color = filled_border if ch != "" else (INK if active else Color(INK, 0.3))
	sb.set_border_width_all(3 if (ch != "" or active) else 2)
