extends "res://tests/test_case.gd"

# Letter pad for the join code (the app, and browsers on touch screens): opened by hand here, since a
# headless run is neither a browser nor a touch screen.

var frame := 0
var joined := ""

func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())

func shown(mh: MatchHud) -> String:
	var parts: PackedStringArray = []
	for b in mh._pad_boxes:
		parts.append(b.text if b.text != "" else "_")
	return " ".join(parts)

func key(code: Key, uni: int = 0) -> void:
	var k := InputEventKey.new()
	k.keycode = code
	k.unicode = uni
	k.pressed = true
	root.push_input(k)

func _process(_d: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null:
		return false
	var mh: MatchHud = main.get_node("GameManager")._hud.match_hud
	match frame:
		10:
			mh.join_pressed.connect(func(c: String) -> void: joined = c)
			mh.show_menu("PLUCKY WALRUS")
			mh._open_pad()
			check(mh._pad.visible and not mh._menu.visible, "the pad opens in place of the friends screen")
			check(shown(mh) == "_ _ _ _", "it starts empty: %s" % shown(mh))
			check(not mh._pad_letters["B"].disabled and mh._pad_letters["A"].disabled, "first letter: consonants only")
			check(mh._pad_join.disabled, "JOIN waits for 4 letters")
			mh._pad_letters["B"].pressed.emit()
			check(mh._pad_letters["B"].disabled and not mh._pad_letters["A"].disabled, "second letter: vowels only")
			mh._pad_type("K")
			check(mh._pad_text == "B", "a consonant in a vowel's place is ignored")
			for c in ["A", "L", "O"]:
				mh._pad_letters[c].pressed.emit()
			check(shown(mh) == "B A L O", "BALO typed: %s" % shown(mh))
			check(not mh._pad_join.disabled and mh._pad_letters["U"].disabled and mh._pad_letters["T"].disabled, "full: only JOIN left")
			mh._pad_delete()
			check(mh._pad_text == "BAL" and not mh._pad_letters["O"].disabled, "DELETE takes one back")
			mh._pad_letters["U"].pressed.emit()
			mh._pad_join.pressed.emit()
			check(not mh._pad.visible and joined == "BALU" and mh._code == "BALU" and mh._menu.visible, "JOIN closes it and joins BALU (%s)" % joined)
		14:
			joined = ""
			mh._open_pad()
			key(KEY_D, "d".unicode_at(0))
			key(KEY_E, "e".unicode_at(0))
			key(KEY_X, "x".unicode_at(0))
			key(KEY_M, "m".unicode_at(0))
			key(KEY_BACKSPACE)
			key(KEY_N, "n".unicode_at(0))
			key(KEY_I, "i".unicode_at(0))
		18:
			check(mh._pad_text == "DENI", "a keyboard types on it, X skipped, backspace works: %s" % mh._pad_text)
			key(KEY_ENTER)
		21:
			check(joined == "DENI" and not mh._pad.visible, "Enter joins")
			joined = ""
			mh._set_code("ZU")
			mh._open_pad()
			check(shown(mh) == "_ _ _ _", "it starts empty even with letters in the box")
			key(KEY_ESCAPE)
		24:
			check(not mh._pad.visible and joined == "", "Escape closes it, nothing joined")
			check(mh._code == "ZU" and mh._menu.visible, "Escape keeps the code that was there and shows the friends screen")
			mh._set_code("BALO")
			mh.show_menu("PLUCKY WALRUS")
			check(mh._code == "" and mh._code_boxes[0].text == "", "opening the friends screen empties the boxes")
			mh._set_code("BALO")
			mh.show_menu("PLUCKY WALRUS", "NO GAME WITH CODE BALO")
			check(mh._code == "BALO" and mh._code_boxes[3].text == "O", "after a failed join the boxes keep what was tried")
			mh._set_code("BA")
			mh._join_btn.pressed.emit()
			check(mh._pad.visible, "JOIN with fewer than 4 letters opens the pad")
			mh._close_pad(false)
			check(MatchHud._wants_pad(), "every device joins with the pad")
			check(not quit_on_go_back, "Godot never quits on Back by itself (GameManager routes it)")
			mh._open_pad()
			root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			check(not mh._pad.visible and joined == "" and mh._menu.visible, "Back closes the pad, joins nothing, the menu stays")
			done()
	return false
