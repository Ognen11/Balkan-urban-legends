extends CharacterBody3D

signal health_changed(current_health: int)
signal whistled(origin: Vector3, radius: float)

const PotionProjectile := preload("res://Items/blinding_despair_projectile.tscn")
const StepUp := preload("res://Models/step_up.gd")
const HammerImpact := preload("res://Items/hammer_impact.gd")
const Sounds := preload("res://SFX/interaction_sounds.gd")
const FlashlightControl := preload("res://Models/Flashlight/flashlight.gd")

const MAX_HEALTH := 100
const LOW_MENTAL_HEALTH := 20.0
## Below this much sanity the picture turns dim and drunk, fully so at 0.
const DRUNK_MENTAL_HEALTH := 50.0
## How much of the shader's blur an empty mind gets. More, and things can no longer be told apart.
const MENTAL_HEALTH_BLUR := 0.3
## Below this much health there is blood at the edges of the picture, most of it at 0.
const HURT_HEALTH := 50.0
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
const InFront := preload("res://Models/Player/in_front.gd")
const METAL_CROSS := preload("res://Items/metal_cross.tscn")
const METAL_CROSS_PICKUP := preload("res://Items/metal_cross_pickup.tscn")
const DREKAVAC_CROSS := &"drekavac_cross"
const DREKAVAC_KNOCKDOWN_TIME := 1.45
const CROUCH_HEIGHT := 1.30
const CROUCH_VIEW_DROP := 0.36
const CROUCH_VIEW_FORWARD := 0.17
const WHISTLE_RADIUS := 32.0
const WHISTLE_COOLDOWN := 1.6
var health := MAX_HEALTH
var mental_health := 50.0
var aimed_door: Node3D
var aimed_pickup: Area3D
var aimed_interaction: Node3D
var hiding_spot: Node3D
## Set while this player pushes the old wheelbarrow (&"push") or sits in its tub (&"ride").
var wheelbarrow: Node3D
var wheelbarrow_role: StringName
var _wheelbarrow_eye := 0.0
var hiding_collision_layer := 0
var hiding_entry_position: Vector3
var peek_held := false
var peek_amount := 0.0
var peek_exposed := false
var captor: Node3D
var pot_cutscene: Node3D
var _drinking := false
var struggle_progress := 0.0
var struggle_time := 0.0
var struggle_drain_delay := 0.0
var last_struggle_direction := 0
const PICKUP_DISTANCE := 2.5
## The forest level is built around the higher jump; the other chapters use jump_velocity.
const DREKAVAC_JUMP_VELOCITY := 4.5
## How far the flashlight is drawn back in a hiding spot, so its lens is not against the wall in front.
const HIDING_LIGHT_PULL := 0.45
const HEADLAMP_BEAM_POSITION := Vector3(0, 0.12, -0.11)
## Hotbar items that need more room than a hiding spot has.
const HeldItems := preload("res://Models/Player/held_items.gd")
const HELD_ITEM_HINTS := {
	&"house_key": "Use this at Baba Roga's front door.",
	&"baba_roga_eye": "A trophy from defeating Baba Roga.",
	&"family_pipe": "Somebody at the Christmas table smoked this.",
	&"red_scarf": "Somebody at the Christmas table wore this.",
	&"wooden_horse": "Somebody at the Christmas table played with this.",
	&"church_bell": "For the one who is missing at the Christmas table.",
	&"drekavac_blood": "Blood of a Dead Drekavac. The liquid remains unnaturally fresh. The old alchemist believed it contained the creature's final cry.",
}
const TOO_BIG_TO_HIDE_WITH: Array[StringName] = [&"sledgehammer", &"blinding_despair", DREKAVAC_CROSS]

@onready var flashlight: SpotLight3D = get_node(^"Head/Beam" if uses_headlamp else ^"Caretaker/FlashlightMount/Flashlight/Beam")
@onready var flashlight_model: Node3D = $Caretaker/FlashlightMount/Flashlight
@onready var caretaker: Node3D = $Caretaker
@onready var camera: Camera3D = $Head/Camera3D
@onready var camera_rest := camera.position
@onready var camcorder: CanvasLayer = $Camcorder
@onready var mental_health_fx: CanvasLayer = $MentalHealthFX
@onready var mental_health_blur: ShaderMaterial = $MentalHealthFX/Blur.material
@onready var sighting_fx: CanvasLayer = $SightingFX
@onready var sighting_blur: ShaderMaterial = $SightingFX/Blur.material
@onready var motion_blur: ColorRect = $MotionBlur/Blur
@onready var emotes: Node3D = $Head/Camera3D/Emotes
@onready var hammer_pivot: Node3D = $Head/Camera3D/HammerPivot
## Sledgehammer keyframes in camera space: where the shaft's butt end sits, the point the
## shaft aims at, and the way the striking face looks.
const HAMMER_SCALE := 0.72
const HAMMER_REST := [Vector3(0.20, -0.40, -0.42), Vector3(0.43, 0.12, -0.65), Vector3(-1, 0, -1)]
const HAMMER_WINDUP := [Vector3(0.22, -0.30, -0.32), Vector3(0.35, 0.90, 0.20), Vector3(0, 0, -1)]
const HAMMER_STRIKE := [Vector3(0.06, -0.30, -0.32), Vector3(0.01, -0.38, -0.90), Vector3(0, -1, 0)]
const HAMMER_RECOIL := [Vector3(0.07, -0.27, -0.33), Vector3(0.02, -0.30, -0.88), Vector3(0, -1, 0)]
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
@onready var held_phone = $Head/Camera3D/HeldPhone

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
@export var jump_velocity: float = 3.35
@export var mouse_sensitivity: float = 0.002
var invert_mouse_y := false
## How fast the body gathers speed, loses it, and can still be steered in the air, in m/s².
@export var ground_acceleration: float = 18.0
@export var ground_braking: float = 22.0
@export var air_acceleration: float = 5.0
@export_range(0.1, 1.0, 0.05) var backward_speed := 0.65
@export_range(0.1, 1.0, 0.05) var sideways_speed := 0.85
@export var permanent_flashlight := false
@export var uses_headlamp := false
var unlimited_flashlight: bool:
	get:
		return permanent_flashlight or uses_headlamp
## Above 1 because the beam pattern takes about a third of the light away.
@export var flashlight_intensity_scale := 1.6
## How far the flashlight reaches on its low setting, in metres. On high it is always 28.
@export var flashlight_low_range := 12.0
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
var cross_in_left_hand := false
var cross_aim_pitch := 0.0
var dropped_cross: Area3D
var _drekavac_knockdown_left := 0.0
var _knockdown_start_pitch := 0.0
var _roof_fall := false
var _roof_focus: Callable
var _roof_fall_time := 0.0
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
const STEP_HEIGHT := 0.32
## Uneven faces can break floor contact for a frame or two. The view, walk animation and jump ignore that.
const GROUND_GRACE := 0.1
var _ground_grace := 0.0
var _pressed_still := false
@onready var body_collider: CollisionShape3D = $CollisionShape3D
@onready var head: Node3D = $Head
@onready var standing_head_position := head.position
@onready var standing_capsule := body_collider.shape as CapsuleShape3D
@onready var standing_collision_position := body_collider.position
var crouched_capsule: CapsuleShape3D
var is_crouched := false
## Same state under the name the shared chapter, audio and co-op scripts use.
var is_crouching: bool:
	get:
		return is_crouched
var body_capsule: CapsuleShape3D:
	get:
		return body_collider.shape as CapsuleShape3D
var _crouch_weight := 0.0
var _whistle_left := 0.0
var is_sprinting := false
var _head_step_offset := 0.0
var _turn_blur := Vector2.ZERO
var _blur_velocity := Vector2.ZERO
## Smearing the picture while turning and sprinting. Off unless it is switched on in the settings.
var motion_blur_enabled := false
## Where the body and the head stood when the current physics tick began. The engine draws between
## these and the present place, see _show_turn_now().
var _tick_body := Transform3D.IDENTITY
var _tick_head := Transform3D.IDENTITY
var _steps := StepUp.new()
var sprint_energy := 1.0
var exhausted := false
## A full turn is one footstep. The head is at its lowest, and the step sounds, at every whole turn.
var movement_phase := 0.0
var _stride_weight := 0.0
## How far a landing has pressed the head down, and how fast it is moving.
var _landing_dip := 0.0
var _landing_push := 0.0
var breath_phase := 0.0
var camera_sway := Vector2.ZERO
var _descent_camera_offset := 0.0
var _camera_lift := 0.0
var sanity_check_left := 0.0
var pickup_check_left := 0.0
var _interaction_probe := preload("res://Items/interaction_probe.gd").new()
var _focus_glow := preload("res://Items/focus_glow.gd").new()
## The Karakundzula while it is on this player's back. It slows and steers them, see carry().
var rider: Node3D
var online_replica := false
## Pushes, leans and glides of the view, see interaction_feel.gd.
var feel := preload("res://Models/Player/interaction_feel.gd").new()
## Hotbar slot the controller's use button acts on.
var pad_hotbar_slot := 0
var replica_hidden := false
## A friend's own game is holding them in a scene, so nothing here may catch them.
var replica_busy := false
var replica_peeking := false
var party_member_id := 0
var personal_catch_count := 0
var _next_party_hold := 0
var _hold_beat := 0.0
var watching_witch := false
var _has_witch := false
var mental_health_damage_time := 0.0
var mental_health_effect := 0.0
var _drunk := 0.0
var _hurt := 0.0
var oxygen := MAX_OXYGEN
var breath_held_time := 0.0
var drowning_time := 0.0


