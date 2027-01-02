class_name MatchHud
extends Control

## Screens for playing with friends: the menu (host, or join with a 4-letter code), the
## lobby, the clock and scores during a match, and the results.

signal host_pressed
signal join_pressed(code: String)
## settings: {duration_s, pilots, ai_skill, goal, race_target, size, late_join, powers}
signal start_pressed(settings: Dictionary)
## The host changed a lobby setting (sent on so the others see it).
signal settings_changed(settings: Dictionary)
signal leave_pressed
signal back_pressed
signal rename_pressed
signal board_pressed
signal hangar_pressed
## The friends screen is open and would like to know the open games.
signal games_wanted
## The host opens the game to everyone, or closes it.
signal open_changed(on: bool)
signal remove_pressed(slot: int)

const DURATIONS: Array[int] = [300, 600, 900]
const GOALS: Array[String] = ["clusters", "race", "planets"]
const RACE_TARGETS: Array[int] = [3, 5, 8]
const PILOTS_MIN := 2

var _hud: HUDController
var _menu: Control
var _name_label: Label
## The code typed on the letter pad (or kept from the last game), shown in four boxes.
var _code := ""
var _code_boxes: Array[Label] = []
var _menu_status: Label
var _join_status: Label
var _joining := false # the last thing tried was joining with a code: its messages show by the code
var _host_btn: Button
var _join_btn: Button
var _jgap: Control

# Open games: the list under the code, and the choice for a new game. Hidden until the server
# says it has them.
var _games_box: VBoxContainer
var _games_list: VBoxContainer
var _games_empty: Label
var _games_on := false
var _games_wait := 0.0 # seconds until the list is asked for again
var _games_again := 15.0 # the server says how many
var _busy := false
var _who_menu: Dictionary = {} # the three places with FRIENDS ONLY / OPEN TO EVERYONE (_who_row)
var _who_lobby: Dictionary = {}
var _who_people: Dictionary = {}
var _open_wanted := false
var _open_usual := false # what the server would have a new game start with
var _open_chosen := false # the player tapped one of the two
var _open := false
var _open_ok := false

# Who is in the game: the host can send somebody away, in the lobby and in a match.
var _people: Control
var _people_list: VBoxContainer
var _people_btn: Button
var _remove_armed := -1
var _can_remove := false

var _lobby: Control
var _lobby_code_boxes: Array[Label] = []
var _link_btn: Button
var _invite_url: String = ""
var _lobby_list: GridContainer
var _lobby_count: Label
var _skill_row: HBoxContainer
var _stepper: Array[Button] = []
var _lobby_hint: Label
var _start_btn: Button
var _duration_row: HBoxContainer
var _duration_btns: Dictionary = {}
var _duration_s: int = 600
var _pilots: int = Factions.MAX
var _humans: int = 1
var _ai_skill: int = 1
var _goal: String = "planets"
var _race_target: int = 5
var _size: int = UniverseManager.SIZE_SMALL
var _late_join: bool = true
var _powers: bool = true
var _powers_ok: bool = true # false: someone here has an app from before powers
var _powers_btn: Button
var _goal_row: HBoxContainer
var _goal_btns: Dictionary = {}
var _size_row: HBoxContainer
var _size_btns: Array[Button] = []
var _late_btn: Button
var _summary: Label
var _ai_row: HBoxContainer
var _ai_count_label: Label
var _ai_skill_btns: Array[Button] = []
var _seat_args: Array = []
var _is_host: bool = false

var _bar: Control
var _clock_label: Label
var _goal_label: Label
var _away := PackedInt32Array()
var _score_list: VBoxContainer
var _score_box: VBoxContainer # the list and the +N line: takes the tap
var _more_label: Label
var _all_scores := false
var _ends_at_ms: int = 0
var _quit_btn: Button
var _quit_armed_ms: int = -100000
var _compact: bool = true
var _last_rows: Array = []
var _me_box: StyleBoxFlat
const COMPACT_ROWS := 3

var _results: Control
var _results_title: Label
var _results_list: VBoxContainer
var _results_scroll: ScrollContainer

var _pad: Control
var _pad_boxes: Array[Label] = []
var _pad_hint: Label
var _pad_letters: Dictionary = {}
var _pad_join: Button
var _pad_text := ""

var _board: Control
var _board_grid: GridContainer
var _board_status: Label
var _board_return: Control


func build(hud: HUDController) -> void:
	_hud = hud
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_menu()
	_build_pad()
	_build_lobby()
	_build_bar()
	_build_results()
	_build_board()
	_build_people()
	hide_all()


func hide_all() -> void:
	_menu.visible = false
	_pad.visible = false
	_lobby.visible = false
	_bar.visible = false
	_results.visible = false
	_board.visible = false
	_people.visible = false


# --- Menu ----------------------------------------------------------------------------

func show_menu(pilot_name: String, status: String = "") -> void:
	hide_all()
	_menu.visible = true
	if status == "":
		_set_code("") # a fresh visit starts with empty boxes
	_joining = false
	_name_label.text = I18n.t("YOU ARE  %s") % pilot_name
	set_status(status)
	set_busy(false)
	# A game starts for friends only, except where the server says otherwise (a home network's).
	_open_chosen = false
	_set_usual_open(_open_usual)
	_games_wait = 0.3 # an invite link goes first


## The server's usual choice, until the player makes one. The screen shows it before START!.
func _set_usual_open(on: bool) -> void:
	_open_usual = on
	if not _open_chosen:
		_open_wanted = on
		_show_who(_who_menu, on, true)


func is_menu_open() -> bool:
	return _menu.visible


## Puts the code of an invite link in the join box.
func prefill_code(code: String) -> void:
	if _code == "":
		_set_code(code)


## A temporary line under the lobby list (reconnecting…); the next lobby update replaces it.
func set_lobby_note(text: String) -> void:
	if _lobby_hint:
		_lobby_hint.text = text


func set_pilot_name(pilot_name: String) -> void:
	_name_label.text = I18n.t("YOU ARE  %s") % pilot_name


func set_status(text: String) -> void:
	_menu_status.text = "" if _joining else text
	_join_status.text = text if _joining else ""
	_join_status.visible = _join_status.text != ""


func set_busy(busy: bool) -> void:
	_busy = busy
	for b in _games_list.find_children("*", "Button", true, false):
		(b as Button).disabled = busy
	_host_btn.disabled = busy
	_join_btn.disabled = busy


