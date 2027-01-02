extends Node3D

const Sounds := preload("res://SFX/interaction_sounds.gd")


class Drawer extends AnimatableBody3D:
	var visual: MeshInstance3D
	var closed_position: Vector3
	var opened := false
	var motion: Tween
	## The lower edge of its front, where the fingers go under it.
	var handle: Vector3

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
		var careful: bool = player.touch_manner() == &"ease"
		var time := 0.75 if careful else 0.34
		var wait: float = player.emotes.reach_for(self, handle, time, player.emotes.REACH_TIME, player.emotes.PALM_UP)
		player.feel.lean_to(to_global(handle))
		var target := closed_position + Vector3.FORWARD * (0.24 if opened else 0.0)
		motion = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		motion.tween_interval(maxf(wait, 0.01))
		motion.tween_callback(_start_moving.bind(careful))
		motion.tween_method(_slide_to, position, target, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		if careful:
			return
		# The box comes up against the end of its grooves.
		motion.tween_callback(func() -> void: player.feel.kick(Vector3(-0.4, 0.0, 0.0), Vector3(0.0, 0.0, 0.7 if opened else -0.7)))
		motion.tween_method(_slide_to, target, target.lerp(closed_position, 0.06) if opened else target + Vector3.FORWARD * 0.008, 0.07)
		motion.tween_method(_slide_to, target.lerp(closed_position, 0.06) if opened else target + Vector3.FORWARD * 0.008, target, 0.14)

	func _start_moving(careful: bool) -> void:
		Sounds.play(self, &"drawer", global_position, -22.0 if careful else -11.0, 13.0)
		get_tree().call_group("world_audio", "report_noise", global_position, 4.0 if careful else 10.0)

	func _slide_to(at: Vector3) -> void:
		position = at
		visual.position = at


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
		drawer.handle = bounds.get_center() + Vector3(0.0, -bounds.size.y * 0.5, -bounds.size.z * 0.5)
		drawer.add_to_group("interactable")
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = bounds.size
		collider.shape = shape
		collider.position = bounds.get_center()
		drawer.add_child(collider)
		add_child(drawer)
