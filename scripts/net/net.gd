extends Node

## Multiplayer link (autoload "Net", at /root/Net on phones and on the server alike, so the
## RPCs below line up). Phones fly their own ship; the server only referees who owns which
## planet and beacon, keeps the clock and relays where everyone is.
##
## Phones: host_room() / join_room() connect, then everything arrives as signals.
## Server: scenes/server.tscn calls start_server(); MatchServer holds the rooms.

signal connection_failed(reason: String)
signal disconnected
signal room_joined(code: String, slot: int)
## settings: {duration_s, ai_count, ai_skill, pilots, goal, race_target, size, late_join}
signal lobby_updated(players: Array, host_slot: int, settings: Dictionary)
signal match_started(info: Dictionary)
## A planet we tried to take is defended: its owner is right by it.
signal planet_defended(planet_id: int, by: int)
## A rival tried to take a planet our ship is guarding.
signal planet_guarded(planet_id: int, by: int)
## A rival drew a well: it pulls our ship too.
signal rival_well(slot: int, pos: Vector3, loop_r: float, life: float, radius_mult: float)
signal planet_owner_changed(planet_id: int, owner: int)
signal beacon_owner_changed(cluster_id: int, owner: int)
signal ghosts_updated(data: PackedFloat32Array)
signal match_over(ranking: Array)
signal server_message(text: String)
signal board_received(rows: Array)
## The link to a game dropped and we are trying to get back in (attempt counts from 1).
signal reconnecting(attempt: int)
## Back in the same room after a drop.
signal reconnected
## The way back in was refused (the room is gone, usually): text is the server's reason.
signal rejoin_failed(text: String)
## Once a second from the server while in a room: the match clock and who is away.
signal clock_tick(remaining_ms: int, away: PackedInt32Array)
## A trap planet's charge (PlanetEffects): TRAP_LOOPS means it just went supernova.
signal trap_state_changed(planet_id: int, charge: int, by: int)
## Relics and powers (MatchPowers). state: the slot that has it, or MatchPowers.FREE.
signal relic_changed(id: int, pos: Vector3, state: int)
signal purse_changed(purse: Dictionary)
## Somebody's power: {kind, slot, x, y, planets, ms}, or ours refused: {kind, slot, no}.
signal power_used(info: Dictionary)
## The open games: {on, games: [{code, goal, race_target, size, people, pilots, playing,
## duration_s, left_s}], again_s}. Empty: the server could not be asked.
signal games_received(info: Dictionary)

const DEFAULT_URL := "ws://127.0.0.1:8130"
## Written at build time; not in git. Line 1: the match server's address. Line 2 (optional):
## the page where the same game runs in a browser, for invite links from the app.
const SERVER_URL_FILE := "res://net_server.cfg"
## Where a browser build with no address of its own looks: this path on the site it came from.
const PAGE_SERVER_PATH := "/ws"
const POS_INTERVAL := 0.12
## Nothing from the server for this long while in a room means the link is dead, even if
## the socket still looks open (common after the app was in the background).
const STALE_MS := 7000
## After coming back to the app, the server must answer the resync within this long.
const RESUME_ANSWER_MS := 4000
## Keep trying to get back into the room this long (the server keeps the slot 10 minutes).
const GIVE_UP_MS := 9 * 60 * 1000
const RETRY_MAX_S := 8.0

var is_server: bool = false
var server: MatchServer
var room_code: String = ""
var my_slot: int = -1
var in_room: bool = false

var _peer: WebSocketMultiplayerPeer
var _pending_hello: Array = []
var _errand: String = "" # what the link was last opened or used for (_connect_then)
var _pos_timer: float = 0.0
## Who we are in the room, for rejoining without the player doing anything.
var _player_name: String = ""
var _device_id: String = ""
## This running copy of the game: two tabs of one browser have the same device id, not this.
var _run: int = (Crypto.new().generate_random_bytes(4).decode_u32(0) & 0x7ffffffe) + 1
var _ship: String = ShipCatalog.DEFAULT
var _color: int = 0
var _last_rx_ms: int = 0
var _answer_by_ms: int = 0       # 0, or when a resync answer is due
var _reconnecting: bool = false
var _reconnect_since_ms: int = 0
var _retry_in: float = 0.0
var _retry_delay: float = 1.0
var _attempt: int = 0
var _last_frame_ms: int = 0


