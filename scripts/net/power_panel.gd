class_name PowerPanel
extends Control

## The power buttons of a match with powers (MatchPowers.LIST): under the relic counter, which
## opens them. The match goes on meanwhile, so it is small, and a tap beside it closes it.

signal power_pressed(kind: int)
signal upgrades_pressed

const PINK := Color(1.0, 0.56, 0.9)

var _cards: Array[Button] = []
var _carried_line: Label
var _banked := 0
var _carried := 0
var _rest_until := 0
var _used := false # the one conquest of this match
var _costs: Array[Label] = []
var _descs: Array[Label] = []
var _rules := MatchTuning.new()
var _faded: Array = [] # per card: what goes dim when it can't be used
var _say_until := 0


func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	gui_input.connect(func(ev: InputEvent) -> void:
		var tap := ev as InputEventMouseButton
		if tap and tap.pressed:
			visible = false)
	var card := MenuKit.card(Color(0.04, 0.1, 0.14, 0.94), Color(PINK, 0.55), 22, Vector2(14, 14))
	card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	card.offset_top = 84
	var clear := Control.new() # keeps clear of a notch
	clear.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clear.offset_right = -18
	clear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(clear)
	clear.add_child(card)
	SafeArea.hold(clear, SafeArea.Edge.RIGHT, 18)
	var rows := MenuKit.vbox(10)
	card.add_child(rows)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	rows.add_child(grid)
	for kind in MatchPowers.LIST.size():
		grid.add_child(_power_card(kind))
	_carried_line = MenuKit.label("", 17, Color(1.0, 0.94, 0.78), HORIZONTAL_ALIGNMENT_LEFT, true)
	rows.add_child(_carried_line)
	var more := MenuKit.outline(I18n.k("SHIP UPGRADES"), Vector2(0, 56), 18, Color(MenuKit.CYAN, 0.5))
	more.pressed.connect(func() -> void:
		visible = false
		upgrades_pressed.emit())
	rows.add_child(more)


func _power_card(kind: int) -> Button:
	var what: Dictionary = MatchPowers.LIST[kind]
	var b := MenuKit.outline("", Vector2(386, 118), 18, Color(PINK, 0.7))
	b.pressed.connect(func() -> void:
		if why_not(kind) != "":
			_say(why_not(kind))
			return
		visible = false
		power_pressed.emit(kind))
	var row := MenuKit.hbox(10)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 12
	row.offset_right = -14
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(58, 58)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(_draw_icon.bind(icon, kind))
	row.add_child(icon)
	var text := MenuKit.vbox(0)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)
	text.add_child(MenuKit.label(I18n.k(what["title"]), 21, Color.WHITE))
	var desc := MenuKit.label(MatchPowers.text_of(kind, _rules), 16, Color(0.78, 0.9, 0.96), HORIZONTAL_ALIGNMENT_LEFT, true)
	desc.add_theme_constant_override("line_spacing", -4)
	desc.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	text.add_child(desc)
	_descs.append(desc)
	var cost := MenuKit.label("✦ %d" % MatchPowers.cost_of(kind, _rules), 24, PINK)
	cost.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(cost)
	_costs.append(cost)
	_faded.append([icon, text])
	_cards.append(b)
	return b


func _draw_icon(c: Control, kind: int) -> void:
	var mid := c.size * 0.5
	if kind == MatchPowers.WAVE:
		for i in 3:
			c.draw_arc(mid, 9.0 + 9.0 * i, -0.9, 0.9, 20, Color(PINK, 1.0 - 0.27 * i), 3.5, true)
			c.draw_arc(mid, 9.0 + 9.0 * i, PI - 0.9, PI + 0.9, 20, Color(PINK, 1.0 - 0.27 * i), 3.5, true)
		c.draw_circle(mid, 5.0, Color.WHITE)
	elif kind == MatchPowers.GUARD:
		var shield := PackedVector2Array([Vector2(0, -25), Vector2(21, -17), Vector2(19, 6), Vector2(0, 25), Vector2(-19, 6), Vector2(-21, -17), Vector2(0, -25)])
		for i in shield.size():
			shield[i] += mid
		c.draw_polyline(shield, PINK, 3.5, true)
		c.draw_circle(mid + Vector2(0, -2), 7.0, Color.WHITE)
	elif kind == MatchPowers.JUMP:
		c.draw_arc(mid + Vector2(0, 14), 23.0, PI + 0.25, TAU - 0.45, 24, PINK, 3.5, true)
		c.draw_colored_polygon(PackedVector2Array([mid + Vector2(28, 10), mid + Vector2(10, 5), mid + Vector2(24, -8)]), PINK)
		c.draw_circle(mid + Vector2(-21, 14), 6.0, Color.WHITE)
		c.draw_arc(mid + Vector2(18, 18), 6.0, 0.0, TAU, 20, Color.WHITE, 2.5, true)
	elif kind == MatchPowers.CLEAR:
		c.draw_arc(mid, 13.0, 0.0, TAU, 28, PINK, 3.5, true)
		c.draw_circle(mid, 5.0, Color.WHITE)
		for i in 6:
			var way := Vector2.from_angle(TAU * i / 6.0 + 0.5)
			var side := way.orthogonal() * 6.0
			c.draw_colored_polygon(PackedVector2Array([mid + way * 28.0, mid + way * 19.0 + side, mid + way * 19.0 - side]), PINK)
	elif kind == MatchPowers.CONQUEST:
		c.draw_polyline(PackedVector2Array([mid + Vector2(-14, 26), mid + Vector2(-14, -26)]), Color.WHITE, 4.0, true)
		c.draw_colored_polygon(PackedVector2Array([mid + Vector2(-12, -26), mid + Vector2(24, -15), mid + Vector2(-12, -3)]), PINK)
		c.draw_arc(mid + Vector2(-14, 26), 12.0, PI, TAU, 16, PINK, 3.5, true)
	else:
		for i in 12:
			var way := Vector2.from_angle(TAU * i / 12.0)
			c.draw_line(mid + way * 15.0, mid + way * (29.0 if i % 2 == 0 else 22.0), PINK, 3.5, true)
		c.draw_circle(mid, 10.0, Color.WHITE)


