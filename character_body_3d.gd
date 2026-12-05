extends CharacterBody3D

signal health_changed(current_health: int)
signal whistled(origin: Vector3, radius: float)

const PotionProjectile := preload("res://Items/blinding_despair_projectile.tscn")

const MAX_HEALTH := 100
const LOW_MENTAL_HEALTH := 20.0
const MENTAL_HEALTH_DAMAGE_PER_SECOND := 5
const MAX_OXYGEN := 100.0
const OXYGEN_DRAIN_PER_SECOND := 5.0
const HELD_BREATH_DRAIN_PER_SECOND := 1.5
const OXYGEN_RECOVERY_PER_SECOND := 35.0
const BREATH_BLACKOUT_START := 4.0
const BREATH_HOLD_LIMIT := 14.0
const DROWNING_DAMAGE_PER_SECOND := 10
const SIGHTING_FOCUS_DURATION := 2.0
const CAPTOR_BREATH := preload("res://SFX/BabaRogaSFX/breathing.mp3")
const METAL_CROSS := preload("res://Items/metal_cross.tscn")
const METAL_CROSS_PICKUP := preload("res://Items/metal_cross_pickup.tscn")
const CROSS_ARM := preload("res://Models/Player/Emotes/first_person_arm.gd")
const DREKAVAC_CROSS := &"drekavac_cross"
const CROSS_RIGHT_POSITION := Vector3(0.30, -0.19, -0.59)
const CROSS_RIGHT_ROTATION := Vector3(-7, -12, -8)
const DREKAVAC_KNOCKDOWN_TIME := 1.45
const CROUCH_HEIGHT := 1.30
const CROUCH_VIEW_DROP := 0.36
const CROUCH_VIEW_FORWARD := 0.17
const WHISTLE_RADIUS := 32.0
const WHISTLE_COOLDOWN := 1.6
var health := MAX_HEALTH
var mental_health := 50.0
var aimed_door: Node3D
var aimed_pickup: Area3D:
	set(value):
		if aimed_pickup == value:
			return
		if is_instance_valid(aimed_pickup) and aimed_pickup.has_method("set_pickup_focus"):
			aimed_pickup.set_pickup_focus(false)
		aimed_pickup = value
		if is_instance_valid(aimed_pickup) and aimed_pickup.has_method("set_pickup_focus"):
			aimed_pickup.set_pickup_focus(true)
var aimed_interaction: Node3D
var hiding_spot: Node3D
var hiding_collision_layer := 0
var hiding_entry_position: Vector3
var peek_held := false
var peek_amount := 0.0
var peek_exposed := false
var captor: Node3D
var struggle_progress := 0.0
var struggle_time := 0.0
var struggle_drain_delay := 0.0
var last_struggle_direction := 0
const PICKUP_DISTANCE := 2.5

@onready var flashlight: SpotLight3D = $Caretaker/FlashlightMount/Flashlight/Beam
@onready var flashlight_model: Node3D = $Caretaker/FlashlightMount/Flashlight
@onready var caretaker: Node3D = $Caretaker
@onready var camera: Camera3D = $Head/Camera3D
@onready var camera_rest := camera.position
@onready var camcorder: CanvasLayer = $Camcorder
@onready var mental_health_fx: CanvasLayer = $MentalHealthFX
@onready var mental_health_blur: ShaderMaterial = $MentalHealthFX/Blur.material
@onready var sighting_fx: CanvasLayer = $SightingFX
@onready var sighting_blur: ShaderMaterial = $SightingFX/Blur.material
@onready var emotes: Node3D = $Head/Camera3D/Emotes
@onready var hammer_pivot: Node3D = $Head/Camera3D/HammerPivot
@onready var hammer_rest := hammer_pivot.rotation_degrees
@onready var capture_light: OmniLight3D = $Head/Camera3D/CaptureLight
@onready var vital_meters: Control = $HealthHUD/VitalMeters
@onready var underwater_darkness: ColorRect = $UnderwaterFX/Darkness
@onready var breath_hud: VBoxContainer = $HealthHUD/BreathHold
@onready var breath_prompt: Label = $HealthHUD/BreathHold/Prompt
@onready var breath_meter: ProgressBar = $HealthHUD/BreathHold/Meter
@onready var drowning_warning: Label = $HealthHUD/BreathHold/DrowningWarning
@onready var pickup_prompt: Label = $HealthHUD/PickupPrompt

@onready var inventory_menu = $AdventureHUD/AdventureMenu
@onready var potion_in_hand: Node3D = $Head/Camera3D/PotionInHand
@onready var held_scroll = $Head/Camera3D/HeldFieldScroll

@onready var damage_sound: AudioStreamPlayer3D = $DamageSound
@onready var capture_scream: AudioStreamPlayer = $CaptureScream
@onready var death_screen: Control = $HealthHUD/DeathScreen
@onready var struggle_hud: VBoxContainer = $HealthHUD/Struggle
@onready var struggle_title: Label = $HealthHUD/Struggle/Title
@onready var struggle_prompt: Label = $HealthHUD/Struggle/Prompt
@onready var struggle_meter: ProgressBar = $HealthHUD/Struggle/Meter
@onready var death_subtitle: Label = $HealthHUD/DeathScreen/Content/Message/Subtitle
@onready var retry_button: Button = $HealthHUD/DeathScreen/Content/Message/Retry

@export var walk_speed: float = 4.0
@export var crouch_speed: float = 1.9
@export var sprint_speed: float = 7.0
@export var sprint_duration: float = 8.0
@export var jump_velocity: float = 4.5
@export var mouse_sensitivity: float = 0.002
var invert_mouse_y := false
@export var ground_acceleration: float = 12.0
@export var air_acceleration: float = 3.0
@export var permanent_flashlight := false
@export var flashlight_intensity_scale := 1.0
## Terrain slope in degrees at which direct uphill movement starts to slow. Zero disables it.
@export_range(0.0, 45.0, 1.0, "suffix:°") var uphill_slowdown_start_angle := 0.0
@export_group("Potion Aim")
## Turn off to throw immediately on left-click without a trajectory guide.
@export var show_potion_arc := true
@export var trajectory_steps := 16
@export var trajectory_refresh := 0.075

