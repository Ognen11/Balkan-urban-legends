extends Node3D

const APPARITION = preload("res://Models/SerbianDancingLady/serbian_dancing_lady_animated.glb")
const APPARITION_LAYER := 1 << 16
const REFLECTION_LIGHT_LAYER := 1 << 15
const GLASS_LAYER := 1 << 14
const FACE_LAYER := 2
const GLASS_SIZE := Vector2(1.28, 0.98)
const SCARE_SECONDS := 1.8

@onready var _mirror_material: ShaderMaterial = $Glass.get_active_material(0)
@onready var _view: SubViewport = $Reflection
@onready var _lens: Camera3D = $Reflection/Camera3D
@onready var _bounce: OmniLight3D = $ReflectedFlashlight
@onready var _room_light: Light3D = $"../BathroomLight"
var _player: CharacterBody3D
var _apparition: Node3D
var _seen := false
var _reflecting := false


func _ready() -> void:
	_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	if not _player:
		set_process(false)
		return
	var camera: Camera3D = _player.camera
	_view.world_3d = camera.get_world_3d()
	_mirror_material.set_shader_parameter("reflection", _view.get_texture())
	_bounce.light_cull_mask = REFLECTION_LIGHT_LAYER | FACE_LAYER | APPARITION_LAYER
	for mesh: MeshInstance3D in _player.get_node("Caretaker/Model").find_children("*", "MeshInstance3D", true, false):
		mesh.layers |= REFLECTION_LIGHT_LAYER
	_lens.cull_mask = (camera.cull_mask | FACE_LAYER | APPARITION_LAYER) & ~GLASS_LAYER
	camera.cull_mask &= ~APPARITION_LAYER
	$Glass.set_deferred("layers", GLASS_LAYER)


func _process(_delta: float) -> void:
	var camera: Camera3D = _player.camera
	var view := camera.get_camera_transform()
	var eye := to_local(view.origin)
	var lit: bool = _room_light.is_visible_in_tree() or _player.flashlight.visible
	var active: bool = (camera.current and lit and eye.z > 0.25 and eye.z < 4.60
		and absf(eye.x) < 2.85 and absf(eye.y) < 1.55 and not camera.is_position_behind(global_position))
	if active != _reflecting:
		_reflecting = active
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
		_mirror_material.set_shader_parameter("reflecting", active)
		_bounce.visible = active
	if not active:
		return
	_update_lens(eye)
	if not _seen and eye.z < 3.6 and _looking_at_glass(view):
		_show_apparition(eye)


func _update_lens(eye: Vector3) -> void:
	# The mirror itself is the window for this off-axis camera, and its near
	# plane clips the wall the reflected viewpoint sits behind.
	var near_plane := eye.z + 0.015
	var ratio := near_plane / eye.z
	_lens.global_transform = Transform3D(Basis.looking_at(global_basis.z, global_basis.y),
		to_global(Vector3(eye.x, eye.y, -eye.z)))
	_lens.set_frustum(GLASS_SIZE.y * ratio, Vector2(eye.x, -eye.y) * ratio, near_plane, 55.0)


func _looking_at_glass(view: Transform3D) -> bool:
	var hit: Variant = Plane(global_basis.z, global_position).intersects_ray(view.origin, -view.basis.z)
	if not hit is Vector3:
		return false
	var point := to_local(hit)
	if absf(point.x) > GLASS_SIZE.x * 0.5 or absf(point.y) > GLASS_SIZE.y * 0.5:
		return false
	var ray := PhysicsRayQueryParameters3D.create(view.origin, hit + global_basis.z * 0.018, 1, [_player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _show_apparition(eye: Vector3) -> void:
	_seen = true
	_apparition = APPARITION.instantiate()
	for mesh: MeshInstance3D in _apparition.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = APPARITION_LAYER
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_apparition)
	var side := -1.0 if eye.x > 0.0 else 1.0
	var offset := Vector3(clampf(eye.x + side * 0.52, -2.1, 2.1),
		to_local(_player.global_position - Vector3.UP * 0.99).y, eye.z + 0.90)
	_apparition.position = offset
	_apparition.rotation.y = PI
	var light := OmniLight3D.new()
	light.light_cull_mask = APPARITION_LAYER
	light.light_color = Color(0.67, 0.78, 0.93)
	light.light_energy = 1.15
	light.omni_range = 2.4
	light.position = Vector3(-0.20, 1.50, 0.63)
	_apparition.add_child(light)
	var animation: AnimationPlayer = _apparition.get_node("AnimationPlayer")
	animation.play("StreetWalk")
	animation.seek(0.1, true)
	animation.pause()
	await get_tree().create_timer(SCARE_SECONDS, false).timeout
	_apparition.queue_free()
