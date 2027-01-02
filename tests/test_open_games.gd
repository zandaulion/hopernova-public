extends "res://tests/test_case.gd"

# Open games and removing a player, on the server: who is listed, who may change it, and what
# is never given away.

class FakeNet extends Node:
	var sent: Array = []
	var kicked: Array = []
	@warning_ignore("native_method_override")
	func rpc_id(peer: int, method: StringName, ...args: Array) -> Error:
		sent.append([peer, str(method), args])
		return OK
	func kick(peer: int, _reason: String) -> void:
		kicked.append(peer)
	func last(peer: int, method: String) -> Array:
		var all := sent.filter(func(s: Array) -> bool: return s[0] == peer and s[1] == method)
		return all.back()[2] if not all.is_empty() else [null]

const FILE := "user://tuning.json"
var net: FakeNet
var sv: MatchServer


func tune(text: String) -> void:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func host(peer: int, device: String) -> MatchServer.Room:
	sv.on_caps(peer, 6)
	sv.on_hello(peer, "host", "BRAVE COMET", device, "")
	return sv._rooms[sv._peer_room[peer]]


func join(peer: int, device: String, code: String) -> bool:
	sv.on_caps(peer, 6)
	sv.on_hello(peer, "join", "SNEAKY OTTER", device, code)
	return sv._peer_room.get(peer, "") == code


func codes() -> Array:
	return sv.open_games().map(func(g: Dictionary) -> String: return g["code"])