@export_group("Capture Difficulty")
## Entries are catches 1, 2, 3, and 4+. Shorter arrays use their last entry as the cap.
@export var struggle_limits := PackedFloat32Array([11.0, 8.0, 6.5, 5.3])
@export var struggle_input_gains := PackedFloat32Array([0.37, 0.25, 0.20, 0.16])
@export var struggle_drains := PackedFloat32Array([0.025, 0.11, 0.16, 0.21])
@export var struggle_grace_periods := PackedFloat32Array([0.60, 0.39, 0.29, 0.22])
@export var escape_stuns := PackedFloat32Array([4.2, 3.1, 2.5, 1.82])
## Positive values force the capture number in debug builds. Zero uses the run counter.
@export_range(0, 20) var debug_catch_count_override := 0
@export var escape_shove_speed := 4.0
@export var capture_roll := 0.105
@export_group("Capture Finish")
@export var bite_fov_reduction := 24.0
@export var bite_camera_pull := 0.32
@export var bite_camera_roll := 0.13
@export var bite_face_clearance := 0.72
var struggle_limit := 11.0
var struggle_gain := 0.37
var struggle_drain := 0.025
var struggle_grace := 0.60
var capture_escape_stun := 4.2
var capture_pressure := 0.0
var struggle_expired := false
var timer_tenths := -1
var escape_velocity := Vector3.ZERO
var escape_left := 0.0
var captured_fov := 75.0
var capture_committed := false
var scripted_capture := false
var dragging_captor: Node3D
var held_cross: Node3D
var cross_left_grip: Node3D
var cross_right_grip: Node3D
var dropped_cross: Area3D
var _drekavac_knockdown_left := 0.0
var _knockdown_start_pitch := 0.0
var _roof_fall := false
var _roof_fall_elapsed := 0.0
var _roof_launch_yaw := 0.0
var _location_blur := 0.0
var _hammer_swing: Tween
var _sighting_point: Callable
var _sighting_elapsed := 0.0
var _sighting_fov := 75.0
var _sighting_start_angles: Vector2
var bite_curtain: ColorRect
var potion_held := false
var preview_left := 0.0
var preview_projectile: Node3D
var preview_node: MeshInstance3D

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
const STEP_HEIGHT := 0.3
@onready var head: Node3D = $Head
@onready var standing_head_position := head.position
@onready var body_collision: CollisionShape3D = $CollisionShape3D
@onready var standing_capsule := body_collision.shape as CapsuleShape3D
@onready var standing_collision_position := body_collision.position
var crouched_capsule: CapsuleShape3D
var is_crouched := false
var _crouch_weight := 0.0
var _whistle_left := 0.0
var sprint_energy := 1.0
var exhausted := false
var movement_phase := 0.0
var breath_phase := 0.0
var camera_sway := Vector2.ZERO
var sanity_check_left := 0.0
var pickup_check_left := 0.0
var watching_witch := false
var mental_health_damage_time := 0.0
var mental_health_effect := 0.0
var oxygen := MAX_OXYGEN
var breath_held_time := 0.0
var drowning_time := 0.0


func _ready() -> void:
	health_changed.connect(_update_health_display)
	flashlight_model.visibility_changed.connect(_update_cross_hand)
	retry_button.pressed.connect(_retry_level)
	_update_health_display(health)
	change_mental_health(0.0)
	if permanent_flashlight and not has_inventory_item(&"flashlight"):
		AdventureInventory.take(&"flashlight", "Flashlight")
	if get_parent().has_node("SummitChest") and not has_inventory_item(&"flashlight"):
		show_interaction_message("The chest ahead holds a flashlight.")
	AdventureInventory.save_checkpoint()
	_refresh_inventory()
	_setup_input()
	crouched_capsule = standing_capsule.duplicate() as CapsuleShape3D
	crouched_capsule.height = clampf(CROUCH_HEIGHT, 2.0 * standing_capsule.radius, standing_capsule.height)
	breath_meter.max_value = BREATH_HOLD_LIMIT
	floor_snap_length = 0.5  # keeps you glued to the ground going downhill
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_window().focus_exited.connect(cancel_peek)


func take_damage(amount: int) -> void:
	var remaining := clampi(health - amount, 0, MAX_HEALTH)
	if remaining != health:
		health = remaining
		health_changed.emit(health)
		if amount > 0 and not capture_committed:
			damage_sound.play()
		if health == 0:
			_end_sighting_focus()
			set_camcorder_active(false)
			_release_hiding_spot()
			inventory_menu.close()
			if bite_curtain:
				bite_curtain.hide()
			_update_equipped_model()
			get_node("HealthHUD").show()
			breath_hud.hide()
			death_screen.show()
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_tree().paused = true
			retry_button.grab_focus()


func _update_health_display(current_health: int) -> void:
	vital_meters.set_health(current_health, vital_meters.oxygen_visible and oxygen <= 0.0)


func update_underwater(delta: float, submerged: bool) -> void:
	if health == 0:
		return
	var holding_breath := submerged and Input.is_action_pressed("hold_breath") and is_gameplay_input_available()
	breath_held_time = breath_held_time + delta if holding_breath else 0.0
	var blackout := smoothstep(BREATH_BLACKOUT_START, BREATH_HOLD_LIMIT, breath_held_time)
	var darkness := move_toward(underwater_darkness.color.a, blackout, delta * 1.8)
	underwater_darkness.color.a = darkness
	underwater_darkness.visible = darkness > 0.0
	if submerged:
		var drain := HELD_BREATH_DRAIN_PER_SECOND if holding_breath else OXYGEN_DRAIN_PER_SECOND
		oxygen = maxf(0.0, oxygen - drain * delta)
	else:
		oxygen = minf(MAX_OXYGEN, oxygen + OXYGEN_RECOVERY_PER_SECOND * delta)
	vital_meters.set_oxygen(oxygen, submerged)
	breath_hud.visible = submerged
	if submerged:
		_update_breath_display(holding_breath)

	if breath_held_time >= BREATH_HOLD_LIMIT:
		death_subtitle.text = "You drowned."
		take_damage(health)
	elif submerged and oxygen <= 0.0:
		drowning_time += delta
		var ticks := floori(drowning_time)
		if ticks > 0:
			drowning_time -= ticks
			var damage := DROWNING_DAMAGE_PER_SECOND * ticks
			if damage >= health:
				death_subtitle.text = "You drowned."
			take_damage(damage)
	else:
		drowning_time = 0.0


func _update_breath_display(holding_breath: bool) -> void:
	var remaining := maxf(0.0, BREATH_HOLD_LIMIT - breath_held_time)
	breath_meter.value = remaining
	drowning_warning.visible = oxygen <= 0.0
	if not holding_breath:
		breath_prompt.text = "Press and hold G to hold your breath"
	elif remaining <= 3.0:
		breath_prompt.text = "Release G now · %.1f s left" % remaining
	else:
		breath_prompt.text = "Holding breath · %.1f s left" % remaining


func _retry_level() -> void:
	AdventureInventory.restore_checkpoint()
	var tree := get_tree()
	if tree.reload_current_scene() == OK:
		tree.paused = false


func _setup_input() -> void:
	_add_key("move_forward", KEY_W)
	_add_key("move_back", KEY_S)
	_add_key("move_left", KEY_A)
	_add_key("move_right", KEY_D)
	_add_key("jump", KEY_SPACE)
	_add_key("sprint", KEY_SHIFT)
	_add_key("camera_mode", KEY_C)
	_add_key("hold_breath", KEY_G)


func _add_key(action: String, key: Key) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(action, ev)


func _unhandled_input(event: InputEvent) -> void:
	if _drekavac_knockdown_left > 0.0:
		return
	if event is InputEventMouseMotion and is_sighting_focus_active():
		return
	if is_hiding():
		if event is InputEventMouseMotion and _wants_to_peek():
			var vertical_direction := 1.0 if invert_mouse_y else -1.0
			head.rotation.y = clampf(head.rotation.y - event.relative.x * mouse_sensitivity, -0.65, 0.65)
			head.rotation.x = clampf(head.rotation.x + event.relative.y * mouse_sensitivity * vertical_direction, -0.38, 0.38)
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		camera_sway.x = clampf(camera_sway.x - event.relative.x * 0.00045, -0.035, 0.035)
		var vertical_direction := 1.0 if invert_mouse_y else -1.0
		head.rotate_x(vertical_direction * event.relative.y * mouse_sensitivity)
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))