func _build_menu() -> void:
	_menu = _hud.build_modal_backdrop(self, Color(0.02, 0.05, 0.07, 0.86))
	var page := MenuKit.vbox(24)
	MenuKit.screen(_menu, Vector4(56, 28, 56, 32)).add_child(page)

	# Top: back, the title, and who you are (name, new name, your ship).
	var top := MenuKit.hbox(20)
	page.add_child(top)
	var back := MenuKit.back_button()
	back.pressed.connect(func() -> void: back_pressed.emit())
	top.add_child(back)
	var titles := MenuKit.vbox(2, BoxContainer.ALIGNMENT_CENTER)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_child(MenuKit.label(I18n.k("PLAY WITH FRIENDS"), 36, Color.WHITE))
	titles.add_child(MenuKit.label(I18n.k("SAME UNIVERSE  •  AGAINST THE CLOCK  •  MOST CLUSTERS CAPTURED WINS"), 15, MenuKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, true))
	top.add_child(titles)
	var who := MenuKit.card(Color(0.04, 0.12, 0.16, 0.8), Color(MenuKit.GREEN, 0.45), 30, Vector2(18, 6))
	who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(who)
	var who_row := MenuKit.hbox(12)
	who.add_child(who_row)
	_name_label = MenuKit.label(I18n.k("YOU ARE"), 18, MenuKit.INK)
	who_row.add_child(_name_label)
	var rename := MenuKit.outline("", Vector2(48, 48), 18, Color(MenuKit.INK, 0.25))
	var re_icon := MenuIcon.make(MenuIcon.Kind.REFRESH, MenuKit.INK, 24, 2.4)
	re_icon.set_anchors_preset(Control.PRESET_CENTER)
	re_icon.offset_left = -12
	re_icon.offset_top = -12
	re_icon.offset_right = 12
	re_icon.offset_bottom = 12
	rename.add_child(re_icon)
	rename.tooltip_text = I18n.k("↻ NEW NAME")
	rename.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rename.pressed.connect(func() -> void: rename_pressed.emit())
	who_row.add_child(rename)
	var ship := MenuKit.outline(I18n.k("YOUR SHIP"), Vector2(0, 52), 16, Color(MenuKit.GREEN, 0.6))
	ship.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ship.pressed.connect(func() -> void: hangar_pressed.emit())
	who_row.add_child(ship)
	_hud.add_look_button(ship)

	# Two cards: start a game, or join one with its code.
	var cards := MenuKit.hbox(28)
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(cards)

	var host := MenuKit.card(Color(0.17, 0.12, 0.03, 0.86), Color(MenuKit.GOLD, 0.7), 28, Vector2(32, 26))
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.size_flags_stretch_ratio = 1.0
	cards.add_child(host)
	var hcol := MenuKit.vbox(14)
	host.add_child(hcol)
	hcol.add_child(MenuKit.label(I18n.k("★ START A NEW GAME"), 30, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, true))
	hcol.add_child(MenuKit.label(I18n.k("YOU CHOOSE THE UNIVERSE AND THE RULES. YOUR FRIENDS JOIN WITH THE CODE YOU GET."), 18, Color(0.91, 0.85, 0.69), HORIZONTAL_ALIGNMENT_LEFT, true))
	var hgap := Control.new()
	hgap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hcol.add_child(hgap)
	_who_menu = _who_row(func(on: bool) -> void:
		_open_wanted = on
		_open_chosen = true
		_show_who(_who_menu, on, true))
	hcol.add_child(_who_menu["box"])
	_host_btn = MenuKit.solid(I18n.k("START!"), Vector2(0, 88), 28)
	_host_btn.pressed.connect(func() -> void: host_pressed.emit())
	hcol.add_child(_host_btn)

	var join := MenuKit.card(Color(0.04, 0.14, 0.2, 0.86), Color(MenuKit.CYAN, 0.65), 28, Vector2(32, 26))
	join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.add_child(join)
	var jcol := MenuKit.vbox(14)
	join.add_child(jcol)
	var jtitle := MenuKit.hbox(14)
	jtitle.add_child(MenuIcon.make(MenuIcon.Kind.KEY, MenuKit.CYAN, 40, 2.6))
	var jt := MenuKit.label(I18n.k("JOIN WITH CODE"), 30, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, true)
	jt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jtitle.add_child(jt)
	jcol.add_child(jtitle)
	jcol.add_child(MenuKit.label(I18n.k("YOUR FRIEND SEES 4 LETTERS. TAP THE BOXES AND TYPE THEM."), 18, Color(0.73, 0.86, 0.91), HORIZONTAL_ALIGNMENT_LEFT, true))
	# The four boxes open the letter pad: never the phone's keyboard.
	var boxes_row := MenuKit.hbox(14)
	boxes_row.layout_direction = Control.LAYOUT_DIRECTION_LTR # codes read left to right everywhere
	for i in range(4):
		var lb := MenuKit.letter_box(Vector2(0, 84), 46)
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		boxes_row.add_child(lb)
		_code_boxes.append(lb)
	var boxes := MenuKit.tap_card(boxes_row, Vector2(0, 0))
	(boxes[1] as Button).flat = true
	(boxes[1] as Button).pressed.connect(_open_pad)
	jcol.add_child(boxes[0])
	# What went wrong with the code, right under it.
	_join_status = MenuKit.label("", 18, Color(1.0, 0.7, 0.45), HORIZONTAL_ALIGNMENT_CENTER, true)
	_join_status.visible = false
	jcol.add_child(_join_status)
	_games_box = MenuKit.vbox(8)
	_games_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	jcol.add_child(_games_box)
	_games_box.add_child(MenuKit.label(I18n.k("OPEN GAMES"), 17, MenuKit.CYAN))
	_games_empty = MenuKit.label(I18n.k("NO OPEN GAMES. START ONE AND OTHERS CAN JOIN."), 17, MenuKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, true)
	_games_box.add_child(_games_empty)
	var gscroll := ScrollContainer.new()
	gscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	gscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_games_box.add_child(gscroll)
	_games_list = MenuKit.vbox(8)
	_games_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gscroll.add_child(_games_list)
	_jgap = Control.new()
	_jgap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	jcol.add_child(_jgap)
	_join_btn = MenuKit.solid(I18n.k("JOIN"), Vector2(0, 88), 28, MenuKit.CYAN, MenuKit.CYAN_SHADE, MenuKit.CYAN_INK)
	_join_btn.pressed.connect(_emit_join)
	jcol.add_child(_join_btn)

	join_pressed.connect(func(_c: String) -> void: _joining = true)
	host_pressed.connect(func() -> void: _joining = false)

	# Under the cards: what went wrong (the connection…), and the leaderboard.
	var bottom := MenuKit.hbox(20, BoxContainer.ALIGNMENT_CENTER)
	page.add_child(bottom)
	_menu_status = MenuKit.label("", 18, Color(1.0, 0.7, 0.45), HORIZONTAL_ALIGNMENT_RIGHT, true)
	_menu_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_menu_status)
	var board := MenuKit.outline(I18n.k("★ LEADERBOARD"), Vector2(0, 52), 17, Color(MenuKit.GOLD, 0.5))
	board.add_theme_color_override("font_color", Color(0.95, 0.84, 0.54))
	board.pressed.connect(func() -> void:
		_board_return = _menu
		set_status("")
		_joining = false
		board_pressed.emit())
	bottom.add_child(board)
	var balance := Control.new()
	balance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(balance)
	_set_code("")
	show_games({})


## The open games from the server (Net.games_received). {}: it could not be asked, so the list
## stays as it was, or hidden.
func show_games(info: Dictionary) -> void:
	_games_wait = _games_again
	if info.has("on"):
		_games_on = bool(info["on"])
		_set_usual_open(_games_on and bool(info.get("usual", false)))
		_games_again = clampf(float(info.get("again_s", 15)), 5.0, 600.0)
		_games_wait = _games_again
		for c in _games_list.get_children():
			_games_list.remove_child(c)
			c.queue_free()
		for g in info.get("games", []):
			if g is Dictionary and MatchServer.is_code(str(g.get("code", ""))):
				_games_list.add_child(_game_row(g))
	_games_empty.visible = _games_list.get_child_count() == 0
	_games_box.visible = _games_on
	(_who_menu["box"] as Control).visible = _games_on
	_fit_join()


## With the list there, JOIN shows only for a code that is filled in (the pad has its own).
func _fit_join() -> void:
	_jgap.visible = not _games_on
	_join_btn.visible = not _games_on or _code.length() == 4


func _game_row(g: Dictionary) -> Control:
	var code := str(g["code"])
	var card := MenuKit.card(Color(0.02, 0.06, 0.09, 0.8), Color(MenuKit.CYAN, 0.3), 14, Vector2(14, 5))
	var row := MenuKit.hbox(14)
	card.add_child(row)
	row.add_child(MenuKit.label(code, 23, Color.WHITE))
	var text := MenuKit.vbox(0, BoxContainer.ALIGNMENT_CENTER)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	var size_id := clampi(int(g.get("size", 0)), 0, UniverseManager.SIZE_NAMES.size() - 1)
	var when := I18n.t("WAITING TO START")
	if bool(g.get("playing", false)):
		when = I18n.t("%d MIN LEFT") % maxi(1, int(g.get("left_s", 0)) / 60)
	for line in [[goal_text(str(g.get("goal", "")), int(g.get("race_target", 0))) + "  •  " + I18n.t(UniverseManager.SIZE_NAMES[size_id]), 15, MenuKit.INK],
			[I18n.t("PEOPLE: %d") % int(g.get("people", 1)) + "  •  " + when, 14, MenuKit.MUTED]]:
		var l := MenuKit.label(line[0], line[1], line[2])
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text = true
		text.add_child(l)
	var join := MenuKit.solid(I18n.t("JOIN"), Vector2(104, 48), 17, MenuKit.CYAN, MenuKit.CYAN_SHADE, MenuKit.CYAN_INK)
	join.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	join.disabled = _busy
	join.pressed.connect(func() -> void:
		_set_code(code)
		_games_wait = minf(_games_wait, 3.0) # if it is gone, the list soon knows too
		join_pressed.emit(code))
	row.add_child(join)
	return card


