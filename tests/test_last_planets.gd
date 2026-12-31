extends "res://tests/test_case.gd"
# The last few unclaimed planets of a cluster are marked (halo + arrow); no marks before.
var frame := 0
func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
func marked(u, ids: Array) -> Array:
	var m := []
	for pid in ids:
		var n = u._spawned_planets.get(int(pid))
		if n and is_instance_valid(n) and n.is_wanted():
			m.append(int(pid))
	return m
func _process(_d: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null:
		return false
	var gm = main.get_node("GameManager")
	var u = main.get_node("UniverseManager")
	match frame:
		5:
			gm._start_new_universe()
			gm._breach_grace = 999.0
		40:
			var ids: Array = u.clusters[u.current_cluster_id]["planet_ids"]
			var spawned := 0
			for pid in ids:
				if u._spawned_planets.has(int(pid)):
					spawned += 1
			check(spawned == ids.size(), "the start cluster is spawned (%d/%d)" % [spawned, ids.size()])
			check(marked(u, ids).is_empty(), "nothing marked at the start")
			for k in range(ids.size() - 6):
				u.claim_planet(int(ids[k]), Factions.me)
			check(marked(u, ids).is_empty(), "6 left: still nothing marked")
			u.claim_planet(int(ids[ids.size() - 6]), Factions.me)
			var m := marked(u, ids)
			var want := ids.slice(ids.size() - 5)
			m.sort(); want.sort()
			check(m == want, "5 left: exactly those 5 marked (%d)" % m.size())
			u.claim_planet(int(ids[ids.size() - 5]), Factions.me)
			check(marked(u, ids).size() == 4, "claiming one takes its mark away")
			u.claim_planet(int(ids[ids.size() - 1]), 3)
			check(marked(u, ids).size() == 4, "one taken by another player stays marked")
			for k in range(ids.size() - 4, ids.size()):
				u.claim_planet(int(ids[k]), Factions.me)
			check(marked(u, ids).is_empty(), "all yours: no marks")
			u.claim_planet(int(ids[0]), 3)
			check(marked(u, ids) == [int(ids[0])], "one stolen back: marked again")
			done()
	return false
