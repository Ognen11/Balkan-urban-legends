extends CanvasLayer
## Black over everything while one chapter gives way to the next. It lives under the root, so it
## outlasts the old scene, and opens once the new one is on screen.

const SETTLE_FRAMES := 12
const OPEN_SECONDS := 2.2

## 0 is fully open, 1 is black.
var closed := 0.0:
	set(value):
		closed = value
		_black.color.a = value
var _black := ColorRect.new()


func _init() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_black.color = Color(0.0, 0.0, 0.0, 0.0)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_black)


func _ready() -> void:
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_tree().scene_changed.connect(open)


func open() -> void:
	# The first frames of a level compile shaders and stream textures in; keep those hidden.
	for frame in SETTLE_FRAMES:
		await get_tree().process_frame
	var fade := create_tween()
	fade.tween_property(self, "closed", 0.0, OPEN_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_callback(queue_free)
