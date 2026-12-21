extends Control

const PROGRESS_FLASH := Color("efc58c")
const COMPLETE_FLASH := Color("b4d2a2")

const MARKER_GLOW := Color(0.95, 0.74, 0.48)

@onready var _card: PanelContainer = $Card
@onready var _glass: ColorRect = $Card/Glass
@onready var _marker: Panel = $Card/Margin/Content/Eyebrow/Marker
@onready var _caption: Label = $Card/Margin/Content/Caption
@onready var _checklist: RichTextLabel = $Card/Margin/Content/Checklist
@onready var _meter: ProgressBar = $Card/Margin/Content/Progress
@onready var _hint: Label = $Card/Margin/Content/Hint

var _target_text := ""
var _target_progress := -1.0
var _target_hint := ""
var _target_checklist := ""
var _motion: Tween


func _ready() -> void:
	_card.minimum_size_changed.connect(_card.reset_size, CONNECT_DEFERRED)
	# The glass shader rounds its own corners, so it needs the card's pixel size.
	_glass.resized.connect(func(): _glass.material.set_shader_parameter("rect_size", _glass.size))
	var dot := StyleBoxFlat.new()
	dot.bg_color = MARKER_GLOW
	dot.set_corner_radius_all(3)
	dot.shadow_color = Color(MARKER_GLOW, 0.55)
	dot.shadow_size = 5
	_marker.add_theme_stylebox_override(&"panel", dot)


func present_checklist(bbcode: String) -> void:
	present("", -1.0, "", bbcode)


func present(text: String, progress: float = -1.0, hint: String = "", checklist: String = "") -> void:
	if text == _target_text and hint == _target_hint and checklist == _target_checklist and is_equal_approx(progress, _target_progress):
		return
	var updating_progress := not _target_text.is_empty() and _meter.visible and progress >= 0.0 and hint == _target_hint
	_target_text = text
	_target_progress = progress
	_target_hint = hint
	_target_checklist = checklist
	if _motion:
		_motion.kill()
	if text.is_empty() and checklist.is_empty():
		_motion = create_tween().set_parallel()
		_motion.tween_property(_card, "modulate:a", 0.0, 0.16)
		_motion.tween_property(_card, "position:x", -18.0, 0.16)
		_motion.chain().tween_callback(hide)
	elif not visible:
		_apply_content(text, progress, hint, checklist)
		_card.position.x = -18.0
		_card.modulate.a = 0.0
		show()
		_motion = create_tween()
		_animate_reveal()
	elif updating_progress:
		_caption.text = text
		_caption.modulate = COMPLETE_FLASH if progress >= 1.0 else PROGRESS_FLASH
		_motion = create_tween().set_parallel()
		_motion.tween_property(_meter, "value", progress, 0.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_motion.tween_property(_caption, "modulate", Color.WHITE, 0.50)
		_motion.tween_property(_card, "modulate:a", 1.0, 0.20)
		_motion.tween_property(_card, "position:x", 0.0, 0.24)
	else:
		_motion = create_tween()
		_motion.tween_property(_card, "modulate:a", 0.0, 0.12)
		_motion.parallel().tween_property(_card, "position:x", -20.0, 0.12)
		_motion.tween_callback(_apply_content.bind(text, progress, hint, checklist))
		_animate_reveal()


func _apply_content(text: String, progress: float, hint: String, checklist: String) -> void:
	_caption.text = text
	_caption.visible = not text.is_empty()
	_caption.modulate = Color.WHITE
	_checklist.text = checklist
	_checklist.visible = not checklist.is_empty()
	_meter.visible = progress >= 0.0
	_meter.value = maxf(progress, 0.0)
	_hint.text = hint
	_hint.visible = not hint.is_empty()


func _animate_reveal() -> void:
	_motion.tween_property(_card, "position:x", 0.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.parallel().tween_property(_card, "modulate:a", 1.0, 0.26)
