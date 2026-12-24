extends Control
## The flip phone's display: a home screen with Tasks and Calls, drawn at LCD resolution into the
## phone's SubViewport. A cursor (mouse or right stick, moved by held_phone.gd) clicks what is under it.

signal call_requested(member: int)
signal call_accepted
signal call_ended
signal close_requested
signal key_clicked
signal video_requested(id: int)
signal video_stopped

enum Page { HOME, TASKS, CALLS, VIDEOS, DIALING, INCOMING, TALKING, MESSAGE, VIDEO }

const SIZE := Vector2(360, 480)
const STATUS_HEIGHT := 30.0
const SOFTKEY_TOP := 440.0
const PLAY_BUTTON := Rect2(90, 360, 180, 58)
const BACKDROP_TOP := Color("#0b1a22")
const BACKDROP_BOTTOM := Color("#1d3b44")
const PANEL := Color(0.02, 0.05, 0.07, 0.62)
const PANEL_HOVER := Color(0.32, 0.62, 0.66, 0.42)
const LINE := Color(0.62, 0.84, 0.86, 0.28)
const INK := Color("#dff0ee")
const FAINT := Color("#8fb0b2")
const GOOD := Color("#8fd68a")
const AMBER := Color("#f0c27a")
const BAD := Color("#ef7f6d")
## A call needs at least this much sanity, and costs this much.
const CALL_SANITY := 50.0
const CALL_COST := 30.0

var page := Page.HOME
var cursor := SIZE * 0.5
var task_text := ""
var task_hint := ""
var task_progress := -1.0
## Lines of the current checklist: [text, done].
var checklist: Array[Array] = []
## Finished tasks, newest first.
var finished := PackedStringArray()
var unseen_tasks := 0
## Video messages, newest first: {id, seen}. The Videos page is only there once one has come.
var videos: Array[Dictionary] = []
## Teammates: {id, name, state}. State is "", "far", "busy" or "dead".
var contacts: Array[Dictionary] = []
var sanity := 50.0
var other_name := ""
## Who sent the video message on the MESSAGE page.
var message_sender := ""
var call_seconds := 0.0
var notice := ""
var _regions: Array[Array] = []
var _hovered := ""
var _scroll := 0.0
var _scroll_limit := 0.0
var _clock := 0.0
var _blink := false
var _notice_left := 0.0
var _font: Font = ThemeDB.fallback_font
var _bold := FontVariation.new()


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	_bold.base_font = _font
	_bold.variation_embolden = 0.7


func _process(delta: float) -> void:
	_clock += delta
	if page == Page.TALKING:
		var before := int(call_seconds)
		call_seconds += delta
		if int(call_seconds) != before:
			queue_redraw()
	if _notice_left > 0.0:
		_notice_left -= delta
		if _notice_left <= 0.0:
			notice = ""
			queue_redraw()
	var blink := fmod(_clock, 1.0) < 0.5
	if blink != _blink:
		_blink = blink
		queue_redraw()


func show_page(next: Page) -> void:
	if page == next:
		return
	page = next
	_scroll = 0.0
	if next == Page.TASKS:
		unseen_tasks = 0
	elif next == Page.TALKING:
		call_seconds = 0.0
	queue_redraw()


func show_notice(message: String) -> void:
	notice = message
	_notice_left = 3.5
	queue_redraw()


func set_task(text: String, progress: float, hint: String, bbcode: String) -> void:
	task_text = text
	task_progress = progress
	task_hint = hint
	checklist.clear()
	for line in bbcode.split("\n", false):
		checklist.append([line.replace("[s]", "").replace("[/s]", ""), line.begins_with("[s]")])
	queue_redraw()


func add_finished(text: String) -> void:
	finished.insert(0, text)
	if page != Page.TASKS:
		unseen_tasks += 1
	queue_redraw()


## Moves the cursor and returns the part of the motion that pushed past the edge of the display.
func move_cursor(motion: Vector2) -> Vector2:
	var wanted := cursor + motion
	cursor = wanted.clamp(Vector2(4, 4), SIZE - Vector2(6, 6))
	_update_hover()
	queue_redraw()
	return wanted - cursor


