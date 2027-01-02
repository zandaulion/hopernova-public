class_name ServerGuard
extends RefCounted

## Keeps scripts and floods from wearing the match server down. Players never log in, and
## every connection arrives through the tunnel from the same local address, so the server
## cannot tell people apart by address: the limits here are per connection and server-wide.
## (Per-address limits belong in front of the server, at Cloudflare.)
##
## - at most MAX_PEERS connections; a connection that is not in a game after IDLE_MS is dropped
##   (a phone that only fetched the leaderboard hangs up by itself well before that)
## - every message spends a token from its connection's bucket; a connection that runs dry
##   is flooding, and is dropped
## - new games: a server-wide rate, and a few per connection
## - wrong invite codes: a few per connection, then it is dropped; too many server-wide and
##   the answer says to wait (4900 codes are quick to try otherwise)
## - the leaderboard, and the list of open games: a few questions per connection, then one a second
## - at most MAX_PLAYING matches at once (AI pilots cost the server time)

const MAX_PEERS := 300
const IDLE_MS := 30 * 1000
const MSG_BURST := 80.0          # messages a connection may send at once
const MSG_PER_S := 30.0          # and keep sending per second (positions are ~8/s)
const HOSTS_PER_PEER := 6
const HOST_BURST := 20.0         # new games the whole server takes at once
const HOST_PER_S := 0.5          # and then per second (30 a minute)
const BAD_CODES_PER_PEER := 8
const BAD_CODE_BURST := 60.0     # wrong codes server-wide before joins by unknown code pause
const BAD_CODE_PER_S := 1.0
const MAX_PLAYING := 60
const BOARD_BURST := 5.0         # questions for the leaderboard (or the open games) a connection may ask at once
const BOARD_PER_S := 1.0         # and then per second; more get no answer

## peer -> {tokens, last_ms, since_ms, in_room, hosts, bad_codes}
var _peers: Dictionary = {}
var _host_tokens := HOST_BURST
var _host_ms := 0
var _bad_tokens := BAD_CODE_BURST
var _bad_ms := 0
## Why each dropped connection was dropped, for the log (peer -> reason), filled by tick/allow.
var kicked: Dictionary = {}


func _now() -> int:
	return Time.get_ticks_msec()


## A new connection. False: the server is full, hang up on it.
func on_connect(peer: int) -> bool:
	if _peers.size() >= MAX_PEERS:
		return false
	_peers[peer] = {"tokens": MSG_BURST, "last_ms": _now(), "since_ms": _now(), "in_room": false, "hosts": 0, "bad_codes": 0,
		"board_tokens": BOARD_BURST, "board_ms": _now(), "games_tokens": BOARD_BURST, "games_ms": _now()}
	return true


## Registers a connection it has not seen (tests call the server without connecting).
func ensure(peer: int) -> void:
	if not _peers.has(peer):
		on_connect(peer)


func on_disconnect(peer: int) -> void:
	_peers.erase(peer)


func peer_count() -> int:
	return _peers.size()


## Every message from a connection. False: it is flooding (it gets dropped).
func allow(peer: int) -> bool:
	var p: Dictionary = _peers.get(peer, {})
	if p.is_empty():
		return false
	var now := _now()
	p["tokens"] = minf(MSG_BURST, float(p["tokens"]) + float(now - int(p["last_ms"])) * 0.001 * MSG_PER_S)
	p["last_ms"] = now
	if float(p["tokens"]) < 1.0:
		kicked[peer] = "flooding"
		return false
	p["tokens"] = float(p["tokens"]) - 1.0
	return true


## The connection is in a game now (true) or left it (false).
func set_in_room(peer: int, on: bool) -> void:
	if _peers.has(peer):
		_peers[peer]["in_room"] = on
		_peers[peer]["since_ms"] = _now()


## May this connection open a new game?
func can_host(peer: int) -> bool:
	var p: Dictionary = _peers.get(peer, {})
	if p.is_empty() or int(p["hosts"]) >= HOSTS_PER_PEER:
		return false
	var now := _now()
	_host_tokens = minf(HOST_BURST, _host_tokens + float(now - _host_ms) * 0.001 * HOST_PER_S)
	_host_ms = now
	if _host_tokens < 1.0:
		return false
	_host_tokens -= 1.0
	p["hosts"] = int(p["hosts"]) + 1
	return true


## May this connection have the leaderboard (again)?
func can_ask_board(peer: int) -> bool:
	return _may_ask(peer, "board")


## May this connection have the list of open games (again)?
func can_ask_games(peer: int) -> bool:
	return _may_ask(peer, "games")


func _may_ask(peer: int, what: String) -> bool:
	var p: Dictionary = _peers.get(peer, {})
	if p.is_empty():
		return false
	var now := _now()
	var tokens := minf(BOARD_BURST, float(p[what + "_tokens"]) + float(now - int(p[what + "_ms"])) * 0.001 * BOARD_PER_S)
	p[what + "_ms"] = now
	p[what + "_tokens"] = tokens - 1.0 if tokens >= 1.0 else tokens
	return tokens >= 1.0


## Are joins by an unknown code paused (too many wrong codes server-wide)?
func codes_paused() -> bool:
	var now := _now()
	_bad_tokens = minf(BAD_CODE_BURST, _bad_tokens + float(now - _bad_ms) * 0.001 * BAD_CODE_PER_S)
	_bad_ms = now
	return _bad_tokens < 1.0


## A join with a code that is no game. False: this connection has tried too many; drop it.
func bad_code(peer: int) -> bool:
	_bad_tokens = maxf(0.0, _bad_tokens - 1.0)
	var p: Dictionary = _peers.get(peer, {})
	if p.is_empty():
		return false
	p["bad_codes"] = int(p["bad_codes"]) + 1
	if int(p["bad_codes"]) >= BAD_CODES_PER_PEER:
		kicked[peer] = "too many wrong codes"
		return false
	return true


## Connections that have hung about outside any game too long.
func idle_peers() -> Array:
	var out: Array = []
	var now := _now()
	for peer in _peers.keys():
		var p: Dictionary = _peers[peer]
		if not bool(p["in_room"]) and now - int(p["since_ms"]) > IDLE_MS:
			kicked[peer] = "idle"
			out.append(peer)
	return out
