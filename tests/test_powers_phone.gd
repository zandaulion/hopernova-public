extends "res://tests/test_case.gd"

# A phone in a match with powers, against a real MatchServer: shared relics, banking, paying
# for powers, the planets that follow, and back to a solo game where relics are its own.

class FakeNet extends Node:
	var phone: Node # the real Net, whose signals the game listens to
	var start: Dictionary
	@warning_ignore("native_method_override")
	func rpc_id(peer: int, method: StringName, ...a: Array) -> Error:
		if peer != 1001:
			return OK
		match str(method):
			"_cl_start": start = a[0]
			"_cl_planet": phone.planet_owner_changed.emit(a[0], a[1])
			"_cl_beacon": phone.beacon_owner_changed.emit(a[0], a[1])
			"_yc_relic": phone.relic_changed.emit(a[0], Vector3(a[1], a[2], 0), a[3])
			"_yd_purse": phone.purse_changed.emit(a[0])
			"_ye_power": phone.power_used.emit(a[0])
		return OK

class Wire extends "res://scripts/net/net.gd":
	var sv: MatchServer
	func _ready() -> void: pass
	func _process(_d: float) -> void: pass
	func send_relic(what: int, id: int, pos: Vector3, _vel: Vector3) -> void:
		sv.on_pos(1001, pos.x, pos.y, 0, 0)
		sv.on_relic(1001, what, id)
	func send_power(kind: int, pos: Vector3, _vel: Vector3, at: int = -1) -> void:
		sv.on_pos(1001, pos.x, pos.y, 0, 0)
		sv.on_power(1001, kind, at)
	func report_position(_d: float, _p: Vector3, _v: Vector3) -> void: pass

const LANGS := ["en", "de", "fr", "es", "pt", "ro", "uk", "ja", "ko", "zh", "ar", "hi"]

var frame := 0
var gm
var net: FakeNet
var sv: MatchServer
var room: MatchServer.Room
var rid := 0
var before := 0

func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())

func _mine() -> int:
	return gm._universe.planets.filter(func(p): return int(p["owner"]) == Factions.me).size()

func _stand_at(p: Vector3) -> void:
	gm._astronaut.warp_rescue_to(p)
	sv.on_pos(1001, p.x, p.y, 0, 0)

