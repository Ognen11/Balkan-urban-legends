extends SpotLight3D

enum Mode { OFF, LOW, HIGH }

@onready var caretaker: Node3D = owner.get_node("Caretaker")
@onready var head: Node3D = owner.get_node("Head")
var mode := Mode.OFF
var raised := 0.0
var battery := 100.0
var displayed_battery := -1
var aim_pitch := 0.0
var light_time := 0.0
var flicker := FastNoiseLite.new()


func _ready() -> void:
	battery = 100.0 if owner.permanent_flashlight else AdventureInventory.flashlight_charge
	_set_mode(Mode.OFF)


func _unhandled_key_input(event: InputEvent) -> void:
	if not owner.is_gameplay_input_available():
		return
	if event.is_action_pressed("flashlight_toggle") and not event.is_echo():
		cycle_mode()
		get_viewport().set_input_as_handled()


func cycle_mode() -> void:
	if not owner.has_inventory_item(&"flashlight") or battery <= 0.0:
		_set_mode(Mode.OFF)
		return
	_set_mode((mode + 1) % 3)


func switch_off() -> void:
	_set_mode(Mode.OFF)


func _set_mode(next_mode: int) -> void:
	mode = next_mode as Mode
	visible = mode != Mode.OFF
	if visible:
		get_parent().show()
	light_energy = 4.5 if mode == Mode.HIGH else 1.8
	spot_range = 28.0 if mode == Mode.HIGH else 12.0
	spot_angle = 32.0 if mode == Mode.HIGH else 48.0
	if mode == Mode.OFF and raised == 0.0:
		get_parent().hide()


func recharge() -> void:
	battery = 100.0
	_update_battery_display()


func _update_battery_display() -> void:
	if not owner.permanent_flashlight:
		AdventureInventory.flashlight_charge = battery
	var percentage := ceili(battery)
	if percentage != displayed_battery:
		displayed_battery = percentage
		owner._refresh_inventory()


func _process(delta: float) -> void:
	if mode != Mode.OFF:
		if not owner.permanent_flashlight:
			var drain := 5.0 if mode == Mode.HIGH else 0.3
			battery = maxf(0.0, battery - drain * delta)
			if battery == 0.0:
				_set_mode(Mode.OFF)
		light_time += delta
		var base := 4.5 if mode == Mode.HIGH else 1.8
		var weakness := 1.0 - smoothstep(2.0, 19.0, battery)
		light_energy = base * (1.0 + flicker.get_noise_1d(light_time * 31.0) * (0.045 + weakness * 0.33))
	_update_battery_display()
	raised = move_toward(raised, 0.0 if mode == Mode.OFF else 1.0, delta * 3.0)
	var blend := smoothstep(0.0, 1.0, raised)
	aim_pitch = lerp_angle(aim_pitch, head.rotation.x, 1.0 - exp(-delta * 17.0))
	caretaker.aim_flashlight(blend, aim_pitch)
	if mode == Mode.OFF and raised == 0.0:
		get_parent().hide()
