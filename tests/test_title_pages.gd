extends "res://tests/test_case.gd"

# The title's pages. Credits: opens from the title, carries the engine's and the fonts' licence texts,
# and closes with Back. Also: the title's CONTINUE line follows a change of language.

var frame := 0


func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())


func texts(n: Node) -> String:
	var all := ""
	for l in n.find_children("*", "Label", true, false):
		all += (l as Label).text + "\n"
	return all


func _process(_d: float) -> bool:
	frame += 1
	if frame != 20:
		return false
	var hud: HUDController = root.find_children("*", "HUDController", true, false)[0]
	var btn: Button = null
	for b in hud._title_overlay.find_children("*", "Button", true, false):
		if (b as Button).text == "CREDITS":
			btn = b
	check(btn != null and btn.is_visible_in_tree(), "the title has a CREDITS button")
	btn.pressed.emit()
	check(hud.credits.is_open(), "it opens the page")
	var all := texts(hud.credits)
	check(all.contains("Godot Engine contributors") and all.contains("Permission is hereby granted"), "with the engine's licence")
	check(all.contains("The Noto Project Authors") and all.contains("SIL OPEN FONT LICENSE"), "with the fonts' licence")
	var missing := 0
	for part in Engine.get_copyright_info():
		if not all.contains(str(part["name"])):
			missing += 1
	check(missing == 0, "every part of the engine is named (%d missing)" % missing)
	check(hud.close_top_overlay() and not hud.credits.is_open(), "Back closes it")
	hud._pause_overlay.visible = true
	hud.how_to.open()
	check(hud.how_to.scenes.size() == 6 and hud.how_to.scenes[0].ship != null, "How to play shows six pictures with the pilot's ship")
	check(hud.close_top_overlay() and not hud.how_to.is_open() and hud.is_pause_open(), "Back closes How to play first, the pause card stays")
	hud._pause_overlay.visible = false
	hud.show_title_screen(true, 3, 26)
	var was := I18n.language
	I18n.set_language("ro")
	var ro := hud._continue_sub.text
	I18n.set_language("de")
	check(ro.contains("3/26") and hud._continue_sub.text.contains("3/26") and hud._continue_sub.text != ro, "the line under CONTINUE changes language at once (%s)" % hud._continue_sub.text)
	I18n.set_language(was)
	done()
	return false