func _process(_d: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null:
		return false
	gm = main.get_node("GameManager")
	if gm.state == 1:
		gm._breach_grace = 99.0
	match frame:
		10:
			net = FakeNet.new()
			net.phone = root.get_node("Net")
			root.add_child(net)
			sv = MatchServer.new(net)
			sv.on_caps(1001, 4)
			sv.on_hello(1001, "host", "HOST", "dev-1001", "")
			sv.on_settings_v2(1001, {"size": UniverseManager.SIZE_MICRO, "pilots": 10, "late_join": true})
			sv.on_start_v2(1001, {})
			room = sv._rooms.values()[0]
			var wire := Wire.new()
			wire.sv = sv
			root.add_child(wire)
			gm._net = wire
			gm._on_match_started(net.start)
		14:
			var u: UniverseManager = gm._universe
			check(gm._powers and u.relics.size() == room.powers.relics.size(), "the phone has the match's %d relics" % u.relics.size())
			check(u.relics.all(func(r): return (r["pos"] as Vector3).distance_to(room.powers.relics[int(r["id"])]["pos"]) < 0.01), "each where the server has it")
			_stand_at(room.powers.relics[0]["pos"])
			u._on_relic_collected_internal(0, gm._astronaut.global_position)
			check(gm._progression.carried_relics == [0] and int(room.powers.relics[0]["state"]) == 0, "first there: the relic is on board")
			room.powers.relics[1]["state"] = 1 # a rival has it, the word is still on its way
			_stand_at(room.powers.relics[1]["pos"])
			u._on_relic_collected_internal(1, gm._astronaut.global_position)
			check(gm._progression.carried_relics == [0], "second there: it isn't")
			gm._tell_relics(MatchPowers.DROP)
			check(gm._progression.carried_relics.is_empty() and not u.relics[0]["collected"], "after a broken ship the relic is back where it was")
			room.powers.relics[1]["state"] = MatchPowers.FREE
			room.powers._show_relic(1)
			check(not u.relics[1]["collected"], "a relic a rival lost can be picked up again")
		16:
			var u: UniverseManager = gm._universe
			_stand_at(room.powers.relics[0]["pos"])
			u._on_relic_collected_internal(0, gm._astronaut.global_position)
			var c: Dictionary = room.gen.clusters[0]
			room.beacon_owner[0] = 0
			room.powers.captured(0) # as the phone, the server adds one for the cluster
			net.phone.beacon_owner_changed.emit(0, 0)
			_stand_at((c["beacon_pos"] as Vector3) + Vector3(0, 3, 0))
			gm._bank_relics()
			check(gm._progression.relics >= 2 and int(room.powers.purse(0)["banked"]) == gm._progression.relics, "banked: the same count on the phone and the server (%d)" % gm._progression.relics)
			check(gm._purse_wait == 0, "every answer came")
			gm._hud._on_relic_counter()
			check(gm._hud.power_panel.visible and not gm._hud._upgrade_overlay.visible, "the counter opens the powers")
		18:
			room.powers.purse(0)["banked"] = 1
			room.powers._tell_purse(0)
		20:
			var panel: PowerPanel = gm._hud.power_panel
			var screen := root.get_visible_rect()
			check(panel._cards.all(func(c): return screen.encloses(c.get_global_rect()) and c.get_global_rect().position.x > screen.size.x * 0.3), "the buttons are on the screen, at the right")
			check(panel.can_use(0) and not panel.can_use(MatchPowers.NOVA), "1 relic pays a wave, not a nova")
			check("1/3" in panel._costs[MatchPowers.NOVA].text, "its button says 1/3 (%s)" % panel._costs[MatchPowers.NOVA].text)
			panel._cards[MatchPowers.NOVA].pressed.emit()
			check(panel.visible and panel._carried_line.visible and panel._carried_line.text == I18n.t("FIND RELICS AND TAKE THEM TO A BEACON"), "a tap on it says what to do")
			before = _mine()
			panel._cards[0].pressed.emit()
			check(_mine() == before + 4, "the wave took 4 planets (%d)" % (_mine() - before))
			check(gm._progression.relics == 0 and not panel.visible, "it is paid, and the buttons are gone")
			check(gm._power_show._stars.size() == 4, "a star flies to each")
			gm._use_power(0)
			check(gm._hud._callout_label.text == I18n.t("FIND RELICS AND TAKE THEM TO A BEACON"), "with nothing left it says where relics go")
		60:
			check(gm._power_planets.is_empty() and gm._power_show._stars.is_empty(), "the wave is over")
			room.powers.purse(0)["banked"] = 5
			room.powers.purse(0)["ready_ms"] = 0
			room.powers._tell_purse(0)
			check(gm._progression.relics == 5, "the server's count is the one that shows")
			gm._on_upgrade_requested(ProgressionManager.UPGRADE_INFO.keys()[0])
			check(gm._progression.relics == 4 and int(room.powers.purse(0)["banked"]) == 4, "an upgrade is paid on both sides")
			before = _mine()
			gm._use_power(MatchPowers.NOVA)
			check(gm._power_show._novas.size() == 1 and _mine() == before, "a nova warns first")
		64:
			room.powers.step(GameClock.msec() + 3100)
			check(_mine() > before + 4 and gm._power_show._novas.is_empty(), "then it goes off: %d planets" % (_mine() - before))
			var info := sv._start_info(room, 0)
			gm._on_match_started(info)
			check(gm._progression.relics == room.powers.purse(0)["banked"] and gm._progression.get_upgrade_level(ProgressionManager.UPGRADE_INFO.keys()[0]) == 1, "after a dropped link: same relics, same upgrades")
		66:
			room.powers.purse(0)["banked"] = 4
			room.powers.purse(0)["ready_ms"] = 0
			room.powers._tell_purse(0)
			gm._use_power(MatchPowers.GUARD)
			check(gm._power_show._guards.has(0) and gm._progression.relics == 2, "a wide guard is on, and paid")
		80:
			var hud = gm._hud
			var edge: float = root.get_visible_rect().size.x - hud.match_hud.score_list_width()
			check(edge > 600.0 and edge < root.get_visible_rect().size.x - 100.0, "the score list begins at %.0f" % edge)
			hud.show_callout("CONQUEST: 9  •  STAY IN THE CLUSTER, WHICH IS A LONG TEXT", Color.WHITE)
			hud.show_banner("THROWN OUT!", "WACKY ORBIT CLEARED THE CLUSTER OF EVERYONE", Color.WHITE)
			var half := root.get_visible_rect().size.x * 0.5
			check(half * 2.0 + hud._callout_label.offset_right <= edge and half + hud._banner.offset_right <= edge, "long messages end before it")
			hud.show_callout("SHORT", Color.WHITE)
			check(hud._callout_label.offset_right == -40.0, "short ones stay in the middle")
		90:
			check(gm._power_show._guards[0]["halos"].size() >= 4, "%d of our planets wear a shield" % gm._power_show._guards[0]["halos"].size())
			room.powers.purse(0)["ready_ms"] = 0
			gm._use_power(MatchPowers.JUMP)
			check(gm._hud._minimap.is_expanded and gm._hud._minimap.picking and gm._progression.relics == 2, "a jump asks where to first")
			gm._hud._set_map_expanded(false)
			check(not gm._hud._minimap.picking, "closing the map calls it off")
			gm._use_power(MatchPowers.JUMP)
			var to: int = 1 - gm._universe.current_cluster_id
			net.phone.beacon_owner_changed.emit(gm._universe.current_cluster_id, 1) # no free warp from here
			gm._hud._minimap.cluster_picked.emit(to)
			check(gm._universe.current_cluster_id == to and gm._progression.relics == 0 and not gm._hud._minimap.is_expanded, "a tap on the other cluster and the ship is there")
		108:
			check(gm._astronaut.active_planet != null, "on a planet at its edge")
			# A rival clears out the cluster we are in.
			var cid: int = gm._universe.current_cluster_id
			var c: Dictionary = gm._universe.clusters[cid]
			net.phone.power_used.emit({"kind": MatchPowers.CLEAR, "slot": 1, "x": c["center"].x, "y": c["center"].y, "planets": PackedInt32Array(), "cid": cid, "ms": 15000})
			check(gm._is_shut(cid) and gm._power_show._rims.size() == 1, "a rival shuts the cluster")
		170:
			var cid: int = gm._closed.keys()[0]
			var c: Dictionary = gm._universe.clusters[cid]
			var d := UniverseManager.wrapped_dist(gm._astronaut.position, c["center"])
			check(d >= c["reach"], "a second later our ship is outside (%.0f m, edge %.0f)" % [d, c["reach"]])
			gm._astronaut.velocity = UniverseManager.shortest_delta(gm._astronaut.position, c["center"]).normalized() * 20.0
		240:
			var cid: int = gm._closed.keys()[0]
			var c: Dictionary = gm._universe.clusters[cid]
			check(UniverseManager.wrapped_dist(gm._astronaut.position, c["center"]) >= c["reach"] - 1.0, "and can't fly back in")
			GameClock.skip(16000)
		242:
			check(gm._closed.is_empty(), "until it opens")
			var cid: int = gm._universe.current_cluster_id
			net.phone.power_used.emit({"kind": MatchPowers.CONQUEST, "slot": 1, "x": 0.0, "y": 0.0, "planets": PackedInt32Array(), "cid": cid, "ms": 10000})
			check(gm._conquests.has(cid) and gm._hud._minimap.alerts.has(cid), "a rival's conquest shows on the map")
			net.phone.power_used.emit({"kind": MatchPowers.CONQUEST, "slot": 1, "cid": cid, "stopped": 0})
			check(gm._conquests.is_empty() and gm._hud._minimap.alerts.is_empty(), "until it is stopped")
		250:
			gm._restore_solo()
			check(not gm._powers and not gm._hud._powers_on, "solo: relics are its own again")
			gm._hud._on_relic_counter()
			check(gm._hud._upgrade_overlay.visible, "and the counter opens the upgrades")
			gm._hud.close_overlays()
			gm._hud.power_panel.open()
	# Every language in turn, two frames each to settle.
	var turn := frame - 252
	if turn >= 0 and turn % 3 == 0:
		if turn / 3 == LANGS.size():
			I18n.set_language("en")
			done()
		else:
			I18n.set_language(LANGS[turn / 3])
	elif turn > 0 and turn % 3 == 2:
		for c in gm._hud.power_panel._cards:
			var need: float = (c.get_child(0) as Control).get_combined_minimum_size().y
			check(need <= c.size.y - 4.0, "%s: the texts fit the button (%.0f of %.0f)" % [LANGS[turn / 3], need, c.size.y])
	return false
