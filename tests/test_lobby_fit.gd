extends "res://tests/test_case.gd"

# Lays out the host's lobby in every language (headless, no drawing) and checks the
# universe-size row (MICRO, SMALL, MEDIUM, LARGE) and the match row (5/10/15 MIN, LATE JOIN)
# fit inside the lobby card.

var frame := 0
var langs := ["en", "ar", "zh", "fr", "de", "hi", "ja", "ko", "pt", "ro", "es", "uk"]
var li := 0

func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())

func _process(_d: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null:
		return false
	var mh: MatchHud = main.get_node("GameManager")._hud.match_hud
	if frame == 10:
		mh.show_lobby("BALO", "https://example.org/?join=BALO")
	if frame >= 12 and (frame - 12) % 4 == 0:
		if li >= langs.size():
			done()
			return false
		I18n.set_language(langs[li])
		mh._refresh_duration_buttons()
	if frame >= 14 and (frame - 14) % 4 == 0 and li < langs.size():
		var row: Control = mh._size_row
		var need := row.get_combined_minimum_size().x
		var have := 920.0 - 64.0 # the lobby card, less the content box's 32 px each side
		var grown := []
		for b in mh._size_btns:
			if b.get_combined_minimum_size().x > 116.5:
				grown.append(b.text)
		check(need <= have, "%s: the size row needs %d px of %d %s" % [langs[li], need, have, ("(wider buttons: %s)" % [grown]) if grown else ""])
		var need2 := (mh._duration_row as Control).get_combined_minimum_size().x
		check(need2 <= have, "%s: the match row (with LATE JOIN) needs %d px of %d" % [langs[li], need2, have])
		mh._link_btn.text = I18n.t("LINK COPIED")
		var need3 := (mh._link_btn.get_parent() as Control).get_combined_minimum_size().x
		check(need3 <= 1280.0 - 96.0, "%s: the top row with the link button needs %d px of 1184" % [langs[li], need3])
		li += 1
	return false
