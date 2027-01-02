extends Node3D
## The flip phone in the player's left hand. T flips it open low at the side; looking down, or slowly
## to the left, brings the display up, and in a hiding spot it comes up by itself. While it is up, the mouse moves the cursor on the display, and
## pushing the cursor past an edge turns the view away again.

## The player closed the phone, or lost hold of it. That ends a call.
signal folded

const Arm := preload("res://Models/Player/Emotes/first_person_arm.gd")
const InFront := preload("res://Models/Player/in_front.gd")
const PhoneModel := preload("res://Models/Phone/flip_phone.glb")
const PhoneScreen := preload("res://Models/Phone/phone_screen.gd")
const SOUNDS := {
	&"open": preload("res://SFX/Phone/flip_open.wav"),
	&"close": preload("res://SFX/Phone/flip_close.wav"),
	&"key": preload("res://SFX/Phone/key.wav"),
	&"buzz": preload("res://SFX/Phone/buzz.wav"),
	&"hang_up": preload("res://SFX/Phone/hang_up.wav"),
}
const RAISE_TIME := 0.42
const LOWER_TIME := 0.34
## The lid starts to turn once the phone is this far up, and closes before the phone goes down.
const LID_AT := 0.5
const CLOSE_LID_TIME := 0.24
const LID_ANGLE := deg_to_rad(24.0)
const SCREEN_FROM_HINGE := 0.047
const SCREEN_HEIGHT := 0.0533
## Share of the view's height that the display fills while reading, and how far the view zooms in.
const READING_SHARE := 0.50
const READING_FOV := 50.0
## The same two while a cutscene has the phone and closes in on the display.
const ZOOMED_SHARE := 0.93
const ZOOMED_FOV := 32.0
const LOOK_DOWN_START := deg_to_rad(14.0)
const LOOK_DOWN_FULL := deg_to_rad(33.0)
const GLANCE_START := deg_to_rad(18.0)
const GLANCE_FULL := deg_to_rad(30.0)
const GLANCE_MAX := deg_to_rad(42.0)
## Turning faster than this (radians per second) is a real turn, not a glance at the phone.
const GLANCE_TURN_LIMIT := 2.2
const EDGE_RESISTANCE := 45.0
const BACKLIGHT := 2.1
const ELBOW := Vector3(-0.34, -0.58, -0.10)
# Little, ring, middle, index, thumb: fingers wrap the back and right edge, the thumb rests on the keys.
const GRIP := [Vector3(0.20, 1.30, 0.80), Vector3(0.14, 1.30, 0.80), Vector3(0.12, 1.28, 0.80), Vector3(0.10, 1.25, 0.75), Vector3(0.25, 0.40, 0.35)]
const THUMB_SWING := -0.5

