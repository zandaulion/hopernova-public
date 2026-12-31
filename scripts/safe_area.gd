class_name SafeArea
extends Node

## Keeps the menus and the HUD off an iPhone's notch and rounded corners. The app is held
## sideways, so the notch is at the left or the right; both sides get the same room, and the
## middle of the screen stays the middle. The 3D view and the dark backdrops still fill the
## screen. Only iOS: on Android and in a browser the room is always 0 and nothing moves.
##
## Containers are registered with hold(); each already keeps some distance of its own from the
## edge (gap), and moves in only by what is missing.

enum Edge { LEFT, RIGHT, BOTH }

const GROUP := "safe_area_held"
const META := "safe_area_hold"
const CHECK_S := 0.5 # iOS may report the notch only after the first frames

## In the layout's units (720 high). Read by what is placed in window coordinates.
static var side: float = 0.0
## Tests set it; below 0 the device is asked.
static var forced: float = -1.0

var _wait: float = 0.0


static func hold(c: Control, where: Edge, gap: float) -> void:
	c.set_meta(META, [where, gap, c.offset_left, c.offset_right])
	c.add_to_group(GROUP)
	_apply(c)


## How far a control with this gap moves in.
static func extra(gap: float) -> float:
	return maxf(0.0, side - gap)


static func _apply(c: Control) -> void:
	var h: Array = c.get_meta(META)
	var by := extra(h[1])
	if c is MarginContainer:
		c.add_theme_constant_override("margin_left", int(h[1] + by))
		c.add_theme_constant_override("margin_right", int(h[1] + by))
		return
	match int(h[0]):
		Edge.LEFT:
			c.offset_left = h[2] + by
			c.offset_right = h[3] + by
		Edge.RIGHT:
			c.offset_left = h[2] - by
			c.offset_right = h[3] - by
		Edge.BOTH:
			c.offset_left = h[2] + by
			c.offset_right = h[3] - by


## The wider of the two unsafe sides, turned from screen pixels into layout units.
static func to_layout(window: Vector2, safe: Rect2, view_w: float) -> float:
	if window.x <= window.y or safe.size.x <= 0.0:
		return 0.0 # not turned sideways yet, or not known yet
	var px := maxf(maxf(safe.position.x, window.x - safe.end.x), 0.0)
	return minf(px / window.x, 0.12) * view_w


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = CHECK_S
	refresh()


func refresh() -> void:
	var now := forced
	if now < 0.0:
		now = 0.0
		if OS.has_feature("ios"):
			now = to_layout(Vector2(DisplayServer.window_get_size()), Rect2(DisplayServer.get_display_safe_area()),
				get_viewport().get_visible_rect().size.x)
	if is_equal_approx(now, side):
		return
	side = now
	for c in get_tree().get_nodes_in_group(GROUP):
		_apply(c as Control)
