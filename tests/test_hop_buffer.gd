extends "res://tests/test_case.gd"
# Tap buffer: a tap with no hop left is kept 0.2 s and hops on touchdown; otherwise it
# fizzles (no hop). Headless.
var frame := 0
var a
var gm
var hops := 0
var phase := 0
var t0 := 0
var pid := -1
var u
func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
func stand(p: Dictionary, h: float) -> void:
	var pos: Vector3 = UniverseManager.wrap_pos(p["pos"] + Vector3(0, float(p["radius"]) + h, 0))
	a.warp_rescue_to(pos)
	a.velocity = Vector3.ZERO
	u.update_streaming(pos, pos, true)
func _process(_d: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null:
		return false
	gm = main.get_node("GameManager")
	u = main.get_node("UniverseManager")
	a = main.get_node("Astronaut")
	if frame == 3:
		gm._start_continue()
		gm._breach_grace = 999.0
		a.hopped.connect(func(_p): hops += 1)
		pid = u.spawn_planet_id
		stand(u.planets[pid], 0.6)
		t0 = frame
	var since := frame - t0
	if phase == 0 and since == 60:
		# Case 1: falling onto the planet with the air hop used; tap just before touchdown.
		stand(u.planets[pid], 1.3)
		a.velocity = -Vector3.UP * 3.0
		a._air_hops_remaining = 0
		a._coyote_timer = 0.0
		hops = 0
		phase = 1
		t0 = frame
	elif phase == 1:
		if since == 4:
			a._air_hops_remaining = 0
			a._coyote_timer = 0.0
			a.try_jetpack_hop()
			check(hops == 0, "a tap in the air with no hop left does not hop at once")
		if since == 44:
			check(hops == 1, "...but hops on touchdown (%d hop)" % hops)
			phase = 2
			t0 = frame
	elif phase == 2 and since == 60:
		# Case 2: high above, no hop left, tap: nothing, and it fizzles after 0.2 s.
		stand(u.planets[pid], 9.0)
		a.velocity = Vector3.UP * 2.0
		a._air_hops_remaining = 0
		a._coyote_timer = 0.0
		hops = 0
		phase = 3
		t0 = frame
	elif phase == 3:
		if since == 4:
			a._air_hops_remaining = 0
			a._coyote_timer = 0.0
			a.try_jetpack_hop()
		if since == 22:
			check(a._hop_buffer <= 0.0, "a tap that cannot hop is dropped after 0.2 s")
			check(hops == 0, "...without hopping")
			phase = 4
			t0 = frame
	elif phase == 4 and since == 120:
		# Case 3: standing on the planet: a tap still hops at once.
		hops = 0
		a.try_jetpack_hop()
		check(hops == 1, "standing, a tap hops at once")
		done()
	return false
