extends Control
## Keeps the chapter's current objective. The flip phone shows it (held_phone.gd). In the Drekavac level the
## objective card stands in the top left corner as well.

## The current objective, its progress or -1, its hint, and a checklist of lines, [s]struck[/s] when done.
signal changed(text: String, progress: float, hint: String, checklist: String)
signal finished(text: String)

const PROGRESS_FLASH := Color("efc58c")
const COMPLETE_FLASH := Color("b4d2a2")

const MARKER_GLOW := Color(0.95, 0.74, 0.48)

@onready var _card: PanelContainer = $Card
@onready var _glass: ColorRect = $Card/Glass
@onready var _marker: Panel = $Card/Margin/Content/Eyebrow/Marker
@onready var _caption: Label = $Card/Margin/Content/Caption
@onready var _meter: ProgressBar = $Card/Margin/Content/Progress
@onready var _hint: Label = $Card/Margin/Content/Hint
@onready var _checklist: RichTextLabel = $Card/Margin/Content/Checklist

var text := ""
var progress := -1.0
var hint := ""
var checklist := ""
var _finished: Dictionary = {}
var _motion: Tween
var _has_card := false


func _ready() -> void:
	var level := owner.get_parent() if owner else null
	_has_card = level != null and level.has_node("FirForest")
	# The glass shader rounds its own corners, so it needs the card's pixel size.
	_glass.resized.connect(func(): _glass.material.set_shader_parameter("rect_size", _glass.size))
	var dot := StyleBoxFlat.new()
	dot.bg_color = MARKER_GLOW
	dot.set_corner_radius_all(3)
	dot.shadow_color = Color(MARKER_GLOW, 0.55)
	dot.shadow_size = 5
	_marker.add_theme_stylebox_override(&"panel", dot)
	_card.minimum_size_changed.connect(_card.reset_size, CONNECT_DEFERRED)
	AdventureInventory.item_added.connect(_on_item_added)
	for quest: StringName in _chapter_quests():
		if AdventureInventory.quest_complete(quest):
			mark_finished.call_deferred(_chapter_quests()[quest])


func present_checklist(bbcode: String) -> void:
	present("", -1.0, "", bbcode)


func present(next_text: String, next_progress: float = -1.0, next_hint: String = "", next_checklist: String = "") -> void:
	if next_text == text and next_hint == hint and next_checklist == checklist and is_equal_approx(next_progress, progress):
		return
	# "Offerings found: 1/4" and "Offerings found: 2/4" are one task.
	var before := text.get_slice(":", 0)
	if not before.is_empty() and before != next_text.get_slice(":", 0) and not (next_text.is_empty() and next_checklist.is_empty()):
		mark_finished(before)
	for line in next_checklist.split("\n", false):
		if line.begins_with("[s]"):
			mark_finished(line.replace("[s]", "").replace("[/s]", ""))
	if _has_card:
		_show_card(next_text, next_progress, next_hint, next_checklist)
	text = next_text
	progress = next_progress
	hint = next_hint
	checklist = next_checklist
	changed.emit(text, progress, hint, checklist)


## Slides the card in, out, or over to the next objective. Called before the new one is stored.
func _show_card(next_text: String, next_progress: float, next_hint: String, next_checklist: String) -> void:
	var updating_progress := not text.is_empty() and _meter.visible and next_progress >= 0.0 and next_hint == hint
	if _motion:
		_motion.kill()
	if next_text.is_empty() and next_checklist.is_empty():
		_motion = create_tween().set_parallel()
		_motion.tween_property(_card, "modulate:a", 0.0, 0.16)
		_motion.tween_property(_card, "position:x", -18.0, 0.16)
		_motion.chain().tween_callback(hide)
	elif not visible:
		_apply_content(next_text, next_progress, next_hint, next_checklist)
		_card.position.x = -18.0
		_card.modulate.a = 0.0
		show()
		_motion = create_tween()
		_animate_reveal()
	elif updating_progress:
		_caption.text = next_text
		_caption.modulate = COMPLETE_FLASH if next_progress >= 1.0 else PROGRESS_FLASH
		_motion = create_tween().set_parallel()
		_motion.tween_property(_meter, "value", next_progress, 0.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_motion.tween_property(_caption, "modulate", Color.WHITE, 0.50)
		_motion.tween_property(_card, "modulate:a", 1.0, 0.20)
		_motion.tween_property(_card, "position:x", 0.0, 0.24)
	else:
		_motion = create_tween()
		_motion.tween_property(_card, "modulate:a", 0.0, 0.12)
		_motion.parallel().tween_property(_card, "position:x", -20.0, 0.12)
		_motion.tween_callback(_apply_content.bind(next_text, next_progress, next_hint, next_checklist))
		_animate_reveal()


func _apply_content(new_text: String, new_progress: float, new_hint: String, new_checklist: String) -> void:
	_caption.text = new_text
	_caption.visible = not new_text.is_empty()
	_caption.modulate = Color.WHITE
	_checklist.text = new_checklist
	_checklist.visible = not new_checklist.is_empty()
	_meter.visible = new_progress >= 0.0
	_meter.value = maxf(new_progress, 0.0)
	_hint.text = new_hint
	_hint.visible = not new_hint.is_empty()


func _animate_reveal() -> void:
	_motion.tween_property(_card, "position:x", 0.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.parallel().tween_property(_card, "modulate:a", 1.0, 0.26)


## Leaves the current objective without finishing it, for when another quest takes over.
func set_aside() -> void:
	text = ""
	checklist = ""


func mark_finished(task: String) -> void:
	if task.is_empty() or _finished.has(task):
		return
	_finished[task] = true
	finished.emit(task)


func _chapter_quests() -> Dictionary:
	var level := owner.get_parent() if owner else null
	if level == null:
		return {}
	if level.is_in_group(&"city_level"):
		return AdventureInventory.CITY_QUESTS
	return AdventureInventory.SCROLL_QUESTS if level.scene_file_path == "res://baba_roga.tscn" else {}


func _on_item_added(item: StringName) -> void:
	if AdventureInventory.quest_complete(item):
		mark_finished(_chapter_quests().get(item, ""))