func scroll(amount: float) -> void:
	_scroll = clampf(_scroll + amount, 0.0, _scroll_limit)
	queue_redraw()


## Moves the cursor to the next thing that can be clicked, for the D-pad and arrow keys.
func step_cursor(direction: Vector2) -> void:
	var best := INF
	var target := cursor
	for region in _regions:
		var center: Vector2 = region[0].get_center()
		var offset := center - cursor
		var along := offset.dot(direction)
		if along < 6.0:
			continue
		var score := along + absf(offset.dot(direction.orthogonal())) * 1.6
		if score < best:
			best = score
			target = center
	if best == INF and direction.y != 0.0:
		scroll(direction.y * 40.0)
	move_cursor(target - cursor)


func click() -> bool:
	_update_hover()
	if _hovered.is_empty():
		return false
	key_clicked.emit()
	press(_hovered)
	return true


func press(action: String) -> void:
	match action:
		"tasks":
			show_page(Page.TASKS)
		"calls":
			show_page(Page.CALLS)
		"videos":
			show_page(Page.VIDEOS)
		"stop_video":
			video_stopped.emit()
		"home":
			show_page(Page.HOME)
		"close":
			close_requested.emit()
		"accept":
			call_accepted.emit()
		"hang_up":
			call_ended.emit()
		_:
			if action.begins_with("call:"):
				call_requested.emit(action.get_slice(":", 1).to_int())
			elif action.begins_with("video:"):
				video_requested.emit(action.get_slice(":", 1).to_int())


## Why a call cannot be made right now, or an empty string.
func call_block() -> String:
	return "" if sanity >= CALL_SANITY else "Too shaken to call. You need at least %d sanity." % CALL_SANITY


func _update_hover() -> void:
	var found := ""
	for region in _regions:
		if region[0].has_point(cursor):
			found = region[1]
	if found != _hovered:
		_hovered = found
		queue_redraw()


func _draw() -> void:
	_regions.clear()
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(SIZE.x, 0), SIZE, Vector2(0, SIZE.y)]),
		PackedColorArray([BACKDROP_TOP, BACKDROP_TOP, BACKDROP_BOTTOM, BACKDROP_BOTTOM]))
	match page:
		Page.HOME:
			_draw_home()
		Page.TASKS:
			_draw_tasks()
		Page.CALLS:
			_draw_calls()
		Page.VIDEOS:
			_draw_videos()
		Page.MESSAGE:
			_draw_message()
		Page.VIDEO:
			# phone_video.gd lies over the whole display. A click anywhere stops it.
			_area(Rect2(Vector2.ZERO, SIZE), "stop_video")
			draw_rect(Rect2(Vector2.ZERO, SIZE), Color.BLACK)
			return
		_:
			_draw_call()
	_draw_status()
	if not notice.is_empty():
		_draw_notice()
	_draw_cursor()


func _draw_status() -> void:
	draw_rect(Rect2(0, 0, SIZE.x, STATUS_HEIGHT), Color(0.0, 0.02, 0.03, 0.9))
	for bar in 4:
		var height := 5.0 + bar * 3.5
		draw_rect(Rect2(10 + bar * 6, 23 - height, 4, height), INK if bar < 2 or (bar == 2 and _blink) else Color(INK, 0.22))
	_write("BALKAN TEL", Vector2(42, 21), 14, FAINT)
	_write_right("03:17" if _blink else "03 17", SIZE.x - 48, 21, 15, INK, _bold)
	draw_rect(Rect2(SIZE.x - 40, 8, 27, 14), INK, false, 1.5)
	draw_rect(Rect2(SIZE.x - 13, 12, 3, 6), INK)
	draw_rect(Rect2(SIZE.x - 37, 11, 9, 8), AMBER)


