extends "res://tests/test_case.gd"

# One browser, two tabs: the same player has one seat. The tab that joined last flies it, the
# other is told and stays away; a lost link still gets its seat back.

class FakeNet extends Node:
	var sent: Array = []
	@warning_ignore("native_method_override")
	func rpc_id(peer: int, method: StringName, ...args: Array) -> Error:
		sent.append([peer, str(method), args])
		return OK
	func got(peer: int, method: String) -> int:
		return sent.filter(func(s: Array) -> bool: return s[0] == peer and s[1] == method).size()

var net: FakeNet
var sv: MatchServer


func hello(peer: int, run: int, back: bool, action: String, code: String, device := "dev-a") -> void:
	sv.on_caps(peer, 7 if run != 0 else 6)
	if run != 0:
		sv.on_run(peer, run, back)
	sv.on_hello(peer, action, "BRAVE COMET", device, code)


func _initialize() -> void:
	net = FakeNet.new()
	root.add_child(net)
	sv = MatchServer.new(net)

	hello(1, 111, false, "host", "")
	var room: MatchServer.Room = sv._rooms[sv._peer_room[1]]
	hello(5, 555, false, "join", room.code, "dev-b")
	for playing in [false, true]:
		if playing:
			sv.on_start_v2(1, {})
			check(room.state == "playing", "the match runs")
		var n := net.got(1, "_zf_elsewhere")
		hello(2, 222, false, "join", room.code)
		check(int(room.players[0]["peer"]) == 2 and sv._human_count(room) == 2, "the second tab has the seat, not a second one")
		check(net.got(1, "_zf_elsewhere") == n + 1, "the first tab is told")
		hello(1, 111, true, "join", room.code)
		hello(3, 111, true, "join", room.code)
		check(int(room.players[0]["peer"]) == 2, "it cannot take the seat back by itself, on the old link or a new one")
		check(net.got(1, "_zf_elsewhere") == n + 2 and net.got(3, "_zf_elsewhere") >= 1, "and hears why")
		sv.on_pos(1, 5.0, 5.0, 0.0, 0.0)
		check(int(room.players[0]["pos_ms"]) == 0, "nor move the ship")
		check(net.got(2, "_zf_elsewhere") == 0 or playing, "the second tab plays on")
		hello(1, 111, false, "join", room.code)
		check(int(room.players[0]["peer"]) == 1 and net.got(2, "_zf_elsewhere") >= 1, "a person can bring it back to the first tab")
		check(room.host_slot == 0, "the host stays the host")

	# A lost link: the same copy of the game, on a new connection, before the old one is missed.
	var before := net.got(1, "_zf_elsewhere")
	hello(4, 111, true, "join", room.code)
	check(int(room.players[0]["peer"]) == 4 and net.got(1, "_zf_elsewhere") == before, "a lost link gets its seat back")
	# The other tab was closed: nobody flies the ship.
	hello(6, 222, false, "join", room.code)
	sv.on_peer_left(6)
	hello(7, 111, true, "join", room.code)
	check(int(room.players[0]["peer"]) == 7, "an empty seat is free for either")
	# Games from before this say nothing: as it always was.
	hello(8, 0, false, "join", room.code)
	check(int(room.players[0]["peer"]) == 8, "an older game can still join again")
	hello(9, 111, true, "join", room.code)
	check(int(room.players[0]["peer"]) == 9 and net.got(8, "_zf_elsewhere") == 0, "and is sent nothing it does not know")
	done()
