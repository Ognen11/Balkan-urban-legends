extends CanvasLayer
## Ending of the campaign: the uploaded photo, then a credits roll. The player can return to the
## main menu or quit at any time.

const Credits := preload("res://UI/credits.gd")
const SERIF := preload("res://UI/Fonts/Newsreader.ttf")
const PHOTO_HOLD := 6.0
const ROLL_SPEED := 62.0
const FAST_ROLL_SPEED := 340.0
const HEADING := Color(0.94, 0.86, 0.76)
const NAME := Color(0.86, 0.80, 0.72)
const DETAIL := Color(0.58, 0.53, 0.47)

@onready var _content: Control = $Veil/Center/Content
@onready var _credits: Control = $Veil/Credits
@onready var _scroll: VBoxContainer = $Veil/Credits/Scroll
@onready var _return_button: Button = $Veil/Actions/ReturnToMenu
@onready var _hint: Label = $Veil/Hint
var _rolling := false
var _leaving := false


func _ready() -> void:
	_build_credits()
	Controller.device_changed.connect(func(_pad: bool): _refresh_hint())
	_refresh_hint()


func present(photo: Texture2D) -> void:
	$Veil/Center/Content/Photo.texture = photo
	$Veil.modulate.a = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	AdventureInventory.mark_campaign_finished()
	var tween := create_tween()
	tween.tween_property($Veil, "modulate:a", 1.0, 0.65)
	tween.tween_interval(PHOTO_HOLD)
	tween.tween_property(_content, "modulate:a", 0.0, 1.2)
	tween.tween_callback(_start_roll)
	_return_button.grab_focus()


func _start_roll() -> void:
	_content.hide()
	_credits.show()
	_scroll.position.y = _credits.size.y
	_rolling = true


func _process(delta: float) -> void:
	if not _rolling:
		return
	var fast := Input.is_action_pressed(&"interact")
	_scroll.position.y -= (FAST_ROLL_SPEED if fast else ROLL_SPEED) * delta
	# Stop with the closing line centred once the roll has finished.
	var resting := (_credits.size.y - 60.0) * 0.5 - _scroll.size.y + 60.0
	if _scroll.position.y <= resting:
		_scroll.position.y = resting
		_rolling = false


func _build_credits() -> void:
	_spacer(40)
	_line("BALKAN URBAN LEGENDS", 64, HEADING, SERIF)
	_spacer(120)
	for section: Array in Credits.SECTIONS:
		_line(str(section[0]).to_upper(), 18, DETAIL)
		_spacer(4)
		for entry: String in section[1]:
			var parts := entry.split("|")
			_line(parts[0], 30, NAME, SERIF)
			if parts.size() > 1:
				_line(parts[1], 18, DETAIL)
				_spacer(6)
		_spacer(70)
	_spacer(160)
	_line(Credits.CLOSING, 44, HEADING, SERIF)


func _line(text: String, size: int, color: Color, font: Font = null) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if font:
		label.add_theme_font_override("font", font)
	_scroll.add_child(label)


func _spacer(height: float) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(gap)


func _refresh_hint() -> void:
	_hint.text = ("Hold %s to speed up the credits" % Controller.binding_label(&"interact", "E"))


func _return_to_menu() -> void:
	if _leaving:
		return
	_leaving = true
	if Party.in_game():
		Party.leave_game()
		return
	AdventureInventory.close_campaign()
	get_tree().paused = false
	if get_tree().change_scene_to_file(Party.Relay.MENU) != OK:
		_leaving = false


func _quit() -> void:
	get_tree().quit()
