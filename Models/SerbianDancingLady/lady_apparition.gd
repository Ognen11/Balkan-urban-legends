extends RefCounted

const MODEL = preload("res://Models/SerbianDancingLady/serbian_dancing_lady_animated.glb")
const LAUGH = preload("res://SFX/SerbianDancingLadySFX/creepy_laugh_mirror.mp3")
const SCARE_SECONDS := 1.8


static func appear(parent: Node3D, point: Vector3, facing: float, layer: int) -> Node3D:
	var apparition: Node3D = MODEL.instantiate()
	apparition.name = "LadyApparition"
	for mesh: MeshInstance3D in apparition.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = layer
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(apparition)
	apparition.position = point
	apparition.rotation.y = facing
	apparition.reset_physics_interpolation()

	var light := OmniLight3D.new()
	light.light_cull_mask = layer
	light.light_color = Color(0.67, 0.78, 0.93)
	light.light_energy = 1.15
	light.omni_range = 2.4
	light.position = Vector3(-0.20, 1.50, 0.63)
	apparition.add_child(light)
	var animation := apparition.get_node("AnimationPlayer") as AnimationPlayer
	animation.play("StreetWalk")
	animation.seek(0.1, true)
	animation.pause()
	parent.get_tree().call_group(&"world_audio", &"play_at", LAUGH,
		apparition.global_position + Vector3.UP * 1.5, &"Voice/Monster", -5.0, 28.0)
	parent.get_tree().create_timer(SCARE_SECONDS, false).timeout.connect(apparition.queue_free)
	return apparition
