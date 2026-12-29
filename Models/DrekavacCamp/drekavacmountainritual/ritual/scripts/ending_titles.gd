extends CanvasLayer
## Fade to black, the title (DREKAVAC / "The Last Cry") and the credits roll after the final ritual.
## Esc / Enter skips the credits. At the end the game returns to the main scene from project settings.

const NEWSREADER := preload("res://UI/Fonts/Newsreader.ttf")
const GOTHIC := preload("res://UI/Fonts/UnifrakturMaguntia-Book.ttf")
const CREDITS_FILE := "res://Models/DrekavacCamp/drekavacmountainritual/ritual/ui/credits.txt"
const INK := Color(0.86, 0.8, 0.7)

var _veil: ColorRect
var _title: Label
var _subtitle: Label
var _scroll: Control
var _credits: VBoxContainer
var _skip := false
var _rolling := false


func _init() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_veil = ColorRect.new()
	_veil.color = Color(0, 0, 0, 1)
	_veil.modulate.a = 0.0
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title = _label("DREKAVAC", 96, NEWSREADER)
	_title.add_theme_constant_override("outline_size", 0)
	_subtitle = _label("The Last Cry", 40, GOTHIC)
	for l in [_title, _subtitle]:
		l.modulate.a = 0.0
		_veil.add_child(l)
		l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		l.grow_vertical = Control.GROW_DIRECTION_BOTH
	_title.position.y -= 40.0
	_subtitle.position.y += 50.0
	_scroll = Control.new()
	_scroll.clip_contents = true
	_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.add_child(_scroll)
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_credits = VBoxContainer.new()
	_credits.add_theme_constant_override("separation", 10)
	_credits.alignment = BoxContainer.ALIGNMENT_CENTER
	_scroll.add_child(_credits)
	_credits.visible = false


func _label(text: String, size: int, font: Font) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", INK)
	return l


func fade_out(duration: float) -> void:
	var t := create_tween()
	t.tween_property(_veil, "modulate:a", 1.0, duration).set_trans(Tween.TRANS_SINE)
	await t.finished
	var audio := AudioServer.get_bus_index(&"Master")
	if audio >= 0:
		var db := AudioServer.get_bus_volume_db(audio)
		var at := create_tween()
		at.tween_method(func(v: float) -> void: AudioServer.set_bus_volume_db(audio, v), db, db - 18.0, 2.0)
		at.tween_interval(0.1)
		at.tween_callback(func() -> void:
			get_tree().paused = true
			AudioServer.set_bus_volume_db(audio, db))


func run_titles_and_credits() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	await get_tree().create_timer(1.5, true, false, true).timeout
	var t := create_tween()
	t.tween_property(_title, "modulate:a", 1.0, 2.5).set_trans(Tween.TRANS_SINE)
	t.tween_interval(1.6)
	t.tween_property(_subtitle, "modulate:a", 1.0, 2.2).set_trans(Tween.TRANS_SINE)
	t.tween_interval(3.5)
	t.tween_property(_title, "modulate:a", 0.0, 2.0)
	t.parallel().tween_property(_subtitle, "modulate:a", 0.0, 2.0)
	await t.finished
	_roll_credits()


func _roll_credits() -> void:
	_rolling = true
	var text := FileAccess.get_file_as_string(CREDITS_FILE) if FileAccess.file_exists(CREDITS_FILE) else "Thank you for playing."
	for line in text.split("\n"):
		var heading := line.begins_with("# ")
		var l := _label(line.trim_prefix("# "), 34 if heading else 22, GOTHIC if heading else NEWSREADER)
		if heading:
			l.add_theme_color_override("font_color", Color(0.7, 0.62, 0.52))
		if line.strip_edges().is_empty():
			l.custom_minimum_size.y = 26.0
		_credits.add_child(l)
	_credits.visible = true
	await get_tree().process_frame
	var view := _scroll.size
	_credits.size.x = view.x
	_credits.position = Vector2(0, view.y)
	var height := _credits.get_combined_minimum_size().y
	var duration := clampf(height / 55.0, 20.0, 120.0)
	var t := create_tween()
	t.tween_property(_credits, "position:y", -height - 40.0, duration)
	while t.is_running() and not _skip:
		await get_tree().process_frame
	t.kill()
	var out := create_tween()
	out.tween_property(_credits, "modulate:a", 0.0, 1.0)
	await out.finished
	_finish()


func _unhandled_input(event: InputEvent) -> void:
	if _rolling and (event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"ui_accept")):
		_skip = true
		get_viewport().set_input_as_handled()


func _finish() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var main_scene := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if main_scene.is_empty():
		get_tree().quit()
		return
	get_tree().change_scene_to_file(main_scene)