func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void:
		_drop_peer()
		if _reconnecting:
			return # the next attempt is already scheduled
		if in_room:
			_begin_reconnect()
			return
		if _errand == "games":
			games_received.emit({}) # nobody pressed anything: no message
			return
		connection_failed.emit("CAN'T REACH THE GAME SERVER"))  # i18n
	multiplayer.server_disconnected.connect(func() -> void:
		_drop_peer()
		if in_room:
			_begin_reconnect()
			return
		if _errand == "games":
			games_received.emit({})
			return
		disconnected.emit())


func server_url() -> String:
	var env := OS.get_environment("HOPERNOVA_SERVER")
	if env != "":
		return env
	var built_in := _built_in(0)
	if built_in != "":
		return built_in
	var loc = _page()
	if loc != null:
		var url := page_server_url(str(loc.protocol), str(loc.host))
		if url != "":
			return url
	return DEFAULT_URL


## The address a friend opens to land in this game, or "" when there is no such page.
func invite_url(code: String) -> String:
	var loc = _page()
	var page := str(loc.origin) + str(loc.pathname) if loc != null else _built_in(1)
	return "" if page == "" or code == "" else page + "?join=" + code


## The code in the address this page was opened with (an invite link), or "".
func invited_code() -> String:
	var loc = _page()
	return code_in_query(str(loc.search)) if loc != null else ""


## The browser's location object; null outside a browser. An interface, not eval: the page's
## CSP forbids eval.
static func _page():
	return JavaScriptBridge.get_interface("location") if OS.has_feature("web") else null


static func _built_in(line: int) -> String:
	if not FileAccess.file_exists(SERVER_URL_FILE):
		return ""
	var lines := FileAccess.get_file_as_string(SERVER_URL_FILE).split("\n")
	return lines[line].strip_edges() if line < lines.size() else ""


## The match server that belongs to a page: same host, /ws, encrypted if the page is.
static func page_server_url(protocol: String, host: String) -> String:
	if host == "" or not protocol in ["https:", "http:"]:
		return ""
	return ("wss://" if protocol == "https:" else "ws://") + host + PAGE_SERVER_PATH


## "?join=BALO" -> "BALO". Only something shaped like a code gets through.
static func code_in_query(query: String) -> String:
	for part in query.trim_prefix("?").split("&"):
		if part.begins_with("join="):
			var code := part.trim_prefix("join=").to_upper()
			return code if MatchServer.is_code(code) else ""
	return ""


# --- Phone side ----------------------------------------------------------------------

func host_room(player_name: String, device_id: String) -> void:
	_player_name = player_name
	_device_id = device_id
	_connect_then(["host", player_name, device_id, ""])


func join_room(code: String, player_name: String, device_id: String) -> void:
	_player_name = player_name
	_device_id = device_id
	_connect_then(["join", player_name, device_id, code.strip_edges().to_upper()])


## The ship and colour to show in games. Sent after every join (and rejoin), and at once
## when already in a room; the server may give a different colour if this one is taken.
func set_look(ship: String, color: int) -> void:
	_ship = ship
	_color = color
	if _online() and in_room:
		_sv_wear.rpc_id(1, _ship, _color)


## The all-time leaderboard; arrives as board_received. Connects just for it if needed.
func request_board(device_id: String) -> void:
	_connect_then(["board", "", device_id, ""])


## The open games; they arrive as games_received. Connects just for it, and never gets in the
## way of something the player asked for.
func request_games() -> void:
	if _peer == null and not in_room and not _reconnecting:
		_connect_then(["games", "", "", ""])


## The host opens the game to everyone (true) or only to friends with the code.
func set_open(on: bool) -> void:
	if _online() and in_room:
		_zc_open.rpc_id(1, on)


## The host sends a player away.
func remove_player(slot: int) -> void:
	if _online() and in_room:
		_zd_remove.rpc_id(1, slot)


## What this phone understands beyond the oldest protocol (MatchServer._caps):
## 1 ship-to-ship messages, 2 the MICRO universe, 3 planet_guarded, 4 powers, 5 the match's numbers
## (MatchTuning), 6 open games and removing a player, 7 one seat for two tabs. Sent before the hello too, so the server
## knows it when deciding whether this phone may join a MICRO game.
const CAPS := 7
## Opening the link takes longer while a slow phone is still drawing its first frames.
const FIRST_HANDSHAKE_S := 10.0

## settings: {duration_s, pilots, ai_skill, goal, race_target, size, late_join}.
func start_match(settings: Dictionary) -> void:
	if _online():
		_xs_start.rpc_id(1, settings)


