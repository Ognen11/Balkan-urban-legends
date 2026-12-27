extends AnimatableBody3D
## Stone bookshelf in the laboratory. When the guardians are solved it recesses into the
## wall and slides sideways on hidden runners, exposing the stair to the storage vault.
## The body is an AnimatableBody3D moved from the physics step, so its collision follows.

const GRIND := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_shelf_grind.wav")

@export var recess := Vector3(0, 0, -0.62)
@export var slide := Vector3(1.86, 0, 0)
@export var recess_time := 2.2
@export var slide_time := 3.8
@export var dust_paths: Array[NodePath] = []

var is_open := false
var _closed := Vector3.ZERO
var _animator: AnimationPlayer


func _ready() -> void:
	sync_to_physics = true
	_closed = position
	add_to_group("interactable")
	_animator = get_node_or_null("../SecretShelfAnimation") as AnimationPlayer


## As big as a wall, and only there to be examined.
func glow_parts() -> Array:
	return []


func interaction_prompt(key_label: String) -> String:
	if is_open:
		return ""
	return "%s  Examine the stone shelf" % key_label


func interact(player: CharacterBody3D) -> void:
	if is_open:
		return
	player.show_interaction_message("The shelf is cut from the wall itself. Something behind it is hollow.")


func open(animated := true) -> void:
	if is_open:
		return
	is_open = true
	remove_from_group("interactable")
	PalaceState.set_flag("shelf_open")
	if not animated:
		position = _closed + recess + slide
		return
	get_tree().call_group("world_audio", "play_at", GRIND, global_position + Vector3.UP * 1.2, &"SFX", -1.0, 40.0)
	for path in dust_paths:
		var dust := get_node_or_null(path) as GPUParticles3D
		if dust:
			dust.restart()
			dust.emitting = true
	if _animator and _animator.has_animation(&"open"):
		_animator.play(&"open")
		return
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(self, "position", _closed + recess, recess_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_interval(0.35)
	tween.tween_property(self, "position", _closed + recess + slide, slide_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