func _enter_tree() -> void:
	var beam: SpotLight3D = get_node(^"Caretaker/FlashlightMount/Flashlight/Beam")
	beam.set_script(FlashlightControl)
	beam.player = self
	if uses_headlamp:
		beam.owner = null
		beam.reparent($Head, false)
		beam.position = HEADLAMP_BEAM_POSITION
		beam.shadow_caster_mask &= ~2
	beam.add_to_group("player_flashlight")


func _ready() -> void:
	hammer_pivot.transform = _hammer_transform(HAMMER_REST)
	feel.name = "InteractionFeel"
	add_child(feel)
	feel.setup(self)
	if online_replica:
		feel.set_physics_process(false)
		emotes.set_process_unhandled_key_input(false)
		flashlight.set_process(false)
		flashlight.set_process_unhandled_key_input(false)
		for child in get_children():
			if child is CanvasLayer:
				child.hide()
		camera.clear_current(false)
		set_process(false)
		set_physics_process(false)
		set_process_input(false)
		set_process_unhandled_input(false)
		collision_layer = 0
		collision_mask = 0
		return
	_interaction_probe.exclude(get_rid())
	health_changed.connect(_update_health_display)
	flashlight_model.visibility_changed.connect(_update_cross_hand)
	# A newly equipped item comes up once the flashlight is fully lowered (see _update_equipped_model).
	flashlight_model.visibility_changed.connect(_update_equipped_model)
	retry_button.pressed.connect(_retry_level)
	_update_health_display(health)
	change_mental_health(0.0)
	if permanent_flashlight and not has_inventory_item(&"flashlight"):
		AdventureInventory.take(&"flashlight", "Flashlight")
	if uses_headlamp and has_inventory_item(&"headlamp"):
		flashlight.switch_on()
	if get_parent().has_node("SummitChest") and not has_inventory_item(&"flashlight"):
		show_interaction_message("The chest ahead holds a flashlight.")
	AdventureInventory.save_checkpoint(get_parent().scene_file_path)
	_refresh_inventory()
	_setup_input()
	crouched_capsule = standing_capsule.duplicate() as CapsuleShape3D
	crouched_capsule.height = clampf(CROUCH_HEIGHT, 2.0 * standing_capsule.radius, standing_capsule.height)
	_has_witch = get_tree().has_group(&"baba_roga")
	if get_parent().has_node("FirForest"):
		jump_velocity = DREKAVAC_JUMP_VELOCITY
	caretaker.set_first_person(true, uses_headlamp)
	InFront.apply(potion_in_hand)
	breath_meter.max_value = BREATH_HOLD_LIMIT
	floor_snap_length = 0.5  # keeps you glued to the ground going downhill
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_window().focus_exited.connect(cancel_peek)
	_remember_tick()
	get_tree().physics_frame.connect(_remember_tick)
	Controller.register_player(self)
	Controller.device_changed.connect(_on_input_device_changed)


func _on_input_device_changed(_using_gamepad: bool) -> void:
	_refresh_inventory()
	inventory_menu.refresh_control_hints()
	if struggle_hud.visible and struggle_progress <= 0.0:
		struggle_prompt.text = _struggle_hint()


func take_damage(amount: int) -> void:
	var remaining := clampi(health - amount, 0, MAX_HEALTH)
	if online_replica and remaining > 0 and amount > 0:
		Party.send_game("battle", [party_member_id, ["hurt", amount]])
	if remaining != health:
		health = remaining
		health_changed.emit(health)
		if amount > 0 and not capture_committed:
			damage_sound.play()
			if not online_replica:
				Controller.rumble(0.35, 0.6 if remaining == 0 else 0.25, 0.25)
		if health == 0:
			if online_replica:
				Party.send_game("battle", [party_member_id, ["death"]])
				return
			_end_sighting_focus()
			_drop_wheelbarrow()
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
			if Party.in_game():
				death_screen.hide()
				if not online_replica:
					get_node("HealthHUD").hide()
			else:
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
		breath_prompt.text = "Press and hold %s to hold your breath" % control_key_label(&"hold_breath", "G")
	elif remaining <= 3.0:
		breath_prompt.text = "Release %s now · %.1f s left" % [control_key_label(&"hold_breath", "G"), remaining]
	else:
		breath_prompt.text = "Holding breath · %.1f s left" % remaining


func _retry_level() -> void:
	AdventureInventory.restore_checkpoint()
	var tree := get_tree()
	if tree.reload_current_scene() == OK:
		tree.paused = false
	else:
		death_subtitle.text = "Could not reload the chapter. Try again."


func _setup_input() -> void:
	_add_key("move_forward", KEY_W)
	_add_key("move_back", KEY_S)
	_add_key("move_left", KEY_A)
	_add_key("move_right", KEY_D)
	_add_key("jump", KEY_SPACE)
	_add_key("sprint", KEY_SHIFT)
	_add_key("crouch", KEY_CTRL)
	_add_key("camera_mode", KEY_C)
	_add_key("hold_breath", KEY_G)
	_add_key("world_map", KEY_M)
	_add_key("phone", KEY_T)


func _add_key(action: String, key: Key) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(action, ev)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_apply_look(event.relative * mouse_sensitivity, invert_mouse_y)


func _process(delta: float) -> void:
	var turn := Controller.look_turn(delta)
	if turn != Vector2.ZERO:
		_apply_look(turn, Controller.invert_look_y)
	_pose_cross_hand(delta)
	if caretaker.held_item != &"" and not online_replica:
		caretaker.hold_item(caretaker.held_item, head.rotation.x)


## Turns the view by `turn` radians (x = yaw, y = pitch) from the mouse or the right stick.
func _apply_look(turn: Vector2, invert_y: bool) -> void:
	var body_before := basis
	var head_before := head.basis
	_turn_view(turn, invert_y)
	_tick_body = _show_turn_now(self, body_before, _tick_body)
	_tick_head = _show_turn_now(head, head_before, _tick_head)


## Physics interpolation draws every node between its last two physics ticks (60 per second). That keeps
## walking smooth, but it also spread each mouse movement over the following tick: the view trailed behind
## the hand and turned by uneven amounts from frame to frame. Here the turn is added to both ends of the
## interpolation, so it is drawn at once and in full, while the position stays interpolated.
func _show_turn_now(node: Node3D, before: Basis, tick: Transform3D) -> Transform3D:
	if node.basis == before or not node.is_physics_interpolated_and_enabled():
		return tick
	var present := node.transform
	var turned := Transform3D(present.basis * before.inverse() * tick.basis, tick.origin)
	node.transform = turned
	# Only this node: reset_physics_interpolation() would also reset everything below it.
	node.notification(NOTIFICATION_RESET_PHYSICS_INTERPOLATION)
	node.transform = present
	return turned


func _remember_tick() -> void:
	_tick_body = transform
	_tick_head = head.transform


## After a teleport nothing may be drawn between the old and the new place.
func _reset_view_smoothing() -> void:
	reset_physics_interpolation()
	_remember_tick()


func _turn_view(turn: Vector2, invert_y: bool) -> void:
	if _drekavac_knockdown_left > 0.0 or is_instance_valid(captor) or _roof_fall or is_sighting_focus_active():
		return
	var vertical_direction := 1.0 if invert_y else -1.0
	if is_hiding():
		if _wants_to_peek():
			head.rotation.y = clampf(head.rotation.y - turn.x, -0.65, 0.65)
			head.rotation.x = clampf(head.rotation.x + turn.y * vertical_direction, -0.38, 0.38)
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			held_phone.take_look(turn)
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	turn = held_phone.take_look(turn)
	if turn == Vector2.ZERO:
		return
	if is_on_wheelbarrow():
		# The body faces along the barrow. The head looks around, and the barrow turns after it.
		var reach := 1.15 if wheelbarrow_role == &"push" else 2.3
		head.rotation = Vector3(clampf(head.rotation.x + vertical_direction * turn.y, -1.25, 1.25),
			clampf(head.rotation.y - turn.x, -reach, reach), 0.0)
		_turn_blur += Vector2(turn.x, -turn.y * vertical_direction)
		return
	rotate_y(-turn.x)
	camera_sway.x = clampf(camera_sway.x - turn.x / maxf(mouse_sensitivity, 0.0001) * 0.00045, -0.035, 0.035)
	_turn_blur += Vector2(turn.x, -turn.y * vertical_direction)
	head.rotate_x(vertical_direction * turn.y)
	head.rotation.x = clamp(head.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))


