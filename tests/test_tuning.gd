extends "res://tests/test_case.gd"

# The numbers of a match come from the server (MatchTuning): its file, what is allowed in it,
# what a match in play keeps, what older games get, and that the guide lists every setting.

class FakeNet extends Node:
	var sent: Array = []
	@warning_ignore("native_method_override")
	func rpc_id(peer: int, method: StringName, ...args: Array) -> Error:
		sent.append([peer, str(method), args])
		return OK
	func last(peer: int, method: String) -> Array:
		return sent.filter(func(s: Array) -> bool: return s[0] == peer and s[1] == method).back()[2]

const FILE := "user://tuning.json"
var net: FakeNet
var sv: MatchServer


func write(text: String) -> void:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func serve() -> void:
	net = FakeNet.new()
	root.add_child(net)
	sv = MatchServer.new(net)
	sv.tuning_path = FILE


## A game with two people; caps: what the second one's phone knows.
func game(caps: int, settings := {}) -> MatchServer.Room:
	for p in [1001, 1002]:
		if sv._peer_room.has(p):
			sv.on_leave(p)
	sv.guard = ServerGuard.new() # one link may not open this many games
	sv.on_caps(1001, 5)
	sv.on_hello(1001, "host", "ANNA", "a", "")
	var room: MatchServer.Room = sv._rooms[sv._peer_room[1001]]
	sv.on_caps(1002, caps)
	sv.on_hello(1002, "join", "BORIS", "b", room.code)
	sv.on_start_v2(1001, {"pilots": 3}.merged(settings))
	return room


