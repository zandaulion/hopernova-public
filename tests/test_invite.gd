extends "res://tests/test_case.gd"

# Invite links and finding the match server from the page the game runs on, the codes that
# get through, and a server that asks games from before OLDEST_CAPS to update.

const NetScript := preload("res://scripts/net/net.gd")


class FakeNet extends Node:
	var sent: Array = []
	@warning_ignore("native_method_override")
	func rpc_id(peer: int, method: StringName, ...args: Array) -> Error:
		sent.append([peer, str(method), args])
		return OK


func _initialize() -> void:
	check(NetScript.page_server_url("https:", "play.example.org") == "wss://play.example.org/ws", "an https page: wss on the same host")
	check(NetScript.page_server_url("http:", "192.168.1.20:8080") == "ws://192.168.1.20:8080/ws", "an http page keeps its port")
	check(NetScript.page_server_url("file:", "") == "", "a file has no server")
	check(NetScript.code_in_query("?join=BALO") == "BALO", "the code in a link")
	check(NetScript.code_in_query("?perf&join=miku") == "MIKU", "small letters, after another switch")
	for bad in ["", "?", "?join=", "?join=BAL", "?join=BALOO", "?join=AAAA", "?join=BA%20", "?joined=BALO"]:
		check(NetScript.code_in_query(bad) == "", "no code in '%s'" % bad)
	check(MatchServer.is_code("ZUZU") and not MatchServer.is_code("ZUZ1"), "what a code looks like")
	var net := NetScript.new()
	check(net.invite_url("BALO") == "", "no invite link without a page")
	check(net.invited_code() == "", "nobody is invited outside a browser")
	net.free()

	# A server that has moved on: the old game hears why, the new one gets in.
	var fake := FakeNet.new()
	root.add_child(fake)
	var sv := MatchServer.new(fake)
	sv.on_hello(1, "host", "OLD", "dev-1", "")
	check(sv._room_of(1) != null, "today every game may play, even one that says nothing about itself")
	sv.oldest_caps = 3
	fake.sent.clear()
	sv.on_caps(2, 2)
	sv.on_hello(2, "host", "OLDER", "dev-2", "")
	check(sv._room_of(2) == null and fake.sent.size() == 1 and fake.sent[0][2][0] == "UPDATE HOPERNOVA TO JOIN THIS GAME", "an older game is told to update")
	sv.on_caps(3, 3)
	sv.on_hello(3, "host", "NEW", "dev-3", "")
	check(sv._room_of(3) != null, "a current one plays")
	done()
