extends "res://tests/test_case.gd"

# The friends screen where games are usually open (usual_open, a home network's server): what it
# shows before START! is what the game will be.

var frame := 0

func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())


func _process(_d: float) -> bool:
	frame += 1
	if frame != 10:
		return false
	var mh: MatchHud = root.get_node("Main/GameManager")._hud.match_hud
	mh.show_menu("X")
	check(not mh.wants_open(), "before the server answers: friends only")
	mh.show_games({"on": true, "games": []})
	check(not mh.wants_open(), "a server that says nothing about it: friends only")
	mh.show_games({"on": true, "games": [], "usual": true})
	check(mh.wants_open() and (mh._who_menu["note"] as Control).visible, "usually open: chosen, and the screen says what it means")
	(mh._who_menu["friends"] as Button).pressed.emit()
	mh.show_games({"on": true, "games": [], "usual": true})
	check(not mh.wants_open(), "the player's own choice stays")
	mh.show_menu("X")
	check(mh.wants_open(), "the next visit starts as usual again")
	mh.show_games({"on": false, "games": [], "usual": true})
	check(not mh.wants_open(), "never where open games are off")
	done()
	return false
