extends "res://tests/test_case.gd"

# A host's match settings are kept on the device and a new game starts with them.

class Wire extends "res://scripts/net/net.gd":
	var sent: Array = []
	func _ready() -> void: pass
	func _process(_d: float) -> void: pass
	func send_settings(s: Dictionary) -> void: sent.append(s.duplicate())
	func host_room(_n: String, _d: String) -> void: pass
	func join_room(_c: String, _n: String, _d: String) -> void: pass

const PLAYERS := [{"slot": 0, "name": "A"}]
var frame := 0
var real: Node
var wire: Wire
var kept: PlayerIdentity

func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())

func lobby(host: int, more := {}) -> void:
	real.lobby_updated.emit(PLAYERS, host, {"duration_s": 300, "size": UniverseManager.SIZE_MICRO, "pilots": 4, "goal": "clusters",
		"race_target": 5, "ai_skill": 1, "late_join": true}.merged(more))

func _process(_d: float) -> bool:
	frame += 1
	if frame != 10:
		return false
	var gm = root.get_node("Main/GameManager")
	var mh: MatchHud = gm._hud.match_hud
	kept = gm._identity
	var before := kept.match_settings.duplicate()
	kept.match_settings = {}
	real = root.get_node("Net")
	wire = Wire.new()
	root.add_child(wire)
	wire.my_slot = 0
	gm._net = wire
	var powers := {"powers": true, "powers_ok": true}
	mh.show_lobby("BALO", "")

	mh.host_pressed.emit()
	lobby(0, powers)
	check(wire.sent.size() == 1 and wire.sent[0]["size"] == UniverseManager.SIZE_SMALL and mh.settings()["size"] == UniverseManager.SIZE_SMALL, "the first game starts SMALL")
	check(PlayerIdentity.load_or_create().match_settings.is_empty(), "nothing is kept before something is chosen")
	lobby(0, powers)
	check(wire.sent.size() == 1, "sent once, not at every lobby message")

	mh._size_btns[UniverseManager.SIZE_ORDER.find(UniverseManager.SIZE_LARGE)].pressed.emit()
	mh._duration_btns[900].pressed.emit()
	mh._powers_btn.pressed.emit()
	mh._set_ai(6, 2)
	var file := PlayerIdentity.load_or_create().match_settings
	check(file["size"] == UniverseManager.SIZE_LARGE and file["duration_s"] == 900 and file["powers"] == false and file["pilots"] == 6 and file["ai_skill"] == 2, "what the host taps is kept in the file")

	# Somebody else's game, then the next one of ours, as after a restart.
	mh.join_pressed.emit("MIKU")
	wire.sent.clear()
	lobby(3, powers)
	check(wire.sent.is_empty() and mh.settings()["size"] == UniverseManager.SIZE_MICRO, "as a guest we see the host's settings and send nothing")
	gm._identity = PlayerIdentity.load_or_create()
	mh.host_pressed.emit()
	lobby(0, powers)
	check(wire.sent.size() == 1 and wire.sent[0]["size"] == UniverseManager.SIZE_LARGE and wire.sent[0]["powers"] == false, "the next game starts with our own last choice")
	check(mh.settings()["duration_s"] == 900 and mh.settings()["pilots"] == 6, "and the lobby shows it at once")

	# A server without powers does not switch ours off for good.
	gm._identity.match_settings["powers"] = true
	mh.host_pressed.emit()
	lobby(0)
	mh._late_btn.pressed.emit()
	check(gm._identity.match_settings["powers"] == true, "a server without powers changes nothing about them")
	var odd := MatchHud.starting_settings({"size": "big", "goal": 7, "pilots": 3})
	check(odd["size"] == UniverseManager.SIZE_SMALL and odd["goal"] == "planets" and odd["pilots"] == 3, "a damaged file falls back to the usual")
	gm._identity.match_settings = before
	gm._identity.save()
	done()
	return false
