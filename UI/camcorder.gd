extends CanvasLayer

const FRAME := Rect2(0.14, 0.15, 0.72, 0.70)
const SHOT_COOLDOWN := 0.50

@export_range(4.0, 30.0, 0.5) var photo_range := 18.0

@onready var viewfinder: ColorRect = $Viewfinder
@onready var flash: ColorRect = $Flash
@onready var shutter: AudioStreamPlayer = $Shutter
@onready var controls: Label = $Controls
var flash_tween: Tween
var cooldown := 0.0
var normal_fov := 75.0


func _ready() -> void:
	viewfinder.material.set_shader_parameter("frame_bounds", Vector4(FRAME.position.x, FRAME.position.y, FRAME.end.x, FRAME.end.y))


func set_active(enabled: bool) -> void:
	if visible == enabled:
		return
	visible = enabled
	var camera: Camera3D = owner.camera
	if enabled:
		normal_fov = camera.fov
		camera.fov = normal_fov * 0.88
		var bindings := InputMap.action_get_events("camera_mode")
		var key := bindings[0] as InputEventKey if not bindings.is_empty() else null
		var key_label := OS.get_keycode_string(key.physical_keycode) if key else "C"
		controls.text = "LMB  Photograph    %s / RMB  Exit" % key_label
	else:
		camera.fov = normal_fov
		if flash_tween:
			flash_tween.kill()
		flash.color.a = 0.0


func _process(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)


func take_photo() -> void:
	if not visible or cooldown > 0.0:
		return
	cooldown = SHOT_COOLDOWN
	shutter.play()
	if flash_tween:
		flash_tween.kill()
	flash.color.a = 0.62
	flash_tween = create_tween()
	flash_tween.tween_property(flash, "color:a", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var camera: Camera3D = owner.camera
	if not _has_clear_subject(camera):
		owner.show_interaction_message("Get closer and keep Baba Roga in the frame.")
	elif AdventureInventory.complete_quest(AdventureInventory.PHOTO_QUEST):
		owner.show_interaction_message("Baba Roga photographed.")
	else:
		owner.show_interaction_message("Photo taken.")


func _has_clear_subject(camera: Camera3D) -> bool:
	var origin := camera.get_camera_transform().origin
	var viewport := camera.get_viewport().get_visible_rect()
	var space := camera.get_world_3d().direct_space_state
	for subject: CharacterBody3D in get_tree().get_nodes_in_group("baba_roga_photo_subject"):
		var points: PackedVector3Array = subject.photo_subject_points()
		if points.is_empty():
			continue
		var clear := true
		for point in points:
			if origin.distance_squared_to(point) > photo_range * photo_range or camera.is_position_behind(point):
				clear = false
				break
			var screen_position := (camera.unproject_position(point) - viewport.position) / viewport.size
			if not FRAME.has_point(screen_position):
				clear = false
				break
			var ray := PhysicsRayQueryParameters3D.create(origin, point, 1, [owner.get_rid(), subject.get_rid()])
			ray.hit_from_inside = true
			if not space.intersect_ray(ray).is_empty():
				clear = false
				break
		if clear:
			return true
	return false
