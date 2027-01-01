class_name MatchBot
extends RefCounted

## An AI pilot in a match. It lives on the server and plays by the same rules as a phone:
## it flies to a planet and lands on it to claim it, circles a beacon to wake it, and the
## referee checks every claim against where it is. It never sees anything a player could
## not (the board is public), and it does not cheat on distance or time.
##
## The plan: pick the cluster that is quickest to capture (travel + the planets still
## needed + the beacon, with a penalty for rivals already there and for clusters another
## bot is working on), take planets there until it holds 60%, wake the beacon, move on.
## If a cluster drags on (someone keeps taking planets back) it gives up on it for a while.

const SKILL_NAMES: Array[String] = ["EASY", "NORMAL", "HARD"]  # i18n
## hop: speed between planets of one cluster; cruise: between clusters (m/s);
## land: seconds sitting on a planet before it counts; loops: seconds circling a beacon;
## think: pause between moves; steal: how happily it takes a rival's planets (0..1);
## power: how often it goes for a relic, and uses a power it can pay for (0..1).
## Tuned by play (2026-12-24): the first EASY was "a bit too hard", so it became NORMAL,
## the first NORMAL became HARD, and EASY is new and gentler (and rarely takes your planets).
const SKILLS: Array[Dictionary] = [
	{"hop": 4.5, "cruise": 6.5, "land": 3.6, "loops": 10.0, "think": 1.8, "steal": 0.05, "power": 0.15},
	{"hop": 5.5, "cruise": 8.0, "land": 2.6, "loops": 7.5, "think": 1.1, "steal": 0.2, "power": 0.3},
	{"hop": 7.5, "cruise": 11.0, "land": 1.7, "loops": 5.5, "think": 0.6, "steal": 0.5, "power": 0.6},
]
const ACCEL := 14.0
const AVOID_S := 60.0
const BEACON_LOOP_R := 6.0

var slot: int = 0
var skill: Dictionary = SKILLS[1]
var pos := Vector3.ZERO
var vel := Vector3.ZERO
## think | fly | land | loop
var state: String = "think"
var timer: float = 0.0
var target_kind: String = ""  # planet | beacon | relic | bank
var target_id: int = -1
var target_pos := Vector3.ZERO
var cluster: int = -1
## Seconds this bot has played (its own clock, so a stalled server does not confuse it).
var clock: float = 0.0
var _cluster_deadline: float = 0.0
var _avoid: Dictionary = {} # cluster id -> until (clock)
var _loop_angle: float = 0.0
## On a planet it runs round the surface, as a player does, until it flies off:
## the planet (-1 when not on one), where it is round it and which way it runs.
var _run_planet: int = -1
var _run_angle: float = 0.0
var _run_dir: float = 1.0
const RUN_HEIGHT := 0.4
## The dear power it is saving for (MatchPowers.CLEAR, CONQUEST), or -1: it spends as it goes.
var saving: int = -1
var _rng := RandomNumberGenerator.new()
var _server: MatchServer


func _init(p_slot: int, skill_level: int, start: Vector3) -> void:
	slot = p_slot
	skill = SKILLS[clampi(skill_level, 0, SKILLS.size() - 1)]
	_rng.seed = (randi() << 32) | randi()
	pos = UniverseManager.wrap_pos(start + Vector3(_rng.randf_range(-6, 6), _rng.randf_range(-6, 6), 0))
	_plan_savings()
	timer = _rng.randf_range(0.6, 1.8) # a moment to "look round" at the start


## One step. `server` is the MatchServer (for claims), `room` its Room.
func step(server: MatchServer, room: MatchServer.Room, dt: float) -> void:
	_server = server
	clock += dt
	match state:
		"think":
			if _run_planet >= 0:
				_run(room, dt)
			else:
				vel = vel.move_toward(Vector3.ZERO, ACCEL * dt)
				pos = UniverseManager.wrap_pos(pos + vel * dt)
			timer -= dt
			if timer <= 0.0:
				_decide(room)
		"fly":
			_fly(room, dt)
		"land":
			_run(room, dt)
			timer -= dt
			if timer <= 0.0:
				if _still_wanted(room):
					server.bot_claim(room, slot, target_id)
				_rest()
		"loop":
			# Circles the beacon, as a player draws loops round it.
			var speed: float = skill["hop"]
			_loop_angle += speed / BEACON_LOOP_R * dt
			var centre := target_pos
			var p := centre + Vector3(cos(_loop_angle), sin(_loop_angle), 0.0) * BEACON_LOOP_R
			vel = Vector3(-sin(_loop_angle), cos(_loop_angle), 0.0) * speed
			pos = UniverseManager.wrap_pos(p)
			timer -= dt
			if timer <= 0.0:
				if _still_wanted(room):
					server.bot_beacon(room, slot, target_id)
					if room.powers != null:
						room.powers.bank(slot)
				_rest()


