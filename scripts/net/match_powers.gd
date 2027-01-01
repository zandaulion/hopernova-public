class_name MatchPowers
extends RefCounted

## Relics and powers in a match (host setting POWERS). The server holds one of these per
## running match: where every relic is, what each pilot carries and has banked, and the powers
## they pay for with banked relics. Here a relic is shared: the first ship to touch it has it,
## and two minutes after it is banked it grows back somewhere else in the same cluster.
## Phones show what the server says; LIST is also what their power buttons are made of.
## Prices, sizes and times are in MatchTuning, so the server can change them.

const WAVE := 0
const GUARD := 1
const JUMP := 2
const NOVA := 3
const CLEAR := 4
const CONQUEST := 5
const LIST: Array[Dictionary] = [
	{"title": "COLOUR WAVE", "desc": "The %d nearest free planets become yours", "with": ["wave_planets"], "cost": "wave_cost"}, # i18n
	{"title": "WIDE GUARD", "desc": "For %d seconds you defend all your planets around you", "with": ["guard_s"], "cost": "guard_cost"}, # i18n
	{"title": "MAP JUMP", "desc": "Tap any cluster on the map and land at its edge", "with": [], "cost": "jump_cost"}, # i18n
	{"title": "NOVA", "desc": "After %d seconds the %d nearest planets become yours, even rivals'", "with": ["nova_s", "nova_planets"], "cost": "nova_cost"}, # i18n
	{"title": "CLEAR OUT", "desc": "Throws all rivals out of the cluster and keeps them out for %d seconds", "with": ["clear_s"], "cost": "clear_cost"}, # i18n
	{"title": "CONQUEST", "desc": "In %d seconds the whole cluster is yours, unless a rival touches its beacon. Once a match", "with": ["conquest_s"], "cost": "conquest_cost"}, # i18n
]
const GRAB_REACH := 26.0    # a magnet planet pulls a relic in from 12 m; the rest is lag
const BANK_REACH := 40.0
## Why a power did not fire.
const NO_RELICS := "relics"
const NO_REST := "rest"
const NO_PLANETS := "planets"
const NO_CLUSTER := "cluster" # the pilot is in none
const NO_ENTRY := "closed"
const NO_MORE := "used"
const NO_PLACE := "place" # a jump to where the pilot is already, or to nowhere
## Phone -> server about relics.
const GRAB := 0
const BANK := 1
const DROP := 2
const BUY := 3
## Where a relic is, when no pilot (slot 0..) has it.
const FREE := -1
const GONE := -2

var relics: Array[Dictionary] = [] # {cid, pos, state, back_ms}
var purses: Dictionary = {} # slot -> {banked, carried: Array[int], levels: {}, ready_ms}
var novas: Array[Dictionary] = [] # {slot, planets, at_ms, x, y}
var guards: Dictionary = {} # slot -> until (ms)
var closed: Dictionary = {} # cluster -> {slot: who may stay, until}
var conquests: Array[Dictionary] = [] # {slot, cid, at_ms}
var _sv: MatchServer
var _room: MatchServer.Room
var _rules: MatchTuning
var _rng := RandomNumberGenerator.new()


func _init(sv: MatchServer, room: MatchServer.Room) -> void:
	_sv = sv
	_room = room
	_rules = room.tuning
	_rng.seed = room.seed_val
	for r in room.gen.relics:
		relics.append({"cid": int(r["cluster_id"]), "pos": r["pos"], "state": FREE, "back_ms": 0})
	var want := ceili(_rules.num("relics_per_pilot") * room.players.size())
	while relics.size() < want:
		var cid := relics.size() % room.gen.clusters.size()
		relics.append({"cid": cid, "pos": _free_spot(cid), "state": FREE, "back_ms": 0})


static func cost_of(kind: int, rules: MatchTuning) -> int:
	return rules.count(LIST[kind]["cost"])


## What it does, in the player's language and with this match's numbers.
static func text_of(kind: int, rules: MatchTuning) -> String:
	if kind == CONQUEST and not rules.yes("conquest_once"):
		return I18n.t("In %d seconds the whole cluster is yours, unless a rival touches its beacon") % rules.count("conquest_s")
	var with: Array = (LIST[kind]["with"] as Array).map(func(key: String) -> int: return rules.count(key))
	return I18n.t(LIST[kind]["desc"]) % with if not with.is_empty() else I18n.t(LIST[kind]["desc"])


