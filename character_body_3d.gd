extends CharacterBody3D

signal health_changed(current_health: int)

const PotionProjectile := preload("res://Items/blinding_despair_projectile.tscn")

const MAX_HEALTH := 100
const CAPTOR_BREATH := preload("res://SFX/BabaRogaSFX/breathing.mp3")
var health := MAX_HEALTH
var mental_health := 50.0
var aimed_door: Node3D
var aimed_pickup: Area3D
var aimed_interaction: Node3D
var captor: Node3D
var struggle_progress := 0.0
var struggle_time := 0.0
var struggle_drain_delay := 0.0
var last_struggle_direction := 0
const PICKUP_DISTANCE := 2.5

@onready var flashlight: SpotLight3D = $Caretaker/FlashlightMount/Flashlight/Beam
@onready var caretaker: Node3D = $Caretaker
@onready var camera: Camera3D = $Head/Camera3D
@onready var camera_rest := camera.position
@onready var emotes: Node3D = $Head/Camera3D/Emotes
@onready var capture_light: OmniLight3D = $Head/Camera3D/CaptureLight
@onready var mental_health_bar: ProgressBar = $HealthHUD/MentalHealthBar
@onready var mental_health_label: Label = $HealthHUD/MentalHealthBar/MentalHealthLabel
@onready var pickup_prompt: Label = $HealthHUD/PickupPrompt

@onready var inventory_menu = $AdventureHUD/AdventureMenu
@onready var potion_in_hand: Node3D = $Head/Camera3D/PotionInHand

@onready var damage_sound: AudioStreamPlayer3D = $DamageSound
@onready var health_bar: ProgressBar = $HealthHUD/HealthBar
@onready var health_label: Label = $HealthHUD/HealthBar/HealthLabel
@onready var death_screen: Control = $HealthHUD/DeathScreen
@onready var struggle_hud: VBoxContainer = $HealthHUD/Struggle
@onready var struggle_title: Label = $HealthHUD/Struggle/Title
@onready var struggle_prompt: Label = $HealthHUD/Struggle/Prompt
@onready var struggle_meter: ProgressBar = $HealthHUD/Struggle/Meter
@onready var death_subtitle: Label = $HealthHUD/DeathScreen/Content/Message/Subtitle
@onready var retry_button: Button = $HealthHUD/DeathScreen/Content/Message/Retry

@export var walk_speed: float = 4.0
@export var sprint_speed: float = 7.0
@export var sprint_duration: float = 8.0
@export var jump_velocity: float = 4.5
@export var mouse_sensitivity: float = 0.002
var invert_mouse_y := false
@export var ground_acceleration: float = 12.0
@export var air_acceleration: float = 3.0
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
var bite_curtain: ColorRect
var potion_held := false
var preview_left := 0.0
var preview_projectile: Node3D
var preview_node: MeshInstance3D

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
const STEP_HEIGHT := 0.3
@onready var head: Node3D = $Head
@onready var standing_head_height := head.position.y
var sprint_energy := 1.0
var exhausted := false
var movement_phase := 0.0
var breath_phase := 0.0
var camera_sway := Vector2.ZERO
var sanity_check_left := 0.0
var pickup_check_left := 0.0
var watching_witch := false


func _ready() -> void:
	health_changed.connect(_update_health_display)
	retry_button.pressed.connect(_retry_level)
	_update_health_display(health)
	change_mental_health(0.0)
	if get_parent().has_node("SummitChest") and not has_inventory_item(&"flashlight"):
		show_interaction_message("The chest ahead holds a flashlight.")
	AdventureInventory.save_checkpoint()
	_refresh_inventory()
	_setup_input()
	floor_snap_length = 0.5  # keeps you glued to the ground going downhill
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func take_damage(amount: int) -> void:
	var remaining := clampi(health - amount, 0, MAX_HEALTH)
	if remaining != health:
		health = remaining
		health_changed.emit(health)
		if amount > 0 and not capture_committed:
			damage_sound.play()
		if health == 0:
			inventory_menu.close()
			_update_equipped_model()
			get_node("HealthHUD").show()
			death_screen.show()
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_tree().paused = true
			retry_button.grab_focus()


func _update_health_display(current_health: int) -> void:
	health_bar.value = current_health
	health_label.text = "HEALTH   %d / %d" % [current_health, MAX_HEALTH]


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


