extends "res://tests/test_case.gd"

# A line drawn where the ship is not (yet): it waits there and takes the ship the moment
# the ship runs into it, for as long as it is drawn. From one side of a planet, at the
# normal zoom and zoomed out:
#   behind   straight out from the opposite side of the planet
#   quarter  the same, a third of the way round
#   across   a line passing just over the ground on the opposite side
#   through  from the ship through the planet and out behind it
#   into     a line that ends in the planet the ship stands on must NOT take it (it leads here)

const KINDS := ["behind", "quarter", "across", "through", "into"]
const FRAMES := 170 # a line lives about 3 s

var frame := 0
var a
var u
var ink
var gm
var prog
var cases: Array = []
var ci := -1
var t0 := 0
var stroke
var caught_at := -1
var rode := false
var score := {}

func _initialize() -> void:
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())

func pick_planets() -> Array:
	# Ordinary planets with room around them, small to large.
	var out: Array = []
	for p in u.planets:
		if int(p.get("effect", 0)) != 0 or int(p["type"]) != 0 or p.get("moving", false):
			continue
		var room := INF
		for q in u.planets:
			if q["id"] != p["id"]:
				room = minf(room, UniverseManager.wrapped_dist(p["pos"], q["pos"]) - float(q["radius"]) - float(p["radius"]))
		if room > 5.0:
			out.append(p)
	out.sort_custom(func(x, y): return float(x["radius"]) < float(y["radius"]))
	var some: Array = []
	for i in 5:
		some.append(out[i * (out.size() - 1) / 4])
	return some

func add_line(pts: Array) -> void:
	stroke = InkStroke.new()
	stroke.setup(InkStroke.InkType.MATTER, null, null, prog.get_ramp_lifetime())
	stroke.aimed = a.is_aim_start(pts[0]) # as InkManager does
	ink.add_child(stroke)
	for p in pts:
		stroke.add_point(p)
	stroke.finish_stroke()

func between(from: Vector3, to: Vector3) -> Array:
	var pts: Array = []
	for i in 17:
		pts.append(from.lerp(to, i / 16.0))
	return pts

func begin(c: Dictionary) -> void:
	ink.clear_all_strokes()
	a._view_scale = c["zoom"]
	var p: Dictionary = c["planet"]
	u.current_cluster_id = p["cluster_id"]
	a.warp_rescue_to(p["pos"] + Vector3.UP * (float(p["radius"]) + 0.5))
	a.velocity = Vector3.ZERO
	u.update_streaming(a.position, a.position, true)
	caught_at = -1
	rode = false
	stroke = null
	t0 = frame

func draw_case(c: Dictionary) -> void:
	var p: Dictionary = c["planet"]
	var mid: Vector3 = u.planet_render_pos(int(p["id"]), a.global_position)
	mid.z = 0.0
	var up: Vector3 = a.global_position - mid
	up.z = 0.0
	up = up.normalized()
	var r := float(p["radius"])
	match c["kind"]:
		"behind":
			add_line(between(mid - up * (r + 0.3), mid - up * (r + 8.0)))
		"quarter":
			var d := up.rotated(Vector3.BACK, TAU / 3.0)
			add_line(between(mid + d * (r + 0.3), mid + d * (r + 8.0)))
		"across":
			var side := up.rotated(Vector3.BACK, PI * 0.5)
			add_line(between(mid - up * (r + 0.8) - side * 5.0, mid - up * (r + 0.8) + side * 5.0))
		"through":
			add_line(between(mid + up * (r + 0.5), mid - up * (r + 8.0)))
		"into":
			add_line(between(mid + up * (r + 6.0) + up.rotated(Vector3.BACK, PI * 0.5), mid + up * (r - 0.6)))

func _process(_d: float) -> bool:
	frame += 1
	var main = root.get_node_or_null("Main")
	if main == null:
		return false
	gm = main.get_node("GameManager")
	u = main.get_node("UniverseManager")
	a = main.get_node("Astronaut")
	ink = main.get_node("InkManager")
	prog = main.get_node("ProgressionManager")
	if frame == 5:
		gm._start_new_universe()
		gm._breach_grace = 999.0
		main.get_node("ObstacleManager").set_spawning_enabled(false)
	if frame == 30:
		for zoom in [1.0, 2.2]:
			for k in KINDS:
				for p in pick_planets():
					cases.append({"kind": k, "planet": p, "zoom": zoom})
	if frame < 40:
		return false
	prog.hull = prog.get_max_hull()
	var f := frame - t0
	if ci == -1 or f >= 40 + FRAMES:
		if ci >= 0:
			finish_case(cases[ci])
		ci += 1
		if ci >= cases.size():
			for key in score:
				var s: Array = score[key]
				if key.begins_with("into"):
					check(s[0] == 0, "%s: the ship stays on its planet (taken %d of %d)" % [key, s[0], s[1]])
				else:
					check(s[0] == s[1], "%s: taken and carried off %d of %d" % [key, s[0], s[1]])
			done()
			return false
		begin(cases[ci])
		return false
	a._view_scale = cases[ci]["zoom"]
	if f == 40:
		draw_case(cases[ci])
	elif f > 40:
		var p: Dictionary = cases[ci]["planet"]
		var c: Vector3 = u.planet_render_pos(int(p["id"]), a.global_position)
		var h := Vector2(a.global_position.x - c.x, a.global_position.y - c.y).length() - float(p["radius"])
		rode = rode or a._active_ink_stroke != null
		if rode and h > 2.5 and caught_at < 0:
			caught_at = f - 40
	return false

func finish_case(c: Dictionary) -> void:
	var key := "%s, zoom ×%.1f" % [c["kind"], c["zoom"]]
	if not score.has(key):
		score[key] = [0, 0]
	score[key][1] += 1
	if caught_at >= 0:
		score[key][0] += 1
	print("  %s r=%.1f: %s" % [key, float(c["planet"]["radius"]), "off the planet after %.2f s" % (caught_at / 60.0) if caught_at >= 0 else "not taken"])
