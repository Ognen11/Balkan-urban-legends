extends Node
## Gamepad support (autoload "Controller").
##
## Gives every gameplay action a controller binding next to its keyboard key, turns the right stick
## into camera look, and turns triggers and the Start / View buttons into the mouse buttons and keys
## the existing gameplay and menu code already understands. Also tracks which device the player
## used last, so on-screen prompts can name the right button.

signal device_changed(using_gamepad: bool)

## Keyboard keys used when an action does not exist yet. The settings menu may override them.
const KEYBOARD_DEFAULTS := {
	"move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D,
	"jump": KEY_SPACE, "sprint": KEY_SHIFT, "crouch": KEY_CTRL, "interact": KEY_E,
	"flashlight_toggle": KEY_F, "camera_mode": KEY_C, "hold_breath": KEY_G, "push_to_talk": KEY_V, "phone": KEY_T,
}
## Controller buttons that can be rebound in Settings > Controls.
const PAD_DEFAULTS := {
	"jump": JOY_BUTTON_A, "crouch": JOY_BUTTON_B, "interact": JOY_BUTTON_X,
	"flashlight_toggle": JOY_BUTTON_Y, "camera_mode": JOY_BUTTON_LEFT_SHOULDER,
	"use_item": JOY_BUTTON_RIGHT_SHOULDER, "sprint": JOY_BUTTON_LEFT_STICK,
	"hold_breath": JOY_BUTTON_RIGHT_STICK, "push_to_talk": JOY_BUTTON_DPAD_UP,
}
## Buttons with a fixed job, which cannot be assigned to an action.
const RESERVED_BUTTONS := [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_GUIDE,
	JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN]
const STICK_ACTIONS := {
	"move_forward": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0],
	"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
	"look_up": [JOY_AXIS_RIGHT_Y, -1.0], "look_down": [JOY_AXIS_RIGHT_Y, 1.0],
	"look_left": [JOY_AXIS_RIGHT_X, -1.0], "look_right": [JOY_AXIS_RIGHT_X, 1.0],
}
const BUTTON_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_BACK: "View", JOY_BUTTON_START: "Menu", JOY_BUTTON_GUIDE: "Guide",
	JOY_BUTTON_DPAD_UP: "D-pad ↑", JOY_BUTTON_DPAD_DOWN: "D-pad ↓",
	JOY_BUTTON_DPAD_LEFT: "D-pad ←", JOY_BUTTON_DPAD_RIGHT: "D-pad →",
	JOY_BUTTON_MISC1: "Share", JOY_BUTTON_PADDLE1: "P1", JOY_BUTTON_PADDLE2: "P2",
	JOY_BUTTON_PADDLE3: "P3", JOY_BUTTON_PADDLE4: "P4", JOY_BUTTON_TOUCHPAD: "Touchpad",
}
## Device id given to the mouse and key events this script sends, so they do not count as keyboard use.
const EMULATED_DEVICE := 7_777
const TRIGGER_PRESS := 0.55
const TRIGGER_RELEASE := 0.3
const GESTURE_HOLD := 0.45
const STICK_DEADZONE := 0.2
## A push-to-talk press shorter than this opens or folds the phone.
const PHONE_TAP := 0.25

var using_gamepad := false
## Right stick turn rate in degrees per second at full tilt.
var look_speed := 150.0
var invert_look_y := false
var vibration := true
var _player: Node
var _trigger_down := {JOY_AXIS_TRIGGER_LEFT: false, JOY_AXIS_TRIGGER_RIGHT: false}
var _gesture_held := -1.0
var _talk_pressed_at := 0
var _sprint_latched := false
var _sprint_idle := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action: String in KEYBOARD_DEFAULTS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var key := InputEventKey.new()
			key.physical_keycode = KEYBOARD_DEFAULTS[action]
			InputMap.action_add_event(action, key)
	for action: String in ["use_item", "look_up", "look_down", "look_left", "look_right"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action, STICK_DEADZONE)
	apply_pad_bindings(PAD_DEFAULTS)
	get_tree().root.window_input.connect(_track_device)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	using_gamepad = not Input.get_connected_joypads().is_empty() and DisplayServer.get_name() != "headless"


## Puts the controller buttons from `bindings` (action -> JoyButton) on their actions, and the sticks
## on movement and look. Call again after anything erases action events (the settings menu does).
func apply_pad_bindings(bindings: Dictionary) -> void:
	for action: String in PAD_DEFAULTS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton:
				InputMap.action_erase_event(action, event)
		var button := InputEventJoypadButton.new()
		button.device = -1
		button.button_index = int(bindings.get(action, PAD_DEFAULTS[action]))
		InputMap.action_add_event(action, button)
	for action: String in STICK_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_set_deadzone(action, STICK_DEADZONE)
		var has_axis := false
		for event in InputMap.action_get_events(action):
			has_axis = has_axis or event is InputEventJoypadMotion
		if not has_axis:
			var motion := InputEventJoypadMotion.new()
			motion.device = -1
			motion.axis = STICK_ACTIONS[action][0]
			motion.axis_value = STICK_ACTIONS[action][1]
			InputMap.action_add_event(action, motion)


## The local player of the running chapter, or null on menus.
func register_player(player: Node) -> void:
	_player = player


## Right stick as a turn in radians for this frame: x is yaw, y is pitch (positive = down on the stick).
func look_turn(delta: float) -> Vector2:
	var stick := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	if stick == Vector2.ZERO:
		return Vector2.ZERO
	# A curved response keeps small corrections precise and still allows fast turns.
	stick *= stick.length()
	return Vector2(stick.x, stick.y * 0.72) * deg_to_rad(look_speed) * delta