func _add_key(action: String, key: Key) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(action, ev)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		camera_sway.x = clampf(camera_sway.x - event.relative.x * 0.00045, -0.035, 0.035)
		var vertical_direction := 1.0 if invert_mouse_y else -1.0
		head.rotate_x(vertical_direction * event.relative.y * mouse_sensitivity)
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))


func _physics_process(delta: float) -> void:
	if potion_held:
		_update_potion_preview(delta)
	if is_instance_valid(captor):
		return
	if capture_light.visible:
		end_capture()
	head.position.y = move_toward(head.position.y, standing_head_height, 4.0 * delta)
	pickup_check_left -= delta
	if pickup_check_left <= 0.0:
		pickup_check_left = 0.05
		_update_pickup_target()
	sanity_check_left -= delta
	if sanity_check_left <= 0.0:
		sanity_check_left = 0.10
		watching_witch = _is_looking_at_baba_roga()
	if watching_witch:
		change_mental_health(-2.0 * delta)
	# Gravity
	if not is_on_floor():
		velocity.y -= gravity * delta

	# Jump
	if is_gameplay_input_available() and Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	# Movement direction relative to where the player is facing
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if is_gameplay_input_available() else Vector2.ZERO
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	# Sprint only while moving forward
	var wants_sprint := Input.is_action_pressed("sprint") and input_dir.y < 0.0
	var is_sprinting := wants_sprint and not exhausted
	if is_sprinting:
		sprint_energy = maxf(0.0, sprint_energy - delta / maxf(1.0, sprint_duration))
		exhausted = is_zero_approx(sprint_energy)
	else:
		sprint_energy = minf(1.0, sprint_energy + delta * (0.12 if wants_sprint else 0.22))
		if sprint_energy > 0.28 and not wants_sprint:
			exhausted = false
	var target_speed := sprint_speed if is_sprinting else walk_speed

	var accel := ground_acceleration if is_on_floor() else air_acceleration
	var target_velocity := direction * target_speed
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


func _update_camera_feel(delta: float) -> void:
	var speed := velocity.slide(Vector3.UP).length()
	var motion := clampf(speed / sprint_speed, 0.0, 1.0) if is_on_floor() else 0.0
	movement_phase += speed * delta * 1.65
	breath_phase += delta * lerpf(1.4, 3.2, 1.0 - sprint_energy)
	camera_sway.x = move_toward(camera_sway.x, 0.0, delta * 0.17)
	var offset := Vector3(sin(movement_phase * 0.5) * motion * 0.021,
		cos(movement_phase) * motion * 0.023 + sin(breath_phase) * lerpf(0.013, 0.004, sprint_energy), 0.0)
	var blend := 1.0 - exp(-delta * 10.0)
	camera.position = camera.position.lerp(camera_rest + offset, blend)
	camera.rotation.z = lerpf(camera.rotation.z, camera_sway.x + sin(movement_phase * 0.5) * motion * 0.011, blend)


func begin_capture(by: Node3D) -> bool:
	if health == 0 or is_instance_valid(captor):
		return false
	captor = by
	captured_fov = camera.fov
	capture_committed = false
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
	var count := AdventureInventory.catch_count + 1
	if OS.is_debug_build() and debug_catch_count_override > 0:
		count = debug_catch_count_override
	AdventureInventory.catch_count = count
	struggle_limit = maxf(1.0, _capture_tier(struggle_limits, count, 11.0))
	struggle_gain = clampf(_capture_tier(struggle_input_gains, count, 0.37), 0.07, 1.0)
	struggle_drain = maxf(0.0, _capture_tier(struggle_drains, count, 0.025))
	struggle_grace = maxf(0.0, _capture_tier(struggle_grace_periods, count, 0.60))
	capture_escape_stun = maxf(0.3, _capture_tier(escape_stuns, count, 4.2))
	capture_pressure = 0.0
	struggle_expired = false
	timer_tenths = -1
	inventory_menu.close()
	_update_equipped_model()
	velocity = Vector3.ZERO
	aimed_door = null
	aimed_pickup = null
	pickup_prompt.hide()
	caretaker.hide()
	capture_light.show()
	struggle_progress = 0.0
	struggle_time = 0.0
	struggle_drain_delay = 0.0
	last_struggle_direction = 0
	struggle_prompt.text = "Alternate A / D or ← / →"
	struggle_meter.value = 0.0
	struggle_hud.show()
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
	captor = null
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


