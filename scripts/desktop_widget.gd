class_name DesktopMailboxWidget
extends Control

signal open_requested
signal drag_finished
var unread := 0
var pulse := 0.0
var dragging := false
var moved := false
var start_mouse := Vector2i.ZERO
var start_window := Vector2i.ZERO

func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "点击打开邮箱；拖动移动；右键打开菜单"
	set_process(false)

func set_unread(value: int) -> void:
	if value > unread:
		pulse = 1.0
	unread = value
	set_process(pulse > 0.0 or dragging)
	queue_redraw()

func _process(delta: float) -> void:
	if dragging:
		var offset := DisplayServer.mouse_get_position() - start_mouse
		if offset.length() > 5:
			moved = true
		if moved:
			get_window().position = start_window + offset
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			finish_drag()
	if pulse > 0.0:
		pulse = maxf(0.0, pulse - delta * 0.8)
		queue_redraw()
	set_process(dragging or pulse > 0.0)

func finish_drag() -> void:
	if not dragging:
		return
	dragging = false
	if moved:
		drag_finished.emit()
	else:
		open_requested.emit()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			dragging = true
			moved = false
			start_mouse = DisplayServer.mouse_get_position()
			start_window = get_window().position
			set_process(true)
		else:
			finish_drag()
		accept_event()

func _draw() -> void:
	# Draw in fixed 180 x 176 logical coordinates.
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_rect(Rect2(72, 96, 20, 62), Color("79573e"))
	draw_rect(Rect2(76, 96, 5, 62), Color("b18559"))
	draw_circle(Vector2(60, 66), 36, Color("d18a70"))
	draw_rect(Rect2(24, 66, 132, 46), Color("a65a47"))
	draw_rect(Rect2(60, 30, 60, 82), Color("b66c53"))
	draw_circle(Vector2(120, 66), 36, Color("b66c53"))
	draw_rect(Rect2(120, 66, 36, 46), Color("b66c53"))
	draw_circle(Vector2(60, 66), 30, Color("d99a7c"))
	draw_rect(Rect2(30, 66, 60, 40), Color("d99a7c"))
	draw_rect(Rect2(40, 73, 40, 5), Color("62463d"))
	draw_rect(Rect2(43, 74, 34, 2), Color("f4dfbb"))
	var flag_end := Vector2(139, 21 if unread > 0 else 92)
	if unread == 0:
		flag_end = Vector2(151, 92)
	draw_line(Vector2(139, 92), flag_end, Color("e9b96e"), 5.0)
	draw_rect(Rect2(flag_end, Vector2(23, 15)), Color("e9b96e"))
	draw_circle(Vector2(139, 92), 5, Color("765240"))
	if unread > 0:
		var center := Vector2(29, 27 - sin(pulse * PI) * 6)
		draw_circle(center, 17, Color("f4dfbb"))
		var label := str(unread) if unread < 100 else "99+"
		var font := ThemeDB.fallback_font
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string(font, center + Vector2(-width / 2, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("68483b"))