func purse(slot: int) -> Dictionary:
	if not purses.has(slot):
		var none: Array[int] = []
		purses[slot] = {"banked": 0, "carried": none, "levels": {}, "ready_ms": 0, "used": false}
	return purses[slot]


## For a phone that starts or comes back: every relic as x, y, state, cluster, and its own purse.
func picture(slot: int) -> Dictionary:
	var at := PackedFloat32Array()
	for r in relics:
		var p: Vector3 = r["pos"]
		at.append_array([p.x, p.y, float(r["state"]), float(r["cid"])])
	var on := {}
	for s in guards:
		on[s] = maxi(0, int(guards[s]) - GameClock.msec())
	var shut: Array = []
	for cid in closed:
		shut.append([cid, closed[cid]["slot"], maxi(0, int(closed[cid]["until"]) - GameClock.msec())])
	var taking: Array = []
	for q in conquests:
		taking.append([q["cid"], q["slot"], maxi(0, int(q["at_ms"]) - GameClock.msec())])
	return {"relics": at, "purse": _purse_info(slot), "levels": purse(slot)["levels"], "guards": on,
		"closed": shut, "conquests": taking}


func _purse_info(slot: int) -> Dictionary:
	var p := purse(slot)
	return {"banked": p["banked"], "carried": PackedInt32Array(p["carried"]),
		"used": p["used"], "rest_ms": maxi(0, int(p["ready_ms"]) - GameClock.msec())}


## reply: the answer to this phone's BANK, DROP or BUY. Until it has it, the phone ignores the
## others: they are from before it, and it has changed its own count already.
func _tell_purse(slot: int, reply := false) -> void:
	var info := _purse_info(slot)
	info["reply"] = reply
	_tell(slot, "_yd_purse", [info])


func _tell(slot: int, method: String, args: Array) -> void:
	var peer := int(_room.players.get(slot, {}).get("peer", 0))
	if peer != 0:
		_sv._net.callv("rpc_id", [peer, method] + args)


func _tell_all(method: String, args: Array) -> void:
	_sv._broadcast(_room, func(p: int) -> void: _sv._net.callv("rpc_id", [p, method] + args))


func _show_relic(id: int) -> void:
	var p: Vector3 = relics[id]["pos"]
	_tell_all("_yc_relic", [id, p.x, p.y, int(relics[id]["state"])])


# --- Relics --------------------------------------------------------------------------

func on_relic(slot: int, what: int, id: int) -> void:
	match what:
		GRAB:
			if not grab(slot, id) and id >= 0 and id < relics.size():
				# Somebody was faster, or it is not there: this phone puts it right.
				var p: Vector3 = relics[id]["pos"]
				_tell(slot, "_yc_relic", [id, p.x, p.y, int(relics[id]["state"])])
		BANK:
			bank(slot)
			_tell_purse(slot, true)
		DROP:
			drop(slot)
			_tell_purse(slot, true)
		BUY:
			_buy(slot, id)
			_tell_purse(slot, true)


func grab(slot: int, id: int) -> bool:
	if id < 0 or id >= relics.size() or int(relics[id]["state"]) != FREE:
		return false
	if not _sv._near(_room, slot, relics[id]["pos"], GRAB_REACH) or shut_for(slot, int(relics[id]["cid"])):
		return false
	relics[id]["state"] = slot
	(purse(slot)["carried"] as Array[int]).append(id)
	_show_relic(id)
	return true


## At a beacon of its own a pilot's carried relics are safe, and can be spent.
func bank(slot: int) -> void:
	var p := purse(slot)
	var carried: Array[int] = p["carried"]
	if not carried.is_empty() and _at_own_beacon(slot):
		p["banked"] += carried.size()
		for id in carried:
			relics[id]["state"] = GONE
			relics[id]["back_ms"] = GameClock.msec() + _rules.ms("relic_back_s")
		carried.clear()


func _at_own_beacon(slot: int) -> bool:
	for c in _room.gen.clusters:
		if _room.beacon_owner[int(c["id"])] == slot and _sv._near(_room, slot, c["beacon_pos"], BANK_REACH):
			return true
	return false


## The ship broke (or its pilot left): what it carried is back where it was found.
func drop(slot: int) -> void:
	var carried: Array[int] = purse(slot)["carried"]
	var lost := carried.duplicate()
	carried.clear()
	for id in lost:
		relics[id]["state"] = FREE
		_show_relic(id)