## FRIENDS ONLY | OPEN TO EVERYONE, and a line on what the second one means.
func _who_row(chosen: Callable) -> Dictionary:
	var box := MenuKit.vbox(6)
	var w: Array = MenuKit.well(4)
	box.add_child(w[0])
	var friends := MenuKit.segment(I18n.k("FRIENDS ONLY"), 15)
	var everyone := MenuKit.segment(I18n.k("OPEN TO EVERYONE"), 15)
	friends.pressed.connect(func() -> void: chosen.call(false))
	everyone.pressed.connect(func() -> void: chosen.call(true))
	w[1].add_child(friends)
	w[1].add_child(everyone)
	var note := MenuKit.label(I18n.k("EVERYONE SEES IT IN THE LIST OF OPEN GAMES AND CAN JOIN."), 14, MenuKit.GOLD, HORIZONTAL_ALIGNMENT_LEFT, true)
	box.add_child(note)
	return {"box": box, "friends": friends, "everyone": everyone, "note": note}


func _show_who(who: Dictionary, on: bool, mine: bool) -> void:
	_segment(who["friends"], not on, not mine)
	_segment(who["everyone"], on, not mine)
	(who["note"] as Control).visible = on


## Whether the game about to start is for everyone (the choice on the friends screen).
func wants_open() -> bool:
	return _games_on and _open_wanted


func _set_code(code: String) -> void:
	_code = code.strip_edges().to_upper().left(4)
	for i in range(_code_boxes.size()):
		MenuKit.set_letter_box(_code_boxes[i], _code[i] if i < _code.length() else "", i == _code.length(), MenuKit.CYAN)
	_fit_join()


func _emit_join() -> void:
	if _code.length() != 4:
		_open_pad()
		return
	join_pressed.emit(_code)


# --- Letter pad (phones, tablets and browsers on touch screens) ------------------------

## Codes alternate consonant and vowel (MatchServer), so the pad lights only the letters
## that can come next. Every device joins with the pad: it is easier than a phone's
## keyboard, and a real keyboard types on it too (_input).
static func _wants_pad() -> bool:
	return true


func _build_pad() -> void:
	_pad = _hud.build_modal_backdrop(self, Color(0.02, 0.05, 0.07, 0.9))
	var page := MenuKit.vbox(20)
	MenuKit.screen(_pad, Vector4(56, 28, 56, 36)).add_child(page)

	var top := MenuKit.hbox(20)
	page.add_child(top)
	var back := MenuKit.back_button()
	back.pressed.connect(func() -> void: _close_pad(false))
	top.add_child(back)
	var titles := MenuKit.vbox(2, BoxContainer.ALIGNMENT_CENTER)
	titles.add_child(MenuKit.label(I18n.k("JOIN WITH CODE"), 36, Color.WHITE))
	titles.add_child(MenuKit.label(I18n.k("ENTER THE CODE"), 16, MenuKit.MUTED))
	top.add_child(titles)

	var boxes := MenuKit.hbox(18, BoxContainer.ALIGNMENT_CENTER)
	boxes.layout_direction = Control.LAYOUT_DIRECTION_LTR
	page.add_child(boxes)
	for i in range(4):
		var lb := MenuKit.letter_box(Vector2(112, 116), 60, MenuKit.GOLD)
		boxes.add_child(lb)
		_pad_boxes.append(lb)

	var keys := MenuKit.vbox(12)
	page.add_child(keys)
	var top_row := MenuKit.hbox(8)
	keys.add_child(top_row)
	for ch in MatchServer.CODE_CONSONANTS:
		top_row.add_child(_pad_key(ch))
	var low_row := MenuKit.hbox(8)
	keys.add_child(low_row)
	for ch in MatchServer.CODE_VOWELS:
		low_row.add_child(_pad_key(ch))
	var del_row := MenuKit.hbox(10, BoxContainer.ALIGNMENT_CENTER)
	del_row.add_child(MenuIcon.make(MenuIcon.Kind.DELETE, MenuKit.INK, 28, 2.4))
	del_row.add_child(MenuKit.label(I18n.k("DELETE"), 19, MenuKit.INK))
	var del := MenuKit.tap_card(del_row, Vector2(16, 0))
	(del[0] as Control).custom_minimum_size = Vector2(220, 80)
	MenuKit.style_outline(del[1], Color(MenuKit.INK, 0.3), Color(0.05, 0.13, 0.18, 0.92), 16)
	(del[1] as Button).pressed.connect(_pad_delete)
	low_row.add_child(del[0])

	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(gap)
	var actions := MenuKit.hbox(20)
	page.add_child(actions)
	_pad_hint = MenuKit.label("", 17, MenuKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, true)
	_pad_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(_pad_hint)
	_pad_join = MenuKit.solid(I18n.k("JOIN"), Vector2(360, 84), 30, MenuKit.CYAN, MenuKit.CYAN_SHADE, MenuKit.CYAN_INK)
	_pad_join.pressed.connect(func() -> void: _close_pad(true))
	actions.add_child(_pad_join)


func _pad_key(ch: String) -> Button:
	var b := MenuKit.outline(ch, Vector2(0, 80), 30, Color(MenuKit.CYAN, 0.55))
	MenuKit.style_outline(b, Color(MenuKit.CYAN, 0.55), Color(0.05, 0.16, 0.21, 0.95), 16)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var letter: String = ch
	b.pressed.connect(func() -> void: _pad_type(letter))
	_pad_letters[ch] = b
	return b


## A switched-off pad button keeps its pill and is only dimmed (by _pad_refresh).
func _keep_shape_when_off(b: Button) -> void:
	b.add_theme_stylebox_override("disabled", b.get_theme_stylebox("normal"))
	b.add_theme_color_override("font_disabled_color", Color(0.98, 0.98, 1.0))


## Always starts empty: deleting an old code letter by letter is a chore.
func _open_pad() -> void:
	_pad_text = ""
	if _joining:
		set_status("") # a new try
	_pad_refresh()
	_menu.visible = false
	_pad.visible = true


func _close_pad(join: bool) -> void:
	_pad.visible = false
	_menu.visible = true
	if join or _pad_text != "":
		_set_code(_pad_text)
	if join:
		_emit_join()


func _pad_type(letter: String) -> void:
	var b: Button = _pad_letters.get(letter)
	if b == null or b.disabled:
		return
	_pad_text += letter
	_pad_refresh()


func _pad_delete() -> void:
	_pad_text = _pad_text.left(-1) if _pad_text.length() > 0 else ""
	_pad_refresh()


func _pad_refresh() -> void:
	for i in range(_pad_boxes.size()):
		MenuKit.set_letter_box(_pad_boxes[i], _pad_text[i] if i < _pad_text.length() else "", i == _pad_text.length(), MenuKit.GOLD)
	var full := _pad_text.length() >= 4
	var want_vowel := _pad_text.length() % 2 == 1
	for ch in _pad_letters:
		var b: Button = _pad_letters[ch]
		b.disabled = full or MatchServer.CODE_VOWELS.contains(ch) != want_vowel
		b.modulate.a = 0.3 if b.disabled else 1.0
	_pad_join.disabled = not full
	_pad_join.modulate.a = 1.0


## Back/ESC on the friends screens (GameManager routes it): the pad closes, the
## leaderboard goes back to where it opened from, results go to the lobby, the lobby
## leaves the room, the menu goes to the title. False when none of them is open.
func back_pad() -> bool:
	if _pad != null and _pad.visible:
		_close_pad(false)
		return true
	if _people != null and _people.visible:
		_people.visible = false
		return true
	return false


func back() -> bool:
	if back_pad():
		return true
	if _board.visible:
		_board.visible = false
		if _board_return:
			_board_return.visible = true
		return true
	if _results.visible:
		_results.visible = false
		_lobby.visible = true
		return true
	if _lobby.visible:
		leave_pressed.emit()
		return true
	if _menu.visible:
		back_pressed.emit()
		return true
	return false


## A keyboard works on the pad too (a tablet with one, or a touch-screen laptop).
func _input(event: InputEvent) -> void:
	if _pad == null or not _pad.visible:
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_BACKSPACE:
			_pad_delete()
		KEY_ENTER, KEY_KP_ENTER:
			if _pad_text.length() >= 4:
				_close_pad(true)
		KEY_ESCAPE:
			_close_pad(false)
		_:
			if k.unicode > 0:
				_pad_type(char(k.unicode).to_upper())
	get_viewport().set_input_as_handled()