## This match's prices and times (MatchTuning).
func set_rules(rules: MatchTuning) -> void:
	_rules = rules


func open() -> void:
	visible = true
	for kind in _descs.size(): # the language may have changed too
		_descs[kind].text = MatchPowers.text_of(kind, _rules)
	_say_until = 0
	_refresh()
	move_to_front()


func set_purse(banked: int, carried: int) -> void:
	_banked = banked
	_carried = carried


func rest(ms: int) -> void:
	_rest_until = GameClock.msec() + ms


func set_used(used: bool) -> void:
	_used = used


## "" or what stands in the way, the same words as the server's (MatchPowers.NO_...).
func why_not(kind: int) -> String:
	if kind == MatchPowers.CONQUEST and _used:
		return MatchPowers.NO_MORE
	if _banked < MatchPowers.cost_of(kind, _rules):
		return MatchPowers.NO_RELICS
	return MatchPowers.NO_REST if GameClock.msec() < _rest_until else ""


## The words for it, here and in the game's own message.
static func words(why: String, carried: int) -> String:
	match why:
		MatchPowers.NO_MORE:
			return I18n.t("ONLY ONE CONQUEST A MATCH")
		MatchPowers.NO_REST:
			return I18n.t("POWERS NEED A FEW SECONDS OF REST")
		MatchPowers.NO_PLACE:
			return I18n.t("YOU ARE HERE")
		MatchPowers.NO_PLANETS:
			return I18n.t("NO PLANETS IN REACH TO TAKE")
		MatchPowers.NO_CLUSTER:
			return I18n.t("FLY INTO A CLUSTER FIRST")
		MatchPowers.NO_ENTRY:
			return I18n.t("THIS CLUSTER IS CLOSED FOR NOW")
	return I18n.t("TAKE YOUR RELICS TO A BEACON FIRST") if carried > 0 else I18n.t("FIND RELICS AND TAKE THEM TO A BEACON")


func _say(why: String) -> void:
	_carried_line.text = words(why, _carried)
	_carried_line.add_theme_color_override("font_color", Color(1.0, 0.7, 0.4))
	_carried_line.visible = true
	_say_until = GameClock.msec() + 2500


func can_use(kind: int) -> bool:
	return why_not(kind) == ""


func _process(_delta: float) -> void:
	if visible:
		_refresh()


## Too dear: what there is of what it takes. Resting: the seconds left.
func _refresh() -> void:
	for kind in _cards.size():
		var why := why_not(kind)
		var cost := MatchPowers.cost_of(kind, _rules)
		_costs[kind].text = "✦ %d" % cost
		if why == MatchPowers.NO_RELICS:
			_costs[kind].text = "✦ %d/%d" % [_banked, cost]
		elif why == MatchPowers.NO_REST:
			_costs[kind].text = I18n.t("%d s") % ceili((_rest_until - GameClock.msec()) / 1000.0)
		elif why == MatchPowers.NO_MORE:
			_costs[kind].text = "✓"
		_costs[kind].add_theme_color_override("font_color", PINK if why == "" else Color(1.0, 0.7, 0.4))
		_cards[kind].self_modulate.a = 1.0 if why == "" else 0.45
		for c in _faded[kind]:
			(c as Control).modulate.a = 1.0 if why == "" else 0.45
	if GameClock.msec() >= _say_until:
		_carried_line.visible = _carried > 0
		_carried_line.text = I18n.t("On board:  ✧ %d.  Take them to a beacon to use them.") % _carried
		_carried_line.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))
