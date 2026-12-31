extends "res://tests/test_case.gd"
# The server tells a guarding owner that it stopped a rival (caps 3 only, once per 10 s).
class FakeNet extends Node:
	var sent: Array = []
	@warning_ignore("native_method_override")
	func rpc_id(peer: int, method: StringName, ...args: Array) -> Error:
		sent.append([peer, str(method), args]); return OK
func _initialize() -> void:
	for caps in [2, 3]:
		var net := FakeNet.new(); root.add_child(net)
		var sv := MatchServer.new(net)
		sv.on_caps(1001, caps); sv.on_hello(1001, "host", "ANNA", "a", "")
		var room: MatchServer.Room = sv._rooms.values()[0]
		sv.on_caps(1002, caps); sv.on_hello(1002, "join", "BORIS", "b", room.code)
		sv.on_start_v2(1001, {"pilots": 2, "ai_skill": 2})
		check(int(net.sent.filter(func(x): return x[1] == "_cl_start")[0][2][0]["ai_skill"]) == 2, "start info carries the AI skill")
		var p: Vector3 = room.gen.planets[3]["pos"]
		sv.on_pos(1001, p.x, p.y, 0, 0); sv.on_claim(1001, 3)
		sv.on_pos(1002, p.x, p.y, 0, 0)
		for i in 5: sv.on_claim(1002, 3)
		check(room.planet_owner[3] == 0, "the claim is refused")
		var got: Array = net.sent.filter(func(x): return x[1] == "_xx_guarded")
		check(got.size() == (1 if caps == 3 else 0) and got.all(func(x): return x[0] == 1001 and x[2] == [3, 1]), "caps %d: %d message(s) to the owner" % [caps, got.size()])
	done()
