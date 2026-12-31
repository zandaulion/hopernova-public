class_name LanguagePicker
extends Control

## The globe button on the title card and the list it opens: every language in its own
## name, the current one ringed. Picking one switches the game at once (I18n).

const GLOBE_COL := Color(0.62, 0.86, 1.0)

var _hud: HUDController
var _card: Panel
var _grid: GridContainer

static var _open: LanguagePicker = null


## Back/ESC: closes whichever picker is open. False when none was.
static func close_open() -> bool:
	if _open != null and is_instance_valid(_open) and _open.visible:
		_open.close()
		return true
	return false


## A round globe button for a corner of a card; it opens the picker on tap.
static func make_button(hud: HUDController, parent: Control, overlay_root: Control) -> Button:
	var picker := LanguagePicker.new()
	picker._hud = hud
	var b := Button.new()
	b.custom_minimum_size = Vector2(118, 54)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", HUDController.font_px(17))
	b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.style_pill_button(b, Color(GLOBE_COL, 0.7), Color(0.07, 0.15, 0.20, 0.9))
	var globe := _Globe.new()
	globe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	globe.position = Vector2(10, 9)
	globe.size = Vector2(36, 36)
	b.add_child(globe)
	var set_code := func(code: String) -> void:
		b.text = code.to_upper() + "  "
	set_code.call(I18n.language)
	I18n.setup()
	I18n.events.language_changed.connect(set_code)
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	parent.add_child(b)
	overlay_root.add_child(picker)
	picker._build()
	b.pressed.connect(picker.open)
	return b


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var back := _hud.build_modal_backdrop(self, Color(0.03, 0.07, 0.09, 0.7))
	back.gui_input.connect(func(ev: InputEvent) -> void:
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
			close())
	_card = _hud.build_glass_card(back, Vector2(760, 420))
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 28
	box.offset_right = -28
	box.offset_top = 22
	box.offset_bottom = -22
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	_card.add_child(box)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 12)
	box.add_child(_grid)
	for entry in I18n.LANGUAGES:
		var code: String = entry[0]
		var b := Button.new()
		b.text = entry[1]
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.custom_minimum_size = Vector2(222, 62)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", HUDController.font_px(21))
		b.set_meta("code", code)
		b.pressed.connect(func() -> void:
			I18n.set_language(code)
			close())
		_grid.add_child(b)
	var close_btn := Button.new()
	close_btn.text = I18n.k("CLOSE")
	close_btn.custom_minimum_size = Vector2(220, 56)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", HUDController.font_px(18))
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hud.style_pill_button(close_btn, Color(0.59, 0.72, 0.80), Color(0.08, 0.14, 0.18, 0.9))
	close_btn.pressed.connect(close)
	box.add_child(close_btn)


func open() -> void:
	for b in _grid.get_children():
		var on: bool = b.get_meta("code") == I18n.language
		_hud.style_pill_button(b, Color(1.0, 0.82, 0.36) if on else Color(GLOBE_COL, 0.45),
			Color(0.24, 0.17, 0.08, 0.92) if on else Color(0.08, 0.14, 0.18, 0.9), 3 if on else 2)
	visible = true
	move_to_front()
	_open = self


func close() -> void:
	visible = false
	if _open == self:
		_open = null


## A line-drawn globe: outline, equator, two parallels and two meridians.
class _Globe extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.46
		var col := LanguagePicker.GLOBE_COL
		var w := 2.0
		draw_arc(c, r, 0.0, TAU, 40, col, w, true)
		draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), col, w, true)
		for k in [-0.55, 0.55]:
			var y: float = r * k
			var hw := sqrt(maxf(r * r - y * y, 0.0))
			draw_line(c + Vector2(-hw, y), c + Vector2(hw, y), Color(col, 0.75), 1.5, true)
		draw_line(c + Vector2(0, -r), c + Vector2(0, r), col, w, true)
		draw_set_transform(c, 0.0, Vector2(0.5, 1.0))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, col, w / 0.75, true)
		draw_set_transform(Vector2.ZERO)