var is_open := false
var grip_curls := GRIP
var grip_swing := THUMB_SWING
var screen: PhoneScreen
## 0 in the pocket, 1 in the hand.
var lift := 0.0
## 0 held low at the side, 1 up in front of the eyes.
var reading := 0.0
var ringing := false
## A cutscene has the phone: the player can only watch. `presented_reading` brings the display up in
## front of the eyes and `presented_zoom` closes in on it.
var presenting := false
var presented_reading := 0.0
var presented_zoom := 0.0
var _zoom := 0.0
var _focused := false
var _lid_open := false
var _close_left := 0.0
var _glance := 0.0
var _edge_push := Vector2.ZERO
var _turn_lag := Vector2.ZERO
var _yaw_before := 0.0
var _pitch_before := 0.0
var _base_fov := 75.0
var _last_fov := -1.0
var _tap := 0.0
var _time := 0.0
var _taught := false
var _view: SubViewport
var _model: Node3D
var _player: AnimationPlayer
var _hand: Node3D
var _rig: Skeleton3D
var _glow: OmniLight3D
var _sound: AudioStreamPlayer
var _toast: Label
var _crosshair: CanvasItem
var _toast_motion: Tween


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	if owner.online_replica:
		set_process(false)
		return
	_view = SubViewport.new()
	_view.name = "Display"
	_view.size = Vector2i(PhoneScreen.SIZE * 2.0)
	_view.size_2d_override = Vector2i(PhoneScreen.SIZE)
	_view.size_2d_override_stretch = true
	_view.disable_3d = true
	_view.world_2d = World2D.new()
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	screen = PhoneScreen.new()
	_view.add_child(screen)
	_model = PhoneModel.instantiate()
	add_child(_model)
	for part: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		part.layers = Arm.VIEWMODEL_LAYER
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part.name == &"Screen":
			var display := StandardMaterial3D.new()
			display.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			display.albedo_texture = _view.get_texture()
			# The levels' night tone mapping darkens it, so a backlight has to be brighter than white.
			display.albedo_color = Color(BACKLIGHT, BACKLIGHT, BACKLIGHT)
			part.material_override = display
	_player = _model.find_children("*", "AnimationPlayer", true, false)[0]
	_player.play(&"FlipClose")
	_player.advance(10.0)
	_hand = Node3D.new()
	_hand.name = "Hand"
	add_child(_hand)
	_rig = Arm.add_anatomy(_hand, false)
	# In the phone's own space: the palm behind the keypad half, the fingers angled across its back.
	_hand.basis = Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP) * Basis(Vector3.BACK, -0.8)
	_hand.position = Vector3(-0.070, -0.032, 0.135)
	Arm.bend_fingers(_rig, GRIP, THUMB_SWING)
	InFront.apply(self)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.62, 0.88, 0.95)
	_glow.light_energy = 0.0
	_glow.omni_range = 0.55
	_glow.light_cull_mask = Arm.VIEWMODEL_LAYER
	_model.add_child(_glow)
	_glow.position = Vector3(0, 0.05, -0.02)
	_sound = AudioStreamPlayer.new()
	_sound.bus = &"SFX"
	_sound.volume_db = -9.0
	add_child(_sound)
	_crosshair = owner.get_node("HealthHUD/Crosshair")
	_build_toast()
	screen.close_requested.connect(put_away)
	screen.key_clicked.connect(_on_key_clicked)
	var tracker: Node = owner.get_node("HealthHUD/ObjectiveTracker")
	tracker.changed.connect(_on_task_changed)
	tracker.finished.connect(_on_task_finished)


func _build_toast() -> void:
	_toast = Label.new()
	_toast.name = "PhoneNotice"
	_toast.add_theme_font_size_override("font_size", 21)
	_toast.add_theme_color_override("font_color", Color("#e7d5b8"))
	_toast.add_theme_color_override("font_outline_color", Color("#14100e"))
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.modulate.a = 0.0
	owner.get_node("HealthHUD").add_child.call_deferred(_toast)
	_toast.anchor_top = 1.0
	_toast.anchor_bottom = 1.0
	_toast.offset_left = 56.0
	_toast.offset_top = -204.0  # above the meters


## A short line above the meters at the bottom left, such as a new task. With `hold` it stays until the next call.
func notify_player(message: String, hold := false) -> void:
	if _toast_motion:
		_toast_motion.kill()
	if message.is_empty():
		_toast.modulate.a = 0.0
		return
	_toast.text = "%s  %s" % [Controller.binding_label(&"phone", "T") if not Controller.using_gamepad else "Tap %s" % Controller.binding_label(&"push_to_talk", "D-pad ↑"), message]
	_toast.modulate.a = 1.0
	if not hold:
		_toast_motion = create_tween()
		_toast_motion.tween_interval(3.2)
		_toast_motion.tween_property(_toast, "modulate:a", 0.0, 0.5)


func play_sound(sound: StringName) -> void:
	_sound.stream = SOUNDS[sound]
	_sound.play()


func _on_task_changed(text: String, progress: float, hint: String, checklist: String) -> void:
	var fresh := not text.is_empty() and text != screen.task_text or not checklist.is_empty() and screen.checklist.is_empty()
	screen.set_task(text, progress, hint, checklist)
	if fresh:
		announce("New task")


func _on_task_finished(text: String) -> void:
	screen.add_finished(text)
	announce("Task done")


## Takes the phone away from the player's own controls until end_presentation().
func begin_presentation() -> void:
	put_away(true)
	presenting = true
	presented_reading = 0.0
	presented_zoom = 0.0
	_sound.stop()
	notify_player("")