func _buy(slot: int, which: int) -> void:
	var keys := ProgressionManager.UPGRADE_INFO.keys()
	if which >= 0 and which < keys.size():
		var p := purse(slot)
		var level := int(p["levels"].get(keys[which], 0))
		if level < ProgressionManager.MAX_LEVEL and int(p["banked"]) >= level + 1:
			p["banked"] -= level + 1
			p["levels"][keys[which]] = level + 1


## A captured cluster pays a relic, as in solo play.
func captured(slot: int) -> void:
	purse(slot)["banked"] += 1
	_tell_purse(slot)


## Somewhere over a planet of the cluster, clear of its neighbours, the beacon and other relics.
func _free_spot(cid: int) -> Vector3:
	var c: Dictionary = _room.gen.clusters[cid]
	var ids: Array = c["planet_ids"]
	var spot := c["center"] as Vector3
	for i in 40:
		var pd: Dictionary = _room.gen.planets[int(ids[_rng.randi_range(0, ids.size() - 1)])]
		var way := Vector2.from_angle(_rng.randf_range(0.0, TAU)) * (float(pd["radius"]) + 2.5)
		spot = UniverseManager.wrap_pos((pd["pos"] as Vector3) + Vector3(way.x, way.y, 0.0))
		if _is_clear(spot, c):
			break
	return spot


func _is_clear(spot: Vector3, c: Dictionary) -> bool:
	if UniverseManager.wrapped_dist(spot, c["beacon_pos"]) < 5.0:
		return false
	for pid in c["planet_ids"]:
		var pd: Dictionary = _room.gen.planets[int(pid)]
		if UniverseManager.wrapped_dist(spot, pd["pos"]) < float(pd["radius"]) + 1.6:
			return false
	for r in relics:
		if int(r["state"]) != GONE and UniverseManager.wrapped_dist(spot, r["pos"]) < 6.0:
			return false
	return true


# --- Powers --------------------------------------------------------------------------

## Pays for a power and starts it. Returns "" or why not (NO_...).
## at: the cluster of a jump.
func use(slot: int, kind: int, at: int = -1) -> String:
	var why := _why_not(slot, kind, at)
	if why != "":
		_tell(slot, "_ye_power", [{"kind": kind, "slot": slot, "no": why}])
		_tell_purse(slot)
		return why
	var here := _here(slot)
	var picked := targets(slot, kind) if kind == WAVE or kind == NOVA else PackedInt32Array()
	var p := purse(slot)
	p["banked"] -= cost_of(kind, _rules)
	p["ready_ms"] = GameClock.msec() + _rules.ms("power_rest_s")
	_tell_purse(slot)
	_sv.log_line("room %s: slot %d used power %d on %d planets" % [_room.code, slot, kind, picked.size()])
	var show := {"kind": kind, "slot": slot, "x": here.x, "y": here.y, "planets": picked}
	if kind == NOVA:
		show["ms"] = _rules.ms("nova_s")
		novas.append({"slot": slot, "planets": picked, "at_ms": GameClock.msec() + _rules.ms("nova_s"), "x": here.x, "y": here.y})
		_tell_all("_ye_power", [show])
	elif kind == GUARD:
		show["ms"] = _rules.ms("guard_s")
		guards[slot] = GameClock.msec() + _rules.ms("guard_s")
		_tell_all("_ye_power", [show])
	elif kind == CLEAR:
		var cid := cluster_at(here)
		closed[cid] = {"slot": slot, "until": GameClock.msec() + _rules.ms("clear_s")}
		show["cid"] = cid
		show["ms"] = _rules.ms("clear_s")
		_tell_all("_ye_power", [show])
		_keep_out()
	elif kind == CONQUEST:
		p["used"] = _rules.yes("conquest_once")
		_tell_purse(slot)
		show["cid"] = cluster_at(here)
		show["ms"] = _rules.ms("conquest_s")
		conquests.append({"slot": slot, "cid": show["cid"], "at_ms": GameClock.msec() + _rules.ms("conquest_s")})
		_tell_all("_ye_power", [show])
	elif kind == JUMP:
		var there := landing(at, here)
		show["cid"] = at
		show["tx"] = there.x
		show["ty"] = there.y
		_room.players[slot]["x"] = there.x
		_room.players[slot]["y"] = there.y
		_tell_all("_ye_power", [show])
	else:
		_tell_all("_ye_power", [show])
		_paint(slot, picked)
	return ""


