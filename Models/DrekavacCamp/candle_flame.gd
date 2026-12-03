extends Node3D

@export var lights_surroundings := false

@onready var flame: MeshInstance3D = $Flame
@onready var glow: OmniLight3D = $Candlelight

var phase := 0.0
var elapsed := 0.0
var base_energy := 0.0

func _ready() -> void:
	phase = float(str(get_path()).hash() % 10007) * 0.011
	base_energy = glow.light_energy
	flame.set_instance_shader_parameter(&"phase", phase)
	glow.visible = lights_surroundings
	set_process(lights_surroundings)

func _process(delta: float) -> void:
	elapsed += delta
	var time := elapsed + phase
	var flicker := sin(time * 8.7) * 0.09 + sin(time * 13.4) * 0.055 + sin(time * 3.6) * 0.075
	glow.light_energy = base_energy * (1.0 + flicker)