## One step round the planet it is on, at its hop speed.
func _run(room: MatchServer.Room, dt: float) -> void:
	var pd: Dictionary = room.gen.planets[_run_planet]
	var r := float(pd["radius"]) + RUN_HEIGHT
	var speed: float = skill["hop"]
	_run_angle += _run_dir * speed / r * dt
	pos = UniverseManager.wrap_pos((pd["pos"] as Vector3) + Vector3(cos(_run_angle), sin(_run_angle), 0.0) * r)
	vel = Vector3(-sin(_run_angle), cos(_run_angle), 0.0) * speed * _run_dir


func _rest() -> void:
	state = "think"
	timer = float(skill["think"]) * _rng.randf_range(0.6, 1.4)


func _fly(room: MatchServer.Room, dt: float) -> void:
	if not _still_wanted(room):
		_rest()
		return
	var d := UniverseManager.shortest_delta(pos, target_pos)
	d.z = 0.0
	var dist := d.length()
	var far := dist > 40.0
	var top: float = skill["cruise"] if far else skill["hop"]
	# Slow down for the landing.
	top = minf(top, maxf(2.0, dist * 1.6))
	var want := d / maxf(dist, 0.001) * top
	vel = vel.move_toward(want, ACCEL * dt)
	var stepv := vel * dt
	if stepv.length() >= dist:
		pos = UniverseManager.wrap_pos(pos + d)
		_arrive(room)
		return
	pos = UniverseManager.wrap_pos(pos + stepv)


func _arrive(room: MatchServer.Room) -> void:
	if target_kind == "planet":
		state = "land"
		timer = float(skill["land"]) * _rng.randf_range(0.8, 1.3)
		# Keeps going round the way it came in (or either way, if it came straight down).
		var pd: Dictionary = room.gen.planets[target_id]
		var away := UniverseManager.shortest_delta(pd["pos"] as Vector3, pos)
		_run_planet = target_id
		_run_angle = atan2(away.y, away.x)
		var turn := away.x * vel.y - away.y * vel.x
		_run_dir = signf(turn) if absf(turn) > 0.5 else (1.0 if _rng.randf() < 0.5 else -1.0)
	elif target_kind in ["relic", "bank", "stop"]:
		if room.powers != null and target_kind == "relic":
			room.powers.grab(slot, target_id)
		elif room.powers != null:
			room.powers.bank(slot)
		_rest()
	else:
		state = "loop"
		timer = float(skill["loops"]) * _rng.randf_range(0.85, 1.25)
		var away := UniverseManager.shortest_delta(target_pos, pos)
		_loop_angle = atan2(away.y, away.x)


## Is the thing it is heading for still worth having?
func _still_wanted(room: MatchServer.Room) -> bool:
	if target_kind == "planet":
		var cid := int(room.gen.planets[target_id]["cluster_id"])
		return room.planet_owner[target_id] != slot and not _locked(room, cid)
	if target_kind == "beacon":
		return room.beacon_owner[target_id] != slot and not _locked(room, target_id)
	if target_kind == "relic":
		return room.powers != null and int(room.powers.relics[target_id]["state"]) == MatchPowers.FREE
	if target_kind == "bank":
		return room.beacon_owner[target_id] == slot
	if target_kind == "stop":
		return room.powers != null and not room.powers.shut_for(slot, target_id) \
			and room.powers.conquests.any(func(q: Dictionary) -> bool: return int(q["cid"]) == target_id)
	return false


## Its own captured clusters are done; a rival's can still be taken from them.
func _locked(room: MatchServer.Room, cid: int) -> bool:
	return room.cluster_owner[cid] == slot