func _physics_process(delta: float) -> void:
	_update_mental_health_damage(delta)
	_whistle_left = maxf(0.0, _whistle_left - delta)
	if health == 0:
		return
	if _drekavac_knockdown_left > 0.0:
		_update_drekavac_knockdown(delta)
		return
	if _roof_fall:
		_update_roof_fall(delta)
		return
	if is_hiding():
		if hiding_spot.is_in_group("city_vehicle") and is_sighting_focus_active():
			_update_sighting_focus(delta)
		else:
			_end_sighting_focus()
			_update_peek(delta)
		return
	if potion_held:
		_update_potion_preview(delta)
	if is_instance_valid(captor):
		return
	if capture_light.visible:
		end_capture()
	var can_control := is_gameplay_input_available()
	var wants_crouch := can_control and Input.is_action_pressed("crouch") and (is_on_floor() or is_crouched)
	_update_crouch(wants_crouch, delta)
	pickup_check_left -= delta
	if pickup_check_left <= 0.0:
		pickup_check_left = 0.05
		_update_pickup_target()
	if Input.is_action_pressed("interact") and is_gameplay_input_available():
		if is_instance_valid(aimed_interaction) and aimed_interaction.has_method("hold_interact"):
			aimed_interaction.hold_interact(delta)
	sanity_check_left -= delta
	if sanity_check_left <= 0.0:
		sanity_check_left = 0.10
		watching_witch = _is_looking_at_baba_roga()
	if watching_witch and is_gameplay_input_available():
		change_mental_health(-2.0 * delta)
	# Gravity
	if not is_on_floor():
		velocity.y -= gravity * delta

	# Jump
	if can_control and not is_crouched and Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	# Movement direction relative to where the player is facing
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if can_control else Vector2.ZERO
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	# Sprint only while moving forward
	var wants_sprint := not is_crouched and Input.is_action_pressed("sprint") and input_dir.y < 0.0
	var is_sprinting := wants_sprint and not exhausted
	if is_sprinting:
		sprint_energy = maxf(0.0, sprint_energy - delta / maxf(1.0, sprint_duration))
		exhausted = is_zero_approx(sprint_energy)
	else:
		sprint_energy = minf(1.0, sprint_energy + delta * (0.12 if wants_sprint else 0.22))
		if sprint_energy > 0.28 and not wants_sprint:
			exhausted = false
	var target_speed := crouch_speed if is_crouched else (sprint_speed if is_sprinting else walk_speed)

	var accel := ground_acceleration if is_on_floor() else air_acceleration
	var target_velocity := direction * target_speed * _get_uphill_speed_multiplier(direction)
	velocity.x = move_toward(velocity.x, target_velocity.x, accel * delta * target_speed)
	velocity.z = move_toward(velocity.z, target_velocity.z, accel * delta * target_speed)
	if escape_left > 0.0:
		escape_left -= delta
		velocity.x += escape_velocity.x * escape_left
		velocity.z += escape_velocity.z * escape_left

	# Step up onto stairs before moving
	var horizontal_motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	try_step_up(horizontal_motion)

	move_and_slide()
	_update_camera_feel(delta)
	caretaker.pose_crouch(smoothstep(0.0, 1.0, _crouch_weight), velocity.slide(Vector3.UP) / crouch_speed, movement_phase * 2.8)
	_update_sighting_focus(delta)


func _update_crouch(wants_crouch: bool, delta: float) -> void:
	if wants_crouch != is_crouched and (wants_crouch or _has_standing_clearance()):
		_set_crouched(wants_crouch)
	_crouch_weight = move_toward(_crouch_weight, 1.0 if is_crouched else 0.0, delta * 5.5)
	var blend := smoothstep(0.0, 1.0, _crouch_weight)
	var eye_height := standing_head_position.y - CROUCH_VIEW_DROP * blend
	head.position.y = move_toward(head.position.y, eye_height, 5.0 * delta)
	head.position.z = standing_head_position.z - CROUCH_VIEW_FORWARD * blend


func _set_crouched(crouched: bool) -> void:
	is_crouched = crouched
	body_collision.shape = crouched_capsule if crouched else standing_capsule
	body_collision.position.y = standing_collision_position.y - (standing_capsule.height - crouched_capsule.height) * 0.5 if crouched else standing_collision_position.y


func _has_standing_clearance() -> bool:
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = standing_capsule
	clearance.transform = global_transform * Transform3D(body_collision.basis, standing_collision_position + Vector3.UP * 0.035)
	clearance.collision_mask = collision_mask
	clearance.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(clearance, 1).is_empty()


func _whistle() -> void:
	if _whistle_left > 0.0 or vital_meters.oxygen_visible:
		return
	_whistle_left = WHISTLE_COOLDOWN
	var origin := head.global_position
	$Whistle.play()
	whistled.emit(origin, WHISTLE_RADIUS)


func _get_uphill_speed_multiplier(direction: Vector3) -> float:
	if uphill_slowdown_start_angle <= 0.0 or not is_on_floor() or direction.is_zero_approx():
		return 1.0
	var floor_normal := get_floor_normal()
	var start_angle := deg_to_rad(uphill_slowdown_start_angle)
	var angle := floor_normal.angle_to(Vector3.UP)
	if angle <= start_angle:
		return 1.0
	var downhill := Vector3(floor_normal.x, 0.0, floor_normal.z).normalized()
	var uphill_alignment := clampf(-direction.dot(downhill), 0.0, 1.0)
	if is_zero_approx(uphill_alignment):
		return 1.0
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if collision.get_collider() is Terrain3D and collision.get_normal().is_equal_approx(floor_normal):
			var steepness := smoothstep(start_angle, start_angle + deg_to_rad(15.0), angle)
			return lerpf(1.0, 0.35, steepness * uphill_alignment)
	return 1.0


func _update_camera_feel(delta: float) -> void:
	var speed := velocity.slide(Vector3.UP).length()
	var motion := clampf(speed / sprint_speed, 0.0, 1.0) if is_on_floor() else 0.0
	movement_phase += speed * delta * lerpf(1.65, 2.15, mental_health_effect)
	breath_phase += delta * (lerpf(1.4, 3.2, 1.0 - sprint_energy) + mental_health_effect * 3.0)
	camera_sway.x = move_toward(camera_sway.x, 0.0, delta * 0.17)
	var offset := Vector3(sin(movement_phase * 0.5) * motion * 0.021,
		cos(movement_phase) * motion * 0.023 + sin(breath_phase) * lerpf(0.013, 0.004, sprint_energy), 0.0)
	offset *= 1.0 + mental_health_effect * 2.5
	var blend := 1.0 - exp(-delta * 10.0)
	camera.position = camera.position.lerp(camera_rest + offset, blend)
	var roll := sin(movement_phase * 0.5) * motion * lerpf(0.011, 0.038, mental_health_effect)
	camera.rotation.z = lerpf(camera.rotation.z, camera_sway.x + roll, blend)


func begin_sighting_focus(focus_point: Callable) -> void:
	if is_sighting_focus_active() or inventory_menu.is_open():
		return
	set_camcorder_active(false)
	_sighting_point = focus_point
	_sighting_elapsed = 0.0
	_sighting_fov = camera.fov
	_sighting_start_angles = Vector2(rotation.y, head.rotation.x)
	sighting_fx.show()


func is_sighting_focus_active() -> bool:
	return sighting_fx.visible