func _physics_process(delta: float) -> void:
	if not is_gameplay_input_available():
		_focus_glow.show_on(null)
	_update_mental_health_damage(delta)
	_update_drunk_vision(delta)
	_whistle_left = maxf(0.0, _whistle_left - delta)
	if health == 0:
		return
	if _drekavac_knockdown_left > 0.0:
		_update_drekavac_knockdown(delta)
		return
	if _roof_fall:
		_update_roof_fall(delta)
		return
	if not is_gameplay_input_available():
		_clear_motion_blur()
		is_sprinting = false
		caretaker.update_locomotion(0.0, false, is_crouching)
	if is_hiding():
		if hiding_spot.is_in_group("city_vehicle") and is_sighting_focus_active():
			_update_sighting_focus(delta)
		else:
			_end_sighting_focus()
			_update_peek(delta)
		_carry_light_in_hiding()
		# The camcorder has its own controls line, and the phone is read in the same place.
		pickup_prompt.visible = not camcorder.visible and not held_phone.is_focused()
		return
	if potion_held:
		_update_potion_preview(delta)
	if is_instance_valid(captor):
		return
	if capture_light.visible:
		end_capture()
	if is_on_wheelbarrow():
		_update_wheelbarrow(delta)
		return
	var can_control := is_gameplay_input_available()
	var wants_crouch := can_control and Input.is_action_pressed("crouch") and (is_on_floor() or is_crouched)
	_update_crouch(wants_crouch, delta)
	pickup_check_left -= delta
	if pickup_check_left <= 0.0:
		pickup_check_left = 0.05
		_update_pickup_target()
	if Input.is_action_pressed("interact") and is_gameplay_input_available():
		if is_instance_valid(aimed_interaction) and aimed_interaction.has_method("hold_interact"):
			_feel_hold(delta)
			if not Party.in_game() or Party.is_leader():
				aimed_interaction.hold_interact(delta)
			elif Time.get_ticks_msec() >= _next_party_hold:
				_next_party_hold = Time.get_ticks_msec() + 115
				Party.send_game("hold", str(get_tree().current_scene.get_path_to(aimed_interaction)))
	sanity_check_left -= delta
	if _has_witch and sanity_check_left <= 0.0:
		sanity_check_left = 0.10
		watching_witch = _is_looking_at_baba_roga()
	if watching_witch and is_gameplay_input_available():
		change_mental_health(-2.0 * delta)
	# Gravity
	if not is_on_floor():
		velocity.y -= gravity * delta

	# Jump
	var ridden := is_instance_valid(rider)
	if can_control and not ridden and not is_crouched and Input.is_action_just_pressed("jump") and _ground_grace > 0.0:
		velocity.y = jump_velocity
		_ground_grace = 0.0

	# Movement direction relative to where the player is facing
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if can_control else Vector2.ZERO
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	# Sprint only while moving forward
	var wants_sprint := not ridden and not is_crouched and Input.is_action_pressed("sprint") and input_dir.y < 0.0
	is_sprinting = wants_sprint and not exhausted and is_on_floor()
	if is_sprinting:
		sprint_energy = maxf(0.0, sprint_energy - delta / maxf(1.0, sprint_duration))
		exhausted = is_zero_approx(sprint_energy)
	else:
		sprint_energy = minf(1.0, sprint_energy + delta * (0.12 if wants_sprint else 0.22))
		if sprint_energy > 0.28 and not wants_sprint:
			exhausted = false
	var target_speed := crouch_speed if is_crouched else (sprint_speed if is_sprinting else walk_speed)

	var target_velocity := direction * target_speed * _get_uphill_speed_multiplier(direction)
	if ridden:
		target_velocity = rider.carry(target_velocity, delta)
	elif not direction.is_zero_approx():
		var way := input_dir.normalized()
		target_velocity *= lerpf(1.0, sideways_speed, absf(way.x)) * lerpf(1.0, backward_speed, maxf(0.0, way.y))
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var accel := air_acceleration
	if is_on_floor():
		accel = ground_acceleration if target_velocity.length_squared() > flat.length_squared() else ground_braking
	flat = flat.move_toward(Vector3(target_velocity.x, 0.0, target_velocity.z), accel * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	if escape_left > 0.0:
		escape_left -= delta
		velocity.x += escape_velocity.x * escape_left
		velocity.z += escape_velocity.z * escape_left

	var previous_height := global_position.y
	var was_grounded := is_on_floor()
	var fall_speed := -velocity.y
	# Step up onto stairs before moving
	var horizontal_motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	var rise := _steps.climb(self, horizontal_motion, STEP_HEIGHT)
	_pressed_still = false
	if rise <= 0.0 and velocity.y <= 0.0:
		var pushed := velocity.slide(Vector3.UP).length_squared()
		velocity = _steps.hold_off_steep(self, velocity, delta)
		_pressed_still = was_grounded and pushed > 0.0004 and velocity.slide(Vector3.UP).length_squared() < 0.0004
	if _pressed_still:
		# Leaning on a slope that cannot be climbed: stand still instead of being re-seated every frame.
		velocity = Vector3.ZERO
	else:
		move_and_slide()
	_ground_grace = GROUND_GRACE if is_on_floor() else maxf(0.0, _ground_grace - delta)
	if rise > 0.0:
		apply_floor_snap()
		_head_step_offset -= rise
	if is_on_floor() and not was_grounded and fall_speed > 1.5:
		# Both feet come down together: the knees give, and the next step sounds now.
		_landing_push -= minf(fall_speed, 7.0) * 0.55
		movement_phase = ceilf(movement_phase / TAU) * TAU
	_head_step_offset = move_toward(_head_step_offset, 0.0, 3.5 * delta)
	var crouch_blend := smoothstep(0.0, 1.0, _crouch_weight)
	var eye_height := standing_head_position.y - CROUCH_VIEW_DROP * crouch_blend
	head.position.y = move_toward(head.position.y, eye_height + _head_step_offset, 7.0 * delta)
	head.position.z = standing_head_position.z - CROUCH_VIEW_FORWARD * crouch_blend
	caretaker.update_locomotion(_travel_speed() if _ground_grace > 0.0 else 0.0,
		is_sprinting, is_crouching)
	var drop := previous_height - global_position.y
	if was_grounded and is_on_floor() and drop > 0.03 and drop < 0.38:
		_descent_camera_offset = minf(0.16, _descent_camera_offset + drop)
	_update_camera_feel(delta)
	if not uses_headlamp:
		caretaker.pose_crouch(crouch_blend, velocity.slide(Vector3.UP) / crouch_speed, movement_phase * 0.5)
	_update_sighting_focus(delta)


## The view works along with a long job such as hauling up the well rope.
func _feel_hold(delta: float) -> void:
	_hold_beat -= delta
	if _hold_beat <= 0.0 and aimed_interaction.has_method(&"hold_beat") and aimed_interaction.hold_beat() > 0.0:
		_hold_beat = aimed_interaction.hold_beat()
		if aimed_interaction.has_method(&"take_hold"):
			aimed_interaction.take_hold(self)
		feel.kick(Vector3(-1.1, 0.25, 0.5), Vector3(0.0, -1.3, 0.5))
		Controller.rumble(0.12, 0.05, 0.08)


# ---------------------------------------------------------------- wheelbarrow
func is_on_wheelbarrow() -> bool:
	return is_instance_valid(wheelbarrow)


func is_pushing_wheelbarrow() -> bool:
	return is_on_wheelbarrow() and wheelbarrow_role == &"push"


## Bodies that aiming and throwing pass through: this player, and whoever shares the wheelbarrow.
func aim_exclusions() -> Array[RID]:
	var list: Array[RID] = [get_rid()]
	if is_on_wheelbarrow():
		for member in [wheelbarrow.pusher, wheelbarrow.rider]:
			if is_instance_valid(member) and member != self:
				list.append(member.get_rid())
	return list


## Called by the wheelbarrow once this player has taken the handles or the tub.
func board_wheelbarrow(barrow: Node3D, role: StringName) -> void:
	wheelbarrow = barrow
	wheelbarrow_role = role
	caretaker.set_wheelbarrow(barrow, role)
	if online_replica:
		return
	set_camcorder_active(false)
	_end_potion_preview()
	_set_crouched(false)
	_crouch_weight = 0.0
	caretaker.pose_crouch(0.0, Vector3.ZERO, 0.0)
	aimed_door = null
	aimed_pickup = null
	aimed_interaction = null
	is_sprinting = false
	velocity = Vector3.ZERO
	head.rotation = Vector3(clampf(head.rotation.x, -0.5, 0.5), 0.0, 0.0)
	_update_equipped_model()
	var key := _interact_key_label()
	pickup_prompt.text = "%s  Push    %s  Steer    %s  Let go" % [control_key_label(&"move_forward", "W"),
		Controller.pick("Look or A / D", "Right stick"), key] if role == &"push" else "%s  Climb out" % key
	pickup_prompt.show()


## Called by the wheelbarrow after this player has been set back on their feet.
func leave_wheelbarrow() -> void:
	wheelbarrow = null
	wheelbarrow_role = &""
	caretaker.set_wheelbarrow(null, &"")
	if online_replica:
		return
	# Keep looking the same way: the head's turn becomes the body's.
	rotation.y += head.rotation.y
	head.rotation = Vector3(head.rotation.x, 0.0, 0.0)
	is_sprinting = false
	if is_instance_valid(pickup_prompt):
		pickup_prompt.hide()
	if health > 0:
		_update_equipped_model()


func _drop_wheelbarrow() -> void:
	if is_on_wheelbarrow():
		wheelbarrow.leave(self, true)


func _update_wheelbarrow(delta: float) -> void:
	var can_control := is_gameplay_input_available()
	if wheelbarrow_role == &"ride":
		# The barrow places the passenger after the pusher has moved.
		var speed: float = wheelbarrow.speed
		head.position = head.position.lerp(Vector3(0.0, wheelbarrow.EYE_ABOVE_SEAT - 1.0 + wheelbarrow.body_roll() * 0.4, 0.04), 1.0 - exp(-9.0 * delta))
		breath_phase += delta * 1.5
		camera.position = camera.position.lerp(camera_rest + Vector3(0.0, sin(breath_phase) * 0.004, 0.0), 1.0 - exp(-10.0 * delta))
		camera.rotation.z = lerpf(camera.rotation.z, wheelbarrow.body_roll() * 0.8, 1.0 - exp(-8.0 * delta))
		sprint_energy = minf(1.0, sprint_energy + delta * 0.22)
		caretaker.update_locomotion(0.0, false, false)
		_blur_velocity = Vector2.ZERO
		_turn_blur = Vector2.ZERO
		motion_blur.visible = false
		if absf(speed) < 0.1 and not can_control:
			velocity = Vector3.ZERO
		_update_sighting_focus(delta)
		return

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if can_control else Vector2.ZERO
	var careful := can_control and Input.is_action_pressed("crouch")
	var yaw_before := rotation.y
	var pace: float = wheelbarrow.push(self, input, head.rotation.y, careful, delta)
	# The view keeps its heading while the barrow comes round to it.
	head.rotation.y = clampf(head.rotation.y - angle_difference(yaw_before, rotation.y), -1.15, 1.15)
	if absf(input.x) > 0.05:
		head.rotation.y = move_toward(head.rotation.y, 0.0, delta * 1.4)
	var forward := -global_basis.z
	velocity.x = forward.x * pace
	velocity.z = forward.z * pace
	velocity.y = velocity.y - gravity * delta if not is_on_floor() else 0.0
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	_pressed_still = false
	var rise := _steps.climb(self, motion, STEP_HEIGHT)
	if rise <= 0.0 and velocity.y <= 0.0:
		velocity = _steps.hold_off_steep(self, velocity, delta)
	var before := global_position
	move_and_slide()
	if rise > 0.0:
		apply_floor_snap()
		_head_step_offset -= rise
	_ground_grace = GROUND_GRACE if is_on_floor() else maxf(0.0, _ground_grace - delta)
	var moved := (global_position - before).slide(Vector3.UP).dot(forward) / delta
	if absf(moved) < absf(pace) * 0.6:
		wheelbarrow.speed = move_toward(pace, moved, 12.0 * delta)  # the pusher's own body met something
	is_sprinting = moved > walk_speed * 1.2
	sprint_energy = minf(1.0, sprint_energy + delta * 0.12)
	_head_step_offset = move_toward(_head_step_offset, 0.0, 3.5 * delta)
	head.position = head.position.move_toward(Vector3(standing_head_position.x, standing_head_position.y - 0.05 + _head_step_offset, standing_head_position.z), 7.0 * delta)
	caretaker.update_locomotion(absf(moved), false, false)
	_update_camera_feel(delta)
	_update_sighting_focus(delta)


func _update_crouch(wants_crouch: bool, delta := 0.0) -> void:
	if wants_crouch != is_crouched and (wants_crouch or _has_standing_clearance()):
		_set_crouched(wants_crouch)
	_crouch_weight = move_toward(_crouch_weight, 1.0 if is_crouched else 0.0, delta * 5.5)


func _set_crouched(crouched: bool) -> void:
	is_crouched = crouched
	body_collider.shape = crouched_capsule if crouched else standing_capsule
	body_collider.position.y = standing_collision_position.y - (standing_capsule.height - crouched_capsule.height) * 0.5 if crouched else standing_collision_position.y


func _has_standing_clearance() -> bool:
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = standing_capsule
	clearance.transform = global_transform * Transform3D(body_collider.basis, standing_collision_position + Vector3.UP * 0.035)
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


## Metres covered by one footstep.
func stride_length() -> float:
	return 1.75 if is_sprinting else (0.73 if is_crouching else 1.21)


func _travel_speed() -> float:
	return 0.0 if _pressed_still else get_real_velocity().slide(Vector3.UP).length()


func _update_camera_feel(delta: float) -> void:
	var speed := _travel_speed()
	var grounded := _ground_grace > 0.0
	var blend := 1.0 - exp(-delta * 10.0)
	_stride_weight = lerpf(_stride_weight, clampf(speed / sprint_speed, 0.0, 1.0) if grounded else 0.0, blend)
	if grounded:
		if speed > 0.15:
			movement_phase += speed * delta / stride_length() * TAU
		elif _stride_weight < 0.02:
			# Setting off again, the first foot lands half a stride later.
			movement_phase = (floorf(movement_phase / TAU) + 0.5) * TAU
	breath_phase += delta * (lerpf(1.4, 3.2, 1.0 - sprint_energy) + mental_health_effect * 3.0)
	camera_sway.x = move_toward(camera_sway.x, 0.0, delta * 0.17)
	_landing_push += (-_landing_dip * 170.0 - _landing_push * 22.0) * delta
	_landing_dip += _landing_push * delta
	_descent_camera_offset = move_toward(_descent_camera_offset, 0.0, 2.2 * delta)
	var shake := 1.0 + mental_health_effect * 2.5
	# Over the foot that carries the weight, and down as the next one takes it.
	var bob := Vector3(sin(movement_phase * 0.5) * 0.024, -cos(movement_phase) * 0.026, 0.0) * _stride_weight * shake
	var breath := sin(breath_phase) * lerpf(0.013, 0.004, sprint_energy) * shake
	_camera_lift = lerpf(_camera_lift, breath + _descent_camera_offset, blend)
	camera.position = camera_rest + bob + Vector3.UP * (_camera_lift + _landing_dip)
	var roll := sin(movement_phase * 0.5) * _stride_weight * lerpf(0.011, 0.038, mental_health_effect)
	if not _pressed_still:
		roll -= get_real_velocity().dot(global_basis.x) * 0.004  # leans into a sidestep
	camera.rotation.z = lerpf(camera.rotation.z, camera_sway.x + roll, blend)
	if is_gameplay_input_available() and not is_sighting_focus_active():
		var target := (_turn_blur * 0.14).limit_length(0.012)
		_blur_velocity = _blur_velocity.lerp(target, 1.0 - exp(-17.0 * delta))
		_turn_blur = Vector2.ZERO
		var sprint_blur := smoothstep(walk_speed, sprint_speed, speed) * 0.008 if is_sprinting else 0.0
		motion_blur.visible = motion_blur_enabled and (_blur_velocity.length_squared() > 0.00000016 or sprint_blur > 0.0004)
		if motion_blur.visible:
			motion_blur.material.set_shader_parameter("turn", _blur_velocity)
			motion_blur.material.set_shader_parameter("sprint", sprint_blur)


func _clear_motion_blur() -> void:
	motion_blur.hide()
	_turn_blur = Vector2.ZERO
	_blur_velocity = Vector2.ZERO


func begin_sighting_focus(focus_point: Callable) -> void:
	if online_replica:
		Party.send_game("battle", [party_member_id, ["sighting"]])
		return
	if is_sighting_focus_active() or inventory_menu.is_open():
		return
	held_phone.put_away(true)
	set_camcorder_active(false)
	_clear_motion_blur()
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
	return health > 0 and _drekavac_knockdown_left <= 0.0 and not is_instance_valid(captor) and not is_hiding() and not replica_busy


## Something climbs on the player's back. They keep control, but it weighs on every step until end_riding().
func begin_riding(by: Node3D) -> bool:
	if not can_be_captured() or is_instance_valid(rider):
		return false
	_end_sighting_focus()
	set_camcorder_active(false)
	held_phone.put_away(true)
	inventory_menu.close()
	rider = by
	return true


func end_riding() -> void:
	rider = null


func begin_capture(by: Node3D, allow_struggle := true) -> bool:
	if not can_be_captured():
		return false
	_end_sighting_focus()
	_drop_wheelbarrow()
	set_camcorder_active(false)
	held_phone.put_away(true)
	captor = by
	_clear_motion_blur()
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
		if online_replica:
			Party.send_game("battle", [party_member_id, ["seize"]])
		return true
	var count := personal_catch_count + 1 if Party.in_game() else AdventureInventory.catch_count + 1
	if OS.is_debug_build() and debug_catch_count_override > 0:
		count = debug_catch_count_override
	if Party.in_game():
		personal_catch_count = count
	else:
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
	struggle_prompt.text = _struggle_hint()
	struggle_meter.value = 0.0
	if online_replica:
		Party.send_game("battle", [party_member_id, ["grab"]])
	else:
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
	if direction != 0 and Party.in_game() and not Party.is_leader():
		Party.send_game("struggle", direction)
	_apply_struggle_direction(direction)


func _apply_struggle_direction(direction: int) -> void:
	if struggle_progress >= 1.0 or struggle_expired:
		return
	if direction == 0 or direction == last_struggle_direction:
		return
	last_struggle_direction = direction
	struggle_drain_delay = struggle_grace
	struggle_progress = minf(struggle_progress + struggle_gain, 1.0)
	struggle_meter.value = struggle_progress
	if Controller.using_gamepad:
		struggle_prompt.text = "Push the left stick →" if direction < 0 else "Push the left stick ←"
	else:
		struggle_prompt.text = "Tap D or →" if direction < 0 else "Tap A or ←"


func _struggle_hint() -> String:
	return Controller.pick("Alternate A / D or ← / →", "Alternate the left stick ← / →")


func follow_capture(feet: Vector3, focus: Vector3, delta: float) -> void:
	global_position = feet + Vector3.UP
	_pose_capture(focus, delta)


func begin_drekavac_drag(by: Node3D) -> bool:
	if not begin_capture(by, false):
		return false
	dragging_captor = by
	if online_replica:
		collision_mask = 1  # walls stop the drag; end_capture clears it
		return true
	_update_equipped_model()
	if has_inventory_item(DREKAVAC_CROSS):
		pickup_prompt.text = "%s  Raise the cross" % _interact_key_label()
		pickup_prompt.show()
	return true


## Pulls the player along behind the creature. `feet` is a point the creature has just walked over.
## The body lies low, slides round corners and over kerbs; `freed` draws it past whatever still holds it.
func follow_drekavac_drag(feet: Vector3, focus: Vector3, delta: float, freed := false) -> void:
	if not is_crouched and not online_replica:
		_set_crouched(true)
	var target := feet + Vector3.UP * 1.02
	var motion := (target - global_position).limit_length((3.4 if freed else 5.5) * delta)
	if freed:
		global_position += motion
	else:
		for slide in 4:
			var hit := move_and_collide(motion, false, 0.001, true)
			if not hit:
				break
			var normal := hit.get_normal()
			var rest := hit.get_remainder()
			if normal.y < 0.6 and rest.slide(Vector3.UP).length() > 0.002:
				# A kerb or low prop: lift over it when there is room above.
				var lift := Vector3.UP * minf(0.42, maxf(0.06, 2.6 * delta))
				if not test_move(global_transform, lift) and not test_move(global_transform.translated(Vector3.UP * 0.42), rest.slide(Vector3.UP).normalized() * 0.12):
					global_position += lift
			motion = rest.slide(normal)
			if motion.length_squared() < 0.000001:
				break
	struggle_time += delta
	capture_pressure = 0.65
	_pose_capture(focus, delta)


func hit_by_drekavac_charge(attacker: CharacterBody3D, drop_cross := true) -> bool:
	if not can_be_captured():
		return false
	if online_replica:
		Party.send_game("battle", [party_member_id, ["knockdown", drop_cross]])
		return true
	_end_sighting_focus()
	_drop_wheelbarrow()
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
	if drop_cross:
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


## Baba Roga's cutscene has the screen from here until it is stopped or the level reloads.
func begin_pot_cutscene(cutscene: Node3D) -> void:
	pot_cutscene = cutscene
	struggle_hud.hide()
	capture_scream.stop()


func end_capture() -> void:
	if is_instance_valid(pot_cutscene):
		pot_cutscene.stop()
	pot_cutscene = null
	if is_instance_valid(dragging_captor):
		pickup_prompt.hide()
		_stand_clear.call_deferred()
	dragging_captor = null
	if online_replica:
		Party.send_game("battle", [party_member_id, ["release", global_transform]])
		collision_mask = 0
		_roof_fall = false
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
	capture_light.light_energy = 0.65
	struggle_hud.hide()


## After being dragged: make sure the body is not left inside a wall or under a beam.
func _stand_clear() -> void:
	if health <= 0 or _has_standing_clearance():
		return
	for radius: float in [0.35, 0.7, 1.1, 1.6]:
		for index in 8:
			var offset := Vector3.FORWARD.rotated(Vector3.UP, TAU * index / 8.0) * radius
			for lift: float in [0.05, 0.35]:
				var home_position := global_position
				global_position += offset + Vector3.UP * lift
				if _has_standing_clearance():
					_reset_view_smoothing()
					return
				global_position = home_position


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
	if online_replica:
		Party.send_game("battle", [party_member_id, ["bite"]])
		return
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


func aim_roof_camera(focus: Vector3, zoom: float, roll := 0.0, fov_offset := 0.0) -> void:
	var aim := camera.global_position.direction_to(focus)
	if not aim.is_zero_approx():
		if aim.slide(Vector3.UP).length_squared() > 0.000001:
			rotation.y = atan2(-aim.x, -aim.z)
		head.rotation = Vector3(asin(clampf(aim.y, -1.0, 1.0)), 0.0, 0.0)
	camera.rotation.z = roll
	camera.fov = clampf(captured_fov - zoom * 9.0 + fov_offset, 25.0, 110.0)
	capture_light.light_energy = lerpf(0.65, 1.25, zoom)


func launch_roof_fall(direction: Vector3, focus: Callable) -> void:
	_roof_fall = true
	_roof_fall_time = 0.0
	_roof_focus = focus
	if online_replica:
		collision_mask = 1  # to land on the ground; end_capture clears it
	velocity = direction * 6.2 + Vector3.UP * 3.4


func _update_roof_fall(delta: float) -> void:
	_roof_fall_time += delta
	velocity.y -= gravity * delta
	move_and_slide()
	if _roof_focus.is_valid():
		# Keep her in frame as she leans over the ledge: the shove's roll and FOV punch settle,
		# then the fall starts to tumble and the view stretches wide.
		var t := _roof_fall_time
		var kick := 1.0 - smoothstep(0.0, 0.55, t)
		var tumble := sin(t * 2.6) * 0.38 * smoothstep(0.3, 1.4, t)
		var shake := sin(t * 47.0) * 0.025 * kick
		aim_roof_camera(_roof_focus.call(), 1.0 - smoothstep(0.0, 0.45, t), 0.13 * kick + tumble + shake,
			15.0 * kick + 18.0 * smoothstep(0.5, 2.2, t))
	if (is_on_floor() and _roof_fall_time > 0.35) or _roof_fall_time > 7.0:
		_roof_fall = false
		_roof_focus = Callable()
		finish_capture("The Serbian Dancing Lady threw you from the hospital.")


func finish_capture(message: String) -> void:
	if capture_committed or health <= 0:
		return
	capture_committed = true
	struggle_hud.hide()
	death_subtitle.text = message
	if bite_curtain:
		bite_curtain.hide()
	take_damage(health)


func change_mental_health(amount: float) -> void:
	if online_replica:
		Party.send_game("battle", [party_member_id, ["sanity", amount]])
		return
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
	var intensity := maxf(mental_health_effect * MENTAL_HEALTH_BLUR, _location_blur)
	mental_health_fx.visible = intensity > 0.0 or _drunk > 0.0 or _hurt > 0.0
	mental_health_blur.set_shader_parameter("intensity", intensity)


## Follows sanity and health over a second or so, so that a drink or a scare is felt and not switched.
func _update_drunk_vision(delta: float) -> void:
	# The Karakundzula's last scare is seen clearly.
	var sober := online_replica or (is_instance_valid(captor) and is_instance_valid(captor.get(&"burial")))
	if sober:
		mental_health_effect = 0.0
	var wanted := 0.0 if sober else clampf(1.0 - mental_health / DRUNK_MENTAL_HEALTH, 0.0, 1.0)
	var wounds := 0.0 if sober else clampf(1.0 - health / HURT_HEALTH, 0.0, 1.0)
	if is_equal_approx(_drunk, wanted) and is_equal_approx(_hurt, wounds):
		if sober and mental_health_fx.visible:
			_refresh_mental_health_blur()
		return
	_drunk = 0.0 if sober else move_toward(_drunk, wanted, delta * 0.7)
	_hurt = 0.0 if sober else move_toward(_hurt, wounds, delta * 1.5)
	mental_health_blur.set_shader_parameter("drunk", _drunk)
	mental_health_blur.set_shader_parameter("hurt", _hurt)
	_refresh_mental_health_blur()


func _update_mental_health_damage(delta: float) -> void:
	if mental_health > 0.0 or health <= 0 or is_instance_valid(pot_cutscene):
		return
	mental_health_damage_time += delta
	if mental_health_damage_time >= 1.0:
		mental_health_damage_time -= 1.0
		if health <= MENTAL_HEALTH_DAMAGE_PER_SECOND:
			death_subtitle.text = "Your sanity ran out."
		take_damage(MENTAL_HEALTH_DAMAGE_PER_SECOND)


func set_objective_text(text: String, progress: float = -1.0, hint: String = "") -> void:
	$HealthHUD/ObjectiveTracker.present(text, progress, hint)


## How this player handles a door or a drawer: crouching is careful, sprinting is not.
func touch_manner() -> StringName:
	# A friend's copy in the leader's game knows both only from the pose it was sent.
	if caretaker.observed_crouch if online_replica else is_crouched:
		return &"ease"
	if caretaker.observed_sprint if online_replica else is_sprinting:
		return &"shove"
	return &""


## Shows the hand taking `thing`, which has just gone into the bag, after `delay` seconds.
func take_in_hand(thing: Node3D, item: StringName, delay := 0.0, rim := 0.0) -> void:
	if not online_replica and health > 0 and not is_instance_valid(captor):
		emotes.take(thing, item, delay, rim)


func has_inventory_item(item_id: StringName) -> bool:
	if item_id == &"flashlight":
		return AdventureInventory.has_headlamp if uses_headlamp else AdventureInventory.has_flashlight
	if item_id == &"headlamp":
		return AdventureInventory.has_headlamp
	return AdventureInventory.find(item_id) >= 0


func add_inventory_item(item_id: StringName, display_name: String, source: Node = null, key: String = "") -> bool:
	if is_instance_valid(source):
		key = AdventureInventory.source_key(source)
	if not AdventureInventory.take(item_id, display_name, key, source):
		return false
	if uses_headlamp and item_id == &"headlamp":
		flashlight.switch_on()
	_refresh_inventory()
	return true


func consume_cigarette(slot: int = -1) -> bool:
	if slot == -1:
		slot = AdventureInventory.find(&"cigarette_box")
	if AdventureInventory.item_at(slot) != &"cigarette_box":
		return false
	AdventureInventory.consume(slot)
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
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon.visible = icon.texture != null
		inventory_menu.update_slot_count(count, entry)
		slot.tooltip_text = entry.get("name", "")
		slot.add_theme_stylebox_override("panel", inventory_menu.hotbar_style(index == AdventureInventory.equipped_slot))
		# Shows which slot the controller's use button acts on.
		slot.self_modulate = Color(1.0, 0.86, 0.72) if Controller.using_gamepad and index == pad_hotbar_slot else Color.WHITE
	_update_equipped_model()
	inventory_menu.refresh()


func _update_equipped_model() -> void:
	if online_replica:
		return  # this game's bag is not theirs; their hands come with their pose
	var hands_free: bool = _drekavac_knockdown_left <= 0.0 and not inventory_menu.is_open() and not is_instance_valid(captor) and not is_hiding() and not camcorder.visible and not emotes.hand.visible and not held_phone.is_raised() and health > 0
	# A hotbar item only comes up once the flashlight has finished lowering out of the hand,
	# except the cross, which shares the hands with the flashlight.
	var can_show_equipment: bool = hands_free and (uses_headlamp or not flashlight_model.visible)
	var equipped_item := AdventureInventory.item_at(AdventureInventory.equipped_slot)
	potion_in_hand.visible = can_show_equipment and equipped_item == &"blinding_despair"
	hammer_pivot.visible = can_show_equipment and equipped_item == &"sledgehammer"
	var show_cross := equipped_item == DREKAVAC_CROSS and (hands_free or (is_instance_valid(dragging_captor) and health > 0))
	if show_cross and not held_cross:
		_create_held_cross()
	if held_cross:
		held_cross.visible = show_cross
	caretaker.hammer_equipped = can_show_equipment and equipped_item == &"sledgehammer"
	_pose_held_item(can_show_equipment)


## Quest items are held in the Caretaker's own hand (see held_items.gd).
func _pose_held_item(can_show: bool) -> void:
	var item := AdventureInventory.item_at(AdventureInventory.equipped_slot)
	caretaker.hold_item(item if can_show and HeldItems.can_hold(item) else &"", head.rotation.x)


func _create_held_cross() -> void:
	held_cross = METAL_CROSS.instantiate()
	held_cross.name = "HeldCross"
	# Held in the Caretaker's own skinned hand (see player_appearance.hold_cross), like the flashlight.
	caretaker.cross_mount.add_child(held_cross)
	InFront.apply(held_cross)
	for part: MeshInstance3D in held_cross.find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_update_cross_hand()


func _update_cross_hand() -> void:
	if not held_cross:
		return
	# The flashlight stays visible until the right arm finishes lowering.
	cross_in_left_hand = flashlight_model.is_visible_in_tree()
	_pose_cross_hand(0.0)


func _pose_cross_hand(delta: float) -> void:
	if not held_cross:
		return
	var pitch: float = get_node("Head").rotation.x
	cross_aim_pitch = pitch if delta <= 0.0 else lerp_angle(cross_aim_pitch, pitch, 1.0 - exp(-delta * 17.0))
	caretaker.hold_cross(1.0 if held_cross.visible else 0.0, cross_aim_pitch, cross_in_left_hand)


func show_replica_cross(raised: bool) -> void:
	if raised and not held_cross:
		_create_held_cross()
	if held_cross and (raised or held_cross.visible):
		held_cross.visible = raised
		_update_cross_hand()


func has_raised_drekavac_cross() -> bool:
	return is_instance_valid(held_cross) and held_cross.visible


func is_gameplay_input_available() -> bool:
	return can_use_items() and not is_hiding()


## True while the player can use the flashlight, phone and other small items. Unlike
## is_gameplay_input_available, this also holds inside a hiding spot.
func can_use_items() -> bool:
	return health > 0 and _drekavac_knockdown_left <= 0.0 and not is_instance_valid(captor) and not inventory_menu.is_open() and not held_phone.presenting and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func is_hiding() -> bool:
	return replica_hidden if online_replica else is_instance_valid(hiding_spot)


func is_peeking() -> bool:
	return replica_peeking if online_replica else is_hiding() and peek_exposed and _wants_to_peek()


func get_sneak_approach() -> Vector3:
	if is_instance_valid(hiding_spot):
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


## The seat puts the eyes at the player's origin, so the unseen body moves down to keep the flashlight
## at its usual place in view. The light also leans out and turns with the head while peeking.
func _carry_light_in_hiding() -> void:
	var lean := camera.position - camera_rest
	if uses_headlamp:
		flashlight.position = HEADLAMP_BEAM_POSITION + lean
	caretaker.rotation.y = head.rotation.y
	lean.z += HIDING_LIGHT_PULL * (1.0 - peek_amount)
	caretaker.position = head.position + head.basis * lean - caretaker.basis * standing_head_position


func _set_body_in_hiding(hidden: bool) -> void:
	for part: MeshInstance3D in caretaker.get_node(^"Model").find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if hidden else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if hidden:
		_carry_light_in_hiding()
		return
	caretaker.transform = Transform3D.IDENTITY
	if uses_headlamp:
		flashlight.position = HEADLAMP_BEAM_POSITION


## What the Caretaker holds right now: &"flashlight", &"camcorder", &"phone", the equipped hotbar
## item's id, or &"" when both hands are free. Only one of these is ever held (see free_hands_for).
func item_in_hands() -> StringName:
	if camcorder.visible:
		return &"camcorder"
	if held_phone.is_open:
		return &"phone"
	if not uses_headlamp and flashlight.mode != FlashlightControl.Mode.OFF:
		return &"flashlight"
	return AdventureInventory.item_at(AdventureInventory.equipped_slot)


## The player can hold one thing at a time. Call this before raising `item` (&"flashlight",
## &"camcorder", &"phone" or a hotbar item id): everything else in hand is put away first, so taking
## out the flashlight lowers an equipped hotbar item, and equipping an item switches the flashlight off.
## The headlamp is worn, not held, so it stays on.
## One exception: on Drekavac the cross (right hand) and the flashlight (left hand) go together.
func free_hands_for(item: StringName) -> void:
	if item != &"flashlight":
		emotes.let_go()
	if item not in [&"flashlight", DREKAVAC_CROSS] and not uses_headlamp and flashlight.mode != FlashlightControl.Mode.OFF:
		flashlight.switch_off()
	if item != &"camcorder" and camcorder.visible:
		camcorder.set_active(false)
	if item != &"phone" and held_phone.is_raised():
		held_phone.put_away(true)
	var equipped := AdventureInventory.item_at(AdventureInventory.equipped_slot)
	if AdventureInventory.equipped_slot >= 0 and equipped != item and not (item == &"flashlight" and equipped == DREKAVAC_CROSS):
		_end_potion_preview()
		AdventureInventory.equipped_slot = -1
	_refresh_inventory()


func set_camcorder_active(active: bool) -> void:
	if active:
		free_hands_for(&"camcorder")
	camcorder.set_active(active)
	if is_on_wheelbarrow():
		pickup_prompt.visible = not active  # both hints stand in the same place
	if active:
		_end_potion_preview()
	_update_equipped_model()


func enter_hiding_spot(spot: Node3D, seat: Marker3D) -> bool:
	if health <= 0 or is_instance_valid(captor) or is_instance_valid(rider) or is_hiding():
		return false
	set_camcorder_active(false)
	var eyes := camera.global_transform
	hiding_spot = spot
	hiding_entry_position = global_position
	hiding_collision_layer = collision_layer
	collision_layer = 0
	velocity = Vector3.ZERO
	watching_witch = false
	_end_potion_preview()
	_set_crouched(false)
	_crouch_weight = 0.0
	caretaker.pose_crouch(0.0, Vector3.ZERO, 0.0)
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
	_set_body_in_hiding(true)
	_reset_view_smoothing()
	var light_hint := "    %s  Light" % control_key_label(&"flashlight_toggle", "F") if has_inventory_item(&"flashlight") else ""
	var phone_hint := "    %s  Phone" % Controller.pick(control_key_label(&"phone", "T"), "Tap %s" % control_key_label(&"push_to_talk", "D-pad ↑"))
	var photo_hint := "    %s  Camcorder" % control_key_label(&"camera_mode", "C") if hiding_spot.allows_photography else ""
	pickup_prompt.text = "Hold %s  Peek%s%s%s    %s  Leave the %s" % [Controller.pick("RMB", "LT"), light_hint, phone_hint, photo_hint, _interact_key_label(), hiding_spot.spot_name]
	pickup_prompt.show()
	feel.glide(eyes, spot.CLIMB_TIME, 0.14)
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
		clearance.transform = Transform3D(body_collider.basis, standing_position + standing_collision_position)
		if not space.intersect_shape(clearance, 1).is_empty():
			continue
		_end_sighting_focus()
		var eyes := camera.global_transform
		var climb_time: float = hiding_spot.CLIMB_TIME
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
		_set_body_in_hiding(false)
		_update_equipped_model()
		pickup_prompt.hide()
		_reset_view_smoothing()
		feel.glide(eyes, climb_time * 0.85, 0.05)
		return true
	return false


func _release_hiding_spot() -> void:
	if is_instance_valid(hiding_spot):
		set_camcorder_active(false)
		cancel_peek()
		hiding_spot.release(self)
		hiding_spot = null
		_set_body_in_hiding(false)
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
	_sound(&"whoosh", -14.0)
	feel.kick(Vector3(-2.2, 0.7, 1.0), Vector3(-0.5, -0.8, -2.5))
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
	wheelbarrow = null
	if preview_projectile:
		preview_projectile.free()


func _update_pickup_target() -> void:
	aimed_door = null
	aimed_interaction = null
	pickup_prompt.hide()
	if not is_gameplay_input_available():
		aimed_pickup = null
		return
	var target := _interaction_probe.target(camera, PICKUP_DISTANCE)
	if not target:
		_focus_glow.show_on(null)
		aimed_pickup = null
		return
	var key := _interact_key_label()
	if target.is_in_group("pickup"):
		aimed_pickup = target
		var has_space: bool = AdventureInventory.has_space_for(target.get("item_id"))
		pickup_prompt.text = "%s  Pick up %s" % [key, target.display_name] if has_space else "Inventory full"
		_focus_glow.show_on(target if has_space else null)
		pickup_prompt.show()
		return
	aimed_pickup = null
	if target.is_in_group("interactable"):
		aimed_interaction = target
	else:
		aimed_door = target
	pickup_prompt.text = target.interaction_prompt(key)
	# Every prompt that offers something names the key; "The chest is empty" does not.
	_focus_glow.show_on(target if pickup_prompt.text.contains(key + "  ") else null)
	pickup_prompt.show()


func _interact_key_label() -> String:
	return control_key_label(&"interact", "E")


func control_key_label(action: StringName, fallback: String) -> String:
	return Controller.binding_label(action, fallback)


func _input(event: InputEvent) -> void:
	if _drekavac_knockdown_left > 0.0:
		return
	if is_instance_valid(captor):
		if captor == dragging_captor and health > 0 and event.is_pressed() and not event.is_echo():
			var cross_slot := AdventureInventory.find(DREKAVAC_CROSS)
			var hotbar_slot: int = event.physical_keycode - KEY_1 if event is InputEventKey else -1
			var pressed_cross_slot := cross_slot < AdventureInventory.HOTBAR_COUNT and hotbar_slot == cross_slot
			if cross_slot >= 0 and (event.is_action_pressed("interact") or pressed_cross_slot):
				free_hands_for(DREKAVAC_CROSS)
				AdventureInventory.equipped_slot = cross_slot
				_refresh_inventory()
		elif not scripted_capture:
			_handle_struggle(event)
		get_viewport().set_input_as_handled()
		return
	if held_phone.presenting:
		return  # only the menu's keys work until the cutscene is over
	if is_on_wheelbarrow() and is_gameplay_input_available():
		if event.is_action_pressed("interact") and not event.is_echo():
			var zone: Node = wheelbarrow.get_node("Handles" if wheelbarrow_role == &"push" else "TubSeat")
			if not Party.route_interaction(zone, self):
				wheelbarrow.leave(self)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_action_pressed(&"world_map") and inventory_menu.can_open_world_map():
			if inventory_menu.is_open() and inventory_menu.world_map_panel.visible:
				inventory_menu.close()
			elif inventory_menu.is_open() or can_use_items():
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
	if is_hiding():
		if _handle_hiding_input(event):
			get_viewport().set_input_as_handled()
		return
	if not is_gameplay_input_available():
		return
	if held_phone.is_focused() and held_phone.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("whistle") and not event.is_echo():
		_whistle()
		get_viewport().set_input_as_handled()
		return
	if not held_phone.is_focused() and event is InputEventJoypadButton and _handle_pad_hotbar(event):
		get_viewport().set_input_as_handled()
		return
	if held_phone.handle_input(event):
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
		if event.pressed and use_held_item():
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
		var online_target: Node = aimed_pickup if is_instance_valid(aimed_pickup) else aimed_interaction if is_instance_valid(aimed_interaction) else aimed_door
		if is_instance_valid(online_target) and Party.in_game() and not Party.is_leader() and online_target.has_method(&"feel"):
			online_target.feel(self)
		if is_instance_valid(online_target) and Party.route_interaction(online_target, self):
			pickup_prompt.hide()
			get_viewport().set_input_as_handled()
			return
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


## Peeking, leaving, and the small items that fit in a hiding spot. The flashlight and cigarettes read
## their own keys. Returns true when the event was used.
func _handle_hiding_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		peek_held = event.pressed
		if not peek_held:
			set_camcorder_active(false)
		return true
	if not can_use_items():
		return false
	if event.is_action_pressed("camera_mode") and not event.is_echo() and hiding_spot.allows_photography:
		if is_peeking():
			set_camcorder_active(not camcorder.visible)
		else:
			show_interaction_message("Peek out to use the camcorder.")
		return true
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and camcorder.visible:
		camcorder.take_photo()
		return true
	if event.is_action_pressed("interact") and not event.is_echo():
		hiding_spot.leave(self)
		return true
	if not held_phone.is_focused() and event is InputEventJoypadButton and _handle_pad_hotbar(event):
		return true
	if held_phone.handle_input(event):
		return true
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_5:
		var slot: int = event.physical_keycode - KEY_1
		if AdventureInventory.item_at(slot) not in [&"", &"cigarette_box"]:
			use_inventory_slot(slot)
			return true
	return false


## D-pad left / right picks a hotbar slot; the use button (RB) uses it like its number key.
func _handle_pad_hotbar(event: InputEventJoypadButton) -> bool:
	if not event.pressed:
		return false
	if event.button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
		var step := -1 if event.button_index == JOY_BUTTON_DPAD_LEFT else 1
		pad_hotbar_slot = wrapi(pad_hotbar_slot + step, 0, AdventureInventory.HOTBAR_COUNT)
		var entry: Dictionary = AdventureInventory.slots[pad_hotbar_slot]
		var item_name: String = entry.get("name", "Empty")
		var use_hint := "" if entry.is_empty() else "    %s  Use" % control_key_label(&"use_item", "RB")
		show_interaction_message("Slot %d · %s%s" % [pad_hotbar_slot + 1, item_name, use_hint])
		_refresh_inventory()
		return true
	if event.is_action_pressed(&"use_item"):
		var item := AdventureInventory.item_at(pad_hotbar_slot)
		if item == &"cigarette_box":
			emotes.smoke_from_slot(pad_hotbar_slot)
		elif item != &"":
			use_inventory_slot(pad_hotbar_slot)
		return true
	return false


func _swing_sledgehammer() -> void:
	if not hammer_pivot.visible or (_hammer_swing and _hammer_swing.is_running()):
		return
	_hammer_swing = create_tween()
	caretaker.broadcast_action(&"hammer")
	# Lift it back over the shoulder, drop it hard through the centre of view, bounce, recover.
	_tween_hammer(HAMMER_WINDUP, 0.30, Tween.TRANS_QUAD, Tween.EASE_OUT)
	_hammer_swing.parallel().tween_callback(feel.kick.bind(Vector3(1.6, 0.0, -0.9), Vector3(0.0, 0.6, 0.8)))
	_hammer_swing.tween_interval(0.05)
	_hammer_swing.tween_callback(_sound.bind(&"whoosh", -11.0))
	_tween_hammer(HAMMER_STRIKE, 0.15, Tween.TRANS_QUART, Tween.EASE_IN)
	_hammer_swing.tween_callback(_strike_with_sledgehammer)
	_tween_hammer(HAMMER_RECOIL, 0.07, Tween.TRANS_QUAD, Tween.EASE_OUT)
	_hammer_swing.tween_interval(0.08)
	_tween_hammer(HAMMER_REST, 0.40, Tween.TRANS_SINE, Tween.EASE_IN_OUT)


static func _hammer_transform(key: Array) -> Transform3D:
	var shaft: Vector3 = (key[1] - key[0]).normalized()
	var face: Vector3 = (key[2] as Vector3).slide(shaft).normalized()
	var basis := Basis(face, shaft, face.cross(shaft)).scaled_local(Vector3.ONE * HAMMER_SCALE)
	return Transform3D(basis, key[0])


func _tween_hammer(key: Array, duration: float, trans: Tween.TransitionType, ease: Tween.EaseType) -> void:
	var to := _hammer_transform(key)
	var state := {}
	_hammer_swing.tween_callback(func(): state.from = hammer_pivot.transform)
	_hammer_swing.tween_method(func(weight: float):
		var from: Transform3D = state.from
		var turn := from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), weight)
		hammer_pivot.transform = Transform3D(Basis(turn).scaled_local(Vector3.ONE * HAMMER_SCALE), from.origin.lerp(to.origin, weight))
		# Tweens run after _process, so the hands would trail a frame behind the shaft.
		emotes.follow_hammer()
	, 0.0, 1.0, duration).set_trans(trans).set_ease(ease)


