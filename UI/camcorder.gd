extends CanvasLayer

const FRAME := Rect2(0.14, 0.15, 0.72, 0.70)
const SHOT_COOLDOWN := 0.50
const PHOTO_WIDTH := 960
const Arm := preload("res://Models/Player/Emotes/first_person_arm.gd")

@export_range(4.0, 30.0, 0.5) var photo_range := 18.0

@onready var viewfinder: ColorRect = $Viewfinder
@onready var flash: ColorRect = $Flash
@onready var shutter: AudioStreamPlayer = $Shutter
@onready var controls: Label = $Controls
var flash_tween: Tween
var cooldown := 0.0
var normal_fov := 75.0
var taking_photo := false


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
	if not visible or cooldown > 0.0 or taking_photo:
		return
	cooldown = SHOT_COOLDOWN
	shutter.play()
	if flash_tween:
		flash_tween.kill()
	flash.color.a = 0.62
	flash_tween = create_tween()
	flash_tween.tween_property(flash, "color:a", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var camera: Camera3D = owner.camera
	var level := owner.get_parent()
	if level.is_in_group("city_level"):
		await _take_dance_photo(level, camera)
		return
	if not _has_clear_subject(camera):
		owner.show_interaction_message("Frame Baba Roga and the pot while she is stirring.")
		return
	if AdventureInventory.photo_texture():
		owner.show_interaction_message("You already have a photo of Baba Roga.")
		return
	if not AdventureInventory.has_space():
		owner.show_interaction_message("Make room in your inventory for the photo.")
		return
	taking_photo = true
	var photo := await _capture_frame(camera)
	taking_photo = false
	if owner.health <= 0:
		return
	if not photo:
		owner.show_interaction_message("The photo didn't develop. Try again.")
	elif AdventureInventory.take(AdventureInventory.PHOTO_QUEST, "Photo of Baba Roga", "", null, photo):
		owner._refresh_inventory()
		owner.show_interaction_message("Got a photo of Baba Roga stirring the pot.")
	else:
		owner.show_interaction_message("Make room in your inventory for the photo.")


func _take_dance_photo(level: Node, camera: Camera3D) -> void:
	if not level.can_take_dance_photo():
		owner.show_interaction_message("Finish your current objectives first.")
		return
	if level.dance_photo:
		owner.show_interaction_message("Take the photo to the motel computer.")
		return
	var exclusions: Array[RID] = [owner.get_rid()]
	if owner.is_peeking():
		exclusions.append(owner.hiding_spot.get_rid())
	var lady: CharacterBody3D = level.get_node(^"CharacterBody3D")
	if not lady.can_be_photographed(camera, FRAME, maxf(photo_range, lady.sight_range), exclusions):
		owner.show_interaction_message("Frame the Lady while she is dancing.")
		return
	taking_photo = true
	var photo := await _capture_frame(camera, true)
	taking_photo = false
	if owner.health <= 0:
		return
	if level.store_dance_photo(photo):
		owner.show_interaction_message("Photo captured. Take it to the motel.")
	else:
		owner.show_interaction_message("The photo didn't develop. Try again.")


func _capture_frame(camera: Camera3D, night_capture := false) -> Texture2D:
	if DisplayServer.get_name() == "headless":
		return null
	var view_size := camera.get_viewport().get_visible_rect().size
	var capture := SubViewport.new()
	capture.size = Vector2i(PHOTO_WIDTH, roundi(PHOTO_WIDTH * view_size.y / view_size.x))
	capture.world_3d = camera.get_world_3d()
	add_child(capture)
	var lens := Camera3D.new()
	lens.environment = camera.environment
	lens.attributes = camera.attributes
	lens.keep_aspect = camera.keep_aspect
	lens.cull_mask = camera.cull_mask & ~Arm.VIEWMODEL_LAYER
	lens.fov = camera.fov
	lens.near = camera.near
	lens.far = camera.far
	capture.add_child(lens)
	lens.global_transform = camera.get_camera_transform()
	lens.make_current()
	capture.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var frame := capture.get_texture().get_image()
	capture.queue_free()
	if not frame or frame.is_empty():
		return null
	var frame_size := Vector2(frame.get_size())
	var crop := Rect2i(Vector2i(frame_size * FRAME.position), Vector2i(frame_size * FRAME.size))
	var photo := frame.get_region(crop)
	if night_capture:
		photo.adjust_bcs(1.8, 1.0, 0.88)
	return ImageTexture.create_from_image(photo)


func _has_clear_subject(camera: Camera3D) -> bool:
	var origin := camera.get_camera_transform().origin
	var exclusions: Array[RID] = [owner.get_rid()]
	if owner.is_peeking():
		exclusions.append(owner.hiding_spot.get_rid())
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
			var ray := PhysicsRayQueryParameters3D.create(origin, point, 1, exclusions + [subject.get_rid()])
			ray.hit_from_inside = true
			if not space.intersect_ray(ray).is_empty():
				clear = false
				break
		if clear:
			return true
	return false