func _initialize() -> void:
	tune('{"open_games": true}')
	net = FakeNet.new()
	root.add_child(net)
	sv = MatchServer.new(net)
	sv.tuning_path = FILE

	# Listed only when the host says so.
	var a := host(1, "dev-a")
	check(not a.open and codes().is_empty(), "a new game is for friends only")
	check(net.last(1, "_cl_lobby")[2]["open_ok"] and not net.last(1, "_cl_lobby")[2]["open"], "the lobby says it could be opened")
	check(join(2, "dev-b", a.code), "a friend joins with the code")
	sv.on_open(2, true)
	sv.on_open(99, true)
	check(not a.open, "a guest or a stranger cannot open it")
	sv.on_open(1, true)
	check(codes() == [a.code] and net.last(2, "_cl_lobby")[2]["open"], "the host can, and everyone in it sees that")
	sv.on_games(50)
	var info: Dictionary = net.last(50, "_zb_games")[0]
	check(info["on"] and info["games"].size() == 1 and info["again_s"] == 15, "a phone that asks gets the list")
	var text := JSON.stringify(info) + JSON.stringify(sv.live_stats())
	check(not text.contains("dev-") and not text.contains("BRAVE") and not text.contains("OTTER"), "without names or device ids")
	check(sv.live_stats()["open_on"] and sv.live_stats()["open_games"][0]["code"] == a.code, "the website's file has it too")
	for i in range(100):
		sv.on_games(51)
	check(net.sent.filter(func(s: Array) -> bool: return s[0] == 51).size() <= 6, "asking a hundred times at once gets few answers")

	# The order, and the most that are shown.
	var b := host(3, "dev-c")
	check(not JSON.stringify(sv.live_stats()).contains(b.code), "a friends-only game's code is nowhere")
	GameClock.skip(1000)
	sv.on_open(3, true)
	check(codes() == [a.code, b.code], "the one with more people comes first")
	sv.on_start_v2(1, {"pilots": 3, "goal": "planets"})
	check(codes() == [b.code, a.code], "games waiting to start come before those being played")
	check(sv.open_games()[1]["left_s"] > 500, "which say how long is left")
	tune('{"open_games": true, "open_games_shown": 1}')
	check(codes() == [b.code], "the server decides how many are shown")
	tune('{"open_games": false}')
	check(codes().is_empty() and not sv.live_stats()["open_on"], "and can switch the list off at once")
	sv.on_open(3, false)
	sv.on_open(3, true)
	check(not b.open, "then a game can be closed, but not opened")
	tune('{"open_games": true}')

	# Not listed: full, about to end, no late joiners, host away.
	check(codes() == [a.code], "back on, the open one is there")
	sv.on_open(1, false)
	check(codes().is_empty(), "the host closes it in the middle of a match")
	sv.on_open(1, true)
	a.late_join = false
	check(codes().is_empty(), "not listed when nobody can join late")
	a.late_join = true
	check(join(4, "dev-d", a.code), "somebody joins from the list")
	check(codes().is_empty() and not join(5, "dev-e", a.code), "full: not listed, and it takes no more")
	sv.on_leave(4)
	check(codes() == [a.code] and sv._ai_slots(a).size() == 1, "one leaves: an AI pilot flies on and the seat is free")
	var seat: int = sv._ai_slots(a)[0]
	check(join(4, "dev-d", a.code) and sv._slot_of(a, 4) == seat, "the same phone gets its ship back")
	sv.on_leave(4)
	a.ends_ms = GameClock.msec() + 30000
	check(codes().is_empty(), "not listed in the last minute")
	a.ends_ms = GameClock.msec() + 300000
	sv.on_peer_left(1)
	check(codes().is_empty(), "not listed while its host is away")
	check(join(1, "dev-a", a.code) and codes() == [a.code], "listed again when the host is back")

	# Removing a player in a match.
	var slot := sv._slot_of(a, 2)
	a.planet_owner[3] = slot
	sv.on_remove(2, sv._slot_of(a, 1))
	check(sv._slot_of(a, 1) == a.host_slot and net.kicked.is_empty(), "a guest removes nobody")
	sv.on_remove(1, a.host_slot)
	sv.on_remove(1, seat)
	sv.on_remove(1, 77)
	check(net.kicked.is_empty(), "nor does a host remove itself, an AI pilot or nobody")
	sv.on_remove(1, slot)
	check(net.kicked == [2] and sv._is_ai(a, slot) and a.bots.has(slot) and a.planet_owner[3] == slot, "the host removes a player, and an AI pilot has the ship and planets")
	sv.tick(0.2)
	sv.on_peer_left(2)
	check(not join(2, "dev-b", a.code) and net.last(2, "_cl_message")[0] == "THE HOST REMOVED YOU FROM THIS GAME", "who was removed cannot come back, and hears why")
	check(join(6, "dev-f", a.code), "others can still join")
	sv._end_match(a)
	check(codes() == [a.code], "after the match it waits for the next one")

	# And in the lobby.
	slot = sv._slot_of(a, 6)
	sv.on_remove(1, slot)
	check(not a.players.has(slot) and net.kicked.has(6), "removed in the lobby: the seat is empty")

	# A new host decides anew.
	check(join(7, "dev-g", a.code), "one more joins")
	sv.on_leave(1)
	check(a.host_slot == sv._slot_of(a, 7) and not a.open and codes().is_empty(), "the host leaves: the next one starts with friends only")

	# A server for a home network: games are usually open.
	sv.on_games(60)
	check(net.last(60, "_zb_games")[0]["usual"] == false, "usually friends only")
	tune('{"usual_open": true}')
	sv.on_games(61)
	check(net.last(61, "_zb_games")[0]["usual"] == false, "usual_open alone does nothing")
	tune('{"open_games": true, "usual_open": true}')
	sv.on_games(62)
	check(net.last(62, "_zb_games")[0]["usual"] == true, "both: the screen starts with open to everyone")
	var c := host(20, "dev-k")
	check(not c.open, "but a game is open only when its host's phone says so")
	sv.on_open(20, true)
	check(join(21, "dev-l", c.code) and join(22, "dev-m", c.code), "two join")
	sv.on_leave(20)
	check(c.open and c.host_slot == sv._slot_of(c, 21), "the host leaves: an open one stays open")
	c.players[sv._slot_of(c, 22)]["caps"] = 5
	sv.on_leave(21)
	check(c.host_slot == sv._slot_of(c, 22) and not c.open, "not with a host whose phone could not close it")
	var e := host(23, "dev-n")
	join(24, "dev-o", e.code)
	sv.on_leave(23)
	check(not e.open, "and one for friends only stays that")
	check(MatchTuning.with_machine({}, true) == {"open_games": true, "usual_open": true}
		and MatchTuning.with_machine({"usual_open": false}, true)["usual_open"] == false
		and MatchTuning.with_machine({"nova_cost": 4}, false) == {"nova_cost": 4}, "OPEN_GAMES=yes is both, and the file goes before it")
	DirAccess.remove_absolute(FILE)
	done()
