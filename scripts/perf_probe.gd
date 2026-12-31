class_name PerfProbe
extends Node
## Frame-timing probe for the browser build, on only when the page URL has ?perf (or the
## HOPERNOVA_PERF environment variable is set on desktop). Every 5 s it prints one line to the
## console: frames drawn, frame time p50/p95/max, how many frames ran no physics step or two
## and more (uneven steps make the ship jump against the camera), and the slowest script and
## render times seen.

const WINDOW_S := 5.0

var _frames: PackedFloat32Array = PackedFloat32Array()
var _steps_hist := [0, 0, 0] # frames with 0, 1, 2+ physics steps
var _steps := 0
var _t := 0.0
var _max_process := 0.0
var _proc: PackedFloat32Array = PackedFloat32Array()
var _phys: PackedFloat32Array = PackedFloat32Array()
var _max_physics := 0.0


static func query() -> String:
	if OS.has_feature("web"):
		# get_interface, not eval: the page's CSP forbids eval.
		var loc = JavaScriptBridge.get_interface("location")
		return str(loc.search) if loc != null else ""
	return OS.get_environment("HOPERNOVA_PERF")


static func wanted() -> bool:
	return query().contains("perf")


## Test switches, to find what a frame costs: ?perf&nohud&noglow&nobg&noplanets&nofx&noink.
func _apply_switches() -> void:
	var q := query()
	var main := get_parent().get_parent()
	var hide := {"nohud": "HUD", "nobg": "BackgroundParallax", "noplanets": "UniverseManager",
		"nofx": "FXManager", "noink": "InkManager", "noobst": "ObstacleManager"}
	for key in hide:
		if q.contains(key) and main.get_node_or_null(hide[key]):
			var n: Node = main.get_node(hide[key])
			if n is CanvasLayer:
				(n as CanvasLayer).visible = false
			elif n is Node3D:
				(n as Node3D).visible = false
			print("PERF switch ", key)
	if q.contains("noglow"):
		var we := main.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we and we.environment:
			we.environment.glow_enabled = false
			print("PERF switch noglow")


var _start_usec := 0
var _scripts: PackedFloat32Array = PackedFloat32Array()
var _render: PackedFloat32Array = PackedFloat32Array()
var _first: Node


## Runs first in every frame, to stamp when the scripts start.
class _First extends Node:
	var probe
	func _process(_d: float) -> void:
		probe._start_usec = Time.get_ticks_usec()


func _ready() -> void:
	process_priority = 1000
	process_physics_priority = -1000
	_first = _First.new()
	_first.probe = self
	_first.process_priority = -1000
	add_child(_first)
	_apply_switches.call_deferred()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _physics_process(_delta: float) -> void:
	_steps += 1


func _process(delta: float) -> void:
	_frames.append(delta * 1000.0)
	_scripts.append(float(Time.get_ticks_usec() - _start_usec) / 1000.0)
	var vp := get_viewport().get_viewport_rid()
	_render.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
	_steps_hist[mini(_steps, 2)] += 1
	_steps = 0
	_max_process = maxf(_max_process, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_max_physics = maxf(_max_physics, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_t += delta
	if _t < WINDOW_S:
		return
	var s := _frames.duplicate()
	s.sort()
	var n := s.size()
	var pr := _proc.duplicate()
	pr.sort()
	var ph := _phys.duplicate()
	ph.sort()
	var slow := 0
	for f in _frames:
		if f > 20.0:
			slow += 1
	var sc := _scripts.duplicate()
	sc.sort()
	var rd := _render.duplicate()
	rd.sort()
	print("PERF process p50=%.1f p95=%.1f  physics p50=%.1f p95=%.1f  frames>20ms=%d  scripts p50=%.1f p95=%.1f  render_cpu p50=%.1f p95=%.1f" % [
		pr[n / 2], pr[int(n * 0.95)], ph[n / 2], ph[int(n * 0.95)], slow, sc[n / 2], sc[int(n * 0.95)], rd[n / 2], rd[int(n * 0.95)]])
	_scripts.clear()
	_render.clear()
	_proc.clear()
	_phys.clear()
	print("PERF frames=%d fps=%.1f ms p50=%.1f p95=%.1f max=%.1f  steps0=%d steps1=%d steps2+=%d  process_max=%.1f physics_max=%.1f draws=%d" % [
		n, n / _t, s[n / 2], s[int(n * 0.95)], s[n - 1], _steps_hist[0], _steps_hist[1], _steps_hist[2],
		_max_process, _max_physics,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
	_frames.clear()
	_steps_hist = [0, 0, 0]
	_t = 0.0
	_max_process = 0.0
	_max_physics = 0.0
