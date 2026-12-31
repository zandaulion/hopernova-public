extends "res://tests/test_case.gd"

# ServerGuard and the match server's use of it.

class FakeNet extends Node:
	var sent: Array = []
	var kicked: Array = []
	@warning_ignore("native_method_override")
	func rpc_id(peer: int, method: StringName, ...args: Array) -> Error:
		while args.size() < 3:
			args.append(null)
		sent.append([peer, str(method), args])
		return OK
	func kick(peer: int, reason: String) -> void:
		kicked.append([peer, reason])


func last_msg(net: FakeNet, peer: int) -> String:
	var m := net.sent.filter(func(s): return s[0] == peer and s[1] == "_cl_message")
	return str(m.back()[2][0]) if not m.is_empty() else ""

func _initialize() -> void:
	var g := ServerGuard.new()
	var ok := 0
	for i in range(ServerGuard.MAX_PEERS):
		if g.on_connect(1000 + i):
			ok += 1
	check(ok == ServerGuard.MAX_PEERS and not g.on_connect(99999), "takes %d connections, refuses the next" % ok)
	g = ServerGuard.new()
	g.on_connect(5)
	var allowed := 0
	for i in range(200):
		if g.allow(5):
			allowed += 1
	check(allowed >= int(ServerGuard.MSG_BURST) and allowed < int(ServerGuard.MSG_BURST) + 5, "a burst of 200 messages: %d let through, then cut off" % allowed)
	check(str(g.kicked.get(5, "")) == "flooding", "and marked as flooding")
	g.on_connect(6)
	g._peers[6]["last_ms"] -= 10000 # ten seconds of normal play: 8 positions a second
	var steady := true
	for i in range(80):
		steady = steady and g.allow(6)
	check(steady, "normal play is never cut off")
	check(not g.allow(777), "a message from an unknown connection is refused")
	# Idle connections.
	g.on_connect(7)
	g._peers[7]["since_ms"] -= ServerGuard.IDLE_MS + 10
	g.set_in_room(6, true)
	g._peers[6]["since_ms"] -= ServerGuard.IDLE_MS + 10
	var idle := g.idle_peers()
	check(idle.has(7) and not idle.has(6), "drops a connection outside any game after %d s, not one in a game" % (ServerGuard.IDLE_MS / 1000))

	# --- Through the match server ------------------------------------------------------
	var net := FakeNet.new()
	root.add_child(net)
	var sv := MatchServer.new(net)
	for i in range(ServerGuard.HOSTS_PER_PEER):
		sv.on_hello(2001, "host", "ANNA", "dev-a", "")
	var opened := net.sent.filter(func(s): return s[0] == 2001 and s[1] == "_cl_joined").size()
	sv.on_hello(2001, "host", "ANNA", "dev-a", "")
	var opened2 := net.sent.filter(func(s): return s[0] == 2001 and s[1] == "_cl_joined").size()
	check(opened == ServerGuard.HOSTS_PER_PEER and opened2 == opened, "one connection opens at most %d games (%d)" % [ServerGuard.HOSTS_PER_PEER, opened])
	check(last_msg(net, 2001).begins_with("TOO MANY NEW GAMES"), "and is told why")
	var made := 0
	for i in range(40):
		var before: int = sv._rooms.size()
		sv.on_hello(3000 + i, "host", "BOT", "dev-%d" % i, "")
		if sv._rooms.size() > before:
			made += 1
	check(made < 20, "a rush of new games from many connections is slowed (%d of 40 more)" % made)

	# Code guessing: per connection, then server-wide.
	var codes := ["BABA", "BEBE", "BIBI", "BOBO", "BUBU", "DADA", "DEDE", "DIDI", "DODO", "DUDU"]
	for c in codes:
		if not sv._rooms.has(c):
			sv.on_hello(4001, "join", "EVE", "dev-e", c)
	check(net.kicked.any(func(k): return k[0] == 4001), "a connection guessing codes is dropped after %d wrong ones" % ServerGuard.BAD_CODES_PER_PEER)
	for i in range(80):
		sv.on_hello(5000 + i, "join", "EVE", "dev-x%d" % i, "ZAZA" if not sv._rooms.has("ZAZA") else "ZEZE")
	check(last_msg(net, 5079).begins_with("TOO MANY TRIES"), "many guesses from many connections pause joins by unknown code")
	# Wrong codes count during the pause too: it must not make guessing free.
	for i in range(ServerGuard.BAD_CODES_PER_PEER):
		sv.on_hello(5500, "join", "EVE", "dev-p", "ZAZA" if not sv._rooms.has("ZAZA") else "ZEZE")
	check(net.kicked.any(func(k): return k[0] == 5500), "a connection guessing during the pause is dropped as well")
	# A real code still works while unknown ones are paused.
	var real: String = sv._rooms.keys()[0]
	sv.on_hello(6001, "join", "FRED", "dev-f", real)
	check(net.sent.any(func(s): return s[0] == 6001 and s[1] == "_cl_joined"), "a real code still gets in during the pause")
	check(not sv.guard._peers[6001].is_empty() and bool(sv.guard._peers[6001]["in_room"]), "a joined connection counts as in a game")

	# At most MAX_PLAYING matches.
	var net2 := FakeNet.new()
	root.add_child(net2)
	var sv2 := MatchServer.new(net2)
	sv2.guard._host_tokens = 1000.0
	for i in range(ServerGuard.MAX_PLAYING):
		var r := MatchServer.Room.new()
		r.code = "R%03d" % i
		r.state = "playing"
		sv2._rooms[r.code] = r
	sv2.on_hello(7001, "host", "GINA", "dev-g", "")
	sv2.on_start(7001, 300, 0, 1)
	check(sv2._rooms[sv2._peer_room[7001]].state == "lobby" and last_msg(net2, 7001).begins_with("THE SERVER IS BUSY"), "no %dst match at once" % (ServerGuard.MAX_PLAYING + 1))

	# The leaderboard stays bounded.
	for i in range(MatchServer.BOARD_MAX + 50):
		sv2._board["d%d" % i] = {"name": "X", "matches": 1 if i < 100 else 5, "wins": 0, "clusters": 0, "planets": 0, "best": 0}
	sv2._trim_board()
	var kept_low := 0
	for i in range(100):
		if sv2._board.has("d%d" % i):
			kept_low += 1
	check(sv2._board.size() == MatchServer.BOARD_MAX and kept_low == 50, "the leaderboard keeps %d pilots, dropping the least played" % MatchServer.BOARD_MAX)

	# Asking for the leaderboard is cheap, limited, right, and gives no device ids away.
	var net3 := FakeNet.new()
	root.add_child(net3)
	var sv3 := MatchServer.new(net3)
	for i in range(MatchServer.BOARD_MAX):
		sv3._board["d%d" % i] = {"name": "BRAVE COMET", "matches": 1, "wins": 0, "clusters": i, "planets": 0, "best": 0}
	sv3.on_board(8000, "d0")
	var t0 := Time.get_ticks_usec()
	for i in range(200):
		sv3.on_board(8001 + i, "d0")
	var each := (Time.get_ticks_usec() - t0) / 200.0
	check(each < 1000.0, "a full leaderboard is answered in %.0f microseconds" % each)
	var rows: Array = net3.sent[0][2][0]
	check(rows.size() == MatchServer.BOARD_ROWS + 1 and rows[0]["clusters"] == MatchServer.BOARD_MAX - 1 and not rows[0]["me"]
		and rows.back()["me"] and rows.back()["rank"] == MatchServer.BOARD_MAX, "the best %d and one's own place" % MatchServer.BOARD_ROWS)
	check(not JSON.stringify(rows).contains("dev") and not JSON.stringify(rows).contains("d0"), "without device ids")
	sv3.on_board(8900, "d%d" % (MatchServer.BOARD_MAX - 1))
	check(net3.sent.back()[2][0][0]["me"] and net3.sent.back()[2][0].size() == MatchServer.BOARD_ROWS, "one's own row among the best is marked")
	sv3.on_board(8901, "")
	check(not net3.sent.back()[2][0].any(func(r): return r["me"]), "and only one's own")
	net3.sent.clear()
	for i in range(100):
		sv3.on_board(8902, "d0")
	check(net3.sent.size() <= int(ServerGuard.BOARD_BURST) + 1, "100 questions at once get %d answers" % net3.sent.size())

	# A link replaced by a newer one of the same phone no longer counts as in a game.
	sv3.on_hello(9001, "host", "BRAVE COMET", "dev-r", "")
	sv3.on_hello(9002, "join", "BRAVE COMET", "dev-r", sv3._peer_room[9001])
	check(not sv3.guard._peers[9001]["in_room"] and sv3.guard._peers[9002]["in_room"], "a replaced connection can go idle")

	# Absurd positions never reach the others; one just off the map is put back on it.
	var sv5 := MatchServer.new(net3)
	sv5.on_hello(9101, "host", "BRAVE COMET", "dev-s", "")
	sv5.on_start(9101, 300, 1, 0)
	var pl: Dictionary = sv5._rooms.values()[0].players[0]
	sv5.on_pos(9101, 10.0, 20.0, 1.0, 1.0)
	for far in [1e300, -1e300, 1e39, 1e9, INF, NAN]:
		sv5.on_pos(9101, far, 5.0, 0.0, 0.0)
		sv5.on_pos(9101, 5.0, far, 0.0, 0.0)
	check(is_equal_approx(pl["x"], 10.0) and is_equal_approx(pl["y"], 20.0), "absurd positions are ignored")
	sv5.on_pos(9101, -10.0, UniverseManager.UNIVERSE_H + 20.0, 0.0, 0.0)
	check(is_equal_approx(pl["x"], UniverseManager.UNIVERSE_W - 10.0) and is_equal_approx(pl["y"], 20.0), "a place off the edge is wrapped")

	# Names kept before they were checked are cleaned when the leaderboard is read.
	var path := "user://test_board.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"a": {"name": "RUDE WORDS", "matches": 1}, "b": {"name": "SPARKLY SATELLI 3", "matches": 1}, "c": "junk"}))
	f.close()
	var sv4 := MatchServer.new(net3)
	sv4.load_board(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(PlayerIdentity.is_made_up(sv4._board["a"]["name"]) and sv4._board["b"]["name"] == "SPARKLY SATELLI 3" and not sv4._board.has("c"), "old names on the leaderboard are checked too")
	done()