# --- Lobby ---------------------------------------------------------------------------

## invite_url: the link that opens this game in a browser; "" hides its button.
func show_lobby(code: String, invite_url: String = "") -> void:
	hide_all()
	_lobby.visible = true
	_invite_url = invite_url
	_link_btn.visible = invite_url != ""
	_link_btn.text = I18n.t("COPY LINK")
	for i in range(_lobby_code_boxes.size()):
		MenuKit.set_letter_box(_lobby_code_boxes[i], code[i] if i < code.length() else "", false, MenuKit.CYAN)


## A player's colour from a server row ({slot, color}); rows from an older server have
## no colour, and then the slot decides.
static func row_color(r: Dictionary) -> Color:
	var c := int(r.get("color", -1))
	if c >= 0 and c < Factions.COLORS.size():
		return Factions.COLORS[c]
	return Factions.color_of(int(r.get("slot", -1)))


## How a pilot's name reads on screen: AI pilots carry a tag.
static func display_name(p: Dictionary) -> String:
	return str(p.get("name", "")) + ("  · " + I18n.t("AI") if bool(p.get("ai", false)) else "")


func update_lobby(players: Array, host_slot: int, my_slot: int, settings: Dictionary) -> void:
	_is_host = host_slot == my_slot
	_duration_s = int(settings.get("duration_s", _duration_s))
	_ai_skill = int(settings.get("ai_skill", _ai_skill))
	_goal = str(settings.get("goal", _goal))
	_race_target = int(settings.get("race_target", _race_target))
	_size = int(settings.get("size", _size))
	_late_join = bool(settings.get("late_join", _late_join))
	_powers = bool(settings.get("powers", false))
	_powers_ok = bool(settings.get("powers_ok", false))
	_open = bool(settings.get("open", false))
	# Closing stays possible after the server stopped offering open games.
	_open_ok = bool(settings.get("open_ok", false)) or _open
	_can_remove = _is_host and settings.has("open")
	(_who_lobby["box"] as Control).visible = _open_ok
	_show_who(_who_lobby, _open, _is_host)
	(_who_lobby["note"] as Control).visible = false # no room for it here; START A NEW GAME and PEOPLE have it
	var humans := 0
	for p in players:
		if not bool(p.get("ai", false)):
			humans += 1
	_humans = humans
	_pilots = int(settings.get("pilots", humans + int(settings.get("ai_count", _pilots - humans))))
	_seat_args = [players, host_slot, my_slot]
	_fill_seats(players, host_slot, my_slot)
	_fill_people()
	_summary.text = settings_summary()
	_ai_count_label.text = str(_pilots)
	for b in _stepper:
		b.visible = _is_host
	_refresh_stepper()
	_start_btn.visible = _is_host
	_start_btn.disabled = players.size() < 1
	_lobby_hint.text = I18n.t("PRESS START WHEN EVERYONE IS IN") if _is_host else I18n.t("WAITING FOR THE HOST TO START…")
	if _powers and not _powers_ok:
		_lobby_hint.text = I18n.t("NO POWERS: SOMEONE HERE HAS AN OLDER HOPERNOVA")
	_refresh_duration_buttons()


## One card per pilot: the people in the room, then dashed cards for the AI pilots that
## fill the free spots at start (a friend who joins late takes one of them).
func _fill_seats(players: Array, host_slot: int, my_slot: int) -> void:
	for c in _lobby_list.get_children():
		c.queue_free()
	var ai_seats := clampi(_pilots - players.size(), 0, Factions.MAX - players.size())
	var compact := players.size() + ai_seats > 6
	var skill := I18n.t(MatchBot.SKILL_NAMES[clampi(_ai_skill, 0, 2)])
	var used: Array[int] = []
	for p in players:
		var slot := int(p["slot"])
		used.append(int(p.get("color", slot)))
		var badge: Array[String] = []
		if bool(p.get("ai", false)):
			badge.append(I18n.t("AI") + " · " + skill)
		else:
			if slot == my_slot:
				badge.append(I18n.t("YOU"))
			if slot == host_slot:
				badge.append(I18n.t("HOST"))
			if badge.is_empty():
				badge.append(I18n.t("FRIEND"))
		if not bool(p.get("online", true)):
			badge.append(I18n.t("AWAY"))
		_lobby_list.add_child(_seat_card(str(p.get("ship", ShipCatalog.DEFAULT)), row_color(p),
			str(p.get("name", "")), " · ".join(badge), slot == my_slot, false, compact,
			_can_remove and slot != my_slot and not bool(p.get("ai", false))))
	var next_color := 0
	for i in range(ai_seats):
		# Colour 4 is violet: kept off the menus (the screens avoid purple).
		while (next_color in used or next_color == 4) and next_color < Factions.COLORS.size() - 1:
			next_color += 1
		used.append(next_color)
		_lobby_list.add_child(_seat_card(ShipCatalog.DEFAULT, Factions.COLORS[next_color],
			I18n.t("AI"), skill, false, true, compact))
	_lobby_list.add_theme_constant_override("v_separation", 10 if compact else 14)


## tools/web/copy.js on the web, where only the page itself may copy; null elsewhere.
func _page_copy():
	return JavaScriptBridge.get_interface("hopernovaCopy") if OS.has_feature("web") else null


func _copy_link() -> void:
	var page = _page_copy()
	if page == null:
		DisplayServer.clipboard_set(_invite_url)
	else:
		page.arm(_invite_url)
		var give_up := Time.get_ticks_msec() + 2000
		while str(page.state) != "ok":
			if Time.get_ticks_msec() > give_up:
				return
			if not _link_btn.button_pressed:
				page.now() # the finger was up before the game saw it go down
			await get_tree().process_frame
	_link_btn.text = I18n.t("LINK COPIED")


func _seat_card(ship: String, col: Color, pilot_name: String, badge: String, mine: bool, ai_seat: bool, compact: bool, removable := false) -> Control:
	var c := PanelContainer.new()
	var sb := MenuKit.box(Color(0.05, 0.13, 0.18, 0.45 if ai_seat else 0.88),
		Color(MenuKit.GOLD, 0.75) if mine else Color(MenuKit.INK, 0.2 if ai_seat else 0.16),
		16 if compact else 20, 2, Vector2(14 if compact else 18, 6))
	c.add_theme_stylebox_override("panel", sb)
	c.custom_minimum_size = Vector2(0, 76 if compact else 124)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := MenuKit.hbox(10 if compact else 14)
	c.add_child(row)
	var icon := ShipCatalog.icon_rect(ship, col, 30 if compact else 40)
	icon.modulate.a = 0.75 if ai_seat else 1.0
	row.add_child(icon)
	var text := MenuKit.vbox(4, BoxContainer.ALIGNMENT_CENTER)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	var n := MenuKit.label(pilot_name, 15 if compact else 18, Color(0.72, 0.81, 0.85) if ai_seat else MenuKit.INK)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.max_lines_visible = 2
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.add_child(n)
	var tag := MenuKit.label(badge, 11 if compact else 13, Color(0.95, 0.84, 0.54) if mine else Color(0.81, 0.9, 0.94))
	tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tag.add_theme_stylebox_override("normal", MenuKit.box(Color(MenuKit.GOLD, 0.2) if mine else Color(1, 1, 1, 0.1), Color(0, 0, 0, 0), 10, 0, Vector2(8, 2)))
	text.add_child(tag)
	if removable:
		var x := MenuKit.outline("✕", Vector2(44, 44), 17, Color(MenuKit.INK, 0.3))
		x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		x.tooltip_text = I18n.k("REMOVE")
		x.pressed.connect(open_people)
		row.add_child(x)
	return c


# --- Who is in the game ----------------------------------------------------------------

func open_people() -> void:
	_remove_armed = -1
	_fill_people()
	_people.visible = true


