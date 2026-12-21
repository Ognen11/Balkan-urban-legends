extends Node
## Mid-chapter checkpoints for solo play.
##
## A level asks for a checkpoint when the player reaches a milestone. The save is written once the
## player is out of a monster's hands, and a retry starts at the nearest of the level's own safe
## anchors, never at the exact spot of the save. Co-op keeps retrying from the start of the chapter.

const FLAG_ROOT := "checkpoint/"
const SETTLE_TIME := 0.6
const MIN_CHARGE := 50.0

## True when this visit to the level continues from a mid-chapter checkpoint.
var resumed := false
var _player: CharacterBody3D
var _chapter := ""
var _anchors: Array[Transform3D] = []
var _pending := false
var _settle_left := 0.0
var _toast: Label
var _toast_motion: Tween


## The first anchor is where the chapter begins. Anchors hold the player's body position and facing.
func setup(player: CharacterBody3D, chapter: String, anchors: Array[Transform3D]) -> void:
	_player = player
	_chapter = chapter
	_anchors = anchors
	if Party.in_game():
		return
	var saved: Variant = AdventureInventory.world_flags.get(_key("anchor"))
	if saved is not int or saved < 0 or saved >= _anchors.size():
		return
	resumed = true
	_player.global_position = _anchors[saved].origin
	_player.rotation.y = _anchors[saved].basis.get_euler().y
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()


func _key(label: String) -> String:
	return "%s%s/%s" % [FLAG_ROOT, _chapter, label]


func mark(label: String, value: Variant = true) -> void:
	if not Party.in_game():
		AdventureInventory.world_flags[_key(label)] = value


func marked(label: String) -> Variant:
	return null if Party.in_game() else AdventureInventory.world_flags.get(_key(label))


## Several milestones in the same moment become one save.
func request() -> void:
	if Party.in_game() or not is_instance_valid(_player):
		return
	_pending = true
	_settle_left = SETTLE_TIME


func _physics_process(delta: float) -> void:
	if not _pending:
		return
	_settle_left -= delta
	if _settle_left > 0.0 or _player.health <= 0 or is_instance_valid(_player.captor):
		return
	_pending = false
	mark("anchor", _nearest_anchor())
	AdventureInventory.save_progress(MIN_CHARGE)
	_announce()


func _nearest_anchor() -> int:
	var nearest := 0
	for index in _anchors.size():
		if (_anchors[index].origin.distance_squared_to(_player.global_position)
				< _anchors[nearest].origin.distance_squared_to(_player.global_position)):
			nearest = index
	return nearest


func _announce() -> void:
	if not _toast:
		var layer := CanvasLayer.new()
		layer.layer = 20
		add_child(layer)
		_toast = Label.new()
		_toast.text = "Progress saved"
		_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_toast.add_theme_font_size_override(&"font_size", 18)
		_toast.add_theme_color_override(&"font_color", Color(0.86, 0.80, 0.72))
		_toast.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.8))
		_toast.add_theme_constant_override(&"outline_size", 4)
		_toast.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_toast.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_toast.offset_right = -28.0
		_toast.offset_top = 24.0
		layer.add_child(_toast)
	if _toast_motion:
		_toast_motion.kill()
	_toast.modulate.a = 0.0
	_toast_motion = create_tween()
	_toast_motion.tween_property(_toast, "modulate:a", 1.0, 0.3)
	_toast_motion.tween_interval(1.8)
	_toast_motion.tween_property(_toast, "modulate:a", 0.0, 0.8)