## Powers: banks what it carries at the nearest beacon, goes for a relic close by, and
## spends. True when that is what it does next.
func _mind_relics(room: MatchServer.Room) -> bool:
	var mp := room.powers
	if mp == null:
		return false
	for q in mp.conquests:
		var b: Vector3 = room.gen.clusters[int(q["cid"])]["beacon_pos"]
		if int(q["slot"]) == slot:
			_rest() # stays until it is done
			return true
		if UniverseManager.wrapped_dist(pos, b) < 80.0 and _rng.randf() < float(skill["power"]) and not mp.shut_for(slot, int(q["cid"])):
			_go("stop", int(q["cid"]), b)
			return true
	if _rng.randf() > float(skill["power"]):
		return false
	if _spend_savings(room):
		return false
	if saving < 0 and int(mp.purse(slot)["banked"]) >= int(MatchPowers.LIST[MatchPowers.NOVA]["cost"]) and mp.targets(slot, MatchPowers.NOVA).size() >= 7:
		mp.use(slot, MatchPowers.NOVA)
		return false
	if saving < 0 and int(mp.purse(slot)["banked"]) >= 2 and GameClock.msec() > int(mp.guards.get(slot, 0)) and _worth_guarding(room):
		mp.use(slot, MatchPowers.GUARD)
		return false
	# Every other time it saves the relic up for a nova.
	if saving < 0 and _rng.randf() < 0.5 and mp.targets(slot, MatchPowers.WAVE).size() == MatchPowers.WAVE_PLANETS:
		mp.use(slot, MatchPowers.WAVE)
		if room.state != "playing":
			return true
	if not (mp.purse(slot)["carried"] as Array).is_empty():
		var near := -1
		var near_d := 70.0
		for c in room.gen.clusters:
			var d := UniverseManager.wrapped_dist(pos, c["beacon_pos"])
			if d < near_d:
				near_d = d
				near = int(c["id"])
		if near >= 0: # somebody else's beacon it takes first, as a player would
			_go("bank" if room.beacon_owner[near] == slot else "beacon", near, room.gen.clusters[near]["beacon_pos"])
			return true
	for id in mp.relics.size():
		var r: Dictionary = mp.relics[id]
		if int(r["state"]) == MatchPowers.FREE and UniverseManager.wrapped_dist(pos, r["pos"]) < 30.0:
			_go("relic", id, r["pos"])
			return true
	return false


## EASY pilots spend as they go; the others sometimes save for a dear one.
func _plan_savings() -> void:
	saving = -1
	var r := _rng.randf()
	if float(skill["power"]) >= 0.3 and clock < 360.0:
		saving = MatchPowers.CONQUEST if r < 0.12 else (MatchPowers.CLEAR if r < 0.35 else -1)


func _spend_savings(room: MatchServer.Room) -> bool:
	var mp := room.powers
	if saving < 0:
		return false
	if clock > 420.0 or (saving == MatchPowers.CONQUEST and mp.purse(slot)["used"]):
		saving = -1 # not worth waiting for any more
		return false
	var here := mp.cluster_at(pos)
	if here < 0 or int(mp.purse(slot)["banked"]) < int(MatchPowers.LIST[saving]["cost"]):
		return false
	var rivals := room.players.keys().filter(func(s: int) -> bool:
		return s != slot and mp._is_fresh(s) and mp.cluster_at(mp._here(s)) == here).size()
	if (saving == MatchPowers.CLEAR) != (rivals > 0) or room.cluster_owner[here] == slot and saving == MatchPowers.CONQUEST:
		return false # clears out company; conquers where nobody is near the beacon
	if mp.use(slot, saving) != "":
		return false
	_plan_savings()
	return true


## Somebody cleared the cluster: it is outside, and keeps away until it opens.
func throw_out(cid: int, centre: Vector3, reach: float) -> void:
	var out := UniverseManager.shortest_delta(centre, pos)
	out.z = 0.0
	out = out.normalized() if out.length() > 0.5 else Vector3.UP
	pos = UniverseManager.wrap_pos(centre + out * reach)
	vel = out * 8.0
	cluster = -1
	_run_planet = -1
	_avoid[cid] = clock + MatchPowers.CLOSED_MS / 1000.0
	_rest()


## Plenty of its own planets around, and a rival on the way.
func _worth_guarding(room: MatchServer.Room) -> bool:
	var mine := 0
	for i in room.gen.planets.size():
		if room.planet_owner[i] == slot and UniverseManager.wrapped_dist(pos, room.gen.planets[i]["pos"]) < MatchPowers.GUARD_REACH:
			mine += 1
	return mine >= 6 and room.players.keys().any(func(s: int) -> bool:
		var pl: Dictionary = room.players[s]
		return s != slot and int(pl["pos_ms"]) != 0 and UniverseManager.wrapped_dist(pos, Vector3(float(pl["x"]), float(pl["y"]), 0.0)) < 45.0)


## A long way to the next cluster: now and then it pays for the jump.
func _maybe_jump(room: MatchServer.Room) -> void:
	var mp := room.powers
	if mp == null or saving >= 0 or _rng.randf() > float(skill["power"]) or UniverseManager.wrapped_dist(pos, room.gen.clusters[cluster]["center"]) < 120.0:
		return
	if (mp.purse(slot)["carried"] as Array).is_empty() and mp.use(slot, MatchPowers.JUMP, cluster) == "":
		pos = mp._here(slot)
		vel = Vector3.ZERO
		_run_planet = -1


