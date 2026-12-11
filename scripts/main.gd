extends Control

const AI = preload("res://scripts/letter_ai.gd")
const Store = preload("res://scripts/mail_store.gd")
var ai := AI.new()
var store := Store.new()
var inbox: ItemList
var reader: RichTextLabel
var status: Label
var sender: OptionButton
var editor: TextEdit
var feedback: Label
var collection: Label
var outbox: ItemList
var out_reader: RichTextLabel
var mailbox: Label
var tabs: TabContainer
var panel: MarginContainer
var widget: DesktopMailboxWidget
var compact := false
var expanded_size := Vector2i(480, 560)
var desktop_position := Vector2i(-1, -1)
var desktop_menu: PopupMenu
var pin: CheckButton
const WIDGET_SIZE := Vector2i(180, 176)
const WIDGET = preload("res://scripts/desktop_widget.gd")

func _ready() -> void:
	store.load_game()
	get_window().always_on_top = true
	build_ui()
	store.tick(ai)
	refresh()
	build_widget()
	var prefs: Dictionary = store.data.get("desktop", {})
	get_window().always_on_top = bool(prefs.get("pin", true))
	pin.set_pressed_no_signal(get_window().always_on_top)
	var saved: Array = prefs.get("position", [])
	if saved.size() == 2:
		desktop_position = Vector2i(int(saved[0]), int(saved[1]))
	set_compact.call_deferred(bool(prefs.get("compact", true)))
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.timeout.connect(_tick)
	add_child(timer)
	timer.start()

func build_ui() -> void:
	var theme_resource := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Arial"])
	theme_resource.default_font = font
	theme_resource.default_font_size = 16
	theme = theme_resource
	var margin := MarginContainer.new()
	panel = margin
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)
	var heading := Label.new()
	heading.text = "远方来信  /  LETTERS FROM AFAR"
	heading.add_theme_font_size_override("font_size", 20)
	heading.add_theme_color_override("font_color", Color("e8c891"))
	root.add_child(heading)
	mailbox = Label.new()
	mailbox.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mailbox.add_theme_font_size_override("font_size", 23)
	root.add_child(mailbox)
	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_color_override("font_color", Color("a8c4b9"))
	root.add_child(status)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(tabs)
	var receive := VBoxContainer.new()
	receive.name = "收件箱"
	tabs.add_child(receive)
	inbox = ItemList.new()
	inbox.custom_minimum_size.y = 110
	inbox.item_selected.connect(read_mail)
	receive.add_child(inbox)
	reader = RichTextLabel.new()
	reader.size_flags_vertical = Control.SIZE_EXPAND_FILL
	reader.text = "邮箱还没有信件，请稍等片刻。"
	receive.add_child(reader)
	var write := VBoxContainer.new()
	write.name = "写信"
	tabs.add_child(write)
	sender = OptionButton.new()
	for npc in AI.PEOPLE:
		sender.add_item(npc + " · " + AI.PEOPLE[npc].role)
		sender.set_item_metadata(sender.item_count - 1, npc)
	write.add_child(sender)
	editor = TextEdit.new()
	editor.placeholder_text = "写下想告诉远方笔友的话……"
	editor.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	write.add_child(editor)
	feedback = Label.new()
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	write.add_child(feedback)
	var send_button := Button.new()
	send_button.text = "寄出信件（30秒后回信）"
	send_button.pressed.connect(send_mail)
	write.add_child(send_button)
	var sent := VBoxContainer.new()
	sent.name = "已寄出"
	tabs.add_child(sent)
	outbox = ItemList.new()
	outbox.custom_minimum_size.y = 100
	outbox.item_selected.connect(func(index: int): out_reader.text = store.data.outbox[index].body)
	sent.add_child(outbox)
	out_reader = RichTextLabel.new()
	out_reader.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sent.add_child(out_reader)
	var album := VBoxContainer.new()
	album.name = "收藏与笔友"
	tabs.add_child(album)
	collection = Label.new()
	collection.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var album_scroll := ScrollContainer.new()
	album_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	album_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	album.add_child(album_scroll)
	collection.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	album_scroll.add_child(collection)
	var bottom := HBoxContainer.new()
	root.add_child(bottom)
	pin = CheckButton.new()
	pin.text = "桌面置顶"
	pin.button_pressed = true
	pin.toggled.connect(func(on: bool):
		get_window().always_on_top = on
		save_desktop())
	bottom.add_child(pin)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(spacer)
	var test := Button.new()
	test.text = "测试收信"
	test.pressed.connect(func():
		var npc: String = AI.PEOPLE.keys().pick_random()
		store.deliver(npc, ai.daily(npc), "测试来信")
		store.save_game()
		refresh())
	bottom.add_child(test)
	var collapse := Button.new()
	collapse.text = "桌面模式"
	collapse.pressed.connect(func(): set_compact(true))
	bottom.add_child(collapse)

func _tick() -> void:
	if store.tick(ai):
		refresh()
	update_status()

func update_status() -> void:
	var unread := 0
	for mail in store.data.inbox:
		if not mail.read:
			unread += 1
	if is_instance_valid(widget):
		widget.set_unread(unread)
	mailbox.text = "[ 邮箱 · %d 封未读 ]" % unread
	status.text = "下一次来信：%d 秒   ·   在途回信：%d" % [maxi(0, int(store.data.next_at) - store.now()), store.data.pending.size()]