func _build_people() -> void:
	_people = _hud.build_modal_backdrop(self, Color(0.02, 0.05, 0.07, 0.97))
	var page := MenuKit.vbox(20)
	MenuKit.screen(_people, Vector4(56, 28, 56, 32)).add_child(page)
	var top := MenuKit.hbox(20)
	page.add_child(top)
	var back_btn := MenuKit.back_button()
	back_btn.pressed.connect(func() -> void: _people.visible = false)
	top.add_child(back_btn)
	top.add_child(MenuKit.label(I18n.k("PEOPLE IN THIS GAME"), 34, Color.WHITE))
	_who_people = _who_row(func(on: bool) -> void: open_changed.emit(on))
	page.add_child(_who_people["box"])
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(scroll)
	_people_list = MenuKit.vbox(10)
	_people_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_people_list)


## Only the host sees this screen; whoever stops being it is sent back to the game.
func _fill_people() -> void:
	_people_btn.visible = _can_remove and (_open_ok or _humans > 1)
	if not _can_remove:
		_people.visible = false
	(_who_people["box"] as Control).visible = _open_ok
	_show_who(_who_people, _open, true)
	for c in _people_list.get_children():
		_people_list.remove_child(c)
		c.queue_free()
	for p in (_seat_args[0] if not _seat_args.is_empty() else []):
		var slot := int(p["slot"])
		if bool(p.get("ai", false)) or slot == int(_seat_args[2]):
			continue
		var card := MenuKit.card(Color(0.05, 0.13, 0.18, 0.88), Color(MenuKit.INK, 0.16), 16, Vector2(18, 8))
		var row := MenuKit.hbox(16)
		card.add_child(row)
		row.add_child(ShipCatalog.icon_rect(str(p.get("ship", ShipCatalog.DEFAULT)), row_color(p), 40))
		var who := MenuKit.label(str(p.get("name", "")), 20, MenuKit.INK)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(who)
		if not bool(p.get("online", true)):
			row.add_child(MenuKit.label(I18n.t("AWAY"), 15, MenuKit.MUTED))
		# Two taps, so a stray touch sends nobody away.
		var armed := _remove_armed == slot
		var b := MenuKit.outline(I18n.t("TAP AGAIN") if armed else I18n.t("REMOVE"), Vector2(200, 52), 17,
			MenuKit.GOLD if armed else Color(MenuKit.INK, 0.35))
		b.pressed.connect(func() -> void:
			if _remove_armed == slot:
				_remove_armed = -1
				remove_pressed.emit(slot)
			else:
				_remove_armed = slot
			_fill_people())
		row.add_child(b)
		_people_list.add_child(card)
	if _people_list.get_child_count() == 0:
		_people_list.add_child(MenuKit.label(I18n.t("NOBODY ELSE IS HERE YET"), 18, MenuKit.MUTED))