func end_presentation() -> void:
	presenting = false
	presented_zoom = 0.0
	screen.show_page(PhoneScreen.Page.HOME)
	if not screen.task_text.is_empty():
		announce("New task")


## Buzzes and shows a short line, unless the player is looking at the phone already.
func announce(message: String) -> void:
	if ringing or _focused or presenting:
		return
	if not _sound.playing:
		play_sound(&"buzz")
	notify_player(message)


func is_raised() -> bool:
	return is_open or lift > 0.0


func is_focused() -> bool:
	return _focused


## True while the arm is free and nothing else needs the player's hands or eyes.
func can_hold() -> bool:
	return owner.health > 0 and owner._drekavac_knockdown_left <= 0.0 and not is_instance_valid(owner.captor) \
		and not owner.camcorder.visible and not owner.is_sighting_focus_active() and not owner._roof_fall


func toggle() -> void:
	if is_open:
		put_away()
	elif can_hold() and not owner.emotes.hand.visible:
		take_out()


func take_out() -> void:
	is_open = true
	_close_left = 0.0
	_glance = 0.0
	_yaw_before = owner.rotation.y
	_pitch_before = owner.head.rotation.x
	visible = true
	# Only one thing fits in the hands: taking the phone out puts the flashlight or held item away.
	owner.free_hands_for(&"phone")
	owner._end_potion_preview()
	owner._update_equipped_model()
	if not ringing:
		notify_player("")
	if not _taught and not presenting:
		_taught = true
		if owner.is_hiding():
			owner.show_interaction_message(Controller.pick("Move the mouse to point, click to choose.", "The right stick points, RT chooses."))
			return
		owner.show_interaction_message(Controller.pick("Look down to use the phone. Move the mouse to point, click to choose.",
			"Look down to use the phone. The right stick points, RT chooses."))


## Folds the phone and lowers it. With `at_once` it is gone this frame, as when something grabs the player.
func put_away(at_once := false) -> void:
	if owner.online_replica:
		return
	if at_once:
		_restore_view()
	if not is_raised():
		return
	var was_open := is_open
	is_open = false
	_focused = false
	if was_open and _lid_open:
		_lid_open = false
		_close_left = CLOSE_LID_TIME
		_player.play(&"FlipClose")
		play_sound(&"close")
	if was_open:
		folded.emit()
	if at_once:
		_player.advance(10.0)
		lift = 0.0
		reading = 0.0
		visible = false
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _on_key_clicked() -> void:
	_tap = 1.0
	play_sound(&"key")
	Controller.rumble(0.12, 0.0, 0.05)


## Events while the player is in control. Returns true when the phone used the event.
func handle_input(event: InputEvent) -> bool:
	if presenting:
		return false
	if event.is_action_pressed(&"phone") and not event.is_echo():
		if event is InputEventAction and is_open and screen.page == PhoneScreen.Page.TALKING:
			return true  # a short push-to-talk press on a controller, not a wish to hang up
		toggle()
		return true
	if not is_open:
		return false
	if event is InputEventMouseButton:
		if event.pressed and _focused:
			match event.button_index:
				MOUSE_BUTTON_LEFT:
					screen.click()
				MOUSE_BUTTON_WHEEL_UP:
					screen.scroll(-34.0)
				MOUSE_BUTTON_WHEEL_DOWN:
					screen.scroll(34.0)
		return event.button_index == MOUSE_BUTTON_LEFT or _focused
	if event is InputEventKey and event.pressed:
		if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_5:
			# Reaching for an item puts the phone back first.
			put_away()
			return false
		if _focused:
			match event.physical_keycode:
				KEY_UP:
					screen.step_cursor(Vector2.UP)
				KEY_DOWN:
					screen.step_cursor(Vector2.DOWN)
				KEY_LEFT:
					screen.step_cursor(Vector2.LEFT)
				KEY_RIGHT:
					screen.step_cursor(Vector2.RIGHT)
				KEY_ENTER, KEY_KP_ENTER:
					screen.click()
				_:
					return false
			return true
	if event is InputEventJoypadButton and event.pressed:
		if event.is_action_pressed(&"use_item"):
			put_away()
			return false
		if _focused and event.button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			screen.step_cursor(Vector2.LEFT if event.button_index == JOY_BUTTON_DPAD_LEFT else Vector2.RIGHT)
			return true
	return false


