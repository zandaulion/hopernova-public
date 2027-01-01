extends "res://tests/test_case.gd"

# A phone in a match whose server changed the numbers: prices, texts and fuel follow, in every
# language, and solo play has its own again afterwards.

const LANGS := ["en", "de", "fr", "es", "pt", "ro", "uk", "ja", "ko", "zh", "ar", "hi"]
const NEW := {"wave_planets": 19, "guard_s": 120, "guard_reach_m": 40.0, "nova_cost": 12, "nova_planets": 15, "nova_s": 5,
	"clear_s": 60, "conquest_s": 20, "conquest_once": false, "start_fuel": 40, "jet_cost_pct": 50, "orb_back_s": 30, "orb_fuel_pct": 300,
	"comet_fuel": 60, "beacon_fuel": 80, "cluster_fuel": 20, "hull_damage_pct": 200, "rescue_hull": 10}
var frame := 0
var gm


func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())


func info(tuning: Variant) -> Dictionary:
	var gen := UniverseGenerator.new()
	gen.generate_sized(77, UniverseManager.SIZE_MICRO)
	var relics := PackedFloat32Array()
	for r in gen.relics:
		relics.append_array([r["pos"].x, r["pos"].y, -1.0, float(r["cluster_id"])])
	var out := {"seed": 77, "slot": 0, "remaining_ms": 300000, "duration_s": 300, "goal": "planets", "size": UniverseManager.SIZE_MICRO,
		"share": 0.6, "planet_count": gen.planets.size(), "cluster_count": gen.clusters.size(),
		"players": [{"slot": 0, "name": "A", "color": 0, "ship": ""}],
		"powers": {"relics": relics, "levels": {}, "purse": {"banked": 4, "carried": PackedInt32Array(), "used": false, "rest_ms": 0}}}
	if tuning != null:
		out["tuning"] = tuning
	return out


func _process(_d: float) -> bool:
	frame += 1
	gm = root.get_node("Main/GameManager")
	if gm.state == 1:
		gm._breach_grace = 0.0
	var panel: PowerPanel = gm._hud.power_panel
	match frame:
		10:
			gm._on_match_started(info(MatchTuning.from_values(NEW).for_app()))
		14:
			gm._obstacle_manager.set_spawning_enabled(false)
			check(gm._ink_manager.jet_cost == 25.0 and gm._ink_manager.start_fuel == 40.0, "half the fuel for a jet, 40 at the start")
			check(gm._universe.orb_regrow_ms == 30000 and gm._power_show.guard_reach == 40.0, "orbs are back in 30 seconds, the guard's ring is wider")
			gm._progression.hull = 100.0
			gm._damage_hull(10.0, "")
			check(is_equal_approx(gm._progression.hull, 80.0), "a hit of 10 takes 20 (%.1f left)" % gm._progression.hull)
			gm._progression.hull = 50.0
			gm._on_rescue_pressed()
			check(is_equal_approx(gm._progression.hull, 40.0) and "-10" in gm._hud._callout_label.text, "the emergency warp costs 10, and says so")
			gm._ink_manager.set_fuel_exact(0.0)
			gm._on_comet_harvested(gm._astronaut.global_position)
			check(gm._ink_manager.current_fuel == 60.0 and "+60%" in gm._hud._callout_label.text, "a comet gives 60, and says so (%s)" % gm._hud._callout_label.text)
			gm._ink_manager.set_fuel_exact(0.0)
			gm._on_cluster_discovered(0, "X", 1)
			check(gm._ink_manager.current_fuel == 20.0 and "+20%" in gm._hud._callout_label.text, "a new cluster 20")
			gm._ink_manager.set_fuel_exact(0.0)
			gm._on_beacon_awakened(0, "X", 1, gm._astronaut.global_position)
			check(gm._ink_manager.current_fuel == 80.0 and "+80%" in gm._hud._callout_label.text, "a beacon 80 (%s)" % gm._hud._callout_label.text)
			gm._on_power_used({"kind": MatchPowers.NOVA, "slot": 0, "x": 0.0, "y": 0.0, "planets": PackedInt32Array([1]), "ms": 5000})
			check(gm._hud._callout_label.text == "NOVA IN 5 SECONDS", "the warning is 5 seconds")
			panel.open()
			check(not panel.can_use(MatchPowers.NOVA) and panel.can_use(MatchPowers.GUARD), "4 relics pay a guard, not a nova")
			check(panel._descs[MatchPowers.CONQUEST].text == "In 20 seconds the whole cluster is yours, unless a rival touches its beacon", "a conquest without a limit doesn't say once a match")
	if frame >= 20 and frame < 20 + LANGS.size() * 3:
		var lang: String = LANGS[(frame - 20) / 3]
		if (frame - 20) % 3 == 0:
			I18n.set_language(lang)
			panel.open()
		elif (frame - 20) % 3 == 2:
			check("4/12" in panel._costs[MatchPowers.NOVA].text, "%s: 4 of the 12 relics a nova costs" % lang)
			var all := " ".join(panel._descs.map(func(l: Label) -> String: return l.text))
			check(["19", "120", "15", "5", "60", "20"].all(func(n: String) -> bool: return n in all) and not "%" in all, "%s: the texts have the match's numbers" % lang)
			check(panel._cards.all(func(c: Button) -> bool:
				var row := c.get_child(0) as Control
				return row.get_combined_minimum_size().y <= c.size.y and root.get_visible_rect().encloses(c.get_global_rect())), "%s: and fit their buttons" % lang)
	match frame:
		60:
			I18n.set_language("en")
			gm._restore_solo()
			check(gm._ink_manager.jet_cost == 50.0 and gm._ink_manager.start_fuel == 0.0 and gm._universe.orb_regrow_ms == 300000, "solo play has its own numbers again")
			check(gm._rules.changed().is_empty(), "all of them")
			gm._on_match_started(info(null))
			panel.open()
			check("4" in panel._costs[MatchPowers.NOVA].text or panel._costs[MatchPowers.NOVA].text == "✦ 3", "an older server: a nova costs 3")
			check(panel._descs[MatchPowers.NOVA].text == "After 3 seconds the 10 nearest planets become yours, even rivals'", "and the text is the usual one")
			check(panel._descs[MatchPowers.CONQUEST].text.ends_with("Once a match"), "one with it does")
			check(MatchHud.starting_settings({"pilots": 4}, {"size": UniverseManager.SIZE_LARGE, "pilots": 6, "goal": 3})
				== MatchHud.starting_settings({"pilots": 4, "size": UniverseManager.SIZE_LARGE}), "a new game: what was chosen here, then the server's usual, then the app's")
			done()
	return false
