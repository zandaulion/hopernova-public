extends SceneTree

## Proves a match server works from a player's side: connects, opens a game, joins it as a
## second player, prints the code and leaves. server/check.sh runs it.
##   HOPERNOVA_SERVER=wss://host/ws godot --headless --path . --script res://scripts/net/server_check.gd

const TIMEOUT_S := 20.0

var _host: Node
var _guest: Node
var _waited := 0.0


## From the first frame, when the tree is up.
func _start() -> void:
	_host = _player("Host")
	_host.connection_failed.connect(func(why: String) -> void: _finish(false, why))
	_host.server_message.connect(func(why: String) -> void: _finish(false, why))
	_host.room_joined.connect(_on_hosted)
	_host.host_room("CHECK ONE", "server-check-1")


## Two players in one process: each gets a multiplayer of its own.
func _player(label: String) -> Node:
	var net: Node = load("res://scripts/net/net.gd").new()
	net.name = "Net"
	var home := Node.new()
	home.name = label
	set_multiplayer(MultiplayerAPI.create_default_interface(), NodePath("/root/" + label))
	root.add_child(home)
	home.add_child(net)
	return net


func _on_hosted(code: String, _slot: int) -> void:
	_guest = _player("Guest")
	_guest.connection_failed.connect(func(why: String) -> void: _finish(false, why))
	_guest.server_message.connect(func(why: String) -> void: _finish(false, why))
	_guest.room_joined.connect(func(joined: String, slot: int) -> void:
		_finish(joined == code and slot != _host.my_slot, "two players met in game %s" % code))
	_guest.join_room(code, "CHECK TWO", "server-check-2")


func _process(delta: float) -> bool:
	if _host == null:
		_start()
	_waited += delta
	if _waited > TIMEOUT_S:
		_finish(false, "no answer from %s in %d s" % [_host.server_url(), int(TIMEOUT_S)])
	return false


func _finish(ok: bool, what: String) -> void:
	if _waited < 0.0:
		return
	_waited = -1000.0
	print(("CHECK OK: " if ok else "CHECK FAILED: ") + what)
	for net in [_guest, _host]:
		if net:
			net.leave_room()
	create_timer(0.6).timeout.connect(func() -> void: quit(0 if ok else 1))
