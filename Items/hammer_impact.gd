extends RefCounted
## What the sledgehammer does to whatever it meets: the right sound, and dust and splinters or sparks.

const Sounds := preload("res://SFX/interaction_sounds.gd")
const LOOKS := {
	&"hit_wood": {colour = Color(0.34, 0.23, 0.14), count = 16, speed = 2.6, size = 0.020, volume = -6.0},
	&"hit_stone": {colour = Color(0.46, 0.44, 0.41), count = 22, speed = 3.0, size = 0.016, volume = -6.0},
	&"hit_metal": {colour = Color(1.0, 0.62, 0.22), count = 12, speed = 4.4, size = 0.007, volume = -8.0},
	&"hit_dirt": {colour = Color(0.20, 0.15, 0.10), count = 20, speed = 2.0, size = 0.018, volume = -7.0},
}


static func show_at(impact: Dictionary, player: CharacterBody3D) -> void:
	var collider: Node = impact.collider
	var kind := _kind_of(collider, impact, player)
	var look: Dictionary = LOOKS[kind]
	Sounds.play(player, kind, impact.position, look.volume, 32.0)
	player.get_tree().call_group(&"world_audio", &"report_noise", impact.position, 20.0)
	var chips := CPUParticles3D.new()
	var chip := BoxMesh.new()
	chip.size = Vector3(1.0, 0.5, 0.7) * float(look.size)
	var material := StandardMaterial3D.new()
	material.albedo_color = look.colour
	if kind == &"hit_metal":
		material.emission_enabled = true
		material.emission = look.colour
		material.emission_energy_multiplier = 3.0
	chip.material = material
	chips.mesh = chip
	chips.amount = look.count
	chips.one_shot = true
	chips.explosiveness = 0.95
	chips.lifetime = 0.35 if kind == &"hit_metal" else 0.8
	chips.direction = impact.normal
	chips.spread = 52.0
	chips.initial_velocity_min = look.speed * 0.3
	chips.initial_velocity_max = look.speed
	chips.angle_max = 360.0
	chips.angular_velocity_max = 500.0
	chips.scale_amount_min = 0.4
	chips.scale_amount_max = 1.3
	chips.finished.connect(chips.queue_free)
	player.get_tree().current_scene.add_child(chips)
	chips.global_position = impact.position + impact.normal * 0.03
	chips.emitting = true


static func _kind_of(collider: Node, impact: Dictionary, player: CharacterBody3D) -> StringName:
	if collider.is_in_group(&"gramophone"):
		return &"hit_wood"
	var node := collider
	while node and node != player.get_tree().current_scene:
		if node.is_in_group(&"interactable_door"):
			return &"hit_wood"
		if node.is_in_group(&"city_vehicle"):
			return &"hit_metal"
		node = node.get_parent()
	var label := collider.name.to_lower()
	for word: String in ["wood", "plank", "crate", "table", "bench", "cabinet", "tree", "trunk", "fence"]:
		if word in label:
			return &"hit_wood"
	for word: String in ["lamp", "pole", "railing", "trash", "metal", "fridge", "ladder"]:
		if word in label:
			return &"hit_metal"
	# Flat ground: what it sounds like to walk on decides.
	if impact.normal.y > 0.7:
		var audio := player.get_tree().get_first_node_in_group(&"world_audio")
		var surface: StringName = audio._surface(impact.position) if audio else &"stone"
		return {&"wood": &"hit_wood", &"stone": &"hit_stone", &"gravel": &"hit_stone"}.get(surface, &"hit_dirt")
	return &"hit_stone"
