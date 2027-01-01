extends "res://tests/test_case.gd"
# Achievements: counts, steps, credit once per universe, file round trip, every tracker signal.
var frame := 0
var got: Array = []
func _initialize() -> void:
	for f in ["achievements.json", "hopernova_universe.json"]:
		if FileAccess.file_exists("user://" + f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + f))
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
func _process(_d: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null:
		return false
	var gm = main.get_node("GameManager")
	var u = main.get_node("UniverseManager")
	var a = gm._achievements
	var s = gm._astronaut
	if a == null:
		return false
	if frame == 5:
		check(Achievements.total(false) == 100, "100 solo achievements (%d)" % Achievements.total(false))
		check(a.earned_count(false) == 0, "a fresh install has none")
		a.earned.connect(func(id, st): got.append(id + str(st)))
		gm._start_new_universe()
		check(a.value("s_planets") == 0, "starter planets do not count")
	if frame == 10:
		s.is_active = false
		s.set_physics_process(false)
		var before: int = a.value("s_planets")
		var n := 0
		for p in u.planets:
			if int(p["owner"]) != Factions.me and n < 10:
				u.claim_planet(int(p["id"]), Factions.me)
				n += 1
		check(a.value("s_planets") == before + 10, "10 claims count 10")
		check(got.has("s_planets1"), "Planet Hopper I earned")
		var pid := -1
		for p in u.planets:
			if int(p["owner"]) == Factions.me and a.is_marked("planets", int(p["id"])):
				pid = int(p["id"])
		u.planets[pid]["owner"] = Factions.NONE
		var v: int = a.value("s_planets")
		u.claim_planet(pid, Factions.me)
		check(a.value("s_planets") == v, "the same planet never counts twice in a universe")
		# Capture everything.
		for c in u.clusters:
			for q in c["planet_ids"]:
				u.claim_planet(int(q), Factions.me)
			u._light_beacon(int(c["id"]), Vector3.ZERO)
		check(u.captured_cluster_count == u.clusters.size(), "every cluster captured")
		check(a.value("s_clusters") == u.clusters.size(), "clusters counted %d" % a.value("s_clusters"))
		check(a.steps_done("s_uni_share") == 4, "one universe 100%")
		check(a.value("s_universes") == 1 and a.steps_done("s_universes") == 0, "one whole universe, no step yet")
		check(a.is_complete("s_grand_tour"), "every biome and layout: Grand Tour")
		check(a.is_complete("s_no_rescue"), "five in a row without a rescue")
		check(a.is_complete("s_no_damage"), "captured unhurt")
		# signals
		s.hopped.emit(Vector3.ZERO)
		s.well_flung.emit(true, false); s.hopped.emit(Vector3.ZERO)
		s.well_flung.emit(false, false); s.hopped.emit(Vector3.ZERO)
		check(a.value("s_hops") == 1 and a.value("s_flings") == 1, "a fling is not a hop; only a tapped one counts")
		for i in 3: s.crystal_bounced.emit(Vector3.ZERO)
		check(a.value("s_crystal_run") == 3, "3 crystal bounces in a row")
		s.hopped.emit(Vector3.ZERO); s.crystal_bounced.emit(Vector3.ZERO)
		check(a.value("s_crystal_run") == 3, "a tap ends the run")
		gm.mines_harvested.emit(2)
		check(a.value("s_mines") == 2, "2 mines in one loop")
		gm._progression.hull = 5.0
		for r in 5: gm._progression.carry_relic(r)
		gm._bank_and_repair(0, Vector3.ZERO)
		check(a.is_complete("s_low_hull"), "banked with 5 hull: By a Thread")
		check(a.steps_done("s_relic_haul") == 2 and a.value("s_relics") == 5, "5 relics in one go")
		gm._progression.carry_relic(7)
		gm._suit_breach()
		u.relic_collected.emit(7, Vector3.ZERO)
		check(a.is_complete("s_lost_found"), "a lost relic found again")
		gm.hazard_struck.emit("VOID MINE!"); gm.hazard_struck.emit("METEOR HIT!")
		check(a.is_complete("s_bad_day"), "mine and meteor: Bad Day")
		gm._progression.relics = 100
		for k in gm._progression.upgrades:
			for i in 5: gm._on_upgrade_requested(k)
		check(a.is_complete("s_up_all") and a.is_complete("s_up_tank"), "all upgrades maxed")
		for sig in [s.sticky_freed, s.repelled]: sig.emit()
		s.shield_absorbed.emit(Vector3.ZERO); s.crimson_escaped.emit(Vector3.ZERO); s.universe_wrapped.emit(Vector3.ZERO, Vector3.ZERO)
		var tw := -1
		for p in u.planets:
			if int(p["twin"]) >= 0: tw = int(p["id"]); break
		for i in 5:
			s.teleported.emit(Vector3.ZERO, Vector3.ZERO, tw); tw = int(u.planets[tw]["twin"])
		check(a.is_complete("s_ping_pong"), "Ping Pong")
		var tp: int = u.get_cluster_trap(3)
		if tp >= 0:
			var own := int(u.clusters[3]["owner"]) == Factions.me
			for i in 3: u.report_trap_loop(tp)
			check(a.is_complete("s_fx_trap") and a.is_complete("s_oops") == own, "supernova of my own cluster")
		for e in ["s_fx_repair", "s_fx_charge", "s_fx_magnet"]: a.unlock(e)
		check(a.is_complete("s_fx_all"), "all ten effects: Planet Professor")
		for sh in ShipCatalog.SHIPS: a.collect("ships", sh[0])
		check(a.collect("ships", "shuttle") == 22, "22 ships")
		# match: nothing counts
		var h: int = a.value("s_hops")
		gm._in_match = true
		s.hopped.emit(Vector3.ZERO)
		gm._in_match = false
		check(a.value("s_hops") == h, "a match never counts")
		# file
		a.save()
		var b := Achievements.new()
		check(b.load_from_disk(), "file loads")
		for kk in a._marks.keys():
			if a._marks[kk].is_empty(): a._marks.erase(kk)   # an empty set reads back as none
		for pr in [["values", a._values, b._values], ["done", a._done, b._done], ["sets", a._sets, b._sets], ["marks", a._marks, b._marks]]:
			for kk in pr[1]:
				if not pr[2].has(kk) or pr[1][kk] != pr[2][kk]: print("DIFF ", pr[0], " ", kk, " ", pr[1][kk], " / ", pr[2].get(kk))
		check(b.earned_count(false) == a.earned_count(false) and b._marks == a._marks and b._values == a._values and b._done == a._done and b._sets == a._sets, "round trip (%d earned)" % b.earned_count(false))
		b.start_universe(1)
		check(b.mark("planets", 5), "a new universe gives credit again")
		b.free()
		# credit an old save
		var c2 := Achievements.new()
		var t2 := AchievementTracker.new()
		t2._gm = gm; t2._ach = c2; t2._universe = u; t2._prog = gm._progression
		c2.set_process(false)
		t2.credit_save()
		check(c2.value("s_planets") > 500 and c2.value("s_clusters") >= u.clusters.size() - 1, "an old save is credited (%d planets, %d clusters)" % [c2.value("s_planets"), c2.value("s_clusters")])
		check(c2.value("s_no_rescue") == 0, "but not the streak")
		c2.free(); t2.free()
		done()
	return false