func _why_not(slot: int, kind: int, at: int) -> String:
	if kind < 0 or kind >= LIST.size() or int(purse(slot)["banked"]) < cost_of(kind, _rules):
		return NO_RELICS
	if GameClock.msec() < int(purse(slot)["ready_ms"]):
		return NO_REST
	if kind == JUMP:
		if int(_room.players[slot]["pos_ms"]) == 0 or at < 0 or at >= _room.gen.clusters.size():
			return NO_PLACE
		_sv._use_room(_room)
		var c: Dictionary = _room.gen.clusters[at]
		if shut_for(slot, at):
			return NO_ENTRY
		return NO_PLACE if UniverseManager.wrapped_dist(_here(slot), c["center"]) < float(c["radius"]) else ""
	if kind == CLEAR or kind == CONQUEST:
		var cid := cluster_at(_here(slot)) if int(_room.players[slot]["pos_ms"]) != 0 else -1
		if cid < 0:
			return NO_CLUSTER
		if kind == CONQUEST and purse(slot)["used"]:
			return NO_MORE
		if kind == CONQUEST and conquests.any(func(q: Dictionary) -> bool: return int(q["slot"]) == slot):
			return NO_REST # one at a time
		if kind == CONQUEST and _room.beacon_owner[cid] == slot and _left_to_take(slot, cid).is_empty():
			return NO_PLANETS
		return ""
	if kind == GUARD:
		return ""
	return NO_PLANETS if targets(slot, kind).is_empty() else ""


## The cluster this place is in (with the planets at its rim), or -1.
func cluster_at(at: Vector3) -> int:
	_sv._use_room(_room)
	var best := -1
	var best_d := INF
	for c in _room.gen.clusters:
		var d := UniverseManager.wrapped_dist(at, c["center"])
		if d < best_d and d <= UniverseManager.cluster_reach(c, _room.gen.planets):
			best_d = d
			best = int(c["id"])
	return best


## A cluster somebody else cleared out: nothing in it can be taken, and ships are kept off.
func shut_for(slot: int, cid: int) -> bool:
	return closed.has(cid) and int(closed[cid]["slot"]) != slot and GameClock.msec() < int(closed[cid]["until"])


## People's phones throw their own ship out (GameManager); AI pilots are thrown from here.
func _keep_out() -> void:
	for b in _room.bots.values():
		var cid := cluster_at((b as MatchBot).pos)
		if cid >= 0 and shut_for((b as MatchBot).slot, cid):
			var c: Dictionary = _room.gen.clusters[cid]
			(b as MatchBot).throw_out(cid, c["center"], UniverseManager.cluster_reach(c, _room.gen.planets) + 4.0,
				(int(closed[cid]["until"]) - GameClock.msec()) / 1000.0)
			_sv._sync_bot(_room, b)