func _update_sighting_focus(delta: float) -> void:
	if not is_sighting_focus_active():
		return
	if not _sighting_point.is_valid() or inventory_menu.is_open() or not camera.current:
		_end_sighting_focus()
		return
	_sighting_elapsed += delta
	if _sighting_elapsed >= SIGHTING_FOCUS_DURATION - 0.0001:
		_end_sighting_focus()
		return
	var blend := smoothstep(0.0, 0.22, _sighting_elapsed)
	var effect := blend * (1.0 - smoothstep(1.65, SIGHTING_FOCUS_DURATION, _sighting_elapsed))
	var target: Vector3 = _sighting_point.call()
	var direction := camera.global_position.direction_to(target)
	rotation.y = lerp_angle(_sighting_start_angles.x, atan2(-direction.x, -direction.z), blend)
	head.rotation.x = lerp_angle(_sighting_start_angles.y, asin(clampf(direction.y, -1.0, 1.0)), blend)
	camera.fov = lerpf(_sighting_fov, maxf(34.0, _sighting_fov * 0.66), effect)
	sighting_blur.set_shader_parameter("intensity", effect)


func _end_sighting_focus() -> void:
	if not is_sighting_focus_active():
		return
	sighting_fx.hide()
	sighting_blur.set_shader_parameter("intensity", 0.0)
	camera.fov = _sighting_fov
	_sighting_point = Callable()


func can_be_captured() -> bool:
	return health > 0 and _drekavac_knockdown_left <= 0.0 and not is_instance_valid(captor) and not is_hiding()


func begin_capture(by: Node3D, allow_struggle := true) -> bool:
	if not can_be_captured():
		return false
	_end_sighting_focus()
	set_camcorder_active(false)
	captor = by
	captured_fov = camera.fov
	capture_committed = false
	scripted_capture = not allow_struggle
	if not bite_curtain:
		var layer := CanvasLayer.new()
		layer.layer = 9
		add_child(layer)
		bite_curtain = ColorRect.new()
		bite_curtain.color = Color.BLACK
		bite_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bite_curtain.hide()
		layer.add_child(bite_curtain)
		bite_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end_potion_preview()
	inventory_menu.close()
	_update_equipped_model()
	velocity = Vector3.ZERO
	aimed_door = null
	aimed_pickup = null
	pickup_prompt.hide()
	caretaker.hide()
	capture_light.show()
	struggle_time = 0.0
	capture_pressure = 0.0
	if scripted_capture:
		return true
	var count := AdventureInventory.catch_count + 1
	if OS.is_debug_build() and debug_catch_count_override > 0:
		count = debug_catch_count_override
	AdventureInventory.catch_count = count
	struggle_limit = maxf(1.0, _capture_tier(struggle_limits, count, 11.0))
	if by.is_in_group("baba_roga"):
		struggle_limit *= 0.7
	struggle_gain = clampf(_capture_tier(struggle_input_gains, count, 0.37), 0.07, 1.0)
	struggle_drain = maxf(0.0, _capture_tier(struggle_drains, count, 0.025))
	struggle_grace = maxf(0.0, _capture_tier(struggle_grace_periods, count, 0.60))
	capture_escape_stun = maxf(0.3, _capture_tier(escape_stuns, count, 4.2))
	struggle_expired = false
	timer_tenths = -1
	struggle_progress = 0.0
	struggle_drain_delay = 0.0
	last_struggle_direction = 0
	struggle_prompt.text = "Alternate A / D or ← / →"
	struggle_meter.value = 0.0
	struggle_hud.show()
	capture_scream.process_mode = Node.PROCESS_MODE_INHERIT
	capture_scream.volume_db = -8.0
	capture_scream.play()
	get_tree().call_group("world_audio", "play_at", CAPTOR_BREATH, by.global_position + Vector3.UP * 1.4, &"Voice/Monster", -13.0, 9.0, 0.77)
	return true


func _capture_tier(values: PackedFloat32Array, count: int, fallback: float) -> float:
	return fallback if values.is_empty() else values[clampi(count - 1, 0, values.size() - 1)]


func update_struggle(delta: float) -> bool:
	if struggle_progress >= 1.0:
		return true
	struggle_time += delta
	var remaining := ceili(maxf(0.0, struggle_limit - struggle_time) * 10.0)
	if remaining != timer_tenths:
		timer_tenths = remaining
		struggle_title.text = "STRUGGLE  %.1f s" % (remaining * 0.1)
	capture_pressure = clampf(struggle_time / struggle_limit, 0.0, 1.0) * (1.0 - struggle_progress * 0.52)
	struggle_expired = struggle_time >= struggle_limit
	struggle_meter.modulate = Color.WHITE.lerp(Color(1.0, 0.35, 0.28), capture_pressure)
	struggle_drain_delay -= delta
	if struggle_drain_delay <= 0.0:
		struggle_progress = move_toward(struggle_progress, 0.0, struggle_drain * delta)
		struggle_meter.value = struggle_progress
	return false


func _handle_struggle(event: InputEvent) -> void:
	if event.is_echo() or struggle_progress >= 1.0 or struggle_expired:
		return
	var arrow := KEY_NONE
	if event is InputEventKey and event.pressed:
		arrow = event.physical_keycode
	var direction := 0
	if event.is_action_pressed(&"move_left") or arrow == KEY_LEFT:
		direction = -1
	elif event.is_action_pressed(&"move_right") or arrow == KEY_RIGHT:
		direction = 1
	if direction == 0 or direction == last_struggle_direction:
		return
	last_struggle_direction = direction
	struggle_drain_delay = struggle_grace
	struggle_progress = minf(struggle_progress + struggle_gain, 1.0)
	struggle_meter.value = struggle_progress
	struggle_prompt.text = "Tap D or →" if direction < 0 else "Tap A or ←"


func follow_capture(feet: Vector3, focus: Vector3, delta: float) -> void:
	global_position = feet + Vector3.UP
	_pose_capture(focus, delta)


func begin_drekavac_drag(by: Node3D) -> bool:
	if not begin_capture(by, false):
		return false
	dragging_captor = by
	_update_equipped_model()
	if has_inventory_item(DREKAVAC_CROSS):
		pickup_prompt.text = "%s  Raise the cross" % _interact_key_label()
		pickup_prompt.show()
	return true


func follow_drekavac_drag(feet: Vector3, focus: Vector3, delta: float) -> void:
	var motion := feet + Vector3.UP - global_position
	move_and_collide(motion.limit_length(5.5 * delta))
	struggle_time += delta
	capture_pressure = 0.65
	_pose_capture(focus, delta)


func hit_by_drekavac_charge(attacker: CharacterBody3D) -> bool:
	if not can_be_captured():
		return false
	_end_sighting_focus()
	set_camcorder_active(false)
	_end_potion_preview()
	inventory_menu.close()
	_drekavac_knockdown_left = DREKAVAC_KNOCKDOWN_TIME
	_knockdown_start_pitch = head.rotation.x
	aimed_pickup = null
	aimed_door = null
	aimed_interaction = null
	pickup_prompt.hide()
	escape_left = 0.0
	camera_sway = Vector2.ZERO
	var away := (global_position - attacker.global_position).slide(Vector3.UP).normalized()
	velocity = away * 4.0
	_drop_drekavac_cross(attacker)
	_update_equipped_model()
	return true


func _update_drekavac_knockdown(delta: float) -> void:
	_drekavac_knockdown_left = maxf(0.0, _drekavac_knockdown_left - delta)
	var elapsed := DREKAVAC_KNOCKDOWN_TIME - _drekavac_knockdown_left
	var fallen := smoothstep(0.0, 0.23, elapsed) * smoothstep(0.0, 0.62, _drekavac_knockdown_left)
	var recovery_height := standing_head_position.y - CROUCH_VIEW_DROP * smoothstep(0.0, 1.0, _crouch_weight)
	head.position.y = lerpf(recovery_height, standing_head_position.y - 1.12, fallen)
	head.rotation.x = lerpf(_knockdown_start_pitch, -0.42, fallen)
	camera.rotation.z = -0.95 * fallen
	camera.position = camera_rest
	velocity.x = move_toward(velocity.x, 0.0, 13.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 13.0 * delta)
	velocity.y -= gravity * delta
	move_and_slide()
	if _drekavac_knockdown_left <= 0.0:
		_update_equipped_model()