func _draw_softkeys(left: String, left_action: String, right: String, right_action: String) -> void:
	draw_rect(Rect2(0, SOFTKEY_TOP, SIZE.x, SIZE.y - SOFTKEY_TOP), Color(0.0, 0.02, 0.03, 0.9))
	draw_line(Vector2(0, SOFTKEY_TOP), Vector2(SIZE.x, SOFTKEY_TOP), LINE, 1.0)
	if not left.is_empty():
		var area := Rect2(0, SOFTKEY_TOP, 150, 40)
		_area(area, left_action)
		_write(left, Vector2(16, SOFTKEY_TOP + 27), 18, INK if _hovered == left_action else FAINT, _bold)
	if not right.is_empty():
		var area := Rect2(SIZE.x - 150, SOFTKEY_TOP, 150, 40)
		_area(area, right_action)
		_write_right(right, SIZE.x - 16, SOFTKEY_TOP + 27, 18, INK if _hovered == right_action else FAINT, _bold)


func _draw_home() -> void:
	# Wallpaper: a moon over a ridge of firs.
	draw_circle(Vector2(270, 108), 34, Color(0.86, 0.90, 0.82, 0.85))
	draw_circle(Vector2(258, 101), 8, Color(0.55, 0.64, 0.62, 0.35))
	draw_circle(Vector2(280, 120), 5, Color(0.55, 0.64, 0.62, 0.35))
	for layer in 2:
		var tint := Color("#12282f") if layer == 0 else Color("#081417")
		var floor_y := 196.0 + layer * 22.0
		for index in 13 + layer * 5:
			var x := index * (30.0 - layer * 6.0) - 6.0
			var height := 40.0 + fposmod(sin(index * 12.9898 + layer * 4.1) * 43758.5, 1.0) * 34.0 - layer * 12.0
			draw_colored_polygon(PackedVector2Array([Vector2(x - 15, floor_y + 4), Vector2(x, floor_y - height), Vector2(x + 15, floor_y + 4)]), tint)
		draw_rect(Rect2(0, floor_y, SIZE.x, SOFTKEY_TOP - floor_y), tint)
	var missed := unseen_tasks > 0
	var tiles := 2 if videos.is_empty() else 3
	var width := 144.0 if tiles == 2 else 104.0
	var step := 160.0 if tiles == 2 else 114.0
	var first := (SIZE.x - step * (tiles - 1) - width) * 0.5
	_tile(Rect2(first, 246, width, 158), "tasks", "Tasks")
	_tile(Rect2(first + step, 246, width, 158), "calls", "Calls")
	_icon_tasks(Vector2(first + width * 0.5, 308))
	_icon_calls(Vector2(first + step + width * 0.5, 308), 1.0 if tiles == 2 else 0.85, INK)
	if missed:
		_badge(Vector2(first + width - 14, 260), unseen_tasks)
	if tiles == 3:
		_tile(Rect2(first + step * 2.0, 246, width, 158), "videos", "Videos")
		_icon_videos(Vector2(first + step * 2.0 + width * 0.5, 308))
		var unseen := videos.filter(func(video: Dictionary) -> bool: return not video["seen"]).size()
		if unseen > 0:
			_badge(Vector2(first + step * 2.0 + width - 14, 260), unseen)
	_draw_softkeys("", "", "Close", "close")


func _badge(center: Vector2, count: int) -> void:
	draw_circle(center, 14, BAD)
	_write_center(str(count), center.x, center.y + 6, 16, Color.WHITE, _bold)


func _tile(area: Rect2, action: String, label: String) -> void:
	_area(area, action)
	var lit := _hovered == action
	_card(area, PANEL_HOVER if lit else PANEL, INK if lit else LINE)
	_write_center(label, area.get_center().x, area.end.y - 18, 22, INK, _bold)