func _decide(room: MatchServer.Room) -> void:
	if _mind_relics(room):
		return
	if cluster >= 0 and (_locked(room, cluster) or clock > _cluster_deadline):
		if not _locked(room, cluster):
			_avoid[cluster] = clock + AVOID_S # dragging on: try elsewhere for a while
		cluster = -1
	if cluster < 0:
		cluster = _pick_cluster(room)
		if cluster < 0:
			_rest() # nothing left to take
			return
		_maybe_jump(room)
		_cluster_deadline = clock + _estimate(room, cluster) * 2.2 + 40.0
	var ids: Array = room.gen.clusters[cluster]["planet_ids"]
	var needed := UniverseManager.needed_for(ids.size(), MatchServer.MATCH_CAPTURE_SHARE)
	var mine := 0
	for pid in ids:
		if room.planet_owner[int(pid)] == slot:
			mine += 1
	# Wakes the beacon once it holds enough planets; from half-way there it may go earlier
	# (a person also grabs the beacon while passing). With the beacon and enough planets
	# the cluster is already captured, so reaching here means: take another planet.
	var beacon_mine := room.beacon_owner[cluster] == slot
	if not beacon_mine and (mine >= needed or (mine * 2 >= needed and _rng.randf() < 0.25)):
		_go("beacon", cluster, room.gen.clusters[cluster]["beacon_pos"] as Vector3)
		return
	var best := -1
	var best_cost := INF
	for pid in ids:
		var o := room.planet_owner[int(pid)]
		if o == slot:
			continue
		if o != Factions.NONE and _server and _server.defender_of(room, int(pid), slot) != Factions.NONE:
			continue # its owner is right there: nobody can take it now
		var pd: Dictionary = room.gen.planets[int(pid)]
		var cost := UniverseManager.wrapped_dist(pos, pd["pos"] as Vector3)
		if o != Factions.NONE:
			cost *= 1.0 + (1.0 - float(skill["steal"])) * 2.0
		cost *= _rng.randf_range(0.9, 1.1)
		if cost < best_cost:
			best_cost = cost
			best = int(pid)
	if best < 0:
		cluster = -1
		_rest()
		return
	var target: Dictionary = room.gen.planets[best]
	var ppos := target["pos"] as Vector3
	# Lands on the surface facing where it came from, not in the planet's middle.
	var back := UniverseManager.shortest_delta(ppos, pos)
	back.z = 0.0
	var surface := ppos + back.normalized() * (float(target["radius"]) + 0.4) if back.length() > 0.01 else ppos
	_go("planet", best, UniverseManager.wrap_pos(surface))


func _go(kind: String, id: int, where: Vector3) -> void:
	_run_planet = -1 # off it goes
	target_kind = kind
	target_id = id
	target_pos = Vector3(where.x, where.y, 0.0)
	state = "fly"


## Roughly how many seconds the cluster would take: travel there + planets + beacon.
func _estimate(room: MatchServer.Room, cid: int) -> float:
	var c: Dictionary = room.gen.clusters[cid]
	var ids: Array = c["planet_ids"]
	var needed := UniverseManager.needed_for(ids.size(), MatchServer.MATCH_CAPTURE_SHARE)
	var mine := 0
	var rivals := 0
	for pid in ids:
		var o := room.planet_owner[int(pid)]
		if o == slot:
			mine += 1
		elif o != Factions.NONE:
			rivals += 1
	var per_planet := float(skill["land"]) + float(skill["think"]) + 5.0 / float(skill["hop"])
	var held := room.cluster_owner[cid]
	if held != Factions.NONE and held != slot:
		per_planet *= 1.3 # a rival's cluster fires comets at it
	var t := maxi(0, needed - mine) * per_planet
	if room.beacon_owner[cid] != slot:
		t += float(skill["loops"]) + 30.0 / float(skill["hop"])
	# Planets other ships hold will be fought over.
	t += rivals * per_planet * (1.2 - float(skill["steal"]) * 0.6)
	t += UniverseManager.wrapped_dist(pos, c["center"] as Vector3) / float(skill["cruise"])
	return t


func _pick_cluster(room: MatchServer.Room) -> int:
	var taken := {}
	for b in room.bots.values():
		var other := b as MatchBot
		if other != self and other.cluster >= 0:
			taken[other.cluster] = true
	var best := -1
	var best_cost := INF
	for c in room.gen.clusters:
		var cid := int(c["id"])
		var held := room.cluster_owner[cid]
		if held == slot:
			continue
		if float(_avoid.get(cid, -1.0)) > clock or (room.powers != null and room.powers.shut_for(slot, cid)):
			continue
		var cost := _estimate(room, cid)
		if held != Factions.NONE:
			# Taking a rival's cluster costs it the rival's planets too; timid bots rarely try.
			cost = cost * (1.0 + (1.0 - float(skill["steal"])) * 1.5) + 20.0
		if taken.has(cid):
			cost += 45.0 # spread the bots out
		cost *= _rng.randf_range(0.9, 1.15)
		if cost < best_cost:
			best_cost = cost
			best = cid
	if best < 0 and not _avoid.is_empty():
		_avoid.clear() # everything left was given up on: try again rather than idle
		return _pick_cluster(room)
	return best
