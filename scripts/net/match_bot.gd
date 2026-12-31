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
## think: pause between moves; steal: how happily it takes a rival's planets (0..1).
## Tuned by play (2026-12-24): the first EASY was "a bit too hard", so it became NORMAL,
## the first NORMAL became HARD, and EASY is new and gentler (and rarely takes your planets).
const SKILLS: Array[Dictionary] = [
	{"hop": 4.5, "cruise": 6.5, "land": 3.6, "loops": 10.0, "think": 1.8, "steal": 0.05},
	{"hop": 5.5, "cruise": 8.0, "land": 2.6, "loops": 7.5, "think": 1.1, "steal": 0.2},
	{"hop": 7.5, "cruise": 11.0, "land": 1.7, "loops": 5.5, "think": 0.6, "steal": 0.5},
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
var target_kind: String = ""  # planet | beacon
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
var _rng := RandomNumberGenerator.new()
var _server: MatchServer


func _init(p_slot: int, skill_level: int, start: Vector3) -> void:
	slot = p_slot
	skill = SKILLS[clampi(skill_level, 0, SKILLS.size() - 1)]
	_rng.seed = (randi() << 32) | randi()
	pos = UniverseManager.wrap_pos(start + Vector3(_rng.randf_range(-6, 6), _rng.randf_range(-6, 6), 0))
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
	return false


## Its own captured clusters are done; a rival's can still be taken from them.
func _locked(room: MatchServer.Room, cid: int) -> bool:
	return room.cluster_owner[cid] == slot


func _decide(room: MatchServer.Room) -> void:
	if cluster >= 0 and (_locked(room, cluster) or clock > _cluster_deadline):
		if not _locked(room, cluster):
			_avoid[cluster] = clock + AVOID_S # dragging on: try elsewhere for a while
		cluster = -1
	if cluster < 0:
		cluster = _pick_cluster(room)
		if cluster < 0:
			_rest() # nothing left to take
			return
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
		if float(_avoid.get(cid, -1.0)) > clock:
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