func _strike_with_sledgehammer() -> void:
	if not hammer_pivot.visible:
		return
	var impact := _sledgehammer_impact()
	if impact.is_empty():
		feel.kick(Vector3(-2.0, 0.0, 0.4), Vector3(0.0, -1.2, -1.0))  # nothing there: the weight pulls on
		return
	feel.kick(Vector3(2.6, 0.0, 1.5), Vector3(0.0, 0.8, 2.2))
	Controller.rumble(0.5, 0.8, 0.16)
	HammerImpact.show_at(impact, self)
	if impact.collider.is_in_group(&"gramophone"):
		if not Party.route_interaction(impact.collider, self):
			impact.collider.strike_instrument(impact.shape)


func _sledgehammer_impact() -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position,
		camera.global_position - camera.global_basis.z * 2.45, 1, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray)


func _is_looking_at_baba_roga() -> bool:
	if not is_gameplay_input_available():
		return false
	var start := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(start, start - camera.global_basis.z * camera.far, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.collider.is_in_group("baba_roga")


## Equips the hotbar item in `slot`, putting away whatever else is in hand, or lowers it when it is
## already equipped. Returns true when the item is now held.
func _toggle_equipped(slot: int) -> bool:
	_sound(&"raise", -21.0)
	if AdventureInventory.equipped_slot == slot:
		AdventureInventory.equipped_slot = -1
		return false
	feel.kick(Vector3(-0.3, 0.0, -0.35), Vector3(0.0, -0.4, 0.0))
	free_hands_for(AdventureInventory.item_at(slot))
	AdventureInventory.equipped_slot = slot
	return true


## Left click opens a paper in the hand full screen, or drinks the rakija. False when it does neither.
func use_held_item() -> bool:
	if caretaker.held_item == &"rakija":
		_drink_rakija()
		return true
	if not HeldItems.can_read(caretaker.held_item):
		return false
	read_document(caretaker.held_item)
	return true


func _drink_rakija() -> void:
	if _drinking or not _needs_rakija():
		return
	_drinking = true
	_feel_drink()
	await caretaker.drink()
	_drinking = false
	# A monster or another item may have emptied the hand halfway.
	if caretaker.held_item == &"rakija":
		_swallow_rakija(AdventureInventory.equipped_slot)


## The head goes back with the bottle and gives with every swallow. Timed to player_appearance.drink().
func _feel_drink() -> void:
	var sip := create_tween()
	sip.tween_interval(0.12)
	sip.tween_callback(_sound.bind(&"uncork", -14.0))
	sip.tween_callback(feel.tilt.bind(9.0, 4.0)).set_delay(0.20)
	for swallow in 3:
		sip.tween_callback(_sound.bind(&"gulp", -14.0)).set_delay(0.28)
		sip.tween_callback(feel.kick.bind(Vector3(0.9, 0.0, 0.0), Vector3(0.0, 0.3, 0.0)))
	sip.tween_callback(feel.tilt.bind(0.0, 4.5)).set_delay(0.34)
	sip.tween_callback(_sound.bind(&"exhale", -17.0)).set_delay(0.30)


func _sound(sound: StringName, volume: float) -> void:
	Sounds.play(self, sound, camera.to_global(Vector3(0.05, -0.15, -0.35)), volume, 10.0)


func _needs_rakija() -> bool:
	if health < MAX_HEALTH or mental_health < 100.0:
		return true
	show_interaction_message("You feel fine. Save it for later.")
	return false


func _swallow_rakija(slot: int) -> void:
	AdventureInventory.consume(slot)
	health = MAX_HEALTH
	health_changed.emit(health)
	change_mental_health(100.0)
	_refresh_inventory()
	show_interaction_message("The rakija burns all the way down. Health and sanity are full.")


func read_document(item: StringName) -> void:
	set_camcorder_active(false)
	match item:
		&"cake_note":
			inventory_menu.open_cake_note()
		&"drekavac_world_map":
			inventory_menu.open_world_map()
		AdventureInventory.PHOTO_QUEST:
			inventory_menu.open_photo()
	_update_equipped_model()


func use_inventory_slot(slot: int) -> void:
	if is_hiding() and AdventureInventory.item_at(slot) in TOO_BIG_TO_HIDE_WITH:
		show_interaction_message("There is no room to use that in here.")
		return
	match AdventureInventory.item_at(slot):
		&"battery":
			if unlimited_flashlight or not has_inventory_item(&"flashlight") or flashlight.battery >= 100.0:
				show_interaction_message("The flashlight does not need a battery.")
				return
			flashlight.recharge()
			AdventureInventory.consume(slot)
		&"blinding_despair":
			if _toggle_equipped(slot):
				var throw_button := Controller.pick("left-click", "RT")
				show_interaction_message("Blinding Despair equipped. Hold and release %s to throw." % throw_button if show_potion_arc else "Blinding Despair equipped. %s to throw." % (throw_button.left(1).to_upper() + throw_button.substr(1)))
		&"sledgehammer":
			_toggle_equipped(slot)
		&"rakija":
			if is_hiding():
				if _needs_rakija():
					_swallow_rakija(slot)
			elif _toggle_equipped(slot):
				show_interaction_message("%s to drink. It restores all health and sanity." % Controller.pick("Left-click", "RT"))
		DREKAVAC_CROSS:
			if _toggle_equipped(slot):
				show_interaction_message("Aim the cross at Drekavac to hold it back.")
		var item when HeldItems.can_read(item):
			if is_hiding():
				read_document(item)
			elif _toggle_equipped(slot):
				show_interaction_message("%s to look at it closely." % Controller.pick("Left-click", "RT"))
		var item when HeldItems.can_hold(item):
			if is_hiding():
				show_interaction_message("There is no room to take that out in here.")
			elif _toggle_equipped(slot):
				show_interaction_message(HELD_ITEM_HINTS.get(item, ""))
	_refresh_inventory()