## The host's lobby choices, so everyone sees what the match will be.
func send_settings(settings: Dictionary) -> void:
	if _online() and in_room:
		_xs_settings.rpc_id(1, settings)


## A well we drew, so it pulls the other ships too.
func send_well(pos: Vector3, loop_r: float, life: float, radius_mult: float) -> void:
	if _online() and in_room:
		_xv_well.rpc_id(1, pos.x, pos.y, loop_r, life, radius_mult)


func leave_room() -> void:
	# Say goodbye first (so the server frees the slot at once), then close the link.
	var was_online := _online() and in_room
	in_room = false
	room_code = ""
	my_slot = -1
	_stop_reconnect()
	if was_online:
		_sv_leave.rpc_id(1)
		var peer := _peer
		get_tree().create_timer(0.3).timeout.connect(func() -> void:
			if _peer == peer and not in_room:
				_drop_peer())
	else:
		_drop_peer()


## Claims carry a fresh position first, so the server never judges one by a stale report
## (after a warp the last report can be far away).
func send_claim(planet_id: int, pos: Vector3, vel: Vector3) -> void:
	if _online():
		_sv_pos.rpc_id(1, pos.x, pos.y, vel.x, vel.y)
		_sv_claim.rpc_id(1, planet_id)


func send_beacon(cluster_id: int, pos: Vector3, vel: Vector3) -> void:
	if _online():
		_sv_pos.rpc_id(1, pos.x, pos.y, vel.x, vel.y)
		_sv_beacon.rpc_id(1, cluster_id)


## A loop round a trap planet, with a fresh position like a claim.
func send_trap_loop(planet_id: int, pos: Vector3, vel: Vector3) -> void:
	if _online():
		_sv_pos.rpc_id(1, pos.x, pos.y, vel.x, vel.y)
		_tr_loop.rpc_id(1, planet_id)


## What happened to a relic here (MatchPowers.GRAB, BANK, DROP, BUY), with a fresh position.
func send_relic(what: int, id: int, pos: Vector3, vel: Vector3) -> void:
	if _online():
		_sv_pos.rpc_id(1, pos.x, pos.y, vel.x, vel.y)
		_ya_relic.rpc_id(1, what, id)


func send_power(kind: int, pos: Vector3, vel: Vector3, at: int = -1) -> void:
	if _online():
		_sv_pos.rpc_id(1, pos.x, pos.y, vel.x, vel.y)
		_yb_power.rpc_id(1, kind, at)


## Called every frame during a match; sends a few times a second.
func report_position(delta: float, pos: Vector3, vel: Vector3) -> void:
	_pos_timer -= delta
	if _pos_timer > 0.0 or not _online():
		return
	_pos_timer = POS_INTERVAL
	_sv_pos.rpc_id(1, pos.x, pos.y, vel.x, vel.y)


func _online() -> bool:
	return _peer != null and not is_server and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _connect_then(hello: Array) -> void:
	_pending_hello = hello
	_errand = str(hello[0])
	if _online():
		_on_connected()
		return
	_drop_peer()
	_peer = WebSocketMultiplayerPeer.new()
	if not _reconnecting:
		_peer.handshake_timeout = FIRST_HANDSHAKE_S
	var err := _peer.create_client(server_url())
	if err != OK:
		_peer = null
		if _errand == "games":
			games_received.emit({})
		elif not _reconnecting:
			connection_failed.emit("CAN'T REACH THE GAME SERVER")  # i18n
		return
	multiplayer.multiplayer_peer = _peer


func _on_connected() -> void:
	if _pending_hello.is_empty():
		return
	var h := _pending_hello
	_pending_hello = []
	if str(h[0]) == "board":
		_sv_board.rpc_id(1, str(h[2]))
	elif str(h[0]) == "games":
		_za_games.rpc_id(1)
	else:
		_xs_caps.rpc_id(1, CAPS)
		_ze_run.rpc_id(1, _run, _reconnecting)
		_sv_hello.rpc_id(1, str(h[0]), str(h[1]), str(h[2]), str(h[3]))


func _drop_peer() -> void:
	if _peer:
		_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = null


# --- Server side ---------------------------------------------------------------------