func _draw_tasks() -> void:
	var y := STATUS_HEIGHT + 12.0 - _scroll
	var top := y
	y += 22
	_write("NOW", Vector2(18, y), 14, AMBER, _bold)
	y += 10
	var body := task_text
	var card_top := y
	var inner := y + 12.0
	var width := SIZE.x - 60.0
	# Measure first, so that the card sits behind the text.
	var height := 12.0
	if not body.is_empty():
		height += _paragraph_height(body, width, 22) + 4
	height += checklist.size() * 30.0
	if task_progress >= 0.0:
		height += 24
	if not task_hint.is_empty():
		height += _paragraph_height(task_hint, width, 17) + 8
	if body.is_empty() and checklist.is_empty():
		height = 48
	_card(Rect2(14, card_top, SIZE.x - 28, height + 10), PANEL, Color(AMBER, 0.55))
	if body.is_empty() and checklist.is_empty():
		_write("Nothing yet. Look around.", Vector2(30, inner + 22), 18, FAINT)
	if not body.is_empty():
		inner = _paragraph(body, Vector2(30, inner), width, 22, INK, _bold) + 4
	for line in checklist:
		var tint: Color = GOOD if line[1] else INK
		draw_rect(Rect2(31, inner + 5, 17, 17), tint, false, 1.6)
		if line[1]:
			_check(Vector2(39, inner + 13), 7, GOOD)
		_write(line[0], Vector2(58, inner + 21), 18, FAINT if line[1] else INK)
		inner += 30
	if task_progress >= 0.0:
		var track := Rect2(30, inner + 8, width, 8)
		draw_rect(track, Color(INK, 0.16))
		draw_rect(Rect2(track.position, Vector2(track.size.x * clampf(task_progress, 0.0, 1.0), 8)), AMBER)
		inner += 24
	if not task_hint.is_empty():
		_paragraph(task_hint, Vector2(30, inner + 4), width, 17, FAINT)
	y = card_top + height + 40
	if not finished.is_empty():
		_write("DONE", Vector2(18, y), 14, GOOD, _bold)
		y += 8
		for entry in finished:
			_check(Vector2(27, y + 15), 7, GOOD)
			y = _paragraph(entry, Vector2(44, y + 2), SIZE.x - 66, 18, INK) + 8
	_scroll_limit = maxf(0.0, y - top - (SOFTKEY_TOP - STATUS_HEIGHT) + 20)
	if _scroll_limit > 0.0:
		var span := SOFTKEY_TOP - STATUS_HEIGHT - 16
		var thumb := span * span / (span + _scroll_limit)
		draw_rect(Rect2(SIZE.x - 7, STATUS_HEIGHT + 8 + (span - thumb) * _scroll / _scroll_limit, 3, thumb), Color(INK, 0.45))
	_draw_softkeys("Back", "home", "Close", "close")


func _draw_calls() -> void:
	_scroll_limit = 0.0
	_write("Calls", Vector2(18, 64), 26, INK, _bold)
	var block := call_block()
	_write_right("Sanity %d" % floori(sanity), SIZE.x - 18, 62, 17, BAD if not block.is_empty() else GOOD, _bold)
	var y := 82.0
	if contacts.is_empty():
		_paragraph("No numbers saved. Nobody else is out here with you.", Vector2(18, y + 8), SIZE.x - 36, 19, FAINT)
	for contact in contacts:
		var action := "call:%d" % contact["id"]
		var usable: bool = contact["state"] not in ["busy", "dead"] and block.is_empty()
		var row := Rect2(14, y, SIZE.x - 28, 66)
		if usable:
			_area(row, action)
		var lit := usable and _hovered == action
		_card(row, PANEL_HOVER if lit else PANEL, INK if lit else LINE)
		draw_circle(Vector2(48, y + 33), 20, Color("#2c5058") if contact["state"] != "dead" else Color("#3a2424"))
		_write_center(str(contact["name"]).right(1), 48, y + 41, 22, INK, _bold)
		_write(contact["name"], Vector2(82, y + 30), 20, INK if usable else FAINT, _bold)
		var state: String = {"busy": "On another call", "dead": "No answer", "far": "Out of earshot"}.get(contact["state"], "Nearby")
		_write(state, Vector2(82, y + 52), 15, FAINT)
		_icon_calls(Vector2(SIZE.x - 46, y + 33), 0.42, GOOD if usable else Color(INK, 0.2))
		y += 74
	if not contacts.is_empty():
		var message := block if not block.is_empty() else "A call costs %d sanity.\nIt will know where you are." % CALL_COST
		_paragraph(message, Vector2(18, SOFTKEY_TOP - 62), SIZE.x - 36, 16, BAD if not block.is_empty() else AMBER)
	_draw_softkeys("Back", "home", "Close", "close")