## Takes the part of a look motion that moves the cursor, and returns what is left for the view.
func take_look(turn: Vector2) -> Vector2:
	if presenting:
		return Vector2.ZERO
	if not _focused:
		return turn
	var scale_to_pixels := (150.0 if Controller.using_gamepad else 420.0)
	var left := screen.move_cursor(turn * scale_to_pixels)
	if left == Vector2.ZERO:
		return Vector2.ZERO
	# A small overshoot at the edge should not move the view.
	_edge_push = (_edge_push + left).limit_length(EDGE_RESISTANCE * 2.0)
	var result := Vector2.ZERO
	if absf(_edge_push.x) > EDGE_RESISTANCE:
		result.x = left.x / scale_to_pixels
	if absf(_edge_push.y) > EDGE_RESISTANCE:
		result.y = left.y / scale_to_pixels
	return result


func _process(delta: float) -> void:
	if is_open and not can_hold():
		put_away(true)
	if not is_raised():
		return
	_time += delta
	if screen.sanity != owner.mental_health:
		screen.sanity = owner.mental_health
		screen.queue_redraw()
	var in_reach: bool = is_open and not owner.emotes.hand.visible and not owner.inventory_menu.is_open()
	_update_lift(delta, in_reach)
	_update_focus(delta, in_reach)
	_pose(delta)
	if lift <= 0.0 and not is_open:
		visible = false
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_restore_view()
		owner._update_equipped_model()


func _update_lift(delta: float, in_reach: bool) -> void:
	if in_reach:
		lift = minf(1.0, lift + delta / RAISE_TIME)
		if lift >= LID_AT and not _lid_open:
			_lid_open = true
			_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			_player.play(&"FlipOpen")
			play_sound(&"open")
	elif _close_left > 0.0:
		_close_left -= delta
	else:
		lift = maxf(0.0, lift - delta / LOWER_TIME)


func _update_focus(delta: float, in_reach: bool) -> void:
	var pitch: float = owner.head.rotation.x
	var yaw_step := angle_difference(_yaw_before, owner.rotation.y)
	var pitch_step := pitch - _pitch_before
	_yaw_before = owner.rotation.y
	_pitch_before = pitch
	var blend := 1.0 - exp(-12.0 * delta)
	_turn_lag = _turn_lag.lerp(Vector2(yaw_step, pitch_step) / maxf(delta, 0.001), blend).limit_length(5.0)
	if absf(_turn_lag.x) > GLANCE_TURN_LIMIT or owner.is_sprinting:
		_glance = move_toward(_glance, 0.0, delta * 6.0)
	else:
		_glance = clampf(_glance + yaw_step, 0.0, GLANCE_MAX)
		if not _focused:
			_glance = move_toward(_glance, 0.0, delta * 0.07)
	var wanted := 0.0
	if in_reach and _lid_open and not owner.is_sprinting:
		if owner.is_hiding():
			# The view is fixed in there, so the phone comes straight up, and goes down to peek out.
			wanted = 0.0 if owner.peek_held else 1.0
		else:
			wanted = maxf(smoothstep(LOOK_DOWN_START, LOOK_DOWN_FULL, -pitch), smoothstep(GLANCE_START, GLANCE_FULL, _glance))
	if presenting:
		wanted = presented_reading if _lid_open else 0.0
	reading = lerpf(reading, wanted, 1.0 - exp((-4.5 if presenting else -11.0) * delta))
	_zoom = lerpf(_zoom, presented_zoom, 1.0 - exp((-2.4 if presenting else -9.0) * delta))
	if wanted == 0.0 and reading < 0.002:
		reading = 0.0
	if presenting:
		_focused = false
	elif _focused:
		_focused = in_reach and wanted > 0.55
	elif wanted > 0.92 and reading > 0.7:
		_focused = true
		_edge_push = Vector2.ZERO
	_edge_push = _edge_push.move_toward(Vector2.ZERO, 55.0 * delta)
	_zoom_view()


