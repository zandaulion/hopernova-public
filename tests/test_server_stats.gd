extends "res://tests/test_case.gd"

# Dashboard stats test: MatchServer + ServerStats with a fake network. A match starts,
# a late joiner arrives, the match ends; live.json and history.json are written, hold no
# room codes, names or device ids, and history survives a restart.

class FakeNet extends Node:
	@warning_ignore("native_method_override")
	func rpc_id(_peer: int, _method: StringName, ..._args: Array) -> Error:
		return OK


func _read(dir: String, name: String) -> Dictionary:
	var t := FileAccess.get_file_as_string(dir + "/" + name)
	var v = JSON.parse_string(t)
	return v if v is Dictionary else {}

func _initialize() -> void:
	var dir := OS.get_user_data_dir()
	var net := FakeNet.new()
	root.add_child(net)
	var sv := MatchServer.new(net)
	sv.stats.configure(dir)
	sv.on_hello(1001, "host", "ANNA BANANA", "dev-secret-a", "")
	var room: MatchServer.Room = sv._room_of(1001)
	sv.on_hello(1002, "join", "BORIS", "dev-secret-b", room.code)
	sv.on_settings_v2(1001, {"pilots": 5, "goal": "race", "race_target": 3, "size": 0})
	sv.tick(11.0)
	check(FileAccess.file_exists(dir + "/history.json") and _read(dir, "history.json").get("days") is Dictionary,
		"a fresh folder gets a history.json before any match")
	var live := _read(dir, "live.json")
	check(live.get("lobbies") == 1.0 and int(live.get("people_in_lobbies", -1)) == 2 and (live.get("matches") as Array).is_empty(), "a lobby with two people, no match yet")
	sv.on_start_v2(1001, {})
	sv.on_hello(1003, "join", "LATE LARRY", "dev-secret-c", room.code)
	sv.tick(11.0)
	live = _read(dir, "live.json")
	var ms: Array = live.get("matches", [])
	check(ms.size() == 1, "one match being played")
	var m: Dictionary = ms[0] if ms.size() > 0 else {}
	check(int(m.get("people", 0)) == 3 and int(m.get("ai", -1)) == 2 and m.get("goal") == "race" and int(m.get("race_target", 0)) == 3 and int(m.get("size", -1)) == 0,
		"it shows 3 people, 2 AI, first to 3, small (%s)" % [m])
	check(int(live.get("people_online", 0)) == 3 and int(live.get("lobbies", -1)) == 0, "3 people online, no lobbies")
	var text := FileAccess.get_file_as_string(dir + "/live.json") + FileAccess.get_file_as_string(dir + "/history.json")
	check(not text.contains(room.code) and not text.contains("ANNA") and not text.contains("LARRY") and not text.contains("dev-secret"),
		"no room code, pilot name or device id in either file")
	var hist := _read(dir, "history.json")
	var day: Dictionary = (hist.get("days", {}) as Dictionary).get(ServerStats.today(), {})
	check(int(day.get("matches", 0)) == 1 and int(day.get("people", 0)) == 2 and int(day.get("ai", 0)) == 3 and int(day.get("late_joins", 0)) == 1,
		"today: 1 match, 2 people at the start, 3 AI, 1 late joiner (%s)" % [day])
	check(int(day.get("takeovers", 0)) == 1, "the late joiner took over an AI pilot, counted once (%d)" % int(day.get("takeovers", 0)))
	check(int(day.get("peak_matches", 0)) == 1 and int(day.get("peak_people", 0)) == 3, "peaks: 1 match, 3 people")
	check(int((day.get("goals", {}) as Dictionary).get("race", 0)) == 1 and int((day.get("sizes", [0]) as Array)[0]) == 1, "goal and size counted")
	room.started_ms -= 90000 # as if it had run for a minute and a half
	sv._end_match(room)
	sv.tick(11.0)
	day = (_read(dir, "history.json").get("days", {}) as Dictionary).get(ServerStats.today(), {})
	check(int(day.get("finished", 0)) == 1 and absf(float(day.get("minutes", 0)) - 1.5) < 0.11, "it ends: 1 finished, 1.5 minutes (%s)" % day.get("minutes"))
	check((_read(dir, "live.json").get("matches") as Array).is_empty(), "and live.json no longer shows it")
	# A match everyone leaves counts too.
	sv.on_start_v2(1001, {})
	room.started_ms -= 30000
	for p in [1001, 1002, 1003]:
		sv.on_leave(p) if sv.has_method("on_leave") else sv.on_peer_left(p)
	sv.tick(11.0)
	day = (_read(dir, "history.json").get("days", {}) as Dictionary).get(ServerStats.today(), {})
	check(int(day.get("matches", 0)) == 2 and int(day.get("finished", 0)) == 2, "a match everyone left also finishes (%d/%d)" % [int(day.get("matches", 0)), int(day.get("finished", 0))])
	# Restart: history is read back and added to.
	var sv2 := MatchServer.new(net)
	sv2.stats.configure(dir)
	sv2.stats.match_started(1, 0, "clusters", 1)
	sv2.tick(11.0)
	day = (_read(dir, "history.json").get("days", {}) as Dictionary).get(ServerStats.today(), {})
	check(int(day.get("matches", 0)) == 3, "after a restart the day keeps counting (%d)" % int(day.get("matches", 0)))
	check(not FileAccess.file_exists(dir + "/live.json.tmp"), "no temporary file left behind")
	var off := MatchServer.new(net)
	off.tick(11.0)
	check(not off.stats.enabled(), "without --stats nothing is kept")
	done()