func _drop_drekavac_cross(attacker: CharacterBody3D) -> void:
	var slot := AdventureInventory.equipped_slot
	if AdventureInventory.item_at(slot) != DREKAVAC_CROSS:
		slot = AdventureInventory.find(DREKAVAC_CROSS)
	if slot < 0:
		return
	if not is_instance_valid(dropped_cross):
		dropped_cross = METAL_CROSS_PICKUP.instantiate() as Area3D
		dropped_cross.name = "DroppedMetalCross"
		dropped_cross.pickup_message = "Metal cross recovered."
		get_tree().current_scene.add_child(dropped_cross)
	AdventureInventory.collected.erase(AdventureInventory.source_key(dropped_cross))
	_position_falling_cross(0.33, attacker)
	dropped_cross.reset_physics_interpolation()
	dropped_cross.respawn()
	dropped_cross.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).tween_method(
		_position_falling_cross.bind(attacker), 0.33, 0.0, 0.35
	)
	AdventureInventory.consume(slot)
	_refresh_inventory()
	show_interaction_message("You dropped the cross.")


func _position_falling_cross(height: float, attacker: CharacterBody3D) -> void:
	var exclusions: Array[RID] = [get_rid()]
	if is_instance_valid(attacker):
		exclusions.append(attacker.get_rid())
	var query := PhysicsRayQueryParameters3D.create(global_position, global_position - Vector3.UP * 8.0, collision_mask, exclusions)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var floor_point: Vector3 = hit.get("position", global_position - Vector3.UP)
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	if hit.is_empty() and is_instance_valid(attacker):
		var terrain_height: float = attacker.walking_surface_height(global_position)
		if is_finite(terrain_height):
			floor_point.y = terrain_height
	var along := global_basis.x.slide(normal).normalized().rotated(normal, 0.32)
	dropped_cross.global_transform = Transform3D(Basis(along, normal.cross(along), normal), floor_point + Vector3.UP * (0.023 + height))


func _pose_capture(focus: Vector3, delta: float) -> void:
	head.position.y = move_toward(head.position.y, -0.28, 3.0 * delta)
	var direction := camera.global_position.direction_to(focus)
	if not direction.is_zero_approx():
		var blend := 1.0 - exp(-9.0 * delta)
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), blend)
		head.rotation.x = lerp_angle(head.rotation.x, asin(clampf(direction.y, -1.0, 1.0)), blend)
	camera.position = camera_rest + Vector3(sin(struggle_time * 39.0), cos(struggle_time * 33.0), 0.0) * capture_pressure * 0.025
	camera.rotation.z = sin(struggle_time * 24.0) * capture_pressure * capture_roll


func escape_capture(from: Node3D) -> void:
	var side := (global_position - from.global_position).slide(Vector3.UP).normalized()
	escape_velocity = side * escape_shove_speed
	escape_left = 0.32
	camera_sway.x = -0.055
	get_tree().call_group("world_audio", "play_at", CAPTOR_BREATH, camera.global_position, &"SFX", -9.0, 6.0, 1.23)


func end_capture() -> void:
	if is_instance_valid(dragging_captor):
		pickup_prompt.hide()
	dragging_captor = null
	captor = null
	scripted_capture = false
	capture_scream.stop()
	capture_pressure = 0.0
	camera.fov = captured_fov
	if bite_curtain:
		bite_curtain.hide()
	camera.position = camera_rest
	camera.rotation.z = 0.0
	_update_equipped_model()
	caretaker.show()
	capture_light.hide()
	struggle_hud.hide()


func follow_bite_capture(feet: Vector3, mouth: Vector3, lunge: float, delta: float) -> void:
	follow_capture(feet, mouth, delta)
	var position_before := camera.global_position
	var distance := position_before.distance_to(mouth)
	var pull := clampf(distance - bite_face_clearance, -0.32, bite_camera_pull * lunge)
	if absf(pull) > 0.005:
		var direction := position_before.direction_to(mouth)
		var destination := position_before + direction * pull
		var sweep := PhysicsRayQueryParameters3D.create(position_before, destination, 1, [get_rid(), captor.get_rid()])
		if get_world_3d().direct_space_state.intersect_ray(sweep).is_empty():
			camera.global_position = destination
	var shake := sin(struggle_time * 11.0 + lunge * 34.0) * 0.035 * lunge
	camera.rotation.z = -bite_camera_roll * lunge + shake
	camera.fov = lerpf(captured_fov, maxf(38.0, captured_fov - bite_fov_reduction), lunge)


func cut_to_bite_impact(play_player_scream := true) -> void:
	struggle_hud.hide()
	bite_curtain.show()
	capture_pressure = 1.0
	get_tree().call_group("world_audio", "bite_silence")
	if not play_player_scream:
		return
	# Continue the fatal scream under the game-over screen, which pauses the tree.
	capture_scream.process_mode = Node.PROCESS_MODE_ALWAYS
	capture_scream.volume_db = -5.0
	capture_scream.play()


func turn_for_roof_release(direction: Vector3, progress: float) -> void:
	var outward := atan2(-direction.x, -direction.z)
	rotation.y = outward - PI + PI * progress


func launch_roof_fall(direction: Vector3) -> void:
	_roof_fall = true
	_roof_fall_elapsed = 0.0
	_roof_launch_yaw = atan2(-direction.x, -direction.z)
	velocity = direction * 5.7 + Vector3.UP * 3.6


func _update_roof_fall(delta: float) -> void:
	_roof_fall_elapsed += delta
	velocity.y -= gravity * delta
	move_and_slide()
	var turn := smoothstep(0.0, 0.46, _roof_fall_elapsed)
	if is_instance_valid(captor):
		var look := camera.global_position.direction_to(captor.global_position + Vector3.UP * 1.5)
		var back_yaw := atan2(-look.x, -look.z)
		# Keep the turn in one direction at the 180-degree boundary.
		rotation.y = _roof_launch_yaw + fposmod(back_yaw - _roof_launch_yaw, TAU) * turn
		head.rotation.x = lerpf(-0.08, asin(clampf(look.y, -1.0, 1.0)), turn)
	camera.rotation.z = sin(PI * turn) * 0.23
	if is_on_floor():
		_roof_fall = false
		finish_capture("The Serbian Dancing Lady threw you from the hospital.")


func finish_capture(message := "Baba Roga ate you.") -> void:
	if capture_committed or health <= 0:
		return
	capture_committed = true
	struggle_hud.hide()
	death_subtitle.text = message
	if bite_curtain:
		bite_curtain.hide()
	take_damage(health)


func try_step_up(horizontal_motion: Vector3) -> void:
	if not is_on_floor():
		return
	if horizontal_motion.length() < 0.001:
		return

	# Blocked by something ahead at current height?
	if test_move(global_transform, horizontal_motion):
		# Is the path clear if we raise the body by STEP_HEIGHT?
		var raised := Transform3D(global_transform.basis,
			global_transform.origin + Vector3.UP * STEP_HEIGHT)
		if not test_move(raised, horizontal_motion):
			global_position.y += STEP_HEIGHT


