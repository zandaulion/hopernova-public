extends "res://tests/test_case.gd"

# The redesigned menus fit the smallest layout (1280×720) in every language: the title's
# bottom-right column, How to play, the friends screen, the letter pad and the lobby (4 and 10 pilots,
# host and guest) and the upgrades panel. Measured from minimum sizes, so it runs headless.

var frame := 0
var li := 0
var langs: Array = []

func _initialize() -> void:
	for e in I18n.LANGUAGES:
		langs.append(e[0])
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())

func page_of(screen: Control) -> Control:
	return (screen.get_child(0) as Control).get_child(0) as Control # backdrop > margin > page

## Everything visible inside `c` stays within the window.
func inside(c: Control, what: String) -> void:
	var view := Rect2(Vector2.ZERO, Vector2(1280, 720))
	var worst := ""
	var stack: Array = []
	stack.append_array(c.get_children()) # the backdrop itself fills the window
	while not stack.is_empty():
		var n: Control = stack.pop_back()
		if not n.is_visible_in_tree():
			continue
		var r := n.get_global_rect()
		if r.size.x > 0 and not view.grow(1.0).encloses(r):
			worst = "%s %s" % [n.get_class(), r]
			break
		for ch in n.get_children():
			if ch is Control:
				stack.append(ch)
	check(worst == "", "%s: %s spills out of 1280x720: %s" % [langs[li], what, worst])

var step := 0
var people := [{"slot": 0, "name": "PLUCKY WALRUS", "ai": false, "color": 6}, {"slot": 1, "name": "MIGHTY HELIX", "ai": false, "color": 2}]
var crowd: Array = []

func _process(_d: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null or frame < 10 or frame % 2 == 1:
		return false
	var hud = main.get_node("GameManager")._hud
	var mh: MatchHud = hud.match_hud
	if crowd.is_empty():
		crowd = people.duplicate()
		for i in range(4):
			crowd.append({"slot": 2 + i, "name": "SNEAKY COMET", "ai": false, "color": 3 + i, "online": false})
	if li >= langs.size():
		done()
		return false
	# Each step measures what the one before it showed, then shows the next screen.
	match step:
		0:
			# A headless window is 1280 square: hold each screen to a 1280x720 phone.
			for bd in [hud._title_overlay, hud._upgrade_overlay, mh._menu, mh._pad, mh._lobby, mh._people, hud.how_to]:
				(bd as Control).set_anchors_preset(Control.PRESET_TOP_LEFT)
				(bd as Control).size = Vector2(1280, 720)
			I18n.set_language(langs[li])
			hud.show_title_screen(true, 14, 40)
			hud._new_armed_ms = -100000
			hud._new_btn.pressed.emit() # the warning is the longest it gets
		1:
			inside(hud._title_overlay, "title")
			hud.how_to.open()
		2:
			inside(hud.how_to.get_child(1), "how to play")
			var least := INF
			for sc in hud.how_to.scenes:
				least = minf(least, sc.size.y)
			check(least >= 104.0, "%s: how to play leaves room for its pictures (%.0f)" % [langs[li], least])
			hud.how_to.close()
			hud.hide_title_screen()
			mh.show_menu("PLUCKY WALRUS")
			mh._joining = true
			mh.set_status(I18n.server("NO GAME WITH CODE BALO"))
		3:
			inside(mh._menu, "friends screen")
			mh.show_games({"on": true, "games": [], "again_s": 15})
			mh._who_menu["everyone"].pressed.emit()
		4:
			inside(mh._menu, "friends screen, no open games")
			var row := {"code": "MUMU", "goal": "race", "race_target": 5, "size": 1, "people": 9, "pilots": 10, "playing": false}
			mh.show_games({"on": true, "games": [row, row, row.merged({"playing": true, "left_s": 840}, true), row], "again_s": 15})
			mh.set_status("")
		5:
			inside(mh._menu, "friends screen, open games")
			var shown: float = (mh._games_list.get_parent() as Control).size.y
			var one: float = (mh._games_list.get_child(0) as Control).size.y
			check(shown >= one * 2.0 + 8.0, "%s: two open games show without scrolling (%.0f px, a game has %.0f)" % [langs[li], shown, one])
			for l: Label in mh._games_list.find_children("*", "Label", true, false):
				var wide := l.get_theme_font("font").get_string_size(tr(l.text), HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
				if wide > l.size.x + 1.0:
					check(false, "%s: '%s' is cut short in the list (%.0f of %.0f)" % [langs[li], l.text, wide, l.size.x])
			mh.show_games({"on": false})
			mh._open_pad()
		6:
			inside(mh._pad, "letter pad")
			mh._close_pad(false)
			mh.show_lobby("BALO")
			mh.update_lobby(people, 0, 0, {"pilots": 4, "duration_s": 600, "goal": "race", "size": 3, "late_join": false, "open": true, "open_ok": true})
		7:
			inside(mh._lobby, "lobby 4 host")
			mh.update_lobby(crowd, 0, 0, {"pilots": 10, "duration_s": 600, "goal": "race", "size": 3, "late_join": false, "open": true, "open_ok": true})
		8:
			inside(mh._lobby, "lobby 10 host")
			mh.update_lobby(crowd, 0, 1, {"pilots": 10, "duration_s": 600, "goal": "race", "size": 3, "late_join": true, "open": true, "open_ok": true})
		9:
			inside(mh._lobby, "lobby 10 guest")
			mh.update_lobby(crowd, 0, 0, {"pilots": 10, "open": true, "open_ok": true})
			mh.open_people()
			(mh._people_list.find_children("*", "Button", true, false)[0] as Button).pressed.emit()
		10:
			inside(mh._people, "people in this game")
			mh.hide_all()
			var prog = main.get_node("GameManager")._progression
			prog.carried_relics.assign([1, 2, 3])
			hud.update_progression(prog)
			hud._toggle_upgrade_drawer()
		11:
			var lbl: Label = hud._upgrade_carried_label
			var box: Control = lbl.get_parent()
			check(lbl.is_visible_in_tree() and lbl.text.contains("✧ 3"), "%s: the upgrades panel says 3 relics are on board" % langs[li])
			check(box.get_combined_minimum_size().y <= box.get_parent_control().size.y - 32.0, "%s: upgrades fit their card (%.0f, line %.0f)" % [langs[li], box.get_combined_minimum_size().y, lbl.size.y])
			hud._upgrade_overlay.visible = false
			li += 1
			step = -1
	step += 1
	return false