func _zoom_view() -> void:
	var camera: Camera3D = owner.camera
	if not is_equal_approx(camera.fov, _last_fov):
		_base_fov = camera.fov  # the settings menu or a level changed it
	if reading > 0.0:
		camera.fov = lerpf(_base_fov, minf(_base_fov, lerpf(READING_FOV, ZOOMED_FOV, _zoom)), smoothstep(0.0, 1.0, reading))
	else:
		camera.fov = _base_fov
	_last_fov = camera.fov
	_crosshair.modulate.a = 1.0 - reading


func _restore_view() -> void:
	if _last_fov > 0.0 and is_equal_approx(owner.camera.fov, _last_fov):
		owner.camera.fov = _base_fov
	_last_fov = -1.0
	reading = 0.0
	_zoom = 0.0
	_crosshair.modulate.a = 1.0


func _pose(delta: float) -> void:
	var fov: float = owner.camera.fov
	# In the pocket, low at the left side, and up in front of the eyes.
	var stowed := Transform3D(Basis.from_euler(Vector3(0.35, 0.5, 0.35)), Vector3(-0.20, -0.42, -0.26))
	var ready := Transform3D(Basis.from_euler(Vector3(0.92, 0.42, 0.10)), Vector3(-0.150, -0.150, -0.300))
	var distance := SCREEN_HEIGHT / (lerpf(READING_SHARE, ZOOMED_SHARE, _zoom) * 2.0 * tan(deg_to_rad(fov) * 0.5))
	var facing := Basis(Vector3.RIGHT, PI * 0.5 - LID_ANGLE)
	var center := Vector3(0.0, lerpf(0.004, 0.0, _zoom), -distance)
	var held := Transform3D(facing, center - facing * Basis(Vector3.RIGHT, LID_ANGLE) * Vector3(0, 0, -SCREEN_FROM_HINGE))
	var up := smoothstep(0.0, 1.0, lift)
	var pose := stowed.interpolate_with(ready, up).interpolate_with(held, smoothstep(0.0, 1.0, reading))
	# A small upward throw of the wrist as the lid swings open, so that the hand seems to flick it.
	var flick := sin(clampf((lift - 0.35) / 0.65, 0.0, 1.0) * PI) if is_open else 0.0
	pose.origin += Vector3(0.0, 0.016, 0.0) * flick
	pose.basis = pose.basis * Basis(Vector3.RIGHT, -0.16 * flick)
	# Breathing, the walk, and the weight of the hand trailing behind a turn. Calmer while reading.
	var calm := lerpf(1.0, 0.22, reading)
	var stride: float = clampf(owner.velocity.slide(Vector3.UP).length() / owner.sprint_speed, 0.0, 1.0)
	var phase: float = owner.movement_phase
	pose.origin += Vector3(sin(_time * 0.9) * 0.0016 + sin(phase * 0.5) * 0.010 * stride - _turn_lag.x * 0.006,
		sin(_time * 1.55) * 0.0024 - absf(cos(phase * 0.5)) * 0.011 * stride - _turn_lag.y * 0.006, 0.0) * calm
	var tilt := Vector3(sin(_time * 1.55 + 0.6) * 0.010 + _turn_lag.y * 0.020, sin(_time * 0.7) * 0.012 - _turn_lag.x * 0.028,
		sin(_time * 1.1) * 0.010 + sin(phase * 0.5) * 0.035 * stride - _turn_lag.x * 0.018) * calm
	pose.basis = Basis.from_euler(tilt) * pose.basis
	if ringing:
		pose.origin.x += sin(_time * 95.0) * 0.0007
	# Each click presses the phone back a little, and the thumb follows the cursor.
	_tap = move_toward(_tap, 0.0, delta * 6.5)
	pose.origin.z -= sin(_tap * PI) * 0.0022
	transform = pose
	var pointer := screen.cursor / PhoneScreen.SIZE - Vector2(0.5, 0.5)
	var grip := grip_curls.duplicate()
	grip[4] = grip_curls[4] + Vector3(-pointer.y * 0.10, sin(_tap * PI) * 0.30 - pointer.y * 0.10, sin(_tap * PI) * 0.22) * reading
	Arm.bend_fingers(_rig, grip, grip_swing - pointer.x * 0.16 * reading)
	Arm.aim_forearm(_rig, get_parent().to_global(ELBOW))
	_glow.light_energy = move_toward(_glow.light_energy, 0.22 if _lid_open else 0.0, delta * 1.4)
