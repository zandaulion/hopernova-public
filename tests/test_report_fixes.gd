extends "res://tests/test_case.gd"

# Small things testers tripped over: a new universe asks twice, the volume sliders follow the
# mute, the match board opens with a tap, the pilots' − and + dim at their ends, a wrong code
# is reported by the code, and LEAVE waits five seconds for its second tap.

var frame := 0
var started := 0


func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())


func rows(n: int) -> Array:
	var all := []
	for i in n:
		all.append({"slot": i, "name": "MISTY NOVA", "clusters": n - i, "planets": 5, "ai": false})
	return all


func shown(mh: MatchHud) -> int:
	return mh._score_list.get_children().filter(func(r: Node) -> bool: return not r.is_queued_for_deletion() and (r as Control).visible).size()


func tap_board(mh: MatchHud) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	mh._score_box.gui_input.emit(ev)


func _process(_d: float) -> bool:
	frame += 1
	if frame < 20:
		return false
	var gm = root.get_node("Main/GameManager")
	var hud: HUDController = gm._hud
	var mh: MatchHud = hud.match_hud
	var am: AudioManager = gm._audio_manager
	match frame:
		20:
			hud.new_universe_pressed.disconnect(gm._start_new_universe)
			hud.new_universe_pressed.connect(func() -> void: started += 1)
			hud.show_title_screen(false, 0, 40)
			hud._new_btn.pressed.emit()
			check(started == 1, "with nothing saved, one tap starts")
			hud.show_title_screen(true, 14, 40)
			hud._new_btn.pressed.emit()
			check(started == 1 and hud._new_title.text == "TAP AGAIN" and hud._new_sub.text == "YOUR UNIVERSE WILL BE REPLACED", "with a saved universe, the first tap only warns")
			hud.show_title_screen(true, 14, 40)
			check(hud._new_title.text == "NEW UNIVERSE", "coming back to the title clears the warning")
			hud._new_btn.pressed.emit()
			check(started == 1, "and the next tap warns again")
			hud._new_btn.pressed.emit()
			check(started == 2 and hud._new_title.text == "NEW UNIVERSE", "the second tap starts")

			am.set_muted(false)
			hud.set_muted_label(false)
			hud.set_volumes(0.8, 0.6)
			am.set_volumes(0.8, 0.6, true)
			hud._mute_btn.pressed.emit()
			check(am.is_muted() and hud._vol_effects.value == 0.0 and hud._vol_atmosphere.value == 0.0, "muted: both sliders are empty")
			check(is_equal_approx(am.effects_volume, 0.8), "and the volumes are remembered")
			hud._vol_atmosphere.drag_ended.emit(false)
			check(am.is_muted(), "touching a slider without moving it keeps the mute")
			hud._vol_effects.value = 0.3
			check(not am.is_muted() and is_equal_approx(am.effects_volume, 0.3), "moving one turns the sound back on")
			check(is_equal_approx(hud._vol_atmosphere.value, 0.6) and is_equal_approx(am.atmosphere_volume, 0.6), "and the other is back where it was")
			hud._mute_btn.pressed.emit()
			hud._mute_btn.pressed.emit()
			check(is_equal_approx(hud._vol_effects.value, 0.3), "mute and unmute brings the volumes back")

			hud.set_compact(true, false)
			Factions.me = 5
			mh.show_match_bar(300000)
			mh.update_scores(rows(8))
			check(shown(mh) == 4 and mh._more_label.text == "+4 ▼", "small board: the best three and you (%d rows, %s)" % [shown(mh), mh._more_label.text])
			tap_board(mh)
			check(shown(mh) == 8, "a tap shows everyone (%d rows)" % shown(mh))
			mh.update_scores(rows(8))
			check(shown(mh) == 8, "it stays open when the scores change")
			tap_board(mh)
			check(shown(mh) == 4, "another tap makes it small again (%d rows)" % shown(mh))
			mh.update_scores(rows(3))
			check(not mh._more_label.visible and mh._score_box.mouse_filter == Control.MOUSE_FILTER_IGNORE, "with nobody left out, touches go through it")

			var people := [{"slot": 0, "name": "A", "ai": false}, {"slot": 1, "name": "B", "ai": false}, {"slot": 2, "name": "C", "ai": false}]
			mh.show_lobby("BALO")
			mh.update_lobby(people, 0, 0, {"pilots": 4})
			check(not mh._stepper[0].disabled and not mh._stepper[1].disabled, "4 pilots, 3 people: both ways open")
			mh._stepper[0].pressed.emit()
			check(mh._pilots == 3 and mh._stepper[0].disabled and mh._stepper[0].modulate.a < 0.5, "3 pilots: − is dimmed")
			mh._set_ai(10, 1)
			check(mh._stepper[1].disabled and not mh._stepper[0].disabled, "10 pilots: + is dimmed")

			mh.show_menu("MISTY NOVA")
			mh._joining = true
			gm._net.server_message.emit("NO GAME WITH CODE BALO")
			check(mh._join_status.visible and mh._join_status.text == "NO GAME WITH CODE BALO" and mh._menu_status.text == "", "a wrong code is reported by the code")
			mh._open_pad()
			mh._close_pad(false)
			check(not mh._join_status.visible, "and goes away with a new try")
			mh._joining = false
			mh.set_status("SERVER FULL")
			check(mh._menu_status.text == "SERVER FULL" and not mh._join_status.visible, "anything else stays under the cards")

			mh.show_match_bar(300000)
			mh._quit_btn.pressed.emit()
			check(mh._quit_btn.text == "TAP AGAIN", "LEAVE asks again")
			for c in mh.leave_pressed.get_connections():
				mh.leave_pressed.disconnect(c["callable"])
			mh.leave_pressed.connect(func() -> void: started = 100)
		20 + 270: # 4.5 s
			check(mh._quit_btn.text == "TAP AGAIN", "still, after four and a half seconds")
			mh._quit_btn.pressed.emit()
			check(started == 100, "and the second tap leaves")
			done()
	return false
