extends "res://tests/test_case.gd"

# Every sound the scripts ask for exists with its files; the volumes and the mute are kept;
# orbs climb the ladder; buttons sound; the region's background plays.

var frame := 0


func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())


func _process(_d: float) -> bool:
	frame += 1
	var am: AudioManager = root.find_children("*", "AudioManager", true, false)[0]
	var hud: HUDController = root.find_children("*", "HUDController", true, false)[0]
	if frame == 20:
		var used := {}
		var re := RegEx.create_from_string("play_sfx\\(\"([a-z_]+)\"(?: if [^\"]+ else \"([a-z_]+)\")?")
		for dir in ["res://scripts/", "res://scripts/net/"]:
			for f in DirAccess.get_files_at(dir):
				if f.ends_with(".gd"):
					for m in re.search_all(FileAccess.get_file_as_string(dir + f)):
						used[m.get_string(1)] = true
						if m.get_string(2) != "":
							used[m.get_string(2)] = true
		var gm = root.get_node("Main/GameManager")
		for v in gm.LANDING_SOUNDS.values() + gm.EFFECT_SOUNDS.values():
			used[v] = true
		var unknown := used.keys().filter(func(k: String) -> bool: return not AudioManager.SOUNDS.has(k))
		check(used.size() > 35 and unknown.is_empty(), "every sound asked for is in the table (%d used, unknown: %s)" % [used.size(), unknown])
		var short := AudioManager.SOUNDS.keys().filter(func(k: String) -> bool: return am._streams[k].size() != AudioManager.SOUNDS[k][0])
		check(short.is_empty(), "every sound has all its files (missing: %s)" % [short])
		var silent := AudioManager.REGIONS.filter(func(r: String) -> bool: return am._loop_stream("amb_" + r) == null)
		check(silent.is_empty() and am._ink.stream != null, "every region has its background, and the ink its loop")
		check(am._region >= 0, "the title already has a background")
		am.set_muted(false)
		am.play_sfx("orb")
		var first := am._orb_step
		am._last_ms.clear()
		am.play_sfx("orb")
		check(first == 0 and am._orb_step == 1, "orbs in a row climb")
		am.last_played = ""
		hud._mute_btn.pressed.emit()
		check(am.is_muted() and AudioServer.is_bus_mute(0), "the mute button mutes everything")
		hud._trophy_btn.pressed.emit()
		check(am.last_played == "tap", "a button taps")
		hud.close_top_overlay()
		hud._vol_effects.value = 0.5
		check(not am.is_muted(), "moving a slider turns the sound back on")
		hud._vol_atmosphere.value = 0.0
		hud._vol_effects.drag_ended.emit(true)
		check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Atmosphere")), "a volume at zero is silent")
		am.set_muted(true)
		var again := AudioManager.new()
		root.add_child(again)
		check(again.is_muted() and is_equal_approx(again.effects_volume, 0.5) and again.atmosphere_volume == 0.0, "the choices are kept")
		again.queue_free()
		am.set_muted(false)
		am.set_volumes(1.0, 0.7, true)
		for i in 40:
			am._last_ms.clear()
			am.play_sfx("hop")
		am.play_sfx("cluster")
		check(am._pool.any(func(p: AudioStreamPlayer) -> bool: return p.playing and p.bus == "Moments"), "a big moment is heard over a crowd of small ones")
	if frame == 60:
		check(am._amb[am._amb_on].playing, "the background is playing")
		check(am._duck > 0.0, "and is turned down while the big sound plays")
		done()
	return false