func _initialize() -> void:
	# The rules themselves.
	var guide := FileAccess.get_file_as_string("res://docs/MATCH_TUNING.md")
	for key in MatchTuning.RULES:
		var rule: Dictionary = MatchTuning.RULES[key]
		if MatchTuning.problem_with(key, rule["is"]) != "" or not guide.contains("`%s`" % key) or str(rule.get("what", "")) == "":
			check(false, "%s: its usual value is allowed, and the guide has it" % key)
	check(MatchTuning.RULES.size() > 50, "every usual value is allowed, and docs/MATCH_TUNING.md has all %d" % MatchTuning.RULES.size())
	check(MatchTuning.from_values({}).usual_settings() == MatchHud.starting_settings({}), "a new game's usual settings are the app's own")
	check(MatchTuning.RULES["orb_back_s"]["is"] * 1000 == UniverseManager.ORB_REGROW_MS, "orbs come back as in solo play")
	check(MatchTuning.AI_LEVELS.size() == MatchBot.SKILL_NAMES.size() and MatchTuning.new().ai_skill(1)["hop"] == 5.5, "AI pilots have their numbers from it")

	# What is not allowed is left out, and the rest counts.
	var odd := MatchTuning.from_values({"nova_cost": 0, "nova_planets": 10.5, "guard_s": "60", "wave_cost": NAN, "no_such": 1,
		"usual_size": "huge", "usual_minutes": 7, "usual_powers": 1, "jump_cost": null, "clear_cost": [1], "conquest_cost": 12.0})
	check(odd.changed() == {"conquest_cost": 12} and odd.problems.size() == 10, "ten wrong values are left out, the right one counts")
	check(odd.count("nova_cost") == 3, "a wrong one leaves the usual one")
	var told := MatchTuning.from_server({"nova_cost": 99, "guard_s": "x", "power_rest_s": 1, "later": 3})
	check(told.changed() == {"nova_cost": 99}, "a phone takes what its server says, as long as it is a number it knows")
	check(MatchTuning.from_server(null).changed().is_empty(), "a server that says nothing: as usual")

	# The command line's changes to the file.
	DirAccess.remove_absolute(FILE)
	check(MatchTuning.change_file(FILE, ["nova_cost=4", "usual_late_join=false", "capture_share=0.5"]) == "", "the file is made")
	check(MatchTuning.from_values(MatchTuning.parse(MatchTuning.read_text(FILE))).changed() == {"nova_cost": 4, "usual_late_join": false, "capture_share": 0.5}, "with what was asked")
	var was := MatchTuning.read_text(FILE)
	check(MatchTuning.change_file(FILE, ["guard_s=60", "nova_cost=-1"]) != "" and MatchTuning.read_text(FILE) == was, "one wrong change: none is made")
	check(MatchTuning.change_file(FILE, ["nova_cost="]) != "" and MatchTuning.change_file(FILE, ["nova_cost"]) != "", "and one without a value is wrong")
	check(MatchTuning.change_file(FILE, ["nova_cost=usual"]) == "" and not MatchTuning.read_text(FILE).contains("nova"), "usual takes it out")

	# A match.
	write('{"nova_cost": 4, "nova_planets": 6, "power_rest_s": 20, "start_fuel": 30, "capture_share": 0.5, "ai_normal_hop": 9, "usual_size": "micro", "usual_minutes": 5}')
	serve()
	var room := game(5)
	check(room.size_id == UniverseManager.SIZE_MICRO and room.duration_s == 300, "a new game has the server's usual settings")
	check(net.last(1001, "_cl_lobby")[2]["usual"]["size"] == UniverseManager.SIZE_MICRO, "and the lobby tells the phone")
	var info: Dictionary = net.last(1002, "_cl_start")[0]
	check(info["tuning"]["nova_cost"] == 4 and info["tuning"]["start_fuel"] == 30 and info["share"] == 0.5, "the phones get the numbers")
	check(not info["tuning"].has("power_rest_s"), "but not those only the server needs")
	check(room.bots.values()[0].skill["hop"] == 9.0, "AI pilots fly as the file says")
	var mp := room.powers
	sv.on_pos(1001, room.gen.clusters[0]["center"].x, room.gen.clusters[0]["center"].y, 0, 0)
	mp.purse(0)["banked"] = 3
	check(mp.use(0, MatchPowers.NOVA) == MatchPowers.NO_RELICS, "3 relics no longer pay a nova")
	mp.purse(0)["banked"] = 4
	check(mp.use(0, MatchPowers.NOVA) == "" and mp.purse(0)["banked"] == 0 and mp.novas[0]["planets"].size() == 6, "4 do, and it takes 6 planets")
	GameClock.skip(19000)
	mp.purse(0)["banked"] = 9
	check(mp.use(0, MatchPowers.WAVE) == MatchPowers.NO_REST, "the rest is 20 seconds")

	# The file changes while it is played.
	write('{"nova_cost": 7}')
	check(sv._start_info(room, 0)["tuning"]["nova_cost"] == 4 and MatchPowers.cost_of(MatchPowers.NOVA, room.tuning) == 4, "a match in play keeps its numbers")
	var next := game(5)
	check(net.last(1001, "_cl_start")[0]["tuning"]["nova_cost"] == 7 and next.tuning.count("nova_planets") == 10, "the next one has the new ones, without a restart")
	write('{"nova_cost": 8,,}')
	check(game(5).tuning.count("nova_cost") == 7, "a broken file changes nothing")
	write('{"nova_cost": 800, "guard_s": 60}')
	room = game(5)
	check(room.tuning.count("nova_cost") == 3 and room.tuning.count("guard_s") == 60, "a mistyped price is the usual one")
	DirAccess.remove_absolute(FILE)
	check(game(5).tuning.changed().is_empty(), "no file: everything as usual")

	# Conquests: as many as a pilot can pay, and a stopped one gives nothing back.
	write('{"conquest_once": false, "conquest_back": 0, "conquest_cost": 5}')
	room = game(5)
	mp = room.powers
	var middle: Vector3 = room.gen.clusters[1]["center"]
	sv.on_pos(1001, middle.x, middle.y, 0, 0)
	mp.purse(0)["banked"] = 20
	check(net.last(1001, "_cl_start")[0]["tuning"]["conquest_once"] == false, "the phones hear that there is no limit")
	check(mp.use(0, MatchPowers.CONQUEST) == "" and not mp._purse_info(0)["used"], "a conquest doesn't use up the next one")
	GameClock.skip(8100)
	sv.on_pos(1001, middle.x, middle.y, 0, 0)
	check(mp.use(0, MatchPowers.CONQUEST) == MatchPowers.NO_REST and mp.purse(0)["banked"] == 15, "but one at a time, and the refused one is free")
	sv.on_pos(1002, room.gen.clusters[1]["beacon_pos"].x, room.gen.clusters[1]["beacon_pos"].y, 0, 0)
	mp.step(GameClock.msec())
	check(mp.conquests.is_empty() and mp.purse(0)["banked"] == 15, "a rival stops it: the relics are gone")
	check(mp.use(0, MatchPowers.CONQUEST) == "" and mp.purse(0)["banked"] == 10, "and it can try again")

	# Older games know nothing of it.
	write('{"nova_cost": 4, "power_rest_s": 20, "ai_normal_hop": 9}')
	room = game(4)
	check(room.powers != null and room.tuning.count("nova_cost") == 3, "with an older game in it the price is the one it shows")
	check(room.tuning.count("power_rest_s") == 20 and room.bots.values()[0].skill["hop"] == 9.0, "what it doesn't show still counts")
	check(net.last(1001, "_cl_start")[0]["tuning"]["nova_cost"] == 3, "and everyone sees the same")
	room = game(5, {"pilots": 6})
	sv.on_caps(1003, 4)
	sv.on_hello(1003, "join", "OLD", "c", room.code)
	check(net.last(1003, "_cl_message")[0].begins_with("UPDATE") and not sv._peer_room.has(1003), "an older game cannot join a match with other prices")
	write('{"power_rest_s": 20}')
	room = game(5, {"pilots": 6})
	sv.on_hello(1003, "join", "OLD", "c", room.code)
	check(sv._peer_room.has(1003), "but one where it sees everything as usual")
	done()