func change_mental_health(amount: float) -> void:
	mental_health = clampf(mental_health + amount, 0.0, 100.0)
	vital_meters.set_sanity(mental_health)
	var effect := clampf(1.0 - mental_health / LOW_MENTAL_HEALTH, 0.0, 1.0)
	if effect != mental_health_effect:
		mental_health_effect = effect
		_refresh_mental_health_blur()
	if mental_health > 0.0:
		mental_health_damage_time = 0.0


func set_location_blur(intensity: float) -> void:
	if is_equal_approx(intensity, _location_blur):
		return
	_location_blur = intensity
	_refresh_mental_health_blur()


func _refresh_mental_health_blur() -> void:
	var intensity := maxf(mental_health_effect, _location_blur)
	mental_health_fx.visible = intensity > 0.0
	mental_health_blur.set_shader_parameter("intensity", intensity)


func _update_mental_health_damage(delta: float) -> void:
	if mental_health > 0.0 or health <= 0:
		return
	mental_health_damage_time += delta
	if mental_health_damage_time >= 1.0:
		mental_health_damage_time -= 1.0
		if health <= MENTAL_HEALTH_DAMAGE_PER_SECOND:
			death_subtitle.text = "Your sanity ran out."
		take_damage(MENTAL_HEALTH_DAMAGE_PER_SECOND)


func set_objective_text(text: String, progress: float = -1.0, hint: String = "") -> void:
	$HealthHUD/ObjectiveTracker.present(text, progress, hint)


func has_inventory_item(item_id: StringName) -> bool:
	if item_id == &"flashlight":
		return AdventureInventory.has_flashlight
	return AdventureInventory.find(item_id) >= 0


func add_inventory_item(item_id: StringName, display_name: String, source: Node = null, key: String = "") -> bool:
	if is_instance_valid(source):
		key = AdventureInventory.source_key(source)
	if not AdventureInventory.take(item_id, display_name, key, source):
		return false
	_refresh_inventory()
	return true


func consume_cigarette(slot: int = -1) -> bool:
	if slot == -1:
		slot = AdventureInventory.find(&"cigarette_box")
	if AdventureInventory.item_at(slot) != &"cigarette_box":
		return false
	AdventureInventory.consume(slot, true)
	_refresh_inventory()
	return true


func _refresh_inventory() -> void:
	for index in AdventureInventory.HOTBAR_COUNT:
		var slot := get_node("HealthHUD/Inventory/Slot%d" % (index + 1))
		var icon := slot.get_node("Icon") as TextureRect
		var count := slot.get_node("Item") as Label
		var entry: Dictionary = AdventureInventory.slots[index]
		var item_id := AdventureInventory.item_at(index)
		icon.texture = inventory_menu.icon_for(item_id)
		icon.visible = icon.texture != null
		inventory_menu.update_slot_count(count, entry)
		slot.tooltip_text = entry.get("name", "")
		slot.add_theme_stylebox_override("panel", inventory_menu.hotbar_style(index == AdventureInventory.equipped_slot))
	_update_equipped_model()
	inventory_menu.refresh()


func _update_equipped_model() -> void:
	var can_show_equipment: bool = _drekavac_knockdown_left <= 0.0 and not inventory_menu.is_open() and not is_instance_valid(captor) and not is_hiding() and not camcorder.visible and not emotes.hand.visible and health > 0
	var equipped_item := AdventureInventory.item_at(AdventureInventory.equipped_slot)
	held_scroll.set_displayed(can_show_equipment and equipped_item == &"field_scroll")
	potion_in_hand.visible = can_show_equipment and equipped_item == &"blinding_despair"
	hammer_pivot.visible = can_show_equipment and equipped_item == &"sledgehammer"
	var show_cross := equipped_item == DREKAVAC_CROSS and (can_show_equipment or (is_instance_valid(dragging_captor) and health > 0))
	if show_cross and not held_cross:
		_create_held_cross()
	if held_cross:
		held_cross.visible = show_cross


func _create_held_cross() -> void:
	held_cross = METAL_CROSS.instantiate()
	held_cross.name = "HeldCross"
	camera.add_child(held_cross)
	held_cross.position = CROSS_RIGHT_POSITION
	held_cross.rotation_degrees = CROSS_RIGHT_ROTATION
	for part: MeshInstance3D in held_cross.find_children("*", "MeshInstance3D", true, false):
		part.layers = CROSS_ARM.VIEWMODEL_LAYER
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var elbow := held_cross.transform.affine_inverse() * Vector3(0.48, -0.59, -0.15)
	cross_right_grip = _create_cross_grip(false, elbow)
	cross_left_grip = _create_cross_grip(true, elbow)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.0, 0.08, 0.26)
	fill.light_color = Color(0.9, 0.83, 0.70)
	fill.light_energy = 0.45
	fill.light_cull_mask = CROSS_ARM.VIEWMODEL_LAYER
	fill.omni_range = 0.95
	held_cross.add_child(fill)
	_update_cross_hand()


func _create_cross_grip(left_hand: bool, right_elbow: Vector3) -> Node3D:
	var mirror := CROSS_ARM.MIRROR if left_hand else Vector3.ONE
	var reflection := Basis.from_scale(mirror)
	var arm := Node3D.new()
	arm.name = "LeftGrip" if left_hand else "RightGrip"
	held_cross.add_child(arm)
	var wrist := Node3D.new()
	wrist.name = "Wrist"
	arm.add_child(wrist)
	var finger_direction := Vector3(-0.42, 0.0, -0.9075).normalized()
	var right_wrist := Basis(Vector3.UP, finger_direction, Vector3.UP.cross(finger_direction))
	wrist.basis = reflection * right_wrist * reflection
	# Palm beside the stem, thumb on its front and the four fingertips around its back edge.
	wrist.position = Vector3(0.06754, -0.09369, 0.07107) * mirror
	var hand := CROSS_ARM.add_anatomy(wrist, not left_hand)
	CROSS_ARM.bend_fingers(hand, [
		Vector3(0.390, 0.840, 0.305), Vector3(0.686, 1.154, 0.939),
		Vector3(0.914, 1.122, 1.172), Vector3(0.593, 1.184, 0.879),
		Vector3(0.938, 0.418, 0.390),
	], -1.186)
	var sleeve := CROSS_ARM.add_sleeve(arm)
	CROSS_ARM.aim_sleeve(sleeve, wrist.position, right_elbow * mirror, wrist.basis.x)
	return arm


func _update_cross_hand() -> void:
	if not held_cross:
		return
	# The flashlight stays visible until the right arm finishes lowering.
	var use_left := flashlight_model.is_visible_in_tree()
	held_cross.position = CROSS_RIGHT_POSITION * CROSS_ARM.MIRROR if use_left else CROSS_RIGHT_POSITION
	held_cross.rotation_degrees = CROSS_RIGHT_ROTATION * Vector3(1, -1, -1) if use_left else CROSS_RIGHT_ROTATION
	cross_left_grip.visible = use_left
	cross_right_grip.visible = not use_left


func has_raised_drekavac_cross() -> bool:
	return is_instance_valid(held_cross) and held_cross.visible


func is_gameplay_input_available() -> bool:
	return health > 0 and _drekavac_knockdown_left <= 0.0 and not is_instance_valid(captor) and not is_hiding() and not inventory_menu.is_open() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func is_hiding() -> bool:
	return is_instance_valid(hiding_spot)


func is_peeking() -> bool:
	return is_hiding() and peek_exposed and _wants_to_peek()


func get_sneak_approach() -> Vector3:
	if is_hiding():
		return hiding_spot.exit_point.global_position
	return global_position - Vector3.UP


