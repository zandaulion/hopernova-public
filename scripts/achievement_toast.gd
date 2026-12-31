class_name AchievementToast
extends PanelContainer

## The pop-up for an earned achievement: it drops in at the top of the screen, waits about
## three seconds and leaves. Several at once wait their turn; a pile of them (the first start
## after an update, crediting an old save) shows as one line. It never takes a touch, and it
## stands still while the game is paused.

signal shown

const HOLD_S := 2.8
const PILE := 4 # this many waiting: say how many instead of showing each

var _queue: Array = [] # [id, step]
var _busy: bool = false
var _badge: AchievementBadge
var _head: Label
var _name: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", MenuKit.box(Color(0.05, 0.12, 0.16, 0.94), MenuKit.GOLD, 20, 2, Vector2(18, 8)))
	var line := MenuKit.hbox(14)
	add_child(line)
	_badge = AchievementBadge.make(Achievements.Icon.PLANET, Achievements.Rim.GOLD, 60)
	line.add_child(_badge)
	var text := MenuKit.vbox(0, BoxContainer.ALIGNMENT_CENTER)
	line.add_child(text)
	_head = MenuKit.label("", 15, MenuKit.GOLD)
	text.add_child(_head)
	_name = MenuKit.label("", 22, Color.WHITE)
	_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # already in the player's language
	text.add_child(_name)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	visible = false


func push(id: String, step: int) -> void:
	_queue.append([id, step])
	if not _busy:
		_busy = true
		_next.call_deferred() # whatever else this moment earned joins the queue first


func _next() -> void:
	if _queue.is_empty():
		_busy = false
		visible = false
		return
	if _queue.size() >= PILE:
		_badge.icon = Achievements.Icon.RELIC
		_badge.rim = Achievements.Rim.GOLD
		_head.text = I18n.k("ACHIEVEMENTS")
		_name.text = I18n.t("New achievements: %d") % _queue.size()
		_queue.clear()
	else:
		var e: Array = _queue.pop_front()
		_badge.icon = Achievements.icon_of(e[0])
		_badge.rim = Achievements.rim_of(e[0], e[1])
		_head.text = I18n.k("ACHIEVEMENT EARNED")
		_name.text = Achievements.title_of(e[0], e[1])
	_badge.queue_redraw()
	(get_theme_stylebox("panel") as StyleBoxFlat).border_color = Achievements.RIM_COLORS[_badge.rim]
	visible = true
	move_to_front() # over the results card too
	reset_size()
	_slide(-110.0)
	shown.emit()
	var tw := create_tween()
	tw.tween_method(_slide, -110.0, 18.0, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(HOLD_S)
	tw.tween_method(_slide, 18.0, -110.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(_next)


func _slide(y: float) -> void:
	position = Vector2((get_parent_area_size().x - size.x) * 0.5, y)