func _left_to_take(slot: int, cid: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for pid in _room.gen.clusters[cid]["planet_ids"]:
		if _room.planet_owner[int(pid)] != slot:
			out.append(int(pid))
	return out


## Goes on while its pilot stays in the cluster and no rival touches the beacon.
func _step_conquests(now: int) -> void:
	for q in conquests.duplicate():
		if _room.state != "playing":
			return
		var slot := int(q["slot"])
		var cid := int(q["cid"])
		var by := -1
		for s in _room.players:
			if int(s) != slot and _is_fresh(s) and _sv._near(_room, int(s), _room.gen.clusters[cid]["beacon_pos"], _rules.num("conquest_touch_m")):
				by = int(s)
		var there := _room.players.has(slot) and _is_fresh(slot) and cluster_at(_here(slot)) == cid
		if by >= 0 or not there:
			conquests.erase(q)
			purse(slot)["banked"] += mini(_rules.count("conquest_back"), cost_of(CONQUEST, _rules))
			_tell_purse(slot)
			_tell_all("_ye_power", [{"kind": CONQUEST, "slot": slot, "cid": cid, "stopped": by}])
		elif now >= int(q["at_ms"]):
			conquests.erase(q)
			_conquer(slot, cid)


func _is_fresh(slot: int) -> bool:
	var ms := int(_room.players[slot]["pos_ms"])
	return ms != 0 and GameClock.msec() - ms <= MatchServer.STALE_POS_MS


## All of it, defended or not.
func _conquer(slot: int, cid: int) -> void:
	var ids := _left_to_take(slot, cid)
	var b: Vector3 = _room.gen.clusters[cid]["beacon_pos"]
	_tell_all("_ye_power", [{"kind": CONQUEST, "slot": slot, "cid": cid, "x": b.x, "y": b.y, "planets": ids, "ms": 0}])
	_sv.log_line("room %s: slot %d finished a conquest of cluster %d" % [_room.code, slot, cid])
	for id in ids:
		_room.planet_owner[id] = slot
		_tell_all("_cl_planet", [id, slot])
	if _room.beacon_owner[cid] != slot:
		_room.beacon_owner[cid] = slot
		_tell_all("_cl_beacon", [cid, slot])
	_sv._refresh_cluster(_room, cid)


## Where a jump to a cluster ends: on the outside of its calm planet nearest to the pilot.
func landing(cid: int, from: Vector3) -> Vector3:
	var c: Dictionary = _room.gen.clusters[cid]
	var best: Dictionary = {}
	var best_d := INF
	for pid in c["planet_ids"]:
		var pd: Dictionary = _room.gen.planets[int(pid)]
		var d := UniverseManager.wrapped_dist(from, pd["pos"]) + (0.0 if int(pd["type"]) == 0 else 1000.0)
		if d < best_d:
			best_d = d
			best = pd
	var out := UniverseManager.shortest_delta(c["center"], best["pos"])
	out.z = 0.0
	out = out.normalized() if out.length() > 0.5 else Vector3.UP
	return UniverseManager.wrap_pos((best["pos"] as Vector3) + out * (float(best["radius"]) + 0.6))


## A wide guard: its pilot defends every planet of its own this close to its ship.
func guards_planet(slot: int, planet_id: int) -> bool:
	return GameClock.msec() < int(guards.get(slot, 0)) and _sv._near(_room, slot, _room.gen.planets[planet_id]["pos"], _rules.num("guard_reach_m"))


func _here(slot: int) -> Vector3:
	var pl: Dictionary = _room.players[slot]
	return Vector3(float(pl["x"]), float(pl["y"]), 0.0)


## The planets a power would take from where the pilot is now, nearest first. A wave takes
## free ones only; a nova also rivals', unless their owner is there to defend them.
func targets(slot: int, kind: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if int(_room.players[slot]["pos_ms"]) == 0:
		return out
	_sv._use_room(_room)
	var here := _here(slot)
	var reach := _rules.num("wave_reach_m" if kind == WAVE else "nova_reach_m")
	var near: Array = []
	for i in _room.gen.planets.size():
		var owner := _room.planet_owner[i]
		if owner == slot or (kind == WAVE and owner != Factions.NONE):
			continue
		var d := UniverseManager.wrapped_dist(here, _room.gen.planets[i]["pos"])
		if d <= reach and _sv.defender_of(_room, i, slot) == Factions.NONE:
			near.append([d, i])
	near.sort()
	for n in near.slice(0, _rules.count("wave_planets" if kind == WAVE else "nova_planets")):
		out.append(int(n[1]))
	return out


## All of these become the pilot's, except any whose owner came to defend it.
func _paint(slot: int, ids: PackedInt32Array) -> void:
	var touched := {}
	for id in ids:
		if _room.planet_owner[id] == slot or _sv.defender_of(_room, id, slot) != Factions.NONE:
			continue
		_room.planet_owner[id] = slot
		touched[int(_room.gen.planets[id]["cluster_id"])] = true
		_tell_all("_cl_planet", [id, slot])
	for cid in touched:
		if _room.state == "playing": # the one before may have won the match
			_sv._refresh_cluster(_room, int(cid))


func step(now: int) -> void:
	for id in relics.size():
		if int(relics[id]["state"]) == GONE and now >= int(relics[id]["back_ms"]):
			relics[id]["pos"] = _free_spot(int(relics[id]["cid"]))
			relics[id]["state"] = FREE
			_show_relic(id)
	for cid in closed.keys():
		if now >= int(closed[cid]["until"]):
			closed.erase(cid)
	if not closed.is_empty():
		_keep_out()
	_step_conquests(now)
	var due := novas.filter(func(n: Dictionary) -> bool: return now >= int(n["at_ms"]))
	novas = novas.filter(func(n: Dictionary) -> bool: return now < int(n["at_ms"]))
	for n in due:
		if _room.state != "playing":
			return
		if _room.players.has(n["slot"]):
			_tell_all("_ye_power", [{"kind": NOVA, "slot": n["slot"], "x": n["x"], "y": n["y"], "planets": n["planets"], "ms": 0}])
			_paint(int(n["slot"]), n["planets"])