func _draw_videos() -> void:
	_scroll_limit = 0.0
	_write("Videos", Vector2(18, 64), 26, INK, _bold)
	var y := 82.0
	for video in videos:
		var action := "video:%d" % video["id"]
		var row := Rect2(14, y, SIZE.x - 28, 66)
		_area(row, action)
		var lit := _hovered == action
		var fresh: bool = not video["seen"]
		_card(row, PANEL_HOVER if lit else PANEL, INK if lit else AMBER if fresh else LINE)
		draw_circle(Vector2(48, y + 33), 20, Color("#2c5058"))
		draw_colored_polygon(PackedVector2Array([Vector2(42, y + 23), Vector2(59, y + 33), Vector2(42, y + 43)]), INK)
		_write("Unknown number", Vector2(82, y + 30), 20, INK, _bold)
		_write("New video" if fresh else "Watched", Vector2(82, y + 52), 15, AMBER if fresh else FAINT)
		y += 74
	_draw_softkeys("Back", "home", "Close", "close")


func _draw_call() -> void:
	_scroll_limit = 0.0
	var center := Vector2(SIZE.x * 0.5, 176)
	var wave := fmod(_clock, 1.0)
	var tint := GOOD if page == Page.TALKING else AMBER
	for index in 3:
		draw_arc(center, 58.0 + index * 16.0, 0, TAU, 48, Color(tint, 0.34 - index * 0.1 + (0.12 if _blink else 0.0)), 2.0, true)
	draw_circle(center, 50, Color("#2c5058"))
	_write_center(other_name.right(1), center.x, center.y + 19, 52, INK, _bold)
	_write_center(other_name, center.x, 296, 28, INK, _bold)
	var caption := "Calling..."
	if page == Page.INCOMING:
		caption = "Incoming call"
	elif page == Page.TALKING:
		caption = "%02d:%02d" % [int(call_seconds) / 60, int(call_seconds) % 60]
	_write_center(caption, center.x, 326, 20, tint)
	if page == Page.INCOMING:
		_round_button(Rect2(28, 360, 144, 58), "accept", "Answer", Color("#2f7a3c"))
		_round_button(Rect2(188, 360, 144, 58), "hang_up", "Decline", Color("#93362c"))
	else:
		_round_button(Rect2(90, 360, 180, 58), "hang_up", "Hang up", Color("#93362c"))
	_draw_softkeys("", "", "", "")


## A video message that has not been opened: an envelope, who it is from, and Play.
func _draw_message() -> void:
	_scroll_limit = 0.0
	var envelope := Rect2(SIZE.x * 0.5 - 62, 104, 124, 84)
	_card(envelope, Color("#d9cfae"), Color("#6d5f3d"))
	draw_polyline(PackedVector2Array([envelope.position + Vector2(4, 5), envelope.position + Vector2(62, 50),
		envelope.position + Vector2(120, 5)]), Color("#6d5f3d"), 3.0, true)
	draw_circle(envelope.position + Vector2(118, 4), 15, BAD)
	_write_center("1", envelope.position.x + 118, envelope.position.y + 11, 19, Color.WHITE, _bold)
	_write_center("New video message", SIZE.x * 0.5, 240, 24, INK, _bold)
	_write_center("From", SIZE.x * 0.5, 280, 16, FAINT)
	_write_center(message_sender, SIZE.x * 0.5, 308, 24, AMBER, _bold)
	_round_button(PLAY_BUTTON, "play", "Play", Color("#2f7a3c"))
	_draw_softkeys("", "", "", "")


func _round_button(area: Rect2, action: String, label: String, tint: Color) -> void:
	_area(area, action)
	var lit := _hovered == action
	_card(area, tint.lightened(0.22) if lit else tint, INK if lit else Color(INK, 0.25))
	_write_center(label, area.get_center().x, area.get_center().y + 7, 20, Color.WHITE, _bold)


