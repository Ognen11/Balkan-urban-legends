extends StaticBody3D
## One of the three carved guardian stones (Eye, Hand, Heart). Pressing it slides the
## carved panel into its frame; the puzzle decides whether it stays or grinds back out.

signal pressed(guardian: Node)

const PRESS := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_stone_press.wav")
const RETURN := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_stone_return.wav")

@export var symbol: StringName = &"eye"
@export var display_name := "Eye"
@export var panel_path: NodePath = ^"Panel"
@export var dust_path: NodePath = ^"Dust"
@export var press_depth := 0.075

var is_pressed := false
var _busy := false
var _rest := Vector3.ZERO
var _tween: Tween

@onready var panel: Node3D = get_node(panel_path)
@onready var dust: GPUParticles3D = get_node_or_null(dust_path)


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("palace_guardian")
	_rest = panel.position


func interaction_prompt(key_label: String) -> String:
	if is_pressed:
		return "The carved %s is pressed into the wall" % display_name.to_lower()
	return "%s  Press the carved %s" % [key_label, display_name.to_lower()]


func interact(_player: CharacterBody3D) -> void:
	if is_pressed or _busy:
		return
	Party.share_progress("palace", [str(get_tree().current_scene.get_path_to(self))])
	pressed.emit(self)


## A friend pressed it.
func apply_party_use() -> void:
	if not is_pressed and not _busy:
		pressed.emit(self)


func press_in(animated := true) -> void:
	is_pressed = true
	var target := _rest - Vector3(0, 0, press_depth)
	if not animated:
		panel.position = target
		return
	_busy = true
	_play(PRESS, -6.0)
	_puff()
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# a short catch at the start sells the weight of the block
	_tween.tween_property(panel, "position", _rest - Vector3(0, 0, press_depth * 0.15), 0.18)
	_tween.tween_interval(0.12)
	_tween.tween_property(panel, "position", target, 0.85)
	_tween.tween_callback(func() -> void: _busy = false)


func release(animated := true) -> void:
	is_pressed = false
	if not animated:
		panel.position = _rest
		return
	_busy = true
	_play(RETURN, -8.0)
	_puff()
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(panel, "position", _rest, 0.75)
	_tween.tween_callback(func() -> void: _busy = false)


func _play(clip: AudioStream, volume: float) -> void:
	get_tree().call_group("world_audio", "play_at", clip, panel.global_position, &"SFX", volume, 22.0, randf_range(0.95, 1.04))


func _puff() -> void:
	if dust:
		dust.restart()
		dust.emitting = true
