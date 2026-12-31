class_name Hangar
extends Control

## Choose your ship and colour: a turning preview (drag to turn it), ◀ ▶ through the
## ships and a swatch per colour. Every change is sent at once as look_changed so the real
## ship follows; closed fires on DONE.

signal look_changed(ship: String, color: int)
signal closed

const PREVIEW_SIZE := Vector2i(620, 270)
const SPIN := 0.5 # radians a second

var _hud: HUDController
var _backdrop: Control
var _ship_id: String = ShipCatalog.DEFAULT
var _color: int = 0
var _turntable: Node3D
var _preview: ShipVisual
var _name_label: Label
var _count_label: Label
var _swatches: Array[Button] = []
var _note: Label
var _dragging: bool = false
var _drag_spin: float = 0.0


func build(hud: HUDController) -> void:
	_hud = hud
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop = hud.build_modal_backdrop(self, Color(0.03, 0.07, 0.09, 0.78))
	var card := hud.build_glass_card(_backdrop, Vector2(1000, 700))
	var card_sb := (card.get_theme_stylebox("panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	card_sb.bg_color.a = 1.0 # opaque: the title card sits right behind it
	card.add_theme_stylebox_override("panel", card_sb)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 30
	box.offset_right = -30
	box.offset_top = 20
	box.offset_bottom = -20
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)

	box.add_child(_label(I18n.k("YOUR SHIP"), 36, Color(1.0, 0.94, 0.78)))

	var view_row := _hbox(box, 18)
	view_row.layout_direction = Control.LAYOUT_DIRECTION_LTR # arrows point outwards in RTL languages too
	var prev := _button("◀", Vector2(84, 120), 34)
	prev.pressed.connect(func() -> void: _step(-1))
	view_row.add_child(prev)
	view_row.add_child(_build_preview())
	var next := _button("▶", Vector2(84, 120), 34)
	next.pressed.connect(func() -> void: _step(1))
	view_row.add_child(next)

	var name_row := _hbox(box, 14)
	_name_label = _label("", 30, Color(0.94, 0.97, 1.0))
	name_row.add_child(_name_label)
	_count_label = _label("", 18, Color(0.64, 0.79, 0.88))
	name_row.add_child(_count_label)

	var sw_row := _hbox(box, 10)
	for i in Factions.COLORS.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(62, 62)
		b.set_meta("sound", "select")
		b.focus_mode = Control.FOCUS_NONE
		var c := i
		b.pressed.connect(func() -> void: _pick_color(c))
		sw_row.add_child(b)
		_swatches.append(b)

	_note = _label(I18n.k("IN A GAME, A COLOUR SOMEONE ELSE ALREADY FLIES STAYS THEIRS"), 16, Color(0.6, 0.78, 1.0, 0.85))
	box.add_child(_note)

	var done_row := _hbox(box, 0)
	var done := _button(I18n.k("DONE"), Vector2(260, 60), 24)
	_hud.style_pill_button(done, Color(1.0, 0.82, 0.36), Color(0.24, 0.17, 0.08, 0.92))
	done.pressed.connect(close)
	done_row.add_child(done)
	visible = false


func open(ship: String, color: int) -> void:
	_ship_id = ship if ShipCatalog.is_known(ship) else ShipCatalog.DEFAULT
	_color = clampi(color, 0, Factions.COLORS.size() - 1)
	visible = true
	move_to_front()
	_refresh()


## DONE, or Back: the choice is kept as it is.
func close() -> void:
	if visible:
		visible = false
		closed.emit()


func is_open() -> bool:
	return visible


func _build_preview() -> Control:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.custom_minimum_size = Vector2(PREVIEW_SIZE)
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.gui_input.connect(_on_preview_input)
	var vp := SubViewport.new()
	vp.size = PREVIEW_SIZE
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	holder.add_child(vp)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.58, 0.69, 0.75)
	e.ambient_light_energy = 0.9
	env.environment = e
	vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-40, 35, 0)
	key.light_energy = 1.3
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 200, 0)
	rim.light_color = Color(0.5, 0.8, 1.0)
	rim.light_energy = 0.7
	vp.add_child(rim)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0.0, 1.25, 3.5)
	vp.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(0.0, 0.05, 0.0), Vector3.UP)

	_turntable = Node3D.new()
	_turntable.scale = Vector3.ONE * (1.75 / ShipVisual.SHIP_SCALE) # the preview keeps its size
	vp.add_child(_turntable)
	_preview = ShipVisual.new()
	_turntable.add_child(_preview)
	return holder


func _on_preview_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch or ev is InputEventMouseButton:
		_dragging = ev.is_pressed()
	elif (ev is InputEventScreenDrag or ev is InputEventMouseMotion) and _dragging:
		_drag_spin = ev.relative.x * 0.012
		_turntable.rotation.y += _drag_spin


func _process(delta: float) -> void:
	if not visible or _turntable == null:
		return
	if not _dragging:
		_turntable.rotation.y += SPIN * delta
	_preview.update_ship(delta, {"grounded": false, "mode": "idle", "velocity": Vector3.ZERO, "up": Vector3.UP})


func _step(dir: int) -> void:
	_ship_id = ShipCatalog.id_at(ShipCatalog.index_of(_ship_id) + dir)
	_refresh()
	look_changed.emit(_ship_id, _color)


func _pick_color(c: int) -> void:
	_color = c
	_refresh()
	look_changed.emit(_ship_id, _color)


func _refresh() -> void:
	_preview.set_look(_ship_id, _color)
	_name_label.text = ShipCatalog.display_name(_ship_id)
	_name_label.add_theme_color_override("font_color", Factions.COLORS[_color].lerp(Color.WHITE, 0.3))
	_count_label.text = "%d / %d" % [ShipCatalog.index_of(_ship_id) + 1, ShipCatalog.count()]
	for i in _swatches.size():
		var sb := StyleBoxFlat.new()
		sb.bg_color = Factions.COLORS[i]
		sb.set_corner_radius_all(31)
		sb.border_color = Color.WHITE if i == _color else Color(0.0, 0.0, 0.0, 0.4)
		sb.set_border_width_all(5 if i == _color else 2)
		for st in ["normal", "hover", "pressed"]:
			_swatches[i].add_theme_stylebox_override(st, sb)


func _hbox(parent: Control, sep: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", sep)
	parent.add_child(row)
	return row


func _label(text: String, size_px: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", HUDController.font_px(size_px))
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, min_size: Vector2, size_px: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.set_meta("sound", "select")
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", HUDController.font_px(size_px))
	_hud.style_pill_button(b, Color(0.62, 0.86, 1.00), Color(0.08, 0.14, 0.18, 0.92))
	return b
