extends "res://tests/test_case.gd"

# What you collect flies to what it fills: the fuel and the relic count at once, the bar and
# the counter follow when the lights land.

var frame := 0


func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())


func _process(_d: float) -> bool:
	frame += 1
	if frame < 20:
		return false
	var gm = root.get_node("Main/GameManager")
	var hud: HUDController = gm._hud
	var ink: InkManager = gm._ink_manager
	var prog: ProgressionManager = gm._progression
	var lights: CollectLights = hud._lights
	if frame == 20:
		gm._start_new_universe()
		hud.set_compact(true, false)
		gm.state = gm.GameState.PLAYING
		gm.set_process(false)
		gm.set_physics_process(false)
		ink.set_process(false)
		lights.set_process(false)
		ink.set_fuel_exact(30.0)
		lights.clear()
		prog.relics = 0
		prog.carried_relics.clear()
		check(is_equal_approx(hud._fuel_bar.value, 30.0), "nothing flying: the bar shows the fuel")
		gm._on_comet_harvested(Vector3.ZERO)
		check(is_equal_approx(ink.current_fuel, 55.0) and is_equal_approx(hud._fuel_bar.value, 30.0), "a comet's fuel is there at once; the bar waits")
		lights._process(0.7)
		check(hud._fuel_bar.value > 31.0 and hud._fuel_bar.value < 54.0, "it grows light by light (%.1f)" % hud._fuel_bar.value)
		lights._process(2.0)
		check(is_equal_approx(hud._fuel_bar.value, 55.0), "and ends where the fuel is")
		ink.set_fuel_exact(ink.max_fuel)
		gm._on_orb_collected(Vector3.ZERO)
		check(is_equal_approx(hud._fuel_bar.value, ink.max_fuel), "a full bar stays full")
		for i in 30:
			gm._on_orb_collected(Vector3.ZERO)
		check(lights._lights.size() <= CollectLights.MAX_LIGHTS, "a long row of orbs stays readable (%d lights)" % lights._lights.size())
		lights._process(5.0)

		ink.set_fuel_exact(30.0)
		gm._on_slingshot_boosted(Vector3.ZERO, Vector3.ZERO)
		gm._on_meteor_blocked(Vector3.ZERO)
		gm._on_meteor_vortexed(Vector3.ZERO)
		gm._on_crimson_escaped(Vector3.ZERO)
		gm._on_aegis_absorbed(Vector3.ZERO)
		check(is_equal_approx(ink.current_fuel, 58.0) and is_equal_approx(hud._fuel_bar.value, 30.0), "the small gains fly too (%.0f)" % ink.current_fuel)
		lights._process(5.0)
		check(is_equal_approx(hud._fuel_bar.value, 58.0), "and all of them land")

		prog.hull = 40.0
		hud.update_hull(prog.hull, prog.get_max_hull())
		gm._repair_hull(Vector3.ZERO)
		check(is_equal_approx(prog.hull, prog.get_max_hull()) and is_equal_approx(hud._hull_bar.value, 40.0), "a beacon mends the hull at once; its bar waits")
		lights._process(5.0)
		check(is_equal_approx(hud._hull_bar.value, prog.get_max_hull()), "and fills when the green lights land")
		prog.hull = 50.0
		hud.update_hull(prog.hull, prog.get_max_hull())
		gm._repair_hull(Vector3.ZERO)
		prog.hull = 20.0
		hud.update_hull(prog.hull, prog.get_max_hull())
		check(hud._hull_bar.value >= 0.0, "damage meanwhile never shows below nothing")
		lights._process(5.0)
		check(is_equal_approx(hud._hull_bar.value, 20.0), "and the truth is shown in the end")
		prog.hull = prog.get_max_hull()

		gm._on_relic_collected(3, Vector3.ZERO)
		check(prog.carried_relics.size() == 1 and hud._upgrades_btn.text == "✦ 0", "a relic is carried at once; the counter waits")
		lights._process(1.0)
		check(hud._upgrades_btn.text == "✦ 0  ✧ 1", "then shows a hollow star (%s)" % hud._upgrades_btn.text)
		lights._pop.kill()
		var most := 1.0
		for i in 30:
			lights._process(0.05)
			most = maxf(most, hud._upgrades_btn.scale.x)
		check(most > 1.05, "its counter beats while a relic is on board (%.2f)" % most)
		gm._on_relic_collected(4, Vector3.ZERO)
		lights._process(1.0)
		prog.bank_carried_relics()
		check(prog.relics == 2 and hud._upgrades_btn.text == "✦ 0  ✧ 2", "banked: the rules say 2, the stars are still hollow")
		lights._process(0.25)
		check(hud._upgrades_btn.text == "✦ 1  ✧ 1", "they fill one by one (%s)" % hud._upgrades_btn.text)
		lights._process(0.25)
		check(hud._upgrades_btn.text == "✦ 2", "until all are full (%s)" % hud._upgrades_btn.text)
		gm._on_relic_collected(5, Vector3.ZERO)
		prog.bank_carried_relics()
		check(hud._upgrades_btn.text == "✦ 2", "banked while it still flies")
		lights._process(1.0)
		check(hud._upgrades_btn.text == "✦ 3", "it lands as a full one (%s)" % hud._upgrades_btn.text)
		gm._on_relic_collected(6, Vector3.ZERO)
		lights._process(1.0)
		var lost := prog.drop_carried_relics()
		hud.lose_relics(lost.size())
		check(hud._upgrades_btn.text == "✦ 3" and lights._falling.size() == 1, "a broken hull drops the carried one")
		lights._process(2.0)
		check(lights._falling.is_empty() and lights._lights.is_empty(), "and nothing is left over")
		lights._pop.kill()
		lights._process(0.3)
		check(hud._upgrades_btn.scale == Vector2.ONE, "with none on board the counter rests")
		done()
	return false