func cut_to_bite_impact() -> void:
	struggle_hud.hide()
	bite_curtain.show()
	capture_pressure = 1.0
	get_tree().call_group("world_audio", "bite_silence")


func finish_capture() -> void:
	if capture_committed or health <= 0:
		return
	capture_committed = true
	struggle_hud.hide()
	death_subtitle.text = "Baba Roga ate you."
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
	mental_health_bar.value = mental_health
	mental_health_label.text = "MENTAL HEALTH   %.1f / 100" % mental_health


func has_inventory_item(item_id: StringName) -> bool:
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
		count.text = inventory_menu.count_for(entry)
		slot.tooltip_text = entry.get("name", "")
		slot.modulate = Color(0.76, 1.0, 0.70) if index == AdventureInventory.equipped_slot else Color.WHITE
	_update_equipped_model()
	inventory_menu.refresh()


func _update_equipped_model() -> void:
	potion_in_hand.visible = (
		AdventureInventory.item_at(AdventureInventory.equipped_slot) == &"blinding_despair"
		and not inventory_menu.is_open()
		and not is_instance_valid(captor)
		and health > 0
	)


func is_gameplay_input_available() -> bool:
	return health > 0 and not is_instance_valid(captor) and not inventory_menu.is_open() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func show_interaction_message(message: String) -> void:
	inventory_menu.show_status(message)


func read_scroll() -> void:
	inventory_menu.open_scroll()
	_update_equipped_model()


func _throw_equipped_potion() -> void:
	var slot := AdventureInventory.equipped_slot
	if AdventureInventory.item_at(slot) != &"blinding_despair":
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
	if preview_projectile:
		preview_projectile.free()


func _update_pickup_target() -> void:
	aimed_pickup = null
	aimed_door = null
	aimed_interaction = null
	pickup_prompt.hide()
	if not is_gameplay_input_available():
		return
	var start := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(start, start - camera.global_basis.z * PICKUP_DISTANCE, 129, [get_rid()])
	query.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var target := hit.collider as Node
	var interact_keys := InputMap.action_get_events("interact")
	var binding := interact_keys[0] as InputEventKey if not interact_keys.is_empty() else null
	var key := OS.get_keycode_string(binding.physical_keycode) if binding else "E"
	if target.is_in_group("pickup"):
		aimed_pickup = target
		pickup_prompt.text = "%s  Pick up %s" % [key, target.display_name] if AdventureInventory.has_space() else "Inventory full"
		pickup_prompt.show()
		return
	while target:
		if target.is_in_group("interactable"):
			aimed_interaction = target
			pickup_prompt.text = target.interaction_prompt(key)
			pickup_prompt.show()
			return
		if target.is_in_group("interactable_door"):
			aimed_door = target
			pickup_prompt.text = "Press %s to %s" % [key, "close" if aimed_door.is_open else "open"]
			pickup_prompt.visible = not aimed_door.locked
			return
		target = target.get_parent()


func _input(event: InputEvent) -> void:
	if is_instance_valid(captor):
		_handle_struggle(event)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_TAB or (event.physical_keycode == KEY_ESCAPE and inventory_menu.is_open()):
			inventory_menu.toggle()
			get_viewport().set_input_as_handled()
			return
	if not is_gameplay_input_available():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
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
		elif is_instance_valid(aimed_door) and not aimed_door.locked:
			emotes.reach_for_door()
			aimed_door.toggle()
		else:
			return
		pickup_prompt.hide()
		get_viewport().set_input_as_handled()


func _is_looking_at_baba_roga() -> bool:
	if not is_gameplay_input_available():
		return false
	var start := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(start, start - camera.global_basis.z * camera.far, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.collider.is_in_group("baba_roga")


func use_inventory_slot(slot: int) -> void:
	match AdventureInventory.item_at(slot):
		&"flashlight":
			flashlight.cycle_mode()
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
		&"field_scroll":
			read_scroll()
		&"baba_roga_eye":
			show_interaction_message("Take the eye to the glowing hollow on the smaller mountain, west of the house.")
	_refresh_inventory()