func _wants_to_peek() -> bool:
	return peek_held and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func cancel_peek() -> void:
	peek_held = false


func _update_peek(delta: float) -> void:
	var wants_peek := _wants_to_peek()
	peek_amount = move_toward(peek_amount, 1.0 if wants_peek else 0.0, delta * (5.5 if wants_peek else 8.0))
	if not wants_peek:
		head.rotation = head.rotation.lerp(Vector3.ZERO, 1.0 - exp(-delta * 12.0))
	if peek_amount == 0.0:
		peek_exposed = false
		camera.position = camera_rest
		camera.rotation.z = 0.0
		return
	var origin := head.to_global(camera_rest)
	var offset: Vector3 = hiding_spot.peek_offset() * peek_amount
	var end := origin + offset
	var ray := PhysicsRayQueryParameters3D.create(origin, end, 1, [get_rid(), hiding_spot.get_rid()])
	ray.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		end = origin + offset.normalized() * maxf(0.0, origin.distance_to(hit.position) - 0.055)
	peek_exposed = origin.distance_squared_to(end) > 0.30 * 0.30
	camera.position = head.to_local(end)
	camera.rotation.z = -peek_amount * 0.06


func set_camcorder_active(active: bool) -> void:
	camcorder.set_active(active)
	if active:
		_end_potion_preview()
	_update_equipped_model()


func enter_hiding_spot(spot: Node3D, seat: Marker3D) -> bool:
	if health <= 0 or is_instance_valid(captor) or is_hiding():
		return false
	set_camcorder_active(false)
	hiding_spot = spot
	hiding_entry_position = global_position
	hiding_collision_layer = collision_layer
	collision_layer = 0
	velocity = Vector3.ZERO
	watching_witch = false
	_end_potion_preview()
	flashlight.switch_off()
	caretaker.hide()
	emotes.hide()
	_update_equipped_model()
	global_position = seat.global_position
	global_rotation = Vector3(0.0, seat.global_rotation.y, 0.0)
	head.position = Vector3.ZERO
	head.rotation = Vector3.ZERO
	camera.position = camera_rest
	camera.rotation.z = 0.0
	cancel_peek()
	peek_amount = 0.0
	peek_exposed = false
	reset_physics_interpolation()
	var photo_hint := "    C  Camcorder" if hiding_spot.allows_photography else ""
	pickup_prompt.text = "Hold RMB  Peek%s    %s  Leave the %s" % [photo_hint, _interact_key_label(), hiding_spot.spot_name]
	pickup_prompt.show()
	return true


func exit_hiding_spot(exit_point: Marker3D) -> bool:
	set_camcorder_active(false)
	var space := get_world_3d().direct_space_state
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = standing_capsule
	clearance.collision_mask = collision_mask
	clearance.exclude = [get_rid()]
	var exits := [exit_point.global_position, exit_point.to_global(Vector3(-0.95, 0, 0)),
		exit_point.to_global(Vector3(0.95, 0, 0)), hiding_entry_position - Vector3.UP]
	for point: Vector3 in exits:
		var floor_ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.65, point - Vector3.UP * 0.85, 1, [get_rid()])
		var floor_hit := space.intersect_ray(floor_ray)
		if floor_hit.is_empty() or floor_hit.normal.dot(Vector3.UP) < cos(floor_max_angle):
			continue
		var standing_position: Vector3 = floor_hit.position + Vector3.UP * 1.05
		clearance.transform = Transform3D(body_collision.basis, standing_position + standing_collision_position)
		if not space.intersect_shape(clearance, 1).is_empty():
			continue
		_end_sighting_focus()
		hiding_spot = null
		collision_layer = hiding_collision_layer
		global_position = standing_position
		_set_crouched(false)
		_crouch_weight = 0.0
		caretaker.pose_crouch(0.0, Vector3.ZERO, 0.0)
		head.position = standing_head_position
		head.rotation = Vector3.ZERO
		camera.position = camera_rest
		camera.rotation.z = 0.0
		cancel_peek()
		peek_amount = 0.0
		peek_exposed = false
		caretaker.show()
		emotes.show()
		_update_equipped_model()
		pickup_prompt.hide()
		reset_physics_interpolation()
		return true
	return false


func _release_hiding_spot() -> void:
	if is_hiding():
		set_camcorder_active(false)
		cancel_peek()
		hiding_spot.release(self)
		hiding_spot = null
		if is_instance_valid(pickup_prompt):
			pickup_prompt.hide()


func show_interaction_message(message: String) -> void:
	inventory_menu.show_status(message)


func _throw_equipped_potion() -> void:
	var slot := AdventureInventory.equipped_slot
	if AdventureInventory.item_at(slot) != &"blinding_despair":
		return
	if get_tree().get_first_node_in_group("baba_roga") and not AdventureInventory.quest_complete(AdventureInventory.PHOTO_QUEST):
		show_interaction_message("Photograph Baba Roga stirring the pot before using Blinding Despair.")
		return
	var potion := PotionProjectile.instantiate()
	get_parent().add_child(potion)
	potion.launch(camera.global_position, -camera.global_basis.z, self)
	AdventureInventory.consume(slot)
	_refresh_inventory()


func _end_potion_preview() -> void:
	potion_held = false
	if preview_node:
		preview_node.hide()
	if preview_projectile:
		preview_projectile.free()
		preview_projectile = null


func _update_potion_preview(delta: float) -> void:
	if not is_gameplay_input_available() or AdventureInventory.item_at(AdventureInventory.equipped_slot) != &"blinding_despair":
		_end_potion_preview()
		return
	preview_left -= delta
	if preview_left > 0.0:
		return
	preview_left = trajectory_refresh
	if not preview_projectile:
		preview_projectile = PotionProjectile.instantiate()
	if not preview_node:
		preview_node = MeshInstance3D.new()
		preview_node.mesh = ImmediateMesh.new()
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(0.67, 0.86, 0.43)
		preview_node.material_override = material
		preview_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(preview_node)
		preview_node.top_level = true
		preview_node.global_transform = Transform3D.IDENTITY
	var points: PackedVector3Array = preview_projectile.preview(self, camera.global_position, -camera.global_basis.z, trajectory_steps)
	var guide := preview_node.mesh as ImmediateMesh
	guide.clear_surfaces()
	if points.size() < 3:
		preview_node.hide()
		return
	guide.surface_begin(Mesh.PRIMITIVE_LINES)
	for index in range(2, points.size()):
		guide.surface_add_vertex(points[index - 1])
		guide.surface_add_vertex(points[index - 1].lerp(points[index], 0.55))
	guide.surface_end()
	preview_node.show()


func _exit_tree() -> void:
	_release_hiding_spot()
	if preview_projectile:
		preview_projectile.free()


func _update_pickup_target() -> void:
	aimed_door = null
	aimed_interaction = null
	pickup_prompt.hide()
	if not is_gameplay_input_available():
		aimed_pickup = null
		return
	var start := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(start, start - camera.global_basis.z * PICKUP_DISTANCE, 129, [get_rid()])
	query.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		aimed_pickup = null
		return
	var target := hit.collider as Node
	var key := _interact_key_label()
	if target.is_in_group("pickup"):
		aimed_pickup = target
		pickup_prompt.text = "%s  Pick up %s" % [key, target.display_name] if AdventureInventory.has_space() else "Inventory full"
		pickup_prompt.show()
		return
	aimed_pickup = null
	while target:
		if target.is_in_group("interactable"):
			aimed_interaction = target
			pickup_prompt.text = target.interaction_prompt(key)
			pickup_prompt.show()
			return
		if target.is_in_group("interactable_door"):
			aimed_door = target
			pickup_prompt.text = aimed_door.interaction_prompt(key)
			pickup_prompt.show()
			return
		target = target.get_parent()


