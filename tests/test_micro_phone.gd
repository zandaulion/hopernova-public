extends "res://tests/test_case.gd"

# MICRO on a phone: the game starts a match from a real MatchServer's start info for a MICRO
# room, builds the same 2-cluster universe on a 300 m torus, shows 3 landmarks, and flies
# across the wrap without errors.

class FakeNet extends Node:
	var sent: Array = []
	@warning_ignore("native_method_override")
	func rpc_id(peer: int, method: StringName, ...args: Array) -> Error:
		sent.append([peer, str(method), args])
		return OK
	func last(peer: int, method: String) -> Array:
		for i in range(sent.size() - 1, -1, -1):
			if int(sent[i][0]) == peer and sent[i][1] == method:
				return sent[i][2]
		return []

var frame := 0
var gm
var info: Dictionary

func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())

func _process(_d: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null:
		return false
	gm = main.get_node("GameManager")
	match frame:
		10:
			var net := FakeNet.new()
			root.add_child(net)
			var sv := MatchServer.new(net)
			sv.on_caps(1001, 2)
			sv.on_hello(1001, "host", "HOST", "dev-1001", "")
			sv.on_settings_v2(1001, {"size": UniverseManager.SIZE_MICRO, "pilots": 6, "goal": "race", "race_target": 8})
			sv.on_start_v2(1001, {})
			info = net.last(1001, "_cl_start")[0]
			check(int(info.get("size", -1)) == UniverseManager.SIZE_MICRO, "the server sends size MICRO")
			gm._on_match_started(info)
		14:
			var u: UniverseManager = gm._universe
			check(UniverseManager.UNIVERSE_W == 300.0 and u.clusters.size() == 2, "the phone builds 2 clusters on a 300 m torus")
			check(u.planets.size() == int(info.get("planet_count", -1)), "the same planets as the server (%d)" % u.planets.size())
			check(gm._match_race_target == 2, "FIRST TO 8 reads FIRST TO 2 (%d)" % gm._match_race_target)
		40:
			var par = root.get_node("Main").find_children("*", "BackgroundParallax", true, false)[0]
			var shown := 0
			for lm in par._landmarks:
				if (lm["node"] as Node3D).visible:
					shown += 1
			check(shown == 3, "3 of the %d landmarks show on the small torus (%d)" % [par._landmarks.size(), shown])
			# Fly off the edge of the torus.
			gm._astronaut.position = Vector3(301.5, 150.0, 0.0)
		44:
			var p: Vector3 = gm._astronaut.position
			check(p.x >= 0.0 and p.x < 20.0 and p.y >= 0.0 and p.y < 300.0, "past the east edge the ship comes back in at the west (%s)" % p)
			done()
	return false
