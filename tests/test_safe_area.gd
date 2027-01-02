extends "res://tests/test_case.gd"

# The room beside an iPhone's notch: menus and HUD move in by what is missing, the backdrops
# still cover the whole screen, and with no notch (Android, browser) nothing moves.
# Measured on an iPhone 17's shape, 1564x720 in layout units.

const VIEW := Vector2(1564, 720)
const NOTCH := 110.0

var frame := 0
var before: Dictionary = {}


func _initialize() -> void:
	root.size = Vector2i(VIEW)
	root.content_scale_size = Vector2i(VIEW)
	root.add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())


func rects(hud: HUDController) -> Dictionary:
	var all := {}
	for c in get_nodes_in_group(SafeArea.GROUP):
		all[c] = (c as Control).get_global_rect()
	all[hud._minimap] = hud._minimap.get_global_rect()
	return all


## Buttons and labels of a page stay between the two unsafe sides.
func clear(page: Control, what: String) -> void:
	var worst := ""
	for n in page.find_children("*", "Control", true, false):
		var c := n as Control
		if not (c is Button or c is Label) or not c.is_visible_in_tree() or c.size.x <= 0.0:
			continue
		var r := c.get_global_rect()
		if r.position.x < NOTCH - 1.0 or r.end.x > VIEW.x - NOTCH + 1.0:
			worst = "%s %s" % [c.get_class(), r]
	check(worst == "", "%s keeps clear of the notch %s" % [what, worst])


func _process(_d: float) -> bool:
	frame += 1
	if frame < 20 or frame % 3 != 0:
		return false
	var hud: HUDController = root.find_children("*", "HUDController", true, false)[0]
	var safe: SafeArea = root.find_children("*", "SafeArea", true, false)[0]
	match frame / 3:
		7:
			var phone := Vector2(2622, 1206)
			check(absf(SafeArea.to_layout(phone, Rect2(186, 0, 2250, 1143), 1565.0) - 111.0) < 1.0, "a notch is turned into layout units")
			check(SafeArea.to_layout(phone, Rect2(0, 0, 2622, 1206), 1565.0) == 0.0, "no notch, no room")
			check(SafeArea.to_layout(Vector2(1206, 2622), Rect2(0, 186, 1206, 2334), 720.0) == 0.0, "nothing moves before the phone is sideways")
			check(SafeArea.side == 0.0, "off iOS there is no room to keep")
			before = rects(hud)
			SafeArea.forced = NOTCH
			safe.refresh()
			hud.show_title_screen(true, 3, 26)
		8:
			clear(hud._title_overlay, "the title")
			check(hud._title_overlay.get_global_rect().size.x >= root.get_visible_rect().size.x, "its backdrop covers the screen")
			hud.how_to.open()
		9:
			clear(hud.how_to, "How to play")
			hud.how_to.close()
			hud.match_hud.show_menu("PLUCKY WALRUS")
		10:
			clear(hud.match_hud._menu, "the friends screen")
			hud.match_hud.hide_all()
			hud.show_gameplay_hud()
			hud.match_hud._bar.visible = true
		11:
			clear(hud._gameplay_hud, "the HUD")
			clear(hud.match_hud._bar, "the match clock")
			check(absf(hud._minimap.get_global_rect().position.x - NOTCH) < 1.0, "the minimap starts where the safe part does")
			hud.power_panel.open()
			clear(hud.power_panel, "the power buttons")
			hud.power_panel.visible = false
			hud._set_map_expanded(true)
		12:
			var bd := hud._map_backdrop.get_global_rect()
			check(bd.position.x <= 0.0 and bd.end.x >= VIEW.x, "the star map dims the whole screen")
			check(absf(hud._minimap.get_global_rect().get_center().x - VIEW.x * 0.5) < 1.0, "the star map stays in the middle")
			hud._set_map_expanded(false)
			SafeArea.forced = -1.0
			safe.refresh()
		13:
			var moved := 0
			var now := rects(hud)
			for c in before:
				if not is_equal_approx((before[c] as Rect2).position.x, (now[c] as Rect2).position.x):
					moved += 1
			check(moved == 0, "without a notch everything is back where it was (%d moved)" % moved)
			done()
	return false