func _build_lobby() -> void:
	_lobby = _hud.build_modal_backdrop(self, Color(0.02, 0.05, 0.07, 0.86))
	var page := MenuKit.vbox(24)
	MenuKit.screen(_lobby, Vector4(48, 28, 48, 32)).add_child(page)

	# Top: leave, the code to tell your friends, how many pilots.
	var top := MenuKit.hbox(20)
	page.add_child(top)
	var leave := MenuKit.back_button()
	leave.tooltip_text = I18n.k("LEAVE")
	leave.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	leave.pressed.connect(func() -> void: leave_pressed.emit())
	top.add_child(leave)
	var tell := MenuKit.label(I18n.k("TELL YOUR FRIENDS THIS CODE"), 16, MenuKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, true)
	tell.custom_minimum_size = Vector2(210, 0)
	top.add_child(tell)
	var code_row := MenuKit.hbox(8)
	code_row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	top.add_child(code_row)
	for i in range(4):
		var lb := MenuKit.letter_box(Vector2(58, 68), 42)
		code_row.add_child(lb)
		_lobby_code_boxes.append(lb)
	_link_btn = _button(I18n.k("COPY LINK"), Vector2(150, 56), 18, MenuKit.CYAN, Color(0.04, 0.16, 0.2, 0.95))
	_link_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_link_btn.visible = false
	_link_btn.button_down.connect(_copy_link)
	top.add_child(_link_btn)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_lobby_count = MenuKit.label("", 18, Color(0.81, 0.9, 0.94), HORIZONTAL_ALIGNMENT_RIGHT)
	top.add_child(_lobby_count)

	var body := MenuKit.hbox(28)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)
	_lobby_list = GridContainer.new()
	_lobby_list.columns = 2
	_lobby_list.custom_minimum_size = Vector2(500, 0)
	_lobby_list.add_theme_constant_override("h_separation", 14)
	_lobby_list.add_theme_constant_override("v_separation", 14)
	_lobby_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_lobby_list)

	# The settings, in one panel. The host taps them; the others see them, greyed.
	var panel := MenuKit.card(Color(0.04, 0.12, 0.16, 0.78), Color(MenuKit.INK, 0.14), 24, Vector2(22, 18))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(panel)
	var rows := MenuKit.vbox(16)
	panel.add_child(rows)

	_who_lobby = _who_row(func(on: bool) -> void: open_changed.emit(on))
	rows.add_child(_who_lobby["box"])

	# Goal. Tapping FIRST TO N again steps N (3, 5, 8).
	_goal_row = _setting_row(rows, I18n.k("GOAL:"))
	for g in GOALS:
		var gb := MenuKit.segment("", 15)
		var goal: String = g
		gb.pressed.connect(func() -> void:
			if goal == "race" and _goal == "race":
				_race_target = RACE_TARGETS[(RACE_TARGETS.find(_race_target) + 1) % RACE_TARGETS.size()]
			_goal = goal
			_refresh_duration_buttons()
			_settings_changed())
		_goal_row.add_child(gb)
		_goal_btns[g] = gb

	_size_row = _setting_row(rows, I18n.k("UNIVERSE:"))
	for i in UniverseManager.SIZE_ORDER:
		var zb := MenuKit.segment(I18n.t(UniverseManager.SIZE_NAMES[i]), 15)
		var size_id := i
		zb.pressed.connect(func() -> void:
			_size = size_id
			_refresh_duration_buttons()
			_settings_changed())
		_size_row.add_child(zb)
		_size_btns.append(zb)

	_duration_row = _setting_row(rows, I18n.k("MATCH:"))
	for d in DURATIONS:
		var b := MenuKit.segment(I18n.t("%d MIN") % (d / 60), 15)
		b.pressed.connect(func() -> void:
			_duration_s = d
			_refresh_duration_buttons()
			_settings_changed())
		_duration_row.add_child(b)
		_duration_btns[d] = b
	_late_btn = MenuKit.segment("", 13)
	_late_btn.size_flags_stretch_ratio = 1.6
	_late_btn.pressed.connect(func() -> void:
		_late_join = not _late_join
		_refresh_duration_buttons()
		_settings_changed())
	_duration_row.add_child(_late_btn)
	_powers_btn = MenuKit.segment("", 13)
	_powers_btn.size_flags_stretch_ratio = 1.6
	_powers_btn.pressed.connect(func() -> void:
		_powers = not _powers
		_refresh_duration_buttons()
		_settings_changed())
	_duration_row.add_child(_powers_btn)

	# Pilots in the match (people + AI; AI fill the free spots at start), and how good the AI are.
	var pilots_parent := _setting_row(rows, I18n.k("PILOTS:"), true)
	var step: Array = MenuKit.well(6)
	pilots_parent.add_child(step[0])
	var minus := MenuKit.outline("−", Vector2(52, 52), 24, Color(0, 0, 0, 0))
	MenuKit.style_outline(minus, Color(0, 0, 0, 0), Color(1, 1, 1, 0.1), 12)
	minus.pressed.connect(func() -> void: _set_ai(_pilots - 1, _ai_skill))
	step[1].add_child(minus)
	_ai_count_label = MenuKit.label("4", 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_ai_count_label.custom_minimum_size = Vector2(40, 0)
	step[1].add_child(_ai_count_label)
	var plus := MenuKit.outline("+", Vector2(52, 52), 24, Color(0, 0, 0, 0))
	MenuKit.style_outline(plus, Color(0, 0, 0, 0), Color(1, 1, 1, 0.1), 12)
	plus.pressed.connect(func() -> void: _set_ai(_pilots + 1, _ai_skill))
	step[1].add_child(plus)
	_stepper = [minus, plus]
	for b in _stepper:
		_keep_shape_when_off(b)
	var skills: Array = MenuKit.well(4)
	(skills[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pilots_parent.add_child(skills[0])
	_ai_row = skills[1]
	for i in range(MatchBot.SKILL_NAMES.size()):
		var sb := MenuKit.segment(MatchBot.SKILL_NAMES[i], 15)
		var level := i
		sb.pressed.connect(func() -> void: _set_ai(_pilots, level))
		_ai_row.add_child(sb)
		_ai_skill_btns.append(sb)

	# Kept for the players who are not the host (and for tests): the settings in one line.
	_summary = MenuKit.label("", 15, MenuKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, true)
	_summary.visible = false
	rows.add_child(_summary)

	var bottom := MenuKit.hbox(20)
	page.add_child(bottom)
	var ship := MenuKit.outline(I18n.k("YOUR SHIP"), Vector2(0, 60), 17, Color(MenuKit.GREEN, 0.5))
	ship.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ship.pressed.connect(func() -> void: hangar_pressed.emit())
	bottom.add_child(ship)
	_hud.add_look_button(ship)
	_lobby_hint = MenuKit.label("", 17, MenuKit.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_lobby_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_lobby_hint)
	_start_btn = MenuKit.solid(I18n.k("START!"), Vector2(340, 88), 34)
	_start_btn.pressed.connect(func() -> void: start_pressed.emit(settings()))
	bottom.add_child(_start_btn)
	# START! glows softly while it waits.
	var glow := _start_btn.get_theme_stylebox("normal") as StyleBoxFlat
	glow.shadow_color = Color(MenuKit.GOLD, 0.0)
	glow.shadow_size = 26
	var tw := _start_btn.create_tween().set_loops()
	tw.tween_property(glow, "shadow_color", Color(MenuKit.GOLD, 0.5), 1.4).set_trans(Tween.TRANS_SINE)
	tw.tween_property(glow, "shadow_color", Color(MenuKit.GOLD, 0.0), 1.4).set_trans(Tween.TRANS_SINE)


## A settings row: its name, then a dark well of choices. Returns the row for the choices
## (or, with `bare`, the row itself, for the pilots stepper and the AI levels).
func _setting_row(parent: Control, title: String, bare := false) -> HBoxContainer:
	var row := MenuKit.hbox(12)
	parent.add_child(row)
	var name_lbl := MenuKit.label(title, 14, MenuKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, true)
	name_lbl.custom_minimum_size = Vector2(104, 0)
	row.add_child(name_lbl)
	if bare:
		return row
	var w: Array = MenuKit.well(4)
	(w[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(w[0])
	return w[1]


## − and + are dimmed where they can go no further: at the people already in, and at the most pilots.
func _refresh_stepper() -> void:
	_stepper[0].disabled = _pilots <= maxi(PILOTS_MIN, _humans)
	_stepper[1].disabled = _pilots >= Factions.MAX
	for b in _stepper:
		b.modulate.a = 0.3 if b.disabled else 1.0


func _set_ai(pilots: int, skill: int) -> void:
	_pilots = clampi(pilots, maxi(PILOTS_MIN, _humans), Factions.MAX)
	_ai_skill = clampi(skill, 0, MatchBot.SKILL_NAMES.size() - 1)
	_ai_count_label.text = str(_pilots)
	_refresh_stepper()
	if not _seat_args.is_empty():
		_fill_seats(_seat_args[0], _seat_args[1], _seat_args[2])
	_refresh_duration_buttons()
	_settings_changed()


func _settings_changed() -> void:
	settings_changed.emit(settings())


## What the host has picked, as the server wants it.
func settings() -> Dictionary:
	return {"duration_s": _duration_s, "pilots": _pilots, "ai_skill": _ai_skill, "goal": _goal,
		"race_target": _race_target, "size": _size, "late_join": _late_join, "powers": _powers}


## The settings a new game starts with: the last ones this player chose, over the server's usual
## ones (`usual`, none from an older server), over these. What is of the wrong kind is skipped.
static func starting_settings(saved: Dictionary, usual: Variant = null) -> Dictionary:
	var out := {"duration_s": 600, "pilots": Factions.MAX, "ai_skill": 1, "goal": "planets",
		"race_target": 5, "size": UniverseManager.SIZE_SMALL, "late_join": true, "powers": true}
	for from: Dictionary in [usual if usual is Dictionary else {}, saved]:
		for key in out:
			if from.has(key) and typeof(from[key]) == typeof(out[key]):
				out[key] = from[key]
	return out


## A micro universe has only 2 clusters, so FIRST TO N is at most 2 there (as the server plays it).
func _shown_race_target() -> int:
	return mini(_race_target, 2) if _size == UniverseManager.SIZE_MICRO else _race_target


## A goal as it reads on a button or in the summary.
static func goal_text(goal: String, race_target: int) -> String:
	match goal:
		"race": return I18n.t("FIRST TO %d ★") % race_target
		"planets": return I18n.t("MOST PLANETS")
	return I18n.t("MOST CLUSTERS")


## One line for the players who are not the host: what the match will be.
func settings_summary() -> String:
	var parts: Array[String] = [goal_text(_goal, _shown_race_target()),
		I18n.t("UNIVERSE:") + " " + I18n.t(UniverseManager.SIZE_NAMES[clampi(_size, 0, UniverseManager.SIZE_NAMES.size() - 1)]),
		I18n.t("%d MIN") % (_duration_s / 60),
		I18n.t("PILOTS:") + " %d" % _pilots,
		I18n.t("LATE JOIN: ON") if _late_join else I18n.t("LATE JOIN: OFF"),
		I18n.t("POWERS: ON") if _powers and _powers_ok else I18n.t("POWERS: OFF")]
	# Each item stays on one line; the line breaks only between them.
	for i in range(parts.size()):
		parts[i] = parts[i].replace(" ", "\u00a0")
	return "  •  ".join(parts)


func _refresh_duration_buttons() -> void:
	var ro := not _is_host
	for g in _goal_btns.keys():
		var gb: Button = _goal_btns[g]
		gb.text = goal_text(g, _shown_race_target())
		_segment(gb, g == _goal, ro)
	for i in range(_size_btns.size()):
		var id: int = UniverseManager.SIZE_ORDER[i]
		_size_btns[i].text = I18n.t(UniverseManager.SIZE_NAMES[id])
		_segment(_size_btns[i], id == _size, ro)
	if _late_btn:
		_late_btn.text = I18n.t("LATE JOIN: ON") if _late_join else I18n.t("LATE JOIN: OFF")
		_segment(_late_btn, _late_join, ro)
		var on := _powers and _powers_ok
		_powers_btn.text = I18n.t("POWERS: ON") if on else I18n.t("POWERS: OFF")
		_segment(_powers_btn, on, ro or not _powers_ok)
	for i in range(_ai_skill_btns.size()):
		_segment(_ai_skill_btns[i], i == _ai_skill, ro)
	for d in _duration_btns.keys():
		(_duration_btns[d] as Button).text = I18n.t("%d MIN") % (d / 60)
		_segment(_duration_btns[d], d == _duration_s, ro)
	if _lobby_count:
		var ai := maxi(0, _pilots - _humans)
		_lobby_count.text = I18n.t("PEOPLE: %d  •  AI: %d") % [_humans, ai]


func _segment(b: Button, on: bool, readonly: bool) -> void:
	MenuKit.style_segment(b, on, readonly)
	b.disabled = readonly


# --- During the match ----------------------------------------------------------------

## From the right edge of the screen to where the names begin; 0 when they don't show.
func score_list_width() -> float:
	if _bar == null or not _bar.is_visible_in_tree():
		return 0.0
	return get_viewport().get_visible_rect().size.x - _score_box.get_global_rect().position.x


func show_match_bar(remaining_ms: int) -> void:
	hide_all()
	_bar.visible = true
	_ends_at_ms = GameClock.msec() + remaining_ms


## The server's clock wins when ours has drifted (it stops while the app is in the background).
func sync_clock(server_remaining_ms: int) -> void:
	if _bar and _bar.visible and absi(remaining_ms() - server_remaining_ms) > 600:
		_ends_at_ms = GameClock.msec() + server_remaining_ms


func set_away(slots: PackedInt32Array) -> void:
	_away = slots


## The goal under the clock, e.g. "FIRST TO 5".
func set_goal(goal: String, race_target: int) -> void:
	if _goal_label:
		_goal_label.text = I18n.t("GOAL:") + " " + goal_text(goal, race_target)


func remaining_ms() -> int:
	return maxi(0, _ends_at_ms - GameClock.msec())


## rows: [{slot, name, clusters, planets}] already sorted.
## Compact HUD: a smaller clock and score list (the top three, and you if you are not
## among them).
func set_compact(on: bool) -> void:
	_compact = on
	_all_scores = not on
	if _bar == null:
		return
	_bar.offset_top = 66 if on else 84
	_clock_label.add_theme_font_size_override("font_size", HUDController.font_px(24 if on else 30))
	_quit_btn.custom_minimum_size = Vector2(120, 44) if on else Vector2(170, 56)
	_quit_btn.add_theme_font_size_override("font_size", HUDController.font_px(14 if on else 17))
	_people_btn.custom_minimum_size = Vector2(104, 44) if on else Vector2(150, 56)
	_people_btn.add_theme_font_size_override("font_size", HUDController.font_px(14 if on else 17))
	_people_btn.reset_size()
	_quit_btn.reset_size()
	for row in _score_list.get_children():
		row.queue_free()
	update_scores(_last_rows)


## rows: best first. Yours carries YOU and a box in your colour.
func update_scores(rows: Array) -> void:
	_last_rows = rows
	var shown: Array = []
	var extra := 0 # rows the small board leaves out
	for i in range(rows.size()):
		var mine := int(rows[i]["slot"]) == Factions.me
		if _all_scores or i < COMPACT_ROWS or mine:
			shown.append([i + 1, rows[i]])
		if i >= COMPACT_ROWS and not mine:
			extra += 1
	# With nothing to open or close, the board lets touches through.
	_score_box.mouse_filter = Control.MOUSE_FILTER_STOP if extra > 0 else Control.MOUSE_FILTER_IGNORE
	_more_label.visible = extra > 0
	_more_label.text = "▲" if _all_scores else "+%d ▼" % extra
	var kids: Array = []
	for k in _score_list.get_children():
		if not k.is_queued_for_deletion():
			kids.append(k)
	var size_px := 16 if _compact else 19
	for i in range(shown.size()):
		var row: HBoxContainer
		if i < kids.size():
			row = kids[i]
		else:
			row = HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_END
			row.add_theme_constant_override("separation", 8)
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(ShipCatalog.icon_rect(ShipCatalog.DEFAULT, Color.WHITE, 28 if _compact else 34))
			var l := _label("", size_px, Color.WHITE)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(l)
			_score_list.add_child(row)
		var icon := row.get_child(0) as TextureRect
		var lbl := row.get_child(1) as Label
		var rank := int(shown[i][0])
		var r: Dictionary = shown[i][1]
		var mine := int(r["slot"]) == Factions.me
		row.set_meta("slot", int(r["slot"]))
		var away := _away.has(int(r["slot"])) and not mine
		var who := display_name(r)
		if mine:
			who = I18n.t("YOU") if _compact else I18n.t("%s (YOU)") % who
		lbl.text = "%s%d. %s  ★%d  ●%d" % [I18n.t("(AWAY)") + " " if away else "", rank, who, int(r["clusters"]), int(r["planets"])]
		var col := row_color(r)
		lbl.add_theme_color_override("font_color", Color(col.r, col.g, col.b, 0.5) if away else col)
		if mine:
			if _me_box == null:
				_me_box = StyleBoxFlat.new()
				_me_box.set_corner_radius_all(10)
				_me_box.set_border_width_all(2)
				_me_box.content_margin_left = 10
				_me_box.content_margin_right = 10
			_me_box.bg_color = Color(col.r * 0.25, col.g * 0.25, col.b * 0.25, 0.75)
			_me_box.border_color = col
			lbl.add_theme_stylebox_override("normal", _me_box)
		else:
			lbl.remove_theme_stylebox_override("normal")
		icon.texture = ShipCatalog.icon_of(str(r.get("ship", ShipCatalog.DEFAULT)))
		icon.modulate = ShipCatalog.icon_tint(col)
		icon.modulate.a = 0.5 if away else 1.0
	for i in range(shown.size(), kids.size()):
		kids[i].queue_free()


## A "+1" or "−1" that pops beside a pilot's score row and floats away (planets won or lost).
func pop_score(slot: int, delta: int) -> void:
	if _bar == null or not _bar.visible:
		return
	for row in _score_list.get_children():
		if row.is_queued_for_deletion() or int(row.get_meta("slot", -99)) != slot:
			continue
		var lbl := row.get_child(1) as Label
		var up := delta > 0
		var pop := _label(("+%d" if up else "-%d") % absi(delta), 24 if _compact else 28,
			Color(0.55, 1.0, 0.6) if up else Color(1.0, 0.5, 0.42))
		pop.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		pop.add_theme_constant_override("outline_size", 5)
		add_child(pop)
		var w := pop.get_minimum_size()
		var icon := row.get_child(0) as Control
		pop.position = Vector2(icon.global_position.x - w.x - 8.0, lbl.global_position.y + (lbl.size.y - w.y) * 0.5) - global_position
		pop.pivot_offset = w * 0.5
		pop.scale = Vector2(0.6, 0.6)
		var tw := pop.create_tween()
		tw.tween_property(pop, "scale", Vector2.ONE * 1.15, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(pop, "scale", Vector2.ONE, 0.1)
		tw.tween_property(pop, "position:y", pop.position.y - 26.0, 0.7).set_delay(0.5)
		tw.parallel().tween_property(pop, "modulate:a", 0.0, 0.7).set_delay(0.5)
		tw.tween_callback(pop.queue_free)
		return


func _process(delta: float) -> void:
	if _menu and _menu.visible and not _busy:
		_games_wait -= delta
		if _games_wait <= 0.0:
			_games_wait = _games_again # the answer sets it anew
			games_wanted.emit()
	if _bar and _bar.visible:
		var s := ceili(remaining_ms() / 1000.0)
		_clock_label.text = "⏱ %d:%02d" % [s / 60, s % 60]
		_clock_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35) if s <= 30 else Color(1.0, 0.94, 0.78))


func _build_bar() -> void:
	_bar = VBoxContainer.new()
	_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_bar.offset_left = -640
	_bar.offset_right = -24
	_bar.offset_top = 84
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_theme_constant_override("separation", 0)
	add_child(_bar)
	SafeArea.hold(_bar, SafeArea.Edge.RIGHT, 24)
	_clock_label = _label("⏱ 10:00", 30, Color(1.0, 0.94, 0.78))
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bar.add_child(_clock_label)
	_goal_label = _label("", 17, Color(1.0, 0.86, 0.4))
	_goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bar.add_child(_goal_label)
	_score_list = VBoxContainer.new()
	_score_list.add_theme_constant_override("separation", 0)
	_score_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A tap on the board opens it to everyone, or closes it to the best three and you.
	_score_box = VBoxContainer.new()
	_score_box.add_theme_constant_override("separation", 0)
	_score_box.size_flags_horizontal = Control.SIZE_SHRINK_END # only the names take the tap, not the sky beside them
	_score_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score_box.gui_input.connect(func(ev: InputEvent) -> void:
		var tap := ev as InputEventMouseButton
		if tap and tap.pressed and tap.button_index == MOUSE_BUTTON_LEFT:
			_all_scores = not _all_scores
			update_scores(_last_rows))
	_bar.add_child(_score_box)
	_score_box.add_child(_score_list)
	_more_label = _label("", 17, Color(0.81, 0.90, 0.95))
	_more_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_more_label.visible = false
	_score_box.add_child(_more_label)
	var leave_row := HBoxContainer.new()
	leave_row.alignment = BoxContainer.ALIGNMENT_END
	leave_row.add_theme_constant_override("separation", 10)
	_bar.add_child(leave_row)
	_quit_btn = _button(I18n.k("✕ LEAVE"), Vector2(170, 56), 17, Color(0.59, 0.72, 0.80, 0.6), Color(0.08, 0.14, 0.18, 0.75))
	_quit_btn.pressed.connect(func() -> void:
		# Two taps, so a stray touch does not end the match.
		if GameClock.msec() - _quit_armed_ms < HUDController.TAP_AGAIN_MS:
			_quit_armed_ms = -100000
			leave_pressed.emit()
		else:
			_quit_armed_ms = GameClock.msec()
			_quit_btn.text = I18n.k("TAP AGAIN")
			get_tree().create_timer(HUDController.TAP_AGAIN_MS / 1000.0).timeout.connect(func() -> void: _quit_btn.text = I18n.t("✕ LEAVE")))
	_people_btn = _button(I18n.k("PEOPLE"), Vector2(150, 56), 17, Color(0.59, 0.72, 0.80, 0.6), Color(0.08, 0.14, 0.18, 0.75))
	_people_btn.visible = false
	_people_btn.pressed.connect(open_people)
	leave_row.add_child(_people_btn)
	leave_row.add_child(_quit_btn)
	SoftGlow.attach(_bar, 0.6, Vector2(6.0, 0.0), 46) # behind the clock and scores


# --- Results -------------------------------------------------------------------------

func is_results_open() -> bool:
	return _results != null and _results.visible


func show_results(ranking: Array) -> void:
	hide_all()
	_results.visible = true
	for c in _results_list.get_children():
		c.queue_free()
	var winner_slot := int(ranking[0]["slot"]) if not ranking.is_empty() else -1
	if winner_slot == Factions.me:
		_results_title.text = I18n.k("★ YOU WIN! ★")
	elif winner_slot >= 0:
		_results_title.text = I18n.t("%s WINS!") % display_name(ranking[0])
	else:
		_results_title.text = I18n.k("MATCH OVER")
	if not ranking.is_empty():
		_add_result_row("", null, "", I18n.t("★ CLUSTERS"), I18n.t("● PLANETS"), 15, Color(0.65, 0.79, 0.84), false)
	var my_row: Control = null
	for i in range(ranking.size()):
		var r: Dictionary = ranking[i]
		var mine := int(r["slot"]) == Factions.me
		var row := _add_result_row("%d." % (i + 1),
			ShipCatalog.icon_rect(str(r.get("ship", ShipCatalog.DEFAULT)), row_color(r), 40),
			I18n.t("%s (YOU)") % display_name(r) if mine else display_name(r),
			"★ %d" % int(r["clusters"]), "● %d" % int(r["planets"]), 23, row_color(r), mine)
		if mine:
			my_row = row
	if my_row: # far down a long list, your own row still shows
		for i in 3: # the list is laid out first
			await get_tree().process_frame
		if is_instance_valid(my_row) and _results.visible:
			_results_scroll.ensure_control_visible(my_row)


## One line of the results: place, ship, name, clusters, planets, in columns. Yours sits in
## a box of your colour, like your row in the match.
func _add_result_row(place: String, icon: Control, who: String, clusters: String, planets: String, size_px: int, col: Color, mine: bool) -> Control:
	var fill := Color(col.r * 0.25, col.g * 0.25, col.b * 0.25, 0.85) if mine else Color(0, 0, 0, 0)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", MenuKit.box(fill, col if mine else Color(0, 0, 0, 0), 14, 2, Vector2(16, 2)))
	box.mouse_filter = Control.MOUSE_FILTER_PASS # a drag on it scrolls the list
	box.set_meta("mine", mine)
	_results_list.add_child(box)
	var row := MenuKit.hbox(14)
	box.add_child(row)
	var n := MenuKit.label(place, size_px, col, HORIZONTAL_ALIGNMENT_RIGHT)
	n.custom_minimum_size.x = 44
	row.add_child(n)
	if icon == null:
		icon = Control.new()
		icon.custom_minimum_size.x = 64
	row.add_child(icon)
	var name_lbl := MenuKit.label(who, size_px, col)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(name_lbl)
	for v in [clusters, planets]:
		var l := MenuKit.label(v, size_px, col, HORIZONTAL_ALIGNMENT_RIGHT)
		l.custom_minimum_size.x = 170
		row.add_child(l)
	return box


func _build_results() -> void:
	_results = _hud.build_modal_backdrop(self, Color(0.03, 0.07, 0.09, 0.7))
	var card := _hud.build_glass_card(_results, Vector2(1120, 600))
	var box := _vbox(card, 12)
	_results_title = _label(I18n.k("MATCH OVER"), 44, Color(1.0, 0.9, 0.44))
	box.add_child(_results_title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 360)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_results_scroll = scroll
	_results_list = VBoxContainer.new()
	_results_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_results_list)
	var row := _hbox(box, 16)
	var again := _button(I18n.k("BACK TO THE LOBBY"), Vector2(320, 62), 22, Color(1.0, 0.82, 0.36), Color(0.24, 0.17, 0.08, 0.92))
	again.pressed.connect(func() -> void:
		_results.visible = false
		_lobby.visible = true)
	row.add_child(again)
	var board := _button(I18n.k("★ LEADERBOARD"), Vector2(240, 62), 20, Color(1.0, 0.82, 0.36, 0.7), Color(0.12, 0.09, 0.05, 0.9))
	board.pressed.connect(func() -> void:
		_board_return = _results
		board_pressed.emit())
	row.add_child(board)
	var leave := _button(I18n.k("LEAVE"), Vector2(160, 62), 20, Color(0.59, 0.72, 0.80), Color(0.08, 0.14, 0.18, 0.9))
	leave.pressed.connect(func() -> void: leave_pressed.emit())
	row.add_child(leave)


# --- All-time leaderboard ------------------------------------------------------------

func show_board_loading() -> void:
	if _board_return == null:
		_board_return = _menu
	_menu.visible = false
	_results.visible = false
	_board.visible = true
	_fill_board([])
	_board_status.text = I18n.k("LOADING…")


func set_board_status(text: String) -> void:
	_board_status.text = text


func is_board_open() -> bool:
	return _board.visible


## rows: [{rank, name, wins, clusters, planets, matches, best, me}] from the server.
func show_board(rows: Array) -> void:
	if not _board.visible:
		return
	_fill_board(rows)
	_board_status.text = I18n.t("NO MATCHES PLAYED YET") if rows.is_empty() else I18n.t("★ CLUSTERS CAPTURED IN ALL MATCHES  •  WINS NEED A RIVAL")


func _fill_board(rows: Array) -> void:
	for c in _board_grid.get_children():
		c.queue_free()
	var head := Color(0.42, 0.94, 1.0)
	for h in ["#", "PILOT", "★ CLUSTERS", "● PLANETS", "WINS", "MATCHES"]:  # i18n
		_board_grid.add_child(_label(I18n.k(h), 18, head))
	for r in rows:
		var me := bool(r.get("me", false))
		var col := Color(1.0, 0.86, 0.4) if me else Color(0.94, 0.96, 1.0)
		var size_px := 22 if me else 20
		var name_txt := str(r["name"]) + ("  ◀ " + I18n.t("YOU") if me else "")
		for v in [str(r["rank"]), name_txt, str(r["clusters"]), str(r["planets"]), str(r["wins"]), str(r["matches"])]:
			_board_grid.add_child(_label(v, size_px, col))


func _build_board() -> void:
	_board = _hud.build_modal_backdrop(self, Color(0.03, 0.07, 0.09, 0.75))
	var card := _hud.build_glass_card(_board, Vector2(1140, 660))
	var box := _vbox(card, 10)
	box.add_child(_label(I18n.k("★ LEADERBOARD ★"), 40, Color(1.0, 0.9, 0.44)))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 360)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_board_grid = GridContainer.new()
	_board_grid.columns = 6
	_board_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_grid.add_theme_constant_override("h_separation", 28)
	_board_grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(_board_grid)
	_board_status = _label("", 17, Color(0.81, 0.90, 0.95))
	box.add_child(_board_status)
	var row := _hbox(box, 0)
	var close := _button(I18n.k("CLOSE"), Vector2(200, 56), 20, Color(0.59, 0.72, 0.80), Color(0.08, 0.14, 0.18, 0.9))
	close.pressed.connect(func() -> void:
		_board.visible = false
		if _board_return:
			_board_return.visible = true)
	row.add_child(close)


# --- Widgets -------------------------------------------------------------------------

func _vbox(card: Control, sep: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 32
	box.offset_right = -32
	box.offset_top = 24
	box.offset_bottom = -24
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", sep)
	card.add_child(box)
	return box


func _hbox(parent: Control, sep: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", sep)
	parent.add_child(row)
	return row


func _label(text: String, size_px: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", HUDController.font_px(size_px))
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, min_size: Vector2, size_px: int, border: Color, bg: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", HUDController.font_px(size_px))
	_hud.style_pill_button(b, border, bg)
	return b
