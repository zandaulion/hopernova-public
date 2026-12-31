class_name HowToScreen
extends Control

## How to play: six cards, each a moving picture (HowToScene), a short name and one or two
## plain sentences. Opens from the title and from the pause card.

var scenes: Array[HowToScene] = []


func build(hud: HUDController) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS # it opens from the pause card too
	hud.build_modal_backdrop(self, Color(0.02, 0.06, 0.08, 0.96))
	var box := MenuKit.vbox(12)
	MenuKit.screen(self, Vector4(48, 16, 48, 16)).add_child(box)

	var head := MenuKit.hbox(20)
	box.add_child(head)
	var back := MenuKit.back_button()
	back.pressed.connect(close)
	head.add_child(back)
	head.add_child(MenuKit.label(I18n.k("HOW TO PLAY"), 32, Color.WHITE))

	var grid := GridContainer.new()
	grid.columns = 3
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 14)
	box.add_child(grid)
	_card(grid, HowToScene.Kind.HOP, MenuKit.CYAN, I18n.k("Tap to hop"),
		I18n.k("Tap anywhere to hop to the planet with the blue ring."))
	_card(grid, HowToScene.Kind.PATH, MenuKit.GOLD, I18n.k("Draw a path"),
		I18n.k("Start at your ship. It follows your line, even across gaps too wide to hop."))
	_card(grid, HowToScene.Kind.LOOP, MenuKit.GOLD, I18n.k("Draw a loop"),
		I18n.k("Around a mine: you get fuel. Anywhere else: a vortex. Tap to fling yourself out."))
	_card(grid, HowToScene.Kind.CAPTURE, MenuKit.GREEN, I18n.k("Capture the cluster"),
		I18n.k("Touch every planet and the ★ beacon. In a match, 60% of the planets is enough."))
	_card(grid, HowToScene.Kind.RELIC, HowToScene.RELIC, I18n.k("Bring back relics"),
		I18n.k("Carry ✦ relics to a lit beacon. They pay for ship upgrades."))
	_card(grid, HowToScene.Kind.JET, MenuKit.CYAN, I18n.k("Jet to the next cluster"),
		I18n.k("Tap ⚡ JET, then swipe the way you want to go. It uses fuel."))
	box.add_child(MenuKit.label(I18n.k("A lit beacon also repairs your ship. From there, tap the map to warp to another cluster you have lit."), 17, MenuKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, true))
	visible = false


func open() -> void:
	for s in scenes:
		s.restart()
	visible = true
	move_to_front()


func close() -> void:
	visible = false


func is_open() -> bool:
	return visible


## The pilot's ship and colour, for the pictures.
func set_look(ship: String, col: Color) -> void:
	for s in scenes:
		s.ship = ShipCatalog.icon_of(ship)
		s.ship_tint = ShipCatalog.icon_tint(col)
		s.mine = col


func _card(grid: GridContainer, kind: HowToScene.Kind, accent: Color, title: String, text: String) -> void:
	var card := MenuKit.card(MenuKit.PANEL, Color(accent, 0.4), 20, Vector2(16, 10))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_child(card)
	var col := MenuKit.vbox(4)
	card.add_child(col)
	var scene := HowToScene.make(kind)
	scenes.append(scene)
	col.add_child(scene)
	col.add_child(MenuKit.label(title, 21, accent, HORIZONTAL_ALIGNMENT_LEFT, true))
	var body := MenuKit.label(text, 17, MenuKit.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	body.custom_minimum_size = Vector2(100, 52) # room for two lines, so the names line up
	col.add_child(body)