func refresh() -> void:
	inbox.clear()
	for mail in store.data.inbox:
		inbox.add_item(("● " if not mail.read else "○ ") + mail.npc + " · " + mail.title)
	outbox.clear()
	for mail in store.data.outbox:
		outbox.add_item("致 " + mail.npc)
	var lines: Array[String] = ["邮票收藏：%d / 3" % store.data.stamps.size(), ""]
	for npc in AI.PEOPLE:
		var m: Dictionary = store.data.memory.get(npc, {})
		lines.append("%s · %s" % [npc, AI.PEOPLE[npc].role])
		lines.append("邮票：%s  |  通信：%d 次" % ["已获得" if store.data.stamps.has(npc) else "未获得", int(m.get("count", 0))])
		var interests: Dictionary = m.get("interests", {})
		var preferences: Dictionary = m.get("preferences", {})
		var pref_lines: Array[String] = []
		for topic in preferences:
			pref_lines.append(("喜欢" if int(preferences[topic]) > 0 else "不喜欢") + str(topic))
		var brain_state: Dictionary = ai.brain.snapshot(npc, m, store.now())
		lines.append("熟悉度：%d/100 · 心情：%d/100" % [int(brain_state.affinity), int(brain_state.mood)])
		var life: Dictionary = ai.simulation.snapshot(npc, store.now())
		lines.append("当前活动：%s · 精力：%d/100" % [life.activity, int(life.energy)])
		lines.append("明确偏好：" + ("、".join(pref_lines) if not pref_lines.is_empty() else "暂无"))
		lines.append("记忆话题：" + ("、".join(interests.keys()) if not interests.is_empty() else "暂无"))
		lines.append("")
	collection.text = "\n".join(lines)
	update_status()

func read_mail(index: int) -> void:
	var mail: Dictionary = store.data.inbox[index]
	mail.read = true
	reader.text = mail.body
	inbox.set_item_text(index, "○ " + mail.npc + " · " + mail.title)
	store.save_game()
	update_status()

func send_mail() -> void:
	var text := editor.text.strip_edges()
	if text.is_empty():
		feedback.text = "请先写下信件内容。"
		return
	if text.length() > 2000:
		feedback.text = "原型限制每封信不超过2000字。"
		return
	var npc: String = sender.get_item_metadata(sender.selected)
	var result := store.send(npc, text, ai)
	feedback.text = "已寄出。识别：%s / %s / %s" % [("、".join(result.emotions) if not result.emotions.is_empty() else result.emotion), ("、".join(result.intents) if not result.intents.is_empty() else result.intent), "、".join(result.topics)]
	editor.clear()
	refresh()


func build_widget() -> void:
	widget = WIDGET.new()
	add_child(widget)
	widget.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	widget.position = Vector2.ZERO
	widget.size = Vector2(WIDGET_SIZE)
	widget.hide()
	widget.open_requested.connect(func(): set_compact(false))
	widget.drag_finished.connect(func():
		desktop_position = clamp_position(get_window().position, WIDGET_SIZE)
		get_window().position = desktop_position
		save_desktop())
	desktop_menu = PopupMenu.new()
	desktop_menu.add_item("打开邮箱", 0)
	desktop_menu.add_check_item("桌面置顶", 1)
	desktop_menu.add_item("移回屏幕右下角", 2)
	desktop_menu.add_item("退出游戏", 3)
	add_child(desktop_menu)
	desktop_menu.id_pressed.connect(_on_desktop_menu_pressed)
	widget.gui_input.connect(_on_widget_gui_input)

func _on_desktop_menu_pressed(id: int) -> void:
	match id:
		0:
			set_compact(false)
		1:
			get_window().always_on_top = not get_window().always_on_top
			pin.set_pressed_no_signal(get_window().always_on_top)
			save_desktop()
		2:
			desktop_position = default_position()
			get_window().position = desktop_position
			save_desktop()
		3:
			save_desktop()
			get_tree().quit()

func _on_widget_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		desktop_menu.set_item_checked(1, get_window().always_on_top)
		desktop_menu.position = DisplayServer.mouse_get_position()
		desktop_menu.popup()

func default_position() -> Vector2i:
	var area := DisplayServer.screen_get_usable_rect(get_window().current_screen)
	return area.end - WIDGET_SIZE - Vector2i(24, 24)

func clamp_position(pos: Vector2i, extent: Vector2i) -> Vector2i:
	var screen := get_window().current_screen
	var area := DisplayServer.screen_get_usable_rect(screen)
	return Vector2i(clampi(pos.x, area.position.x, maxi(area.position.x, area.end.x - extent.x)), clampi(pos.y, area.position.y, maxi(area.position.y, area.end.y - extent.y)))

func set_compact(enabled: bool) -> void:
	var win := get_window()
	if enabled:
		if not compact:
			expanded_size = win.size
		compact = true
		panel.hide()
		widget.show()
		win.mouse_passthrough_polygon = PackedVector2Array()
		win.min_size = Vector2i.ZERO
		win.borderless = true
		win.unresizable = true
		win.transparent_bg = true
		win.transparent = true
		win.size = WIDGET_SIZE
		if desktop_position == Vector2i(-1, -1):
			desktop_position = default_position()
		win.position = clamp_position(desktop_position, WIDGET_SIZE)
		# Disable polygon clipping until independent-window behavior is verified.
		widget.size = Vector2(WIDGET_SIZE)
		widget.queue_redraw()
	else:
		compact = false
		win.mouse_passthrough_polygon = PackedVector2Array()
		win.transparent = false
		win.transparent_bg = false
		win.borderless = false
		win.unresizable = false
		widget.hide()
		panel.show()
		win.min_size = Vector2i(440, 480)
		win.size = expanded_size
		var anchor := desktop_position if desktop_position != Vector2i(-1, -1) else win.position
		win.position = clamp_position(anchor + WIDGET_SIZE - expanded_size, expanded_size)
	update_status()
	save_desktop()

func save_desktop() -> void:
	store.data["desktop"] = {"compact": compact, "pin": get_window().always_on_top, "position": [desktop_position.x, desktop_position.y]}
	store.save_game()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_desktop()
