extends Node
## The start of the game: an old book opens by candlelight and its pen drawings come alive, one legend to
## a page. The last page is the player on the mountain. The view goes into the drawing, through the back of
## their head, and the drawing they open their eyes to gives way to the game. Alone, Enter skips it.
## The film is made by the scripts in tools/video/book_of_legends/.

signal finished

const Player := preload("res://character_body_3d.gd")
const FILM := preload("res://Models/BookOfLegends/Videos/book_of_legends.ogv")
## A film that never starts must not hold the player for good.
const FILM_PATIENCE := 3.0
const SKIP_AFTER := 0.8
const HINT_TIME := 5.0
## The last drawing is the view the player starts with, so the game shows through it as it fades.
const FADE := 39.6
const OVER := 41.2
## Above the other overlays, below the subtitles and the menus.
const LAYER := 70
# The music and effects sliders can be turned right down; this has to be heard.
const BUS := &"Voice/Monster"

## The campaign or party that has already seen the book, so that a retry does not play it again.
static var _shown_to := ""

var elapsed := 0.0
var _player: Player
var _hidden_layers: Array[CanvasLayer] = []
var _page := Control.new()
var _film := VideoStreamPlayer.new()
var _hint: Label
var _done := false


## Once in each campaign or party. A headless game, such as a test, has nobody to show it to.
static func should_play() -> bool:
	return DisplayServer.get_name() != "headless" and _shown_to != _playthrough()


static func _playthrough() -> String:
	return "party %s" % Party.code if Party.in_game() else "solo %s" % AdventureInventory._campaign_id


func play(player: Player) -> void:
	_shown_to = _playthrough()
	_player = player
	for layer: CanvasLayer in player.find_children("*", "CanvasLayer", false, false):
		if layer.visible and layer.name != &"SettingsMenu":
			layer.hide()
			_hidden_layers.append(layer)
	# The phone already knows how to take the controls away and give them back.
	player.held_phone.begin_presentation()
	var layer := CanvasLayer.new()
	layer.layer = LAYER
	add_child(layer)
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_page)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.add_child(black)
	var frame := AspectRatioContainer.new()
	frame.ratio = 16.0 / 9.0
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.add_child(frame)
	_film.expand = true
	_film.stream = FILM
	_film.bus = BUS
	frame.add_child(_film)
	if not Party.in_game():
		_add_hint()
	_film.play()


func _add_hint() -> void:
	_hint = Label.new()
	_hint.text = "%s  Skip" % Controller.pick("Enter", "A")
	_hint.add_theme_font_size_override("font_size", 20)
	_hint.add_theme_color_override("font_color", Color("#cfc6b6"))
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 28)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.modulate.a = 0.0
	_page.add_child(_hint)


func _process(delta: float) -> void:
	if _done:
		return
	if _player.health <= 0:
		_finish()
		return
	elapsed += delta
	# It follows the film while that runs, so a slow start cannot part the two.
	if _film.is_playing() and _film.stream_position > 0.0:
		elapsed = _film.stream_position
	elif elapsed > FILM_PATIENCE:
		_finish()
		return
	if _hint:
		_hint.modulate.a = 0.75 * smoothstep(SKIP_AFTER, SKIP_AFTER + 0.4, elapsed) * smoothstep(HINT_TIME, HINT_TIME - 0.6, elapsed)
	_page.modulate.a = 1.0 - smoothstep(FADE, OVER, elapsed)
	if elapsed >= OVER:
		_finish()


# Comes before the player's own input. Menus still open with Escape.
func _input(event: InputEvent) -> void:
	if elapsed > SKIP_AFTER and not _done and not Party.in_game() and event.is_action_pressed(&"ui_accept"):
		get_viewport().set_input_as_handled()
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	_film.stop()
	_player.held_phone.end_presentation()
	for layer in _hidden_layers:
		layer.show()
	var settings: Dictionary = _player.get_node("SettingsMenu").values
	if _player.health > 0 and not settings.get("hud", true):
		_player.get_node("HealthHUD").hide()
	finished.emit()
	queue_free()