func start_server(port: int, bind_address: String = "127.0.0.1") -> int:
	is_server = true
	server = MatchServer.new(self)
	_peer = WebSocketMultiplayerPeer.new()
	# What one phone may have waiting at the server: its messages are a few dozen bytes
	# (the biggest, a hello or match settings, well under 1 KiB), so 16 KiB and 256 messages
	# are plenty, and a connection cannot pile up 64 KiB x 2048 of junk in memory.
	_peer.inbound_buffer_size = 16 * 1024
	_peer.max_queued_packets = 256
	var err := _peer.create_server(port, bind_address)
	if err != OK:
		return err
	# Phones only ever talk to the server. Godot's default relays a phone's packets to the
	# other phones (and tells each phone who else is connected), which would let one
	# connection flood every other one past ServerGuard: off.
	var sm := multiplayer as SceneMultiplayer
	sm.server_relay = false
	multiplayer.multiplayer_peer = _peer
	# The game never sends raw bytes; a connection that does is not one of our phones.
	sm.peer_packet.connect(func(id: int, _packet: PackedByteArray) -> void:
		kick(id, "raw packets"))
	multiplayer.peer_connected.connect(func(id: int) -> void:
		if not server.guard.on_connect(id):
			kick(id, "server full"))
	multiplayer.peer_disconnected.connect(func(id: int) -> void:
		server.guard.on_disconnect(id)
		server.on_peer_left(id))
	return OK


## Server: hangs up on a connection (ServerGuard decided it is a nuisance, or the server is full).
func kick(peer: int, reason: String) -> void:
	if server:
		server.log_line("dropped connection %d: %s" % [peer, reason])
		server.guard.kicked.erase(peer)
	if _peer and _peer.get_peer(peer) != null:
		_peer.disconnect_peer(peer)


## Server: every message from a phone passes here first; a flooding one is dropped.
func _ok() -> bool:
	if not is_server or server == null:
		return false
	var id := multiplayer.get_remote_sender_id()
	if server.guard.allow(id):
		return true
	kick(id, str(server.guard.kicked.get(id, "flooding")))
	return false


func _process(delta: float) -> void:
	if is_server:
		if server:
			server.tick(delta)
		return
	var now := Time.get_ticks_msec()
	# A long gap between frames means the app was frozen in the background.
	if _last_frame_ms != 0 and now - _last_frame_ms > 2500:
		_on_app_resumed()
	_last_frame_ms = now
	if not in_room:
		return
	if _reconnecting:
		if now - _reconnect_since_ms > GIVE_UP_MS:
			_give_up("COULDN'T GET BACK INTO THE GAME")  # i18n
			return
		_retry_in -= delta
		if _peer != null and _retry_in < -10.0:
			_drop_peer() # a connect (or a hello) that hangs: start over
		if _peer == null and _retry_in <= 0.0:
			_attempt += 1
			_retry_delay = minf(_retry_delay * 2.0, RETRY_MAX_S)
			_retry_in = _retry_delay
			reconnecting.emit(_attempt)
			_connect_then(["join", _player_name, _device_id, room_code])
		return
	if _online():
		var late := (_answer_by_ms != 0 and now > _answer_by_ms) or (_last_rx_ms != 0 and now - _last_rx_ms > STALE_MS)
		if late:
			_begin_reconnect()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_on_app_resumed()


## Back in the app: the link may have died while we were frozen. Ask the server where things
## stand (a rejoin of the same room keeps our place); if it does not answer soon, reconnect.
func _on_app_resumed() -> void:
	if is_server or not in_room:
		return
	_last_frame_ms = Time.get_ticks_msec()
	if _reconnecting:
		_retry_in = 0.0 # try again right away
		return
	if _online():
		if _answer_by_ms != 0:
			return # resume, focus and the frame gap all fire together: one resync is enough
		_last_rx_ms = Time.get_ticks_msec()
		_answer_by_ms = _last_rx_ms + RESUME_ANSWER_MS
		_ze_run.rpc_id(1, _run, true)
		_sv_hello.rpc_id(1, "join", _player_name, _device_id, room_code)
	else:
		_begin_reconnect()


func _begin_reconnect() -> void:
	if _reconnecting or room_code == "":
		return
	_drop_peer()
	_reconnecting = true
	_reconnect_since_ms = Time.get_ticks_msec()
	_retry_in = 0.0
	_retry_delay = 0.5
	_attempt = 0
	_answer_by_ms = 0


func _stop_reconnect() -> void:
	_reconnecting = false
	_answer_by_ms = 0
	_attempt = 0


func _give_up(text: String) -> void:
	_stop_reconnect()
	in_room = false
	room_code = ""
	my_slot = -1
	_drop_peer()
	rejoin_failed.emit(text)


