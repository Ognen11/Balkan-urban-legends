extends CanvasLayer
## Spoken-line subtitles at the bottom of the screen (autoload "Subtitles").
## Subtitles.say("Baba Roga", "Well, well, well...") queues a line; lines play one after another.

const SERIF := preload("res://UI/Fonts/Newsreader.ttf")
const FONT_SIZES := [24, 30, 38]
const SPEAKER_COLOR := Color("#c4715b")
const LINE_COLOR := Color("#ede7d8")
const FADE := 0.35

var enabled := true
## 0 small, 1 medium, 2 large.
var size_index := 1:
	set(value):
		size_index = clampi(value, 0, FONT_SIZES.size() - 1)
		if _label:
			_label.add_theme_font_size_override("normal_font_size", FONT_SIZES[size_index])
var _panel: PanelContainer
var _label: RichTextLabel
var _queue: Array[Array] = []
var _tween: Tween


func _ready() -> void:
	layer = 80
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.018, 0.016, 0.62)
	style.set_corner_radius_all(6)
	style.content_margin_left = 26
	style.content_margin_right = 26
	style.content_margin_top = 12
	style.content_margin_bottom = 14
	_panel.add_theme_stylebox_override("panel", style)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.anchor_left = 0.18
	_panel.anchor_right = 0.82
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_bottom = -64.0
	add_child(_panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override("normal_font", SERIF)
	_label.add_theme_color_override("default_color", LINE_COLOR)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 5)
	_panel.add_child(_label)
	size_index = size_index
	_panel.hide()
	get_tree().scene_changed.connect(clear)


## Shows `line` spoken by `speaker`. With no duration, the time on screen follows the line's length.
func say(speaker: String, line: String, duration := 0.0) -> void:
	if not enabled:
		return
	if duration <= 0.0:
		duration = clampf(2.2 + line.length() * 0.065, 3.0, 9.0)
	_queue.append([speaker, line, duration])
	if not _panel.visible:
		_next()


func clear() -> void:
	_queue.clear()
	if _tween:
		_tween.kill()
	_panel.hide()


func _next() -> void:
	if _queue.is_empty():
		_panel.hide()
		return
	var entry: Array = _queue.pop_front()
	var speaker := _escape(entry[0])
	var line := _escape(entry[1])
	_label.text = "[color=#%s]%s:[/color] %s" % [SPEAKER_COLOR.to_html(false), speaker, line] if not speaker.is_empty() else line
	_panel.modulate.a = 0.0
	_panel.show()
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_panel, "modulate:a", 1.0, FADE)
	_tween.tween_interval(entry[2])
	_tween.tween_property(_panel, "modulate:a", 0.0, FADE)
	_tween.tween_callback(_next)


func _escape(text: String) -> String:
	return text.replace("[", "[lb]")
