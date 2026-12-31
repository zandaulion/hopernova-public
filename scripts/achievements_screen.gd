class_name AchievementsScreen
extends Control

signal closed

## Every achievement on one scrolling page: the ones closest to done first, then group by
## group. A goal with steps is one row that shows the step being worked on. Secret ones stay
## secret until earned. Two tabs: solo play and matches. Opens from the title and from the
## pause card and from the trophy button during a game.

const NEAREST := 4
const COLUMNS := 2

var source: Achievements
var _hud: HUDController
var _matches: bool = false # the tab shown
var _tabs: Array[Button] = []
var _count: Label
var _bar: ProgressBar
var _list: VBoxContainer
var _scroll: ScrollContainer


func build(hud: HUDController) -> void:
	_hud = hud
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS # it opens from the pause card too
	hud.build_modal_backdrop(self, Color(0.02, 0.06, 0.08, 0.96))
	var box := MenuKit.vbox(14)
	MenuKit.screen(self, Vector4(48, 20, 48, 0)).add_child(box)

	var head := MenuKit.hbox(20)
	box.add_child(head)
	var back := MenuKit.back_button()
	back.pressed.connect(close)
	head.add_child(back)
	var title := MenuKit.label(I18n.k("ACHIEVEMENTS"), 32, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var tabs := MenuKit.well()
	(tabs[0] as Control).custom_minimum_size.x = 340
	(tabs[0] as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tabs[0])
	for i in 2:
		var b := MenuKit.segment(I18n.k("IN MATCHES") if i == 1 else I18n.k("SOLO"), 17, 48.0)
		b.pressed.connect(_show_tab.bind(i == 1))
		(tabs[1] as Control).add_child(b)
		_tabs.append(b)
	_bar = _make_bar(MenuKit.GOLD, 12)
	_bar.custom_minimum_size.x = 180
	head.add_child(_bar)
	_count = MenuKit.label("", 24, MenuKit.GOLD)
	head.add_child(_count)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.scroll_deadzone = 12
	box.add_child(_scroll)
	_list = MenuKit.vbox(12)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	visible = false


func bind(ach: Achievements) -> void:
	source = ach


func open(matches: bool = false) -> void:
	_show_tab(matches)
	visible = true
	move_to_front()


func _show_tab(matches: bool) -> void:
	_matches = matches
	for i in _tabs.size():
		MenuKit.style_segment(_tabs[i], (i == 1) == matches)
	_fill()
	_scroll.scroll_vertical = 0


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func is_open() -> bool:
	return visible


func _fill() -> void:
	for n in _list.get_children():
		_list.remove_child(n)
		n.queue_free()
	var got := source.earned_count(_matches)
	var all := Achievements.total(_matches)
	_count.text = "%d/%d" % [got, all]
	_bar.max_value = all
	_bar.value = got

	var near := _nearest()
	if not near.is_empty():
		_add_group(I18n.k("Closest to done"), near, MenuKit.CYAN)
	for g in Achievements.GROUPS:
		if Achievements.is_match(g) != _matches:
			continue
		var ids: Array = []
		for r in Achievements.LIST:
			if r[1] == g:
				ids.append(r[0])
		_add_group(str(Achievements.GROUPS[g][0]), ids, MenuKit.GOLD)
	var end := Control.new() # room under the last row
	end.custom_minimum_size.y = 24
	_list.add_child(end)


## Goals with a count that are under way, the furthest along first.
func _nearest() -> Array:
	var under_way: Array = []
	for r in Achievements.LIST:
		var id: String = r[0]
		if Achievements.is_match(id) == _matches and r[1] != "secret" and not source.is_complete(id) and _share(id) > 0.0:
			under_way.append(id)
	under_way.sort_custom(func(a: String, b: String) -> bool: return _share(a) > _share(b))
	return under_way.slice(0, NEAREST)


## How far along the step being worked on is.
func _share(id: String) -> float:
	var steps := Achievements.steps_of(id)
	return minf(1.0, float(source.value(id)) / float(steps[mini(source.steps_done(id), steps.size() - 1)]))


func _add_group(title: String, ids: Array, col: Color) -> void:
	_list.add_child(MenuKit.label(title, 21, col))
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	_list.add_child(grid)
	for id in ids:
		grid.add_child(_row(id))
	if ids.size() % COLUMNS != 0: # keeps a lone last card at half width
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(gap)


func _row(id: String) -> Control:
	var steps := Achievements.steps_of(id)
	var done := source.steps_done(id)
	var complete := source.is_complete(id)
	var hidden := str(Achievements.row(id)[1]) == "secret" and not complete
	var step := mini(done + 1, steps.size())
	var rim := Achievements.rim_of(id, done)
	var edge: Color = Achievements.RIM_COLORS[rim]
	var card := MenuKit.card(Color(0.05, 0.13, 0.17, 0.95) if done > 0 else Color(0.04, 0.09, 0.12, 0.95),
		Color(edge, 0.6 if done > 0 else 0.22), 16, Vector2(14, 10))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := MenuKit.hbox(14)
	card.add_child(line)
	line.add_child(AchievementBadge.make(Achievements.icon_of(id), rim, 64, 0.0 if hidden else _share(id)))
	var text := MenuKit.vbox(2, BoxContainer.ALIGNMENT_CENTER)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	var bright := complete or done > 0
	var name_lbl := MenuKit.label("???" if hidden else Achievements.title_of(id, step), 18, Color.WHITE if bright else Color(MenuKit.INK, 0.85), HORIZONTAL_ALIGNMENT_LEFT, true)
	text.add_child(name_lbl)
	var goal := I18n.t("A secret: keep exploring to find it") if hidden else Achievements.goal_of(id, step)
	text.add_child(MenuKit.label(goal, 15, MenuKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, true))
	var need := int(steps[step - 1])
	if need > 1 and not complete and not hidden:
		var prog := MenuKit.hbox(10)
		var bar := _make_bar(MenuKit.CYAN, 8)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.max_value = need
		bar.value = mini(source.value(id), need)
		prog.add_child(bar)
		prog.add_child(MenuKit.label("%d/%d" % [mini(source.value(id), need), need], 13, MenuKit.CYAN))
		text.add_child(prog)
	return card


func _make_bar(col: Color, height: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = height
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	@warning_ignore("integer_division")
	var r := int(height) / 2
	bar.add_theme_stylebox_override("background", MenuKit.box(Color(0.10, 0.18, 0.22), Color(0, 0, 0, 0), r, 0))
	bar.add_theme_stylebox_override("fill", MenuKit.box(col, Color(0, 0, 0, 0), r, 0))
	return bar
