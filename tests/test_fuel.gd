extends "res://tests/test_case.gd"

# Fuel: an empty start, half a cluster's orbs to fill the tank, half the tank for a jump.

var frame := 0


func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())


func finger(ink: InkManager, kind: String, at: Vector2) -> void:
	if kind == "drag":
		var d := InputEventScreenDrag.new()
		d.position = at
		ink._unhandled_input(d)
		return
	var t := InputEventScreenTouch.new()
	t.position = at
	t.pressed = kind == "down"
	ink._unhandled_input(t)


func swipe(ink: InkManager, steps: int) -> void:
	ink._jet_armed = true
	finger(ink, "down", Vector2(500, 300))
	for i in steps:
		finger(ink, "drag", Vector2(500 + 30 * (i + 1), 300))
	GameClock.skip(600)
	finger(ink, "up", Vector2(500 + 30 * steps, 300))


func _process(_d: float) -> bool:
	frame += 1
	var gm = root.get_node("Main/GameManager")
	if frame == 20:
		gm._start_new_universe()
		check(gm._ink_manager.current_fuel == 0.0, "a new universe starts with an empty tank")
	if frame < 30:
		return false
	var ink: InkManager = gm._ink_manager
	var u: UniverseManager = gm._universe
	var hud: HUDController = gm._hud
	gm.set_process(false)
	gm._astronaut.set_physics_process(false)

	var n: int = (u.clusters[0]["orb_ids"] as Array).size()
	u.current_cluster_id = 0
	ink.set_fuel_exact(0.0)
	for i in ceili(n / 2.0):
		gm._on_orb_collected(Vector3.ZERO)
	check(ink.current_fuel > 99.0, "half of the %d orbs at the start fill it (%.0f)" % [n, ink.current_fuel])
	ink.set_fuel_exact(0.0)
	for i in n / 4:
		gm._on_orb_collected(Vector3.ZERO)
	check(ink.current_fuel > 40.0 and ink.current_fuel < 55.0, "a quarter of them, half a tank (%.0f)" % ink.current_fuel)

	for steps in [2, 12]:
		ink.set_fuel_exact(100.0)
		swipe(ink, steps)
		check(is_equal_approx(ink.current_fuel, 50.0), "a jet takes half the tank, after %d steps of a swipe (%.0f)" % [steps, ink.current_fuel])
		ink.clear_all_strokes()
	ink.set_fuel_exact(50.0)
	swipe(ink, 6)
	check(is_zero_approx(ink.current_fuel), "exactly half a tank is enough for one")
	ink.clear_all_strokes()
	ink.set_fuel_exact(45.0)
	var fired := [0]
	ink.jet_fired.connect(func(_p: Vector3) -> void: fired[0] += 1)
	finger(ink, "down", Vector2(500, 300)) # not armed: an armed jet needs the fuel first
	finger(ink, "up", Vector2(500, 300))
	swipe(ink, 6)
	check(is_equal_approx(ink.current_fuel, 45.0) and fired[0] == 0, "with less it does not fire, and nothing is lost (%.0f, %d)" % [ink.current_fuel, fired[0]])
	check(hud._callout_label.text == I18n.t("NOT ENOUGH FUEL — GATHER ORBS OR CHASE A GOLDEN COMET!"), "and it says why")

	ink.set_fuel_exact(0.0)
	gm._on_beacon_awakened(0, "TEST", 1, Vector3.ZERO)
	check(is_equal_approx(ink.current_fuel, 50.0), "a beacon fills half the tank (%.0f)" % ink.current_fuel)

	# Orbs grow back.
	var oid: int = u.clusters[0]["orb_ids"][0]
	var at: Vector3 = u.orbs[oid]["pos"]
	u._on_orb_collected_internal(at, oid)
	GameClock.skip(UniverseManager.ORB_REGROW_MS - 5000)
	u.update_streaming(at, at, true)
	check(u.is_orb_gone(oid) and not u._spawned_orbs.has(oid), "a collected orb stays away for five minutes")
	var was: int = u.collected_orb_count
	GameClock.skip(6000)
	u.update_streaming(at, at, true)
	check(not u.orbs[oid]["collected"] and u._spawned_orbs.has(oid) and u.collected_orb_count == was - 1, "then it grows back")
	var prog: ProgressionManager = gm._progression
	u._on_orb_collected_internal(at, oid)
	prog.saved_collected_orbs.assign([oid])
	prog.saved_away_s = 60.0
	u.apply_saved_state(prog)
	check(u.is_orb_gone(oid), "after a minute away it is still gone")
	GameClock.skip(241000)
	check(not u.is_orb_gone(oid), "and the minute counted")
	u.generate_universe(prog.universe_seed)
	prog.saved_away_s = 1.0e9
	u.apply_saved_state(prog)
	check(not u.orbs[oid]["collected"], "after a long time away it is back")

	gm._progression.upgrades["jet_thruster"] = 5
	gm._progression.upgrades["fuel_tank"] = 5
	ink.sync_upgrade_stats()
	check(ink.jet_cost < 25.0 and is_equal_approx(hud._jet_cost, ink.jet_cost), "the best thruster more than halves it, and the bar's marks follow")
	done()
	return true
