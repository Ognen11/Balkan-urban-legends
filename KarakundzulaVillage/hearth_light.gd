extends OmniLight3D
## Firelight that wavers. The light stays in place, so its shadow does not have to be drawn again every frame.

@onready var _steady := light_energy
@onready var _phase := global_position.x


func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001 + _phase
	light_energy = _steady * (1.0 + sin(t * 7.1) * 0.06 + sin(t * 12.7) * 0.045 + sin(t * 2.3) * 0.08)