func _draw_notice() -> void:
	var height := _paragraph_height(notice, SIZE.x - 60, 17) + 22
	var area := Rect2(16, STATUS_HEIGHT + 8, SIZE.x - 32, height)
	_card(area, Color("#0a1216"), AMBER)
	_paragraph(notice, Vector2(30, area.position.y + 10), SIZE.x - 60, 17, INK)


func _draw_cursor() -> void:
	var arrow := PackedVector2Array([Vector2(0, 0), Vector2(0, 22), Vector2(5.5, 17), Vector2(9.5, 25.5),
		Vector2(13.5, 23.5), Vector2(9.5, 15.5), Vector2(16.5, 15)])
	for index in arrow.size():
		arrow[index] += cursor
	draw_colored_polygon(arrow, Color.WHITE)
	arrow.append(arrow[0])
	draw_polyline(arrow, Color("#081014"), 2.0, true)


func _area(area: Rect2, action: String) -> void:
	_regions.append([area, action])


func _card(area: Rect2, fill: Color, border: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(9)
	draw_style_box(box, area)


func _write(value: String, at: Vector2, pixels: int, tint: Color, font: Font = null) -> void:
	draw_string(font if font else _font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, tint)


func _write_right(value: String, right: float, baseline: float, pixels: int, tint: Color, font: Font = null) -> void:
	var face := font if font else _font
	_write(value, Vector2(right - face.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x, baseline), pixels, tint, face)


func _write_center(value: String, center: float, baseline: float, pixels: int, tint: Color, font: Font = null) -> void:
	var face := font if font else _font
	_write(value, Vector2(center - face.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x * 0.5, baseline), pixels, tint, face)


func _paragraph_height(value: String, width: float, pixels: int) -> float:
	return _bold.get_multiline_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, width, pixels).y


## Draws wrapped text whose top is at `at`, and returns the y below it.
func _paragraph(value: String, at: Vector2, width: float, pixels: int, tint: Color, font: Font = null) -> float:
	var face := font if font else _font
	draw_multiline_string(face, at + Vector2(0, face.get_ascent(pixels)), value, HORIZONTAL_ALIGNMENT_LEFT, width, pixels, -1, tint)
	return at.y + _paragraph_height(value, width, pixels)


func _check(center: Vector2, reach: float, tint: Color) -> void:
	draw_polyline(PackedVector2Array([center + Vector2(-reach, 0), center + Vector2(-reach * 0.25, reach * 0.75),
		center + Vector2(reach, -reach * 0.8)]), tint, 2.6, true)


func _icon_tasks(center: Vector2) -> void:
	_card(Rect2(center - Vector2(30, 36), Vector2(60, 76)), Color("#d9cfae"), Color("#6d5f3d"))
	draw_rect(Rect2(center + Vector2(-14, -43), Vector2(28, 13)), Color("#6d5f3d"))
	for row in 3:
		var y := center.y - 16 + row * 18
		if row < 2:
			_check(Vector2(center.x - 17, y), 6, Color("#2f7a3c"))
		else:
			draw_rect(Rect2(center.x - 23, y - 6, 12, 12), Color("#6d5f3d"), false, 1.8)
		draw_line(Vector2(center.x - 4, y), Vector2(center.x + 21, y), Color("#3a3220"), 3.0)


func _icon_videos(center: Vector2) -> void:
	_card(Rect2(center - Vector2(34, 26), Vector2(68, 52)), Color("#d9cfae"), Color("#6d5f3d"))
	draw_colored_polygon(PackedVector2Array([center + Vector2(-9, -13), center + Vector2(15, 0), center + Vector2(-9, 13)]), Color("#93362c"))


## An old telephone receiver, tilted.
func _icon_calls(center: Vector2, reach: float, tint: Color) -> void:
	draw_set_transform(center, -0.72, Vector2.ONE * reach)
	draw_arc(Vector2(0, 26), 38, PI * 1.18, PI * 1.82, 20, tint, 14.0, true)
	for side in [-1.0, 1.0]:
		var pad := PackedVector2Array([Vector2(side * 42, 0), Vector2(side * 20, 2), Vector2(side * 22, 20), Vector2(side * 41, 21)])
		draw_colored_polygon(pad, tint)
	draw_set_transform(Vector2.ZERO)
