extends CharacterBody3D

signal health_changed(current_health: int)

const PotionProjectile := preload("res://Items/blinding_despair_projectile.tscn")

const MAX_HEALTH := 100
const GRIP_TIGHTEN_TIME := 8.0
const STRUGGLE_DRAIN_DELAY := 0.32
const STRUGGLE_GAIN := Vector2(0.16, 0.08)
const STRUGGLE_DRAIN := Vector2(0.09, 0.15)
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
@onready var capture_light: OmniLight3D = $Head/Camera3D/CaptureLight
@onready var mental_health_bar: ProgressBar = $HealthHUD/MentalHealthBar
@onready var mental_health_label: Label = $HealthHUD/MentalHealthBar/MentalHealthLabel
@onready var pickup_prompt: Label = $HealthHUD/PickupPrompt

@onready var inventory_menu = $AdventureHUD/AdventureMenu
@onready var potion_in_hand: Node3D = $Head/Camera3D/PotionInHand

@onready var damage_sound: AudioStreamPlayer = $DamageSound
@onready var health_bar: ProgressBar = $HealthHUD/HealthBar
@onready var health_label: Label = $HealthHUD/HealthBar/HealthLabel
@onready var death_screen: Control = $HealthHUD/DeathScreen
@onready var struggle_hud: VBoxContainer = $HealthHUD/Struggle
@onready var struggle_prompt: Label = $HealthHUD/Struggle/Prompt
@onready var struggle_meter: ProgressBar = $HealthHUD/Struggle/Meter
@onready var death_subtitle: Label = $HealthHUD/DeathScreen/Content/Message/Subtitle
@onready var retry_button: Button = $HealthHUD/DeathScreen/Content/Message/Retry

@export var walk_speed: float = 4.0
@export var sprint_speed: float = 7.0
@export var jump_velocity: float = 4.5
@export var mouse_sensitivity: float = 0.002
var invert_mouse_y := false
@export var ground_acceleration: float = 12.0
@export var air_acceleration: float = 3.0

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
const STEP_HEIGHT := 0.3
@onready var head: Node3D = $Head
@onready var standing_head_height := head.position.y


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
		if amount > 0:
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
		var vertical_direction := 1.0 if invert_mouse_y else -1.0
		head.rotate_x(vertical_direction * event.relative.y * mouse_sensitivity)
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))


func _physics_process(delta: float) -> void:
	if is_instance_valid(captor):
		return
	if capture_light.visible:
		end_capture()
	head.position.y = move_toward(head.position.y, standing_head_height, 4.0 * delta)
	_update_pickup_target()
	if _is_looking_at_baba_roga():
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
	var is_sprinting := Input.is_action_pressed("sprint") and input_dir.y < 0.0
	var target_speed := sprint_speed if is_sprinting else walk_speed

	var accel := ground_acceleration if is_on_floor() else air_acceleration
	var target_velocity := direction * target_speed
	velocity.x = move_toward(velocity.x, target_velocity.x, accel * delta * target_speed)
	velocity.z = move_toward(velocity.z, target_velocity.z, accel * delta * target_speed)

	# Step up onto stairs before moving
	var horizontal_motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	try_step_up(horizontal_motion)

	move_and_slide()


func begin_capture(by: Node3D) -> bool:
	if health == 0 or is_instance_valid(captor):
		return false
	captor = by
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
	return true


func update_struggle(delta: float) -> bool:
	if struggle_progress >= 1.0:
		return true
	struggle_time += delta
	struggle_drain_delay -= delta
	if struggle_drain_delay <= 0.0:
		var drain := lerpf(STRUGGLE_DRAIN.x, STRUGGLE_DRAIN.y, _grip_strength())
		struggle_progress = move_toward(struggle_progress, 0.0, drain * delta)
		struggle_meter.value = struggle_progress
	return false


func _grip_strength() -> float:
	return clampf(struggle_time / GRIP_TIGHTEN_TIME, 0.0, 1.0)


func _handle_struggle(event: InputEvent) -> void:
	if event.is_echo() or struggle_progress >= 1.0:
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
	struggle_drain_delay = STRUGGLE_DRAIN_DELAY
	var gain := lerpf(STRUGGLE_GAIN.x, STRUGGLE_GAIN.y, _grip_strength())
	struggle_progress = minf(struggle_progress + gain, 1.0)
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


func end_capture() -> void:
	captor = null
	_update_equipped_model()
	caretaker.show()
	capture_light.hide()
	struggle_hud.hide()


func finish_capture() -> void:
	struggle_hud.hide()
	death_subtitle.text = "Baba Roga ate you."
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
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if AdventureInventory.equipped_slot >= 0:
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
				show_interaction_message("Blinding Despair equipped. Left-click to throw.")
		&"field_scroll":
			read_scroll()
		&"baba_roga_eye":
			show_interaction_message("Take the eye to the glowing hollow on the smaller mountain, west of the house.")
	_refresh_inventory()