func _touch() -> void:
	_last_rx_ms = Time.get_ticks_msec()
	_answer_by_ms = 0


# --- RPCs: phone -> server -----------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _sv_hello(action: String, player_name: String, device_id: String, code: String) -> void:
	if _ok():
		server.on_hello(multiplayer.get_remote_sender_id(), action, player_name, device_id, code)


@rpc("any_peer", "call_remote", "reliable")
func _sv_board(device_id: String) -> void:
	if _ok():
		server.on_board(multiplayer.get_remote_sender_id(), device_id.left(64))


@rpc("any_peer", "call_remote", "reliable")
func _sv_leave() -> void:
	if _ok():
		server.on_leave(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func _sv_start(duration_s: int, ai_count: int, ai_skill: int) -> void:
	if _ok():
		server.on_start(multiplayer.get_remote_sender_id(), duration_s, ai_count, ai_skill)


@rpc("any_peer", "call_remote", "reliable")
func _sv_settings(duration_s: int, ai_count: int, ai_skill: int) -> void:
	if _ok():
		server.on_settings(multiplayer.get_remote_sender_id(), duration_s, ai_count, ai_skill)


@rpc("any_peer", "call_remote", "reliable")
func _sv_claim(planet_id: int) -> void:
	if _ok():
		server.on_claim(multiplayer.get_remote_sender_id(), planet_id)


@rpc("any_peer", "call_remote", "reliable")
func _sv_beacon(cluster_id: int) -> void:
	if _ok():
		server.on_beacon(multiplayer.get_remote_sender_id(), cluster_id)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _sv_pos(x: float, y: float, vx: float, vy: float) -> void:
	if _ok():
		server.on_pos(multiplayer.get_remote_sender_id(), x, y, vx, vy)


## Named to sort after the other _sv_ calls: Godot numbers RPCs by name, so adding it here
## keeps the older phones' numbering. Godot logs an "rpc node checksum" error for those
## phones, but their calls still line up; they never send this and keep the default look.
@rpc("any_peer", "call_remote", "reliable")
func _sv_wear(ship: String, color: int) -> void:
	if _ok():
		server.on_wear(multiplayer.get_remote_sender_id(), ship.left(24), color)


# --- RPCs: server -> phone -----------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _cl_message(text: String) -> void:
	_touch()
	if _reconnecting:
		_give_up(text) # the room is gone (or full): no point trying again
		return
	server_message.emit(text)


@rpc("authority", "call_remote", "reliable")
func _cl_joined(code: String, slot: int) -> void:
	_touch()
	room_code = code
	my_slot = slot
	in_room = true
	var was_reconnecting := _reconnecting
	_stop_reconnect()
	_sv_wear.rpc_id(1, _ship, _color)
	_xs_caps.rpc_id(1, CAPS)
	room_joined.emit(code, slot)
	if was_reconnecting:
		reconnected.emit()


@rpc("authority", "call_remote", "reliable")
func _cl_lobby(players: Array, host_slot: int, settings: Dictionary) -> void:
	_touch()
	lobby_updated.emit(players, host_slot, settings)


@rpc("authority", "call_remote", "reliable")
func _cl_start(info: Dictionary) -> void:
	_touch()
	match_started.emit(info)


@rpc("authority", "call_remote", "reliable")
func _cl_planet(planet_id: int, owner: int) -> void:
	_touch()
	planet_owner_changed.emit(planet_id, owner)


@rpc("authority", "call_remote", "reliable")
func _cl_beacon(cluster_id: int, owner: int) -> void:
	_touch()
	beacon_owner_changed.emit(cluster_id, owner)


@rpc("authority", "call_remote", "unreliable_ordered")
func _cl_ghosts(data: PackedFloat32Array) -> void:
	_touch()
	ghosts_updated.emit(data)


@rpc("authority", "call_remote", "reliable")
func _cl_over(ranking: Array) -> void:
	_touch()
	match_over.emit(ranking)


@rpc("authority", "call_remote", "unreliable_ordered")
func _cl_tick(remaining_ms: int, away: PackedInt32Array) -> void:
	_touch()
	clock_tick.emit(remaining_ms, away)


@rpc("authority", "call_remote", "reliable")
func _cl_board(rows: Array) -> void:
	_touch()
	board_received.emit(rows)
	_hang_up_after("board")


## Only connected to fetch something: done, unless the player has pressed something since.
func _hang_up_after(errand: String) -> void:
	(func() -> void:
		if _errand == errand and not in_room and _pending_hello.is_empty():
			_drop_peer()).call_deferred()


# Trap planets. Godot numbers RPCs by sorted name, so these are named to sort after every
# older one: a phone without them still plays (it logs an RPC checksum error and never
# hears about traps), the same trick as _sv_wear.
@rpc("any_peer", "call_remote", "reliable")
func _tr_loop(planet_id: int) -> void:
	if _ok():
		server.on_trap_loop(multiplayer.get_remote_sender_id(), planet_id)


@rpc("authority", "call_remote", "reliable")
func _tr_state(planet_id: int, charge: int, by: int) -> void:
	_touch()
	trap_state_changed.emit(planet_id, charge, by)


# Match settings as a dictionary (goal, universe size, pilots, late joiners). Named _xs_ to
# sort after the trap RPCs, so phones without them still play (the old _sv_start and
# _sv_settings stay for them).
@rpc("any_peer", "call_remote", "reliable")
func _xs_settings(settings: Dictionary) -> void:
	if _ok():
		server.on_settings_v2(multiplayer.get_remote_sender_id(), settings)


@rpc("any_peer", "call_remote", "reliable")
func _xs_start(settings: Dictionary) -> void:
	if _ok():
		server.on_start_v2(multiplayer.get_remote_sender_id(), settings)


@rpc("any_peer", "call_remote", "reliable")
func _xs_caps(level: int) -> void:
	if _ok():
		server.on_caps(multiplayer.get_remote_sender_id(), level)


@rpc("authority", "call_remote", "reliable")
func _xu_defended(planet_id: int, by: int) -> void:
	_touch()
	planet_defended.emit(planet_id, by)


@rpc("any_peer", "call_remote", "reliable")
func _xv_well(x: float, y: float, loop_r: float, life: float, radius_mult: float) -> void:
	if _ok():
		server.on_well(multiplayer.get_remote_sender_id(), x, y, loop_r, life, radius_mult)


@rpc("authority", "call_remote", "reliable")
func _xw_well(slot: int, x: float, y: float, loop_r: float, life: float, radius_mult: float) -> void:
	_touch()
	rival_well.emit(slot, Vector3(x, y, 0.0), loop_r, life, radius_mult)


@rpc("authority", "call_remote", "reliable")
func _xx_guarded(planet_id: int, by: int) -> void:
	_touch()
	planet_guarded.emit(planet_id, by)


# Relics and powers (MatchPowers), named _y to sort after all the others.
@rpc("any_peer", "call_remote", "reliable")
func _ya_relic(what: int, id: int) -> void:
	if _ok():
		server.on_relic(multiplayer.get_remote_sender_id(), what, id)


@rpc("any_peer", "call_remote", "reliable")
func _yb_power(kind: int, at: int) -> void:
	if _ok():
		server.on_power(multiplayer.get_remote_sender_id(), kind, at)


@rpc("authority", "call_remote", "reliable")
func _yc_relic(id: int, x: float, y: float, state: int) -> void:
	_touch()
	relic_changed.emit(id, Vector3(x, y, 0.0), state)


@rpc("authority", "call_remote", "reliable")
func _yd_purse(purse: Dictionary) -> void:
	_touch()
	purse_changed.emit(purse)


@rpc("authority", "call_remote", "reliable")
func _ye_power(info: Dictionary) -> void:
	_touch()
	power_used.emit(info)


# Open games, and removing a player: named _z to sort after all the others.
@rpc("any_peer", "call_remote", "reliable")
func _za_games() -> void:
	if _ok():
		server.on_games(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func _zb_games(info: Dictionary) -> void:
	_touch()
	games_received.emit(info)
	_hang_up_after("games")


@rpc("any_peer", "call_remote", "reliable")
func _zc_open(on: bool) -> void:
	if _ok():
		server.on_open(multiplayer.get_remote_sender_id(), on)


@rpc("any_peer", "call_remote", "reliable")
func _zd_remove(slot: int) -> void:
	if _ok():
		server.on_remove(multiplayer.get_remote_sender_id(), slot)


# One seat for two tabs of the same browser.
@rpc("any_peer", "call_remote", "reliable")
func _ze_run(run: int, back: bool) -> void:
	if _ok():
		server.on_run(multiplayer.get_remote_sender_id(), run, back)


## The same player joined this game in another tab, which has the ship now.
@rpc("authority", "call_remote", "reliable")
func _zf_elsewhere() -> void:
	if in_room:
		_give_up("YOU ARE PLAYING IN ANOTHER TAB")  # i18n
