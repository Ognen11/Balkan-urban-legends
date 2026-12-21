extends Node3D
## Plays once, right after the blood is taken: the ruin goes silent, something heavy
## lands above the vault, dust sifts down and a distorted cry rolls through the palace.
## The player keeps full control and every exit stays open.

const IMPACT := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_heavy_impact.wav")
const DEBRIS := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_debris_trickle.wav")
const CRY := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_creature_cry_distant.wav")

@export var cry_origin_path: NodePath
@export var dust_paths: Array[NodePath] = []
@export var lab_door_path: NodePath
@export var silence_db := -38.0

var _running := false


func _ready() -> void:
	AdventureInventory.item_added.connect(_on_item_added)


func _on_item_added(item_id: StringName) -> void:
	if item_id != PalaceState.BLOOD_ITEM or _running or PalaceState.get_flag("horror_done"):
		return
	PalaceState.set_flag("horror_done")
	_run()


func _run() -> void:
	_running = true
	var tree := get_tree()
	var player := tree.get_first_node_in_group("player") as Node3D
	var ambience_bus := AudioServer.get_bus_index(&"Ambience")
	var original_db := AudioServer.get_bus_volume_db(ambience_bus) if ambience_bus >= 0 else 0.0
	tree.call_group("palace_ambience", "set_suppressed", true)
	await tree.create_timer(0.7, false).timeout
	if ambience_bus >= 0:
		var hush := create_tween()
		hush.tween_method(func(v: float) -> void: AudioServer.set_bus_volume_db(ambience_bus, v), original_db, original_db + silence_db, 1.1)
	await tree.create_timer(1.9, false).timeout
	if is_instance_valid(player):
		var above := player.global_position + Vector3(0.6, 3.1, -0.8)
		tree.call_group("world_audio", "play_at", IMPACT, above, &"SFX", 2.0, 45.0)
		_shake(player, 0.9, 0.022)
		await tree.create_timer(0.18, false).timeout
		for path in dust_paths:
			var dust := get_node_or_null(path) as GPUParticles3D
			if dust:
				dust.global_position = Vector3(player.global_position.x + randf_range(-1.2, 1.2), dust.global_position.y, player.global_position.z + randf_range(-1.2, 1.2))
				dust.restart()
				dust.emitting = true
		tree.call_group("world_audio", "play_at", DEBRIS, above, &"SFX", -4.0, 20.0)
	var door := get_node_or_null(lab_door_path)
	await tree.create_timer(1.6, false).timeout
	if door and door.get("is_open") and door.has_method("toggle"):
		door.toggle(false, true)
	await tree.create_timer(0.9, false).timeout
	var cry_origin := get_node_or_null(cry_origin_path) as Node3D
	var origin := cry_origin.global_position if cry_origin else global_position + Vector3(0, 12, 0)
	tree.call_group("world_audio", "play_at", CRY, origin, &"Voice/Monster", 3.0, 160.0)
	if is_instance_valid(player):
		player.change_mental_health(-6.0)
	await tree.create_timer(5.5, false).timeout
	if ambience_bus >= 0:
		var back := create_tween()
		back.tween_method(func(v: float) -> void: AudioServer.set_bus_volume_db(ambience_bus, v), AudioServer.get_bus_volume_db(ambience_bus), original_db, 6.0)
	tree.call_group("palace_ambience", "set_suppressed", false)
	PalaceState.save_progress()
	_running = false


func _shake(player: Node, duration: float, strength: float) -> void:
	var camera: Camera3D = player.get("camera")
	if not camera or not bool(player.get_meta(&"camera_shake", true)):
		return
	var tween := create_tween()
	var steps := int(duration / 0.04)
	for i in steps:
		var falloff := pow(1.0 - float(i) / steps, 1.6)
		tween.tween_property(camera, "h_offset", randf_range(-1, 1) * strength * falloff, 0.04)
		tween.parallel().tween_property(camera, "v_offset", randf_range(-1, 1) * strength * falloff, 0.04)
	tween.tween_property(camera, "h_offset", 0.0, 0.1)
	tween.parallel().tween_property(camera, "v_offset", 0.0, 0.1)