func rumble(weak: float, strong: float, duration: float) -> void:
	if not vibration or not using_gamepad:
		return
	for device in Input.get_connected_joypads():
		Input.start_joy_vibration(device, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), duration)


## The key or button to show in a prompt for `action`, following the device the player is using.
func binding_label(action: StringName, fallback: String) -> String:
	if not InputMap.has_action(action):
		return fallback
	var events := InputMap.action_get_events(action)
	if using_gamepad:
		for event in events:
			if event is InputEventJoypadButton:
				return button_name(event.button_index)
		for event in events:
			if event is InputEventJoypadMotion:
				return "Left stick" if event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y] else "Right stick"
		return fallback
	for event in events:
		if event is InputEventKey:
			var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
			if code != KEY_NONE:
				return OS.get_keycode_string(code)
	return fallback


## `keyboard` or `gamepad`, whichever matches the device in use. For fixed prompt texts.
func pick(keyboard: String, gamepad: String) -> String:
	return gamepad if using_gamepad else keyboard


func button_name(button: int) -> String:
	return BUTTON_NAMES.get(button, "Button %d" % button)


func _track_device(event: InputEvent) -> void:
	if event.device == EMULATED_DEVICE:
		return
	var pad := false
	if event is InputEventJoypadButton:
		pad = true
	elif event is InputEventJoypadMotion:
		if absf(event.axis_value) < 0.5:
			return
		pad = true
	elif event is InputEventMouseMotion:
		if event.relative.length_squared() < 9.0:
			return
	elif not (event is InputEventKey or event is InputEventMouseButton):
		return
	if pad != using_gamepad:
		using_gamepad = pad
		device_changed.emit(pad)


func _on_joy_connection_changed(_device: int, connected: bool) -> void:
	if not connected and Input.get_connected_joypads().is_empty() and using_gamepad:
		using_gamepad = false
		device_changed.emit(false)


func _in_chapter() -> bool:
	return is_instance_valid(_player) and _player.is_inside_tree()


func _gameplay() -> bool:
	return _in_chapter() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not get_tree().paused


func _input(event: InputEvent) -> void:
	if event.device == EMULATED_DEVICE:
		return
	if event is InputEventJoypadMotion:
		_trigger(event)
		return
	if not event is InputEventJoypadButton or not _in_chapter():
		return
	var button := event as InputEventJoypadButton
	if button.pressed and button.is_action_pressed(&"sprint") and _gameplay():
		_sprint_latched = not _sprint_latched
		_sprint_idle = 0.0
		if _sprint_latched:
			Input.action_press(&"sprint")
		else:
			Input.action_release(&"sprint")
	if button.is_action(&"push_to_talk"):
		if button.pressed:
			_talk_pressed_at = Time.get_ticks_msec()
		elif _gameplay() and Time.get_ticks_msec() - _talk_pressed_at < PHONE_TAP * 1000.0:
			var tap := InputEventAction.new()
			tap.action = &"phone"
			tap.pressed = true
			Input.parse_input_event(tap)
	match button.button_index:
		JOY_BUTTON_START:
			if button.pressed:
				_tap_key(KEY_ESCAPE)
		JOY_BUTTON_BACK:
			if button.pressed:
				_tap_key(KEY_TAB)
		JOY_BUTTON_B:
			# B backs out of the pause menu, settings and the inventory. In play it is a gameplay button.
			if button.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				_tap_key(KEY_ESCAPE)
		JOY_BUTTON_DPAD_DOWN:
			if button.pressed and _gameplay():
				_gesture_held = 0.0
			elif not button.pressed and _gesture_held >= 0.0:
				_gesture_held = -1.0
				_tap_key(KEY_F1)


func _trigger(event: InputEventJoypadMotion) -> void:
	if not _trigger_down.has(event.axis):
		return
	var down: bool = _trigger_down[event.axis]
	var mouse_button := MOUSE_BUTTON_RIGHT if event.axis == JOY_AXIS_TRIGGER_LEFT else MOUSE_BUTTON_LEFT
	if not down and event.axis_value >= TRIGGER_PRESS and _gameplay():
		_trigger_down[event.axis] = true
		_send_mouse(mouse_button, true)
	elif down and event.axis_value <= TRIGGER_RELEASE:
		_trigger_down[event.axis] = false
		_send_mouse(mouse_button, false)


func _process(delta: float) -> void:
	if _gesture_held >= 0.0:
		_gesture_held += delta
		if _gesture_held >= GESTURE_HOLD:
			_gesture_held = -1.0
			_tap_key(KEY_F2)
	if _sprint_latched:
		var moving := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back").length() > STICK_DEADZONE
		_sprint_idle = 0.0 if moving else _sprint_idle + delta
		if _sprint_idle > 0.25 or not _gameplay() or Input.is_action_pressed(&"crouch"):
			_sprint_latched = false
			Input.action_release(&"sprint")


func _send_mouse(button: MouseButton, pressed: bool) -> void:
	var click := InputEventMouseButton.new()
	click.device = EMULATED_DEVICE
	click.button_index = button
	click.pressed = pressed
	click.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed and button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT if pressed else 0
	var center := get_viewport().get_visible_rect().size * 0.5
	click.position = center
	click.global_position = center
	Input.parse_input_event(click)


func _tap_key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.device = EMULATED_DEVICE
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
