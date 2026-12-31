class_name CreditsScreen
extends Control

## What the game is built with, and the licence texts that have to come along with it: the
## engine (which carries its own list of parts) and the Noto fonts. Opens from the title.
## The licences stay in English, as written; only the headings are translated.

const FONT_LICENSE := "res://assets/fonts/OFL-Noto.txt" # exported through include_filter

var _list: VBoxContainer
var _scroll: ScrollContainer


func build(hud: HUDController) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.build_modal_backdrop(self, Color(0.02, 0.06, 0.08, 0.96))
	var box := MenuKit.vbox(14)
	MenuKit.screen(self, Vector4(48, 20, 48, 0)).add_child(box)

	var head := MenuKit.hbox(20)
	box.add_child(head)
	var back := MenuKit.back_button()
	back.pressed.connect(close)
	head.add_child(back)
	var title := MenuKit.label(I18n.k("CREDITS"), 32, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.scroll_deadzone = 12
	box.add_child(_scroll)
	_list = MenuKit.vbox(12)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	visible = false


func open() -> void:
	if _list.get_child_count() == 0:
		_fill()
	_scroll.scroll_vertical = 0
	visible = true
	move_to_front()


func close() -> void:
	visible = false


func is_open() -> bool:
	return visible


func _fill() -> void:
	_list.add_child(MenuKit.label(I18n.k("Hopernova is built with free software. Thank you to everyone who makes it."), 19, MenuKit.INK, HORIZONTAL_ALIGNMENT_LEFT, true))

	# Stays in games made from this one: it is the credit their licence asks for.
	_heading("Hopernova", "© 2026 Zandaulion  •  code: MIT (Expat)  •  pictures: CC BY 4.0")

	_heading(I18n.k("Game engine"), "Godot Engine  •  godotengine.org")
	_legal(Engine.get_license_text())

	_heading(I18n.k("Fonts"), "Noto  •  notofonts.github.io")
	_legal(FileAccess.get_file_as_string(FONT_LICENSE))

	_heading(I18n.k("Parts inside the engine"), "")
	var used := {}
	for part in Engine.get_copyright_info():
		var lines: PackedStringArray = [str(part["name"])]
		for p in part["parts"]:
			for c in p["copyright"]:
				lines.append("© " + str(c))
			lines.append(str(p["license"]))
			for id in str(p["license"]).replace(" and ", " or ").split(" or "):
				used[id.strip_edges()] = true
		_legal("\n".join(lines))

	_heading(I18n.k("Licence texts"), "")
	var texts := Engine.get_license_info()
	for id in texts:
		if used.has(id):
			_legal(str(id) + "\n\n" + str(texts[id]))
	var end := Control.new() # room under the last text
	end.custom_minimum_size.y = 24
	_list.add_child(end)


func _heading(title: String, what: String) -> void:
	_list.add_child(MenuKit.label(title, 21, MenuKit.GOLD))
	if what != "":
		var l := MenuKit.label(what, 19, MenuKit.CYAN)
		_as_written(l)
		_list.add_child(l)


func _legal(text: String) -> void:
	var card := MenuKit.card(Color(0.04, 0.12, 0.16, 0.82), Color(MenuKit.INK, 0.14), 14, Vector2(18, 12))
	card.layout_direction = Control.LAYOUT_DIRECTION_LTR
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := MenuKit.label(text.strip_edges(), 14, MenuKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, true)
	MenuKit.no_outline(l)
	_as_written(l)
	card.add_child(l)
	_list.add_child(card)


## Names and licences are never translated, and run left to right in every language.
func _as_written(l: Label) -> void:
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.text_direction = Control.TEXT_DIRECTION_LTR
