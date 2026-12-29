extends StaticBody3D
## One of the three carved guardian stones (Eye, Hand, Heart). Pressing it slides the
## carved panel into its frame; the puzzle decides whether it stays or grinds back out.
## The carving glows red for as long as the stone is pressed in.

signal pressed(guardian: Node)

const PRESS := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_stone_press.wav")
const RETURN := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_stone_return.wav")

@export var symbol: StringName = &"eye"
@export var display_name := "Eye"
@export var panel_path: NodePath = ^"Panel"
@export var dust_path: NodePath = ^"Dust"
@export var press_depth := 0.075
@export_group("Glow")
@export var glow_light_color := Color(1.0, 0.05, 0.03)
@export var glow_light_energy := 5.0
@export var glow_light_range := 2.6

var is_pressed := false
var _busy := false
var _rest := Vector3.ZERO
var _tween: Tween
var _glow := 0.0
var _glow_tween: Tween
var _glow_light: OmniLight3D

@onready var panel: Node3D = get_node(panel_path)
@onready var dust: GPUParticles3D = get_node_or_null(dust_path)


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("palace_guardian")
	_rest = panel.position
	_build_glow_light()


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
	_fade_glow(1.0, 0.85 if animated else 0.0, 0.3)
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
	_fade_glow(0.0, 0.6 if animated else 0.0)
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


func _build_glow_light() -> void:
	_glow_light = OmniLight3D.new()
	_glow_light.name = "GlowLight"
	_glow_light.position = Vector3(0.0, 0.0, 0.32)
	_glow_light.light_color = glow_light_color
	_glow_light.light_intensity_lumens = 110000.0  # same scale as the candles
	_glow_light.light_specular = 0.25
	_glow_light.omni_range = glow_light_range
	_glow_light.distance_fade_enabled = true
	_glow_light.distance_fade_begin = 26.0
	_glow_light.distance_fade_length = 10.0
	add_child(_glow_light)
	_apply_glow(0.0)


func _fade_glow(target: float, duration: float, delay := 0.0) -> void:
	if _glow_tween:
		_glow_tween.kill()
	if duration <= 0.0:
		_apply_glow(target)
		return
	_glow_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_glow_tween.tween_method(_apply_glow, _glow, target, duration).set_delay(delay)


func _apply_glow(value: float) -> void:
	_glow = value
	(panel as GeometryInstance3D).set_instance_shader_parameter(&"glow", value)
	_glow_light.light_energy = glow_light_energy * value
	_glow_light.visible = value > 0.001


func _play(clip: AudioStream, volume: float) -> void:
	get_tree().call_group("world_audio", "play_at", clip, panel.global_position, &"SFX", volume, 22.0, randf_range(0.95, 1.04))


func _puff() -> void:
	if dust:
		dust.restart()
		dust.emitting = true