func _interact_key_label() -> String:
	return control_key_label(&"interact", "E")


func control_key_label(action: StringName, fallback: String) -> String:
	var keys := InputMap.action_get_events(action)
	var binding := keys[0] as InputEventKey if not keys.is_empty() else null
	if not binding:
		return fallback
	var code := binding.physical_keycode if binding.physical_keycode != KEY_NONE else binding.keycode
	return OS.get_keycode_string(code) if code != KEY_NONE else fallback


func _input(event: InputEvent) -> void:
	if _drekavac_knockdown_left > 0.0:
		return
	if is_instance_valid(captor):
		if captor == dragging_captor and health > 0 and event.is_pressed() and not event.is_echo():
			var cross_slot := AdventureInventory.find(DREKAVAC_CROSS)
			var hotbar_slot: int = event.physical_keycode - KEY_1 if event is InputEventKey else -1
			var pressed_cross_slot := cross_slot < AdventureInventory.HOTBAR_COUNT and hotbar_slot == cross_slot
			if cross_slot >= 0 and (event.is_action_pressed("interact") or pressed_cross_slot):
				AdventureInventory.equipped_slot = cross_slot
				_refresh_inventory()
		elif not scripted_capture:
			_handle_struggle(event)
		get_viewport().set_input_as_handled()
		return
	if is_hiding():
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
			peek_held = event.pressed
			if not peek_held:
				set_camcorder_active(false)
			get_viewport().set_input_as_handled()
			return
		if hiding_spot.allows_photography and is_peeking():
			if event.is_action_pressed("camera_mode") and not event.is_echo():
				set_camcorder_active(not camcorder.visible)
				get_viewport().set_input_as_handled()
				return
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and camcorder.visible:
				camcorder.take_photo()
				get_viewport().set_input_as_handled()
				return
		if event.is_action_pressed("interact") and not event.is_echo():
			hiding_spot.leave(self)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_M and inventory_menu.can_open_world_map():
			if inventory_menu.is_open() and inventory_menu.world_map_panel.visible:
				inventory_menu.close()
			elif inventory_menu.is_open() or is_gameplay_input_available():
				set_camcorder_active(false)
				_end_potion_preview()
				inventory_menu.open_world_map()
			_update_equipped_model()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_TAB or (event.physical_keycode == KEY_ESCAPE and inventory_menu.is_open()):
			set_camcorder_active(false)
			_end_potion_preview()
			inventory_menu.toggle()
			get_viewport().set_input_as_handled()
			return
	if not is_gameplay_input_available():
		return
	if event.is_action_pressed("whistle") and not event.is_echo():
		_whistle()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("camera_mode") and not event.is_echo() and not is_sighting_focus_active():
		set_camcorder_active(not camcorder.visible)
		get_viewport().set_input_as_handled()
		return
	if camcorder.visible and event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				camcorder.take_photo()
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			set_camcorder_active(false)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and AdventureInventory.item_at(AdventureInventory.equipped_slot) == &"sledgehammer":
			_swing_sledgehammer()
			get_viewport().set_input_as_handled()
			return
		if AdventureInventory.item_at(AdventureInventory.equipped_slot) == &"blinding_despair":
			if show_potion_arc and event.pressed:
				potion_held = true
				preview_left = 0.0
			elif potion_held or (not show_potion_arc and event.pressed):
				_end_potion_preview()
				_throw_equipped_potion()
			get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_5:
		var slot: int = event.physical_keycode - KEY_1
		var item := AdventureInventory.item_at(slot)
		if item != &"" and item != &"cigarette_box":
			use_inventory_slot(slot)
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("interact"):
		_update_pickup_target()
		if is_instance_valid(aimed_pickup):
			aimed_pickup.collect(self)
		elif is_instance_valid(aimed_interaction):
			pickup_prompt.hide()
			get_viewport().set_input_as_handled()
			aimed_interaction.interact(self)
			return
		elif is_instance_valid(aimed_door):
			aimed_door.interact(self)
		else:
			return
		pickup_prompt.hide()
		get_viewport().set_input_as_handled()


func _swing_sledgehammer() -> void:
	if not hammer_pivot.visible or (_hammer_swing and _hammer_swing.is_running()):
		return
	_hammer_swing = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_hammer_swing.tween_property(hammer_pivot, "rotation_degrees", Vector3(-83, -18, -53), 0.23).set_trans(Tween.TRANS_SINE)
	_hammer_swing.tween_property(hammer_pivot, "rotation_degrees", Vector3(52, -8, 13), 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_hammer_swing.tween_callback(_strike_with_sledgehammer)
	_hammer_swing.tween_property(hammer_pivot, "rotation_degrees", hammer_rest, 0.29).set_trans(Tween.TRANS_SINE)


func _strike_with_sledgehammer() -> void:
	if not hammer_pivot.visible:
		return
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position,
		camera.global_position - camera.global_basis.z * 2.45, 1, [get_rid()])
	var impact := get_world_3d().direct_space_state.intersect_ray(ray)
	if not impact.is_empty() and impact.collider.is_in_group("gramophone"):
		impact.collider.strike_instrument(impact.shape)


func _is_looking_at_baba_roga() -> bool:
	if not is_gameplay_input_available():
		return false
	var start := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(start, start - camera.global_basis.z * camera.far, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.collider.is_in_group("baba_roga")


func use_inventory_slot(slot: int) -> void:
	match AdventureInventory.item_at(slot):
		&"battery":
			if not has_inventory_item(&"flashlight") or flashlight.battery >= 100.0:
				show_interaction_message("The flashlight does not need a battery.")
				return
			flashlight.recharge()
			AdventureInventory.consume(slot)
		&"blinding_despair":
			AdventureInventory.equipped_slot = -1 if AdventureInventory.equipped_slot == slot else slot
			if AdventureInventory.equipped_slot >= 0:
				show_interaction_message("Blinding Despair equipped. Hold and release left-click to throw." if show_potion_arc else "Blinding Despair equipped. Left-click to throw.")
		&"sledgehammer":
			set_camcorder_active(false)
			AdventureInventory.equipped_slot = -1 if AdventureInventory.equipped_slot == slot else slot
		&"field_scroll":
			set_camcorder_active(false)
			AdventureInventory.equipped_slot = -1 if AdventureInventory.equipped_slot == slot else slot
			if AdventureInventory.equipped_slot == slot:
				show_interaction_message("Look down to read the scroll.")
		DREKAVAC_CROSS:
			set_camcorder_active(false)
			AdventureInventory.equipped_slot = -1 if AdventureInventory.equipped_slot == slot else slot
			if AdventureInventory.equipped_slot == slot:
				show_interaction_message("Aim the cross at Drekavac to hold it back.")
		&"cake_note":
			set_camcorder_active(false)
			inventory_menu.open_cake_note()
			_update_equipped_model()
		&"drekavac_world_map":
			set_camcorder_active(false)
			inventory_menu.open_world_map()
			_update_equipped_model()
		AdventureInventory.PHOTO_QUEST:
			set_camcorder_active(false)
			inventory_menu.open_photo()
			_update_equipped_model()
		&"house_key":
			show_interaction_message("Use this at Baba Roga's front door.")
		&"baba_roga_eye":
			show_interaction_message("A trophy from defeating Baba Roga.")
	_refresh_inventory()
