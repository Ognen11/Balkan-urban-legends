extends SpotLight3D

enum Mode { OFF, LOW, HIGH }

## Set by the player before this script is ready. Empty when the Caretaker is previewed on its own.
var player: CharacterBody3D
@onready var caretaker: Node3D = player.get_node("Caretaker") if player else null
@onready var head: Node3D = player.get_node("Head") if player else null
var mode := Mode.OFF
var raised := 0.0
var battery := 100.0
var displayed_bars := -1
var aim_pitch := 0.0


func _ready() -> void:
	if not player:
		# The Caretaker can also be previewed as a standalone model.
		process_mode = Node.PROCESS_MODE_DISABLED
		return
	battery = 100.0 if player.unlimited_flashlight else AdventureInventory.flashlight_charge
	_set_mode(Mode.OFF)


func _unhandled_key_input(event: InputEvent) -> void:
	if not InputMap.has_action(&"flashlight_toggle") or not player.can_use_items():
		return
	if event.is_action_pressed("flashlight_toggle") and not event.is_echo():
		cycle_mode()
		get_viewport().set_input_as_handled()


func cycle_mode() -> void:
	if not player.has_inventory_item(&"flashlight") or (not player.unlimited_flashlight and battery <= 0.0):
		_set_mode(Mode.OFF)
		return
	if mode == Mode.OFF and not player.uses_headlamp:
		# Only one thing fits in the hands: raising the flashlight puts the rest away.
		player.free_hands_for(&"flashlight")
	_set_mode((mode + 1) % 3)


func switch_off() -> void:
	_set_mode(Mode.OFF)


func switch_on() -> void:
	if mode == Mode.OFF:
		cycle_mode()


func _set_mode(next_mode: int) -> void:
	mode = next_mode as Mode
	if player.uses_headlamp:
		caretaker.configure_headlamp_beam(self, mode)
		caretaker.headlamp_mode = next_mode if AdventureInventory.has_headlamp else -1
		return
	visible = mode != Mode.OFF
	if visible:
		get_parent().show()
	light_energy = (4.5 if mode == Mode.HIGH else 1.8) * player.flashlight_intensity_scale
	spot_range = 28.0 if mode == Mode.HIGH else player.flashlight_low_range
	spot_angle = 32.0 if mode == Mode.HIGH else 48.0
	if mode == Mode.OFF and raised == 0.0:
		get_parent().hide()


func recharge() -> void:
	battery = 100.0
	_update_battery_display()


func _update_battery_display() -> void:
	if player.unlimited_flashlight:
		return
	AdventureInventory.flashlight_charge = battery
	var bars := AdventureInventory.flashlight_bars()
	if bars != displayed_bars:
		displayed_bars = bars
		player._refresh_inventory()


func _process(delta: float) -> void:
	if player.uses_headlamp:
		if AdventureInventory.has_headlamp:
			caretaker.headlamp_pitch = head.rotation.x
		return
	if mode != Mode.OFF and not player.unlimited_flashlight:
		var drain := 5.0 if mode == Mode.HIGH else 0.3
		battery = maxf(0.0, battery - drain * delta)
		if battery == 0.0:
			_set_mode(Mode.OFF)
	_update_battery_display()
	raised = move_toward(raised, 0.0 if mode == Mode.OFF else 1.0, delta * 3.0)
	var blend := smoothstep(0.0, 1.0, raised)
	aim_pitch = lerp_angle(aim_pitch, head.rotation.x, 1.0 - exp(-delta * 17.0))
	# While the Drekavac cross is up in the right hand, the flashlight is held in the left.
	caretaker.aim_flashlight(blend, aim_pitch, player.has_raised_drekavac_cross())
	if mode == Mode.OFF and raised == 0.0:
		get_parent().hide()
