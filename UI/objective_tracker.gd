extends Control

const PROGRESS_FLASH := Color("efc58c")
const COMPLETE_FLASH := Color("b4d2a2")

@onready var _card: PanelContainer = $Card
@onready var _caption: Label = $Card/Content/Caption
@onready var _meter: ProgressBar = $Card/Content/Progress
@onready var _hint: Label = $Card/Content/Hint

var _target_text := ""
var _target_progress := -1.0
var _target_hint := ""
var _motion: Tween


func present(text: String, progress: float = -1.0, hint: String = "") -> void:
	if text == _target_text and hint == _target_hint and is_equal_approx(progress, _target_progress):
		return
	var updating_progress := not _target_text.is_empty() and _meter.visible and progress >= 0.0 and hint == _target_hint
	_target_text = text
	_target_progress = progress
	_target_hint = hint
	if _motion:
		_motion.kill()
	if text.is_empty():
		_motion = create_tween().set_parallel()
		_motion.tween_property(_card, "modulate:a", 0.0, 0.16)
		_motion.tween_property(_card, "position:x", -18.0, 0.16)
		_motion.chain().tween_callback(hide)
	elif not visible:
		_apply_content(text, progress, hint)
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
		_motion.tween_callback(_apply_content.bind(text, progress, hint))
		_animate_reveal()


func _apply_content(text: String, progress: float, hint: String) -> void:
	_caption.text = text
	_caption.modulate = Color.WHITE
	_meter.visible = progress >= 0.0
	_meter.value = maxf(progress, 0.0)
	_hint.text = hint
	_hint.visible = not hint.is_empty()


func _animate_reveal() -> void:
	_motion.tween_property(_card, "position:x", 0.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.parallel().tween_property(_card, "modulate:a", 1.0, 0.26)
