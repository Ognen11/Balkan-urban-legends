extends Node3D

const LATCH := preload("res://SFX/BabaRogaSFX/wooden_latch.mp3")


class Drawer extends AnimatableBody3D:
	var visual: MeshInstance3D
	var closed_position: Vector3
	var opened := false
	var motion: Tween

	func glow_parts() -> Array:
		return [visual]

	func interaction_prompt(key_label: String) -> String:
		return "%s  %s drawer" % [key_label, "Close" if opened else "Open"]

	func interact(player: CharacterBody3D) -> void:
		if not opened and player.global_position.distance_to(global_position) < 0.65:
			return
		opened = not opened
		if motion:
			motion.kill()
		var target := closed_position + Vector3.FORWARD * (0.24 if opened else 0.0)
		motion = create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		motion.tween_property(self, "position", target, 0.32)
		motion.tween_property(visual, "position", target, 0.32)
		get_tree().call_group("world_audio", "play_at", LATCH, global_position, &"SFX", -13.0, 13.0)
		get_tree().call_group("world_audio", "report_noise", global_position, 10.0)


func _ready() -> void:
	for node in get_children():
		if node is not MeshInstance3D or not String(node.name).contains("_drawer_"):
			continue
		var bounds: AABB = node.get_aabb()
		var drawer := Drawer.new()
		drawer.name = String(node.name) + "_interaction"
		drawer.visual = node
		drawer.closed_position = node.position
		drawer.transform = node.transform
		drawer.add_to_group("interactable")
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = bounds.size
		collider.shape = shape
		collider.position = bounds.get_center()
		drawer.add_child(collider)
		add_child(drawer)
