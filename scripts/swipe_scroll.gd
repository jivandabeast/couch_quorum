class_name SwipeScroll
extends ScrollContainer
## A list you can drag with a finger or the mouse, with a glide on release.
##
## Godot's own touch scrolling stops at the buttons inside, and ignores the mouse,
## which Steam's Game Mode may send in place of touches. Godot also turns touches
## into mouse events, so handling the mouse covers both.

const SLOP := 14.0        # movement before a press becomes a swipe
const FRICTION := 4.0     # higher stops sooner
const MIN_SPEED := 30.0
const HOLD_SECONDS := 0.08  # resting this long before lifting means no glide

var _pressed := false
var _swiping := false
var _caught := false
var _from := 0.0
var _last := 0.0
var _last_time := 0
var _offset := 0.0
var _speed := 0.0


func _init() -> void:
	follow_focus = true
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	scroll_deadzone = 1_000_000 # leave all swiping to this script
	set_process(false)


## Selects a card under the pointer without moving the list, which would put a
## different card under it.
func focus_in_place(card: Control) -> void:
	var following := follow_focus
	follow_focus = false
	card.grab_focus()
	follow_focus = following


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press(event.position)
			elif _pressed:
				_release()
		elif event.pressed:
			_stop()
	elif event is InputEventMouseMotion:
		if _pressed:
			_move(event.position.y)
	elif event is InputEventJoypadButton or event is InputEventKey:
		if event.is_pressed():
			_stop()


func _press(at: Vector2) -> void:
	if get_viewport().gui_disable_input or not is_visible_in_tree() or not get_global_rect().has_point(at):
		return
	if get_v_scroll_bar().visible and get_v_scroll_bar().get_global_rect().has_point(at):
		return
	_caught = is_processing()
	_stop()
	_pressed = true
	_swiping = false
	_from = at.y
	_last = at.y
	_last_time = Time.get_ticks_usec()
	_offset = scroll_vertical
	# Pressing a half-hidden card selects it; don't let that move the list too.
	follow_focus = false


func _move(y: float) -> void:
	if not _swiping:
		if absf(y - _from) < SLOP:
			return
		_swiping = true
		_last = y
		_cancel_buttons()
	var now := Time.get_ticks_usec()
	var elapsed := maxf((now - _last_time) / 1_000_000.0, 0.001)
	_speed = lerpf(_speed, (_last - y) / elapsed, 0.5)
	_scroll_by(_last - y)
	_last = y
	_last_time = now
	get_viewport().set_input_as_handled()


func _release() -> void:
	_pressed = false
	if _swiping or _caught:
		_cancel_buttons() # a swipe, or a tap that stops a glide, must not open a game
	if _swiping and (Time.get_ticks_usec() - _last_time) / 1_000_000.0 < HOLD_SECONDS:
		set_process(absf(_speed) > MIN_SPEED)
	_swiping = false
	set_deferred("follow_focus", true)


func _process(delta: float) -> void:
	var before := _offset
	_scroll_by(_speed * delta)
	_speed *= exp(-FRICTION * delta)
	if absf(_speed) < MIN_SPEED or _offset == before:
		_stop()


func _scroll_by(amount: float) -> void:
	var bar := get_v_scroll_bar()
	_offset = clampf(_offset + amount, 0.0, maxf(bar.max_value - bar.page, 0.0))
	scroll_vertical = roundi(_offset)


func _stop() -> void:
	_speed = 0.0
	set_process(false)


## Buttons drop a press in progress when they are told a scroll began.
func _cancel_buttons() -> void:
	propagate_notification(NOTIFICATION_SCROLL_BEGIN)
